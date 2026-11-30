local _, ns = ...
local A, AH = ns.Auctions, C_AuctionHouse
local T = ns.Theme
local View = {}
local LEFT, RIGHT, RIGHT_X = 340, 406, 358

local function money(value)
    return value and GetMoneyString(value, true) or "-"
end

local label, button, input = A.UI.label, A.UI.button, A.UI.input

local function term(view)
    return view.search:GetText():match("^%s*(.-)%s*$")
end

function View:SearchText()
    local text = term(self)
    return text:match("|Hitem:[^|]+|h%[(.-)%]|h") or text
end

function View:Draft()
    local s = A:SearchSpec(self.filters)
    s.text = self:SearchText()
    return s
end

-- Fixed row pools keep search results and large inventories cheap to scroll.
local function list(parent, x, y, width, size, onClick)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(width, size * 26 + 28)
    f.page, f.data, f.rows = 1, {}, {}
    function f:PageAfterLoad() return math.floor(#self.data / size) + 1 end
    function f:Paint()
        local pages = math.max(1, math.ceil(#self.data / size))
        self.page = math.max(1, math.min(self.page, pages))
        self.prev:SetEnabled(self.page > 1)
        self.next:SetEnabled(self.page < pages or self.more ~= nil)
        self.pages:SetText(self.page .. " / " .. pages .. (self.more and "+" or ""))
        for i, row in ipairs(self.rows) do
            local data = self.data[(self.page - 1) * size + i]
            row.data = data
            row:SetShown(data ~= nil)
            if data then
                row.name:SetText(data.caption or data.name)
                row.value:SetText(data.value or "")
                row.value:SetWidth(math.min(row.value:GetUnboundedStringWidth() + 2, width * 0.49))
                row.icon:SetTexture(data.icon)
                row.name:SetPoint("LEFT", data.icon and 30 or 7, 0)
                row:SetBackdropColor(T.Color(data.active and T.BG_ACTIVE or T.BG_CARD))
            end
        end
    end
    local function turn(delta)
        if delta > 0 and f.page * size >= #f.data and f.more then f.more(); return end
        f.page = f.page + delta
        f:Paint()
    end
    for i = 1, size do
        local row = CreateFrame("Button", nil, f, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
        row:SetSize(width, 25)
        T:Chrome(row, T.BG_CARD)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 4, 0)
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.value:SetPoint("RIGHT", -6, 0)
        row.value:SetJustifyH("RIGHT")
        row.value:SetWordWrap(false)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("RIGHT", row.value, "LEFT", -7, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function() if row.data then onClick(row.data) end end)
        row:SetScript("OnEnter", function()
            local r = row.data
            if not r then return end
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            if r.link then GameTooltip:SetHyperlink(r.link)
            elseif r.key then
                local k = r.key
                GameTooltip:SetItemKey(k.itemID, k.itemLevel, k.itemSuffix, AH.GetItemKeyRequiredLevel(k))
            else GameTooltip:SetText(r.caption or r.name) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.rows[i] = row
    end
    local foot = size * 26 + 3
    f.prev = button(f, "<", 0, foot, 32, function() turn(-1) end)
    f.pages = label(f, "", 40, foot + 5, 90, T.MUTED)
    f.next = button(f, ">", 103, foot, 32, function() turn(1) end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) turn(d > 0 and -1 or 1) end)
    return f
end

function View:ResetOrder()
    self.item, self.commodity, self.choice, self.live = nil, nil, nil, false
    self.market.data, self.market.page, self.market.more = {}, 1, nil
    self.qty:SetText("1")
    if self.sell then
        self.suggested, self.priceEdited, self.competitor, self.owned = nil, false, nil, nil
        self:SetPrice(0)
    end
    self.title:SetText(self.sell and "Choose an item from your bags" or "Choose a search result")
    self.market:Paint()
    self:Order()
end

function View:PaintLeft()
    local rows = {}
    if self.sell then
        rows = A:Bags(term(self))
        for _, r in ipairs(rows) do
            r.value, r.active = "x" .. r.count, self.item and r.guid == self.item.guid
        end
    elseif self.showSaved then
        if AH.HasFavorites() then rows[1] = {name = "Auction house favorites", favorites = true} end
        for _, value in ipairs(A:Saved()) do
            local s = A:SearchSpec(value)
            rows[#rows + 1] = { name = A:DescribeSearch(s), saved = s }
        end
    else
        for _, r in ipairs(self.browse or {}) do
            local passesName = not self.exactName or (strcmputf8i and strcmputf8i(r.name, self.exactName) == 0)
                or r.name:lower() == self.exactName:lower()
            if passesName and (not self.maxPrice or r.price <= self.maxPrice) then
                r.value = "x" .. r.count .. "   " .. money(r.price)
                r.active = self.item and A:Matches(self.item, false, r.key)
                rows[#rows + 1] = r
            end
        end
    end
    self.left.data = rows
    self.left.more = nil
    if not self.sell and not self.showSaved and self.browse and not self.request and not AH.HasFullBrowseResults() then
        self.left.more = function() self:Request("moreBrowse") end
    end
    self.left:Paint()
    if self.sell then
        self.leftHeading:SetText(#rows .. " auctionable bag stacks")
    elseif self.showSaved then
        self.leftHeading:SetText(#rows == 0 and "Save an item search to use it again." or "Saved searches")
    else
        self.leftHeading:SetText(self.browse and (self.query .. "  (" .. #rows .. ")") or "Search by name or browse using filters.")
    end
end

function View:SetPrice(value)
    self.gold:SetText(tostring(math.floor(value / 10000)))
    self.silver:SetText(tostring(math.floor(value / 100) % 100))
    self.copper:SetText(tostring(value % 100))
end

function View:Price()
    return self.gold:GetNumber() * 10000 + self.silver:GetNumber() * 100 + self.copper:GetNumber()
end

function View:Controls()
    if not self.sell then
        local spec = self:Draft()
        local count = A:FilterCount(spec)
        self.filterButton:SetText(count == 0 and "Filters" or ("Filters (" .. count .. ")"))
        self.save:SetText(A:SavedIndex(spec) and "Unsave" or "Save")
        self.save:SetEnabled(spec.text ~= "" or count > 0)
        self.go:SetEnabled(not self.request)
        self.favorite:SetShown(self.item ~= nil)
        if self.item then
            local favorite = AH.IsFavoriteItem(self.item.key)
            self.favorite:SetText(favorite and "Unfavorite" or "Favorite")
            self.favorite:SetEnabled(AH.FavoritesAreAvailable() and (favorite or not AH.HasMaxFavorites()))
        end
    end
    self.refresh:SetEnabled(self.item ~= nil and not self.request)
end

function View:Order()
    if not self.action then return end
    local q = self.qty:GetNumber()
    local active = self.item ~= nil
    self.qty:SetShown(active and self.commodity == true)
    self.qtyLabel:SetShown(active and self.commodity == true)
    if self.all then self.all:SetShown(active and self.commodity == true) end
    self:Controls()
    local enabled = false
    if self.sell then
        local qty = self.commodity and q or 1
        local price = self:Price()
        local deposit = active and A:SellTerms(self.item, qty, price, self.duration)
        self.total:SetText(deposit and ("Total " .. money(qty * price) .. "     Deposit " .. money(deposit)) or "")
        enabled = deposit ~= nil and deposit ~= false and deposit <= GetMoney()
        self.match:SetEnabled(self.live and self.lowest ~= nil)
        self.useSuggested:SetEnabled(self.live and self.suggested ~= nil)
        enabled = enabled and (self.live or self.priceEdited)
    elseif self.commodity then
        self.quote = self.live and A:Quote(self.market.data, q) or nil
        self.total:SetText(self.quote and ("Total " .. money(self.quote)) or (self.live and "Choose an available quantity." or ""))
        self.action:SetText("Review purchase")
        enabled = self.quote ~= nil and self.quote <= GetMoney()
    else
        local row = self.choice
        local price = row and (row.price or row.bid)
        self.total:SetText(price and ("Total " .. money(price)) or "")
        self.action:SetText(row and not row.price and "Review bid" or "Review buyout")
        enabled = self.live and row ~= nil and not row.own and price ~= nil and price <= GetMoney()
            and (row.price ~= nil or row.bidder ~= UnitGUID("player"))
    end
    self.action:SetEnabled(enabled and AH.IsThrottledMessageSystemReady() or false)
end

function View:UpdateSuggestion()
    local price, reason = A:SuggestedPrice(self.item, self.competitor, self.owned, self.market.more == nil)
    self.suggested = price
    if not self.priceEdited and self:Price() ~= (price or 0) then self:SetPrice(price or 0) end
    self.note:SetText(price and (reason .. "   " .. money(price)) or reason)
    self:Order()
end

function View:ReadMarket()
    local rows = A:Listings(self.item.key, self.commodity, self.maxPrice)
    self.lowest, self.choice, self.owned, self.competitor = nil, nil, nil, nil
    for _, r in ipairs(rows) do
        r.caption = r.price and money(r.price) or ("Bid " .. money(r.bid))
        local seller = r.own and "Yours" or r.seller
        r.value = (seller ~= "" and seller .. "   " or "") .. "x" .. r.count
        if not self.lowest and r.price then self.lowest = r.price end
        if r.price and r.own and not self.owned then self.owned = r.price end
        if r.price and not r.own and not self.competitor then self.competitor = r.price end
        if self.selectedID and r.id == self.selectedID then self.choice, r.active = r, true end
    end
    self.market.data, self.market.more, self.live = rows, nil, true
    local full
    if self.commodity then full = AH.HasFullCommoditySearchResults(self.item.key.itemID)
    else full = AH.HasFullItemSearchResults(self.item.key) end
    if not full then self.market.more = function() self:Request("moreListings") end end
    self.market:Paint()
    if self.sell then self:UpdateSuggestion(); return end
    self.note:SetText(#rows == 0 and (self.maxPrice and "No loaded buyouts within your limit." or "No listings found.") or
        (self.commodity and "Enter a quantity or click a price tier." or "Choose a listing to buy or bid."))
    self:Order()
end

function View:PickListing(row)
    if not self.live then return end
    if self.sell then
        if row.price then self.priceEdited = true; self:SetPrice(row.price) end
    elseif self.commodity then
        local n = 0
        for _, r in ipairs(self.market.data) do
            if r.price > row.price then break end
            n = n + r.available
        end
        self.qty:SetText(tostring(n))
    else
        for _, r in ipairs(self.market.data) do r.active = r == row end
        self.choice, self.selectedID = row, row.id
        self.market:Paint()
    end
    self:Order()
end

function View:Select(row)
    if row.saved or row.favorites then
        self.filters = A:SearchSpec(row.saved)
        self.search:SetText(self.filters.text)
        self:Search(self.filters, row.favorites)
        return
    end
    if self.sell and not A:StillInBag(row) then self:PaintLeft(); return end
    self.nextSearch = nil
    self:ResetOrder()
    self.item, self.selectedID = row, nil
    self.title:SetText(row.name)
    self:PaintLeft()
    self:Request("listings")
end

-- Only the current tab may send a deferred query. Replacing its request also
-- invalidates the old timeout, including when the AH closes and reopens.
function View:SendRequest()
    local r = self.request
    if not r or r.sent or not AH.IsThrottledMessageSystemReady() then return end
    if r.kind == "listings" then
        local info = AH.GetItemKeyInfo(self.item.key)
        if not info then return end
        self.commodity = info.isCommodity
        self.title:SetText(info.itemName)
    end
    r.sent = true
    if r.kind == "browse" then
        if self.favorites then AH.SearchForFavorites(self.browseQuery.sorts)
        else AH.SendBrowseQuery(self.browseQuery) end
    elseif r.kind == "moreBrowse" then AH.RequestMoreBrowseResults()
    elseif r.kind == "listings" then
        local sort = self.commodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout
        local levels = not self.sell and not self.commodity and self.browseQuery
        AH.SendSearchQuery(self.item.key, {{sortOrder = sort, reverseSort = false}}, self.sell or not self.commodity,
            levels and levels.minLevel or 0, levels and levels.maxLevel or 0)
    elseif self.commodity then AH.RequestMoreCommoditySearchResults(self.item.key.itemID)
    else AH.RequestMoreItemSearchResults(self.item.key) end
end

function View:Request(kind)
    if self.request and (kind == "moreBrowse" or kind == "moreListings") then return end
    local r = { kind = kind }
    self.request = r
    if kind == "listings" then
        self.live, self.choice = false, nil
        self.market.more = nil
        self.market:Paint()
    end
    self:Order()
    self.note:SetText(AH.IsThrottledMessageSystemReady() and "Searching the auction house..." or "Waiting for the auction house...")
    self:SendRequest()
    C_Timer.After(12, function()
        if self.request == r then
            self.request = nil
            if self:RunQueuedSearch() then return end
            self.note:SetText("The auction house did not respond. Try again.")
            self:PaintLeft()
            self:Order()
        end
    end)
end

function View:RunQueuedSearch()
    local nextSearch = self.nextSearch
    if not nextSearch then return false end
    self.nextSearch = nil
    self:Search(nextSearch.spec, nextSearch.favorites)
    return true
end

function View:Search(spec, favorites)
    spec = spec or self:Draft()
    local query, err = A:BrowseQuery(spec)
    if not query then self.note:SetText(err); return end
    local category = AuctionCategories and AuctionCategories[spec.path[1]]
    if category and category:HasFlag("WOW_TOKEN_FLAG") then
        if C_WowTokenUI.ShouldDisplayInAuctionHouse() then
            AuctionHouseFrame:GetCategoriesList():SetSelectedCategory(spec.path[1])
        else self.note:SetText("The WoW Token is unavailable.") end
        return
    end
    if self.request and (self.request.kind == "browse" or self.request.kind == "moreBrowse") and self.request.sent then
        self.nextSearch = { spec = A:SearchSpec(spec), favorites = favorites }
        self.note:SetText("Waiting to run the new search...")
        return
    end
    self.browseQuery, self.favorites, self.maxPrice = query, favorites, spec.maxPrice
    self.exactName = spec.flags[Enum.AuctionHouseFilter.ExactMatch] and spec.text or nil
    self:ResetOrder()
    self.query, self.browse, self.showSaved = favorites and "Auction house favorites" or A:DescribeSearch(spec), nil, false
    self.left.page = 1
    self.search:ClearFocus()
    self:PaintLeft()
    self:Request("browse")
end

function View:Submit()
    if not self.item or not self.action:IsEnabled() then return end
    if self.sell then
        self.note:SetText("Posting auction...")
        if A:Post(self.item, self.commodity and self.qty:GetNumber() or 1, self:Price(), self.duration) then
            self.request = nil
            self:ResetOrder()
            self:PaintLeft()
        else
            self:ResetOrder()
            self:PaintLeft()
            self.note:SetText("The item or deposit changed. Select the item again.")
        end
    elseif not A:Buy(self.item, self.commodity, self.choice, self.qty:GetNumber(), self.quote, self.maxPrice) then
        self:ReadMarket()
        self.note:SetText("The listing or price changed. Review the current listings.")
    end
end

local events = {
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_KEY_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
    "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_FAVORITES_UPDATED",
}
function View:Event(event, arg)
    local r = self.request
    if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        self:SendRequest()
        if event == "ITEM_KEY_ITEM_INFO_RECEIVED" and self.browse and not self.showSaved then
            for _, row in ipairs(self.browse) do
                if row.key.itemID == arg then
                    local info = AH.GetItemKeyInfo(row.key)
                    if info then row.name, row.icon = info.itemName, info.iconFileID end
                end
            end
            self:PaintLeft()
        end
    elseif event:find("AUCTION_HOUSE_BROWSE", 1, true) then
        if not r or not r.sent or (r.kind ~= "browse" and r.kind ~= "moreBrowse") then return end
        self.request = nil
        if self:RunQueuedSearch() then return end
        if event == "AUCTION_HOUSE_BROWSE_FAILURE" then self.note:SetText("Search failed. Try again.")
        else
            self.browse = A:BrowseRows()
            if r.kind == "moreBrowse" then self.left.page = self.left:PageAfterLoad() end
            self.note:SetText(#self.browse == 0 and "No matching auctions." or "")
        end
        self:PaintLeft()
        if self.browse and self.maxPrice and #self.left.data == 0 then
            self.note:SetText(self.left.more and "No matches on this page. Load more with >." or "No matches within your price limit.")
        end
    elseif event:find("SEARCH_RESULTS", 1, true) then
        if not A:Matches(self.item, self.commodity, arg) or (r and (not r.sent or r.kind == "moreBrowse")) then return end
        if r and r.kind == "moreListings" then self.market.page = self.market:PageAfterLoad() end
        self.request = nil
        self:ReadMarket()
    elseif event == "GET_ITEM_INFO_RECEIVED" and self.sell then
        if self.live and self.item and self.item.key.itemID == arg and not self.lowest then self:UpdateSuggestion() end
        if not self.bagRefresh then
            self.bagRefresh = true
            C_Timer.After(0, function()
                self.bagRefresh = nil
                if self:IsVisible() then self:PaintLeft() end
            end)
        end
        return
    elseif event == "BAG_UPDATE_DELAYED" and self.sell then
        if self.item and not A:StillInBag(self.item) then self.request = nil; self:ResetOrder() end
        self:PaintLeft()
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" and self.sell then
        self.note:SetText("Auction posted.")
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and self.item and not self.sell then
        self.selectedID = nil
        self:Request("listings")
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        self.request = nil
        if self:RunQueuedSearch() then return end
        self.note:SetText(AuctionHouseUtil.GetErrorText(arg))
    elseif event == "AUCTION_HOUSE_FAVORITES_UPDATED" and self.showSaved then
        self:PaintLeft()
    end
    self:Order()
end

local function build(view)
    view.leftHeading = label(view, "", 0, 65, LEFT, T.GOLD)
    view.title = label(view, "", RIGHT_X, 5, RIGHT - 74, T.GOLD, "GameFontNormalLarge")
    view.refresh = button(view, "Refresh", RIGHT_X + RIGHT - 68, 1, 68, function() view:Request("listings") end)
    label(view, "Live listings", RIGHT_X, 42, 140, T.MUTED)
    local side = label(view, "Seller / Qty", RIGHT_X + RIGHT - 92, 42, 88, T.MUTED)
    side:SetJustifyH("RIGHT")
    view.market = list(view, RIGHT_X, 62, RIGHT, 7, function(r) view:PickListing(r) end)
    view.left = list(view, 0, 85, LEFT, 12, function(r) view:Select(r) end)
    view.settings = button(view, "Settings", 257, 400, 83, function() A:OpenSettings(view) end)
    label(view, view.sell and "Items in your bags" or "Shopping", 0, 5, view.sell and 170 or 108, T.GOLD, "GameFontNormalLarge")
    view.search = input(view, 0, 33, view.sell and LEFT or 207)
    if view.sell then
        view.search:SetScript("OnTextChanged", function() view.left.page = 1; view:PaintLeft() end)
    else
        view.filters = A:SearchSpec()
        view.filterButton = button(view, "Filters", 111, 0, 105, function() A:OpenFilters(view) end)
        view.favorite = button(view, "Favorite", RIGHT_X + 160, 32, 89, function()
            if view.item and AH.FavoritesAreAvailable() then
                local favorite = AH.IsFavoriteItem(view.item.key)
                if favorite or not AH.HasMaxFavorites() then AH.SetFavoriteItem(view.item.key, not favorite) end
                view:Controls()
            end
        end)
        view.savedButton = button(view, "Saved searches", 224, 0, 116, function()
            if view.request then return end
            view.showSaved = not view.showSaved
            view.left.page = 1
            view:PaintLeft()
        end)
        view.go = button(view, "Search", 214, 33, 65, function() view:Search() end)
        view.save = button(view, "Save", 283, 33, 57, function()
            A:ToggleSaved(view:Draft()); view:Controls(); view:PaintLeft()
        end)
        view.search:SetMaxLetters(512)
        view.search:SetScript("OnTextChanged", function() view:Controls() end)
        view.search:SetScript("OnEnterPressed", function() view:Search() end)
    end
    view.qtyLabel = label(view, "Quantity", RIGHT_X, 299, 62, T.TEXT)
    view.qty = input(view, RIGHT_X + 67, 293, 67, 7)
    if view.sell then
        local durations = { AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE }
        view.duration = tonumber(GetCVar("auctionHouseDurationDropdown")) or 3
        if not durations[view.duration] then view.duration = 3 end
        view.all = button(view, "All", RIGHT_X + 139, 293, 32, function()
            if A:StillInBag(view.item) then view.qty:SetText(tostring(AH.GetAvailablePostCount(view.item.loc))) end
        end)
        label(view, "Duration", RIGHT_X + 179, 299, 66, T.TEXT)
        view.length = button(view, durations[view.duration], RIGHT_X + 249, 293, 119, function()
            view.duration = view.duration % 3 + 1
            view.length:SetText(durations[view.duration]); view:Order()
        end)
        label(view, "Buyout each", RIGHT_X, 329, 88, T.GOLD)
        view.useSuggested = button(view, "Use suggested", RIGHT_X + 132, 326, 115, function()
            if view.live then view.priceEdited = false; view:UpdateSuggestion() end
        end)
        view.match = button(view, "Match lowest", RIGHT_X + 255, 326, 113, function()
            if view.live and view.lowest then view.priceEdited = true; view:SetPrice(view.lowest); view:Order() end
        end)
        view.gold = input(view, RIGHT_X, 348, 78, 7)
        view.silver = input(view, RIGHT_X + 103, 348, 43, 2)
        view.copper = input(view, RIGHT_X + 171, 348, 43, 2)
        label(view, "g", RIGHT_X + 81, 354, 16, T.GOLD)
        label(view, "s", RIGHT_X + 149, 354, 16, T.TEXT)
        label(view, "c", RIGHT_X + 217, 354, 16, T.MUTED):SetShown(AH.SupportsCopperValues())
        view.copper:SetShown(AH.SupportsCopperValues())
        for _, box in ipairs({ view.gold, view.silver, view.copper }) do
            box:SetScript("OnTextChanged", function(_, userInput)
                if userInput then view.priceEdited = true end
                view:Order()
            end)
        end
    end
    local y = view.sell and 381 or 340
    view.total = label(view, "", RIGHT_X, y, RIGHT, T.TEXT)
    view.action = button(view, view.sell and "Post auction" or "Review purchase", RIGHT_X, y + 23, 135,
        function() view:Submit() end)
    view.action:SetPrimary(true)
    view.note = label(view, "", RIGHT_X, 277, RIGHT, T.MUTED)
    view.qty:SetScript("OnTextChanged", function() view:Order() end)
end

function A:Attach()
    if self.attached or not AuctionHouseFrame or not AuctionHouseFrame.Tabs then return end
    self.attached = true
    -- Blizzard also dismisses this overlay on cancellation and AH close.
    -- Its confirmation must never retain a cancelled Mini QoL posting.
    hooksecurefunc(AuctionHouseFrame, "SetDialogOverlayShown", function(_, shown)
        if not shown then self:ClearPendingPost() end
    end)
    local tabs = LibStub("LibAHTab-1-0")
    for _, mode in ipairs({"Buy", "Sell"}) do
        local f = CreateFrame("Frame", nil, AuctionHouseFrame)
        f:Hide()
        f:SetPoint("TOPLEFT", 19, -47)
        f:SetPoint("BOTTOMRIGHT", -14, 31)
        Mixin(f, View)
        f.sell = mode == "Sell"
        if f.sell then self.sellView = f end
        build(f)
        f:SetScript("OnShow", function()
            f.request, f.browse, f.showSaved = nil, nil, not f.sell
            f.left.page = 1
            f.note:SetText("")
            f:ResetOrder()
            f:PaintLeft()
            FrameUtil.RegisterFrameForEvents(f, events)
        end)
        f:SetScript("OnHide", function()
            f.request, f.nextSearch = nil, nil
            FrameUtil.UnregisterFrameForEvents(f, events)
            f.search:ClearFocus()
        end)
        f:SetScript("OnEvent", View.Event)
        tabs:CreateTab("MiniQoL" .. mode, f, "QoL " .. mode, "Mini QoL - " .. mode)
    end
end

function A:Start()
    if self.listener or not AH then return end
    self.listener = CreateFrame("Frame")
    self.listener:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    self.listener:RegisterEvent("ADDON_LOADED")
    self.listener:SetScript("OnEvent", function(_, event, arg)
        if (event == "ADDON_LOADED" and arg == "Blizzard_AuctionHouseUI")
            or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and arg == Enum.PlayerInteractionType.Auctioneer) then
            self:Attach()
            if self.attached then self.listener:UnregisterAllEvents() end
        end
    end)
    if AuctionHouseFrame then
        self:Attach()
        if self.attached then self.listener:UnregisterAllEvents() end
    end
end
