local package = ...
local ns = { db = {}, Theme = {} }
local queued, now, reviewed = {}, 0, 0
local event, writer, setting
local active, completed, ready = { [101] = true }, { [103] = true, [104] = true, [105] = true }, { [101] = true }
local unreadableQuest
local location, tooltipData, itemKind, itemInfoAvailable
local bankAllowed, otherAddon = true, false

local questIDs = { 101, 102, 103, 104, 105, 106, 107 }
local quests = {
    [101] = { name = "Active quest", objectives = { [3] = { { 1 }, { 7 } } } },
    [102] = { name = "Later quest", requiredSourceItems = { 2 }, startedBy = { [3] = { 6 } } },
    [103] = { name = "Complete quest", sourceItemId = 3, objectives = { [3] = { { 7 }, { 8 }, { 9 }, { 13 } } } },
    [104] = { name = "Weekly quest", objectives = { [3] = { { 4 } } }, questFlags = 32768 },
    [105] = { name = "Complete quest with a related item" },
    [106] = { name = "Other faction only", sourceItemId = 11, requiredRaces = 4 },
    [107] = { name = "Use the key", objectives = { [6] = { { 321, "Use the key", 12 } } } },
}
local items = {
    [5] = { relatedQuests = { 103 }, questRewards = { 103 } },
    [11] = { relatedQuests = { 105 } },
    [13] = { teachesSpell = 91 },
}
local function fields(records, id, keys)
    local entry = records[id]
    if not entry then return end
    local result = { n = #keys }
    for i, field in ipairs(keys) do result[i] = entry[field] end
    return result
end
local database = {
    Enum = { raceMaskById = { [1] = 1 } },
    Quest = {
        GetAllIds = function() return questIDs end,
        GetAll = function(id, keys)
            if keys[1] == "startedBy" then reviewed = reviewed + 1 end
            return fields(quests, id, keys)
        end,
    },
    Item = { GetAll = function(id, keys) return fields(items, id, keys) end },
}
function ns:QuestieData() return database end
function ns:Loaded() return otherAddon end
function ns:RegisterFeature(feature) setting = feature end
function ns.Theme:RegisterItemTooltip(callback) writer = callback end
function debugprofilestop() now = now + 0.5; return now end
function CreateFrame()
    return {
        RegisterEvent = function(_, name) assert(name == "PLAYER_LOGIN") end,
        SetScript = function(_, _, fn) event = fn end,
    }
end
C_Timer = { After = function(_, fn) queued[#queued + 1] = fn end }
local function drain()
    while #queued > 0 do table.remove(queued, 1)() end
end

function UnitRace() return "Human", "Human", 1 end
function UnitClass() return "Mage", "MAGE", 8 end
Enum = { ItemClass = { Questitem = 12 }, ItemBind = { Quest = 4 },
    BankType = { Character = 0 }, BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 } }
C_QuestLog = {
    IsOnQuest = function(id) if id ~= unreadableQuest then return active[id] == true end end,
    IsQuestFlaggedCompleted = function(id) return completed[id] == true end,
    ReadyForTurnIn = function(id) return ready[id] == true end,
    IsRepeatableQuest = function() return false end,
    GetTitleForQuestID = function(id) return id == 300 and "New quest" end,
}
C_Item = {
    GetItemInfo = function()
        if itemInfoAvailable == false then return end
        local class = itemKind == "trade" and 7 or (itemKind == "gear" and 4 or 12)
        return "Item", nil, 1, nil, nil, nil, nil, nil, nil, nil, nil, class,
            nil, class == 7 and 0 or 4, nil, nil, class == 7
    end,
    GetItemSpell = function(id) if id == 9 then return "Open portal", 123 end end,
    GetItemLocation = function() return location end,
}
local function bagItem(bag)
    return {
        IsBagAndSlot = function() return true end,
        GetBagAndSlot = function() return bag, 2 end,
    }
end
C_Container = {
    GetContainerItemID = function() return 2 end,
    GetContainerItemQuestInfo = function(_, slot)
        assert(slot == 2)
        if tooltipData.id == 10 then return { isQuestItem = true, questID = 300, isActive = true } end
        return { isQuestItem = itemKind ~= "trade" }
    end,
}
C_Bank = { IsItemAllowedInBankType = function(kind, loc)
    assert(kind == Enum.BankType.Character and loc:IsBagAndSlot())
    return bankAllowed
end }
ItemLocation = { CreateFromBagAndSlot = function(_, bag) return bagItem(bag) end }

local lines
GameTooltip = {
    AddLine = function(_, text) lines[#lines + 1] = text end,
    GetPrimaryTooltipData = function() return tooltipData end,
}
ItemRefTooltip = GameTooltip
local function hover(id, bag, kind, withoutGUID)
    lines, itemKind = {}, kind
    tooltipData = { id = id, guid = bag and not withoutGUID and "Item-1" or nil }
    location = bag and bagItem(bag) or nil
    GameTooltip.GetProcessingTooltipInfo = withoutGUID and function()
        return { getterName = "GetBagItem", getterArgs = { bag, 2 } }
    end
    local headers = 0
    writer(GameTooltip, tooltipData, function() headers = headers + 1 end)
    assert(headers == (#lines > 0 and 1 or 0), "use Mini QoL's shared tooltip header")
    return table.concat(lines, "\n")
end
local function says(text, ...)
    local result = hover(...)
    assert(result:find(text, 1, true), "expected " .. text .. ", saw " .. result)
end

assert(loadfile(package .. "/QuestItems.lua"))("MiniQoL", ns)
assert(setting.get(), "quest item tooltips are enabled by default")
event()
says("Checking QuestieDB", 3, 0)
table.remove(queued, 1)()
assert(reviewed < #questIDs and #queued > 0, "the quest index yields between batches")
drain()
assert(reviewed == #questIDs)

says("Keep in bags", 1, 0)
says("Turn in: Active quest", 1, 0)
says("Retrieve from bank", 1, 6)
says("Bank for later", 2, 0)
says("Bank for later", 2, 0, nil, true)
says("Banked for later", 2, 6)
says("Keep for later", 2)
bankAllowed = false
says("Your character bank can't store it", 2, 0)
bankAllowed = true
says("Can discard", 3, 0)
says("Finished: Complete quest", 3, 0)
says("Bank for later", 4, 0)
assert(hover(5, 0, "trade") == "", "a quest reward is not something the quest needs")
says("Starts Later quest", 6, 0)
says("Keep in bags", 7, 0)
active[101], completed[101] = false, true
says("Can discard", 7, 0)
unreadableQuest = 101
says("Keep until verified", 7, 0)
unreadableQuest = nil
says("Quest use complete", 8, 0, "trade")
says("Quest use complete", 8, 0, "gear")
says("Quest use complete", 9, 0)
says("Quest use complete", 13, 0)
says("New quest", 10, 0)
says("Quest use complete", 11, 0)
says("Bring it for Use the key", 12, 0)
says("Quest use could not be verified", 99, 0)
itemInfoAvailable = false
says("Quest use complete", 3, 0)
itemInfoAvailable = true
assert(hover(99, 0, "trade") == "", "ordinary items stay quiet")

setting.set(false)
assert(hover(3, 0) == "", "the setting suppresses tooltips")
setting.set(true)
otherAddon = true
assert(hover(3, 0) == "", "WayMarker owns the advice when loaded")
otherAddon = false
database = nil
says("Keep in bags", 10, 0)
print("Quest item advice: active and future quests, bank rules, confirmed turn-ins, other item uses, and optional QuestieDB passed")
