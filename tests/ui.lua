local root, gearwise = ...
local objects = {}
local methods = {}
function methods:SetScript(key, value) self.scripts[key] = value end
function methods:GetScript(key) return self.scripts[key] end
function methods:HookScript(key, value)
    local before = self.scripts[key]
    self.scripts[key] = function(...) if before then before(...) end; value(...) end
end
function methods:SetShown(value)
    value = not not value
    local previous = self.shown
    self.shown = value
    if value ~= previous and self.scripts[value and "OnShow" or "OnHide"] then
        self.scripts[value and "OnShow" or "OnHide"](self)
    end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return self.shown end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width or 100 end
function methods:GetHeight() return self.height or 280 end
function methods:GetName() return self.name end
function methods:SetText(value)
    self.value = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.value or "" end
function methods:SetFormattedText(format, ...) self:SetText(format:format(...)) end
function methods:SetFont(_, size) self.fontSize = size end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:EnableMouse(enabled) self.mouseEnabled = enabled end
function methods:SetUserPlaced(placed) self.userPlaced = placed end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
function methods:ClearAllPoints() self.point = nil end
function methods:SetEnabled(value) assert(type(value) == "boolean", "UI enabled state must be a boolean"); self.enabled = value end
function methods:SetChecked(value) assert(type(value) == "boolean", "checked must be boolean"); self.checked = value end
function methods:GetChecked() return self.checked end
function methods:SetVerticalScroll(value) self.offset = value end
function methods:GetVerticalScroll() return self.offset or 0 end
function methods:GetFrameLevel() return 1 end
function methods:GetEffectiveScale() return 1 end
function methods:GetCenter() return 1800, 900 end
function methods:RegisterEvent(event)
    self.events = self.events or {}
    self.events[event] = true
end
function methods:GetStringHeight()
    local lines = 1
    for _ in tostring(self.value or ""):gmatch("\n") do lines = lines + 1 end
    return lines * 12
end
function methods:IsMouseOver() return false end
function methods:IsEnabled() return self.enabled ~= false end
function methods:IsVisible() return self.shown end
function methods:SetValue(value) self.sliderValue = value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value, false) end end
function methods:GetValue() return self.sliderValue or 0 end
local noops = { "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetColorTexture", "SetAllPoints", "SetTexture", "SetTexCoord",
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetClampedToScreen", "SetFrameStrata", "SetMovable",
    "RegisterForDrag", "SetHighlightTexture", "SetAutoFocus", "SetMaxLetters", "SetScrollChild",
    "SetAlpha", "StartMoving", "StopMovingOrSizing", "ClearFocus", "SetFocus", "SetFrameLevel", "RegisterForClicks", "SetNormalTexture",
    -- Widgets the themed panel adds: sliders, drawn carets and the plain edit box.
    "SetFontObject", "SetTextInsets", "SetOrientation", "SetObeyStepOnDrag", "SetThumbTexture",
    "SetMinMaxValues", "SetValueStep", "SetThickness", "SetStartPoint", "SetEndPoint",
    "SetVertexColor", "SetRotation", "EnableMouseWheel", "SetClipsChildren", "SetPassThroughButtons",
    -- Module icons, the page head and the pins.
    "SetDesaturated", "SetAtlas", "SetMaxLines", "SetSpacing", "SetHitRectInsets",
    "SetMaxBytes", "SetFading", "HighlightText", "ScrollToBottom" }
for _, name in ipairs(noops) do methods[name] = function() end end
local function object(kind, name, parent)
    local obj = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {} }, { __index = methods })
    if name then _G[name] = obj end
    objects[#objects + 1] = obj
    return obj
end
function CreateFrame(kind, name, parent) return object(kind, name, parent) end
function methods:CreateFontString(name) return object("FontString", name, self) end
function methods:CreateTexture(name) return object("Texture", name, self) end
function methods:CreateLine(name) return object("Line", name, self) end
UIParent, Minimap = object("Frame", "UIParent"), object("Frame", "Minimap")
Minimap:SetSize(200, 200)
function UIParent:GetScale() return self.scale or 0.61 end
function UIParent:SetScale(value)
    assert(not InCombatLockdown(), "scaling the root in combat is blocked")
    assert(not (C_Secrets and C_Secrets.ShouldAurasBeSecret()), "scaling must wait for readable auras")
    assert(not (EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive()), "scaling must wait for Edit Mode")
    self.scale = value
end
UISpecialFrames, SlashCmdList = {}, {}
function UnitName() return "Testplayer" end
function InCombatLockdown() return false end
LOADED = {}
C_AddOns = { GetAddOnMetadata = function() return "test" end, IsAddOnLoaded = function(name) return LOADED[name] == true end,
    GetNumAddOns = function() return 0 end }
Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end }
GameTooltip = { SetOwner = function() end, SetText = function() end, AddLine = function(_, text) tip = text end,
    Show = function() end, Hide = function() end }
function ReloadUI() reloaded = true end
-- The service icon rows are generated from Wayfinder's own category list. The
-- module itself stays unloaded, so the rows render disabled, which is exactly
-- the state the panel has to lay out correctly.
Wayfinder = { CategoryList = { { id = "bank", label = "Bankers" }, { id = "inn", label = "Innkeepers" } } }
-- Gearwise's stat values are declared from its own list, so the real Core and
-- Profiles are loaded. It stays switched off (no saved data) until the end.
local gear = {}
function UnitClass() return CLASS_NAME or "Rogue", CLASS or "ROGUE" end
function UnitLevel() return 60 end
if gearwise then
    MiniQoLRuntime = { order = {}, modules = {}, namespaces = {},
        Execute = function(_, name, chunk) return chunk(name, gear) end }
    for _, file in ipairs({ "Core.lua", "Profiles.lua" }) do
        assert(loadfile(gearwise .. "/" .. file))("Gearwise", gear)
    end
    gear.Compare, gear.Display, gear.Options = { Clear = function() end }, { Schedule = function() end }, {}
    gear.Print = function(text) GEAR_SAID = text end
end
local ns = {}
assert(loadfile(root .. "/Core.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/Menus.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/Theme.lua"))("MiniQoL", ns)
ns:Initialize()
for _, file in ipairs({ "Core", "Search", "Upgrades", "SourceDetails", "Page", "PrepData", "PrepRoute", "PrepPage",
    "Leveling", "LevelingDungeons", "LevelingData", "LevelingPage" }) do
    assert(loadfile(root .. "/Explorer/" .. file .. ".lua"))("MiniQoL", ns)
end
local editModeExit
EventRegistry = { RegisterCallback = function(_, name, callback)
    if name == "EditMode.Exit" then editModeExit = callback end
end }
assert(loadfile(root .. "/Integrations.lua"))("MiniQoL", ns)
EventRegistry = nil
assert(loadfile(root .. "/MovementSpeed.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/QuickBar.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/AIChat.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/Panel.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/Minimap.lua"))("MiniQoL", ns)
-- The Auction House page's own rows, over a stand-in for the auction module.
local auctionMarks, auctionPricing = { a = true, b = true }, { tooltip = true }
local Auctions = { UI = {} }
ns.Auctions = Auctions
function Auctions:Pricing() return auctionPricing end
function Auctions:SettingsChanged() end
function Auctions:PriceDB() return { a = {}, b = {}, c = {} } end
function Auctions:LastScan() return nil end
function Auctions:AuctionMarks() return auctionMarks end
Auctions.MARK_MODIFIERS = { { "ALT", "Alt" }, { "CTRL", "Ctrl" }, { "CTRL-ALT", "Ctrl-Alt" } }
function Auctions:MarkModifier() return ns.db.auctionMarkModifier or "ALT" end
function Auctions:MarkModifierName(modifier)
    for _, option in ipairs(self.MARK_MODIFIERS) do
        if option[1] == (modifier or self:MarkModifier()) then return option[2] end
    end
end
assert(loadfile(root .. "/Auctions/Settings.lua"))("MiniQoL", ns)
ns:CreateMinimapButton()
assert(ns.minimapButton:IsShown(), "minimap button visible by default")
ns:Toggle()
assert(ns.panel:IsShown(), "panel opens")
local L = ns.layout
assert(ns.panel:GetWidth() == L.WIDTH and ns.panel:GetHeight() == L.HEIGHT, "panel dimensions")
for _, page in ipairs(ns.pages) do ns:ShowPage(page.id); assert(ns.db.page == page.id) end

-- Every module has a page, a sidebar entry and a card on the Overview.
assert(ns:Module("auctions") and ns:Module("professions"), "the auction house and professions have module pages")
assert(ns:ModuleWanted(ns:Module("auctions")), "the auction house starts enabled by default")
ns.db.modules.Auctions = false
assert(not ns:ModuleWanted(ns:Module("auctions")), "a saved auction house opt-out is respected")
ns.db.modules.Auctions = true
assert(ns:ModuleWanted(ns:Module("auctions")), "a saved auction house opt-in is respected")
ns.db.modules.Auctions = nil
ns:ShowPage("home")
for _, module in ipairs(ns.modules) do
    assert(ns:Page(module.id) == module, module.id .. " has a page")
    assert(ns.tabs[module.id], module.id .. " is in the sidebar")
    assert(ns.rows["card." .. module.id]:IsShown(), module.id .. " has a card on the Overview")
end
assert(ns.rows["section.group.World"].label:GetText() == "WORLD", "the Overview groups its modules")

-- Search spans every page, grouped by module, and knows the old names.
ns.search:SetText("bank")
assert(ns.rows["section.search.maps"]:IsShown() and ns.rows["section.search.maps"].label:GetText() == "MAPS",
    "results are grouped under their module")
assert(ns.rows["feature.wayfinder.cat.bank"]:IsShown(), "search includes settings outside current page")
assert(ns.headTitle:GetText() == "Search", "the head says it is a search")
local bankSetting = ns.rows["feature.wayfinder.cat.bank"]
local previousMapsTab = ns.db.tabs.maps
assert(bankSetting.jump:IsShown(), "a search result has a link to its original setting")
bankSetting.jump.scripts.OnClick()
assert(ns:Showing("maps") and ns.db.tabs.maps == 4 and bankSetting:IsShown() and not bankSetting.jump:IsShown(),
    "clicking a search result opens the matching tab and setting")
ns.db.tabs.maps = previousMapsTab
ns.search:SetText("working overtime")
ns.search.scripts.OnEnterPressed(ns.search)
assert(ns:Showing("professions") and ns.rows["feature.professions.workingOvertime"]:IsShown(),
    "Enter opens the first matching setting")
ns.search:SetText("wayfinder")
assert(ns.rows["card.maps"]:IsShown(), "a module is found by its old name")
ns.search:SetText("zzzz-no-match")
assert(ns.rows["note.empty"]:IsShown(), "empty search state")

-- Pins
ns:ShowPage("home")
local row = ns.rows["feature.wayfinder.showMinimapServices"]
assert(row:IsShown(), "a default pin is on the Overview")
row.pin.scripts.OnClick()
assert(ns.db.favorites["wayfinder.showMinimapServices"], "favorites persist")

-- The panel's own page
ns:ShowPage("settings")
do
    local scaleToggle = ns.rows["feature.miniqol.uiScaleEnabled"].check
    local scaleRow = ns.rows["feature.miniqol.uiScale"]
    local current = ns.rows["feature.miniqol.uiScaleCurrent"].label
    local scaleEvents
    for _, frame in ipairs(objects) do
        if frame.events and frame.events.PLAYER_LOGIN and not frame.events.ADDON_LOADED then
            scaleEvents = frame
            break
        end
    end
    assert(scaleEvents, "the scale setting watches login")
    local queued, combat, manual = {}, false, "0"
    C_Timer = { After = function(_, fn) queued[#queued + 1] = fn end }
    C_CVar = {
        GetCVar = function(name) return name == "useUiScale" and manual or "0.8" end,
        SetCVar = function() error("Mini QoL must leave Graphics settings alone") end,
    }
    GetDefaultScale = function() return 0.61 end
    InCombatLockdown = function() return combat end
    local function dispatch(event)
        assert(scaleEvents.events[event], event .. " must be registered")
        scaleEvents.scripts.OnEvent(scaleEvents, event)
    end
    local function flush()
        for _, fn in ipairs(queued) do fn() end
        queued = {}
    end
    dispatch("PLAYER_LOGIN")
    assert(not scaleToggle:GetChecked() and #queued == 0, "Blizzard scaling is the default")
    assert(current:GetText() == "Current UI scale: 61%")
    scaleToggle.scripts.OnClick(scaleToggle)
    assert(scaleToggle:GetChecked() and ns.db.uiScale == 0.61, "enable starts at the current scale")
    local slider = scaleRow.control.slider
    slider.scripts.OnMouseDown(slider, "LeftButton")
    slider:SetValue(0.53)
    assert(UIParent:GetScale() == 0.61, "dragging previews without moving the slider")
    slider.scripts.OnMouseUp(slider)
    assert(UIParent:GetScale() == 0.53 and ns.db.uiScale == 0.53, "release saves and applies a scale below 65%")
    assert(current:GetText() == "Current UI scale: 53%")

    UIParent.scale, manual, combat = 0.8, "1", true
    dispatch("UI_SCALE_CHANGED")
    flush()
    assert(UIParent:GetScale() == 0.8, "wait out combat if WoW resets the scale")
    combat = false
    dispatch("PLAYER_REGEN_ENABLED")
    dispatch("UI_SCALE_CHANGED")
    assert(#queued == 1, "coalesce scale updates")
    flush()
    assert(UIParent:GetScale() == 0.53, "reapply the custom scale when safe")
    local editing, secret = true, true
    EditModeManagerFrame = { IsShown = function() return false end, IsEditModeActive = function() return editing end }
    C_Secrets = { ShouldAurasBeSecret = function() return secret end }
    scaleToggle.scripts.OnClick(scaleToggle)
    assert(UIParent:GetScale() == 0.53 and not scaleToggle:GetChecked(), "disabling queues restore during restrictions")
    editing = false
    assert(editModeExit, "watch the native Edit Mode exit callback")
    editModeExit()
    flush()
    assert(UIParent:GetScale() == 0.53, "exiting Edit Mode still waits for readable auras")
    secret = false
    dispatch("ZONE_CHANGED_NEW_AREA")
    flush()
    assert(UIParent:GetScale() == 0.8 and not scaleToggle:GetChecked(), "disable returns to the latest Graphics scale")

    manual = "0"
    scaleToggle.scripts.OnClick(scaleToggle)
    UIParent.scale = 0.61
    editing = true
    dispatch("PLAYER_LOGIN")
    flush()
    assert(UIParent:GetScale() == 0.61, "an active Edit Mode layout defers applying even when its window is hidden")
    editing = false
    editModeExit()
    flush()
    assert(UIParent:GetScale() == 0.53, "login applies the saved custom scale")
    scaleToggle.scripts.OnClick(scaleToggle)
    assert(UIParent:GetScale() == 0.61, "automatic scaling is restored too")

    local height, choices = 1342, {}
    GetPhysicalScreenSize = function() return 2544, height end
    MenuUtil = { CreateContextMenu = function(owner, generate)
        choices = {}
        generate(owner, {
            CreateTitle = function() end,
            CreateRadio = function(_, label, _, selectChoice)
                choices[#choices + 1] = { label = label, choose = selectChoice }
            end,
        })
    end }
    scaleToggle.scripts.OnClick(scaleToggle)
    local preset = ns.rows["feature.miniqol.uiScalePreset"].control
    assert(preset:GetText() == "Choose a preset", "a manual scale has no selected preset")
    preset.scripts.OnClick(preset)
    local exact = 768 / height
    assert(#choices == 3 and choices[1].label:find("Pixel perfect (1:1)", 1, true), "the baseline preset targets 10 px text")
    choices[1].choose()
    assert(math.abs(UIParent:GetScale() - exact) < 1e-8, "1:1 keeps the exact resolution-based scale")
    assert(scaleRow.value:GetText() == "57.23%" and current:GetText():find("10.0 px", 1, true))
    assert(choices[2].label:find("12 px small text", 1, true))
    choices[2].choose()
    assert(math.abs(UIParent:GetScale() - exact * 1.2) < 1e-8, "a text preset reaches the requested pixel size")
    assert(current:GetText():find("12.0 px", 1, true))

    height = 2160
    preset.scripts.OnClick(preset)
    assert(choices[1].label:find("35.56%", 1, true), "recommendations use the new physical height")
    choices[1].choose()
    UIParent.scale = 0.61
    dispatch("PLAYER_LOGIN")
    flush()
    assert(math.abs(UIParent:GetScale() - 768 / height) < 1e-8, "saved presets keep their precision at login")

    height = 768
    preset.scripts.OnClick(preset)
    assert(#choices == 1, "presets outside the available scale range are omitted")
    scaleToggle.scripts.OnClick(scaleToggle)
    C_Timer, C_CVar, GetDefaultScale = nil, nil, nil
    EditModeManagerFrame, C_Secrets = nil, nil
    GetPhysicalScreenSize, MenuUtil = nil, nil
end
-- The themed tick box owns its own state, so a click toggles it and then
-- writes: start from "shown" and one click must hide the button.
local icon = ns.rows["feature.miniqol.icon"].check
icon:SetChecked(true); icon.scripts.OnClick(icon)
assert(icon:GetChecked() == false, "clicking toggles the box")
assert(not ns.minimapButton:IsShown(), "minimap visibility setting")
SlashCmdList.MINIQOL("icon")
assert(ns.minimapButton:IsShown(), "slash command restores hidden icon")
ns.reload.scripts.OnClick()
assert(reloaded, "reload button")

-- /mqol <module> goes straight to its page, by id or by name.
SlashCmdList.MINIQOL("maps"); assert(ns.db.page == "maps", "/mqol maps")
SlashCmdList.MINIQOL("next")
assert(ns:Showing("leveling") and ns.rows["note.nextup.maps"]:IsShown(), "Next Up opens on its Explore tab")
do
    local calls = 0
    local function fallback(id, field) return id .. ":" .. field end
    assert(ns:QuestieFieldReader("Quest", fallback) == fallback, "old QuestieDB keeps its existing lookup")
    GetLibQuestieDB = function(contract, addon)
        assert(contract == 6 and addon == "MiniQoL")
        calls = calls + 1
        return { Quest = { Get = function(id, field) if id == 42 and field == "questLevel" then return 18 end end } }
    end
    local quest = ns:QuestieFieldReader("Quest", fallback)
    assert(quest(42, "questLevel") == 18 and quest(43, "questLevel") == "43:questLevel")
    assert(ns:QuestieFieldReader("Npc", fallback) == fallback and calls == 1, "the public contract is requested once")
    GetLibQuestieDB = function() return nil, "unsupported" end
    assert(ns:QuestieFieldReader("Quest", fallback) == fallback, "an incompatible contract keeps the existing lookup")
    GetLibQuestieDB = nil
end
do
    local original, guide = Wayfinder, ns.Explorer.Leveling
    local origin = { cont = 1, x = 10, y = 10, mapID = 27 }
    local p = { cont = 1, x = 20, y = 30, mapID = 27 }
    local row = { key = "quest:2", ids = { 2 }, kind = "turnin", title = "Report back", step = "Captain",
        xp = 210, rate = 105, trip = 110, work = 10, point = p }
    local place
    Wayfinder = { db = {}, Navigation = {
        GetWaypoint = function() end,
        PlaceSourceWaypoint = function(_, source, _, x, _, _, _, options)
            assert(source == "nextup" and x == p.x and options.focus)
            place = {}
            return place
        end,
        GetSourceWaypoint = function() return place end,
        RemoveWaypoint = function(_, record) assert(record == place); place = nil end,
    } }
    guide.result = { rows = { row }, dungeons = {}, byQuest = { [2] = row }, origin = origin }
    guide.Position = function() return origin end
    ns:Refresh()
    local card = ns.rows["nextup.card.1"]
    assert(card.title:GetText() == "Turn in Report back" and card.metrics:GetText():find("105 XP/min", 1, true))
    card.follow.scripts.OnClick(card.follow)
    assert(place.nextUpIDs[1] == 2 and card.follow:GetText() == "Stop", "a recommendation is actionable from the panel")
    card.follow.scripts.OnClick(card.follow)
    assert(not place and card.follow:GetText() == "Follow", "the panel can stop the recommendation")
    local actualCharacters, contextMenu, request = ns.Characters, ns.ContextMenu, guide.Request
    local player, actions = "first@realm", {}
    ns.Characters = { PlayerKey = function() return player end }
    guide.Request = function() end
    ns.ContextMenu = function(_, generator)
        actions = {}
        generator(nil, {
            CreateTitle = function() end,
            CreateButton = function(_, label, action) actions[label] = action end,
        })
    end
    row.kind = "pickup"
    ns:Refresh()
    card.skip.scripts.OnClick(card.skip, "RightButton")
    actions["Never suggest this quest"]()
    assert(row.hidden and ns.db.nextUpIgnored[player][2] == row.title, "a permanent skip is saved for this character")
    local restore = ns.rows["nextup.controls"].undo
    assert(restore:IsShown(), "the character can restore an ignored quest")
    player = "second@realm"
    ns:Refresh()
    assert(not restore:IsShown(), "other characters do not inherit the ignored quest")
    player = "first@realm"
    ns:Refresh()
    restore.scripts.OnClick(restore)
    actions[row.title]()
    assert(not ns.db.nextUpIgnored[player][2] and not restore:IsShown(), "restoring a quest clears its saved skip")
    ns.Characters, ns.ContextMenu, guide.Request = actualCharacters, contextMenu, request
    guide.result, guide.Position, Wayfinder = nil, nil, original
end
SlashCmdList.MINIQOL("alt mail"); assert(ns.db.page == "altmail", "/mqol alt mail")
-- Alt Mail's two buttons line up on the right, Key bindings straight under
-- Open, and the window Open brings up takes over from this panel rather than
-- landing on top of it.
local openRow, keysRow = ns.rows["feature.mail.altMail"], ns.rows["feature.altmail.keys"]
assert(openRow.width == L.CONTENT_W and keysRow.width == L.CONTENT_W, "both buttons sit at the page's right edge")
assert(openRow.point[2] == 0 and keysRow.point[2] == 0 and keysRow.point[3] == openRow.point[3] - L.ROW_H,
    "Key bindings is straight under Open")
local altMailBefore, opened = ns.AltMail, false
ns.AltMail = { loaded = true, OpenPanel = function() opened = true end }
ns:Render()
openRow.control.scripts.OnClick(openRow.control)
assert(opened and not ns.panel:IsShown(), "opening Alt Mail closes this panel")
ns.AltMail = altMailBefore
SlashCmdList.MINIQOL("Settings"); assert(ns.db.page == "settings", "/mqol settings")
-- A page remembered from before the modules were named still opens, and the
-- old names still work for the modules' own commands.
ns.db.page = "bags"; ns:Initialize(); assert(ns.db.page == "gear", "old page ids carry over")
ns:ShowPage("selling"); assert(ns.db.page == "vendor", "an old page id opens its module")
-- Explore's tools are tabs, opened by their old page ids too.
ns:ShowPage("worldsearch")
assert(ns.db.page == "explore" and ns.db.tabs.explore == 2 and ns:Showing("worldsearch"), "World search is Explore's second tab")
assert(not ns:Showing("nearby"), "and only that tab shows")

-- Tabs: a long module shows one tab of sections at a time.
ns:ShowPage("maps")
assert(ns.tabBar:IsShown() and ns.tabButtons[1].line:IsShown(), "Maps opens on its first tab")
assert(ns.rows["feature.wayfinder.continuousMap"]:IsShown(), "with the map's own settings")
assert(not (ns.rows["feature.wayfinder.cat.bank"] and ns.rows["feature.wayfinder.cat.bank"]:IsShown()), "and not the icons")
ns.tabButtons[4].scripts.OnClick(ns.tabButtons[4])
assert(ns.db.tabs.maps == 4, "the chosen tab is remembered")
assert(ns.rows["feature.wayfinder.cat.bank"]:IsShown() and not ns.rows["feature.wayfinder.continuousMap"]:IsShown(),
    "the Icons tab lists the service icons")
ns:ShowPage("dialogue")
assert(not ns.tabBar:IsShown(), "a short module has no tabs")

-- AI Chat uses the normal slash entry points and the live module switch.
SlashCmdList.MINIQOL("ai")
assert(ns.panel:IsShown() and ns.db.page == "ai")
SlashCmdList.MINIQOL("ask")
assert(ns.AIChat.frame:IsShown() and not ns.panel:IsShown())
local aiModule = ns:Module("ai")
assert(ns:SetModule(aiModule, false) and not ns.AIChat.frame:IsShown())
assert(ns:SetModule(aiModule, true))
ns:ShowPage("dialogue")

-- Module switches. A live built-in (Dialogue) applies at once, and its own
-- switch sits in the head instead of the list.
assert(not (ns.rows["feature.dialogue.enabled"] and ns.rows["feature.dialogue.enabled"]:IsShown()),
    "the switch is not listed as a setting")
assert(ns.rows["feature.dialogue.hints"]:IsShown() and ns.headSwitch:IsShown() and ns.headSwitch:GetChecked(),
    "the head shows Dialogue switched on")
ns.headSwitch.scripts.OnClick(ns.headSwitch)
assert(ns.db.dialogue.enabled == false and ns.headState:GetText() == "Off", "switching it off applies straight away")
assert(ns.rows["feature.dialogue.hints"].check.enabled == false, "and greys out its settings")
assert(ns.rows["notice.state"]:IsShown(), "with a note that says why")
ns.headSwitch.scripts.OnClick(ns.headSwitch)
assert(ns.db.dialogue.enabled == true and not ns.rows["notice.state"]:IsShown(), "and back on")
-- A built-in started at login (Mail) waits for a reload either way.
local mail = ns:Module("mail")
mail.started = true
ns:ShowPage("home")
local card = ns.rows["card.mail"]
assert(card.switch:GetChecked(), "Mail starts switched on")
card.switch.scripts.OnClick(card.switch)
assert(ns.db.modules.Mail == false, "its switch is saved")
assert(ns:ModuleState(mail) == "stopping" and card.detail:GetText() == "Off after reload", "and waits for a reload")
assert(ns:WaitingText():find("Mail off", 1, true) and ns.reload.primary, "the footer asks for one")
card.switch.scripts.OnClick(card.switch)
local waiting = false
for _, module in ipairs(ns:PendingModules()) do waiting = waiting or module == mail end
assert(ns.db.modules.Mail == true and ns:ModuleState(mail) == "on" and not waiting, "turning it back needs none")
-- Explore loads with its files, so it is on already.
assert(ns:ModuleState(ns:Module("explore")) == "on", "Explore runs once its files load")
-- A bundled module missing from this build cannot be switched.
assert(ns.rows["card.maps"].switch.enabled == false, "no switch for a module that is not there")

-- The Quick Bar: Mini QoL's own module, kept at the sidebar's foot by Settings.
local function featureById(id)
    for _, feature in ipairs(ns.features) do if feature.id == id then return feature end end
end
local function setTo(id, value) assert(ns:Write(featureById("quickbar." .. id), value), id) end
local bar = ns.QuickBar
assert(ns.tabs.quickbar.point[1] == "BOTTOMLEFT" and ns.tabs.quickbar.point[3] == ns.tabs.settings.point[3] + L.NAV_H + L.NAV_GAP,
    "the Quick Bar sits at the sidebar's foot, just above Settings")
-- The module list scrolls on its own above the foot, so however many modules
-- there are, none of them runs into Quick Bar and Settings.
local navList = ns.navList
assert(ns.tabs.quickbar.parent == ns.panel and ns.tabs.settings.parent == ns.panel
    and ns.tabs.maps.parent ~= ns.panel and ns.tabs.maps.parent == ns.tabs.home.parent,
    "the foot stays put while the modules share a list")
navList:SetHeight(200)
navList:Scroll(0)
navList.scripts.OnMouseWheel(navList, -1)
assert(navList:GetVerticalScroll() > 0 and navList.thumb:IsShown(), "a list taller than its room scrolls with the wheel")
navList:Scroll(0)
ns:ShowPage("altmail")
assert(navList:GetVerticalScroll() > 0, "opening a page brings its entry into view")
navList:Scroll(10000)
assert(navList:GetVerticalScroll() == navList:Range(), "and the list stops at its end")
navList:SetHeight(2000)
navList:Scroll(0)
assert(not navList.thumb:IsShown(), "a list with room to spare shows no scroll marker")
ns:ShowPage("home")
assert(ns.rows["section.group.Mini QoL"].label:GetText() == "MINI QOL" and ns.rows["card.quickbar"]:IsShown(),
    "and has its card on the Overview")
bar:Start()
local barFrame, widgets = bar.frame, bar.widgets
assert(barFrame:IsShown() and barFrame.point[1] == "TOP", "it shows once started, at the top of the screen")
-- Maps is not running here, so Target Finder steps aside; Alt Mail starts unticked.
for _, id in ipairs({ "settings", "planner", "search", "nearby", "nextup" }) do assert(widgets[id]:IsShown(), id .. " shows") end
assert(not widgets.target:IsShown() and not widgets.altmail:IsShown(), "buttons for modules that are off step aside")
assert(barFrame.width == 5 * 28 + 4 * 4 + 2 * 4 and barFrame.height == 28 + 2 * 4, "five buttons in a row")
assert(widgets.nextup.point[2] == 4 + 4 * 32 and widgets.nextup.point[3] == -4, "laid out left to right")
-- A tool's button opens its page, and a second click closes the panel.
ns.panel:Hide()
widgets.planner.scripts.OnClick(widgets.planner, "LeftButton")
assert(ns:Showing("prep") and ns.db.tabs.explore == 3, "Zone planner opens Explore's third tab")
assert(ns.tabButtons[3].label:GetText() == "Zone planner", "under its new name")
widgets.planner.scripts.OnClick(widgets.planner, "LeftButton")
assert(not ns.panel:IsShown(), "a second click closes it")
widgets.nextup.scripts.OnClick(widgets.nextup, "LeftButton")
assert(ns:Showing("leveling"), "the Next Up button opens its Explore tab")
widgets.nextup.scripts.OnClick(widgets.nextup, "LeftButton")
assert(not ns.panel:IsShown(), "clicking Next Up again closes the panel")
widgets.settings.scripts.OnClick(widgets.settings, "LeftButton")
assert(ns.panel:IsShown(), "the logo opens Mini QoL")
widgets.settings.scripts.OnClick(widgets.settings, "RightButton")
assert(ns.db.page == "quickbar" and ns.panel:IsShown(), "and right-clicked, the Quick Bar's own page")
-- A drag moves the bar and is not also a click.
local search = widgets.search
search.scripts.OnMouseDown(search)
search.scripts.OnDragStart(search)
search.scripts.OnDragStop(search)
search.scripts.OnClick(search, "LeftButton")
assert(ns.db.page == "quickbar", "dragging a button does not press it")
assert(ns.db.quickbar.point[1] == "CENTER", "the bar remembers where it was dropped")
-- Its page: which buttons, the look, when it shows, and where.
local targetRow = ns.rows["feature.quickbar.button.target"]
assert(targetRow:IsShown() and targetRow.check.enabled == false, "Target Finder's row is greyed while Maps is off")
targetRow.scripts.OnEnter(targetRow)
assert(tip and tip:find("Switch Maps on", 1, true), "and says why")
local searchCheck = ns.rows["feature.quickbar.button.search"].check
searchCheck.scripts.OnClick(searchCheck)
assert(not widgets.search:IsShown() and barFrame.width == 4 * 28 + 3 * 4 + 2 * 4, "unticking a button takes it off")
local nextUpCheck = ns.rows["feature.quickbar.button.nextup"].check
nextUpCheck.scripts.OnClick(nextUpCheck)
assert(not widgets.nextup:IsShown() and bar:Get("buttons").nextup == false, "Next Up can be hidden in the Quick Bar settings")
nextUpCheck.scripts.OnClick(nextUpCheck)
assert(widgets.nextup:IsShown(), "Next Up returns when enabled")
setTo("orientation", "vertical")
assert(barFrame.width == 28 + 2 * 4 and barFrame.height == 4 * 28 + 3 * 4 + 2 * 4, "the buttons can stack down")
setTo("backdrop", false)
assert(barFrame.height == 4 * 28 + 3 * 4, "without the backing the bar is just its buttons")
setTo("size", 36)
assert(widgets.settings.width == 36 and widgets.nearby.art.width == 22, "buttons and their glyphs grow together")
local moved = false
barFrame.StartMoving = function() moved = true end
setTo("locked", true)
widgets.planner.scripts.OnDragStart(widgets.planner)
assert(not moved, "a locked bar stays put")
setTo("locked", false)
widgets.planner.scripts.OnDragStart(widgets.planner)
assert(moved, "an unlocked one moves")
assert(ns:Run(featureById("quickbar.reset")) and barFrame.point[1] == "TOP" and ns.db.quickbar.point == nil,
    "Reset puts it back at the top")
bar.inCombat = true
setTo("combat", true)
assert(not barFrame:IsShown(), "it can step aside in combat")
bar.inCombat = false
bar:Apply()
assert(barFrame:IsShown(), "and comes back after")
-- The switch in the page head, and /mqol bar, turn it off and on.
ns:ShowPage("quickbar")
assert(ns.headSwitch:IsShown() and ns.headSwitch:GetChecked(), "the head shows the Quick Bar on")
ns.headSwitch.scripts.OnClick(ns.headSwitch)
assert(ns.db.quickbar.enabled == false and not barFrame:IsShown(), "switching it off hides the bar at once")
assert(ns.rows["feature.quickbar.fade"].check.enabled == false, "and greys out its settings")
SlashCmdList.MINIQOL("bar")
assert(ns.db.quickbar.enabled == true and barFrame:IsShown(), "/mqol bar brings it back")
for key, value in pairs({ orientation = "horizontal", backdrop = true, size = 28, combat = false }) do setTo(key, value) end
setTo("button.search", true)

do
    local current, restricted, tick, timers = 0, false, nil, 0
    function GetUnitSpeed(unit)
        assert(unit == "player")
        return current, 7
    end
    function issecretvalue(value) return restricted and value == current end
    C_Timer = { NewTicker = function(_, callback)
        tick = callback
        timers = timers + 1
        return { Cancel = function() tick = nil end }
    end }

    local module = ns:Module("speed")
    local speed = ns.MovementSpeed
    module.start()
    SlashCmdList.MINIQOL("speed")
    assert(ns:Showing("speed") and not ns.headSwitch:GetChecked(), "the speed page opens with the module off")
    assert(not speed.frame and not tick, "no frame or polling when disabled")
    ns.headSwitch.scripts.OnClick(ns.headSwitch)
    local frame = speed.frame
    assert(ns:ModuleRunning(module) and tick and not frame:IsShown(), "enabling starts polling and hides while still")
    local function set(key, value) assert(ns:Write(featureById("speed." .. key), value), key) end

    current = 7
    tick()
    assert(not frame:IsShown(), "normal run speed is hidden by default")
    current = 14
    tick()
    assert(frame:IsShown() and frame.text:GetText() == "200%" and frame.text.textColor[1] == 1,
        "faster movement shows a plain percentage")
    set("colors", true)
    assert(frame.text.textColor[1] < 1 and frame.text.textColor[2] == 1, "faster movement is green")
    current = 3.535
    tick()
    assert(frame.text:GetText() == "51%" and frame.text.textColor[2] < 1, "slower movement is rounded and orange")
    restricted = true
    tick()
    assert(not frame:IsShown(), "a restricted speed safely hides")
    restricted = false
    current = 7
    set("hideNormal", false)
    assert(frame:IsShown() and frame.text:GetText() == "100%" and frame.text.textColor[2] == 1,
        "normal movement can be shown")
    current = 0
    set("hideStill", false)
    assert(frame:IsShown() and frame.text:GetText() == "0%", "standing still can be shown independently")
    set("hideStill", true)
    set("size", 18)
    assert(frame.text.fontSize == 18 and frame.height == 24 and not frame:IsShown(), "size updates without bypassing filters")

    set("unlocked", true)
    assert(frame:IsShown() and frame.mouseEnabled and frame.preview:IsShown(), "unlock reveals a draggable preview")
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 18, 36)
    frame.GetPoint = function(self) return unpack(self.point) end
    frame.scripts.OnDragStart()
    frame.scripts.OnDragStop()
    assert(ns.db.speed.point[1] == "BOTTOM" and ns.db.speed.point[4] == 36 and frame.userPlaced == false,
        "releasing the drag saves its position in Mini QoL")
    set("unlocked", false)
    assert(not frame.mouseEnabled and not frame.preview:IsShown() and not frame:IsShown(),
        "locking restores the visibility filters and click-through")
    assert(timers == 1, "changing settings keeps one ticker")

    ns.headSwitch.scripts.OnClick(ns.headSwitch)
    assert(not tick and not frame:IsShown(), "turning speed off stops polling")
    speed.db, speed.frame, speed.lastPercent = nil, nil, nil
    ns.db.speed.enabled = true
    module.start()
    frame = speed.frame
    assert(frame.point[1] == "BOTTOM" and frame.point[5] == 36 and frame.text.fontSize == 18,
        "a fresh start restores saved position and size")
    assert(ns:Run(featureById("speed.reset")) and frame.point[1] == "TOP" and ns.db.speed.point == nil,
        "Reset restores the default position")
    assert(ns:SetModule(module, false) and not tick, "the module can be switched off live")
    GetUnitSpeed, issecretvalue, C_Timer = nil, nil, nil
end

-- Marking for auction sits on the Auction House page the way marking for sale
-- sits on the Vendor page: a modifier, a count and a way to clear it.
do
    local function auctionRow(id) return ns.rows["feature.auctions." .. id] end
    local function listed(id) return auctionRow(id) ~= nil and auctionRow(id):IsShown() end
    ns:ShowPage("auctions")
    assert(auctionRow("markModifier"):IsShown() and auctionRow("markModifier").control:GetText() == "Alt",
        "auction marking starts on Alt")
    assert(auctionRow("markHowTo"):IsShown() and auctionRow("markHowTo").label:GetText():find("^Alt %+ right%-click"),
        "the page says how to mark")
    assert(auctionRow("clearMarks").label:GetText() == "2 items marked for auction" and auctionRow("clearMarks").control.enabled,
        "the page counts the marks")
    assert(not listed("markClash"), "no warning while the keys differ from vendor marking")
    assert(ns:Write(featureById("auctions.markModifier"), "CTRL-ALT") and ns.db.auctionMarkModifier == "CTRL-ALT",
        "the modifier is saved for the auction module")
    LOADED.Peddler, ModifierKey = true, "CTRL"
    ns:Render()
    assert(listed("markClash") and auctionRow("markHowTo").label:GetText():find("^Ctrl%-Alt"),
        "keys that include vendor marking's are called out")
    assert(ns:Write(featureById("auctions.markModifier"), "ALT"))
    assert(not listed("markClash"), "and the warning clears once they differ")
    ns.db.auctionMarkModifier, LOADED.Peddler, ModifierKey = nil, nil, nil
    assert(ns:Run(featureById("auctions.clearMarks")) and next(auctionMarks) == nil, "Clear forgets every auction mark")
    ns:Render()
    assert(auctionRow("clearMarks").label:GetText() == "Items marked for auction"
        and not auctionRow("clearMarks").control.enabled, "and the button rests until something is marked")
    assert(ns:Write(featureById("auctions.tooltip"), false) and auctionPricing.tooltip == false,
        "the tooltip prices switch from the page")
end

-- A summary row spans the page with its label worked out at repaint, and
-- labels stop short of their buttons instead of running underneath.
ns:RegisterFeature({ id = "test.summary", page = "mail", group = "Layout", label = "Summary", kind = "action",
    wide = true, primary = true, button = "Edit", text = function() return "3 pieces, 1 slot taken off" end,
    run = function() ranSummary = true end })
ns:RegisterFeature({ id = "test.choice", page = "mail", group = "Layout", label = "Choice", kind = "select",
    controlWidth = 132, choices = { { "a", "A rather long option name" } },
    get = function() return "a" end, set = function() end,
    available = function() return false end, unavailable = "Turn the other setting on first." })
ns:RegisterFeature({ id = "test.plain", page = "mail", group = "Layout", label = "Plain", kind = "action",
    button = "Run", run = function() end })
-- Mail is running, so a greyed row's reason is its own, not the module's.
ns:ShowPage("mail")
local summary = ns.rows["feature.test.summary"]
assert(summary.label:GetText() == "3 pieces, 1 slot taken off", "a row's label can be worked out at repaint")
assert(summary.width == L.CONTENT_W, "a wide action spans the page")
assert(summary.label.width == L.CONTENT_W - L.LABEL_X - L.CONTROL_INSET - L.ACTION_W - 6, "its label stops short of the button")
assert(summary.control.primary, "and its button can lead")
summary.control.scripts.OnClick()
assert(ranSummary, "the wide button runs")
local choice = ns.rows["feature.test.choice"]
assert(choice.control.width == 132 and choice.label.width == L.COL_W - L.LABEL_X - L.CONTROL_INSET - 132 - 6, "selects can be wider")
assert(choice.control.label.width == 132 - 26, "and the value stays inside the button")
assert(choice.label:GetText() == "Choice", "an unavailable row shows its plain label")
choice.scripts.OnEnter(choice)
assert(tip and tip:find("Turn the other setting on first"), "an unavailable setting says why")
assert(ns.rows["feature.test.plain"].label.width == L.COL_W - L.LABEL_X - L.CONTROL_INSET - L.ACTION_W - 6, "plain actions keep clear of their button")
mail.started = nil
local count = #objects
for i = 1, 20 do ns:Render() end
assert(#objects == count, "refresh reuses UI widgets")
-- Stat values: what one point of each stat is worth to the build in use, one
-- row per stat that build weighs.
if gearwise then
    assert(not ns.rows["feature.gearwise.value.agi"] or not ns.rows["feature.gearwise.value.agi"]:IsShown(),
        "no stat values while the module is off")
    LOADED.Gearwise = true
    gear.db = { spec = "auto", mode = "standard" }
    gear.profile = gear.Profiles:Detect()
    ns.db.tabs.gear = 2
    ns:ShowPage("gear")
    local function Row(id) local row = ns.rows["feature.gearwise." .. id]; return row and row:IsShown() and row or nil end
    local agi = Row("value.agi")
    assert(agi, "a rogue can set what Agility is worth")
    assert(Row("value.meleeDPS") and Row("value.rangedDPS"), "and weapon damage, both kinds")
    assert(not Row("value.sp") and not Row("value.defense") and not Row("value.heal"), "but not stats a rogue has no use for")
    assert(Row("values.about").label:GetText():find("Combat Rogue", 1, true), "the list says whose it is")
    assert(agi.label:GetText() == "Agility" and agi.value:GetText() == "2.00", "it starts on the build's own value")
    assert(Row("value.armor").value:GetText() == "0.015", "small values keep their decimals")
    assert(Row("value.meleeDPS").value:GetText() == "8.00", "and quarter steps theirs")
    local reset = Row("values.reset")
    assert(reset.control.enabled == false, "with nothing changed there is nothing to reset")
    -- Dragging the slider sets the value; the row then names the default.
    agi.control.slider:SetValue(3.0000001)
    assert(gear.db.custom.combat.agi == 3, "a dragged value is kept: " .. tostring(gear.db.custom.combat.agi))
    assert(gear.profile.weights.agi == 3 and gear.profile.custom, "and scores with at once")
    assert(agi.label:GetText():find("(default 2)", 1, true), "the row shows what it replaced: " .. agi.label:GetText())
    assert(agi.value:GetText() == "3.00", "beside the new value")
    ns.db.tabs.gear = 1; ns:Render()
    assert(ns.rows["feature.gearwise.status"].label:GetText():find("your values", 1, true), "the build line says the values are yours")
    assert(not agi:IsShown(), "the stat values are on their own tab")
    ns.db.tabs.gear = 2; ns:Render()
    assert(reset.control.enabled == true and reset.label:GetText() == "1 of Combat's values is yours", "and reset counts them")
    reset.control.scripts.OnClick()
    assert(gear.db.custom.combat == nil and gear.profile.weights.agi == 2, "reset puts the build's own back")
    assert(agi.label:GetText() == "Agility" and agi.value:GetText() == "2.00", "on the page as well")
    assert(GEAR_SAID == "Combat is back on its own values.", "and says so")
    -- A drag writes every step at once but leaves repainting the page until
    -- the button comes up, and a repaint never hides a row that stays on the
    -- page: hiding the slider under the mouse would drop the drag.
    local renders, hides, render = 0, 0, ns.Render
    ns.Render = function(...) renders = renders + 1; return render(...) end
    agi:HookScript("OnHide", function() hides = hides + 1 end)
    local slider = agi.control.slider
    slider.scripts.OnMouseDown(slider, "LeftButton")
    slider:SetValue(2.5)
    assert(gear.db.custom.combat.agi == 2.5, "the first step of a drag is kept")
    slider:SetValue(3)
    assert(gear.db.custom.combat.agi == 3, "and every step after it")
    assert(agi.value:GetText() == "3.00", "the row's number follows the thumb")
    assert(renders == 0, "but the page isn't repainted under the mouse")
    agi.control:Apply(2)
    assert(slider:GetValue() == 3, "nor is the thumb pulled back mid-drag")
    slider.scripts.OnMouseUp(slider, "LeftButton")
    assert(renders == 1, "letting go repaints the page")
    assert(agi.label:GetText():find("(default 2)", 1, true), "with what the drag changed")
    ns:Render()
    assert(hides == 0 and agi:IsShown(), "repaints leave rows that stay on the page alone")
    ns.Render = render
    reset.control.scripts.OnClick()
    -- Another class has another list.
    CLASS_NAME, CLASS = "Priest", "PRIEST"
    gear.profile = gear.Profiles:Detect()
    ns:Render()
    assert(Row("value.sp") and Row("value.int") and Row("value.mp5"), "a priest sets spell power, intellect and mana")
    assert(not Row("value.agi") and not Row("value.meleeDPS"), "and is not asked about agility or melee damage")
    GetNumTalents = function(tab) return tab == 2 and 1 or 0 end
    GetTalentInfo = function() return "Spiritual Guidance", 0, 0, 0, 5 end
    gear.db.mode = "leveling"
    gear.profile = gear.Profiles:Detect()
    ns:Render()
    assert(Row("value.spi").value:GetText() == "2.05", "the slider includes the purchased talent")
    assert(Row("value.spi").label:GetText():find("includes talents", 1, true)
        and Row("value.spi").label:GetText():find(("leveling %.3f"):format(2.05 * 1.15), 1, true),
        "the label explains talent and leveling bonuses")
    GetNumTalents, GetTalentInfo = nil, nil
    gear.db.mode = "standard"
    gear.profile = gear.Profiles:Detect()
    -- A pinned value follows the same rule on the Overview.
    ns.db.favorites["gearwise.value.agi"], ns.db.favorites["gearwise.value.sp"] = true, true
    ns:ShowPage("home")
    assert(Row("value.sp") and not Row("value.agi"), "a pinned value only shows for a build that has it")
    ns.db.favorites["gearwise.value.agi"], ns.db.favorites["gearwise.value.sp"] = nil, nil
end

ns:Toggle()
assert(not ns.panel:IsShown(), "panel closes")
print("Panel navigation, modules, tabs, search, favorites, minimap controls and stat values passed")

-- Exercise both new pages through their slash commands using two zones and
-- multiple sources for the same item and NPC.
local timers, now, playerMap = {}, 10, 1
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_Timer.NewTimer = function(delay, fn) C_Timer.After(delay, fn); return {} end
function GetTime() return now end
function UnitFactionGroup() return "Horde" end
local maps = { [1] = { name = "Barrens", mapType = 3 }, [2] = { name = "Durotar", mapType = 3 },
    [3] = { name = "Barrens cave", mapType = 4, parentMapID = 1 } }
C_Map = { GetMapInfo = function(id) return maps[id] end, GetBestMapForUnit = function() return playerMap end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.4, 0.4 end } end }
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return id == 77 end }
local pin
Wayfinder.db = {}
Wayfinder.MapToWorld = function(map, x, y) return 1, map * 1000 + x * 300, y * 300 end
Wayfinder.Navigation = { SetWaypointOnMap = function(_, map, x, y, name) pin = { map, x, y, name } end }
ns.Explorer.loaders.npcs = function()
    return { maps = {
        [1] = { { 20, "inn", 0.5, 0.5, "Innkeeper Byula", "Innkeeper", "Horde" },
                { 21, "inn", 0.3, 0.2, "Innkeeper Test", "Innkeeper", "Alliance" } },
        [2] = { { 20, "inn", 0.4, 0.4, "Innkeeper Byula", "Innkeeper", "Horde" } },
    } }
end
ns.Explorer.loaders.gear = function()
    return { items = {
        [123] = { "Local Blade", 57, 60, { { "vendor", 2, 0.5, 0.5, "Remote Vendor" },
            { "quest", 1, 0.3, 0.3, "Done Quest", 58, nil, 77 }, { "drop", 1, 0.6, 0.6, "Local Mob" } }, { [3] = 1250 } },
        [456] = { "Regional Ring", 58, 62, { { "vendor", 2, 0.5, 0.5, "Remote Vendor" } } },
        [789] = { "Enemy Blade", 57, 60, { { "vendor", 1, 0.5, 0.5, "Enemy Vendor", nil, "Alliance" } } },
    } }
end
SlashCmdList.MINIQOL("find Innkeeper")
local npc = ns.rows["explorer.search.1"]
assert(npc.result.name == "Innkeeper Byula" and npc.result.mapID == 1, "world search prefers local faction matches")
assert(ns.rows["explorer.search.2"].result.mapID == 2 and not ns.rows["explorer.search.3"], "other known spawn maps remain searchable")
npc.waypoint.scripts.OnClick()
assert(pin[1] == 1 and pin[2] == 0.5 and pin[4] == "Innkeeper Byula", "results use Wayfinder's waypoint entry point")
Gearwise = gear
Gearwise.profile = {}
Gearwise.Compare = { Get = function(_, link)
    assert(link ~= "item:789", "excluded faction items must not be scored")
    return { status = "upgrade", slot = link == "item:456" and 12 or 16, percent = 20, delta = 5, item = { icon = 1234 } }
end }
SlashCmdList.MINIQOL("nearby")
while #timers > 0 do table.remove(timers, 1)() end
local nearby = ns.rows["explorer.gear.local.1"].result
assert(nearby.name == "Local Blade" and nearby.source[1] == "drop", "nearby gear retains a viable same-zone source")
assert(ns.rows["explorer.gear.local.1"].terms:GetText():find("12%.5%% per kill"))
assert(ns.rows["explorer.gear.outside.1"].terms:GetText() == "Price unknown")
assert(ns.rows["explorer.gear.outside.1"].result.slot == 11, "a regional fallback combines equivalent ring slots")

-- An equipped item can also be the missing input for a candidate. Deliver
-- both client item events and check that only the waiting comparison runs.
local calls, equippedReady = {}, false
function GetInventoryItemID(_, slot) if slot == 16 then return 555 end end
local compare = gear.Compare.Get
gear.Compare.Get = function(self, link)
    calls[link] = (calls[link] or 0) + 1
    if link == "item:123" and not equippedReady then return { status = "pending" } end
    return compare(self, link)
end
local function drain() while #timers > 0 do table.remove(timers, 1)() end end
local explorer = ns.Explorer
local bagItems = { 9100, 9200 }
C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and #bagItems or 0 end,
    GetContainerItemID = function(_, slot) return bagItems[slot] end,
    GetContainerItemLink = function(_, slot) return "item:" .. bagItems[slot] end }
function GetItemInfoInstant(id) return id, nil, nil, id == 9100 and "INVTYPE_NECK" or "" end
explorer:CancelUpgrades()
ns:Render()
drain()
assert(explorer.scan.pending[123] and #explorer.scan.nearby == 0)
ns:Toggle()
equippedReady = true
explorer:UpgradeItemArrived(555)
explorer:UpgradeItemArrived(555)
drain()
assert(calls["item:123"] == 1, "a closed panel defers pending comparisons")
ns:Toggle()
drain()
assert(calls["item:123"] == 2 and calls["item:456"] == 1, "retry pending gear once without rescanning resolved items")
assert(#explorer.scan.nearby == 1 and not next(explorer.scan.pending))
do
    local events, refresh
    for _, obj in ipairs(objects) do
        if obj.events and obj.events.ITEM_DATA_LOAD_RESULT and obj.events.MERCHANT_SHOW then events = obj end
        if obj.parent == ns.rows["explorer.gear.controls"] and obj.label and obj.label:GetText() == "Refresh" then refresh = obj end
    end
    local function fire(event) events.scripts.OnEvent(events, event) end
    local saved = explorer.scan
    ns:Toggle()
    now, playerMap, bagItems = now + 600, 3, { 9201, 9100 }
    fire("ZONE_CHANGED_INDOORS")
    fire("BAG_UPDATE_DELAYED")
    ns:Toggle()
    assert(explorer.scan == saved and ns.rows["explorer.gear.local.1"].result == saved.nearby[1])
    drain()
    assert(calls["item:123"] == 2 and calls["item:456"] == 1, "time, subzones, supplies and bag sorting preserve results")

    refresh.scripts.OnClick(refresh)
    local interrupted = explorer.scan
    assert(interrupted and interrupted ~= saved, "Refresh starts a new search")
    ns:ShowPage("home")
    drain()
    assert(explorer.scan == interrupted and calls["item:123"] == 2, "the first batch pauses while browsing other pages")
    ns:ShowPage("nearby")
    table.remove(timers, 1)()
    assert(interrupted.checkingElsewhere and calls["item:123"] == 3)
    ns:Toggle()
    drain()
    ns:Toggle()
    drain()
    assert(explorer.scan == interrupted and calls["item:123"] == 3 and calls["item:456"] == 2,
        "reopening resumes the regional phase without repeating local comparisons")

    ns:Toggle()
    bagItems = { 9201 }
    fire("BAG_UPDATE_DELAYED")
    ns:Toggle()
    drain()
    assert(explorer.scan ~= interrupted, "a carried gear change invalidates stored-set comparisons")
    saved = explorer.scan
    ns:Toggle()
    playerMap = 2
    fire("ZONE_CHANGED_NEW_AREA")
    ns:Toggle()
    drain()
    assert(explorer.scan ~= saved and explorer.scan.zone == 2, "a different zone starts a new local search")
    saved = explorer.scan
    ns:Toggle()
    fire("UPDATE_FACTION")
    ns:Toggle()
    drain()
    assert(explorer.scan ~= saved, "reputation changes while hidden invalidate eligibility")
    playerMap, C_Container, GetItemInfoInstant = 1, nil, nil
    explorer:CancelUpgrades()
end

-- The first local pass saw six uncached pieces. If those resolve before the
-- regional batch, it should publish the six locals without touching remote gear.
local items, loaded, remoteReads = {}, false, 0
for id = 1, 7 do
    items[id] = { "Piece " .. id, 58, 60, { { "drop", id == 7 and 2 or 1, 0.5, 0.5, "Mob" } } }
end
explorer.gear = { items = items }
gear.Compare.Get = function(self, link)
    if link == "item:7" then remoteReads = remoteReads + 1 end
    if not loaded then return { status = "pending" } end
    return compare(self, link)
end
SlashCmdList.MINIQOL("nearby")
table.remove(timers, 1)()
assert(explorer.scan.checkingElsewhere)
loaded = true
for id = 1, 6 do explorer:UpgradeItemArrived(id) end
drain()
assert(remoteReads == 0 and #explorer.scan.nearby == 6, "resolved local gear ends the regional fallback")

local rows, total = explorer:Search("innkeeper", "npc", 1)
assert(#rows == 1 and total == 2 and rows[1].mapID == 1, "result limits preserve the count and nearest result")
function UnitFactionGroup() return "Alliance" end
rows, total = explorer:Search("test innkeeper", "npc", 40)
assert(total == 1 and rows[1].name == "Innkeeper Test", "cached text respects faction and unordered search words")
print("World search ranking, faction filtering, gear comparison and waypoint integration passed")

do
    local previousNPCs, previousMap = explorer.npcs, playerMap
    local previousPage, previousTab = ns.db.page, ns.db.tabs.explore
    local oldFaction, oldMoney = UnitFactionGroup, GetMoneyString
    function UnitFactionGroup() return "Horde" end
    function GetMoneyString(value) return value .. " copper" end
    maps[1412], maps[1456] = {name="Mulgore", mapType=3}, {name="Thunder Bluff", mapType=3}
    explorer.npcs, playerMap = nil, 1412
    assert(loadfile(root .. "/Explorer/GearData/World.lua"))("MiniQoL", ns)
    SlashCmdList.MINIQOL("find bag")
    local pages, row = ns.rows["explorer.pages"], ns.rows["explorer.search.1"]
    assert(row.result.itemID == 4496 and row.name:GetText():find("6 slots"))
    assert(row.browse:IsShown() and row.terms:GetText():find("500 copper"))
    local function click(b) assert(b:IsShown()); b.scripts.OnClick(b) end
    click(pages.next)
    local secondPageKey = row.result.key
    assert(row.result.itemID ~= 4496 and pages.status:GetText():find("41"))
    click(pages.prev)
    click(row.browse)
    local sources = ns.rows["explorer.sources"].filters
    assert(pages.back:IsShown() and sources.vendor:IsShown())
    click(sources.vendor)
    assert(row.result.name == "Moorat Longstride" and row.result.sourceRow)
    click(row.waypoint)
    assert(pin[1] == 1412 and pin[4] == "Moorat Longstride")
    click(pages.back)
    click(pages.next)
    assert(row.result.key == secondPageKey)
    SlashCmdList.MINIQOL("find bag thunder bluff")
    click(ns.rows["explorer.search"].filters[6])
    assert(row.result.name == "Pakwa" and row.browse:GetText() == "Stock")
    click(row.browse)
    assert(row.result.itemID == 4496 and row.result.mapID == 1456)
    click(row.browse)
    click(pages.back)
    assert(row.result.mapID == 1456 and pages.back:IsShown())
    click(pages.back)
    assert(row.result.name == "Pakwa" and not pages.back:IsShown())
    SlashCmdList.MINIQOL("find copper ore")
    assert(row.result.itemID == 2770 and row.result.source[1] == "mining")
    click(row.browse)
    assert(not sources.vendor:IsShown())
    click(sources.loot)
    assert(row.result.group == "loot" and pages.next:IsShown())
    click(sources.gather)
    assert(row.result.name == "Copper Vein" and row.result.mapID == 1412)
    click(sources.chest)
    assert(row.result.group == "chest")
    click(sources.all)
    click(pages.back)
    SlashCmdList.MINIQOL("find healing potion")
    click(row.browse)
    click(sources.craft)
    assert(row.result.group == "craft" and row.terms:GetText():find("Skill"))
    click(sources.vendor)
    click(row.browse)
    assert(row.result.source[1] == "vendor" and pages.status:GetText():find("Stock at"))
    click(pages.back)
    click(sources.quest)
    assert(row.result.group == "quest")
    SlashCmdList.MINIQOL("find Outlaw Sabre")
    assert(row.browse:GetText() == "Find item" and not row.waypoint:IsShown())
    click(row.browse)
    assert(row.result.itemID == 16782 and row.waypoint:IsShown())
    click(pages.back)
    assert(row.result.itemID == 16886)
    explorer.npcs, playerMap = previousNPCs, previousMap
    maps[1412], maps[1456] = nil, nil
    UnitFactionGroup, GetMoneyString = oldFaction, oldMoney
    ns.db.page, ns.db.tabs.explore = previousPage, previousTab
    print("World search UI: paging, seller inventory, vendor filter, back navigation and waypoint passed")
end

-- The score stub makes availability and cross-slot ordering independent of
-- stat weights. Gearwise's comparison and tooltip suites exercise the scores.
do
    local level, classID, raceID = 26, 3, 6
    function UnitLevel() return level end
    function UnitClass() return "Hunter", "HUNTER", classID end
    function UnitRace() return "Tauren", "Tauren", raceID end
    function UnitFactionGroup() return "Horde" end
    local function source(id, suggested, group)
        return { "quest", 1, 0.4, 0.5, "Quest", suggested, "Horde", id, 14, {}, group }
    end
    local function drop(zone) return { "drop", zone, 0.5, 0.5, "Mob" } end
    explorer.npcs = { maps = { [1] = { { [8] = {
        { 6129, "Curing the Sick", 14, 14, "Horde", 1024, {}, {}, 32 },
        { 90, "Active", 14, 40, "Horde", 0, {}, {}, 0 },
        { 91, "Chain", 14, 20, "Horde", 0, {}, {}, 0 },
        { 92, "Faction races", 14, 20, "Horde", 0, {}, {}, 178 },
        { 93, "High race bit", 14, 20, "Horde", 0, {}, {}, 2^33 },
        { 94, "Repeatable", 14, 20, "Horde", 0, {}, {}, 0 },
    } } } } }
    explorer.gear = { items = {
        [6469] = { "Venomstrike", 19, 24, { drop(1) } },
        [15866] = { "Veildust Medicine Bag", 0, 15, { source(6129, 14) } },
        [100] = { "Minor gain", 24, 26, { drop(1) } },
        [101] = { "Unlisted item level", 0, 0, { source(90, 40, { 4 }) } },
        [102] = { "Earlier quest", 0, 0, { source(91, 20, { -7 }) } },
        [103] = { "Missing giver record", 0, 0, { source(89, 20) } },
        [104] = { "Alternate drop", 24, 26, { source(6129, 14), drop(2) } },
        [105] = { "Faction quest", 0, 0, { source(92, 20) } },
        [106] = { "Race-specific quest", 0, 0, { source(93, 20) } },
        [107] = { "Repeatable quest", 0, 0, { source(94, 20) } },
    } }
    local log = {
        IsOnQuest = function(id) return id == 90 end,
        IsQuestFlaggedCompleted = function(id) assert(id > 0); return id == 7 or id == 94 end,
        IsRepeatableQuest = function(id) return id == 94 end,
    }
    C_QuestLog = log
    gear.profile = { key = "test", weights = { agi = 1 } }
    gear.Compare.Get = function(_, link)
        local result = { status = "upgrade", slot = 11, delta = 2, percent = 200, item = {} }
        if link == "item:6469" then
            result.delta, result.percent, result.empty, result.effects = 20, nil, true, true
        end
        return result
    end
    local function scan()
        local found = {}
        explorer:CancelUpgrades()
        ns:Render()
        drain()
        for _, group in ipairs({ explorer.scan.nearby, explorer.scan.elsewhere }) do
            for _, item in ipairs(group) do found[item.itemID] = item end
        end
        return found
    end
    local found = scan()
    assert(found[6469] and explorer.scan.nearby[1].itemID == 6469, "an older empty-slot upgrade wins by score gain")
    local row = ns.rows["explorer.gear.local.1"]
    row.scripts.OnEnter(row)
    assert(row.gain:GetText() == "+20.0 score" and tip:find("empty slot") and tip:find("outside the score"))
    assert(not found[15866] and not found[106], "enforce class and race restrictions on the quest")
    assert(found[101] and not found[101].note, "an accepted quest overrides estimated difficulty and prerequisites")
    assert(found[102] and not found[102].note, "check signed group prerequisites by their positive quest ID")
    assert(not found[103] and found[107], "hide unverified quests and allow eligible repeatables")
    local oldScan = explorer.scan
    gear.profile = { key = "test", weights = { agi = 1 } }
    ns:Render()
    assert(explorer.scan == oldScan, "rebuilding identical weights preserves a scan")
    gear.profile = { key = "test", weights = { agi = 2 } }
    ns:Render()
    assert(explorer.scan ~= oldScan, "changing a weight immediately invalidates ranked results")
    drain()
    classID, raceID = 11, 2
    assert(not scan()[15866], "a druid of the wrong race cannot get this quest reward")
    raceID = 6
    assert(scan()[15866], "the eligible druid still sees it")
    raceID = 34
    found = scan()
    assert(found[105] and found[106], "support high race bits and old faction-wide race masks")
    C_QuestLog = nil
    found = scan()
    assert(not found[102], "missing quest APIs must not qualify a reward")
    assert(found[104] and found[104].mapID == 2, "an inaccessible quest cannot hide a reachable alternate drop")
    C_QuestLog = log
    local locked = {}
    for id = 1, 7 do locked[id] = { "Locked reward", 0, 0, { source(91, 20, { 8 }) } } end
    locked[7][4][2] = drop(2)
    locked[7][4][1][6] = 12 -- too old for the ordinary regional index
    locked[8] = { "Distant ring", 24, 26, { drop(2) } }
    explorer.gear = { items = locked }
    found = scan()
    assert(#explorer.scan.nearby == 0 and not found[1], "hide rewards behind unfinished prerequisites")
    assert(found[7] and found[7].mapID == 2 and not found[7].note,
        "six locked sources cannot suppress a usable regional alternate for an older reward")
    local future = source(91, 26)
    future[9] = level + 1
    explorer.gear = { items = { [1] = { "Future reward", 0, 26, { future } } } }
    assert(not scan()[1], "a quest just one level above the character is locked")
end
print("Nearby upgrade level coverage, quest eligibility, score ranking and build changes passed")

-- A set possibility or an unknown proc rate must never turn the individual
-- item into a confirmed upgrade, even when the list needs regional fallback.
explorer.gear = {items = {
    [501] = {"Set chest", 25, 26, {{"drop",1,0.3,0.4,"Mob"}}},
    [502] = {"Proc bow", 25, 26, {{"drop",1,0.3,0.4,"Mob"}}},
}}
gear.Compare.Get = function(_, link)
    return { status = "downgrade", slot = 5, item = {}, delta = -5,
        setPlan = link == "item:501" and 10 or nil, breakEven = link == "item:502" and 1.5 or nil,
        effectNotes = {"Example estimate"} }
end
explorer:CancelUpgrades()
ns:Render()
drain()
assert(#explorer.scan.nearby == 0 and #explorer.scan.elsewhere == 0)
assert(ns.rows["explorer.gear.sets.1"].gain:GetText() == "Set option")
local procRow = ns.rows["explorer.gear.procs.1"]
procRow.scripts.OnEnter(procRow)
assert(procRow.gain:GetText() == "1.50/min" and tip:find("Example estimate"))

-- Exercise the actual slash handler, destination field, async rendering and waypoint.
do
    local prep = explorer.Prep
    SlashCmdList.MINIQOL("prep destination")
    assert(ns.rows["note.prep.provider"].label:GetText():find("Enable Questie"))
    Enum = Enum or {}
    Enum.UIMapType = { Zone = 3 }
    C_Map.GetMapChildrenInfo = function() return { {mapID=2, name="Destination"} } end
    local db, zones = {}, {GetAreaIdByUiMapId=function(_, id) return id end,
        GetAreaIdByName=function() end}
    prep.Provider = function() return db, {ZoneDB=zones} end
    local scanCount = 0
    prep.ScanZone = function(area, tick)
        assert(area == 2)
        scanCount = scanCount + 1
        for i=1,90 do tick() end
        return {}
    end
    debugprofilestop = function() return 0 end
    prep.Character = function() return {} end
    prep.Route = function()
        local place = {area=1, mapID=1, name="Giver", x=0.3, y=0.4}
        return { {kind=1, quest="Incoming quest", label="Pick up", place=place, phase="Before traveling"},
            {kind=3, quest="Incoming quest", label="Turn in", place=place, phase="In the zone"} }, {}, {}
    end
    SlashCmdList.MINIQOL("prep deSti")
    assert(ns:Showing("prep") and ns.rows["note.prep.progress"]:IsShown())
    drain()
    assert(scanCount == 1 and ns.rows["prep.step.1"].title:GetText():find("Pick up"))
    local waypoint = ns.rows["prep.step.1"].pin
    waypoint.scripts.OnClick(waypoint)
    assert(pin[1] == 1 and pin[2] == 0.3 and pin[4]:find("Incoming quest"))
    local itinerary = ns.rows["prep.views"].buttons[2]
    itinerary.scripts.OnClick(itinerary)
    assert(ns.rows["prep.step.1"].title:GetText():find("Turn in"))
    local active, selectedMap, followed, arg
    local task = {key="142:work:2", label="Collect eggs", quest="Incoming quest", kind="objective", progress="2/6"}
    Wayfinder.QuestRoute = {
        Enabled=function() return active end, Destination=function() return selectedMap end,
        Start=function(_, id) active, selectedMap = true, id end,
        Stop=function() active=false end, Status=function() return "1 route stop" end,
        GetView=function() return {mapID=selectedMap, stops={{task=task, point={x=0,y=0}}}} end,
        Click=function(_, key, action) assert(action=="follow"); followed=key end,
        Command=function(_, value) arg=value end,
    }
    Wayfinder.GetMapRect=function() return nil end
    ns:Refresh()
    local start = ns.rows["prep.zone"].route
    start.scripts.OnClick(start)
    assert(active and selectedMap==2 and start:GetText()=="Stop zone route")
    local live = ns.rows["prep.views"].buttons[5]
    live.scripts.OnClick(live)
    local stop = ns.rows["prep.step.1"]
    assert(stop.title:GetText()=="1. Collect eggs" and stop.detail:GetText():find("2/6"))
    stop.pin.scripts.OnClick(stop.pin)
    assert(followed==task.key)
    SlashCmdList.MINIQOL("route why")
    assert(arg=="why")
    start.scripts.OnClick(start)
    assert(not active)
    local edit = ns.rows["prep.zone"].edit
    edit:SetText("no such zone")
    edit.scripts.OnEnterPressed(edit)
    assert(ns.rows["note.prep.message"].label:GetText():find("No matching zone"))
end
