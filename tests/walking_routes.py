from base64 import b64decode
from pathlib import Path
from xml.etree import ElementTree
from zlib import decompress

from lupa.lua51 import LuaRuntime


def check_walking_routes(package):
    lua = LuaRuntime(encoding=None, unpack_returned_tuples=True)
    globals_ = lua.globals()
    globals_.decode, globals_.decompress = b64decode, decompress
    wayfinder = lua.execute(b'''
        assert(Polestar == nil)
        C_AddOns = { LoadAddOn = function() error("routing loaded an external addon") end }
        C_EncodingUtil = {
            DecodeBase64 = function(data) return decode(data) end,
            DecompressString = function(data) return decompress(data) end,
        }
        Enum = { CompressionMethod = { Zlib = 0 } }
        local pending = {}
        C_Timer = { After = function(delay, callback)
            if delay == 0 then pending[#pending + 1] = callback end
        end }
        function RunRouteTimers()
            local iterations = 0
            while #pending > 0 do
                table.remove(pending, 1)()
                iterations = iterations + 1
                assert(iterations < 30000, "route search did not finish")
            end
        end
        function geterrorhandler() return error end
        function GetTime() return os.clock() end
        function GetBuildInfo() return "1.60.1", "71037" end
        local ns = { playerFaction = 1, RegisterEvent = function() end }
        MiniQoLRuntime = { Execute = function(_, name, chunk) chunk(name, ns) end }
        return ns
    ''')
    module = package.resolve() / "Modules/Wayfinder"
    lua.execute((module / "Walking.lua").read_bytes())
    xml = module / "Vendor/PolestarWalking/Walking.xml"
    for script in ElementTree.parse(xml).getroot():
        reference = script.attrib["file"].replace("\\", "/")
        path = xml.parent / reference
        assert path.is_file(), f"{xml.name} cannot load {reference} relative to its directory"
        lua.execute(path.read_bytes())

    lua.execute(b'''
        local walking = (...).Walking
        local path = walking.Nav.Path
        assert(Polestar == nil and PolestarPathData == nil and Polestar_NavEngine == nil)
        assert(path.Available(0) and path.Available(1) and path.Available(2991))
        assert(not path.Available(99999))
        assert(walking.Compat.GetPlayerFaction() == "Alliance")

        local ns = ...
        ns.Readable = function(value) return value ~= nil end
        local clock, now, buff = GetTime, 0, nil
        GetTime = function() return now end
        C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if id == buff then return {} end end }
        assert(not walking.Compat.CanWalkOnWater())
        buff, now = 1706, 0.6
        assert(walking.Compat.CanWalkOnWater(), "active Levitate enables water walking")
        buff, now = nil, 1.2
        assert(not walking.Compat.CanWalkOnWater(), "an expired aura stops water walking")
        GetTime, C_UnitAuras = clock, nil

        -- Northshire Abbey to the Westfall bridge, as in Polestar's route-style demo.
        local function elwynn(x, y)
            return { x = -7939.583 - 2314.583 * y, y = 1535.417 - 3470.834 * x }
        end
        local from, to = elwynn(.4817, .4226), elwynn(.1966, .8105)
        local distances = {}
        for _, style in ipairs({ "fastest", "balanced", "roads" }) do
            local opts = { profile = "Alliance", walkLevel = 12, style = style }
            path.Find(0, from, to, function(points, reason, result)
                assert(points and #points > 2, style .. ": " .. tostring(reason))
                assert(result.walkChecked and not result.reached)
                assert(points[1].x == from.x and points[#points].x == to.x)
                distances[style] = result.yards
            end, opts)
            RunRouteTimers()
        end
        assert(distances.fastest < distances.balanced and distances.balanced < distances.roads,
            "the bundled router should produce three distinct walking routes")

        -- Previously disconnected approaches in the Eastern Kingdoms.
        for _, route in ipairs({
            { "Revantusk to the Ancient Egg", { x = -635.3, y = -4720.5 }, { x = -760.9, y = -3792, z = 233.9 } },
            { "Undercity to Scarlet Monastery", { x = 1879.4, y = 236.2 }, { x = 2896.1, y = -818.45 } },
        }) do
            local found = false
            path.Find(0, route[2], route[3], function(points, reason, result)
                assert(points and #points > 2 and result.walkChecked, route[1] .. ": " .. tostring(reason))
                assert(points[#points].x == route[3].x and points[#points].y == route[3].y, route[1])
                found = true
            end, { profile = "Horde", walkLevel = 56, style = "balanced" })
            RunRouteTimers()
            assert(found, route[1])
        end
    ''', wayfinder)
    lua.execute(b'''
        local w = (...).Walking
        local path, state = w.Nav.Path, w.PathGrid.State(1)
        for _, map in ipairs({0, 1, 2991}) do
            assert(w.PathData[map].gridFormat == 1, "expected compiled terrain")
        end
        local start = { x=-2380, y=-384 }
        local gadgetzan = { x=-7177, y=-3777 }
        local opts = { profile="Horde", walkLevel=36, style="balanced" }
        local baked, direct = state.D.liftCosts, path.direct
        local known = {}
        for _, entry in pairs(baked["Horde:balanced"]) do known[entry] = true end
        local function route(dest)
            state.liftEnds = nil
            local points, cost, nodes, job = path.FindSync(1, start, dest, opts)
            assert(points and job.walkChecked and not job.reached, "expected a checked walk")
            local reused, computed = 0, 0
            for key, entry in pairs(state.liftEnds or {}) do
                if key ~= "n" then
                    if known[entry] then reused = reused + 1 else computed = computed + 1 end
                end
            end
            return {points=points, cost=cost, nodes=nodes, reused=reused, computed=computed}
        end
        local function compare(dest)
            local fast = route(dest)
            state.D.liftCosts, path.direct = nil, false
            local full = route(dest)
            state.D.liftCosts, path.direct = baked, direct
            assert(fast.nodes < full.nodes, "expected fewer expansions than the full search")
            assert(fast.cost == full.cost and #fast.points == #full.points, "route cost or length changed")
            for i, p in ipairs(fast.points) do
                local q = full.points[i]
                assert(p.x == q.x and p.y == q.y and p.z == q.z, "route geometry changed")
            end
            return fast
        end
        local localWalk = compare({x=-2440, y=-329})
        assert(localWalk.nodes < 5000, "a short Mulgore walk flooded the whole cluster")
        local long = compare(gadgetzan)
        assert(long.reused > 0 and long.computed == 0, "standard lift connections were recomputed")
        opts.waterWalking = true
        local water = route(gadgetzan)
        assert(water.reused == 0 and water.computed > 0, "reused swimming costs for water walking")
        opts.waterWalking, opts.danger = nil, {[1413]=4, [1456]=4}
        local danger = route(gadgetzan)
        assert(danger.reused > 0 and danger.computed > 0, "expected only affected lifts to be recalculated")
    ''', wayfinder)
    print("Walking optimizations preserved local and long routes and honored water and zone costs")
    hillsbrad = Path(__file__).with_name("quest_route_hillsbrad.lua")
    lua.execute(hillsbrad.read_bytes(), wayfinder, module.as_posix().encode())
    print("Standalone walking pack: three covered maps and three distinct route styles without Polestar passed")
