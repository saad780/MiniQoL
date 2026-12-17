local root = ...
local ns = {}
assert(loadfile(root .. "/Theme.lua"))("MiniQoL", ns)
for _, file in ipairs({ "Search", "Fuzzy", "Catalog", "Quests", "Library", "Character", "Window" }) do
    assert(loadfile(root .. "/WorldCodex/" .. file .. ".lua"))("MiniQoL", ns)
end
local codex = ns.WorldCodex
local timers, delayed, callbacks = {}, {}, {}
C_Timer = { After = function(seconds, callback)
    local queue = seconds < 1 and timers or delayed
    queue[#queue + 1] = callback
end }
local function flush()
    while #timers > 0 do table.remove(timers, 1)() end
end

local function entity(rows, ids)
    return { Get = function(id, key) return rows[id] and rows[id][key] end, GetAllIds = function() return ids end }
end
local library = {
    Quest = entity({
        [37] = { name = "River Patrol", questLevel = 14, requiredLevel = 10, zoneOrSort = 12,
            startedBy = { { 4 } }, finishedBy = { nil, { 5 } }, objectivesText = { "Collect two scales." },
            objectives = { { { 6 } }, nil, { { 7 } } }, reputationReward = { { 34, 250 } }, childQuests = { 38 } },
        [38] = { name = "The Captain Returns", questLevel = 15, startedBy = { nil, nil, { 9 } } },
    }, { 37, 38 }),
    Npc = entity({ [4] = { name = "Captain Vale", spawns = { [12] = { { 0, 0 }, { 46, 69 } } } },
        [6] = { name = "River Drake", spawns = { [12] = { { 42, 71 } } } } }),
    Object = entity({ [5] = { name = "Captain's Ledger", spawns = { [12] = { { 51, 18 } } } } }),
    Item = entity({ [7] = { name = "Drake Scale", npcDrops = { 6 } }, [8] = { name = "Patrol Ring", questRewards = { 37 } },
        [9] = { name = "Sealed Orders", npcDrops = { 6 } } }, { 7, 8, 9 }),
    Support = { Get = function(name)
        if name == "QuestXP" then return { db = { [37] = { 14, 900 } } } end
        return { private = { areaIdToUiMapId = "return {[12] = 1429}" } }
    end },
}
function ns:QuestieData() return library end
function ns:ModuleOn() return not self.off end
function ns:Print(msg) error(msg) end
C_Map = { GetBestMapForUnit = function() return 1429 end,
    GetMapInfo = function(id) if id == 1429 then return { name = "Elwynn Forest" } end end }
local exact, requests = false, 0
C_QuestLog = { RequestLoadQuestByID = function(id) assert(id == 37); requests = requests + 1 end }
function HaveQuestRewardData(id) return exact and id == 37 end
function GetQuestLogRewardXP(id) return id == 37 and exact and 1000 or 0 end
function GetQuestLogRewardMoney(id) return id == 37 and exact and 275 or 0 end
function GetNumQuestLogRewards(id) return exact and id == 37 and 1 or 0 end
function GetNumQuestLogChoices(id) return exact and id == 37 and 1 or 0 end
function GetQuestLogRewardInfo(index, id) if exact and index == 1 and id == 37 then return "Patrol Ring", nil, 1, 2, true, 8 end end
function GetQuestLogChoiceInfo(index, id) if exact and index == 1 and id == 37 then return "Heirloom", nil, 2, 2, true, 9 end end
function GetFactionInfoByID(id) if id == 34 then return "Patrol" end end
C_QuestInfoSystem = { GetQuestRewardSpells = function(id) if exact and id == 37 then return { 51 } end end,
    GetQuestRewardSpellInfo = function(id, spell) if id == 37 and spell == 51 then return { name = "Patrol Whistle" } end end }

local function has(lines, text)
    for _, row in ipairs(lines) do
        if row.text:find(text, 1, true) then return row end
    end
    error("missing " .. text)
end

local binding, combat = "TERMINAL_TOGGLE", false
function GetBindingAction(key) assert(key == "`"); return binding end
function InCombatLockdown() return combat end
function ClearOverrideBindings(owner) owner.action = nil end
function SetOverrideBinding(owner, priority, key, action)
    assert(priority and key == "`"); owner.action = action
end
function GetTime() return 10 end
tinsert, UISpecialFrames = table.insert, {}

local methods = {}
local noop = function() end
local function widget(name)
    local control = setmetatable({ name = name, shown = true, scripts = {}, hooks = {} }, { __index = function(_, key)
        return methods[key] or noop
    end })
    if name then _G[name] = control end
    return control
end
function methods:SetScript(event, fn) self.scripts[event] = fn end
function methods:HookScript(event, fn) self.hooks[event] = fn end
function methods:SetShown(value)
    local changed = self.shown ~= not not value
    self.shown = not not value
    local script = self.scripts[value and "OnShow" or "OnHide"]
    if changed and script then script(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return self.shown end
function methods:GetName() return self.name end
function methods:RegisterEvent(event) callbacks[event] = self end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:GetWidth() return rawget(self, "width") or 900 end
function methods:GetHeight() return rawget(self, "height") or 600 end
function methods:CreateTexture() return widget() end
function methods:CreateFontString() return widget() end
function methods:GetHighlightTexture() return widget() end
function methods:IsEnabled() return true end
function methods:IsMouseOver() return false end
function methods:SetText(value)
    self.value = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return rawget(self, "value") or "" end
function methods:GetStringHeight() return 14 end
function methods:GetVerticalScrollRange() return 200 end
function methods:GetVerticalScroll() return rawget(self, "scroll") or 0 end
function methods:SetVerticalScroll(value) self.scroll = value end
UIParent = widget("UIParent")
function CreateFrame(_, name) return widget(name) end

local rows, loading = codex:Search("river patrol", "quests", 20)
assert(loading and #rows == 0, "first search schedules the index")
flush()
rows, loading = codex:Search("rvrptrl", "quests", 20)
assert(not loading and rows[1].questID == 37, "Terminal fuzzy scoring reaches the quest index")
assert(codex:Search("#37", "all", 20)[1].questID == 37)
assert(codex:Search("|cffffff00|Hquest:38:15|h[The Captain Returns]|h|r", "all", 20)[1].questID == 38)
assert(#codex:Search("river patrol", "item", 20) == 0, "item scope excludes quest matches")

local row = rows[1]
local meta, details, source = codex:QuestDetails(row)
assert(source == "QuestieDB" and meta:find("Level 14", 1, true) and meta:find("Requires level 10", 1, true))
assert(has(details, "Captain Vale").point.x == 0.46)
assert(has(details, "Captain's Ledger").point.mapID == 1429)
assert(has(details, "Collect two scales."))
assert(has(details, "Collect Drake Scale").link.itemID == 7)
assert(has(details, "Drops from River Drake").point.y == 0.71)
assert(has(details, "900 base XP"))
assert(has(details, "+250 reputation"))
assert(has(details, "Follow-up · The Captain Returns").link.questID == 38)
assert(requests == 1)
flush()
local _, offline = codex:QuestDetails(row)
assert(has(offline, "Recorded reward · Patrol Ring").link.itemID == 8)
assert(requests == 1, "refreshing a selected quest does not repeat the game request")

codex:Start()
local events = callbacks.QUEST_DATA_LOAD_RESULT
assert(events.action == "MINIQOL_WORLDCODEX" and binding == "TERMINAL_TOGGLE")
codex:Open("quest:37")
assert(MiniQoLWorldCodexFrame:IsShown() and MiniQoLWorldCodexFrame.detailTitle:GetText() == "River Patrol")
exact = true
events.scripts.OnEvent(events, "QUEST_DATA_LOAD_RESULT", 37, true)
local _, live = codex:QuestDetails(row)
assert(has(live, "1000 XP (game)"))
assert(has(live, "2s 75c"))
assert(has(live, "Guaranteed · Patrol Ring").link.itemID == 8)
assert(has(live, "Choose · Heirloom ×2"))
assert(has(live, "Spell · Patrol Whistle"))
codex:Toggle()
assert(not MiniQoLWorldCodexFrame:IsShown())
codex:Open("recipe:25704")
local window = MiniQoLWorldCodexFrame
assert(window.detailTitle:GetText() == "Smoked Sagefish")
local reagent
for _, line in ipairs(window.detailLines) do
    if line:IsShown() and line.data.link and line.data.link.itemID == 21071 then reagent = line.link end
end
assert(reagent and reagent:IsShown(), "Recipe reagents link to their item entries in the window")
reagent.scripts.OnClick(reagent)
assert(window.detailTitle:GetText() == "Raw Sagefish")
window.back.scripts.OnClick(window.back)
assert(window.detailTitle:GetText() == "Smoked Sagefish")
codex:Toggle()
binding = "TOGGLEWORLDMAP"
events.scripts.OnEvent(events, "UPDATE_BINDINGS")
assert(rawget(events, "action") == nil, "a custom keybinding is respected")
binding, combat = "TERMINAL_TOGGLE", true
events.scripts.OnEvent(events, "UPDATE_BINDINGS")
assert(rawget(events, "action") == nil)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(events.action == "MINIQOL_WORLDCODEX")

local explorer = { loaded = true, Search = function(_, _, kind)
    if kind == "quest" then return {} end
    return { { key = "item:17", name = "Explore Fixture Token", itemID = 17, rank = 0 } }
end }
ns.Explorer = explorer
assert(codex:Search("explore fixture token", "item", 20)[1].itemID == 17, "World Search results are reused")
library = nil
C_QuestLog.GetNumQuestLogEntries = function() return 1 end
C_QuestLog.GetInfo = function() return { questID = 19, title = "Armed for Battle" } end
assert(codex:Search("armed", "quests", 20)[1].questID == 19, "quest log fallback without QuestieDB")
print("World Codex search, quest details, reward fallback, window and key binding passed")
