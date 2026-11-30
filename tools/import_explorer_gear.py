"""Refresh the bundled gear catalog from a checkout of foreverfraddons/forever-db."""
import argparse
from functools import cache
from pathlib import Path
import shutil
import subprocess

from lupa.lua51 import LuaRuntime

from build import SHELL, lua, read_toc


def values(table):
    return [table[i] for i in range(1, len(table) + 1)] if table is not None else []


def point(zone, x, y):
    if zone and zone > 0 and x is not None and y is not None and 0 <= x <= 1000 and 0 <= y <= 1000 and (x or y):
        return zone, x / 1000, y / 1000


def import_gear(checkout):
    revision = subprocess.check_output(["git", "-C", checkout, "rev-parse", "HEAD"], text=True).strip()
    vm = LuaRuntime()
    for pack in ("ForeverDB", "ForeverDB_Full"):
        folder = checkout / pack
        for entry in read_toc(folder / (pack + ".toc"))[1]:
            vm.execute((folder / entry).read_bytes())
    db, full = vm.globals().ForeverDB, vm.globals().ForeverDBFull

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

    source_ids, items = {}, {}
    for item_id, item in sorted(db.item.items()):
        if not item[1] or item[5] not in (2, 4) or not item[7] or item[7] <= 0:
            continue
        sources = {}

        def add(kind, key, label, level=None, faction=None, *quest_fields):
            for zone, x, y, dungeon in locations(key):
                name = f"{label} ({dungeon})" if dungeon else label
                category = "dungeon" if dungeon and kind in ("drop", "rare") else kind
                row = [category, zone, x, y, name, level, faction, *quest_fields]
                while row[-1] is None:
                    row.pop()
                literal = lua(row)
                index = source_ids.setdefault(literal, len(source_ids) + 1)
                sources[index] = None

        for vendor_id in values(db.vend[item_id]):
            vendor = db.npc[vendor_id]
            if vendor and vendor[1]:
                faction = {"A": "Alliance", "H": "Horde"}.get(db.nfac[vendor_id])
                add("vendor", f"c{vendor_id}", vendor[1], None, faction)

        for quest_id in values(db.rew[item_id]):
            quest, limits = db.quest[quest_id], db.qx[quest_id]
            if not quest:
                continue
            def field(index):
                return limits[index] if limits is not None else None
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
            for source_id in drops[::2]:  # alternating source ID and drop rate
                entity = (db.npc if prefix == "c" else db.obj)[source_id]
                if entity and entity[1]:
                    kind = "chest" if prefix == "o" else ("rare" if entity[5] in (2, 4) else "drop")
                    add(kind, f"{prefix}{source_id}", entity[1])

        if sources:
            refs = ",".join(f"s[{i}]" for i in sources)
            items[item_id] = f"[{item_id}]={{{lua(item[1])},{item[3] or 0},{item[4] or 0},{{{refs}}}}},"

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
    for notice in (checkout / "ForeverDB").glob("LICENSE-*.txt"):
        shutil.copyfile(notice, target / notice.name)
    print(f"Imported {len(items)} located gear items and {len(source_ids)} distinct sources from {revision}.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    import_gear(parser.parse_args().checkout)
