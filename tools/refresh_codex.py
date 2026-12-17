"""Refresh the compact World Codex catalog from ForeverDB on a developer machine."""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
from urllib.request import Request, urlopen

from lupa.lua51 import LuaRuntime

from build import lua


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src" / "MiniQoL"
CACHE = ROOT / "build" / "foreverdb"
RELEASE = "https://api.github.com/repos/foreverfraddons/forever-db/releases/latest"
NAME = "forever.json.gz"
PROFESSIONS = {
    129: "First Aid", 164: "Blacksmithing", 165: "Leatherworking", 171: "Alchemy",
    182: "Herbalism", 185: "Cooking", 186: "Mining", 197: "Tailoring", 202: "Engineering",
    333: "Enchanting", 356: "Fishing", 393: "Skinning",
}
CLASSES = {1: "Warrior", 2: "Paladin", 4: "Hunter", 8: "Rogue", 16: "Priest", 64: "Shaman",
           128: "Mage", 256: "Warlock", 1024: "Druid"}


def request(url):
    return urlopen(Request(url, headers={"User-Agent": "MiniQoL-Codex-data-refresh"}), timeout=90)


def verify(path, digest):
    with path.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != digest:
            raise ValueError(f"ForeverDB checksum mismatch for {path}")


def download(destination):
    with request(RELEASE) as response:
        release = json.load(response)
    asset = next(a for a in release["assets"] if a["name"] == NAME)
    kind, _, digest = asset.get("digest", "").partition(":")
    if kind != "sha256" or len(digest) != 64:
        raise ValueError("ForeverDB must publish a SHA-256 digest for the export")
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / f"{digest}-{NAME}"
    if not archive.exists():
        with tempfile.NamedTemporaryFile(dir=destination, delete=False) as target:
            staged = Path(target.name)
        try:
            with request(asset["browser_download_url"]) as response, staged.open("wb") as target:
                shutil.copyfileobj(response, target)
            if staged.stat().st_size != asset["size"]:
                raise ValueError("ForeverDB download size differs from the release manifest")
            verify(staged, digest)
            staged.replace(archive)
        finally:
            staged.unlink(missing_ok=True)
    return archive, {"release": release["html_url"], "asset": asset["browser_download_url"],
                     "published_at": release["published_at"], "asset_updated": asset["updated_at"], "sha256": digest}


def ids(table):
    return sorted(map(int, table))


def names(rows):
    return {int(i): value[0] for i, value in rows.items() if value and value[0]}


def explore_item_ids():
    runtime = LuaRuntime(encoding=None)
    ns = runtime.eval(b"{ Explorer = { loaders = {} } }")
    runtime.execute((SOURCE / "Explorer/GearData/World.lua").read_bytes(), b"MiniQoL", ns)
    return set(ns[b"Explorer"][b"loaders"][b"world_items"]()[b"items"].keys())


def compact(data, existing_items):
    item_names, npc_names = names(data["item"]), names(data["npc"])
    spell_rows, recipes = data["spell"], data["recipe"]
    recipe_items, trainers, spells = set(), set(), set()
    packed_recipes = {}
    for i in ids(recipes):
        row = recipes[str(i)]
        if row["s"] not in PROFESSIONS:
            continue
        spell = spell_rows.get(str(i), {})
        output = row.get("m", 0)
        name = spell.get("n") or item_names.get(output)
        if not name:
            continue
        reagents = [[int(k), count] for k, count in sorted(row.get("re", {}).items(), key=lambda p: int(p[0])) if count > 0]
        teachers, recipe_scrolls = sorted(set(row.get("t", []))), sorted(set(row.get("i", [])))
        recipe_items.update([output, *recipe_scrolls, *(pair[0] for pair in reagents)])
        trainers.update(teachers)
        packed_recipes[i] = [name, row["s"], row.get("l", 0), output, reagents, teachers, recipe_scrolls,
                             [row.get(key, 0) for key in ("y", "g", "r")], spell.get("focus", 0)]

    locations, trainer_skills = {}, {}
    for i in sorted(trainers):
        points = {}
        for map_id in ids(data["spz"].get(f"c{i}", {})):
            coords = data["spz"][f"c{i}"][str(map_id)]
            pairs = [(x, y) for x, y in zip(coords[::2], coords[1::2]) if 0 <= x <= 1000 and 0 <= y <= 1000 and (x or y)]
            if pairs:
                points[map_id] = pairs[0]
        places = [[map_id, *coords] for map_id, coords in points.items()]
        locations[i] = [npc_names.get(i), places]
        payload = data["trainer"].get(str(i), {}).get("s", {})
        for training_id, fields in payload.items():
            raw_spell = data["tspell"].get(training_id, {})
            teaches = raw_spell.get("learn") or int(training_id)
            if teaches in packed_recipes and i in packed_recipes[teaches][5]:
                trainer_skills.setdefault(teaches, {})[i] = fields[0]

    # Include new client-listed items when Explore's existing pack lacks them.
    client_items = set(map(int, data["loc"]["enUS"]["item"])) | set(map(int, data["iinfo"]))
    unavailable = {int(key.removeprefix("i")) for key in data.get("nyi", {}) if key.removeprefix("i").isdecimal()}
    supplement = sorted((client_items & item_names.keys()) - existing_items - unavailable)
    items = {i: item_names[i] for i in sorted(recipe_items & item_names.keys())}
    extra_items = {i: item_names[i] for i in supplement}

    talents = {}
    for i in ids(data["talent"]):
        row = data["talent"][str(i)]
        tab = data["ttab"].get(str(row["tab"]), {})
        ranks = [spell for spell in row["ranks"] if spell > 0]
        if not ranks:
            continue
        record = spell_rows.get(str(ranks[0]), {})
        name = record.get("n")
        if name:
            talents[i] = [name, CLASSES.get(tab.get("cls"), "Class"), tab.get("n", "Talents"),
                          row["tier"] + 1, ranks, record.get("d")]
            spells.update(ranks)
    # Trainable class abilities and the spells referenced by talents. Some server
    # tables include a training spell that teaches the usable spell as an effect.
    spells.update(int(i) for i, row in data["tspell"].items() if row.get("n"))
    spells.update(row["learn"] for row in data["tspell"].values() if row.get("learn"))
    spell_names = {i: spell_rows[str(i)]["n"] for i in sorted(spells) if spell_rows.get(str(i), {}).get("n")}

    maps = {i: [row[0], row[1]] for i in ids(data["umap"]) if (row := data["umap"][str(i)]) and row[0]}
    by_area = {}
    for assignment in sorted(data["umaa"].values(), key=lambda row: row[0]):
        map_id, _, area_id = assignment[:3]
        if area_id > 0 and map_id in maps:
            by_area.setdefault(area_id, map_id)
    areas = {}
    for i in ids(data["area"]):
        row = data["area"][str(i)]
        parent, parent_map = i, None
        for _ in range(10):
            if parent in by_area:
                parent_map = by_area[parent]
                break
            entry = data["area"].get(str(parent))
            if not entry or not entry[2] or entry[2] == parent:
                break
            parent = entry[2]
        if parent_map and i not in by_area and row[0]:
            coords = data.get("zsub", {}).get(str(parent_map), {}).get(row[0], [])
            point = next(([x, y] for x, y in zip(coords[::2], coords[1::2])
                          if 0 <= x <= 1000 and 0 <= y <= 1000 and (x or y)), [])
            areas[i] = [row[0], parent_map, *point]

    if len(packed_recipes) < 1000 or len(items) < 1000 or len(spell_names) < 500 or len(maps) < 30 or len(areas) < 300:
        raise ValueError("ForeverDB catalog coverage is unexpectedly low; review the export schema")
    return {"professions": PROFESSIONS, "recipes": packed_recipes, "recipeItems": items, "extraItems": extra_items,
            "trainers": locations, "trainingCosts": trainer_skills, "talents": talents, "spells": spell_names,
            "maps": maps, "areas": areas, "focused": {int(i): name for i, name in data.get("sfocus", {}).items()}}


def generate(archive, provenance):
    verify(archive, provenance["sha256"])
    with gzip.open(archive, "rt", encoding="utf-8") as stream:
        data = json.load(stream)
    if data.get("meta", {}).get("schema") != 1 or not data["sbuild"]["build"].startswith("1.60."):
        raise ValueError("Expected the ForeverDB schema 1 export for WoW Forever")
    release = {key: provenance[key] for key in ("release", "asset", "published_at", "asset_updated", "sha256")}
    release.update(build=data["sbuild"]["build"], date=data["meta"]["build"])
    groups = compact(data, explore_item_ids())
    lines = ["-- Generated by tools/refresh_codex.py from the GPL-3.0 ForeverDB export.",
             "-- Source notices are in LICENSE-ForeverDB.txt and LICENSE-ForeverDB-pfQuest.txt.",
             "local _, ns = ...", "local Codex = ns.WorldCodex",
             f"Codex.catalogRelease = {lua(release)}", "Codex.catalogLoaders = {}"]
    for group, rows in groups.items():
        lines.append(f"Codex.catalogLoaders.{group} = function()\n    return {{")
        lines.extend(f"        [{key}] = {lua(value)}," for key, value in sorted(rows.items()))
        lines.append("    }\nend")
    body = "\n".join(lines) + "\n"
    runtime = LuaRuntime(encoding=None)
    runtime.eval(b"function(s) assert(loadstring(s)) end")(body.encode())
    for addon in (SOURCE, ROOT / "MiniQoL"):
        path = addon / "WorldCodex" / "Catalog.lua"
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as target:
            staged = Path(target.name)
            target.write(body.encode())
        try:
            staged.replace(path)
        finally:
            staged.unlink(missing_ok=True)
    print(f"ForeverDB {release['date']} / {release['build']}: {len(body.encode()):,} bytes")
    print(", ".join(f"{name}: {len(entries):,}" for name, entries in groups.items()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Reuse an already downloaded ForeverDB gzip")
    parser.add_argument("--provenance", type=Path, help="Release URL, asset URL, date and SHA-256 for --archive")
    args = parser.parse_args()
    if bool(args.archive) != bool(args.provenance):
        parser.error("--archive and --provenance must be supplied together")
    archive, provenance = (args.archive, json.loads(args.provenance.read_text(encoding="utf-8"))) if args.archive else download(CACHE)
    generate(archive, provenance)


if __name__ == "__main__":
    main()
