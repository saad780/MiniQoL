local _, ns = ...
local T = ns.Theme

-- One window: the header (brand, search), a sidebar of pages grouped the way
-- the modules are, a fixed page head (icon, title, the module's switch, its
-- tabs) and a scrolling list of settings under it.
local WIDTH, HEIGHT, HEADER, SIDEBAR, FOOTER = 900, 640, 48, 196, 44
local HEAD_H, TABS_H = 66, 28
local CONTENT_X = SIDEBAR + 20
local CONTENT_W, COL_W, COL_GAP, ROW_H = 640, 317, 6, 30
local CARD_H, CARD_GAP = 58, 8
local LABEL_X, CONTROL_INSET, PIN_W = 25, 22, 18
local LABEL_W = COL_W - LABEL_X - PIN_W - 8
local SOURCE_W = 70
local SELECT_W, ACTION_W = 124, 100
-- Sidebar rows and the gap after each, and a group's heading.
local NAV_H, NAV_GAP, NAV_HEADING = 24, 1, 22
ns.layout = { WIDTH = WIDTH, HEIGHT = HEIGHT, CONTENT_W = CONTENT_W, COL_W = COL_W, SIDEBAR = SIDEBAR,
    HEADER = HEADER, FOOTER = FOOTER, NAV_H = NAV_H, NAV_GAP = NAV_GAP,
    LABEL_X = LABEL_X, CONTROL_INSET = CONTROL_INSET, ACTION_W = ACTION_W, SELECT_W = SELECT_W, ROW_H = ROW_H }

local SEARCH_ICON = "Interface\\Icons\\INV_Misc_Spyglass_02"
local PIN_ATLAS = "PetJournal-FavoritesIcon"

---------------------------------------------------------------------------
-- Module states, worded once for every place that shows them
---------------------------------------------------------------------------
-- Colours are theme keys, looked up when painted.
local STATES = {
    on = { "On", "GOOD" },
    off = { "Off", "FAINT" },
    starting = { "On after reload", "GOLD_SOFT" },
    stopping = { "Off after reload", "BAD" },
    missing = { "Not in this build", "FAINT" },
}

local function State(module)
    if not ns:ModuleAvailable(module) and module.runtime then return "missing" end
    return ns:ModuleState(module)
end

local function StateText(module)
    local state = STATES[State(module)]
    return state[1], T[state[2]]
end

-- How a module's switch takes effect, for its tooltip.
local function SwitchHelp(module)
    if module.switch then return "Takes effect straight away." end
    return "Takes effect when you reload the interface."
end

local function ModuleOf(feature)
    return ns:Module(feature.page)
end

---------------------------------------------------------------------------
-- Panel chrome
---------------------------------------------------------------------------
function ns:CreatePanel()
    if self.panel then return end
    local panel = CreateFrame("Frame", "MiniQoLPanel", UIParent, "BackdropTemplate")
    self.panel = panel
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetPoint("CENTER")
    panel:SetClampedToScreen(true)
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    T:Window(panel, HEADER)
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        ns.db.position = { point, relativePoint, x, y }
    end)
    local saved = self.db.position
    if type(saved) == "table" and #saved == 4 then
        panel:ClearAllPoints()
        panel:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    end
    UISpecialFrames[#UISpecialFrames + 1] = "MiniQoLPanel"

    -- Brand
    local brand = T:Icon(panel, 26, ns.logo)
    brand:SetPoint("TOPLEFT", 14, -11)
    local title = T:Text(panel, "Mini QoL", "GameFontNormalLarge", nil, T.GOLD)
    title:SetPoint("TOPLEFT", 48, -11)
    local version = T:Text(panel, "WoW Forever  \194\183  " .. self.version, "GameFontDisableSmall", 160, T.MUTED)
    version:SetPoint("TOPLEFT", 49, -30)
    T:CloseButton(panel):SetPoint("TOPRIGHT", -8, -13)

    -- Search: finds settings and modules in every page at once.
    local searchFrame = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    searchFrame:SetSize(240, 24)
    searchFrame:SetPoint("TOPRIGHT", -40, -12)
    T:Chrome(searchFrame, { 0.028, 0.026, 0.022, 0.9 }, T.BORDER)
    local search = CreateFrame("EditBox", "MiniQoLSearch", searchFrame)
    self.search = search
    search:SetAllPoints()
    search:SetFontObject("ChatFontNormal")
    search:SetTextInsets(26, 22, 0, 0)
    search:SetTextColor(T.Color(T.TEXT))
    search:SetAutoFocus(false)
    search:SetMaxLetters(80)
    search:SetScript("OnEscapePressed", function(box) box:SetText(""); box:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(box)
        box:ClearFocus()
        if ns.searchFeature then ns:ShowFeature(ns.searchFeature)
        elseif ns.searchModule then ns:ShowPage(ns.searchModule) end
    end)
    search:SetScript("OnTextChanged", function() ns.scroll:SetVerticalScroll(0); ns:Render() end)
    search:SetScript("OnEditFocusGained", function() searchFrame:SetBackdropBorderColor(T.Color(T.BORDER_HI)) end)
    search:SetScript("OnEditFocusLost", function() searchFrame:SetBackdropBorderColor(T.Color(T.BORDER)) end)
    local glass = searchFrame:CreateTexture(nil, "OVERLAY")
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(T.Color(T.MUTED))
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 7, -1)
    self.searchHint = T:Text(search, "Search settings and modules", "GameFontDisableSmall", 190, T.FAINT)
    self.searchHint:SetPoint("LEFT", 27, 0)
    local clear = T:CloseButton(searchFrame, function() search:SetText(""); search:ClearFocus() end)
    clear:SetSize(18, 18)
    clear:SetPoint("RIGHT", -3, 0)
    clear:SetFrameLevel(search:GetFrameLevel() + 2)
    self.searchClear = clear
    T:Tip(search, "Search", "Find settings or modules by name or description. Click a setting's name to open its page, or press Enter for the first match.")

    -- Frame lines: sidebar edge and footer.
    local divider = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
    divider:SetColorTexture(T.Color(T.RULE))
    divider:SetPoint("TOPLEFT", SIDEBAR, -HEADER - 1)
    divider:SetPoint("BOTTOMLEFT", SIDEBAR, FOOTER)
    divider:SetWidth(1)
    local sideFill = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    sideFill:SetPoint("TOPLEFT", 1, -HEADER - 1)
    sideFill:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", SIDEBAR, FOOTER)
    sideFill:SetColorTexture(0, 0, 0, 0.18)
    local footerRule = T:Rule(panel)
    footerRule:SetPoint("BOTTOMLEFT", 1, FOOTER)
    footerRule:SetPoint("BOTTOMRIGHT", -1, FOOTER)

    self:CreateSidebar()
    self:CreateHead()

    local scroll = CreateFrame("ScrollFrame", "MiniQoLScrollFrame", panel, "UIPanelScrollFrameTemplate")
    self.scroll = scroll
    scroll:SetPoint("BOTTOMRIGHT", -28, FOOTER + 8)
    T:SkinScrollBar(scroll, "MiniQoLScrollFrame")
    local content = CreateFrame("Frame", nil, scroll)
    self.content = content
    content:SetSize(CONTENT_W, 300)
    scroll:SetScrollChild(content)
    self.rows = {}

    self.footer = T:Text(panel, "", "GameFontDisableSmall", 520, T.MUTED)
    self.footer:SetPoint("BOTTOMLEFT", CONTENT_X, 17)
    self.reload = T:Button(panel, "Reload UI", 100, 24, function()
        if InCombatLockdown() then ns:Print("Reload after combat."); return end
        ReloadUI()
    end)
    self.reload:SetPoint("BOTTOMRIGHT", -16, 10)
    T:Tip(self.reload, "Reload UI", function()
        local waiting = ns:WaitingText()
        return waiting and (waiting .. "\n\nReloading applies it. Nothing is lost.")
            or "Restarts the interface. Nothing is lost."
    end)

    panel:SetScript("OnShow", function() ns:Render() end)
    -- The Quick Bar lights the button for the page on show.
    panel:SetScript("OnHide", function() if ns.QuickBar then ns.QuickBar:Paint() end end)
    panel:Hide()
end

---------------------------------------------------------------------------
-- Sidebar: Overview, the modules by group, and Settings at the foot
---------------------------------------------------------------------------
local function NavItem(parent, page)
    local item = CreateFrame("Button", nil, parent)
    item:SetSize(SIDEBAR - 16, NAV_H)
    item.fill = item:CreateTexture(nil, "BACKGROUND")
    item.fill:SetAllPoints()
    item.fill:SetColorTexture(T.Color(T.BG_ACTIVE))
    item.marker = item:CreateTexture(nil, "ARTWORK")
    item.marker:SetPoint("TOPLEFT", 0, 0)
    item.marker:SetPoint("BOTTOMLEFT", 0, 0)
    item.marker:SetWidth(2)
    item.marker:SetColorTexture(T.Color(T.GOLD))
    item.hover = item:CreateTexture(nil, "BACKGROUND", nil, 1)
    item.hover:SetAllPoints()
    item.hover:SetColorTexture(T.Color(T.BG_HOVER))
    item.hover:Hide()
    item.icon = item:CreateTexture(nil, "ARTWORK")
    item.icon:SetSize(16, 16)
    item.icon:SetPoint("LEFT", 10, 0)
    item.icon:SetTexture(page.icon)
    item.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    item.label = T:Text(item, page.label, "GameFontHighlight", SIDEBAR - 70)
    item.label:SetPoint("LEFT", 34, 0)
    item.label:SetJustifyV("MIDDLE")
    item.label:SetWordWrap(false)
    if page.group then
        item.dot = item:CreateTexture(nil, "OVERLAY")
        item.dot:SetSize(6, 6)
        item.dot:SetPoint("RIGHT", -10, 0)
    end
    item:SetScript("OnEnter", function(self) self.hover:Show() end)
    item:SetScript("OnLeave", function(self) self.hover:Hide() end)
    item:SetScript("OnClick", function() ns:ShowPage(page.id) end)
    if page.group then
        T:Tip(item, page.label, function()
            local state = StateText(page)
            return page.summary .. ".\n\n" .. state .. "."
        end)
    end
    return item
end

-- The foot (Settings, and above it Mini QoL's own module, the Quick Bar)
-- stays put. Everything else is a list above it, which scrolls with the wheel
-- once there are more modules than room, rather than running into the foot.
function ns:CreateSidebar()
    local panel = self.panel
    self.tabs = {}
    local bottom = FOOTER + 8
    local function stack(page)
        local item = NavItem(panel, page)
        item:SetPoint("BOTTOMLEFT", 8, bottom)
        self.tabs[page.id] = item
        bottom = bottom + NAV_H + NAV_GAP
    end
    stack(self:Page("settings"))
    for index = #self.modules, 1, -1 do
        local module = self.modules[index]
        if module.group == self.footGroup then stack(module) end
    end
    local rule = T:Rule(panel)
    rule:SetPoint("BOTTOMLEFT", 12, bottom + 5)
    rule:SetWidth(SIDEBAR - 24)

    local list = CreateFrame("ScrollFrame", nil, panel)
    self.navList = list
    list:SetPoint("TOPLEFT", 0, -(HEADER + 1))
    list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", SIDEBAR - 1, bottom + 10)
    local child = CreateFrame("Frame", nil, list)
    list:SetScrollChild(child)
    local y = 9
    local function place(page)
        local item = NavItem(child, page)
        item:SetPoint("TOPLEFT", 8, -y)
        item.top = y
        self.tabs[page.id] = item
        y = y + NAV_H + NAV_GAP
    end
    place(self:Page("home"))
    for _, group in ipairs(self.groups) do
        if group ~= self.footGroup then
            local header = T:Text(child, group:upper(), "GameFontDisableSmall", SIDEBAR - 30, T.FAINT)
            header:SetPoint("TOPLEFT", 19, -(y + 8))
            y = y + NAV_HEADING
            for _, module in ipairs(self.modules) do
                if module.group == group then place(module) end
            end
        end
    end
    child:SetSize(SIDEBAR - 1, y + 6)

    -- A slim marker on the sidebar's edge shows where the list is scrolled to.
    local thumb = list:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(T.GOLD_SOFT[1], T.GOLD_SOFT[2], T.GOLD_SOFT[3], 0.45)
    thumb:SetWidth(2)
    list.thumb = thumb
    function list:Range()
        return math.max(0, child:GetHeight() - self:GetHeight())
    end
    function list:Scroll(offset)
        local range = self:Range()
        offset = math.max(0, math.min(range, offset))
        self:SetVerticalScroll(offset)
        self.thumb:SetShown(range > 0)
        if range > 0 then
            local view = self:GetHeight()
            local size = math.max(24, view * view / child:GetHeight())
            self.thumb:SetHeight(size)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", 0, -(view - size) * offset / range)
        end
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(frame, delta)
        frame:Scroll(frame:GetVerticalScroll() - delta * (NAV_H + NAV_GAP) * 2)
    end)
    list:SetScript("OnSizeChanged", function(frame) frame:Scroll(frame:GetVerticalScroll()) end)
    list:Scroll(0)
end

-- Brings a page's entry into view when the list is scrolled away from it.
function ns:RevealNav(id)
    local list, item = self.navList, self.tabs[id]
    if not (list and item and item.top) then return end
    local offset, view = list:GetVerticalScroll(), list:GetHeight()
    if item.top < offset + 4 then
        list:Scroll(item.top - 8)
    elseif item.top + NAV_H > offset + view - 4 then
        list:Scroll(item.top + NAV_H - view + 8)
    end
end

function ns:PaintSidebar(page, searching)
    for _, item in ipairs(self.pages) do
        local nav = self.tabs[item.id]
        local selected = item.id == page.id and not searching
        nav.fill:SetShown(selected)
        nav.marker:SetShown(selected)
        local dimmed = false
        if nav.dot then
            local state = State(item)
            dimmed = state == "off" or state == "missing"
            nav.dot:SetColorTexture(T.Color(T[STATES[state][2]]))
        end
        nav.icon:SetDesaturated(dimmed)
        nav.icon:SetAlpha(dimmed and 0.45 or 1)
        nav.label:SetTextColor(T.Color(selected and T.GOLD or dimmed and T.MUTED or T.TEXT))
    end
    -- Keeps the scroll marker in step, and the open page's entry in view
    -- when the page changes (not on every repaint, which would fight the wheel).
    local list = self.navList
    if list then
        list:Scroll(list:GetVerticalScroll())
        if not searching and self.navShown ~= page.id then self:RevealNav(page.id) end
    end
    self.navShown = not searching and page.id or self.navShown
end

---------------------------------------------------------------------------
-- Page head: what this page is, and the module's switch
---------------------------------------------------------------------------
function ns:CreateHead()
    local panel = self.panel
    local top = HEADER + 14
    -- The switch shares the title's line, so the description below can run
    -- the full width of the page instead of wrapping early beside it.
    self.headIcon = T:Icon(panel, 36)
    self.headIcon:SetPoint("TOPLEFT", CONTENT_X, -top)
    self.headTitle = T:Text(panel, "", "GameFontNormalLarge", WIDTH - CONTENT_X - 48 - 220, T.GOLD)
    self.headTitle:SetPoint("TOPLEFT", CONTENT_X + 48, -top)
    self.headTitle:SetWordWrap(false)
    self.headText = T:Text(panel, "", "GameFontHighlightSmall", WIDTH - CONTENT_X - 48 - 28, T.MUTED)
    self.headText:SetPoint("TOPLEFT", CONTENT_X + 48, -(top + 22))
    self.headText:SetMaxLines(2)
    self.headText:SetSpacing(2)

    self.headSwitch = T:Switch(panel, function(button)
        local module = ns:Module(ns.db.page)
        if not module or not ns:SetModule(module, button:GetChecked()) then
            button:SetChecked(module and ns:ModuleWanted(module) or false)
        end
        ns:Render()
    end)
    self.headSwitch:SetPoint("TOPRIGHT", -28, -top)
    T:Tip(self.headSwitch, function()
        local module = ns:Module(ns.db.page)
        return module and ("Switch " .. module.label .. " on or off") or nil
    end, function()
        local module = ns:Module(ns.db.page)
        if not module then return "" end
        if not ns:ModuleAvailable(module) then
            return module.runtime and "This module is not part of this build." or "Not ready yet. Try again in a moment."
        end
        local text = SwitchHelp(module)
        if module.runtime then
            text = text .. " Modules that need each other are switched together."
        end
        return text
    end)
    self.headState = T:Text(panel, "", "GameFontHighlightSmall", 130)
    self.headState:SetJustifyH("RIGHT")
    self.headState:SetPoint("RIGHT", self.headSwitch, "LEFT", -8, 0)

    -- Tabs, for modules with more settings than one page reads well.
    self.tabBar = CreateFrame("Frame", nil, panel)
    self.tabBar:SetSize(CONTENT_W, TABS_H)
    self.tabBar:SetPoint("TOPLEFT", CONTENT_X, -(HEADER + HEAD_H))
    self.tabButtons = {}
    self.headRule = T:Rule(panel)
    self.headRule:SetWidth(WIDTH - CONTENT_X - 16)
end

local function TabButton(index)
    local button = ns.tabButtons[index]
    if button then return button end
    button = CreateFrame("Button", nil, ns.tabBar)
    button:SetSize(110, TABS_H)
    button.label = T:Text(button, "", "GameFontNormalSmall", 104)
    button.label:SetJustifyH("CENTER")
    button.label:SetJustifyV("MIDDLE")
    button.label:SetPoint("CENTER", 0, 1)
    button.line = button:CreateTexture(nil, "ARTWORK")
    button.line:SetHeight(2)
    button.line:SetPoint("BOTTOMLEFT", 6, 0)
    button.line:SetPoint("BOTTOMRIGHT", -6, 0)
    button.line:SetColorTexture(T.Color(T.GOLD))
    button.hover = button:CreateTexture(nil, "BACKGROUND")
    button.hover:SetAllPoints()
    button.hover:SetColorTexture(T.Color(T.BG_HOVER))
    button.hover:Hide()
    button:SetScript("OnEnter", function(self) self.hover:Show() end)
    button:SetScript("OnLeave", function(self) self.hover:Hide() end)
    button:SetScript("OnClick", function(self)
        ns.db.tabs[ns.db.page] = self.index
        ns.scroll:SetVerticalScroll(0)
        ns:Render()
    end)
    ns.tabButtons[index] = button
    return button
end

-- The selected tab of a page, kept in range.
function ns:TabIndex(page)
    if not page.tabs then return nil end
    local index = tonumber(self.db.tabs[page.id]) or 1
    if index < 1 or index > #page.tabs then index = 1 end
    return index
end

function ns:PaintHead(page, searching, title, text)
    local module = not searching and page.group and page or nil
    self.headIcon:SetIcon(searching and SEARCH_ICON or page.icon)
    self.headTitle:SetText(title or page.label)
    self.headText:SetText(text or page.description or "")

    self.headSwitch:SetShown(module ~= nil)
    self.headState:SetShown(module ~= nil)
    if module then
        local label, color = StateText(module)
        self.headSwitch:SetEnabled(ns:ModuleAvailable(module))
        self.headSwitch:SetChecked(ns:ModuleWanted(module))
        self.headState:SetText(label)
        self.headState:SetTextColor(T.Color(color))
        local state = State(module)
        self.headIcon:SetDimmed(state == "off" or state == "missing")
    else
        self.headIcon:SetDimmed(false)
    end

    local tabs = not searching and page.tabs or nil
    self.tabBar:SetShown(tabs ~= nil)
    for _, button in ipairs(self.tabButtons) do button:Hide() end
    local top = HEADER + HEAD_H
    if tabs then
        local selected = self:TabIndex(page)
        local width = math.min(124, math.floor(CONTENT_W / #tabs))
        for index, tab in ipairs(tabs) do
            local button = TabButton(index)
            button.index = index
            button:SetWidth(width)
            button:ClearAllPoints()
            button:SetPoint("LEFT", (index - 1) * width, 0)
            button.label:SetText(tab.label)
            button.label:SetTextColor(T.Color(index == selected and T.GOLD or T.MUTED))
            button.line:SetShown(index == selected)
            button:Show()
        end
        top = top + TABS_H
    end
    self.headRule:ClearAllPoints()
    self.headRule:SetPoint("TOPLEFT", CONTENT_X, -top)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", CONTENT_X, -(top + 12))
    self.scroll:SetPoint("BOTTOMRIGHT", -28, FOOTER + 8)
end

---------------------------------------------------------------------------
-- Pooled content rows
---------------------------------------------------------------------------
-- Rows a repaint uses are marked with its pass; the rest are hidden once it is
-- done. A row that stays on the page is never hidden on the way, which would
-- let go of a slider being dragged in it.
function ns:Row(key, height, width)
    local row = self.rows[key]
    if not row then
        row = CreateFrame("Frame", nil, self.content, "BackdropTemplate")
        row:EnableMouse(true)
        self.rows[key] = row
    end
    row.pass = self.pass
    row:SetSize(width or CONTENT_W, height)
    row:ClearAllPoints()
    row:Show()
    return row
end

function ns:Section(key, label, y)
    local row = self:Row("section." .. key, 26)
    if not row.label then
        row.label = T:Text(row, "", "GameFontNormalSmall", CONTENT_W, T.GOLD_SOFT)
        row.label:SetPoint("TOPLEFT", 0, -4)
        row.line = T:Rule(row)
        row.line:SetPoint("BOTTOMLEFT", 0, 2)
        row.line:SetWidth(CONTENT_W)
    end
    row.label:SetText(label:upper())
    row:SetPoint("TOPLEFT", 0, -y)
    return y + 30
end

function ns:Note(key, text, y, color)
    local row = self:Row("note." .. key, 1)
    if not row.label then
        row.label = T:Text(row, "", "GameFontHighlightSmall", CONTENT_W, T.MUTED)
        row.label:SetPoint("TOPLEFT", 0, -1)
        row.label:SetSpacing(2)
    end
    row.label:SetText(text)
    row.label:SetTextColor(T.Color(color or T.MUTED))
    local height = math.max(14, row.label:GetStringHeight()) + 8
    row:SetHeight(height)
    row:SetPoint("TOPLEFT", 0, -y)
    return y + height
end

-- A tinted strip that says why a page is greyed out, with a button that
-- fixes it where one can.
function ns:Notice(key, text, y, color, button, onClick)
    local row = self:Row("notice." .. key, 40)
    if not row.label then
        T:Chrome(row, { 0.10, 0.085, 0.05, 0.75 }, { 0.36, 0.29, 0.16, 1 })
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("TOPLEFT", 1, -1)
        row.bar:SetPoint("BOTTOMLEFT", 1, 1)
        row.bar:SetWidth(3)
        row.label = T:Text(row, "", "GameFontHighlightSmall", CONTENT_W - 150)
        row.label:SetPoint("LEFT", 16, 0)
        row.label:SetJustifyV("MIDDLE")
        row.button = T:Button(row, "", 110, 22)
        row.button:SetPoint("RIGHT", -10, 0)
    end
    row.bar:SetColorTexture(T.Color(color or T.GOLD_SOFT))
    row.label:SetText(text)
    row.label:SetWidth(button and CONTENT_W - 150 or CONTENT_W - 30)
    row.button:SetShown(button ~= nil)
    if button then
        row.button:SetText(button)
        row.button:SetPrimary(true)
        row.button:SetScript("OnClick", onClick)
    end
    row:SetPoint("TOPLEFT", 0, -y)
    return y + 40 + 10
end

---------------------------------------------------------------------------
-- One setting
---------------------------------------------------------------------------
-- Sliders and read-only lines need the full content width, as does anything
-- that asks for it; everything else pairs up in two columns.
local function IsWide(feature)
    return feature.wide or feature.kind == "slider" or feature.kind == "info"
end

-- A label may be worked out at repaint (a summary beside a button, say). The
-- static label still names the row for search and tooltips.
local function LabelText(feature)
    if feature.text then
        local ok, text = pcall(feature.text)
        if ok and text then return text end
    end
    return feature.label
end

-- A setting can step aside altogether where it does not apply: the stat
-- values a build has no use for, say. Unlike an unavailable setting, which
-- stays on the page greyed out with its reason, it is simply not listed.
local function Hidden(feature)
    if not feature.hidden then return false end
    local ok, hidden = pcall(feature.hidden)
    return not ok or hidden == true
end

-- A module's own switch lives in the page head, not in its list.
local function IsSwitch(feature)
    local module = ModuleOf(feature)
    return module ~= nil and module.switch == feature.id
end

local function Listed(feature)
    return not Hidden(feature) and not IsSwitch(feature)
end

local function Options(feature)
    if feature.options then
        local ok, list = pcall(feature.options)
        if ok and type(list) == "table" then return list end
        return {}
    end
    return feature.choices or {}
end

local function OptionLabel(feature, value)
    for _, option in ipairs(Options(feature)) do
        if option[1] == value then return option[2] end
    end
    return feature.placeholder or "—"
end

-- Why a setting is greyed out: its module is off, or another setting first.
local function Unavailable(feature)
    local module = ModuleOf(feature)
    if module and not ns:ModuleRunning(module) then
        local state = State(module)
        if state == "starting" then return module.label .. " turns on when you reload." end
        return "Switch " .. module.label .. " on first."
    end
    return feature.unavailable
end

-- The pin: the game's favourite star where the client has it, a drawn
-- diamond otherwise. Unpinned pins only show while the row is hovered.
local function CreatePin(row, feature)
    local pin = CreateFrame("Button", nil, row)
    pin:SetSize(PIN_W, ROW_H)
    pin:SetPoint("RIGHT", 0, 0)
    pin.glyph = pin:CreateTexture(nil, "ARTWORK")
    pin.glyph:SetPoint("CENTER", 0, 0)
    pin.atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(PIN_ATLAS) ~= nil
    if pin.atlas then
        pin.glyph:SetAtlas(PIN_ATLAS)
        pin.glyph:SetSize(13, 13)
    else
        pin.glyph:SetTexture(T.SOLID)
        pin.glyph:SetSize(6, 6)
        pin.glyph:SetRotation(math.rad(45))
    end
    function pin:Paint(hot)
        local pinned = ns.db.favorites[feature.id] and true or false
        if self.atlas then
            self.glyph:SetDesaturated(not pinned)
        else
            self.glyph:SetColorTexture(T.Color(pinned and T.GOLD or T.MUTED))
        end
        self.glyph:SetAlpha(pinned and 1 or hot and 0.6 or 0)
    end
    pin:SetScript("OnClick", function()
        ns.db.favorites[feature.id] = not ns.db.favorites[feature.id] or nil
        ns:Render()
    end)
    T:Tip(pin, "Pin to Overview", function()
        return ns.db.favorites[feature.id] and "Pinned. Click to take it off the Overview."
            or "Keeps this setting on the Overview, beside the modules."
    end)
    return pin
end

function ns:FeatureRow(feature, x, y, showSource, searchResult)
    local wide = IsWide(feature)
    local row = self:Row("feature." .. feature.id, ROW_H, wide and CONTENT_W or COL_W)
    row:SetPoint("TOPLEFT", x, -y)
    row.layoutY = y
    if not row.built then
        row.built = true
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetPoint("TOPLEFT", -4, 0)
        row.hover:SetPoint("BOTTOMRIGHT", 0, 0)
        row.hover:SetColorTexture(T.Color(T.BG_HOVER))
        row.hover:Hide()
        local function hot(on)
            row.hover:SetShown(on)
            if row.pin then row.pin:Paint(on) end
        end
        row:SetScript("OnEnter", function() hot(true) end)
        row:SetScript("OnLeave", function() hot(false) end)

        local kind = feature.kind
        local labelWidth = LABEL_W
        local controlWidth = feature.controlWidth or (kind == "select" and SELECT_W or ACTION_W)
        if kind == "select" or kind == "action" then
            -- Stop short of the button: a long label is cut off with an
            -- ellipsis (the tooltip has it in full) rather than running under it.
            labelWidth = (wide and CONTENT_W or COL_W) - LABEL_X - CONTROL_INSET - controlWidth - 6
        elseif kind == "slider" then labelWidth = 250
        elseif kind == "info" then labelWidth = CONTENT_W - 30 end
        row.label = T:Text(row, "", kind == "info" and "GameFontDisableSmall" or "GameFontHighlight", labelWidth)
        row.label:SetPoint("LEFT", kind == "info" and 2 or LABEL_X, 0)
        row.label:SetJustifyV("MIDDLE")
        row.label:SetWordWrap(kind == "info")
        if kind == "info" then row.label:SetMaxLines(3); row.label:SetSpacing(2) end
        row.source = T:Text(row, "", "GameFontDisableSmall", SOURCE_W, T.FAINT)
        row.source:SetPoint("RIGHT", -PIN_W - 2, 0)
        row.source:SetJustifyH("RIGHT")
        row.source:SetJustifyV("MIDDLE")
        row.source:SetWordWrap(false)

        if kind ~= "info" then row.pin = CreatePin(row, feature) end

        if kind == "select" then
            row.control = T:Button(row, "", controlWidth, 20, function(button) ns:OpenSelect(feature, button) end)
            row.control:SetPoint("RIGHT", -CONTROL_INSET, 0)
            T:Caret(row.control, 9)
            row.control:SetLabelAnchor("LEFT", row.control, "LEFT", 8, 0)
            -- The chosen value stays inside the button, clear of the caret.
            row.control.label:SetWidth(controlWidth - 26)
            row.control.label:SetJustifyH("LEFT")
            row.control.label:SetWordWrap(false)
            T:Tip(row.control, feature.label, "Click to choose.")
        elseif kind == "action" then
            row.control = T:Button(row, feature.button or "Run", controlWidth, 20, function() ns:Run(feature) end)
            row.control:SetPoint("RIGHT", -CONTROL_INSET, 0)
            if feature.primary then row.control:SetPrimary(true) end
            T:Tip(row.control, feature.label, function() return feature.tooltip or feature.label end)
        elseif kind == "slider" then
            row.value = T:Text(row, "", "GameFontHighlightSmall", 56, T.GOLD)
            row.value:SetJustifyH("RIGHT")
            row.value:SetJustifyV("MIDDLE")
            row.value:SetPoint("RIGHT", -CONTROL_INSET, 0)
            -- A drag can preview the value and apply it on release if the
            -- setting would move the slider itself.
            row.control = T:Slider(row, 270, function(value, dragging)
                if dragging and feature.applyOnRelease then
                    row.pendingValue = value
                    row.value:SetText(ns:Format(feature, value))
                elseif ns:Write(feature, value, dragging) then
                    row.value:SetText(ns:Format(feature, value))
                end
            end, function()
                local value = row.pendingValue
                row.pendingValue = nil
                if value ~= nil then ns:Write(feature, value, true) end
                ns:Refresh()
            end)
            row.control:SetPoint("LEFT", 284, 0)
            row.control:Configure(feature.min, feature.max, feature.step)
        elseif kind ~= "info" then
            row.check = T:Check(row, function(button)
                -- A refused write (combat, module unloaded) must not leave the
                -- box showing a value the setting never took.
                if not ns:Write(feature, button:GetChecked()) then
                    button:SetChecked(ns:Read(feature) and true or false)
                end
            end)
            row.check:SetPoint("LEFT", 2, 0)
        end
        -- Moving onto a control inside the row fires the row's OnLeave, so the
        -- children keep the highlight alive themselves.
        for _, child in ipairs({ row.check, row.control, row.pin }) do
            child:HookScript("OnEnter", function() hot(true) end)
            child:HookScript("OnLeave", function() hot(false) end)
        end
        T:Tip(row, feature.label, function()
            local body = feature.tooltip or feature.label
            if feature.reload then body = body .. "\n\nTakes effect after a UI reload." end
            if not ns:Available(feature) then
                local why = Unavailable(feature)
                if why then body = body .. "\n\n|cffe9c46a" .. why .. "|r" end
            end
            return body
        end)
    end

    local available = self:Available(feature)
    -- The source tag only earns its column on the Overview, where the rows no
    -- longer come from a single module.
    local plain = feature.kind == nil or feature.kind == "check"
    local module = ModuleOf(feature)
    local source = showSource and plain and (module and module.label or "Mini QoL") or ""
    row.label:SetTextColor(T.Color(available and (feature.kind == "info" and T.MUTED or T.TEXT) or T.FAINT))
    if plain then row.label:SetWidth(source ~= "" and LABEL_W - SOURCE_W or LABEL_W) end
    row.source:SetText(source)
    if row.pin then row.pin:Paint(false) end
    if searchResult and not row.jump then
        row.jump = CreateFrame("Button", nil, row)
        row.jump:SetAllPoints(row.label)
        row.jump:SetScript("OnClick", function() ns:ShowFeature(feature) end)
        row.jump:SetScript("OnEnter", function() row.hover:Show() end)
        row.jump:SetScript("OnLeave", function() row.hover:Hide() end)
        T:Tip(row.jump, feature.label, function()
            local destination = ns:Page(feature.page)
            return (feature.tooltip or feature.label) .. "\n\nClick to open " .. (destination and destination.label or "Settings") .. "."
        end)
    end
    if row.jump then row.jump:SetShown(searchResult == true) end

    if feature.kind == "info" then
        row.label:SetText(available and (self:Read(feature) or feature.label) or feature.label)
        -- A line of text that runs on takes the room it needs.
        row:SetHeight(math.max(ROW_H, math.ceil(row.label:GetStringHeight() or 0) + 14))
    else
        row.label:SetText(available and LabelText(feature) or feature.label)
    end
    if row.check then
        row.check:SetEnabled(available)
        row.check:SetChecked(self:Read(feature) and true or false)
    end
    if feature.kind == "select" then
        row.control:SetEnabled(available)
        row.control:SetText(available and OptionLabel(feature, self:Read(feature)) or "—")
    elseif feature.kind == "action" then
        row.control:SetEnabled(available)
    elseif feature.kind == "slider" then
        local value = available and self:Read(feature) or feature.min
        row.control:SetEnabled(available)
        row.control:Apply(value)
        row.value:SetText(available and self:Format(feature, value) or "—")
    end
    return row:GetHeight()
end

function ns:Format(feature, value)
    if feature.format then
        local ok, text = pcall(feature.format, value)
        if ok and text then return text end
    end
    return tostring(value)
end

-- Selects open the game's own context menu: it handles placement, keyboard and
-- closing, and it is transient enough not to fight the panel's look. With the
-- Gamepad UI on, ns.ContextMenu draws a controller-safe one instead.
function ns:OpenSelect(feature, button)
    local list = Options(feature)
    if #list == 0 then return end
    if not ns.ContextMenu or not MenuUtil or not MenuUtil.CreateContextMenu then
        -- No menu system: step through the options instead of doing nothing.
        local current = self:Read(feature)
        for index, option in ipairs(list) do
            if option[1] == current then self:Write(feature, list[index % #list + 1][1]); return end
        end
        self:Write(feature, list[1][1])
        return
    end
    ns.ContextMenu(button, function(_, root)
        root:CreateTitle(feature.label)
        for _, option in ipairs(list) do
            root:CreateRadio(option[2],
                function() return ns:Read(feature) == option[1] end,
                function() ns:Write(feature, option[1]) end)
        end
    end)
end

-- Lays out one block of settings: narrow controls pair up, then anything that
-- needs the full width is stacked underneath.
function ns:FeatureBlock(list, y, showSource, searchResults)
    local narrow, wide = {}, {}
    for _, feature in ipairs(list) do
        local bucket = IsWide(feature) and wide or narrow
        bucket[#bucket + 1] = feature
    end
    for index, feature in ipairs(narrow) do
        local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
        self:FeatureRow(feature, column * (COL_W + COL_GAP), y + line * ROW_H, showSource, searchResults)
    end
    y = y + math.ceil(#narrow / 2) * ROW_H
    for _, feature in ipairs(wide) do
        y = y + (self:FeatureRow(feature, 0, y, showSource, searchResults) or ROW_H)
    end
    return y
end

-- Settings keep the sections their module gave them, so a long page reads as
-- a few short lists rather than one wall of checkboxes.
function ns:Sections(prefix, list, y, fallback)
    local groups, order = {}, {}
    for _, feature in ipairs(list) do
        local name = feature.group or fallback
        if not groups[name] then groups[name] = {}; order[#order + 1] = name end
        local bucket = groups[name]
        bucket[#bucket + 1] = feature
    end
    for index, name in ipairs(order) do
        y = self:Section(prefix .. "." .. name, name, index == 1 and y or y + 8)
        y = self:FeatureBlock(groups[name], y, false)
    end
    return y
end

---------------------------------------------------------------------------
-- One module, as a card: the Overview and search results list them
---------------------------------------------------------------------------
function ns:ModuleCard(module, x, y)
    local card = self:Row("card." .. module.id, CARD_H, COL_W)
    card:SetPoint("TOPLEFT", x, -y)
    if not card.built then
        card.built = true
        T:Chrome(card, T.BG_CARD, { 0.27, 0.24, 0.17, 1 })
        card.button = CreateFrame("Button", nil, card)
        card.button:SetAllPoints()
        card.icon = T:Icon(card, 32, module.icon)
        card.icon:SetPoint("LEFT", 12, 0)
        card.label = T:Text(card, module.label, "GameFontNormal", COL_W - 120, T.GOLD)
        card.label:SetWordWrap(false)
        -- Up to two lines, so a summary reads in full instead of trailing off.
        card.detail = T:Text(card, "", "GameFontDisableSmall", COL_W - 112, T.MUTED)
        card.detail:SetMaxLines(2)
        card.detail:SetSpacing(1)
        card.switch = T:Switch(card, function(button)
            if not ns:SetModule(module, button:GetChecked()) then
                button:SetChecked(ns:ModuleWanted(module))
            end
            ns:Render()
        end)
        card.switch:SetPoint("RIGHT", -12, 0)
        card.switch:SetFrameLevel(card.button:GetFrameLevel() + 2)
        local function hot(on)
            card:SetBackdropBorderColor(T.Color(on and T.BORDER_HI or { 0.27, 0.24, 0.17, 1 }))
        end
        card.button:SetScript("OnEnter", function() hot(true) end)
        card.button:SetScript("OnLeave", function() hot(false) end)
        card.switch:HookScript("OnEnter", function() hot(true) end)
        card.switch:HookScript("OnLeave", function() hot(false) end)
        card.button:SetScript("OnClick", function() ns:ShowPage(module.id) end)
        T:Tip(card.button, module.label, function()
            return module.description .. "\n\n|cff9d9d9dClick for its settings.|r"
        end)
        T:Tip(card.switch, function() return "Switch " .. module.label .. " on or off" end,
            function() return SwitchHelp(module) end)
    end
    local state = State(module)
    local label, color = StateText(module)
    local dimmed = state == "off" or state == "missing"
    card.icon:SetDimmed(dimmed)
    card.label:SetTextColor(T.Color(dimmed and T.MUTED or T.GOLD))
    -- A module waiting on a reload says so where its summary was.
    if state == "on" or state == "off" then
        card.detail:SetText(module.summary)
        card.detail:SetTextColor(T.Color(T.MUTED))
    else
        card.detail:SetText(label)
        card.detail:SetTextColor(T.Color(color))
    end
    -- The name and summary sit together in the middle of the card.
    local block = 14 + 4 + math.min(21, math.max(10, card.detail:GetStringHeight() or 10))
    local top = math.floor((CARD_H - block) / 2 + 0.5)
    card.label:ClearAllPoints()
    card.label:SetPoint("TOPLEFT", 54, -top)
    card.detail:ClearAllPoints()
    card.detail:SetPoint("TOPLEFT", 54, -(top + 18))
    card.switch:SetEnabled(ns:ModuleAvailable(module))
    card.switch:SetChecked(ns:ModuleWanted(module))
end

function ns:ModuleCards(list, y)
    for index, module in ipairs(list) do
        local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
        self:ModuleCard(module, column * (COL_W + COL_GAP), y + line * (CARD_H + CARD_GAP))
    end
    return y + math.ceil(#list / 2) * (CARD_H + CARD_GAP)
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local DEFAULT_PINS = {
    "wayfinder.showMinimapServices", "wayfinder.showOnWorldMap", "wayfinder.fog",
    "gearwise.bags", "gearwise.popups", "dialogue.hints",
}

local function FeatureById(id)
    for _, feature in ipairs(ns.features) do
        if feature.id == id then return feature end
    end
end

function ns:RenderHome()
    local y = 0
    for index, group in ipairs(self.groups) do
        local list = {}
        for _, module in ipairs(self.modules) do
            if module.group == group then list[#list + 1] = module end
        end
        y = self:Section("group." .. group, group, index == 1 and y or y + 4)
        y = self:ModuleCards(list, y)
    end

    local pinned = {}
    for _, feature in ipairs(self.features) do
        if self.db.favorites[feature.id] and Listed(feature) then pinned[#pinned + 1] = feature end
    end
    local usingDefaults = #pinned == 0
    if usingDefaults then
        for _, id in ipairs(DEFAULT_PINS) do
            local feature = FeatureById(id)
            if feature and Listed(feature) then pinned[#pinned + 1] = feature end
        end
    end
    y = self:Section("pinned", usingDefaults and "Everyday settings" or "Pinned settings", y + 8)
    if usingDefaults then
        y = self:Note("pinhint", "Hover any setting and click its star to keep it here.", y)
    end
    return self:FeatureBlock(pinned, y, true)
end

local function FeatureTab(page, feature)
    for index, tab in ipairs(page.tabs or {}) do
        for _, group in ipairs(tab.groups or {}) do
            if group == feature.group then return index end
        end
    end
    return 1
end

function ns:RenderModule(page)
    local y = 0
    local state = State(page)
    if state == "off" then
        local text = page.label .. " is off. Switch it on at the top right to use it."
        if not page.switch then text = text .. " It starts when you reload." end
        y = self:Notice("state", text, y, T.FAINT)
    elseif state == "starting" then
        y = self:Notice("state", page.label .. " turns on when you reload. Its settings unlock then.", y,
            T.GOLD_SOFT, "Reload now", function() if not InCombatLockdown() then ReloadUI() end end)
    elseif state == "stopping" then
        y = self:Notice("state", page.label .. " turns off when you reload. Until then it keeps running.", y,
            T.BAD, "Reload now", function() if not InCombatLockdown() then ReloadUI() end end)
    elseif state == "missing" then
        y = self:Notice("state", page.label .. " is not part of this build of Mini QoL.", y, T.FAINT)
    end

    -- A tab that is a tool (Explore's) draws itself, once the module runs.
    local tab = self:TabIndex(page)
    local tool = tab and page.tabs[tab].render
    if tool then
        if self:ModuleRunning(page) then y = tool(y) end
        return y
    end

    -- With tabs, only the selected tab's sections. A section no tab names
    -- goes on the first, so nothing a module adds can go missing.
    local list = {}
    for _, feature in ipairs(self.features) do
        if feature.page == page.id and Listed(feature) and (not tab or FeatureTab(page, feature) == tab) then
            list[#list + 1] = feature
        end
    end
    y = self:Sections("g." .. page.id, list, y, page.label)
    if #list == 0 then
        y = self:Note("empty", page.switch and "Everything this module does is under its switch."
            or "Nothing to set here yet.", y + 4)
    end

    local title, version, author = self:ModuleSource(page)
    if title then
        local credit = "Built on " .. title .. (version and (" " .. version) or "")
            .. (author and (" by " .. author) or "") .. "."
        y = self:Note("credit", credit, y + 12, T.FAINT)
    end
    return y
end

function ns:RenderSettings()
    local list = {}
    for _, feature in ipairs(self.features) do
        if feature.page == "settings" and Listed(feature) then list[#list + 1] = feature end
    end
    local y = self:Sections("g.settings", list, 0, "Panel")

    y = self:Section("names", "Module names", y + 8)
    local names = {}
    for _, module in ipairs(self.modules) do
        local title = self:ModuleSource(module)
        if title then names[#names + 1] = module.label .. " was " .. title end
    end
    y = self:Note("names", table.concat(names, "   \194\183   ")
        .. "\nChat messages and the world map button use the new names. Saved settings carried over unchanged.", y)

    y = self:Section("about", "About", y + 8)
    return self:Note("about", "Mini QoL, Gearwise, Wayfinder and XP Counter by saad780."
        .. "\nPeddler by Cartas; adaptations by saad780."
        .. "\nCarbonite data and OpenMap adaptations are included."
        .. "\nInspired by Leatrix Plus and Dialogue UI."
        .. "\nGPLv3 distribution; no warranty. Redistribution permitted."
        .. "\nSee LICENSE, CREDITS.md and module notices.", y)
end

-- Search results: matching modules, then matching settings under the module
-- each belongs to. Returns the height and a line for the page head.
function ns:RenderSearch(query)
    local y = 0
    local modules = {}
    for _, module in ipairs(self.modules) do
        if self:Matches(query, module.label, module.summary, module.description, module.runtime or "") then
            modules[#modules + 1] = module
        end
    end
    if #modules > 0 then
        y = self:Section("search.modules", #modules == 1 and "Module" or "Modules", y)
        y = self:ModuleCards(modules, y)
        self.searchModule = modules[1].id
    end

    local byPage, order, count = {}, {}, 0
    for _, feature in ipairs(self.features) do
        local module = ModuleOf(feature)
        if Listed(feature) and self:Matches(query, feature.label, feature.tooltip or "", feature.group or "",
            module and module.label or "Settings", module and module.runtime or "") then
            if not byPage[feature.page] then byPage[feature.page] = {}; order[#order + 1] = feature.page end
            local bucket = byPage[feature.page]
            bucket[#bucket + 1] = feature
            self.searchFeature = self.searchFeature or feature
            count = count + 1
        end
    end
    for _, id in ipairs(order) do
        local page = self:Page(id)
        y = self:Section("search." .. id, page and page.label or id, y + (y > 0 and 8 or 0))
        y = self:FeatureBlock(byPage[id], y, false, true)
    end

    local summary
    if count == 0 and #modules == 0 then
        y = self:Note("empty", "Nothing matches \"" .. query .. "\". Try a shorter word, or a module's name.", y)
        summary = "No matches."
    else
        local parts = {}
        if #modules > 0 then parts[#parts + 1] = #modules .. (#modules == 1 and " module" or " modules") end
        if count > 0 then
            parts[#parts + 1] = count .. (count == 1 and " setting" or " settings")
                .. (#order > 1 and (" across " .. #order .. " pages") or "")
        end
        summary = table.concat(parts, " and ") .. " match \"" .. query .. "\"."
    end
    return y, summary
end

---------------------------------------------------------------------------
-- Repaint
---------------------------------------------------------------------------
-- What a reload would apply, in words, or nil when nothing waits.
function ns:WaitingText()
    local parts = {}
    for _, module in ipairs(self:PendingModules()) do
        parts[#parts + 1] = module.label .. (ns:ModuleWanted(module) and " on" or " off")
    end
    if self.settingWaits then parts[#parts + 1] = "a changed setting" end
    if #parts == 0 then return nil end
    return "Waiting for a reload: " .. table.concat(parts, ", ") .. "."
end

function ns:Render()
    if not self.panel then return end
    local query = (self.search:GetText() or ""):match("^%s*(.-)%s*$")
    local searching = query ~= ""
    local page = self:Page(self.db.page) or self.pages[1]
    self.db.page = page.id

    self.searchHint:SetShown((self.search:GetText() or "") == "")
    self.searchClear:SetShown((self.search:GetText() or "") ~= "")
    self:PaintSidebar(page, searching)
    self.pass = (self.pass or 0) + 1

    local y, summary
    self.searchFeature, self.searchModule = nil, nil
    if searching then
        y, summary = self:RenderSearch(query)
        self:PaintHead(page, true, "Search", summary)
    else
        self:PaintHead(page, false)
        if page.id == "home" then y = self:RenderHome()
        elseif page.id == "settings" then y = self:RenderSettings()
        else y = self:RenderModule(page) end
    end

    local pass = self.pass
    for _, row in pairs(self.rows) do
        if row.pass ~= pass then row:Hide() end
    end

    self.content:SetHeight(math.max(y + 10, self.scroll:GetHeight()))
    local maxScroll = math.max(0, self.content:GetHeight() - self.scroll:GetHeight())
    self.scroll:SetVerticalScroll(math.min(self.scroll:GetVerticalScroll(), maxScroll))

    local waiting = self:WaitingText()
    if waiting then
        self.footer:SetText("|cffe9c46a" .. waiting .. "|r")
    else
        local on = 0
        for _, module in ipairs(self.modules) do
            if self:ModuleRunning(module) then on = on + 1 end
        end
        self.footer:SetText(on .. " of " .. #self.modules .. " modules on   \194\183   /mqol <module> opens its page")
    end
    self.reload:SetPrimary(waiting ~= nil)
    if self.QuickBar then self.QuickBar:Paint() end
end

---------------------------------------------------------------------------
-- Entry points
---------------------------------------------------------------------------
-- A page id, an id from before the modules had names, or a tab's id (as
-- "nearby" opens Explore on its Nearby upgrades tab).
function ns:Locate(id)
    id = self.renamedPages and self.renamedPages[id] or id
    if self:Page(id) then return id end
    for _, page in ipairs(self.pages) do
        for index, tab in ipairs(page.tabs or {}) do
            if tab.id == id then return page.id, index end
        end
    end
    return "home"
end

-- Whether the panel is showing this page, or the tab with this id, right now.
function ns:Showing(id)
    if not (self.panel and self.panel:IsShown()) or (self.search:GetText() or "") ~= "" then return false end
    local page, tab = self:Locate(id)
    if page ~= self.db.page then return false end
    return not tab or self:TabIndex(self:Page(page)) == tab
end

function ns:ShowPage(id)
    self:CreatePanel()
    local page, tab = self:Locate(id)
    self.db.page = page
    if tab then self.db.tabs[page] = tab end
    self.search:SetText("")
    self.search:ClearFocus()
    self.scroll:SetVerticalScroll(0)
    self.panel:Show()
    self:Render()
end

function ns:ShowFeature(feature)
    local page = self:Page(feature.page)
    if not page then return end
    if page.tabs then self.db.tabs[page.id] = FeatureTab(page, feature) end
    self:ShowPage(page.id)
    local row = self.rows["feature." .. feature.id]
    if not row or row.pass ~= self.pass then return end
    local maxScroll = math.max(0, self.content:GetHeight() - self.scroll:GetHeight())
    self.scroll:SetVerticalScroll(math.min(maxScroll, math.max(0, row.layoutY - 8)))
    row.hover:Show()
    if C_Timer and C_Timer.After then C_Timer.After(1.4, function()
        if not row:IsMouseOver() then row.hover:Hide() end
    end) end
end

function ns:Toggle()
    self:CreatePanel()
    self.panel:SetShown(not self.panel:IsShown())
end

-- The only entry Mini QoL adds to the game's AddOns list. Every setting for
-- every module lives in the panel, so this page exists purely to open it
-- rather than to be a second, competing settings screen.
function ns:RegisterSettings()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
    local panel = CreateFrame("Frame")
    local title = T:Text(panel, "Mini QoL", "GameFontNormalLarge", nil, T.GOLD)
    title:SetPoint("TOPLEFT", 20, -20)
    local blurb = T:Text(panel, "Small quality-of-life modules for WoW Forever, in one panel.",
        "GameFontHighlight", 520)
    blurb:SetPoint("TOPLEFT", 20, -48)

    local card = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    card:SetPoint("TOPLEFT", 20, -76)
    card:SetSize(460, 152)
    T:Chrome(card, T.BG_CARD, T.BORDER)
    local button = T:Button(card, "Open Mini QoL", 170, 26, function()
        if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
        ns:ShowPage("home")
    end)
    button:SetPrimary(true)
    button:SetPoint("TOPLEFT", 16, -16)
    local lines = {}
    for _, group in ipairs(self.groups) do
        local names = {}
        for _, module in ipairs(self.modules) do
            if module.group == group then names[#names + 1] = module.label end
        end
        lines[#lines + 1] = "|cffbd9e59" .. group .. "|r   " .. table.concat(names, "  \194\183  ")
    end
    local list = T:Text(card, table.concat(lines, "\n"), "GameFontHighlightSmall", 428, T.MUTED)
    list:SetPoint("TOPLEFT", 16, -54)
    list:SetSpacing(3)
    local hint = T:Text(card, "Also /mqol, the Quick Bar, or the Mini QoL button beside the minimap.",
        "GameFontDisableSmall", 428, T.FAINT)
    hint:SetPoint("TOPLEFT", 16, -126)

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Mini QoL")
    Settings.RegisterAddOnCategory(category)
end
