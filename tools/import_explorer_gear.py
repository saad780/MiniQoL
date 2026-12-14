"""Refresh the bundled gear catalog from a checkout of foreverfraddons/forever-db."""
import argparse
import csv
from functools import cache
from io import TextIOWrapper
from pathlib import Path
import shutil
import subprocess
from urllib.request import Request, urlopen

from lupa.lua51 import LuaRuntime

from build import SHELL, lua, read_toc


# Battleground purchase conditions are attached to the merchant's inventory.
# Classic tiers come from cmangos/classic-db's z2815 npc_vendor/conditions and
# item_template tables. Forever Dungeon Journal also records the Forever tiers.
# Shared rewards use the faction of the merchant selling them.
BATTLEGROUND_VENDORS = {
    14753: 890, 14754: 889,                          # Warsong Gulch
    13216: 730, 13217: 730, 13218: 729, 13219: 729,  # Alterac Valley
    15126: 510, 15127: 509,                          # Arathi Basin
    263569: 2799, 263570: 2798,                      # Theramore and Darkspear
}
BATTLEGROUND_TIERS = {
    5: [21565, 21566, 21567, 21568, 19031, 19032, 20071, 20072, *range(21115, 21121),
        *range(271903, 271907), *range(272059, 272063)],
    6: [*range(19510, 19542), 20426, 20427, 20428, 20429, 20431, 20439, 20442, 20444,
        *range(19083, 19099), *range(271907, 271911), *range(271913, 271916), *range(271917, 271920),
        271921, 271922, *range(272063, 272079)],
    7: [*range(19542, 19574), 20425, 20430, 20434, 20437, 20438, 20440, 20441, 20443,
        19045, 19046, *range(19099, 19105), 19319, 19320, 271924, 271925, 271926, 271928, 271929,
        271930, 271932, 271933, 271934, 271936, 271937, 271938, *range(272079, 272095)],
    8: [19505, 19506, 19578, 19580, 19581, 19582, 19583, 19584, 19587, 19589, 19590, 19595,
        19596, 19597, 22651, 22672, 22673, 22676, 22740, 22741, 22747, 22748, 22749, 22750,
        22752, 22753, 19029, 19030, *range(19308, 19313), 19315, 19321, 19323, 19324, 19325, 21563,
        271940, 271941, 271945, 271946, 271948, 271949, 271950, 271951, 271953, 271954, 271955,
        271956, 271957, 271959, *range(272095, 272109), 272957, 272958, 276502, 276504],
}

# A few Classic reputation rewards have no MinFaction entry in ForeverDB.
# The z2815 item_template records give their equip requirements separately.
CLASSIC_ITEM_REPUTATION = {
    16768: [576, 6], 16769: [576, 6], 21326: [576, 8],  # Timbermaw Hold
    **{first + tier: [910, 4 + tier] for first in (21196, 21201, 21206) for tier in range(5)},
}


def values(table):
    return [table[i] for i in range(1, len(table) + 1)] if table is not None else []


def point(zone, x, y):
    if zone and zone > 0 and x is not None and y is not None and 0 <= x <= 1000 and 0 <= y <= 1000 and (x or y):
        return zone, x / 1000, y / 1000


CLIENT_BUILD = "1.60.1.71139"


def client_prices(path):
    url = f"https://wago.tools/db2/ItemSparse/csv?build={CLIENT_BUILD}"
    stream = path.open("rb") if path else urlopen(Request(url, headers={"User-Agent": "MiniQoL gear catalog"}), timeout=60)
    with TextIOWrapper(stream, encoding="utf-8-sig", newline="") as file:
        # BuyPrice is the coin component. An item's SellPrice is what a shop
        # pays the player, and does not identify the merchant's asking price.
        return {int(row["ID"]): [int(row["BuyPrice"]), max(1, int(row["VendorStackCount"]))]
                for row in csv.DictReader(file) if int(row["BuyPrice"]) > 0}


def load_database(checkout):
    revision = subprocess.check_output(["git", "-C", checkout, "rev-parse", "HEAD"], text=True).strip()
    vm = LuaRuntime()
    for pack in ("ForeverDB", "ForeverDB_Full"):
        folder = checkout / pack
        for entry in read_toc(folder / (pack + ".toc"))[1]:
            if not entry.endswith("_API.lua"):
                vm.execute((folder / entry).read_bytes())
    return revision, vm.globals().ForeverDB, vm.globals().ForeverDBFull


def location_lookup(db, full):
    # Vanilla dungeon spawns often have only an instance world-map ID.
    instance_areas = {}
    outdoor_maps = {assignment[2] for assignment in db.umaa.values()}
    for area_id, dungeon in sorted(db.dng.items()):
        area = db.area[area_id]
        if area and dungeon[3] and area[3] == 0 and area[2] not in outdoor_maps:
            instance_areas.setdefault(area[2], []).append(dungeon)
    # Some instances reuse a world map. For ambiguous maps only the explicit
    # NPC-to-dungeon relation below identifies the correct outdoor entrance.
    entrances = {world: rows[0] for world, rows in instance_areas.items() if len(rows) == 1}

    @cache
    def locations(key):
        spots = []
        # spm contains the database's curated corrections. spz contains map
        # positions for sources stored as world coordinates in the smaller pack.
        positions = db.spm[key] or full.spz[key]
        if positions is not None:
            for zone, coords in sorted(positions.items()):
                for i in range(1, len(coords), 2):
                    p = point(zone, coords[i], coords[i + 1])
                    if p:
                        spots.append((*p, None))
                        break  # one documented spawn per NPC/object per zone
        dungeons = [db.dng[a] for a in values(db.ind[key])]
        dungeons.extend(entrances.get(group[1]) for group in values(db.spw[key]))
        for dungeon in dungeons:
            if dungeon is not None and dungeon[3]:
                p = point(*values(dungeon[3])[:3])
                if p and (*p, dungeon[1]) not in spots:
                    spots.append((*p, dungeon[1]))
        return spots
    return locations


def import_gear(checkout, item_sparse=None):
    revision, db, full = load_database(checkout)
    locations = location_lookup(db, full)
    prices = client_prices(item_sparse)
    gear_prices, merchant_ids = {}, {}

    source_ids, items = {}, {}
    requirements = {"items": {}, "quests": {}, "vendors": {}}
    vendor_ranks = {item: rank for rank, ids in BATTLEGROUND_TIERS.items() for item in ids}
    for npc_id, faction in BATTLEGROUND_VENDORS.items():
        name = db.npc[npc_id][1]
        requirements["vendors"][name] = {"faction": faction, "side": {"A": "Alliance", "H": "Horde"}[db.nfac[npc_id]],
                                          "ranks": {}}
    for item_id, item in sorted(db.item.items()):
        if not item[1] or item[5] not in (2, 4) or not item[7] or item[7] <= 0:
            continue
        item_limits = {}
        if item[13]:
            # ForeverDB stores Hated..Exalted as 0..7. The WoW API uses 1..8.
            item_limits["reaction"] = [item[13], item[14] + 1]
        elif item_id in CLASSIC_ITEM_REPUTATION:
            item_limits["reaction"] = CLASSIC_ITEM_REPUTATION[item_id]
        if (item[9] or 0) > 0:
            item_limits["classes"] = item[9]
        if (item[12] or 0) > 0:
            item_limits["races"] = item[12]
        if item[10]:
            item_limits["skill"] = [item[10], max(1, item[11] or 0)]
        if item_limits:
            requirements["items"][item_id] = item_limits
        sources = {}

        def add(kind, key, label, level=None, faction=None, *fields, rate=None):
            for zone, x, y, dungeon in locations(key):
                name = f"{label} ({dungeon})" if dungeon else label
                category = "dungeon" if dungeon and kind in ("drop", "rare") else kind
                row = [category, zone, x, y, name, level, faction, *fields]
                while row[-1] is None:
                    row.pop()
                literal = lua(row)
                index = source_ids.setdefault(literal, len(source_ids) + 1)
                sources[index] = rate

        sellers = values(db.vend[item_id])
        # Some observed quartermaster inventories appear only in creature loot.
        quartermasters = BATTLEGROUND_VENDORS.keys() & (set(sellers) | set(values(db.drop[item_id])[::2]))
        for npc_id in quartermasters:
            rank = vendor_ranks.get(item_id)
            if item[13] == BATTLEGROUND_VENDORS[npc_id]:
                rank = item[14] + 1
            if rank:
                requirements["vendors"][db.npc[npc_id][1]]["ranks"][item_id] = rank
        for vendor_id in sellers:
            vendor = db.npc[vendor_id]
            if vendor and vendor[1]:
                faction = {"A": "Alliance", "H": "Horde"}.get(db.nfac[vendor_id])
                add("vendor", f"c{vendor_id}", vendor[1], None, faction, vendor_id)

        for quest_id in values(db.rew[item_id]):
            quest, limits = db.quest[quest_id], db.qx[quest_id]
            if not quest:
                continue
            def field(index):
                return limits[index] if limits is not None else None
            quest_limits = {key: values(field(index)) for key, index in
                           (("points", 19), ("skill", 14), ("exclusive", 5)) if field(index) is not None}
            if quest_limits:
                requirements["quests"][quest_id] = quest_limits
            starters = values(db.qg[quest_id])
            for key in starters or values(db.qe[quest_id]):
                if key[:1] not in ("c", "o"):
                    continue
                giver_id = int(key[1:])
                faction = {"A": "Alliance", "H": "Horde"}.get(db.nfac[giver_id]) if key[0] == "c" else None
                add("quest", key, quest[1] or f"Quest #{quest_id}", quest[2], faction, quest_id, quest[3],
                    values(field(3)) or None, values(field(4)) or None,
                    (field(2) or 0) if limits is not None else None,
                    (field(1) or 0) if limits is not None else None)

        for relation, prefix in ((db.drop, "c"), (db.odrop, "o")):
            drops = values(relation[item_id])
            for source_id, chance in zip(drops[::2], drops[1::2]):
                entity = (db.npc if prefix == "c" else db.obj)[source_id]
                if entity and entity[1]:
                    kind = "chest" if prefix == "o" else ("rare" if entity[5] in (2, 4) else "drop")
                    add(kind, f"{prefix}{source_id}", entity[1], None, None, source_id,
                        rate=chance if 0 < chance <= 10000 else None)

        if sources:
            refs = ",".join(f"s[{i}]" for i in sources)
            # Source records are shared by many items. Keep each item's rates
            # parallel to its own source list, in hundredths of a percent.
            rates = list(sources.values())
            while rates and rates[-1] is None:
                rates.pop()
            rate_field = "," + lua(rates) if rates else ""
            items[item_id] = f"[{item_id}]={{{lua(item[1])},{item[3] or 0},{item[4] or 0},{{{refs}}}{rate_field}}},"
            if sellers or quartermasters:
                if item_id in prices:
                    gear_prices[item_id] = prices[item_id]
                for npc_id in set(sellers) | quartermasters:
                    merchant = db.npc[npc_id]
                    if merchant and merchant[1]:
                        merchant_ids.setdefault(merchant[1], set()).add(npc_id)

    if not items:
        raise ValueError("ForeverDB yielded no gear with located sources")
    target = SHELL / "Explorer" / "GearData"
    target.mkdir(parents=True, exist_ok=True)
    with (target / "Catalog.lua").open("w", encoding="utf-8", newline="\n") as out:
        out.write(f"-- Generated by tools/import_explorer_gear.py from ForeverDB {revision}.\n")
        out.write("-- See the adjacent LICENSE-DATA.txt for sources and credits.\n")
        out.write("local _, ns = ...\nns.Explorer.loaders.gear = function()\nlocal s = {\n")
        for row in source_ids:
            out.write(row + ",\n")
        out.write("}\nreturn {items = {\n")
        for row in items.values():
            out.write(row + "\n")
        out.write("}}\nend\n")
        # Keep eligibility data available when a private gear loader replaces
        # the bundled location catalog. World Search doesn't need to load it.
        out.write("ns.Explorer.loaders.gearRequirements = function()\nreturn {\n")
        for key, records in requirements.items():
            out.write(key + " = {\n")
            for entry, record in sorted(records.items()):
                out.write(f"[{lua(entry)}]={lua(record)},\n")
            out.write("},\n")
        out.write("}\nend\n")
        out.write(f"-- Base purchase prices from the WoW Forever {CLIENT_BUILD} ItemSparse client table.\n")
        out.write("ns.Explorer.loaders.gearPrices = function()\nreturn {base = {\n")
        for item_id, price in sorted(gear_prices.items()):
            out.write(f"[{item_id}]={lua(price)},\n")
        out.write("}, merchants = {\n")
        for name, ids in sorted(merchant_ids.items()):
            if len(ids) == 1:  # only unambiguous names are usable by older location packs
                out.write(f"[{lua(name)}]={next(iter(ids))},\n")
        out.write("}}\nend\n")
    for notice in (checkout / "ForeverDB").glob("LICENSE-*.txt"):
        shutil.copyfile(notice, target / notice.name)
    print(f"Imported {len(items)} located gear items and {len(source_ids)} distinct sources from {revision}.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    parser.add_argument("--item-sparse", type=Path, help=f"Local ItemSparse CSV for {CLIENT_BUILD} (default: download)")
    args = parser.parse_args()
    import_gear(args.checkout, args.item_sparse)
