-- Load the shipped Explorer files in TOC order, like a fresh installation.
local package = ...
local ns = {}
for line in io.lines(package .. "/MiniQoL.toc") do
    local path = line:gsub("\\", "/"):gsub("%s+$", "")
    if path == "Explorer/Core.lua" or path == "Explorer/Upgrades.lua" or path:match("^Explorer/GearData/.*%.lua$") then
        assert(loadfile(package .. "/" .. path))("MiniQoL", ns)
    end
end
local explorer = ns.Explorer
assert(explorer and explorer.loaders.gear and not explorer.gear, "clean install must register a lazy gear catalog")
local data = explorer:Data("gear")
assert(data == explorer:Data("gear") and not explorer.loaders.gear)
local kinds, zones, count = {}, {}, 0
for id, item in pairs(data.items) do
    assert(type(id) == "number" and type(item[1]) == "string" and #item[1] > 0)
    assert(type(item[2]) == "number" and type(item[3]) == "number" and #item[4] > 0)
    for _, source in ipairs(item[4]) do
        assert(explorer.Located(source[2], source[3], source[4]) and type(source[5]) == "string")
        kinds[source[1]], zones[source[2]] = true, true
    end
    count = count + 1
end
for _, kind in ipairs({"quest", "vendor", "drop", "rare", "chest", "dungeon"}) do assert(kinds[kind], kind) end
assert(count > 8000 and zones[1429] and zones[1413] and zones[2548], "catalog must cover both factions and Forever zones")

-- Exercise the scanner with a real Westfall source and no other data addon.
local timers = {}
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
C_Map = { GetBestMapForUnit = function() return 1436 end, GetMapInfo = function() end,
    GetPlayerMapPosition = function() end }
function UnitLevel() return 20 end
function UnitFactionGroup() return "Alliance" end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function InCombatLockdown() return false end
Gearwise = { profile = {}, Compare = {
    MayFit = function(_, id) return id == 5191 end,
    Get = function(_, link)
        assert(link == "item:5191")
        return {status = "upgrade", slot = 16, delta = 12, item = {}}
    end,
} }
local result
explorer:StartUpgrades(nil, function(scan) result = scan end)
while #timers > 0 do table.remove(timers, 1)() end
local barb = result.nearby[1]
assert(not result.running and #result.nearby == 1 and barb.name == "Cruel Barb")
assert(barb.mapID == 1436 and barb.source[1] == "dungeon" and barb.source[5]:find("Edwin VanCleef"))
assert(math.abs(barb.x - 0.425) < 0.001 and math.abs(barb.y - 0.717) < 0.001)
print(("Bundled Nearby Upgrades scan passed with %d gear items"):format(count))
