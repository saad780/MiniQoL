local _, ns = ...
local T = ns.Theme

-- The Quick Bar: a small strip of buttons the player places anywhere on
-- screen, for Mini QoL itself and the tools people reach for most. Each
-- button belongs to a module and steps aside while that module is off.
local QuickBar = {}
ns.QuickBar = QuickBar

local PAGE = "quickbar"
local DEFAULTS = {
    enabled = true, orientation = "horizontal", size = 28, spacing = 4, backdrop = true,
    fade = false, combat = false, locked = false,
}
local DEFAULT_BUTTONS = {
    settings = true, target = true, planner = true, search = true, nearby = true, nextup = true, altmail = false,
}
local DEFAULT_POINT = { "TOP", "TOP", 0, -14 }
local PAD, FADED = 4, 0.35

local function Shown(frame) return frame ~= nil and frame:IsShown() and true or false end
local function MapsOn() return Wayfinder ~= nil and Wayfinder.db ~= nil and Wayfinder.TargetFinder ~= nil end
local function ExploreOn() return ns.Explorer ~= nil and ns.Explorer.loaded == true end
local function AltMailOn() return ns.AltMail ~= nil and ns.AltMail.loaded == true end
local function Finder() return MapsOn() and Wayfinder.TargetFinder.window or nil end
local function AltMailWindow() return AltMailOn() and MiniQoLAltMailPanel or nil end

-- Mini QoL's windows all open in the middle of the screen, so whatever the
-- bar opens closes the others first rather than landing on top of them.
local function CloseWindows(keep)
    if keep ~= "panel" and ns.panel then ns.panel:Hide() end
    if keep ~= "finder" and Shown(Finder()) then Finder():Hide() end
    if keep ~= "altmail" and Shown(AltMailWindow()) then AltMailWindow():Hide() end
end

-- A page of the panel, or one of Explore's tabs: a second click on the page
-- already showing closes the panel.
local function OpenPage(id)
    if ns:Showing(id) then ns.panel:Hide(); return end
    CloseWindows("panel")
    ns:ShowPage(id)
end

-- In bar order. `module` names the module a button needs; `ready` says
-- whether it is running in this session.
QuickBar.buttons = {
    { id = "settings", label = "Mini QoL", logo = true,
      tooltip = "Opens the Mini QoL panel where you left it.",
      click = function(mouse)
          if mouse == "RightButton" then OpenPage(PAGE)
          elseif ns.panel and ns.panel:IsShown() then ns.panel:Hide()
          else CloseWindows("panel"); ns:Toggle() end
      end,
      active = function() return Shown(ns.panel) end },
    { id = "target", label = "Target Finder", glyph = "Target", module = "maps", ready = MapsOn,
      tooltip = "Search for nearby mobs and objects by name, and track them on the map and minimap.",
      click = function()
          if Shown(Finder()) then Finder():Hide(); return end
          CloseWindows("finder")
          Wayfinder.TargetFinder:Open()
      end,
      active = function() return Shown(Finder()) end, window = Finder },
    { id = "planner", label = "Zone planner", glyph = "Planner", module = "explore", ready = ExploreOn, page = "prep",
      tooltip = "Plans the quests for a zone before you travel there, then routes them stop by stop." },
    { id = "search", label = "World search", glyph = "Search", module = "explore", ready = ExploreOn, page = "worldsearch",
      tooltip = "Searches the world's NPCs, quests, items and places." },
    { id = "nearby", label = "Nearby upgrades", glyph = "Upgrade", module = "explore", ready = ExploreOn, page = "nearby",
      tooltip = "Gear upgrades from the vendors, quests and drops around you." },
    { id = "nextup", label = "Next Up", glyph = "NextUp", module = "explore", ready = ExploreOn, page = "leveling",
      tooltip = "Compare nearby quests, turn-ins and other ways to earn XP." },
    { id = "altmail", label = "Alt Mail", glyph = "Mail", module = "altmail", ready = AltMailOn,
      tooltip = "Who each mail group goes to, and the stacks marked for them.",
      click = function()
          if Shown(AltMailWindow()) then AltMailWindow():Hide(); return end
          CloseWindows("altmail")
          ns.AltMail.OpenPanel()
      end,
      active = function() return Shown(AltMailWindow()) end, window = AltMailWindow },
}

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
function QuickBar:DB()
    if not ns.db then return nil end
    local db = ns.db.quickbar
    if type(db) ~= "table" then db = {}; ns.db.quickbar = db end
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if type(db.buttons) ~= "table" then db.buttons = {} end
    for key, value in pairs(DEFAULT_BUTTONS) do
        if db.buttons[key] == nil then db.buttons[key] = value end
    end
    return db
end

function QuickBar:Get(key) local db = self:DB(); return db and db[key] end

function QuickBar:Set(key, value)
    self:DB()[key] = value
    self:Apply()
end

function QuickBar:Ready(spec)
    return not spec.ready or spec.ready() == true
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local GLYPH_COLOR = { 0.93, 0.78, 0.43 }
local GLYPH_HOT = { 1, 0.93, 0.72 }
local ACTIVE_BG = { 0.21, 0.165, 0.08, 0.95 }

function QuickBar:PaintButton(widget)
    local spec = widget.spec
    local active = spec.active and spec.active() or (spec.page ~= nil and ns:Showing(spec.page))
    widget:SetBackdropColor(T.Color(active and ACTIVE_BG or T.BG_CARD))
    widget:SetBackdropBorderColor(T.Color(active and T.GOLD or widget.hot and T.BORDER_HI or T.BORDER))
    if not spec.logo then widget.art:SetVertexColor(T.Color(widget.hot and GLYPH_HOT or GLYPH_COLOR)) end
    widget.art:SetPoint("CENTER", 0, widget.down and -1 or 0)
end

-- Repaints which button is lit. The panel calls it after every repaint, and
-- the windows the bar opens call it as they show and hide.
function QuickBar:Paint()
    if not self.frame then return end
    for _, spec in ipairs(self.buttons) do
        local window = spec.window and spec.window()
        if window and not window.miniQoLQuickBar then
            window.miniQoLQuickBar = true
            window:HookScript("OnShow", function() self:Paint() end)
            window:HookScript("OnHide", function() self:Paint() end)
        end
        self:PaintButton(self.widgets[spec.id])
    end
end

function QuickBar:ShowTip(widget)
    local spec = widget.spec
    -- Below the bar near the top of the screen, above it lower down.
    local _, y = self.frame:GetCenter()
    local high = y and UIParent:GetHeight() and y > UIParent:GetHeight() / 2
    GameTooltip:SetOwner(widget, high and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
    GameTooltip:SetText(spec.label, T.Color(T.GOLD))
    GameTooltip:AddLine(spec.tooltip, 0.82, 0.80, 0.76, true)
    if spec.logo then GameTooltip:AddLine("Right-click for the Quick Bar's settings.", 0.82, 0.80, 0.76, true) end
    if not self:Get("locked") then GameTooltip:AddLine("Drag to move the bar.", 0.6, 0.58, 0.55) end
    GameTooltip:Show()
end

function QuickBar:Hover(on)
    self.hovered = on
    self:ApplyAlpha()
end

function QuickBar:ApplyAlpha()
    if self.frame then self.frame:SetAlpha(self:Get("fade") and not self.hovered and FADED or 1) end
end

function QuickBar:StartMoving()
    if self:Get("locked") then return end
    self.frame:StartMoving()
end

function QuickBar:StopMoving()
    self.frame:StopMovingOrSizing()
    -- The bar keeps its own place; the game's layout cache must not.
    if self.frame.SetUserPlaced then self.frame:SetUserPlaced(false) end
    local point, _, relativePoint, x, y = self.frame:GetPoint()
    self:DB().point = { point, relativePoint, x, y }
end

function QuickBar:Place()
    local saved = self:Get("point")
    if type(saved) ~= "table" or #saved ~= 4 then saved = DEFAULT_POINT end
    self.frame:ClearAllPoints()
    self.frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
end

function QuickBar:ResetPosition()
    self:DB().point = nil
    if self.frame then self:Place() end
end

function QuickBar:CreateButton(spec)
    local button = CreateFrame("Button", nil, self.frame, "BackdropTemplate")
    button.spec = spec
    T:Chrome(button, T.BG_CARD, T.BORDER)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local art = button:CreateTexture(nil, "ARTWORK")
    button.art = art
    if spec.logo then
        art:SetTexture(ns.logo)
        art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        art:SetTexture(ns.media .. "Glyphs\\" .. spec.glyph)
    end
    button:SetScript("OnMouseDown", function(widget)
        widget.dragged, widget.down = nil, true
        self:PaintButton(widget)
    end)
    button:SetScript("OnMouseUp", function(widget)
        widget.down = nil
        self:PaintButton(widget)
    end)
    -- A drag moves the whole bar, and is not also a click.
    button:SetScript("OnDragStart", function(widget) widget.dragged = true; self:StartMoving() end)
    button:SetScript("OnDragStop", function() self:StopMoving() end)
    button:SetScript("OnClick", function(widget, mouse)
        if widget.dragged then widget.dragged = nil; return end
        if not self:Ready(spec) then return end
        if spec.page then OpenPage(spec.page) else spec.click(mouse) end
        self:Paint()
    end)
    button:SetScript("OnEnter", function(widget)
        widget.hot = true
        self:Hover(true)
        self:PaintButton(widget)
        self:ShowTip(widget)
    end)
    button:SetScript("OnLeave", function(widget)
        widget.hot, widget.down = nil, nil
        self:Hover(false)
        self:PaintButton(widget)
        GameTooltip:Hide()
    end)
    return button
end

function QuickBar:Build()
    if self.frame then return end
    local bar = CreateFrame("Frame", "MiniQoLQuickBar", UIParent, "BackdropTemplate")
    self.frame = bar
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() self:StartMoving() end)
    bar:SetScript("OnDragStop", function() self:StopMoving() end)
    bar:SetScript("OnEnter", function() self:Hover(true) end)
    bar:SetScript("OnLeave", function() self:Hover(false) end)
    self.widgets = {}
    for _, spec in ipairs(self.buttons) do self.widgets[spec.id] = self:CreateButton(spec) end
    self:Place()
end

-- Lays the chosen buttons out in a row or a column, skipping any whose
-- module is off, and sizes the bar around them.
function QuickBar:Layout()
    local db = self:DB()
    local size, gap = db.size, db.spacing
    local pad = db.backdrop and PAD or 0
    local across = db.orientation ~= "vertical"
    local glyph = math.floor(size * 0.62 + 0.5)
    local count = 0
    for _, spec in ipairs(self.buttons) do
        local widget = self.widgets[spec.id]
        if db.buttons[spec.id] and self:Ready(spec) then
            local offset = pad + count * (size + gap)
            widget:ClearAllPoints()
            if across then widget:SetPoint("TOPLEFT", offset, -pad) else widget:SetPoint("TOPLEFT", pad, -offset) end
            widget:SetSize(size, size)
            if spec.logo then widget.art:SetSize(size - 2, size - 2) else widget.art:SetSize(glyph, glyph) end
            widget:Show()
            count = count + 1
        else
            widget:Hide()
        end
    end
    local length = math.max(count, 1) * size + math.max(count - 1, 0) * gap
    if across then self.frame:SetSize(length + pad * 2, size + pad * 2)
    else self.frame:SetSize(size + pad * 2, length + pad * 2) end
    if db.backdrop then T:Chrome(self.frame, T.BG, T.BORDER) else self.frame:SetBackdrop(nil) end
    self.count = count
end

function QuickBar:Apply()
    if not self.frame then return end
    local db = self:DB()
    self:Layout()
    self.frame:SetShown(db.enabled and self.count > 0 and not (db.combat and self.inCombat))
    self:ApplyAlpha()
    self:Paint()
end

-- Called at login, once the saved variables and every module are in place.
function QuickBar:Start()
    if self.started then return end
    self.started = true
    self:Build()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        self.inCombat = event == "PLAYER_REGEN_DISABLED"
        self:Apply()
    end)
    self:Apply()
end

---------------------------------------------------------------------------
-- Its page
---------------------------------------------------------------------------
local function On() return QuickBar:Get("enabled") == true end

local function Feature(spec)
    spec.page = PAGE
    if spec.available == nil then spec.available = On end
    ns:RegisterFeature(spec)
end

local function Check(key, group, label, tooltip)
    Feature({ id = "quickbar." .. key, group = group, kind = "check", label = label, tooltip = tooltip,
        get = function() return QuickBar:Get(key) end,
        set = function(value) QuickBar:Set(key, value and true or false) end })
end

local function Pixels(value) return ("%d px"):format(math.floor(value + 0.5)) end

local function Slider(key, group, label, low, high, tooltip)
    Feature({ id = "quickbar." .. key, group = group, kind = "slider", label = label, tooltip = tooltip,
        min = low, max = high, step = 1, format = Pixels,
        get = function() return QuickBar:Get(key) end,
        set = function(value) QuickBar:Set(key, math.floor(value + 0.5)) end })
end

-- The module's switch: it sits in the page head, not in this list.
Feature({ id = "quickbar.enabled", kind = "check", label = "Show the Quick Bar", available = function() return ns.db ~= nil end,
    tooltip = "A small bar of buttons for Mini QoL and its tools, wherever you place it on screen.",
    get = function() return QuickBar:Get("enabled") end,
    set = function(value) QuickBar:Set("enabled", value and true or false) end })

for _, spec in ipairs(QuickBar.buttons) do
    local module = spec.module and ns:Module(spec.module)
    Feature({ id = "quickbar.button." .. spec.id, group = "Buttons", kind = "check", label = spec.label,
        tooltip = spec.tooltip .. (spec.logo and "\n\nRight-click it for these settings." or ""),
        available = function() return On() and QuickBar:Ready(spec) end,
        unavailable = module and ("Switch " .. module.label .. " on to use this button.") or nil,
        get = function() return QuickBar:Get("buttons")[spec.id] end,
        set = function(value)
            QuickBar:Get("buttons")[spec.id] = value and true or false
            QuickBar:Apply()
        end })
end
Feature({ id = "quickbar.buttonsNote", group = "Buttons", kind = "info",
    label = "A button whose module is off steps aside until you switch the module back on.",
    get = function() return nil end })

Feature({ id = "quickbar.orientation", group = "Look", kind = "select", label = "Direction",
    choices = { { "horizontal", "Across" }, { "vertical", "Down" } },
    tooltip = "Across: the buttons sit side by side. Down: they stack in a column.",
    get = function() return QuickBar:Get("orientation") end,
    set = function(value) QuickBar:Set("orientation", value) end })
Check("backdrop", "Look", "Backing behind the buttons",
    "A dark strip with a thin brass edge, like the panel. Off, the buttons float on their own.")
Slider("size", "Look", "Button size", 20, 44, "How big each button is.")
Slider("spacing", "Look", "Space between buttons", 0, 12, "The gap between one button and the next.")

Check("fade", "When it shows", "Fade until you point at it",
    "The bar stays faint until the pointer is over it, then comes up in full.")
Check("combat", "When it shows", "Hide in combat", "The bar steps aside while you are in combat.")

Check("locked", "Position", "Lock in place", "Unlocked, drag the bar by any of its buttons to move it.")
Feature({ id = "quickbar.reset", group = "Position", kind = "action", label = "Position", button = "Reset",
    tooltip = "Puts the bar back at the top of the screen, in the middle.",
    run = function() QuickBar:ResetPosition() end })
