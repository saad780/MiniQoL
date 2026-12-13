local _, ns = ...
local A = ns.Auctions
---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------
-- Everything on the auction tabs is built from the game's own templates and
-- auction house art, so the tabs look like the rest of the auction house:
-- insets with its background, red panel buttons, its row stripes, highlights
-- and column headers, coin inputs and the standard dialog border.
local UI = {}
A.UI = UI

UI.GOLD = { 1, 0.82, 0 }
UI.WHITE = { 1, 1, 1 }
UI.GREY = { 0.6, 0.6, 0.6 }
UI.RED = { 1, 0.25, 0.25 }
UI.GREEN = { 0.25, 1, 0.25 }
UI.ROW = 20

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
UI.Color = color

function UI.Text(parent, font, text, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    if text then fs:SetText(text) end
    return fs
end

function UI.QualityColor(quality)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then return { c.r, c.g, c.b } end
    return UI.WHITE
end

function UI.Money(value)
    if not value then return "" end
    return GetMoneyString(value, true)
end

-- A short tooltip for a widget, shown to the right like the game's buttons.
function UI.Tip(widget, title, body)
    widget:HookScript("OnEnter", function(self)
        local text = type(body) == "function" and body() or body
        if not text and not title then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or "", 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- An inset with the auction house's own list background.
function UI.Inset(parent, atlas)
    local f = CreateFrame("Frame", nil, parent)
    f.Bg = f:CreateTexture(nil, "BACKGROUND")
    f.Bg:SetAllPoints()
    f.Bg:SetAtlas(atlas or "auctionhouse-background-index")
    f.NineSlice = CreateFrame("Frame", nil, f, "NineSlicePanelTemplate")
    f.NineSlice:SetAllPoints()
    f.NineSlice:SetFrameLevel(f:GetFrameLevel())
    if NineSliceUtil then NineSliceUtil.ApplyLayoutByName(f.NineSlice, "InsetFrameTemplate") end
    return f
end

function UI.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 22)
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

function UI.SearchBox(parent, instructions)
    local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
    box:SetHeight(20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(256)
    if box.Instructions then
        box.Instructions:SetText(instructions)
        box.Instructions:SetWordWrap(false)
    end
    return box
end

-- InputBoxTemplate draws its border 5 pixels to the left of the text area.
function UI.Input(parent, width, digits)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    if digits then box:SetNumeric(true); box:SetMaxLetters(digits) end
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

-- Gold, silver and copper boxes with the game's coin icons.
-- onChange(frame, userInput) runs whenever the amount changes.
function UI.MoneyInput(parent, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(190, 20)
    local boxes = {}
    local function box(width, letters, icon, x)
        local b = UI.Input(f, width, letters)
        b:SetPoint("LEFT", x, 0)
        b:SetJustifyH("RIGHT")
        local coin = f:CreateTexture(nil, "ARTWORK")
        coin:SetTexture(icon)
        coin:SetSize(13, 13)
        coin:SetPoint("LEFT", b, "RIGHT", 3, 0)
        b.coin = coin
        b:SetScript("OnTextChanged", function(_, user)
            if not f.setting and f.onChange then f.onChange(f, user) end
        end)
        b:SetScript("OnTabPressed", function(self)
            for i, other in ipairs(boxes) do
                if other == self then
                    local nextBox = boxes[i % #boxes + 1]
                    if nextBox:IsShown() then nextBox:SetFocus() else boxes[1]:SetFocus() end
                    return
                end
            end
        end)
        boxes[#boxes + 1] = b
        return b
    end
    f.gold = box(70, 7, "Interface\\MoneyFrame\\UI-GoldIcon", 5)
    f.silver = box(26, 2, "Interface\\MoneyFrame\\UI-SilverIcon", 5 + 70 + 24)
    f.copper = box(26, 2, "Interface\\MoneyFrame\\UI-CopperIcon", 5 + 70 + 24 + 26 + 24)
    f.onChange = onChange
    function f:SetValue(value)
        value = math.max(0, math.floor(value or 0))
        self.setting = true
        self.gold:SetText(value >= 10000 and tostring(math.floor(value / 10000)) or "")
        self.silver:SetText(value >= 100 and tostring(math.floor(value / 100) % 100) or "")
        self.copper:SetText(tostring(value % 100))
        self.setting = false
        if self.onChange then self.onChange(self, false) end
    end
    function f:GetValue()
        return self.gold:GetNumber() * 10000 + self.silver:GetNumber() * 100
            + (self.copper:IsShown() and self.copper:GetNumber() or 0)
    end
    function f:SetCopperShown(shown)
        self.copper:SetShown(shown)
        self.copper.coin:SetShown(shown)
    end
    function f:SetEnabled(enabled)
        for _, b in ipairs(boxes) do
            b:SetEnabled(enabled)
            b:SetAlpha(enabled and 1 or 0.5)
            b.coin:SetAlpha(enabled and 1 or 0.5)
        end
    end
    function f:ClearFocus() for _, b in ipairs(boxes) do b:ClearFocus() end end
    return f
end

-- A checkbox (or radio button) with its label; the label is clickable too.
function UI.Check(parent, label, onClick, radio)
    local b = CreateFrame("CheckButton", nil, parent, radio and "UIRadioButtonTemplate" or "UICheckButtonTemplate")
    if radio then b:SetSize(16, 16) else b:SetSize(24, 24) end
    b.label = UI.Text(b, "GameFontHighlight", label)
    b.label:SetPoint("LEFT", b, "RIGHT", radio and 5 or 2, 0)
    b:SetHitRectInsets(0, -(b.label:GetStringWidth() + 8), 0, 0)
    b:SetScript("OnClick", function(self)
        if radio then self:SetChecked(true) end
        if onClick then onClick(self, self:GetChecked() and true or false) end
    end)
    return b
end

-- The game's dropdown. The generator fills its menu (radios, buttons, dividers).
function UI.Dropdown(parent, width, generator)
    local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    d:SetWidth(width)
    ns.SetupDropdown(d, generator)
    return d
end

-- Tabs that sit on top of a panel, like the game's own panel tabs.
function UI.TopTabs(parent, names, onSelect)
    local tabs = {}
    -- The game selects tabs through a holder that lists them.
    local holder = CreateFrame("Frame", nil, parent)
    holder.Tabs = {}
    for i, name in ipairs(names) do
        local tab = CreateFrame("Button", nil, parent, "PanelTopTabButtonTemplate")
        tab:SetText(name)
        tab:SetID(i)
        if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 12) end
        if i > 1 then tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 2, 0) end
        tab:SetScript("OnClick", function() tabs:Select(i) end)
        tabs[i] = tab
        holder.Tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then PanelTemplates_SetNumTabs(holder, #names) end
    function tabs:Select(index)
        self.selected = index
        if PanelTemplates_SetTab then
            PanelTemplates_SetTab(holder, index)
        else
            for i, tab in ipairs(self) do
                if i == index then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
            end
        end
        if onSelect then onSelect(index) end
    end
    return tabs
end

-- A dialog in the game's standard border, over the auction house.
function UI.Dialog(owner, title, width, height)
    local f = CreateFrame("Frame", nil, owner)
    f:Hide()
    f:SetSize(width, height)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetPoint("CENTER", owner, "CENTER")
    f.Bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.Bg:SetColorTexture(0, 0, 0, 1)
    f.Bg:SetPoint("TOPLEFT", 11, -11)
    f.Bg:SetPoint("BOTTOMRIGHT", -11, 11)
    f.NineSlice = CreateFrame("Frame", nil, f, "NineSlicePanelTemplate")
    f.NineSlice:SetAllPoints()
    f.NineSlice:SetFrameLevel(f:GetFrameLevel())
    if NineSliceUtil then NineSliceUtil.ApplyLayoutByName(f.NineSlice, "Dialog") end
    f.title = UI.Text(f, "GameFontNormalLarge", title, "CENTER")
    f.title:SetPoint("TOP", 0, -20)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", -5, -5)
    f.close:SetScript("OnClick", function() f:Hide() end)
    -- A click anywhere else on the auction house closes the dialog.
    f.shield = CreateFrame("Button", nil, owner)
    f.shield:SetAllPoints(owner)
    f.shield:SetFrameStrata("DIALOG")
    f.shield:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    f.shield:Hide()
    f.shield:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnShow", function() f.shield:Show() end)
    f:SetScript("OnHide", function() f.shield:Hide() end)
    return f
end

---------------------------------------------------------------------------
-- Tables
---------------------------------------------------------------------------
-- spec.columns: { title, width (nil fills the rest), align, font, icon,
--   sort = function(row) -> value, draw = function(cell, row) }
-- spec.onClick(row, button), spec.onEnter(frame, row), spec.selected(row), spec.highlight(row),
-- spec.empty (text with no rows), spec.headings (rows with .heading are
-- section titles and the order is kept), spec.noHeader, spec.rowHeight.
local Table = {}

function UI.Table(parent, spec)
    local t = CreateFrame("Frame", nil, parent)
    Mixin(t, Table)
    t.spec, t.columns, t.rows, t.frames = spec, spec.columns, {}, {}
    t.sortIndex, t.sortDown = spec.sort, spec.sortDown
    t.rowHeight = spec.rowHeight or UI.ROW
    local top = 0
    t.headers = {}
    if not spec.noHeader then
        for i, col in ipairs(t.columns) do
            local h = CreateFrame("Button", nil, t, "ColumnDisplayButtonShortTemplate")
            h:SetHeight(19)
            h:SetText(col.title or "")
            local fs = h:GetFontString()
            if fs then
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", 8, 0)
                fs:SetPoint("RIGHT", -14, 0)
                fs:SetJustifyH(col.align or "LEFT")
                fs:SetWordWrap(false)
            end
            h.arrow = h:CreateTexture(nil, "OVERLAY")
            h.arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
            h.arrow:SetPoint("RIGHT", -2, 0)
            h.arrow:Hide()
            if col.sort then
                h:SetScript("OnClick", function() t:SortBy(i) end)
            else
                h:EnableMouse(false)
            end
            t.headers[i] = h
        end
        top = 21
    end
    t.box = CreateFrame("Frame", nil, t, "WowScrollBoxList")
    t.box:SetPoint("TOPLEFT", 0, -top)
    t.box:SetPoint("BOTTOMRIGHT", -18, 0)
    t.bar = CreateFrame("EventFrame", nil, t, "WowTrimScrollBar")
    t.bar:SetPoint("TOPLEFT", t.box, "TOPRIGHT", 3, 0)
    t.bar:SetPoint("BOTTOMLEFT", t.box, "BOTTOMRIGHT", 3, 0)
    local view = CreateScrollBoxListLinearView(0, 0, 0, 0)
    view:SetElementExtent(t.rowHeight)
    view:SetElementInitializer("Button", function(row, data) t:InitRow(row, data) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(t.box, t.bar, view)
    t.empty = UI.Text(t, "GameFontDisable", spec.empty or "", "CENTER")
    t.empty:SetPoint("TOPLEFT", t.box, "TOPLEFT", 16, -24)
    t.empty:SetPoint("TOPRIGHT", t.box, "TOPRIGHT", -16, -24)
    t.empty:SetWordWrap(true)
    t:SetScript("OnSizeChanged", function(self, width) self:Layout(width) end)
    t:SetScript("OnShow", function(self) if not self.laidOut then self:Layout() end end)
    return t
end

-- Fixed columns keep their width; the one without a width takes the rest.
function Table:Layout(width)
    width = (width or self:GetWidth() or 0) - 18
    if width <= 0 then return end
    local fixed = 0
    for _, col in ipairs(self.columns) do fixed = fixed + (col.width or 0) end
    local x = 0
    for i, col in ipairs(self.columns) do
        col.x, col.w = x, col.width or math.max(40, width - fixed)
        local h = self.headers[i]
        if h then
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", x, 0)
            h:SetWidth(col.w)
        end
        x = x + col.w
    end
    self.laidOut = true
    for row in pairs(self.frames) do self:PlaceCells(row) end
end

function Table:PlaceCells(row)
    local h = self.rowHeight
    for i, col in ipairs(self.columns) do
        local cell = row.cells[i]
        local x, w = col.x or 0, col.w or 60
        local left = x + 6
        if cell.icon then
            cell.icon:ClearAllPoints()
            cell.icon:SetPoint("LEFT", row, "LEFT", left, 0)
            cell.icon:SetSize(h - 4, h - 4)
            left = left + h + 2
        end
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", row, "LEFT", left, 0)
        cell.text:SetWidth(math.max(10, x + w - 6 - left))
    end
end

function Table:InitRow(row, data)
    if not row.cells then
        self.frames[row] = true
        row.stripe = row:CreateTexture(nil, "BACKGROUND")
        row.stripe:SetAtlas("auctionhouse-rowstripe-1")
        row.stripe:SetAllPoints()
        if self.spec.highlight then
            row.tint = row:CreateTexture(nil, "BACKGROUND", nil, 1)
            row.tint:SetColorTexture(0.12, 0.65, 0.28, 0.32)
            row.tint:SetAllPoints()
        end
        row.select = row:CreateTexture(nil, "BORDER")
        row.select:SetAtlas("auctionhouse-ui-row-select")
        row.select:SetAllPoints()
        row.select:Hide()
        row:SetHighlightAtlas("auctionhouse-ui-row-highlight")
        row.cells = {}
        for i, col in ipairs(self.columns) do
            local cell = {}
            if col.icon then cell.icon = row:CreateTexture(nil, "ARTWORK") end
            cell.text = UI.Text(row, col.font or "GameFontHighlight", nil, col.align)
            row.cells[i] = cell
        end
        row.heading = UI.Text(row, "GameFontNormal")
        row.heading:SetPoint("LEFT", 8, -2)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if self.data and not self.data.heading and self.table.spec.onClick then
                self.table.spec.onClick(self.data, button, self)
            end
        end)
        row:SetScript("OnEnter", function(self)
            if self.data and not self.data.heading and self.table.spec.onEnter then
                self.table.spec.onEnter(self, self.data)
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.table = self
        self:PlaceCells(row)
    end
    row.data = data
    self:Fill(row)
end

function Table:Fill(row)
    local data = row.data
    local heading = data.heading ~= nil
    row.heading:SetShown(heading)
    row.heading:SetText(data.heading or "")
    row.stripe:SetShown(not heading and (data._i or 0) % 2 == 1)
    if row.tint then row.tint:SetShown(not heading and self.spec.highlight(data)) end
    row.select:SetShown(not heading and self.spec.selected ~= nil and self.spec.selected(data) or false)
    row:EnableMouse(not heading)
    for i, col in ipairs(self.columns) do
        local cell = row.cells[i]
        cell.text:SetShown(not heading)
        if cell.icon then cell.icon:SetShown(not heading) end
        if not heading then
            color(cell.text, UI.WHITE)
            cell.text:SetText("")
            if cell.icon then cell.icon:SetTexture(nil) end
            col.draw(cell, data)
        end
    end
end

function Table:SortBy(index)
    if self.sortIndex == index then self.sortDown = not self.sortDown
    else self.sortIndex, self.sortDown = index, self.columns[index].sortDown or false end
    self:Refresh()
end

function Table:SetRows(rows)
    self.rows = rows or {}
    self:Refresh()
end

function Table:Refresh()
    local list = {}
    for i, row in ipairs(self.rows) do row._order = i; list[i] = row end
    local col = not self.spec.headings and self.sortIndex and self.columns[self.sortIndex]
    if col and col.sort then
        local down = self.sortDown
        table.sort(list, function(a, b)
            local x, y = col.sort(a), col.sort(b)
            if x == y or x == nil and y == nil then return a._order < b._order end
            if x == nil then return false elseif y == nil then return true end
            if down then return x > y end
            return x < y
        end)
    end
    for i, row in ipairs(list) do row._i = i end
    self.shown = list
    for i, h in ipairs(self.headers) do
        local on = col and i == self.sortIndex
        h.arrow:SetShown(on or false)
        if on then
            if self.sortDown then h.arrow:SetTexCoord(0, 1, 1, 0) else h.arrow:SetTexCoord(0, 1, 0, 1) end
        end
    end
    self.box:SetDataProvider(CreateDataProvider(list), true)
    self.empty:SetShown(#list == 0)
end

-- Repaints visible rows (selection, colours) without rebuilding the list.
function Table:Repaint()
    for row in pairs(self.frames) do
        if row.data and row:IsShown() then self:Fill(row) end
    end
end

function Table:SetEmpty(text) self.empty:SetText(text or "") end

-- Common cells.
UI.Cells = {}

function UI.Cells.Item(cell, row)
    if cell.icon then cell.icon:SetTexture(row.icon or 134400) end
    cell.text:SetText(row.name or "")
    color(cell.text, UI.QualityColor(row.quality))
end

function UI.Cells.Money(field)
    return function(cell, row) cell.text:SetText(UI.Money(row[field])) end
end

function UI.Cells.Number(field)
    return function(cell, row)
        local value = row[field]
        cell.text:SetText(value and (BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)) or "")
    end
end

function UI.ItemTooltip(frame, row)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    if row.link then
        GameTooltip:SetHyperlink(row.link)
    elseif row.key then
        local k = row.key
        GameTooltip:SetItemKey(k.itemID, k.itemLevel, k.itemSuffix, C_AuctionHouse.GetItemKeyRequiredLevel(k))
    else
        GameTooltip:SetText(row.name or "")
    end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------
-- A name for a list, or a yes/no, in the same dialog border.
function A:AskText(owner, title, text, onAccept)
    local f = self.askDialog
    if not f then
        f = UI.Dialog(owner, title, 360, 132)
        f.box = UI.Input(f, 290, nil)
        f.box:SetMaxLetters(48)
        f.box:SetPoint("TOP", 0, -52)
        f.ok = UI.Button(f, OKAY or "OK", 110, function()
            local value = strtrim(f.box:GetText() or "")
            if value == "" then return end
            f:Hide()
            if f.onAccept then f.onAccept(value) end
        end)
        f.ok:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 18)
        f.cancel = UI.Button(f, CANCEL or "Cancel", 110, function() f:Hide() end)
        f.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 18)
        f.box:SetScript("OnEnterPressed", function() f.ok:Click() end)
        f.box:SetScript("OnEscapePressed", function() f:Hide() end)
        self.askDialog = f
    end
    f.title:SetText(title)
    f.onAccept = onAccept
    f.box:SetText(text or "")
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
    return f
end

function A:Confirm(owner, text, onAccept)
    self.confirmDialogs = self.confirmDialogs or {}
    local f = self.confirmDialogs[owner]
    if not f then
        f = UI.Dialog(owner, "", 380, 124)
        f.title:SetFontObject("GameFontHighlight")
        f.title:SetWidth(320)
        f.title:SetWordWrap(true)
        f.yes = UI.Button(f, YES or "Yes", 110, function()
            f:Hide()
            if f.onAccept then f.onAccept() end
        end)
        f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 18)
        f.no = UI.Button(f, NO or "No", 110, function() f:Hide() end)
        f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 18)
        self.confirmDialogs[owner] = f
    end
    f.title:SetText(text)
    f.onAccept = onAccept
    f:Show()
    return f
end
