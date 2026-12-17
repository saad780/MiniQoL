local _, ns = ...
if not ns.Explorer.loaded then return end
local E, T = ns.Explorer, ns.Theme
local QUERY_LIMIT = 40
local slots = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 13, 15, 16, 17, 18 }
local query, kind, gearSlot = "", "all", nil
local searchView = { page = 1 }
local function ResetScroll()
    ns.scroll:SetVerticalScroll(0)
    ns:Refresh()
end

local function SearchFromStart()
    searchView = { page = 1 }
    ResetScroll()
end

local function Browse(result)
    searchView = { page = 1, parent = searchView, result = result }
    if result.relatedID and (result.sourceCount or 0) <= 1 then
        searchView.lookup = result.relatedID
    end
    ResetScroll()
end

local function Visible(page)
    return ns:Showing(page)
end

local function PlaceText(result)
    local map = E.MapName(result.mapID) or ""
    if not E.Located(result.mapID, result.x, result.y) then return map end
    return ("%s · %.1f, %.1f"):format(map, result.x * 100, result.y * 100)
end

local function SingleLine(parent, font, color, width, point, x, y)
    local text = T:Text(parent, "", font, width, color)
    text:SetPoint(point, x, y)
    text:SetWordWrap(false)
    return text
end

local function ResultRow(key, y, result)
    local terms, explanation = E:SourceDetails(result)
    local height = terms and 62 or 46
    local row = ns:Row("explorer." .. key, height)
    if not row.name then
        T:Chrome(row, T.BG_CARD, T.RULE)
        local icon = CreateFrame("Button", nil, row)
        row.item = icon
        icon:SetSize(28, 28)
        icon:SetPoint("LEFT", 9, 0)
        icon:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. row.result.itemID)
            GameTooltip:Show()
        end)
        icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        icon:SetScript("OnClick", function()
            local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
            local _, link = getInfo(row.result.itemID)
            if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
        end)
        row.name = SingleLine(row, "GameFontHighlight", T.TEXT, 345, "TOPLEFT", 46, -7)
        row.detail = SingleLine(row, "GameFontDisableSmall", T.MUTED, 452, "BOTTOMLEFT", 46, 7)
        row.terms = SingleLine(row, "GameFontHighlightSmall", T.TEXT, 452, "BOTTOMLEFT", 46, 7)
        row.gain = SingleLine(row, "GameFontHighlightSmall", T.GOOD, 105, "TOPLEFT", 395, -8)
        row.gain:SetJustifyH("RIGHT")
        row.waypoint = T:Button(row, "Waypoint", 103, 24, function() E.Waypoint(row.result) end)
        row.waypoint:SetPoint("RIGHT", -8, 0)
    end
    row.result = result
    local multi = (result.sourceCount or 0) > 1
    local codex = ns.WorldCodex
    local questID = codex and codex.running and ns:ModuleOn("WorldCodex") and result.key and result.key:match("^quest:(%d+)$")
    row.codexQuest = questID
    local browse = questID or result.stock or multi or result.relatedID ~= nil
    if browse and not row.browse then
        row.browse = T:Button(row, "", 105, 24, function()
            if row.codexQuest then ns.WorldCodex:Open("quest:" .. row.codexQuest)
            else Browse(row.result) end
        end)
        row.browse:SetPoint("RIGHT", row.waypoint, "LEFT", -6, 0)
    end
    if row.browse then
        row.browse:SetShown(browse and true or false)
        if browse then
            row.browse:SetText(questID and "Quest details" or result.stock and "Stock"
                or multi and ("Sources (%d)"):format(result.sourceCount) or "Find item")
        end
    end
    row.detail:SetWidth(browse and 362 or 452)
    row.terms:SetWidth(browse and 362 or 452)
    row:SetPoint("TOPLEFT", 0, -y)
    row.name:SetPoint("TOPLEFT", result.itemID and 46 or 10, -7)
    row.detail:SetPoint("BOTTOMLEFT", result.itemID and 46 or 10, terms and 23 or 7)
    row.terms:SetText(terms or "")
    row.terms:SetShown(terms ~= nil)
    row.explanation = explanation
    row.item:SetShown(result.itemID ~= nil)
    if result.itemID then
        local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
        row.item:SetNormalTexture(result.icon or (getIcon and getIcon(result.itemID)) or 134400)
    end
    local place = PlaceText(result)
    local detail = result.detail or ""
    if result.note then detail = result.note .. " · " .. detail end
    if result.effects then detail = "Review item effects · " .. detail
    elseif result.estimatedProc then detail = "Includes on-hit estimate · " .. detail
    elseif result.effectNotes then detail = "Set comparison · " .. detail end
    if result.slot then detail = Gearwise.slotNames[result.slot] .. " · " .. detail end
    if place ~= "" then detail = detail .. " · " .. place end
    local label = result.name
    if result.size and not result.sourceRow then label = label .. "  ·  " .. result.size .. " slots" end
    if result.level and result.level > 1 and not result.sourceRow then
        label = label .. "  ·  Lv " .. result.level
    end
    row.name:SetText(label)
    row.detail:SetText(detail)
    row.gain:SetText(result.planOnly and "Set option" or result.breakEven and ("%.2f/min"):format(result.breakEven)
        or result.delta and (result.delta < 0.1 and "<0.1 score" or ("+%.1f score"):format(result.delta)) or "")
    row.waypoint:SetShown(E.Located(result.mapID, result.x, result.y) and true or false)
    -- Long creature and quest names still have access to the full location text.
    if not row.hasTip then
        T:Tip(row, function() return row.result.name end, function()
            local item, text = row.result, row.detail:GetText()
            if row.terms:IsShown() then text = text .. "\n" .. row.terms:GetText() end
            if row.explanation then text = text .. "\n" .. row.explanation end
            if item.planOnly or item.breakEven then text = text .. ("\nCurrent estimate %+.1f score."):format(item.delta)
            elseif item.empty then text = text .. "\nFills an empty slot."
            elseif item.percent then text = text .. ("\n%.1f%% above the equipped slot score."):format(item.percent) end
            if item.effectNotes then text = text .. "\n" .. table.concat(item.effectNotes, "\n") end
            if item.effects then text = text .. "\nSome item effects or set bonuses are outside the score." end
            if item.itemID and not item.slot then text = text .. "\nItem ID " .. item.itemID end
            return text
        end)
        row.hasTip = true
    end
    return y + height + 4
end

local searchGeneration = 0
local function UpdateQuery(text)
    query = text
    searchGeneration = searchGeneration + 1
    local generation = searchGeneration
    C_Timer.After(0.18, function()
        if generation == searchGeneration and Visible("worldsearch") then SearchFromStart() end
    end)
end

function E:OpenSearch(text)
    searchGeneration = searchGeneration + 1
    searchView = { page = 1 }
    query, kind = text, "all"
    ns:ShowPage("worldsearch")
    ns.rows["explorer.search"].edit:SetFocus()
end

local sourceFilters = { "all", "vendor", "gather", "loot", "craft", "quest", "chest" }
local sourceNames = {vendor="Vendors", gather="Gathering", loot="Drops", craft="Crafting",
    quest="Quests", chest="Containers", all="All sources"}

local function FilterSources(view, y)
    local first = view.groups and next(view.groups)
    if not first or not next(view.groups, first) then return y end
    local row = ns:Row("explorer.sources", 30)
    row:SetPoint("TOPLEFT", 0, -y)
    row.filters = row.filters or {}
    local x = 0
    for _, filter in ipairs(sourceFilters) do
        local button = row.filters[filter]
        if filter == "all" or view.groups[filter] then
            if not button then
                button = T:Button(row, sourceNames[filter], 85, 22, function()
                    searchView.filter = filter ~= "all" and filter or nil
                    searchView.page = 1
                    ResetScroll()
                end)
                row.filters[filter] = button
            end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", x, 0)
            button:SetPrimary((view.filter or "all") == filter)
            button:Show()
            x = x + 91
        elseif button then button:Hide() end
    end
    return y + 30
end

local function SearchPage(y, results, total)
    local view = searchView
    local pages = math.max(1, math.ceil(total / QUERY_LIMIT))
    view.page = math.min(view.page, pages)
    local first = (view.page - 1) * QUERY_LIMIT + 1
    local last = math.min(first + QUERY_LIMIT - 1, total)
    local row = ns:Row("explorer.pages", 30)
    if not row.status then
        row.back = T:Button(row, "Back", 60, 22, function()
            searchView = searchView.parent or {page=1}
            ResetScroll()
        end)
        row.back:SetPoint("TOPLEFT", 0, 0)
        row.status = SingleLine(row, "GameFontHighlightSmall", T.MUTED, 332, "TOPLEFT", 0, -4)
        row.prev = T:Button(row, "Previous", 74, 22, function()
            searchView.page = math.max(1, searchView.page - 1)
            ResetScroll()
        end)
        row.prev:SetPoint("TOPRIGHT", -80, 0)
        row.next = T:Button(row, "Next", 74, 22, function()
            searchView.page = searchView.page + 1
            ResetScroll()
        end)
        row.next:SetPoint("TOPRIGHT", 0, 0)
    end
    row:SetPoint("TOPLEFT", 0, -y)
    row.back:SetShown(view.parent ~= nil)
    row.prev:SetShown(pages > 1)
    row.next:SetShown(pages > 1)
    row.prev:SetEnabled(view.page > 1)
    row.next:SetEnabled(view.page < pages)
    local what = view.result and ((view.result.stock and "Stock at " or "Sources for ") .. view.result.name) or "Results"
    if view.lookup then what = "Item needed for " .. view.result.name end
    row.status:ClearAllPoints()
    row.status:SetPoint("TOPLEFT", view.parent and 68 or 0, -4)
    if view.filter then what = sourceNames[view.filter] .. " for " .. view.result.name end
    row.status:SetWidth(view.parent and 402 or 470)
    row.status:SetText(("%d–%d of %d  ·  %s"):format(first, last, total, what))
    y = FilterSources(view, y + 30)
    for i = first, last do y = ResultRow("search." .. (i - first + 1), y, results[i]) end
    return y
end

function E:RenderSearch(y)
    local row = ns:Row("explorer.search", 68)
    row:SetPoint("TOPLEFT", 0, -y)
    if not row.edit then
        local field = CreateFrame("Frame", nil, row, "BackdropTemplate")
        T:Chrome(field, { 0.028, 0.026, 0.022, 0.9 }, T.BORDER)
        field:SetPoint("TOPLEFT", 0, 0)
        field:SetPoint("TOPRIGHT", 0, 0)
        field:SetHeight(29)
        local edit = CreateFrame("EditBox", nil, field)
        row.edit = edit
        edit:SetAllPoints()
        edit:SetFontObject("ChatFontNormal")
        edit:SetTextInsets(10, 30, 0, 0)
        edit:SetTextColor(T.Color(T.TEXT))
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(80)
        local hint = T:Text(edit, "Try sword vendor, leather boots, copper ore, a zone or an item ID…", "GameFontDisableSmall", 500, T.MUTED)
        hint:SetPoint("LEFT", 10, 0)
        local clear = T:CloseButton(field, function() UpdateQuery(""); edit:SetText(""); edit:SetFocus() end)
        clear:SetSize(18, 18)
        clear:SetPoint("RIGHT", -7, 0)
        clear:SetFrameLevel(edit:GetFrameLevel() + 2)
        edit:SetScript("OnTextChanged", function(self, typed)
            local text = self:GetText()
            hint:SetShown(text == "")
            clear:SetShown(text ~= "")
            if typed then UpdateQuery(text) end
        end)
        edit:SetScript("OnEditFocusGained", function() field:SetBackdropBorderColor(T.Color(T.BORDER_HI)) end)
        edit:SetScript("OnEditFocusLost", function() field:SetBackdropBorderColor(T.Color(T.BORDER)) end)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); SearchFromStart() end)
        row.filters = {}
        for i, filter in ipairs(self.searchKinds) do
            local button = T:Button(row, filter[2], 75, 22, function() kind = filter[1]; SearchFromStart() end)
            button:SetPoint("TOPLEFT", (i - 1) * 80, -36)
            row.filters[i] = button
        end
        hint:SetShown(query == "")
        clear:SetShown(query ~= "")
    end
    if row.edit:GetText() ~= query then row.edit:SetText(query) end
    for i, filter in ipairs(self.searchKinds) do row.filters[i]:SetPrimary(filter[1] == kind) end
    y = y + 68
    if #query:match("^%s*(.-)%s*$") < 2 then
        return ns:Note("finder.status", "Type at least two characters to search.", y)
    end
    local focus = searchView.result
    local results, total
    if searchView.lookup then results, total = self:Search("item:" .. searchView.lookup, "item")
    elseif focus and focus.stock then results, total = self:SearchStock(focus)
    elseif focus then results, total, searchView.groups = self:SearchSources(focus, searchView.filter)
    else results, total = self:Search(query, kind) end
    if total == 0 then
        if focus then
            searchView = {page=1}
            results, total = self:Search(query, kind)
            if total > 0 then return SearchPage(y, results, total) end
        end
        return ns:Note("finder.status", "No matches. Try fewer words or another category.", y)
    end
    return SearchPage(y, results, total)
end

local function NearbyVisible() return Visible("nearby") end

local function RefreshNearby()
    if NearbyVisible() then ns:Refresh() end
end

local refreshTimer
local function RefreshGearSoon()
    if refreshTimer or not NearbyVisible() then return end
    refreshTimer = C_Timer.NewTimer(0.45, function()
        refreshTimer = nil
        RefreshNearby()
    end)
end

local events = CreateFrame("Frame")
local merchantQueued = false
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
    "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "CHARACTER_POINTS_CHANGED",
    "SKILL_LINES_CHANGED", "UPDATE_FACTION", "SPELLS_CHANGED", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
    "PLAYERBANKBAGSLOTS_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, id, success)
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        if merchantQueued then return end
        merchantQueued = true
        C_Timer.After(0, function()
            merchantQueued = false
            if E:RecordMerchantPrices() and NearbyVisible() then ns:Refresh() end
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        if success then E:UpgradeItemArrived(id) end
        local effects = Gearwise and Gearwise.Effects
        if success and effects and effects.waitingForStorage[id] then
            effects.waitingForStorage[id] = nil
            E:CancelUpgrades()
            RefreshGearSoon()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        RefreshNearby()
    elseif event == "BAG_UPDATE_DELAYED" then
        if E.scan then E.scan.checkBags = true end
        RefreshGearSoon()
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
        RefreshGearSoon()
    else
        E:CancelUpgrades()
        RefreshGearSoon()
    end
end)

local function SelectSlot(button)
    if not MenuUtil or not MenuUtil.CreateContextMenu then return end
    ns.ContextMenu(button, function(_, root)
        local function add(slot, label)
            root:CreateRadio(label, function() return gearSlot == slot end, function() gearSlot = slot; ResetScroll() end)
        end
        add(nil, "All slots")
        for _, slot in ipairs(slots) do add(slot, Gearwise.slotNames[slot]) end
    end)
end

-- Gearwise also rebuilds its profile when item data arrives. Only an actual
-- scoring change should invalidate comparisons already made in this scan.
local function SameBuild(scan, current)
    local old = scan.profile
    if old == current then return true end
    if old.key ~= current.key or old.class ~= current.class or old.level ~= current.level
        or old.leveling ~= current.leveling or old.meleeDPS ~= current.meleeDPS or old.rangedDPS ~= current.rangedDPS then
        return false
    end
    for key, value in pairs(old.weights) do if current.weights[key] ~= value then return false end end
    for key in pairs(current.weights) do if old.weights[key] == nil then return false end end
    scan.profile = current
    return true
end

local function RenderGearGroup(key, title, results, y)
    local shown = 0
    for _, result in ipairs(results) do
        if not gearSlot or gearSlot == result.slot then
            if shown == 0 then y = ns:Section("nearby." .. key, title, y) end
            shown = shown + 1
            y = ResultRow("gear." .. key .. "." .. shown, y, result)
            if shown == (gearSlot and 20 or 40) then break end
        end
    end
    return y, shown
end

function E:RenderNearby(y)
    if not (Gearwise and Gearwise.Compare and Gearwise.profile) then
        return ns:Note("nearby.status", "Switch Gear on in Mini QoL to compare gear.", y)
    end
    if not (self.gear or self.loaders.gear) then
        return ns:Note("nearby.status", "Gear source data is missing from this Mini QoL build.", y)
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return ns:Note("nearby.status", "Your current zone is unavailable.", y) end
    local row = ns:Row("explorer.gear.controls", 33)
    row:SetPoint("TOPLEFT", 0, -y)
    if not row.slot then
        row.slot = T:Button(row, "All slots", 120, 24, function() SelectSlot(row.slot) end)
        row.slot:SetPoint("TOPLEFT", 0, 0)
        row.build = SingleLine(row, "GameFontDisableSmall", T.MUTED, 364, "TOPLEFT", 131, -6)
        T:Button(row, "Refresh", 90, 24, function() E:CancelUpgrades(); ResetScroll() end):SetPoint("TOPRIGHT", 0, 0)
    end
    row.slot:SetText(gearSlot and Gearwise.slotNames[gearSlot] or "All slots")
    local profile = Gearwise.profile
    row.build:SetText(profile.label and ("Score gain for " .. profile.label .. " " .. (profile.className or "")) or "Gear score gain")
    y = y + 33
    local inCombat = InCombatLockdown()
    local zone = E.Zone(mapID)
    local scan = self.scan
    if scan and (scan.zone ~= zone or scan.slot ~= gearSlot or not SameBuild(scan, profile)
        or (not inCombat and scan:BagEquipmentChanged())) then
        self:CancelUpgrades()
        scan = nil
    end
    if inCombat and (not scan or not scan.nearby or scan.checkBags) then
        return ns:Note("nearby.status", "Gear comparisons resume after combat.", y)
    end
    if not scan then
        self:StartUpgrades(gearSlot, RefreshNearby, NearbyVisible)
        scan = self.scan
    end
    scan:resume()
    if not scan.nearby then return ns:Note("nearby.status", "Checking gear sources against your equipped items…", y) end
    local localCount, outsideCount
    y, localCount = RenderGearGroup("local", E.MapName(zone) or "Current zone", scan.nearby, y)
    y, outsideCount = RenderGearGroup("outside", "Other zones · selected upgrades", scan.elsewhere, y)
    y = RenderGearGroup("sets", "Local set options with pieces you own", scan.setOptions, y)
    y = RenderGearGroup("procs", "Local on-hit effects with an unknown rate", scan.procOptions, y)
    if scan.checkingElsewhere then
        y = ns:Note("nearby.status", inCombat and "Gear comparisons resume after combat." or "Checking other zones…", y)
    elseif localCount + outsideCount == 0 and not next(scan.pending) then
        y = ns:Note("nearby.empty", "No scored upgrades found among the known sources checked.", y)
    end
    if next(scan.pending) then y = ns:Note("nearby.pending", "Waiting for item data for some gear. Results update as it arrives.", y) end
    return y
end
