-- Exercise exactly the catalog a fresh install sees. No Outrider, Questie,
-- cached item names or prior visits to merchants.
local root = ...
local ns = {}
for line in io.lines(root .. "/MiniQoL.toc") do
    local file = line:gsub("\\", "/"):gsub("%s+$", "")
    if file == "Explorer/Core.lua" or file == "Explorer/Search.lua" or file == "Explorer/SourceDetails.lua"
        or file:match("^Explorer/GearData/.*%.lua$") then
        assert(loadfile(root .. "/" .. file))("MiniQoL", ns)
    end
end
local E = ns.Explorer
assert(E.loaders.world_items and E.loaders.world_npcs and not E.world_items)
local faction, location = "Horde", 1412
local zones = { [1412]="Mulgore", [1456]="Thunder Bluff", [1454]="Orgrimmar", [1429]="Elwynn Forest",
    [1453]="Stormwind City", [1413]="The Barrens", [1458]="Undercity" }
function UnitFactionGroup() return faction end
function GetMoneyString(value) return value .. " copper" end
C_Map = { GetBestMapForUnit=function() return location end,
    GetMapInfo=function(id) return {name=zones[id] or "Other zone",mapType=3} end,
    GetPlayerMapPosition=function() return {GetXY=function() return 0.45, 0.61 end} end }
local target
Wayfinder = {db={}, MapToWorld=function(map,x,y)
    if map == 1412 or map == 1456 then return 1, x*100, y*100 end
    return 0, x*100, y*100
end, Navigation={SetWaypointOnMap=function(_, ...) target={...} end}}
function InCombatLockdown() return false end
local function find(rows, key, value)
    for _, row in ipairs(rows) do
        if row[key] == value then return row end
    end
    error("missing " .. key .. " " .. tostring(value))
end
local function first(query, kind)
    local rows = E:Search(query, kind or "all", 1)
    return assert(rows[1], "no results for " .. query)
end

assert(first("copper vein mulgore", "node").mapID == 1412)
assert(not E.world_items and not E.gear, "gathering search does not build an item index")
local rows, total = E:Search("bag", "all", 40)
assert(#rows == 40 and total > 40)
local ids = {4496,4498,4497,4499}
local prices = {500,2500,20000,100000}
for i,id in ipairs(ids) do
    local row = rows[i]
    assert(row.itemID == id and row.size == 4+2*i and row.source[1] == "vendor", "standard bags first by capacity")
    assert(E:SourceDetails(row) == "Base coin price  " .. prices[i] .. " copper")
    assert(E.Located(row.mapID, row.x, row.y) and not E.gear, "independent of upgrades")
end
assert(rows[1].mapID == 1412 and rows[1].source[5] == "Moorat Longstride")
local all, n = E:SearchSources(rows[1])
assert(n == rows[1].sourceCount and n > 40)
assert(find(all, "name", "Pakwa").mapID == 1456)
local sellers, count = E:SearchSources(rows[1], "vendor")
assert(count > 10 and count < n)
for _, row in ipairs(sellers) do
    assert(row.source[1] == "vendor" and row.source[7] ~= "Alliance")
end
local huge = first("where can I buy a 12-slot BAG in Thunder Bluff?", "item")
assert(huge.itemID == 4499 and huge.mapID == 1456 and huge.source[5] == "Pakwa")
local similar = E:Search("2 slot bag", "item")
for _, row in ipairs(similar) do assert(row.size ~= 12, "size is a whole number") end
for _, row in ipairs(E:Search("bags 12", "item")) do assert(row.size == 12, "capacity should not match an item ID") end
assert(first("bags 12", "item").itemID == 4499)
assert(first("bags vendor mulgore").name == "Moorat Longstride")
assert(first("vendor bags thunder bluff").name == "Pakwa")
local pakwa = first("12 slot bag Thunder Bluff", "vendor")
assert(pakwa.npcID == 8364 and pakwa.stock and pakwa.detail:find("6/8/10/12", 1, true))
local stock = E:SearchStock(pakwa)
for _,id in ipairs(ids) do assert(find(stock, "itemID", id).source[5] == "Pakwa") end
ns.Characters = { current = {} }
function UnitCreatureID() return pakwa.npcID end
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 4496 end
C_MerchantFrame = { GetItemInfo=function() return {name="Small Brown Pouch",price=475,stackCount=1,hasExtendedCost=false} end }
C_Item = { GetItemInfoInstant=function() return 4496, nil, nil, "INVTYPE_BAG", nil, 1 end }
assert(E:RecordMerchantPrices())
assert(E:SourceDetails(find(stock, "itemID", 4496)) == "Last seen price  475 copper")
assert(E:SourceDetails(rows[1]) == "Base coin price  500 copper", "discounts are per merchant")
local gotri = first("orgrimmar bag merchant", "vendor")
assert(gotri.name == "Gotri" and gotri.mapID == 1454)
local chosen = find(E:SearchSources(huge), "name", "Gotri")
E.Waypoint(chosen)
assert(target[1] == 1454 and target[2] == chosen.x and target[3] == chosen.y and target[4] == "Gotri")
assert(first("Gotri", "item").source[5] == "Gotri")
assert(select(2, E:Search("pakwa orgrimmar bag", "item")) == 0, "never combine two different sellers' terms")
assert(select(2, E:Search("stormwind bag vendor", "all")) == 0)
assert(first("item:4496", "item").itemID == 4496 and first("4496", "item").itemID == 4496)
assert(first("|cff00ff00|Hitem:4499:0:0|h[Huge Brown Sack]|h|r", "item").itemID == 4499)
assert(first("linen bag tailoring", "item").source[1] == "crafted")
local event = first("darkmoon storage box", "item")
assert(event.note == "Event vendor" and not E:SourceDetails(event):find("coin price"))
assert(first("mining pick mulgore", "vendor").stock)
assert(first("linen cloth", "item").itemID == 2589)
local potion = first("healing potion vendor")
assert(potion.name == "Healing Potion" and potion.source[1] == "vendor")
assert(find(E:Search("bag vendor mulgore", "all"), "name", "Kawnie Softbreeze").stock)
assert(first("silverleaf mulgore", "node").mapID == 1412)
assert(first("adult plainstrider", "creature").mapID == 1412)
assert(first("the hunt begins", "quest").mapID == 1412)
assert(first("ragefire chasm", "place").mapID == 1454)
assert(first("innkeeper thunder bluff").name == "Innkeeper Pala")
-- Common, gear, crafting, quest and miscellaneous items use the same search.
local catalog = E.world_items
local named, sourced, packed = 0, 0, 0
for id, record in pairs(catalog.items) do
    named = named + 1
    local result = first("item:" .. id, "item")
    assert(result.itemID == id and result.name == record[1], "item ID failed " .. id)
    if record[4][1] then
        sourced = sourced + 1
    else
        assert(not result.source and not result.mapID and result.detail == "No known source")
    end
    local extra = record[14]
    if extra then
        assert(#extra % 4 == 0)
        for pos = 1, #extra, 4 do
            local a,b,c,d = extra:byte(pos,pos+3)
            local src = assert(catalog.lootSources[(a-35)*91+b-34])
            local rate = assert(catalog.lootRates[(c-35)*91+d-34])
            assert((src[1] == "drop" or src[1] == "dungeon" or src[1] == "rare") and rate >= 0 and rate <= 10000)
            packed = packed + 1
        end
    end
end
assert(named >= 26786 and sourced >= 18581 and packed > 1400000)
assert(first("Hearthstone").itemID == 6948)
assert(first("Venomstrike").source[1] == "dungeon")
assert(first("cooking recipe").entry.class == 9)
assert(first("mounts").entry.class == 15)
assert(first("rogue poison").entry.class == 0)
assert(first("herbs").source[1] == "herbalism")
assert(first("raw greater sagefish").source[1] == "fishing")
assert(first("soul dust").source[1] == "disenchant")
assert(first("fishing pole vendor Mulgore").itemID == 6256)
assert(first("1h swords vendor Mulgore").mapID == 1412)
local bow = catalog.items[first("rare bow").itemID]
assert(bow[2] == 2 and bow[3] == 2 and bow[9] == 3, "item quality, not source rarity")
local boots = catalog.items[first("leather boots level 10").itemID]
assert(boots[2] == 4 and boots[3] == 2 and boots[10] == 8 and boots[11] == 10)
local leather = first("light leather skinning mulgore")
assert(leather.source[1] == "skin" and leather.mapID == 1412)
local copper = first("copper ore mining mulgore")
assert(copper.itemID == 2770 and copper.source[1] == "mining" and copper.mapID == 1412)
local oreSources, oreCount, oreGroups = E:SearchSources(copper)
assert(oreCount == copper.sourceCount and oreGroups.loot and oreGroups.gather and oreGroups.chest)
assert(find(oreSources, "name", "Sparklematic-Wrapped Box").relatedID)
assert(E:SourceDetails(first("copper bar")):find("1 x Copper Ore"))
local saber = first("Outlaw Sabre")
assert(not saber.mapID and saber.relatedID == 16782 and E:SourceDetails(saber):find("Strange Water Globe"))
assert(first("item:" .. saber.relatedID).source[1] == "dungeon")
local bill = find(E:Search("windfury harpy", "item"), "itemID", 4775)
assert(bill.source[5] == "Windfury Harpy" and bill.rate == 2413, "uncapped loot by creature")
assert(first("cracked bill windfury harpy").rate == bill.rate)
local water, arrows = first("refreshing spring water"), first("arrows")
assert(water.itemID == 159 and E:SourceDetails(water) == "Base coin price  25 copper for 5")
assert(arrows.itemID == 2512 and E:SourceDetails(arrows) == "Base coin price  10 copper for 200")
function UnitCreatureID() return arrows.source[8] end
function GetMerchantItemID() return 2512 end
C_MerchantFrame.GetItemInfo = function() return {name="Rough Arrow",price=9,stackCount=200,hasExtendedCost=false} end
assert(E:RecordMerchantPrices() and E:SourceDetails(arrows) == "Last seen price  9 copper for 200")
print("World search verified", named, "named items,", sourced, "with sources,", packed, "packed drops")
location, faction = 1429, "Alliance"
assert(first("bags").mapID == 1429)
assert(first("stormwind bag vendor").name == "Alyssa Griffith")
assert(select(2, E:Search("gotri", "npc")) == 0)
for _,row in ipairs(E:SearchSources(huge)) do assert(row.source[7] ~= "Horde") end
for _,side in ipairs({"Horde","Alliance"}) do
    faction = side
    for _,seller in ipairs(E:Search("vendor", "vendor")) do
        if seller.stock then
            local items, count = E:SearchStock(seller)
            assert(count > 0, "empty stock for " .. seller.name)
            for _,item in ipairs(items) do
                assert(item.source[8] == seller.npcID and item.mapID == seller.mapID and item.source[1] == "vendor")
            end
        end
    end
end
print("World search catalog: four standard bags, slot sizes, stock, prices, all sources, faction, locations and waypoints passed")
