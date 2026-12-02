local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
---------------------------------------------------------------------------
-- QoL Buy: shopping lists, recent searches, results and buying
---------------------------------------------------------------------------
local Buy = {}
A.BuyView = Buy

local LEFT_W, TABS_H, FOOTER_H, HEADER_H = 236, 28, 30, 46

local TIME_LEFT = { AUCTION_TIME_LEFT1 or "Short", AUCTION_TIME_LEFT2 or "Medium",
    AUCTION_TIME_LEFT3 or "Long", AUCTION_TIME_LEFT4 or "Very long" }
A.TIME_LEFT = TIME_LEFT

local function scanCountdown(seconds)
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function paintScanTooltip()
    local last = A:LastScan()
    GameTooltip:ClearLines()
    GameTooltip:SetText("Full scan", 1, 1, 1)
    GameTooltip:AddDoubleLine("Last completed", last and date("%Y-%m-%d %H:%M:%S", last) or "No completed scan yet")
    if A.scan then
        GameTooltip:AddLine(A.scan.total and "Reading auction listings…" or "Waiting for auction listings…")
    elseif not AH.ReplicateItems then
        GameTooltip:AddLine("Full scans are unavailable on this client.")
    else
        local wait, completed, readyAt = A:ScanWait()
        if wait > 0 then
            local available = ("%s (%s remaining)"):format(date("%Y-%m-%d %H:%M:%S", readyAt), scanCountdown(wait))
            GameTooltip:AddDoubleLine("Next scan", available)
            if not completed then GameTooltip:AddLine("The most recent attempt did not finish.") end
        else
            GameTooltip:AddDoubleLine("Next scan", "Ready now")
        end
    end
    GameTooltip:Show()
end

function Buy:SearchText()
    local text = self.search:GetText():match("^%s*(.-)%s*$")
    return text:match("|Hitem:[^|]+|h%[(.-)%]|h") or text
end

function Buy:Draft()
    local s = A:SearchSpec(self.filters)
    s.text = self:SearchText()
    return s
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
function Buy:Build()
    self.filters = A:SearchSpec()
    self.page = "results"
    local tb = self.toolbar
    self.favorites = UI.Button(tb, "Favorites", 84, function() self:Search(A:SearchSpec(), true) end)
    self.favorites:SetPoint("LEFT", tb, "LEFT", 0, 0)
    UI.Tip(self.favorites, "Favorites", "Search for the items you have marked as favorites.")
    self.settings = self:SettingsButton()
    self.scanButton = UI.Button(tb, "Full scan", 132, function() A:FullScan() end)
    self.scanButton:SetPoint("RIGHT", self.settings, "LEFT", -4, 0)
    self.scanButton:SetMotionScriptsWhileDisabled(true)
    self.scanButton:HookScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        paintScanTooltip()
    end)
    local function hideScanTooltip(button)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
    self.scanButton:HookScript("OnLeave", hideScanTooltip)
    self.scanButton:HookScript("OnHide", hideScanTooltip)
    local elapsedSincePaint = 0
    self.scanButton:SetScript("OnUpdate", function(_, elapsed)
        elapsedSincePaint = elapsedSincePaint + elapsed
        if elapsedSincePaint >= 1 then
            elapsedSincePaint = 0
            self:PaintScanButton()
        end
    end)
    self.go = UI.Button(tb, "Search", 80, function() self:Search() end)
    self.go:SetPoint("RIGHT", self.scanButton, "LEFT", -14, 0)
    self.filterButton = UI.Button(tb, "Filters", 86, function() A:OpenFilters(self) end)
    self.filterButton:SetPoint("RIGHT", self.go, "LEFT", -4, 0)
    self.search = UI.SearchBox(tb, "Item name or link")
    self.search:SetPoint("LEFT", self.favorites, "RIGHT", 10, 0)
    self.search:SetPoint("RIGHT", self.filterButton, "LEFT", -8, 0)
    self.search:SetScript("OnEnterPressed", function() self:Search() end)
    self.search:HookScript("OnTextChanged", function() self:PaintControls() end)

    local body = self.body
    -- Left: shopping lists and recent searches.
    self.left = UI.Inset(body)
    self.left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -TABS_H)
    self.left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    self.left:SetWidth(LEFT_W)
    self.leftTabs = UI.TopTabs(body, { "Lists", "Recent" }, function(index) self:ShowLeft(index) end)
    self.leftTabs[1]:SetPoint("BOTTOMLEFT", self.left, "TOPLEFT", 6, -2)

    self.listPage = CreateFrame("Frame", nil, self.left)
    self.listPage:SetAllPoints()
    self.listDropdown = UI.Dropdown(self.listPage, LEFT_W - 20, function(_, root) self:ListMenu(root) end)
    self.listDropdown:SetPoint("TOPLEFT", 10, -10)
    if self.listDropdown.SetDefaultText then self.listDropdown:SetDefaultText("No shopping lists") end
    self.terms = UI.Table(self.listPage, { noHeader = true, rowHeight = 22,
        columns = { { draw = function(cell, row) cell.text:SetText(A:DescribeSearch(row.term, true)) end } },
        onClick = function(row, button, frame)
            if button == "RightButton" then self:TermMenu(frame, row) else self:Search(row.term) end
        end,
        onEnter = function(frame, row)
            GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
            GameTooltip:SetText(A:DescribeSearch(row.term), 1, 1, 1, 1, true)
            GameTooltip:AddLine("Click to search. Right-click to edit, move or remove.", nil, nil, nil, true)
            GameTooltip:Show()
        end })
    self.terms:SetPoint("TOPLEFT", 6, -40)
    self.terms:SetPoint("BOTTOMRIGHT", -4, 38)
    local half = (LEFT_W - 26) / 2
    self.searchList = UI.Button(self.listPage, "Search list", half, function() self:SearchList() end)
    self.searchList:SetPoint("BOTTOMLEFT", 9, 9)
    self.addTerm = UI.Button(self.listPage, "Add search", half, function() self:AddCurrent() end)
    self.addTerm:SetPoint("BOTTOMRIGHT", -9, 9)
    UI.Tip(self.addTerm, "Add search", "Adds what is in the search box, with its filters, to this list.")

    self.recentPage = CreateFrame("Frame", nil, self.left)
    self.recentPage:SetAllPoints()
    self.recent = UI.Table(self.recentPage, { noHeader = true, rowHeight = 22,
        columns = { { draw = function(cell, row) cell.text:SetText(A:DescribeSearch(row.term, true)) end } },
        onClick = function(row) self:Search(row.term) end,
        empty = "Your searches will be listed here." })
    self.recent:SetPoint("TOPLEFT", 6, -10)
    self.recent:SetPoint("BOTTOMRIGHT", -4, 38)
    self.clearRecent = UI.Button(self.recentPage, "Clear", half, function()
        wipe(A:Recent())
        self:PaintLeft()
    end)
    self.clearRecent:SetPoint("BOTTOM", 0, 9)

    -- Right: results, or one item's listings.
    self.main = CreateFrame("Frame", nil, body)
    self.main:SetPoint("TOPLEFT", body, "TOPLEFT", LEFT_W + 8, 0)
    self.main:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    self.resultsPage = CreateFrame("Frame", nil, self.main)
    self.resultsPage:SetAllPoints()
    local results = UI.Inset(self.resultsPage)
    results:SetPoint("TOPLEFT", 0, 0)
    results:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
    self.results = UI.Table(results, {
        columns = {
            { title = "Item", icon = true, sort = function(r) return r.name end, draw = UI.Cells.Item },
            { title = "iLvl", width = 56, align = "RIGHT", sortDown = true,
              sort = function(r) return r.itemLevel or 0 end, draw = UI.Cells.Number("itemLevel") },
            { title = "Available", width = 84, align = "RIGHT", sortDown = true,
              sort = function(r) return r.count or 0 end, draw = UI.Cells.Number("count") },
            { title = "Lowest price", width = 128, align = "RIGHT",
              sort = function(r) return r.price or math.huge end, draw = UI.Cells.Money("price") },
        },
        onClick = function(row) self:OpenItem(row) end,
        onEnter = UI.ItemTooltip,
        empty = "Search for an item, browse with Filters, or pick a shopping list." })
    self.results:SetPoint("TOPLEFT", 4, -4)
    self.results:SetPoint("BOTTOMRIGHT", -4, 4)

    local footer = CreateFrame("Frame", nil, self.resultsPage)
    footer:SetPoint("BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", 0, 0)
    footer:SetHeight(FOOTER_H - 4)
    self.note = UI.Text(footer, "GameFontNormal", "")
    self.note:SetPoint("LEFT", 8, 0)
    self.note:SetPoint("RIGHT", -124, 0)
    self.more = UI.Button(footer, "Load more", 116, function() self:LoadMore() end)
    self.more:SetPoint("RIGHT", 0, 0)
    self.stop = UI.Button(footer, "Stop", 116, function() self:StopList() end)
    self.stop:SetPoint("RIGHT", 0, 0)

    self:BuildItemPage()
end

function Buy:BuildItemPage()
    local page = CreateFrame("Frame", nil, self.main)
    page:SetAllPoints()
    page:Hide()
    self.itemPage = page
    self.back = UI.Button(page, "Back", 80, function() self:CloseItem() end)
    self.back:SetPoint("TOPLEFT", 0, -10)
    self.itemIcon = page:CreateTexture(nil, "ARTWORK")
    self.itemIcon:SetSize(36, 36)
    self.itemIcon:SetPoint("TOPLEFT", 92, -3)
    self.itemName = UI.Text(page, "GameFontNormalLarge")
    self.itemName:SetPoint("TOPLEFT", self.itemIcon, "TOPRIGHT", 10, -2)
    self.itemName:SetPoint("RIGHT", page, "RIGHT", -250, 0)
    self.itemInfo = UI.Text(page, "GameFontHighlightSmall")
    self.itemInfo:SetPoint("TOPLEFT", self.itemName, "BOTTOMLEFT", 0, -5)
    self.itemInfo:SetPoint("RIGHT", page, "RIGHT", -250, 0)
    self.refresh = CreateFrame("Button", nil, page, "RefreshButtonTemplate")
    self.refresh:SetPoint("TOPRIGHT", 0, -8)
    self.refresh:SetScript("OnClick", function() self:LoadItem() end)
    self.favorite = UI.Button(page, "Favorite", 104, function()
        local item = self.item
        if item and AH.FavoritesAreAvailable() then
            local on = AH.IsFavoriteItem(item.key)
            if on or not AH.HasMaxFavorites() then AH.SetFavoriteItem(item.key, not on) end
        end
        self:PaintBuy()
    end)
    self.favorite:SetPoint("RIGHT", self.refresh, "LEFT", -6, 0)
    self.moreListings = UI.Button(page, "More", 70, function()
        local item = self.item
        if item then self:MoreListings(item, function(rows, full) if self.item == item then self:GotListings(rows, full) end end) end
    end)
    self.moreListings:SetPoint("RIGHT", self.favorite, "LEFT", -6, 0)

    local inset = UI.Inset(page)
    inset:SetPoint("TOPLEFT", 0, -HEADER_H)
    inset:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
    self.tiers = UI.Table(inset, {
        columns = {
            { title = "Price each", width = 140, align = "RIGHT", draw = UI.Cells.Money("price") },
            { title = "Available", width = 100, align = "RIGHT", draw = UI.Cells.Number("available") },
            { title = "", draw = function(cell, row)
                if not row.own then return end
                local yours = row.count - row.available
                cell.text:SetText(row.available > 0 and ("%d of these are yours"):format(yours) or ("Yours: %d"):format(yours))
                UI.Color(cell.text, UI.GREEN)
            end },
        },
        onClick = function(row) self:PickTier(row) end,
        empty = "Nobody is selling this right now." })
    self.auctions = UI.Table(inset, {
        columns = {
            { title = "Buyout", width = 128, align = "RIGHT", sort = function(r) return r.price or math.huge end, draw = UI.Cells.Money("price") },
            { title = "Bid", width = 116, align = "RIGHT", sort = function(r) return r.bid or math.huge end, draw = UI.Cells.Money("bid") },
            { title = "iLvl", width = 56, align = "RIGHT", sortDown = true,
              sort = function(r) return r.itemLevel or 0 end, draw = UI.Cells.Number("itemLevel") },
            { title = "Qty", width = 44, align = "RIGHT", draw = UI.Cells.Number("count") },
            { title = "Time left", width = 78, sort = function(r) return r.timeLeft or 0 end,
              draw = function(cell, row) cell.text:SetText(row.timeLeft and TIME_LEFT[row.timeLeft + 1] or "") end },
            { title = "Seller", draw = function(cell, row)
                cell.text:SetText(row.own and "Yours" or row.seller or "")
                if row.own then UI.Color(cell.text, UI.GREEN) end
            end },
        },
        onClick = function(row) self:PickAuction(row) end,
        onEnter = function(frame, row) if row.link then UI.ItemTooltip(frame, row) end end,
        selected = function(row) return self.choice == row end,
        empty = "Nobody is selling this right now." })
    for _, t in ipairs({ self.tiers, self.auctions }) do
        t:SetPoint("TOPLEFT", 4, -4)
        t:SetPoint("BOTTOMRIGHT", -4, 4)
    end

    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    bar:SetHeight(FOOTER_H - 4)
    self.qtyLabel = UI.Text(bar, "GameFontNormal", "Quantity")
    self.qtyLabel:SetPoint("LEFT", 8, 0)
    self.qty = UI.Input(bar, 64, 7)
    self.qty:SetPoint("LEFT", self.qtyLabel, "RIGHT", 12, 0)
    self.qty:SetScript("OnTextChanged", function() self:PaintBuy() end)
    self.qty:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    self.maxQty = UI.Button(bar, "Max", 56, function() self:MaxQuantity() end)
    self.maxQty:SetPoint("LEFT", self.qty, "RIGHT", 6, 0)
    UI.Tip(self.maxQty, "Max", "As many as are for sale, or as many as you can afford.")
    self.buyNow = UI.Button(bar, "Buy now", 112, function() self:BuyNow(false) end)
    self.buyNow:SetPoint("RIGHT", 0, 0)
    self.bid = UI.Button(bar, "Bid", 80, function() self:BuyNow(true) end)
    self.bid:SetPoint("RIGHT", self.buyNow, "LEFT", -4, 0)
    self.total = UI.Text(bar, "GameFontHighlight", "", "RIGHT")
    self.total:SetPoint("RIGHT", self.bid, "LEFT", -12, 0)
    self.total:SetPoint("LEFT", self.maxQty, "RIGHT", 12, 0)
end

---------------------------------------------------------------------------
-- Showing and painting
---------------------------------------------------------------------------
function Buy:Opened()
    if self.stale then
        self.stale = false
        self.rowsAll, self.item, self.page, self.listRun, self.current = nil, nil, "results", nil, nil
        self.results:SetRows({})
        self.results:SetEmpty("Search for an item, browse with Filters, or pick a shopping list.")
        self:Status("")
    end
    self.leftTabs:Select(self.leftTab or 1)
    self:ShowPage(self.page)
    self:PaintLeft()
    if self.page == "item" and self.item then self:LoadItem() end
end

function Buy:Closed()
    self.search:ClearFocus()
    self.listRun = nil
end

function Buy:ShowLeft(index)
    self.leftTab = index
    self.listPage:SetShown(index == 1)
    self.recentPage:SetShown(index == 2)
end

function Buy:ShowPage(page)
    self.page = page
    self.resultsPage:SetShown(page ~= "item")
    self.itemPage:SetShown(page == "item")
    self:PaintControls()
end

function Buy:CurrentList()
    local name = ns.db.auctionList
    local list = type(name) == "string" and A:FindList(name)
    if list then return list end
    list = A:Lists()[1]
    ns.db.auctionList = list and list.name or nil
    return list
end

function Buy:PaintLeft()
    local list = self:CurrentList()
    local rows = {}
    for i, term in ipairs(list and list.terms or {}) do rows[i] = { term = term, index = i } end
    self.terms:SetRows(rows)
    self.terms:SetEmpty(list and "This list is empty. Search for something, then press Add search."
        or "Make a shopping list from the menu above, then add searches to it.")
    if self.listDropdown.GenerateMenu then self.listDropdown:GenerateMenu() end
    local recent = {}
    for i, term in ipairs(A:Recent()) do recent[i] = { term = term, index = i } end
    self.recent:SetRows(recent)
    self:PaintControls()
end

function Buy:PaintScanButton()
    local text, enabled
    if A.scan then
        text, enabled = A.scan.total and "Reading listings…" or "Waiting for listings…", false
    elseif not AH.ReplicateItems then
        text, enabled = "Scan unavailable", false
    else
        local wait, completed = A:ScanWait()
        if wait > 0 then
            text, enabled = (completed and "Scanned · " or "Retry in ") .. scanCountdown(wait), false
        else
            text, enabled = A:LastScan() and "Scan again" or "Full scan", true
        end
    end
    local button = self.scanButton
    if button:GetText() ~= text then button:SetText(text) end
    if button:IsEnabled() ~= enabled then button:SetEnabled(enabled) end
    if GameTooltip:IsOwned(button) and GameTooltip:IsShown() then paintScanTooltip() end
end

function Buy:PaintControls()
    local spec = self:Draft()
    local count = A:FilterCount(spec)
    self.filterButton:SetText(count == 0 and "Filters" or ("Filters (%d)"):format(count))
    local list = self:CurrentList()
    self.searchList:SetEnabled(list ~= nil and #list.terms > 0 and self.listRun == nil)
    self.addTerm:SetEnabled(spec.text ~= "" or count > 0)
    self.clearRecent:SetEnabled(#A:Recent() > 0)
    self.stop:SetShown(self.listRun ~= nil)
    self.more:SetShown(self.listRun == nil and self.rowsAll ~= nil and self.full == false)
    self.more:SetEnabled(not self:Busy())
    self:PaintScanButton()
    if self.page == "item" then self:PaintBuy() end
end
Buy.Paint = Buy.PaintControls

function Buy:SettingsChanged() self:PaintControls() end

---------------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------------
function Buy:Search(spec, favorites)
    spec = A:SearchSpec(spec or self:Draft())
    local category = AuctionCategories and AuctionCategories[spec.path[1]]
    if category and category.HasFlag and category:HasFlag("WOW_TOKEN_FLAG") then
        if C_WowTokenUI.ShouldDisplayInAuctionHouse() then
            AuctionHouseFrame:GetCategoriesList():SetSelectedCategory(spec.path[1])
        else self:Status("The WoW Token is not available.", UI.RED) end
        return
    end
    local ok, err = self:BrowseQuery(spec, favorites, function(rows) self:GotResults(rows) end,
        function(text) self:Status(text, UI.RED) end)
    if not ok then self:Status(err, UI.RED); return end
    if not favorites then A:AddRecent(spec) end
    self.listRun = nil
    self.current, self.favoritesSearch, self.rowsAll, self.full = spec, favorites, nil, nil
    self.search:ClearFocus()
    self.results:SetRows({})
    self.results:SetEmpty("")
    self:ShowPage("results")
    self:PaintLeft()
end

function Buy:GotResults(rows)
    local shown = {}
    for _, row in ipairs(rows) do
        if A:Passes(self.current, row) then row.term = self.current; shown[#shown + 1] = row end
    end
    self.rowsAll, self.full = shown, AH.HasFullBrowseResults()
    self.results:SetRows(shown)
    self.results:SetEmpty(#rows == 0 and "Nothing for sale matches this search."
        or "Nothing loaded so far passes your filters.")
    local what = self.favoritesSearch and "Favorites" or A:DescribeSearch(self.current, true)
    self:Status(("%s: %d %s%s"):format(what, #shown, #shown == 1 and "item" or "items",
        self.full and "" or ", more to load"))
end

function Buy:LoadMore()
    if self:Busy() then return end
    self:Query({ kind = "more",
        send = function() AH.RequestMoreBrowseResults() end,
        accept = function(event) return event:find("AUCTION_HOUSE_BROWSE", 1, true) ~= nil end,
        done = function(event)
            if event == "AUCTION_HOUSE_BROWSE_FAILURE" then self:Status("Loading more failed. Try again.", UI.RED); return end
            local rows = A:BrowseRows()
            A:RecordBrowse(rows)
            self:GotResults(rows)
        end })
end

-- Every term of the list in turn, gathering the results into one table.
function Buy:SearchList()
    local list = self:CurrentList()
    if not list or #list.terms == 0 then return end
    local run = { list = list, index = 0, rows = {}, seen = {} }
    self.listRun, self.current, self.rowsAll, self.favoritesSearch = run, nil, nil, nil
    self.results:SetRows({})
    self.results:SetEmpty("")
    self:ShowPage("results")
    self:NextTerm(run)
end

function Buy:NextTerm(run)
    if self.listRun ~= run then return end
    run.index = run.index + 1
    local term = run.list.terms[run.index]
    if not term then
        self.listRun = nil
        self.rowsAll, self.full = run.rows, true
        self.results:SetEmpty("Nothing on this list is for sale right now.")
        self:Status(("%s: %d %s found"):format(run.list.name, #run.rows, #run.rows == 1 and "item" or "items"))
        self:PaintControls()
        return
    end
    local spec = A:SearchSpec(term)
    local ok = self:BrowseQuery(spec, false, function(rows)
        if self.listRun ~= run then return end
        for _, row in ipairs(rows) do
            if A:Passes(spec, row) and not run.seen[row.id] then
                run.seen[row.id] = true
                row.term = spec
                run.rows[#run.rows + 1] = row
            end
        end
        self.results:SetRows(run.rows)
        self:NextTerm(run)
    end, function() if self.listRun == run then self:NextTerm(run) end end)
    if not ok then return self:NextTerm(run) end
    self:Status(("Searching %d of %d: %s"):format(run.index, #run.list.terms, A:DescribeSearch(spec, true)))
    self:PaintControls()
end

function Buy:StopList()
    local run = self.listRun
    if not run then return end
    self.listRun = nil
    self:CancelQueries()
    self.rowsAll, self.full = run.rows, true
    self:Status(("Stopped after %d of %d searches."):format(math.max(0, run.index - 1), #run.list.terms))
    self:PaintControls()
end

---------------------------------------------------------------------------
-- Lists
---------------------------------------------------------------------------
function Buy:ListMenu(root)
    local lists = A:Lists()
    local current = self:CurrentList()
    for _, list in ipairs(lists) do
        root:CreateRadio(("%s (%d)"):format(list.name, #list.terms), function() return self:CurrentList() == list end,
            function() ns.db.auctionList = list.name; self:PaintLeft() end)
    end
    if #lists > 0 then root:CreateDivider() end
    root:CreateButton("New list...", function()
        A:AskText(AuctionHouseFrame, "New shopping list", "", function(name)
            local list = A:NewList(name)
            if list then ns.db.auctionList = list.name end
            self:PaintLeft()
        end)
    end)
    if current then
        root:CreateButton("Rename list...", function()
            A:AskText(AuctionHouseFrame, "Rename shopping list", current.name, function(name)
                if A:RenameList(current, name) then ns.db.auctionList = current.name end
                self:PaintLeft()
            end)
        end)
        root:CreateButton("Delete list", function()
            A:Confirm(AuctionHouseFrame, ("Delete the shopping list \"%s\"?"):format(current.name), function()
                A:DeleteList(current)
                ns.db.auctionList = nil
                self:PaintLeft()
            end)
        end)
    end
    if A:CanImportAuctionator() then
        root:CreateButton("Import Auctionator lists", function()
            local lists, terms = A:ImportAuctionator()
            self:Status(("Imported %d %s and %d %s from Auctionator."):format(lists, lists == 1 and "list" or "lists",
                terms, terms == 1 and "search" or "searches"))
            self:PaintLeft()
        end)
    end
end

function Buy:TermMenu(frame, row)
    local list = self:CurrentList()
    ns.ContextMenu(frame, function(_, root)
        root:CreateTitle(A:DescribeSearch(row.term, true))
        root:CreateButton("Search", function() self:Search(row.term) end)
        root:CreateButton("Put in the search bar", function()
            self.search:SetText(row.term.text)
            self.filters = A:SearchSpec(row.term)
            self.filters.text = ""
            self:PaintControls()
        end)
        if row.index > 1 then root:CreateButton("Move up", function() A:MoveTerm(list, row.index, -1); self:PaintLeft() end) end
        if list and row.index < #list.terms then
            root:CreateButton("Move down", function() A:MoveTerm(list, row.index, 1); self:PaintLeft() end)
        end
        root:CreateButton("Remove", function() A:RemoveTerm(list, row.index); self:PaintLeft() end)
    end)
end

function Buy:AddCurrent()
    local spec = self:Draft()
    local list = self:CurrentList() or A:NewList("Shopping list")
    ns.db.auctionList = list.name
    if A:AddTerm(list, spec) then self:Status(("Added to %s."):format(list.name))
    else self:Status(("That search is already on %s."):format(list.name)) end
    self:PaintLeft()
end

---------------------------------------------------------------------------
-- One item
---------------------------------------------------------------------------
function Buy:OpenItem(row)
    if self.listRun then self:StopList() end
    self.item = { key = row.key, id = row.id, name = row.name, icon = row.icon, quality = row.quality,
        commodity = row.commodity, term = row.term }
    self.choice, self.listingsRows, self.live, self.listingsFull = nil, {}, false, nil
    self.itemIcon:SetTexture(row.icon or 134400)
    self.itemName:SetText(row.name or "")
    UI.Color(self.itemName, UI.QualityColor(row.quality))
    self.qty:SetText(tostring(row.term and row.term.quantity or 1))
    self.tiers:SetRows({})
    self.auctions:SetRows({})
    self:ShowPage("item")
    self:LoadItem()
end

function Buy:CloseItem()
    self:CancelQueries()
    self.item, self.choice = nil, nil
    self:ShowPage("results")
end

function Buy:ItemNote(text, colour)
    self.itemInfo:SetText(text or "")
    UI.Color(self.itemInfo, colour or UI.WHITE)
end

function Buy:LoadItem()
    local item = self.item
    if not item then return end
    self.live = false
    self:ItemNote("Searching the auction house...", UI.GREY)
    self:PaintBuy()
    self:ListingsQuery(item, function(rows, full)
        if self.item == item then self:GotListings(rows, full) end
    end, function(text)
        if self.item == item then self:ItemNote(text, UI.RED) end
    end, not item.commodity and self.current or nil)
end

function Buy:GotListings(rows, full)
    local item = self.item
    self.listingsRows, self.listingsFull, self.live = rows, full, true
    if self.choice then
        local id = self.choice.id
        self.choice = nil
        for _, row in ipairs(rows) do if row.id == id then self.choice = row end end
    end
    self.tiers:SetShown(item.commodity == true)
    self.auctions:SetShown(item.commodity ~= true)
    if item.commodity then self.tiers:SetRows(rows) else self.auctions:SetRows(rows) end
    local text
    if item.commodity then
        local n = A:Available(rows)
        text = ("%s for sale"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(n) or n)
    else
        text = ("%d %s"):format(#rows, #rows == 1 and "auction" or "auctions")
    end
    if not full then text = text .. ", more listed" end
    self:ItemNote(text)
    self:PaintBuy()
end

function Buy:PickTier(row)
    if not self.live then return end
    local n = 0
    for _, r in ipairs(self.listingsRows) do
        if r.price > row.price then break end
        n = n + r.available
    end
    self.qty:SetText(tostring(n))
end

function Buy:PickAuction(row)
    if not self.live then return end
    self.choice = row
    self.auctions:Repaint()
    self:PaintBuy()
end

function Buy:MaxQuantity()
    local money, n = GetMoney(), 0
    for _, row in ipairs(self.listingsRows or {}) do
        local can = math.min(row.available, math.floor(money / row.price))
        n, money = n + can, money - can * row.price
        if can < row.available then break end
    end
    self.qty:SetText(tostring(n))
end

function Buy:PaintBuy()
    local item = self.item
    if not item then return end
    local commodity = item.commodity == true
    self.qtyLabel:SetShown(commodity)
    self.qty:SetShown(commodity)
    self.maxQty:SetShown(commodity)
    self.bid:SetShown(not commodity)
    self.total:SetPoint("RIGHT", commodity and self.buyNow or self.bid, "LEFT", -12, 0)
    self.moreListings:SetShown(self.live and self.listingsFull == false)
    self.moreListings:SetEnabled(not self:Busy())
    self.maxQty:SetEnabled(self.live)
    local buy, bid = false, false
    if commodity then
        local q = self.qty:GetNumber()
        self.quote = self.live and A:Quote(self.listingsRows, q) or nil
        if self.quote then
            self.total:SetText(("Total %s"):format(UI.Money(self.quote)))
            UI.Color(self.total, self.quote <= GetMoney() and UI.WHITE or UI.RED)
        else
            self.total:SetText(self.live and q > 0 and "Not that many for sale" or "")
            UI.Color(self.total, UI.GREY)
        end
        buy = self.quote ~= nil and self.quote <= GetMoney()
    else
        local row = self.choice
        if row then
            local parts = {}
            if row.price then parts[#parts + 1] = "Buyout " .. UI.Money(row.price) end
            if row.bid then parts[#parts + 1] = "Bid " .. UI.Money(row.bid) end
            self.total:SetText(table.concat(parts, "     "))
            UI.Color(self.total, UI.WHITE)
        else
            self.total:SetText(self.live and "Select an auction" or "")
            UI.Color(self.total, UI.GREY)
        end
        local open = self.live and row ~= nil and not row.own
        buy = open and row.price ~= nil and row.price <= GetMoney() or false
        bid = open and row.bid ~= nil and row.bid <= GetMoney() and row.bidder ~= UnitGUID("player") or false
    end
    local ready = AH.IsThrottledMessageSystemReady()
    self.buyNow:SetEnabled(buy and ready or false)
    self.bid:SetEnabled(bid and ready or false)
    local favorite = AH.IsFavoriteItem(item.key)
    self.favorite:SetText(favorite and "Unfavorite" or "Favorite")
    self.favorite:SetEnabled(AH.FavoritesAreAvailable() and (favorite or not AH.HasMaxFavorites()) or false)
end

function Buy:BuyNow(bid)
    local item = self.item
    if not item then return end
    if not A:Buy(item, item.commodity, self.choice, self.qty:GetNumber(), self.quote, nil, bid) then
        self:GotListings(A:Listings(item.key, item.commodity), self.listingsFull)
        self:ItemNote("The listings changed. Check the price and try again.", UI.RED)
    end
end

function Buy:OnEvent(event, arg)
    if event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and self.item then
        self.choice = nil
        self:LoadItem()
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" and self.rowsAll then
        local changed = false
        for _, row in ipairs(self.rowsAll) do
            if row.key.itemID == arg then
                local info = AH.GetItemKeyInfo(row.key)
                if info then
                    row.name, row.icon, row.quality, row.commodity = info.itemName, info.iconFileID, info.quality, info.isCommodity
                    changed = true
                end
            end
        end
        if changed then self.results:Repaint() end
    elseif event == "PLAYER_MONEY" or event == "AUCTION_HOUSE_FAVORITES_UPDATED"
        or event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        self:PaintControls()
    end
end
