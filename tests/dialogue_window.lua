local root = ...
local function equal(actual, expected, label)
    assert(actual == expected, (label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local combat, focus, alt, ctrl, shift, gamepad = false, nil, false, false, false, false
local pending, objects, calls = {}, {}, {}
C_Timer = { After = function(_, callback) pending[#pending + 1] = callback end }
local function flush()
    for _ = 1, 4 do
        local callbacks = pending; pending = {}
        for _, callback in ipairs(callbacks) do callback() end
    end
end
local function record(name, ...)
    calls[#calls + 1] = { name = name, ... }
end
local function last(name)
    for index = #calls, 1, -1 do if calls[index].name == name then return calls[index] end end
end
local function count(name)
    local total = 0
    for _, call in ipairs(calls) do if call.name == name then total = total + 1 end end
    return total
end

---------------------------------------------------------------------------
-- A small stand-in for the game's widgets
---------------------------------------------------------------------------
local methods = {}
-- Setters and other calls whose effect these tests do not read.
local function harmless(key)
    return type(key) == "string" and (key:match("^Set") or key:match("^Enable") or key:match("^Register")
        or key:match("^Add") or key:match("^Start") or key:match("^Stop") or key:match("^Update")
        or key:match("^Play") or key:match("^Clear"))
end
local noop = function() end
local meta = { __index = function(_, key)
    local method = methods[key]
    if method then return method end
    if harmless(key) then return noop end
end }
local function new(kind, name, parent)
    local object = setmetatable({ kind = kind, name = name, parent = parent, shown = true, enabled = true,
        width = 100, height = 20, scripts = {}, hooks = {}, events = {}, scroll = 0, alpha = 1 }, meta)
    objects[#objects + 1] = object
    if name then _G[name] = object end
    return object
end
function methods:SetScript(key, callback) self.scripts[key] = callback end
function methods:GetScript(key) return self.scripts[key] end
function methods:HookScript(key, callback)
    self.hooks[key] = self.hooks[key] or {}
    table.insert(self.hooks[key], callback)
end
function methods:Fire(key, ...)
    if self.scripts[key] then self.scripts[key](self, ...) end
    for _, callback in ipairs(self.hooks[key] or {}) do callback(self, ...) end
end
function methods:SetShown(value)
    value = value and true or false
    if self.shown == value then return end
    self.shown = value
    self:Fire(value and "OnShow" or "OnHide")
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:GetParent() return self.parent end
function methods:SetParent(parent) self.parent = parent end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetEffectiveAlpha() return self.alpha * (self.parent and self.parent:GetEffectiveAlpha() or 1) end
function methods:GetEffectiveScale() return 1 end
function methods:GetFrameLevel() return self.level or 5 end
function methods:SetFrameLevel(level) self.level = level end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetPoint() return unpack(self.point or {}) end
function methods:GetLeft() return self.left or 16 end
function methods:GetTop() return self.top or 900 end
function methods:IsMouseOver() return false end
function methods:IsObjectType(kind) return self.kind == kind end
function methods:SetID(id) self.id = id end
function methods:GetID() return self.id or 0 end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:IsEventRegistered(event) return self.events[event] == true end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:SetTextColor(r, g, b) self.color = { r, g, b } end
function methods:GetStringHeight() return 14 end
function methods:SetTexture(texture) self.texture = texture end
function methods:SetColorTexture(r, g, b, a) self.texture = "color"; self.color = { r, g, b, a } end
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:SetEnabled(value) value = value and true or false; if self.enabled ~= value then self.enabled = value; self:Fire(value and "OnEnable" or "OnDisable") end end
function methods:Enable() self:SetEnabled(true) end
function methods:Disable() self:SetEnabled(false) end
function methods:IsEnabled() return self.enabled end
function methods:Click(button) self:Fire("OnClick", button) end
function methods:EnableKeyboard(value) self.keyboard = value end
function methods:SetPropagateKeyboardInput(value)
    assert(not combat, "Keyboard propagation changed during combat")
    self.propagate = value
end
function methods:SetVerticalScroll(value) self.scroll = value end
function methods:GetVerticalScroll() return self.scroll end
function methods:SetScrollChild(child) self.child = child end
function methods:GetVerticalScrollRange()
    return math.max(0, (self.child and self.child.height or 0) - self.height)
end
function methods:CreateTexture() return new("Texture", nil, self) end
function methods:CreateFontString() return new("FontString", nil, self) end
function methods:CreateMaskTexture() return new("MaskTexture", nil, self) end
function methods:CreateLine() return new("Line", nil, self) end
function methods:CreateAnimationGroup()
    local group = new("AnimationGroup", nil, self)
    group.plays = 0
    function group:Play() self.plays = self.plays + 1 end
    function group:CreateAnimation() return new("Animation", nil, self) end
    return group
end
function CreateFrame(kind, name, parent) return new(kind, name, parent) end
function CreateFont(name) return new("Font", name) end

function InCombatLockdown() return combat end
function GetCurrentKeyBoardFocus() return focus end
function IsAltKeyDown() return alt end
function IsControlKeyDown() return ctrl end
function IsShiftKeyDown() return shift end
InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
C_AddOns = { GetAddOnMetadata = function() return "test" end }
SlashCmdList = {}
UISpecialFrames = {}
SOUNDKIT = { IG_QUEST_LIST_OPEN = 1, IG_QUEST_LIST_CLOSE = 2, IG_QUEST_LIST_SELECT = 3, IG_MAINMENU_OPTION_CHECKBOX_ON = 4 }
function PlaySound(kit) record("PlaySound", kit) end
UIParent = new("Frame", "UIParent")
GameTooltip = new("GameTooltip", "GameTooltip", UIParent)
GameTooltip:Hide()

-- The game's windows and the frame that opens gossip.
CustomGossipFrameManager = new("Frame", "CustomGossipFrameManager", UIParent)
CustomGossipFrameManager:RegisterEvent("GOSSIP_SHOW")
CustomGossipFrameManager:RegisterEvent("GOSSIP_CLOSED")
function CustomGossipFrameManager:HandleOpenEvent(kit) record("BlizzardGossip", kit); GossipFrame:Show() end
GossipFrame = new("Frame", "GossipFrame", UIParent)
GossipFrame:RegisterEvent("QUEST_LOG_UPDATE")
GossipFrame:Hide()
QuestFrame = new("Frame", "QuestFrame", UIParent)
for _, event in ipairs({ "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED",
    "QUEST_ITEM_UPDATE", "QUEST_LOG_UPDATE", "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED" }) do
    QuestFrame:RegisterEvent(event)
end
QuestFrame:SetScript("OnEvent", function(_, event) record("BlizzardQuest", event) end)
QuestFrame:Hide()
-- Another addon listening for gossip is never touched.
local bystander = new("Frame", nil, UIParent)
bystander:RegisterEvent("GOSSIP_SHOW")
function GetFramesRegisteredForEvent() return CustomGossipFrameManager, bystander end

-- Game data the window reads.
local gossip = { text = "Welcome, traveler.", available = {}, active = {}, options = {} }
C_GossipInfo = {
    GetText = function() return gossip.text end,
    GetAvailableQuests = function() return gossip.available end,
    GetActiveQuests = function() return gossip.active end,
    GetOptions = function() return gossip.options end,
    ForceGossip = function() return false end,
    SelectAvailableQuest = function(id) record("SelectAvailableGossipQuest", id) end,
    SelectActiveQuest = function(id) record("SelectActiveGossipQuest", id) end,
    SelectOptionByIndex = function(index) record("SelectOptionByIndex", index) end,
    CloseGossip = function() record("CloseGossip") end,
}
local quest = {}
local function resetQuest()
    quest = { title = "The Lost Ring", text = "Find my ring, $N.", objectives = "Bring back the ring.",
        progress = "Did you find it?", reward = "You found it!", greeting = "I have work for you.",
        choices = {}, rewards = {}, required = {}, money = 0, xp = 0, completable = true, auto = false,
        pvp = false, cost = 0, group = 0, active = {}, available = {} }
end
resetQuest()
local function items(kind) return (kind == "choice" and quest.choices) or (kind == "reward" and quest.rewards) or quest.required end
function GetTitleText() return quest.title end
function GetQuestText() if quest.broken then error("broken quest text") end return quest.text end
function GetObjectiveText() return quest.objectives end
function GetProgressText() return quest.progress end
function GetRewardText() return quest.reward end
function GetGreetingText() return quest.greeting end
function GetNumQuestChoices() return #quest.choices end
function GetNumQuestRewards() return #quest.rewards end
function GetNumQuestItems() return #quest.required end
function GetQuestItemInfo(kind, index)
    local item = items(kind)[index]
    return item.name, item.texture, item.count, item.quality, true, item.id
end
function GetQuestItemLink(kind, index) return "item:" .. items(kind)[index].id end
function GetQuestItemInfoLootType() return 0 end
function GetRewardMoney() return quest.money end
function GetRewardXP() return quest.xp end
function GetQuestMoneyToGet() return quest.cost end
function GetSuggestedGroupSize() return quest.group end
function IsQuestCompletable() return quest.completable end
function QuestGetAutoAccept() return quest.auto end
function QuestFlagsPVP() return quest.pvp end
function GetQuestID() return 77 end
function AcceptQuest() record("AcceptQuest") end
function AcknowledgeAutoAcceptQuest() record("AcknowledgeAutoAcceptQuest") end
function CompleteQuest() record("CompleteQuest") end
function GetQuestReward(choice) record("GetQuestReward", choice) end
function CloseQuest() record("CloseQuest") end
function GetNumActiveQuests() return #quest.active end
function GetActiveTitle(index) return quest.active[index].title, quest.active[index].complete end
function GetActiveQuestID(index) return quest.active[index].id end
function GetNumAvailableQuests() return #quest.available end
function GetAvailableQuestInfo(index) return false, 0, false, false, quest.available[index].id end
function GetAvailableTitle(index) return quest.available[index].title end
function SelectActiveQuest(index) record("SelectActiveQuest", index) end
function SelectAvailableQuest(index) record("SelectAvailableQuest", index) end
function GetCoinTextureString(money) return money .. "c" end
function UnitName(unit) if unit == "npc" then return "Innkeeper Farley" end return "Testplayer" end
function UnitExists(unit) return unit == "npc" end
function UnitGUID() return "Creature-0-1-2-3-295-0" end
function SetPortraitTexture(texture, unit)
    if quest.brokenPortrait then error("broken portrait") end
    texture.portrait = unit
end
local tracked = {}
Gearwise = { Display = {
    Track = function(_, button, kind) tracked[button] = kind end,
    Schedule = function() record("GearwiseSchedule") end,
} }

local ns = { media = "Interface\\AddOns\\MiniQoL\\Media\\" }
for _, file in ipairs({ "Core.lua", "Diagnostics.lua", "Theme.lua", "Dialogue.lua", "DialogueWindow.lua" }) do
    assert(loadfile(root .. "/" .. file))("MiniQoL", ns)
    if file == "Core.lua" then ns:Initialize() end
end
local errors = {}
function geterrorhandler() return function(message) errors[#errors + 1] = message end end
local D, W = ns.Dialogue, ns.DialogueWindow
equal(ns.db.dialogue.window, true, "window on by default")
equal(ns.db.dialogue.look, "parchment", "parchment by default")
D:Initialize()
W:Initialize(); flush()

local function fire(event, ...) W.events:GetScript("OnEvent")(W.events, event, ...); end
local function press(key) W:KeyDown(key); W:KeyUp(key); flush() end
local function shown() return W.frame ~= nil and W.frame:IsShown() end

---------------------------------------------------------------------------
-- Taking over
---------------------------------------------------------------------------
equal(CustomGossipFrameManager:IsEventRegistered("GOSSIP_SHOW"), false, "gossip manager no longer opens the game's window")
equal(CustomGossipFrameManager:IsEventRegistered("GOSSIP_CLOSED"), true, "closing events stay with the game")
for _, event in ipairs({ "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
    equal(QuestFrame:IsEventRegistered(event), false, event .. " taken from QuestFrame")
end
equal(QuestFrame:IsEventRegistered("QUEST_FINISHED"), true, "QUEST_FINISHED left alone")
equal(bystander:IsEventRegistered("GOSSIP_SHOW"), true, "other addons keep their events")
W:Initialize()
equal(#W.muted, 5, "taking over twice records each event once")

---------------------------------------------------------------------------
-- Gossip: quests first, then options in the game's order, each with a key
---------------------------------------------------------------------------
gossip.available = { { title = "Wolves at the Door", questID = 101, questLevel = 6 } }
gossip.active = { { title = "The Lost Ring", questID = 202, isComplete = true } }
gossip.options = { { name = "Let me browse your goods.", orderIndex = 1, gossipOptionID = 55, icon = 132060 },
    { name = "Make this inn your home.", orderIndex = 0, gossipOptionID = 54 } }
fire("GOSSIP_SHOW", "")
assert(shown(), "gossip opens the window")
equal(W.page, "gossip")
equal(W.frame.name.text, "Innkeeper Farley", "speaker's name in the header")
equal(W.frame.portrait.portrait, "npc", "speaker's portrait")
equal(W.input.keyboard, true, "keys are taken while the window is up")
local rows = W.pools.row.items
equal(rows[1].text.text, "Wolves at the Door")
equal(rows[1].chip.text.text, "1", "rows carry their key")
equal(rows[1].tag.text, 6, "quest level shown")
equal(rows[1].badge:IsShown(), true, "on a dark badge on parchment, in the game's colour")
equal(rows[2].badge:IsShown(), false, "no badge without a level")
equal(rows[3].text.text, "Make this inn your home.", "options sorted by the game's order")
equal(rows[4].icon.texture, 132060, "option icon")
press("1"); equal(last("SelectAvailableGossipQuest")[1], 101)
press("2"); equal(last("SelectActiveGossipQuest")[1], 202)
press("NUMPAD3"); equal(last("SelectOptionByIndex")[1], 0, "numpad digits work")
press("4"); equal(last("SelectOptionByIndex")[1], 1)
rows[1]:Click("LeftButton"); equal(count("SelectAvailableGossipQuest"), 2, "rows answer clicks too")
W:KeyDown("SPACE"); equal(W.input.propagate, true, "Space passes through on gossip (jump)"); W:KeyUp("SPACE")
W:KeyDown("W"); equal(W.input.propagate, true, "movement passes through"); W:KeyUp("W")
ctrl = true; press("1"); ctrl = false
equal(count("SelectAvailableGossipQuest"), 2, "modified keys are left alone")
local before = #objects
for _ = 1, 10 do W:Render(false) end
equal(#objects, before, "redrawing reuses rows and text")
press("ESCAPE")
assert(not shown(), "Escape closes the window")
equal(count("CloseGossip"), 1, "and ends the conversation")
equal(W.input.keyboard, false, "keys are let go once closed")
equal(W.input:GetScript("OnKeyDown"), nil, "no keyboard script left behind")
fire("GOSSIP_CLOSED"); flush()
equal(count("CloseGossip"), 1, "the game's own close does not echo")

-- A lone option that asks to be taken straight away skips the window.
gossip.available, gossip.active = {}, {}
gossip.options = { { name = "Show me where I can fly.", orderIndex = 3, selectOptionWhenOnlyOption = true } }
fire("GOSSIP_SHOW", "")
assert(not shown(), "flight master's lone option skips the window")
equal(last("SelectOptionByIndex")[1], 3)
fire("GOSSIP_CLOSED"); flush()

---------------------------------------------------------------------------
-- Gossip to quest, offer, accept
---------------------------------------------------------------------------
gossip.options = { { name = "Anything else?", orderIndex = 0 } }
gossip.available = { { title = "The Lost Ring", questID = 77 } }
quest.choices = { { name = "Ring of Hope", id = 9001, count = 1, quality = 2 }, { name = "Band of Will", id = 9002, count = 1, quality = 3 } }
ITEM_QUALITY_COLORS = { [2] = { r = 0.12, g = 1, b = 0 }, [3] = { r = 0, g = 0.44, b = 0.87 } }
quest.rewards = { { name = "Healing Potion", id = 118, count = 5, quality = 1 } }
quest.money, quest.xp, quest.group = 250, 1450, 3
fire("GOSSIP_SHOW", "")
local opens = W.frame.opening.plays
fire("GOSSIP_CLOSED")
fire("QUEST_DETAIL", 0)
flush()
assert(shown(), "picking a quest keeps the window up")
equal(W.page, "detail")
equal(W.frame.opening.plays, opens, "no second open animation between pages")
equal(W.frame.subtitle.text, "Offers a quest")
equal(W.frame.primary.label.text, "Accept")
equal(W.frame.secondary.label.text, "Decline")
equal(W.frame.primary.chip.text.text, "Space", "Space shown on the button")
equal(W.grids.choice.cells[1].Name.text, "Ring of Hope", "choices listed on the offer")
equal(W.grids.choice.cells[1].chip:IsShown(), false, "offer rewards are not picked")
equal(W.grids.reward.cells[1].Count.text, 5, "stack sizes")
press("1"); equal(W.choice, nil, "digits do nothing on an offer")
W:KeyDown("SPACE"); W:KeyDown("SPACE")
equal(count("AcceptQuest"), 1, "held Space accepts once")
W:KeyUp("SPACE"); flush()
fire("QUEST_FINISHED"); flush()
assert(not shown(), "the window goes when the game closes the quest")
equal(count("CloseQuest"), 0, "without closing it a second time")

-- A PvP quest asks first; Escape backs out of the question only.
quest.pvp = true
fire("QUEST_DETAIL", 0)
press("SPACE")
equal(count("AcceptQuest"), 1, "PvP quest is not accepted at once")
equal(W.frame.secondary.label.text, "Cancel")
press("ESCAPE")
assert(shown() and W.confirm == nil, "Escape cancels the question, not the window")
press("SPACE"); press("SPACE")
equal(count("AcceptQuest"), 2, "confirmed PvP quest is accepted")
quest.pvp = false
-- Quests that accept themselves show Okay and no Decline.
quest.auto = true
fire("QUEST_DETAIL", 0)
equal(W.frame.primary.label.text, "Okay")
equal(W.frame.secondary:IsShown(), false, "no Decline for an automatic quest")
press("SPACE"); equal(count("AcknowledgeAutoAcceptQuest"), 1)
quest.auto = false
W.frame.close:Click("LeftButton")
equal(count("CloseQuest"), 1, "the close button declines")

---------------------------------------------------------------------------
-- Progress and rewards
---------------------------------------------------------------------------
quest.required = { { name = "Lost Ring", id = 5, count = 1, quality = 1 } }
quest.completable = false
fire("QUEST_PROGRESS")
equal(W.frame.subtitle.text, "Quest in progress")
equal(W.frame.primary:IsEnabled(), false, "Continue waits for the quest")
W:KeyDown("SPACE")
equal(W.input.propagate, false, "Space is kept from jumping while the button waits")
W:KeyUp("SPACE")
equal(count("CompleteQuest"), 0)
quest.completable = true
fire("QUEST_PROGRESS")
equal(W.frame.subtitle.text, "Ready to hand in")
press("SPACE"); equal(count("CompleteQuest"), 1)
fire("QUEST_FINISHED")
fire("QUEST_COMPLETE")
flush()
assert(shown() and W.page == "reward", "reward follows Continue in the same window")
equal(W.frame.primary:IsEnabled(), false, "two choices: pick one first")
W:KeyDown("SPACE")
equal(count("GetQuestReward"), 0, "Space does not hand in without a choice")
equal(W.chooseLabel.color[1], W:Look().alert[1], "and points at the choice")
W:KeyUp("SPACE"); flush()
equal(W.chooseLabel.color[1], W:Look().muted[1], "for a moment")
local cell1, cell2 = W.grids.choice.cells[1], W.grids.choice.cells[2]
equal(cell2.chip.text.text, "2", "choices carry keys")
equal(tracked[cell1], "quest", "Gearwise sees the reward cells")
equal(cell1.type, "choice"); equal(cell1:GetID(), 1); equal(cell1.objectType, "item"); equal(cell1.questOffer, true)
-- Quality colours are made for dark windows: on parchment they turn to ink
-- of the same hue, dark enough to read (the bright green did not).
local green, blue = cell1.Name.color, cell2.Name.color
assert(W.Luminance(green) <= W:Look().ink + 0.001 and green[2] > green[1] * 4 and green[2] > 0.25,
    "uncommon reads as a deep green: " .. table.concat(green, ", "))
assert(W.Luminance(blue) <= W:Look().ink + 0.001 and blue[3] > blue[2] and blue[3] > 0.4, "rare as a deep blue")
equal(W.grids.reward.cells[1].Name.color[1], W:Look().text[1], "common items in the page's ink")
equal(tracked[W.grids.reward.cells[1]], "quest")
assert(count("GearwiseSchedule") > 0, "Gearwise asked to look again")
equal(cell1.mark:IsShown(), false, "nothing checked before a choice")
press("2")
equal(W.choice, 2, "digit selects a choice")
-- The choice turns into a dark card with a check, its name in the game's own
-- colour; a tint of the paper was too close to the mouse-over to tell apart.
local look = W:Look()
equal(cell2.mark:IsShown(), true, "the chosen reward is checked")
equal(cell1.mark:IsShown(), false, "and only that one")
equal(cell2.bg.color[1], look.selected[1], "on a dark card")
assert(W.Luminance(look.selected) < 0.02, "the chosen card is dark")
assert(W.Luminance(cell2.Name.color) > 0.1 and cell2.Name.color[3] > 0.8, "its name in the game's bright blue")
assert(W.Luminance(cell1.Name.color) <= look.ink + 0.001, "the others keep the ink")
cell1.IsMouseOver = function() return true end
cell1:Paint()
equal(cell1.mark:IsShown(), false, "the mouse-over is not a check")
assert(cell1.bg.color[1] ~= look.selected[1] and cell1.edge[1].color[1] ~= look.selectedEdge[1],
    "and does not look like the choice")
cell1.IsMouseOver = nil
cell1:Paint()
equal(count("GetQuestReward"), 0, "choosing does not hand in")
equal(W.frame.primary:IsEnabled(), true)
cell1:Click("LeftButton"); equal(W.choice, 1, "clicking selects too")
press("2")
fire("QUEST_ITEM_UPDATE"); flush()
equal(W.choice, 2, "an item loading keeps the choice")
press("SPACE")
equal(last("GetQuestReward")[1], 2, "Space hands in with the choice")
-- One choice is taken without asking; a quest that costs gold asks first.
quest.choices = { { name = "Ring of Hope", id = 9001, count = 1, quality = 2 } }
quest.cost = 1000
fire("QUEST_COMPLETE")
equal(W.choice, 1)
press("SPACE")
equal(count("GetQuestReward"), 1, "gold-costing hand-in asks first")
press("SPACE")
equal(last("GetQuestReward")[1], 1, "and hands in once confirmed")
quest.cost = 0
fire("QUEST_FINISHED"); flush()

---------------------------------------------------------------------------
-- Greeting with several quests
---------------------------------------------------------------------------
quest.active = { { title = "The Lost Ring", complete = true, id = 77 } }
quest.available = { { title = "Wolves", id = 101 }, { title = "Bears", id = 102 } }
fire("QUEST_GREETING")
equal(W.frame.subtitle.text, "Quests")
press("1"); equal(last("SelectActiveQuest")[1], 1, "current quests first")
press("3"); equal(last("SelectAvailableQuest")[1], 2)

---------------------------------------------------------------------------
-- Keys give way
---------------------------------------------------------------------------
focus = {}; W:UpdateKeys()
equal(W.input:GetScript("OnKeyDown"), nil, "typing releases the keys")
focus = nil; W.frame:GetScript("OnUpdate")(W.frame, 0.11)
equal(W.input.keyboard, true, "and they come back")
gamepad = true; W:UpdateKeys(); equal(W.keysOn, false, "gamepad mode keeps its keys"); gamepad = false
StaticPopup1 = new("Frame", "StaticPopup1", UIParent)
W:UpdateKeys(); equal(W.keysOn, false, "a popup takes precedence")
StaticPopup1:Hide(); W:UpdateKeys(); equal(W.keysOn, true)
combat = true; fire("PLAYER_REGEN_DISABLED")
equal(W.input:GetScript("OnKeyDown"), nil, "combat releases keys without touching propagation")
combat = false; fire("PLAYER_REGEN_ENABLED")
equal(W.keysOn, true)
ns.db.dialogue.hints = false; W:Render(false)
equal(W.pools.row.items[1].chip:IsShown(), false, "hints can be hidden")
press("2"); equal(last("SelectAvailableQuest")[1], 1, "keys work without hints")
ns.db.dialogue.hints = true

---------------------------------------------------------------------------
-- Look, size and position
---------------------------------------------------------------------------
equal(W.frame.page.texture, ns.media .. "Dialogue\\Parchment", "parchment page")
ns.db.dialogue.look = "bronze"; W:Apply()
equal(W.frame.page.texture, "color", "bronze page")
ns.db.dialogue.look = "parchment"; W:Apply()
ns.db.dialogue.scale = 1.2; W:Apply()
W.frame.left, W.frame.top = 400.4, 700.6
W.frame.drag:GetScript("OnDragStop")(W.frame.drag)
equal(ns.db.dialogue.position.x, 400); equal(ns.db.dialogue.position.y, 701)
equal(W.frame.point[2], UIParent, "moved window is placed from the saved spot")
W:ResetPosition()
equal(ns.db.dialogue.position, nil, "reset forgets the spot")
equal(W.frame.point[1], "TOPLEFT"); equal(W.frame.point[4], 16)
fire("QUEST_FINISHED"); flush()

---------------------------------------------------------------------------
-- Switching the window off gives the game its windows back
---------------------------------------------------------------------------
fire("GOSSIP_SHOW", "")
ns.db.dialogue.window = false; W:Apply()
assert(not shown(), "switching off closes the window")
equal(CustomGossipFrameManager:IsEventRegistered("GOSSIP_SHOW"), true, "gossip manager has its event back")
equal(QuestFrame:IsEventRegistered("QUEST_DETAIL"), true, "QuestFrame has its events back")
fire("GOSSIP_SHOW", ""); assert(not shown(), "the game's window answers instead")
ns.db.dialogue.window = true; W:Apply()
equal(QuestFrame:IsEventRegistered("QUEST_DETAIL"), false, "and back on")
ns.db.dialogue.enabled = false; W:Apply()
equal(QuestFrame:IsEventRegistered("QUEST_DETAIL"), true, "the module switch releases them too")
ns.db.dialogue.enabled = true; W:Apply()

-- If the game's window opens anyway, it keeps the conversation.
fire("QUEST_DETAIL", 0); assert(shown())
QuestFrame:Show()
assert(not shown(), "this window steps aside for the game's")
fire("QUEST_DETAIL", 0); assert(not shown(), "and does not reopen over it")
QuestFrame:Hide()

---------------------------------------------------------------------------
-- A page that fails to draw is handed to the game
---------------------------------------------------------------------------
quest.broken = true
fire("QUEST_DETAIL", 0)
assert(shown() and W.frame.primary.label.text == "Accept", "an API that errors leaves the rest of the page")
fire("QUEST_FINISHED"); flush()
quest.broken = false
quest.brokenPortrait = true
fire("QUEST_DETAIL", 0)
assert(not shown(), "a failed page does not leave a broken window")
equal(last("BlizzardQuest")[1], "QUEST_DETAIL", "the game's quest window gets the conversation")
equal(QuestFrame:IsEventRegistered("QUEST_DETAIL"), true, "and its events back")
equal(#errors, 1, "the error is reported once")
assert(errors[1]:find("broken portrait"), "with what went wrong")
quest.brokenPortrait = false
fire("GOSSIP_SHOW", ""); assert(not shown(), "the game keeps its windows until a reload")
print("Dialogue window: takeover, gossip, greeting, offers, PvP and gold confirmations, progress, reward choices, Gearwise cells, keys giving way, looks, position, switching off and failure hand-back passed")
