"""Compile the walking router's grid columns using its own Lua 5.1 decoder."""
from pathlib import Path
from hashlib import sha256
import json
import re
import shutil
import zlib
from xml.etree import ElementTree

from lupa.lua51 import LuaRuntime


def load_router(vendor):
    lua = LuaRuntime(encoding=None, unpack_returned_tuples=True)
    lua.globals().inflate = zlib.decompress
    addon = lua.execute(b"""
        Enum = {CompressionMethod = {Zlib = 0}}
        C_EncodingUtil = {
            DecompressString = function(data) return inflate(data) end,
            DecodeBase64 = function() error("Expected the bundled zlib maps") end,
        }
        function GetBuildInfo() return "1.60.1", "71037" end
        return {Walking={Nav={}, PathData={}, Maps={}, Compat={}, compileWalking=true}}
    """)
    for entry in ElementTree.parse(vendor / "Walking.xml").getroot():
        name = entry.attrib["file"].replace("\\", "/")
        lua.execute((vendor / name).read_bytes(), b"Wayfinder", addon)
        if name == "Routing/Path.lua":
            break
    walking = addon[b"Walking"]
    read = lua.eval(b"""function(w)
        local g = w.PathGrid
        local function column(pages, size, floors, compact)
            local buffer, v = {}, floors and size+1 or 0
            for page = 1, math.ceil(size/1024) do
                local raw = pages[page]
                if compact then
                    local lengths, n = {}, 0
                    for i=1,#raw - (floors and 0 or 3),3 do
                        local a,b,c = raw:byte(i,i+2)
                        local value = (a*256+b)*256+c
                        local count
                        if floors then
                            count = value%64
                            assert(value == 0 or math.floor(value/64) == v)
                        else
                            assert(value == v)
                            a,b,c = raw:byte(i+3,i+5)
                            count = (a*256+b)*256+c - v
                        end
                        n = n+1
                        lengths[n] = count
                        v = v + count
                    end
                    buffer[page] = string.char(unpack(lengths))
                else
                    buffer[page] = raw
                end
            end
            return table.concat(buffer)
        end
        return function(map, id, compact)
            local st = assert(g.State(map))
            assert(st.C == 128, "Expected the bundled 128-cell grids")
            local c = assert(g.grid(st, id-1))
            local t = c.T
            return string.char(math.floor(t/65536), math.floor(t/256)%256, t%256)
                .. c.kind .. c.mv .. c.z .. c.fl .. c.lm
                .. column(c.first, c.N, true, compact) .. column(c.xo, t, false, compact) .. c.xs
        end
    end""")(walking)
    return read, walking


def quote(block):
    # The packed maps use binary Lua strings. Decimal escapes must stay
    # three digits long even when the next byte is an ASCII digit.
    return (b'"' + block.replace(b'\\', b'\\\\').replace(b'"', b'\\"')
            .replace(b'\x00', b'\\000').replace(b'\n', b'\\010').replace(b'\r', b'\\013')
            .replace(b'\x1a', b'\\026') + b'"')


def pack(data):
    return b"{" + b",".join(quote(zlib.compress(data[i:i+16384], 9))
                            for i in range(0, len(data), 16384)) + b"}"


def index_pages(data, offset):
    for i in range(0, len(data), 1024):
        page = data[i:i+1024]
        yield offset.to_bytes(3, 'big') + page
        offset += sum(page)


def compact_grid(data, n=128*128):
    """The header holds the node count. Index pages follow the five fixed
    columns (kind, moves, height, extra floor cells and floor moves)."""
    t = int.from_bytes(data[:3], 'big')
    pos = 3 + 6*t - n
    return b"".join([data[:pos], *index_pages(data[pos:pos+n], n+1),
                     *index_pages(data[pos+n:pos+n+t], 0), data[pos+n+t:]])


ASSIGNMENT = re.compile(rb"data\.packed\.(grid|height|arc|class|floor)\[(\d+)\] = ")


def lift_table(entries):
    def costs(table):
        return ",".join(f"[{k}]={v:.17g}" for k, v in sorted(table.items()))

    rows = []
    for i, entry in sorted(entries.items()):
        if entry:
            edges, yards = costs(entry[b'edges']), costs(entry[b'yards'])
            rows.append(f"[{i}]={{node={entry[b'node']},edges={{{edges}}},yards={{{yards}}}}}")
    return "{\n" + ",\n".join(rows) + "\n}"


def lift_data(walking, map_id):
    rows = []
    for profile in (b"Alliance", b"Horde", b""):
        for style in (b"fastest", b"balanced", b"roads"):
            tag, entries = walking[b"compileLifts"](map_id, profile, style)
            if len(entries):
                rows.append(f'["{tag.decode()}"]=' + lift_table(entries))
    return ",\n".join(rows)


def compile_maps(vendor, output):
    read, walking = load_router(vendor)
    checks, lifts = [], {}
    for file in sorted((vendor / "Maps").glob("Nav*.lua")):
        match = re.fullmatch(r"Nav(\d+)(?:_\d+)?", file.stem)
        if not match:
            continue
        map_id = int(match[1])
        lines = []
        for line in file.read_bytes().split(b"\n"):
            field = ASSIGNMENT.match(line)
            if field:
                if field[1] != b"grid":
                    continue
                key = int(field[2])
                data = compact_grid(read(map_id, key, True))
                line = field[0] + pack(data)
                checks.append((map_id, key, sha256(read(map_id, key)).digest()))
            elif line.startswith(b"\tcounts = {"):
                line = (b"\t-- Mini QoL compiled grid columns (tools/compile_walking.py)\n"
                        b"\tgridFormat = 1,\n" + re.sub(rb"(height|arc|class|floor) = \d+", rb"\1 = 0", line))
            lines.append(line)
        if "_" not in file.stem:
            table = lift_data(walking, map_id)
            if table:
                lifts[map_id] = table
                lines.append(f"ns.PathData[{map_id}].liftCosts = {{\n{table}\n}}\n".encode())
        (output / "Maps" / file.name).write_bytes(b"\n".join(lines))
    # These regions contain only the original floor links, now in the grid.
    # Keep the XML references, source notices and all mixed/detail regions.
    for file in (vendor / "Maps").glob("Region*.lua"):
        source = file.read_bytes()
        if b'] = "packed.floor:' in source:
            header, sep, _ = source.partition(b"-- Its pages as one string")
            if not sep:
                raise ValueError(f"Unexpected floor region format: {file.name}")
            (output / "Maps" / file.name).write_bytes(
                header + b"-- Mini QoL includes these floors in the compiled Nav grids.\n")
    decode, compiled = load_router(output)
    for map_id, table in lifts.items():
        if lift_data(compiled, map_id) != table:
            raise ValueError(f"Walking lift mismatch on map {map_id}")
    for map_id, key, expected in checks:
        if sha256(decode(map_id, key)).digest() != expected:
            raise ValueError(f"Walking grid mismatch on map {map_id}, cluster {key}")
    return len(checks)


def prepare_maps(vendor, output, cache):
    """Rebuild when the decoder or maps change. Only reuse verified outputs."""
    if not (vendor / "Walking.xml").exists():
        return
    inputs = [Path(__file__), vendor / "Walking.xml", vendor / "Routing/PathGrid.lua",
              vendor / "Routing/Costs.lua", vendor / "Routing/Path.lua",
              *sorted((vendor / "Maps").glob("*.lua"))]
    digest = sha256()
    for file in inputs:
        digest.update(file.name.encode())
        digest.update(sha256(file.read_bytes()).digest())
    files = [f.name for f in sorted((vendor / "Maps").glob("*.lua"))
             if f.name.startswith("Nav") or (f.name.startswith("Region") and b'] = "packed.floor:' in f.read_bytes())]
    manifest = cache / "manifest.json"
    if manifest.exists():
        known = json.loads(manifest.read_text())
        if known["inputs"] == digest.hexdigest() and set(files) == known["files"].keys() and all(
                (cache / f).is_file() and sha256((cache / f).read_bytes()).hexdigest() == known["files"].get(f)
                for f in files):
            for f in files:
                shutil.copyfile(cache / f, output / "Maps" / f)
            return
    n = compile_maps(vendor, output)
    cache.mkdir(parents=True, exist_ok=True)
    hashes = {}
    for f in files:
        compiled = output / "Maps" / f
        hashes[f] = sha256(compiled.read_bytes()).hexdigest()
        shutil.copyfile(compiled, cache / f)
    manifest.write_text(json.dumps({"inputs": digest.hexdigest(), "files": hashes}))
    print(f"Verified {n} compiled walking grids against the original decoder")
