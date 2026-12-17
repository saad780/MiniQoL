local _, ns = ...
local Codex, T = ns.WorldCodex, ns.Theme
local Read, Text = Codex.Read, Codex.Text
local KEY, ACTION = "`", "MINIQOL_WORLDCODEX"
BINDING_NAME_MINIQOL_WORLDCODEX = "Toggle World Codex"
local ROW_HEIGHT, LIMIT = 43, 40
local scopes = { { "all", "All" }, { "quests", "Quests" }, { "item", "Items" }, { "npc", "NPCs" },
    { "place", "Places" }, { "object", "Objects" }, { "recipe", "Recipes" }, { "character", "Character" } }
local frame, owner, captured
local scope, results, cursor, selected = "all", {}, 1, nil
local pending, generation, programmatic = false, 0, false
local history = {}

local function Waypoint(point)
    if Read(InCombatLockdown) then ns:Print("Set this waypoint after combat."); return end
    local navigation = Wayfinder and Wayfinder.db and Wayfinder.Navigation
    if navigation then navigation:SetWaypointOnMap(point.mapID, point.x, point.y, point.name); return end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and Read(C_Map.CanSetUserWaypointOnMap, point.mapID) == true then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(point.mapID, point.x, point.y))
        Read(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    else
        ns:Print("A waypoint cannot be placed on this map.")
    end
end

local function ItemTip(button)
    local link = button.data.link
    local item = link and (link.link or (link.itemID and ("item:" .. link.itemID)))
    local spell = link and link.spellID and ("spell:" .. link.spellID)
    if not item and not spell then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    Read(GameTooltip.SetHyperlink, GameTooltip, item or spell)
    GameTooltip:Show()
end

local function OpenRelated(query)
    history[#history + 1] = { query = frame.edit:GetText(), scope = scope, key = selected and selected.key }
    Codex:Query(query, scope, true)
end

local function OpenMap(mapID)
    if Read(InCombatLockdown) then ns:Print("Open the world map after combat."); return end
    if OpenWorldMap then Read(OpenWorldMap, mapID); return end
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then Read(ToggleWorldMap) end
    Read(WorldMapFrame and WorldMapFrame.SetMapID, WorldMapFrame, mapID)
end

local function Back()
    local prior = table.remove(history)
    if prior then Codex:Query(prior.query, prior.scope, prior.key) end
end

local function ScrollArea(parent, x, top, width, bottom)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x, -top)
    box:SetPoint("BOTTOMLEFT", x, bottom)
    box:SetWidth(width)
    T:Chrome(box, T.BG_CARD, T.RULE)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 5, -4)
    scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width - 27, 1)
    scroll:SetScrollChild(child)
    return scroll, child
end

local function Brief(row)
    local detail, place = row.detail, Codex.Place(row)
    if detail and place then return detail .. " · " .. place end
    return detail or place or ""
end

local function WorldDetails(row)
    local lines = {}
    local function put(text, point, link)
        lines[#lines + 1] = { text = text, point = point, link = link }
    end
    if Codex.Located(row) then put(Codex.Place(row), row) end
    if row.itemID then put("Item #" .. row.itemID, nil, { itemID = row.itemID }) end
    local explorer = ns.Explorer
    if row.entry and explorer and explorer.SearchSources then
        local sources = explorer:SearchSources(row)
        if #sources > 0 then lines[#lines + 1] = { text = "Sources", heading = true } end
        for i = 1, math.min(#sources, 25) do
            local source = sources[i]
            put(source.name .. " · " .. Brief(source), source)
        end
        if #sources > 25 then put(("%d more sources in World Search"):format(#sources - 25)) end
    end
    return row.detail or Codex.Place(row) or "", lines, "MiniQoL World Search"
end

local function DetailLine(index)
    local line = frame.detailLines[index]
    if line then return line end
    line = CreateFrame("Frame", nil, frame.detailChild)
    line.body = T:Text(line, "", "GameFontHighlightSmall", nil, T.TEXT)
    line.body:SetPoint("TOPLEFT", 7, -3)
    line.body:SetWordWrap(true)
    line.map = T:Button(line, "Map", 48, 21, function() Waypoint(line.data.point) end)
    line.map:SetPoint("TOPRIGHT", -2, -1)
    line.link = T:Button(line, "Item", 48, 21, function()
        local link = line.data.link
        local query = link.query or (link.questID and ("quest:" .. link.questID))
        if link.mapID then OpenMap(link.mapID); return end
        if query and (not link.itemID or not Read(IsShiftKeyDown)) then OpenRelated(query); return end
        if not link.itemID then return end
        local _, cached = Read(C_Item and C_Item.GetItemInfo or GetItemInfo, link.itemID)
        local hyperlink = link.link or Text(cached)
        if hyperlink and HandleModifiedItemClick then HandleModifiedItemClick(hyperlink) end
    end)
    line.link:SetPoint("TOPRIGHT", -2, -1)
    line.link:HookScript("OnEnter", function() ItemTip(line.link) end)
    line.link:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame.detailLines[index] = line
    return line
end

local function RenderDetails(keepScroll)
    local offset = keepScroll and frame.details:GetVerticalScroll() or 0
    local meta, lines, source = "", {}, nil
    if selected then
        if selected.questID then meta, lines, source = Codex:QuestDetails(selected)
        else
            if Codex.CharacterDetails then meta, lines, source = Codex:CharacterDetails(selected) end
            if not lines and Codex.LibraryDetails then meta, lines, source = Codex:LibraryDetails(selected) end
            if not lines then meta, lines, source = WorldDetails(selected) end
        end
    end
    frame.detailTitle:SetText(selected and selected.name or "Select a result")
    frame.meta:SetText(meta)
    frame.source:SetText(source or "")
    frame.back:SetShown(#history > 0)
    local world = selected and not selected.questID and (not selected.type or selected.type == "item" or selected.type == "npc")
    frame.world:SetShown(world and ns.Explorer and ns.Explorer.OpenSearch ~= nil or false)
    local y = 0
    for i, data in ipairs(lines) do
        local line = DetailLine(i)
        line.data, line.link.data = data, data
        local link = data.link
        local hasMap = Codex.Located(data.point)
        local hasLink = link and (link.query or link.questID or link.itemID or link.link or link.mapID or link.spellID)
        local place = not data.heading and Codex.Place(data.point)
        local text = data.text
        if place and place ~= text then text = text .. "\n" .. place end
        local reserve = hasMap and hasLink and 118 or ((hasMap or hasLink) and 65 or 15)
        line.body:SetWidth(frame.detailChild:GetWidth() - reserve)
        line.body:SetText(text)
        line.body:SetTextColor(T.Color(data.heading and T.GOLD or T.TEXT))
        line.map:SetShown(hasMap and true or false)
        line.link:SetShown(hasLink and true or false)
        if hasLink then
            line.link:ClearAllPoints()
            line.link:SetPoint("TOPRIGHT", hasMap and -54 or -2, -1)
            local verb = (link.query or link.questID) and "Open" or (link.spellID and "Spell" or "Item")
            line.link:SetText(link.mapID and "Map" or verb)
        end
        local height = math.max((hasMap or hasLink) and 25 or 19, line.body:GetStringHeight() + (data.heading and 11 or 8))
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetSize(frame.detailChild:GetWidth(), height)
        line:Show()
        y = y + height
    end
    for i = #lines + 1, #frame.detailLines do frame.detailLines[i]:Hide() end
    frame.detailChild:SetHeight(math.max(y, 1))
    frame.details:UpdateScrollChildRect()
    frame.details:SetVerticalScroll(math.min(offset, frame.details:GetVerticalScrollRange()))
end

local function PaintResults()
    for i, button in ipairs(frame.resultsButtons) do
        local row = results[i]
        button:SetShown(row ~= nil)
        if row then
            button.name:SetText(row.name)
            button.detail:SetText(Brief(row))
            button.active:SetShown(i == cursor)
        end
    end
end

local function MoveCursor(index)
    cursor = math.max(1, math.min(index, #results))
    local top, bottom = (cursor - 1) * ROW_HEIGHT, cursor * ROW_HEIGHT
    local scrolled, height = frame.results:GetVerticalScroll(), frame.results:GetHeight()
    if top < scrolled then frame.results:SetVerticalScroll(top)
    elseif bottom > scrolled + height then frame.results:SetVerticalScroll(bottom - height) end
    PaintResults()
end

local function Pick(index)
    if not results[index] then return end
    selected = results[index]
    MoveCursor(index)
    RenderDetails()
end

local function RefreshResults(reset, activate)
    local old = not reset and results[cursor] and results[cursor].key
    local query = frame.edit:GetText()
    frame.lastQuery = query
    local _, currentScope = Codex.QueryParts(query, scope)
    local total, questData
    results, pending, total, questData = Codex:Search(query, scope, LIMIT)
    if reset then cursor, selected = 1, nil; frame.results:SetVerticalScroll(0) end
    local toOpen
    for i, row in ipairs(results) do
        if row.key == old then cursor = i end
        if row.key == activate or (activate == true and i == 1) then toOpen = i end
    end
    cursor = math.max(1, math.min(cursor, #results))
    local status = ""
    if #query >= 2 or query:match("^#?%d+$") then
        if pending then status = ("%d results · indexing catalog…"):format(total)
        elseif currentScope == "quests" and not questData then status = ("%d results · current log and local catalog"):format(total)
        elseif total >= LIMIT then status = ("Showing the first %d matches"):format(LIMIT)
        else status = total == 0 and "No matches" or ("%d %s"):format(total, total == 1 and "result" or "results") end
    end
    frame.status:SetText(status)
    frame.resultsChild:SetHeight(math.max(1, #results * ROW_HEIGHT))
    frame.results:UpdateScrollChildRect()
    PaintResults()
    if toOpen then Pick(toOpen)
    elseif reset then RenderDetails() end
end

local function UpdateScopes()
    local _, category = Codex.QueryParts(frame.edit:GetText(), scope)
    for key, button in pairs(frame.tabs) do
        button:SetPrimary(key == category or (key == "character" and frame.tabs[category] == nil))
    end
end

local function ScheduleSearch()
    generation = generation + 1
    local current = generation
    C_Timer.After(0.15, function()
        if current == generation and frame:IsShown() then UpdateScopes(); RefreshResults(true) end
    end)
end

local function BuildWindow()
    local width = math.min(910, UIParent:GetWidth() - 35)
    local height = math.min(635, UIParent:GetHeight() - 42)
    local listWidth = math.floor(width * 0.36)
    frame = CreateFrame("Frame", "MiniQoLWorldCodexFrame", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(width, height)
    frame:SetPoint("CENTER", 0, 28)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    T:Window(frame, 40)
    tinsert(UISpecialFrames, frame:GetName())
    frame:SetScript("OnHide", function() frame.edit:ClearFocus(); generation = generation + 1 end)

    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT", 1, -1)
    drag:SetPoint("TOPRIGHT", -45, -1)
    drag:SetHeight(39)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    T:Text(drag, "World Codex", "GameFontNormalLarge", nil, T.GOLD):SetPoint("LEFT", 15, 0)
    T:CloseButton(frame, function() frame:Hide() end):SetPoint("TOPRIGHT", -12, -11)

    local edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    frame.edit = edit
    edit:SetPoint("TOPLEFT", 16, -51)
    edit:SetPoint("TOPRIGHT", -16, -51)
    edit:SetHeight(29)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(160)
    local hint = T:Text(edit, "Search by name, ID, or link", "GameFontDisable", nil, T.MUTED)
    hint:SetPoint("LEFT", 8, 0)
    edit:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if not programmatic then ScheduleSearch() end
    end)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    edit:SetScript("OnEnterPressed", function()
        if frame.lastQuery ~= edit:GetText() then
            generation = generation + 1
            UpdateScopes()
            RefreshResults(true)
        end
        Pick(cursor)
    end)
    edit:SetScript("OnKeyDown", function(_, key)
        if key == "UP" or key == "DOWN" then MoveCursor(cursor + (key == "UP" and -1 or 1)) end
        if key == KEY and GetTime() - frame.openedAt > 0.15 then frame:Hide() end
    end)
    edit:SetScript("OnChar", function(self, ch)
        if ch == KEY then
            programmatic = true
            self:SetText(self:GetText():gsub(KEY, ""))
            programmatic = false
            if GetTime() - frame.openedAt > 0.15 then frame:Hide() end
        end
    end)

    frame.tabs = {}
    local tabWidth = math.min(70, math.floor((width - 102) / #scopes) - 5)
    for i, def in ipairs(scopes) do
        local button = T:Button(frame, def[2], tabWidth, 23, function()
            local input = Codex.QueryParts(edit:GetText(), scope)
            Codex:Query(input, def[1])
        end)
        button:SetPoint("TOPLEFT", 14 + (i - 1) * (tabWidth + 5), -86)
        frame.tabs[def[1]] = button
    end
    T:Tip(frame.tabs.character, "Character search", "Spells, talents, achievements, keybindings, and your recorded bags and banks.")
    frame.back = T:Button(frame, "Back", 58, 22, Back)
    frame.back:SetPoint("TOPRIGHT", -14, -86)

    frame.results, frame.resultsChild = ScrollArea(frame, 12, 116, listWidth, 33)
    frame.resultsButtons = {}
    for i = 1, LIMIT do
        local button = CreateFrame("Button", nil, frame.resultsChild)
        button:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        button:SetSize(frame.resultsChild:GetWidth(), ROW_HEIGHT - 2)
        button.active = button:CreateTexture(nil, "BACKGROUND")
        button.active:SetAllPoints()
        button.active:SetColorTexture(T.Color(T.BG_ACTIVE))
        button:SetHighlightTexture(T.SOLID)
        button:GetHighlightTexture():SetVertexColor(T.Color(T.BG_HOVER))
        button.name = T:Text(button, "", "GameFontHighlight", button:GetWidth() - 12, T.TEXT)
        button.name:SetPoint("TOPLEFT", 7, -6)
        button.name:SetWordWrap(false)
        button.detail = T:Text(button, "", "GameFontDisableSmall", button:GetWidth() - 12, T.MUTED)
        button.detail:SetPoint("TOPLEFT", 7, -23)
        button.detail:SetWordWrap(false)
        button:SetScript("OnClick", function() Pick(i) end)
        frame.resultsButtons[i] = button
    end
    local detailX = listWidth + 20
    local detailWidth = width - detailX - 12
    frame.detailTitle = T:Text(frame, "", "GameFontNormalLarge", detailWidth, T.GOLD)
    frame.detailTitle:SetPoint("TOPLEFT", detailX + 4, -119)
    frame.detailTitle:SetWordWrap(false)
    frame.meta = T:Text(frame, "", "GameFontHighlightSmall", detailWidth - 8, T.MUTED)
    frame.meta:SetPoint("TOPLEFT", detailX + 4, -144)
    frame.details, frame.detailChild = ScrollArea(frame, detailX, 177, detailWidth, 33)
    frame.detailLines = {}
    frame.status = T:Text(frame, "", "GameFontHighlightSmall", listWidth, T.MUTED)
    frame.status:SetPoint("BOTTOMLEFT", 14, 11)
    frame.source = T:Text(frame, "", "GameFontDisableSmall", nil, T.MUTED)
    frame.source:SetPoint("BOTTOMLEFT", detailX + 4, 11)
    frame.world = T:Button(frame, "World Search", 92, 20, function()
        local query = selected.itemID and ("item:" .. selected.itemID) or selected.name
        frame:Hide()
        ns.Explorer:OpenSearch(query)
    end)
    frame.world:SetPoint("BOTTOMRIGHT", -12, 6)
end

function Codex:Query(query, filter, activate)
    scope = filter or scope
    generation = generation + 1
    programmatic = true
    frame.edit:SetText(query)
    programmatic = false
    UpdateScopes()
    RefreshResults(true, activate)
end

function Codex:IndexChanged(kind, id)
    if not (frame and frame:IsShown()) then return end
    if kind == "quests" or kind == "catalog" then
        if pending and frame.lastQuery == frame.edit:GetText() then RefreshResults(false) end
    elseif selected and (not id or id == selected.questID or id == selected.itemID) then
        RenderDetails(true)
    end
end

function Codex:Open(query)
    if not self.running or not ns:ModuleOn("WorldCodex") then return end
    if not frame then BuildWindow() end
    frame.openedAt = GetTime()
    frame:Show()
    if query and query ~= "" then
        history = {}
        local _, _, id, explicit = Codex.QueryParts(query, "all")
        self:Query(query, "all", id ~= nil and explicit)
    else
        RefreshResults(frame.lastQuery ~= frame.edit:GetText())
        UpdateScopes()
        RenderDetails(true)
    end
    frame.edit:SetFocus()
    frame.edit:HighlightText()
end

function Codex:Toggle()
    if frame and frame:IsShown() then frame:Hide(); return end
    self:Open()
end

local function Bind()
    if Read(InCombatLockdown) then return end
    local action = GetBindingAction(KEY, false)
    local wanted = ns:ModuleOn("WorldCodex") and (action == "" or action == "TERMINAL_TOGGLE")
    if wanted == captured then return end
    captured = wanted
    if wanted then SetOverrideBinding(owner, true, KEY, ACTION)
    else ClearOverrideBindings(owner) end
end

function Codex:Start()
    if self.running then return end
    self.running = true
    owner = CreateFrame("Frame")
    for _, event in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "QUEST_DATA_LOAD_RESULT", "QUEST_LOG_UPDATE",
        "TRADE_SKILL_LIST_UPDATE", "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
        "ACHIEVEMENT_EARNED", "ITEM_DATA_LOAD_RESULT",
        "BAG_UPDATE_DELAYED", "BANKFRAME_CLOSED" }) do
        owner:RegisterEvent(event)
    end
    owner:SetScript("OnEvent", function(_, event, id, success)
        if event == "QUEST_DATA_LOAD_RESULT" then self:RewardLoaded(id, success)
        elseif event == "QUEST_LOG_UPDATE" then self:IndexChanged("details")
        elseif event == "TRADE_SKILL_LIST_UPDATE" then self:SaveRecipeKnowledge()
        elseif event == "ITEM_DATA_LOAD_RESULT" then
            if success and selected and selected.itemID == id then self:IndexChanged("details", id) end
        elseif event == "UPDATE_BINDINGS" then self:InvalidateCharacter("binding"); Bind()
        elseif event == "SPELLS_CHANGED" then self:InvalidateCharacter("spell")
        elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" then self:InvalidateCharacter("talent")
        elseif event == "ACHIEVEMENT_EARNED" then self:InvalidateCharacter("achievement")
        elseif event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_CLOSED" then self:InvalidateCharacter("inventory")
        else Bind() end
    end)
    Bind()
end
