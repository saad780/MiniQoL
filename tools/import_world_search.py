"""Generate the standalone World Search packs from a foreverfraddons/forever-db checkout."""
import argparse
from collections import defaultdict
from functools import cache
from pathlib import Path
import shutil

from build import SHELL, lua
from import_explorer_gear import load_database, location_lookup, point, values


SIDES = {"A": "Alliance", "H": "Horde"}
SERVICES = dict(v="vendor", r="repair", i="innkeeper", t="trainer", b="banker",
                a="auctioneer", s="stable master", f="flight master", q="quest giver")
SKILLS = {129: "First Aid", 164: "Blacksmithing", 165: "Leatherworking", 171: "Alchemy",
          182: "Herbalism", 185: "Cooking", 186: "Mining", 197: "Tailoring", 202: "Engineering",
          333: "Enchanting", 356: "Fishing", 393: "Skinning", 40: "Poisons"}
GATHER = {"m": "mining", "h": "herbalism", "f": "fishing"}
CLASS_MASKS = {1: "warrior", 2: "paladin", 4: "hunter", 8: "rogue", 16: "priest", 64: "shaman",
               128: "mage", 256: "warlock", 1024: "druid"}
# Food and drink share a subclass. The on-use spell distinguishes water,
# milk, nectar and other mana drinks from food and alcoholic beverages.
DRINK = {430, 431, 432, 1133, 1135, 1137, 22734}
ALCOHOL = {11007, 11008, 11009, 11629, 25722}
# City NPCs are also projected onto their surrounding zone. One shop should
# have one destination, with the coordinates of the more detailed map.
OUTSIDE = {1453: 1429, 1454: 1411, 1455: 1426, 1456: 1412, 1457: 1438, 1458: 1420}
CAPITAL_SIDE = {1453: "Alliance", 1454: "Horde", 1455: "Alliance", 1456: "Horde",
                1457: "Alliance", 1458: "Horde"}


def trim(row):
    while row and row[-1] is None:
        row.pop()
    return row


def pack_index(index):
    # Two printable base-91 digits per index. Search.lua reads these as
    # bytes, without materializing a Lua table per drop on every login.
    if not 1 <= index <= 91**2:
        raise ValueError(f"World Search loot index out of range: {index}")
    a, b = divmod(index - 1, 91)
    return chr(35 + a) + chr(35 + b)


def import_world(checkout):
    revision, db, full = load_database(checkout)
    lookup = location_lookup(db, full)
    target = SHELL / "Explorer" / "GearData"
    vendors, sizes = set(), defaultdict(set)
    sources, items = {}, {}
    npcs, creatures, nodes = defaultdict(list), defaultdict(list), defaultdict(list)
    quests, starters = defaultdict(list), defaultdict(set)
    rewards = {}
    loot_sources, loot_rates = {}, {}
    extra_count = 0

    @cache
    def locations(key):
        spots = lookup(key)
        outside = {OUTSIDE[m] for m, *_ in spots if m in OUTSIDE}
        return [spot for spot in spots if spot[0] not in outside]

    def points(key):
        # Corrections can cover only a few of a resource's many zones.
        positions = dict((full.spz[key] or {}).items())
        positions.update((db.spm[key] or {}).items())
        for zone, coords in sorted(positions.items()):
            if not db.umap[zone]:
                continue
            spots = []
            for i in range(1, len(coords), 2):
                p = point(zone, coords[i], coords[i+1])
                if p:
                    spots.extend(p[1:])
            if spots:
                yield zone, spots

    for iid, qid in db.start.items():
        starters[qid].add(iid)
    for iid, info in full.iinfo.items():
        if info[8] and info[8] > 0:
            starters[info[8]].add(iid)
    for qid, quest in sorted(db.quest.items()):
        flags = db.qflag[qid] or ""
        if not quest[1] or db.qgone[qid] or "u" in flags:
            continue
        side = next((side for f, side in SIDES.items() if f in flags), None)
        rewards[qid] = (quest[1], side)
        for giver in values(db.qg[qid]):
            if giver.startswith(("c", "o")):
                quests[giver].append(trim([qid, quest[1], quest[3] or 0, quest[2] or 0, side]))

    def ref(source):
        return sources.setdefault(lua(trim(source)), len(sources)+1)

    @cache
    def mob_drops(eid):
        actor = db.npc[eid]
        if not actor or not actor[1]:
            return []
        drops = []
        for zone, x, y, dungeon in locations(f"c{eid}"):
            kind = "dungeon" if dungeon else ("rare" if actor[5] in (2, 4) else "drop")
            name = f"{actor[1]} ({dungeon})" if dungeon else actor[1]
            key = ref([kind, zone, x, y, name, None, None, eid])
            drops.append((key, zone, kind))
        return drops

    materials = defaultdict(set)
    for recipe in db.recipe.values():
        if recipe.s in SKILLS:
            for reagent in recipe.re or ():
                materials[reagent].add(SKILLS[recipe.s])
    disenchant = {r[1] for group in db.dloot.values() for r in values(group)}

    for iid, item in sorted(db.item.items()):
        if not item[1]:
            continue
        info = full.iinfo[iid]
        slots = info and info[4] or 0
        refs = {}
        tags, quantities = [], set()
        mask = item[9] or 0
        if mask > 0 and not all(mask & bit for bit in CLASS_MASKS):
            tags.extend(name for bit, name in CLASS_MASKS.items() if mask & bit)
        if item[5] == 0 and item[6] == 5:
            effects = {effect[1] for effect in values(db.ieff[iid])}
            if effects & DRINK:
                tags.append("drink water mana")
            elif effects & ALCOHOL:
                tags.append("drink alcohol")
            else:
                tags.append("food")
        if iid in materials:
            tags.append("reagent material " + " ".join(sorted(materials[iid])))

        def add(kind, key, name, entity, side=None, rate=None, note=None, special=None):
            spots = locations(key)
            if kind in GATHER.values():
                spots = [(zone, coords[0], coords[1], None) for zone, coords in points(key)]
            for zone, x, y, dungeon in spots:
                label = f"{name} ({dungeon})" if dungeon else name
                tag = "dungeon" if dungeon and kind in ("drop", "rare") else kind
                faction = side or (CAPITAL_SIDE.get(zone) if kind == "vendor" else None)
                refs[ref([tag, zone, x, y, label, None, faction, entity, note, special])] = rate

        # The compact vend table stops at 30. Use the uncapped inventory.
        sellers = values(full.vend[iid] or db.vend[iid])
        for vendor in sorted(set(sellers)):
            actor = db.npc[vendor]
            if actor and actor[1]:
                vendors.add(vendor)
                if item[5] == 1 and item[6] == 0 and slots:
                    sizes[vendor].add(slots)
                quote = db.vp[vendor] and db.vp[vendor][iid]
                extended = db.vendx[vendor] and db.vendx[vendor][iid]
                special = (quote and (quote[1] == 0 or quote[4])) or (extended and (extended.p == 0 or extended.c))
                quantity = (quote and quote[2]) or (extended and extended.s)
                if not special and quantity and quantity > 0:
                    quantities.add(quantity)
                limited = (full.vlim[vendor] and full.vlim[vendor][iid]) or (quote and quote[3] and quote[3] > 0)
                note = "Event vendor" if db.nevent[vendor] else ("Limited stock" if limited else None)
                add("vendor", f"c{vendor}", actor[1], vendor, SIDES.get(db.nfac[vendor]),
                    note=note, special=True if special else None)
        for spell in values(db.rmade[iid]):
            recipe = db.recipe[spell]
            skill = recipe and SKILLS.get(recipe.s)
            if skill:
                needs = []
                for rid, count in sorted((recipe.re or {}).items()):
                    reagent = db.item[rid]
                    needs.append(f"{count} x {reagent[1] if reagent and reagent[1] else rid}")
                refs[ref(["crafted", None, None, None, skill, recipe.l, None, spell,
                          ", ".join(needs) or None])] = None
        if iid in disenchant:
            refs[ref(["disenchant", None, None, None, "Enchanting"])] = None

        for qid in values(full.rew[iid] or db.rew[iid]):
            if qid not in rewards:
                continue
            title, side = rewards[qid]
            before = len(refs)
            for key in values(db.qg[qid]):
                if key.startswith(("c", "o")):
                    faction = side or (SIDES.get(db.nfac[int(key[1:])]) if key[0] == "c" else None)
                    add("quest", key, title, qid, faction)
            # An item-started quest has no pickup NPC. Link the starter so
            # the player can look up its own sources, never the turn-in NPC.
            for starter in sorted(starters.get(qid, ())):
                actor = db.item[starter]
                if actor and actor[1] and starter != iid:
                    refs[ref(["quest", None, None, None, title, None, side, qid, actor[1], starter])] = None
            if len(refs) == before:
                refs[ref(["quest", None, None, None, title, None, side, qid])] = None

        for kind, table, names in (("skin", full.skin, db.npc), ("chest", full.odrop, db.obj),
                                   ("container", full.idrop, db.item)):
            drops = values(table[iid])
            for eid, chance in zip(drops[::2], drops[1::2]):
                actor = names[eid]
                if not actor or not actor[1]:
                    continue
                rate = chance if 0 < chance <= 10000 else None
                if kind == "container":
                    refs[ref([kind, None, None, None, actor[1], None, None, eid])] = rate
                elif kind == "skin":
                    add(kind, f"c{eid}", actor[1], eid, rate=rate)
                else:
                    node = db.gnode[eid]
                    add(GATHER.get(node.k, kind) if node else kind, f"o{eid}", actor[1], eid, rate=rate)

        # Keep the best sources per map immediately available. Many world
        # drops have thousands of other records. Decode those only on demand.
        more, seen, areas = [], set(), set()
        drops = values(full.drop[iid] or db.drop[iid])
        for eid, chance in sorted(zip(drops[::2], drops[1::2]), key=lambda p: -p[1]):
            rate = chance if 0 < chance <= 10000 else 0
            for key, zone, kind in mob_drops(eid):
                if key in seen:
                    continue
                seen.add(key)
                if len(seen) <= 8 or (zone, kind) not in areas:
                    refs[key] = rate or None
                    areas.add((zone, kind))
                else:
                    if key not in loot_sources:
                        loot_sources[key] = pack_index(len(loot_sources)+1)
                    if rate not in loot_rates:
                        loot_rates[rate] = pack_index(len(loot_rates)+1)
                    more.extend((loot_sources[key], loot_rates[rate]))
        extra_count += len(more)//2
        # A stack limit isn't a vendor's bundle size. Only display a price
        # with an observed quantity, or for items that cannot stack.
        quantity = next(iter(quantities)) if len(quantities) == 1 else None
        if not quantities and info and info[2] == 1:
            quantity = 1
        price = full.iprice[iid] if sellers and quantity else None
        price = price[1] if price and price[1] and price[1] > 0 else None
        rates = trim(list(refs.values()))
        fields = [lua(item[1]), lua(item[5]), lua(item[6]), "{" + ",".join(f"s[{r}]" for r in refs) + "}"]
        fields.extend(lua(field) for field in trim([rates or None, slots or None, price, item[8], item[2],
                                                  item[7], item[3], " ".join(tags).lower() or None,
                                                  quantity if price and quantity > 1 else None, "".join(more) or None]))
        items[iid] = "{" + ",".join(fields) + "}"

    for prefix, table in (("c", db.npc), ("o", db.obj)):
        for eid, actor in sorted(table.items()):
            key = f"{prefix}{eid}"
            if not actor[1] or (prefix == "o" and key not in quests):
                continue
            npc = prefix == "c"
            flags = (db.nsvc[eid] or "") if npc else ""
            if npc and eid in vendors and "v" not in flags:
                flags += "v"
            if flags or key in quests or (npc and actor[2] and db.nfac[eid]):
                roles = " ".join(SERVICES[f] for f in flags if f in SERVICES) or ("quest giver" if key in quests else "npc")
                for zone, x, y, dungeon in locations(key):
                    title = actor[2] if npc else "Quest object"
                    if dungeon:
                        title = (title or roles.title()) + " (" + dungeon + ")"
                    side = SIDES.get(db.nfac[eid]) if npc else None
                    if npc and eid in vendors and not side:
                        side = CAPITAL_SIDE.get(zone)
                    npcs[zone].append(trim([eid if npc else -eid, roles, x, y, actor[1], title,
                                            side, quests.get(key),
                                            sorted(sizes[eid]) if npc and eid in sizes else None,
                                            "Event vendor" if npc and db.nevent[eid] and eid in vendors else None,
                                            True if npc and eid in vendors else None]))
            elif npc:
                for zone, coords in points(key):
                    creatures[zone].append([eid, actor[1], actor[3] or 0, actor[4] or 0, actor[5] or 0, coords])
    for oid, node in sorted(db.gnode.items()):
        if db.obj[oid] and db.obj[oid][1]:
            for zone, coords in points(f"o{oid}"):
                nodes[zone].append([db.obj[oid][1], {"m": "ore", "h": "herb", "f": "fish"}.get(node.k, "node"), coords, oid])
    dungeons = {}
    for did, row in sorted(db.dng.items()):
        pos = row[3] and point(*values(row[3])[:3])
        if pos and row[1]:
            dungeons[did] = dict(name=row[1], map=pos[0], x=pos[1], y=pos[2])

    with (target / "World.lua").open("w", encoding="utf-8", newline="\n") as out:
        out.write(f"-- Generated by tools/import_world_search.py from ForeverDB {revision}.\n")
        out.write("-- See adjacent LICENSE-DATA.txt. Load only the requested search categories.\n")
        out.write("local _, ns = ...\nlocal loaders = ns.Explorer.loaders\n")
        for name, zones in (("npcs", npcs), ("creatures", creatures), ("nodes", nodes)):
            out.write(f"loaders.world_{name} = function()\nreturn {{maps={{\n")
            for zone, rows in sorted(zones.items()):
                out.write(f"[{zone}]={{\n")
                for row in rows:
                    out.write(lua(row) + ",\n")
                out.write("},\n")
            out.write("}}\nend\n")
        out.write("loaders.world_dungeons = function()\nreturn {dungeons=" + lua(dungeons) + "}\nend\n")
        out.write("loaders.world_items = function()\nlocal s = {\n")
        for source in sources:
            out.write(source + ",\n")
        out.write("}\nreturn {lootSources={" + ",".join(f"s[{r}]" for r in loot_sources)
                  + "},lootRates=" + lua(list(loot_rates)) + ",items={\n")
        for iid, row in items.items():
            out.write(f"[{iid}]={row},\n")
        out.write("}}\nend\n")
    for notice in (checkout / "ForeverDB").glob("LICENSE-*.txt"):
        shutil.copyfile(notice, target / notice.name)
    print(f"World Search: {len(items)} items, {len(sources)} sources, {len(vendors)} merchants, {extra_count} packed drops")
    for name, zones in (("NPCs", npcs), ("creatures", creatures), ("nodes", nodes)):
        print(name, sum(map(len, zones.values())), "in", len(zones), "maps")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    import_world(parser.parse_args().checkout)
