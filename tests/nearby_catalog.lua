-- Load the shipped Explorer files in TOC order, like a fresh installation.
local package = ...
local ns = {}
for line in io.lines(package .. "/MiniQoL.toc") do
    local path = line:gsub("\\", "/"):gsub("%s+$", "")
    if path == "Explorer/Core.lua" or path == "Explorer/Upgrades.lua" or path == "Explorer/SourceDetails.lua"
        or path:match("^Explorer/GearData/.*%.lua$") then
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
assert(explorer:SourceDetails(barb):find("20%% per kill"))

local reputation, side, usable = {}, "Alliance", true
function UnitLevel() return 60 end
function UnitFactionGroup() return side end
function UnitRace() return "Human", "Human", 1 end
C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end }
C_Reputation = { GetFactionDataByID = function(id) return reputation[id] end }
local function scanItem(id, mapID)
    C_Map.GetBestMapForUnit = function() return mapID end
    Gearwise.Compare.MayFit = function(_, itemID) return itemID == id end
    Gearwise.Compare.Get = function(_, link)
        assert(link == "item:" .. id)
        return {status = usable and "upgrade" or "unusable", slot = 16, delta = 12, item = {}}
    end
    explorer:StartUpgrades(nil, function(scan) result = scan end)
    while #timers > 0 do table.remove(timers, 1)() end
    assert(not result.running)
    return result.nearby[1] or result.elsewhere[1]
end
-- Highlander's Plate Girdle carries its own Honored requirement.
assert(not scanItem(20041, 1417), "unknown standing must not qualify")
reputation[509] = { reaction = 5 }
assert(not scanItem(20041, 1417), "Friendly is below Honored")
reputation[509].reaction = 6
assert(scanItem(20041, 1417).source[1] == "vendor")
usable = false
assert(not scanItem(20041, 1417), "an unlocked source cannot qualify unusable gear")
usable = true

-- Rune of Perfection has a purchase requirement at two different vendors.
-- The catalog also lists each of those vendors as a creature dropping it.
reputation[889] = { reaction = 8 }
assert(not scanItem(21566, 1440), "the opposing battleground standing cannot unlock the item")
reputation[890] = { reaction = 5 }
assert(scanItem(21566, 1440).source[5] == "Illiyana Moonblaze")
side = "Horde"
assert(scanItem(21566, 1413).source[5] == "Kelm Hargunth")

-- The Barrens catalog lists the Enriched Seal only as a creature drop.
assert(not scanItem(271903, 1413), "the Horde cannot use the Alliance quartermaster")
side = "Alliance"
reputation[2799] = { reaction = 4 }
assert(not scanItem(271903, 1413), "the catalog's drop entry cannot bypass the purchase requirement")
reputation[2799].reaction = 5
local seal = scanItem(271903, 1413)
assert(seal.source[1] == "vendor" and seal.source[5] == "Bryanna Embreeze")

-- An accepted quest can override its pickup gates. The Abyssal War Beads
-- themselves have no reputation requirement; this quest needs 3000 points.
local rewards = data.items[20695][4]
local questSource
for _, source in ipairs(rewards) do if source[8] == 8348 then questSource = source end end
assert(questSource)
explorer.gear = { items = { [20695] = {"Abyssal War Beads", 60, 63, {questSource}} } }
C_QuestLog.IsQuestFlaggedCompleted = function(id) return id ~= 8348 end
reputation[609] = { currentStanding = 2999 }
assert(not scanItem(20695, 1451))
reputation[609].currentStanding = 3000
assert(scanItem(20695, 1451).source == questSource, "quest gates use points rather than rank")
reputation[609] = nil
local other = {"drop", 1436, 0.4, 0.5, "Another source"}
explorer.gear = { items = { [20695] = {"Abyssal War Beads", 60, 63, {questSource, other}} } }
assert(scanItem(20695, 1451).source == other, "use an eligible alternate when only the quest is locked")

-- Follow a specific chest all the way from the shipped catalog to the price/rate line.
local chestItem = data.items[8125]
local chest
for index, source in ipairs(chestItem[4]) do
    if source[1] == "chest" and source[8] == 153453 then
        chest = source
        explorer.gear = { items = { [8125] = {chestItem[1], chestItem[2], chestItem[3],
            {source}, {chestItem[5][index]}} } }
        break
    end
end
assert(chest and explorer:SourceDetails(scanItem(8125, chest[2])):find("0%.22%% per opening"))
assert(explorer:SourceDetails({source = {"chest"}, rate = nil}) == "Drop chance unknown")
assert(explorer:SourceDetails({source = {"quest"}}) == nil)
assert(explorer:SourceDetails({source = {"dungeon", 1, 0.5, 0.5, "Boss (Dungeon, 12.5%)"}}):find("12%.5%% per kill"))

-- A client base price can be shown before the first visit, including when
-- the vendor was recovered from a misclassified drop. A complete merchant
-- quote then takes precedence only for that character and vendor.
function GetMoneyString(copper) return copper .. " copper" end
assert(explorer:SourceDetails(seal):find("Base coin price  118459 copper", 1, true))
local character = {}
ns.Characters = { current = character }
function UnitCreatureID() return 263569 end
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 271903 end
C_Item = { GetItemInfoInstant = function() return 271903, nil, nil, "INVTYPE_TRINKET", 0, 4 end }
local quote = { name = "Enriched Seal", stackCount = 1, price = 80000, hasExtendedCost = true }
C_MerchantFrame = { GetItemInfo = function() return quote end }
function GetMerchantItemCostInfo() return 2 end
function GetMerchantItemCostItem(_, i)
    if i == 1 then return 123, 3, "|Hitem:1|h[Mark]|h" end
    return 234, 20, nil, "Honor"
end
assert(explorer:RecordMerchantPrices() and not explorer:RecordMerchantPrices())
assert(explorer:SourceDetails(seal) == "Last seen price  80000 copper + 3 Mark + 20 Honor")
quote.price, quote.stackCount = 0, 2
assert(explorer:RecordMerchantPrices())
assert(explorer:SourceDetails(seal) == "Last seen price  3 Mark + 20 Honor for 2")
ns.Characters.current = {}
function GetMerchantItemCostInfo() return 0 end
assert(not explorer:RecordMerchantPrices(), "a partial currency response cannot become a free item")
assert(explorer:SourceDetails(seal):find("Base coin price", 1, true))
ns.Characters.current = character
assert(explorer:SourceDetails({itemID = 271903, source = {"vendor", 1, 0.5, 0.5, "Other", nil, nil, 999}})
    :find("Base coin price", 1, true))
print(("Bundled Nearby Upgrades scan passed with %d gear items"):format(count))
