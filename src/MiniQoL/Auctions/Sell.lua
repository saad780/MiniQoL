local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
---------------------------------------------------------------------------
-- QoL Sell: your bags, a posting form, and the item's prices
---------------------------------------------------------------------------
local Sell = {}
A.SellView = Sell

local BAGS_W, FORM_H, TABS_H = 320, 224, 28
local LABEL_X, FIELD_X = 16, 118

local function canVendor(row)
    return not row.hasNoValue and (row.key.battlePetSpeciesID or 0) == 0
end

local function vendorMarkHint()
    GameTooltip:AddLine(("%s + Right-click to toggle the vendor mark."):format(ModifierKey or "CTRL"), 0.8, 0.8, 0.8)
end

local function tooltipBagID(frame) return frame.sellBag end
local function tooltipItemLocation(frame) return frame.sellLocation end

local function showBagTooltip(frame, item)
    if not item or not item.loc or not A:Resolve(item) then
        frame.sellBag, frame.sellLocation = nil, nil
        frame:SetID(0)
        if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
        return
    end
    -- Bag tooltip addons can read the slot from the tooltip data or its owner.
    frame.GetBagID, frame.GetItemLocation = tooltipBagID, tooltipItemLocation
    frame.sellBag, frame.sellLocation = item.bag, item.loc
    frame:SetID(item.slot)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(item.bag, item.slot)
    if TooltipUtil and TooltipUtil.ShouldDoItemComparison and TooltipUtil.ShouldDoItemComparison(GameTooltip) then
        GameTooltip_ShowCompareItem(GameTooltip)
    end
end

function Sell:Build()
    local tb = self.toolbar
    self.settings = self:SettingsButton()
    self.search = UI.SearchBox(tb, "Filter your bags")
    self.search:SetPoint("LEFT", tb, "LEFT", 6, 0)
    self.search:SetWidth(BAGS_W - 6)
    self.search:HookScript("OnTextChanged", function() self:PaintBags() end)

    local body = self.body
    local bags = UI.Inset(body)
    bags:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    bags:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    bags:SetWidth(BAGS_W)
    local peddler = MiniQoLRuntime and MiniQoLRuntime.namespaces.Peddler
    local function updateRowTooltip(frame)
        local row = frame.data
        ns.Theme:SetItemTooltipHint(frame, peddler and row and row.key and canVendor(row) and vendorMarkHint or nil)
        showBagTooltip(frame, row)
    end
    self.bags = UI.Table(bags, { headings = true, rowHeight = 22,
        columns = {
            { title = "Item", icon = true, draw = function(cell, row)
                UI.Cells.Item(cell, row)
                if peddler and canVendor(row) and A:StillInBag(row) and peddler.isBagItemMarked(row.bag, row.slot) then
                    cell.text:SetText("|TInterface\\AddOns\\MiniQoL\\Modules\\Peddler\\coins:13:13|t " .. row.name)
                end
            end },
            { title = "Qty", width = 42, align = "RIGHT", draw = UI.Cells.Number("count") },
            { title = "Auction", width = 84, align = "RIGHT",
              draw = function(cell, row) cell.text:SetText(UI.Money(A:PriceOf(row.id))) end },
        },
        onClick = function(row, button)
            if peddler and peddler.isMarkClick(button) then
                if not A:Resolve(row) then self:PaintBags(); return end
                if canVendor(row) then peddler.toggleBagMark(row.bag, row.slot) end
            else
                self:Select(row)
            end
        end,
        onEnter = function(frame)
            frame.UpdateTooltip = updateRowTooltip
            updateRowTooltip(frame)
        end,
        highlight = function(row) return A:HighlightSellItem(row) end,
        selected = function(row) return self.item ~= nil and row.id == self.item.id end,
        empty = "Nothing in your bags can be sold here." })
    self.bags:SetPoint("TOPLEFT", 4, -4)
    self.bags:SetPoint("BOTTOMRIGHT", -4, 4)
    if peddler then
        hooksecurefunc(peddler, "toggleBagMark", function()
            if self:IsVisible() then self.bags:Repaint() end
        end)
    end

    self:BuildForm()

    self.history = UI.Inset(body)
    self.history:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -TABS_H)
    self.history:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    self.histTabs = UI.TopTabs(body, { "Current prices", "Price history", "Your postings" },
        function(index) self:ShowHistory(index) end)
    self.histTabs[1]:SetPoint("BOTTOMLEFT", self.history, "TOPLEFT", 6, -2)
    self.listings = UI.Table(self.history, {
        columns = {
            { title = "Price each", width = 130, align = "RIGHT", sort = function(r) return r.price or math.huge end,
              draw = function(cell, row) cell.text:SetText(row.price and UI.Money(row.price) or ("Bid " .. UI.Money(row.bid))) end },
            { title = "Available", width = 80, align = "RIGHT", sortDown = true, sort = function(r) return r.count end,
              draw = UI.Cells.Number("count") },
            { title = "Seller", draw = function(cell, row)
                cell.text:SetText(row.own and "Yours" or row.seller or "")
                if row.own then UI.Color(cell.text, UI.GREEN) end
            end },
        },
        onClick = function(row) self:PriceFrom(row) end,
        onEnter = function(frame, row)
            GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
            GameTooltip:SetText(row.own and "Your auction" or "Price against this", 1, 1, 1)
            GameTooltip:AddLine(row.own and "Click to match your own price."
                or "Click to set your price from this listing, using your undercut setting.", nil, nil, nil, true)
            GameTooltip:Show()
        end,
        empty = "Choose an item to see who is selling it." })
    self.prices = UI.Table(self.history, {
        columns = {
            { title = "Day", draw = function(cell, row) cell.text:SetText(A:DayText(row.day)) end },
            { title = "Lowest price", width = 140, align = "RIGHT", draw = UI.Cells.Money("price") },
        },
        empty = "No prices recorded for this item yet. Searches and full scans add to this." })
    self.posts = UI.Table(self.history, {
        columns = {
            { title = "Posted", draw = function(cell, row)
                cell.text:SetText(("%s ago"):format(SecondsToTime(math.max(60, GetServerTime() - row.t), true)))
            end },
            { title = "Quantity", width = 80, align = "RIGHT", draw = UI.Cells.Number("q") },
            { title = "Price each", width = 140, align = "RIGHT", draw = UI.Cells.Money("p") },
        },
        empty = "You have not posted this item from QoL Sell yet." })
    for _, t in ipairs({ self.listings, self.prices, self.posts }) do
        t:SetPoint("TOPLEFT", 4, -4)
        t:SetPoint("BOTTOMRIGHT", -4, 4)
    end
end

function Sell:BuildForm()
    local body = self.body
    local form = UI.Inset(body, "auctionhouse-background-sell-right")
    form:SetPoint("TOPLEFT", body, "TOPLEFT", BAGS_W + 8, 0)
    form:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    form:SetHeight(FORM_H)
    self.form = form

    local iconFrame = CreateFrame("Frame", nil, form)
    self.iconFrame = iconFrame
    iconFrame:SetSize(40, 40)
    iconFrame:SetPoint("TOPLEFT", 16, -14)
    iconFrame:EnableMouse(true)
    iconFrame.UpdateTooltip = function(frame) showBagTooltip(frame, self.item) end
    iconFrame:SetScript("OnEnter", iconFrame.UpdateTooltip)
    local function hideTooltip(frame)
        if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
    end
    iconFrame:SetScript("OnLeave", hideTooltip)
    iconFrame:SetScript("OnHide", hideTooltip)
    self.icon = iconFrame:CreateTexture(nil, "ARTWORK")
    self.icon:SetAllPoints()
    self.iconBorder = iconFrame:CreateTexture(nil, "OVERLAY")
    self.iconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    self.iconBorder:SetAllPoints(self.icon)
    self.name = UI.Text(form, "GameFontNormalLarge")
    self.name:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 10, -3)
    self.name:SetPoint("RIGHT", form, "RIGHT", -100, 0)
    self.stock = UI.Text(form, "GameFontHighlightSmall")
    self.stock:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -6)
    self.skip = UI.Button(form, "Skip", 76, function() self:Skip() end)
    self.skip:SetPoint("TOPRIGHT", -12, -14)
    UI.Tip(self.skip, "Skip", "Move on to the next item in your bags.")

    local function label(text, y)
        local fs = UI.Text(form, "GameFontNormal", text)
        fs:SetPoint("TOPLEFT", LABEL_X, y - 3)
        return fs
    end
    label("Quantity", -70)
    self.qty = UI.Input(form, 64, 7)
    self.qty:SetPoint("TOPLEFT", FIELD_X + 5, -70)
    self.qty:SetScript("OnTextChanged", function() self:Paint() end)
    self.max = UI.Button(form, "Max", 56, function()
        if self.item then self.qty:SetText(tostring(A:PostLimit(self.item))) end
    end)
    self.max:SetPoint("LEFT", self.qty, "RIGHT", 6, 0)
    self.ofCount = UI.Text(form, "GameFontHighlightSmall")
    self.ofCount:SetPoint("LEFT", self.max, "RIGHT", 8, 0)

    label("Price each", -98)
    self.money = UI.MoneyInput(form, function(_, user)
        if user then self.priceEdited = true end
        self:Paint()
    end)
    self.money:SetPoint("TOPLEFT", FIELD_X, -98)
    self.money:SetCopperShown(AH.SupportsCopperValues())
    self.useSuggested = UI.Button(form, "Use suggested", 112, function()
        self.priceEdited = false
        self:UpdateSuggestion()
    end)
    self.useSuggested:SetPoint("LEFT", self.money, "RIGHT", 4, 0)
    self.reason = UI.Text(form, "GameFontHighlightSmall")
    self.reason:SetPoint("TOPLEFT", FIELD_X, -124)
    self.reason:SetPoint("RIGHT", form, "RIGHT", -14, 0)

    label("Duration", -146)
    self.durations = {}
    local x = FIELD_X
    for i, text in ipairs(A:Durations()) do
        local b = UI.Check(form, text, function() self.duration = i; self:Paint() end, true)
        b:SetPoint("TOPLEFT", x, -148)
        self.durations[i] = b
        x = x + b.label:GetStringWidth() + 38
    end

    self.post = UI.Button(form, "Post", 130, function() self:Post() end)
    self.post:SetHeight(26)
    self.post:SetPoint("BOTTOMRIGHT", -12, 12)
    -- Deposit and total on rows of their own, as on the game's sell frame.
    local depositLabel = UI.Text(form, "GameFontNormal", "Deposit")
    depositLabel:SetPoint("BOTTOMLEFT", LABEL_X, 40)
    self.deposit = UI.Text(form, "GameFontHighlight")
    self.deposit:SetPoint("LEFT", depositLabel, "LEFT", FIELD_X - LABEL_X, 0)
    local totalLabel = UI.Text(form, "GameFontNormal", "Total")
    totalLabel:SetPoint("BOTTOMLEFT", LABEL_X, 18)
    self.totalPrice = UI.Text(form, "GameFontHighlight")
    self.totalPrice:SetPoint("LEFT", totalLabel, "LEFT", FIELD_X - LABEL_X, 0)
    self.note = UI.Text(form, "GameFontNormalSmall", "", "RIGHT")
    self.note:SetPoint("BOTTOMRIGHT", self.post, "TOPRIGHT", 0, 8)
    self.note:SetPoint("LEFT", form, "LEFT", FIELD_X + 130, 0)
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
function Sell:Opened()
    if self.stale then
        self.stale = false
        self.item = nil
        self:Status("")
    end
    self.histTabs:Select(self.histTab or 1)
    self:PaintBags()
    if self.item and A:Resolve(self.item) then self:Load() else self.item = nil end
    self:Paint()
end

function Sell:Closed()
    self.search:ClearFocus()
    self.money:ClearFocus()
    self.pendingNext = nil
    if self.vendorDialog then self.vendorDialog:Hide(); self.vendorDialog = nil end
end

function Sell:PaintBags()
    local rows = A:Bags(self.search:GetText())
    local list, class = {}, nil
    for _, row in ipairs(rows) do
        if row.classID ~= class then
            class = row.classID
            local classInfo = C_Item and C_Item.GetItemClassInfo or GetItemClassInfo
            list[#list + 1] = { heading = classInfo and classInfo(class) or "Other" }
        end
        list[#list + 1] = row
    end
    self.bagRows = rows
    if self.item then
        for _, row in ipairs(rows) do
            if row.id == self.item.id then self.item.count = row.count end
        end
    end
    self.bags:SetRows(list)
end

function Sell:FindRow(id)
    for _, row in ipairs(self.bagRows or {}) do if row.id == id then return row end end
end

function Sell:NextRow(id)
    local rows = self.bagRows or {}
    for i, row in ipairs(rows) do
        if row.id == id then return rows[i + 1] end
    end
end

---------------------------------------------------------------------------
-- The item
---------------------------------------------------------------------------
function Sell:Select(row)
    if not A:Resolve(row) then self:PaintBags(); return end
    self.item = row
    self.priceEdited, self.live, self.full = false, false, nil
    self.listingsRows, self.competitor, self.owned, self.suggested, self.reasonText = {}, nil, nil, nil, nil
    self.duration = A:Pricing().duration
    -- The whole stack, as most posts are.
    self.qty:SetText(tostring(math.max(1, A:PostLimit(row))))
    self.money:SetValue(0)
    self.bags:Repaint()
    self:ShowHistory(self.histTab or 1)
    self:Load()
end

function Sell:Skip()
    local nextRow = self.item and self:NextRow(self.item.id) or (self.bagRows or {})[1]
    if nextRow then self:Select(nextRow) end
end

function Sell:Load()
    local item = self.item
    if not item then return end
    self.live = false
    self.listings:SetRows({})
    self.listings:SetEmpty("Searching the auction house...")
    self:ListingsQuery(item, function(rows, full)
        if self.item == item then self:GotListings(rows, full) end
    end, function(text)
        if self.item == item then self:Status(text, UI.RED) end
    end)
    self:Paint()
end

function Sell:GotListings(rows, full)
    self.listingsRows, self.full, self.live = rows, full, true
    self.competitor, self.owned = A:Cheapest(rows)
    self.listings:SetRows(rows)
    self.listings:SetEmpty("Nobody is selling this right now.")
    self.bags:Repaint()
    self:Status("")
    self:UpdateSuggestion()
    if self.histTab == 2 then self:ShowHistory(2) end
end

function Sell:UpdateSuggestion()
    if not self.item or not self.live then self:Paint(); return end
    local price, reason = A:SuggestedPrice(self.item, self.competitor, self.owned, self.full ~= false)
    self.suggested, self.reasonText = price, reason
    if not self.priceEdited then self.money:SetValue(price or 0) end
    self:Paint()
end

function Sell:SettingsChanged()
    self:UpdateSuggestion()
    self.bags:Repaint()
end

-- A listing clicked: match your own, or undercut theirs by your setting.
function Sell:PriceFrom(row)
    if not self.item or not row.price then return end
    local price = row.own and row.price or A:SuggestedPrice(self.item, row.price, nil, true)
    self.priceEdited = true
    self.money:SetValue(price)
end

function Sell:ShowHistory(index)
    self.histTab = index
    self.listings:SetShown(index == 1)
    self.prices:SetShown(index == 2)
    self.posts:SetShown(index == 3)
    local id = self.item and self.item.id
    if index == 2 then self.prices:SetRows(A:History(id))
    elseif index == 3 then
        -- Copies, so the table's bookkeeping stays out of saved data.
        local list = {}
        for i, post in ipairs(A:Postings(id)) do list[i] = { t = post.t, p = post.p, q = post.q } end
        self.posts:SetRows(list)
    end
end

function Sell:Paint()
    local item = self.item
    local has = item ~= nil
    self.iconFrame:SetShown(has)
    if has then
        self.icon:SetTexture(item.icon or 134400)
        local c = UI.QualityColor(item.quality)
        self.iconBorder:SetVertexColor(c[1], c[2], c[3])
        self.name:SetText(item.name)
        UI.Color(self.name, c)
        self.stock:SetText(("%d in your bags"):format(item.count or 0))
    else
        self.name:SetText("Choose an item from your bags")
        UI.Color(self.name, UI.GOLD)
        self.stock:SetText("Its live prices, history and your past postings show below.")
    end
    local limit = has and A:PostLimit(item) or 0
    self.ofCount:SetText(has and ("of %d"):format(limit) or "")
    self.qty:SetEnabled(has and limit > 1)
    self.max:SetEnabled(has and limit > 1)
    self.money:SetEnabled(has)
    self.skip:SetEnabled((self.bagRows and #self.bagRows > 0) or false)
    for i, b in ipairs(self.durations) do
        b:SetChecked(self.duration == i)
        b:SetEnabled(has)
    end
    self.useSuggested:SetShown(has and self.priceEdited and self.suggested ~= nil or false)

    if not has then
        self.reason:SetText("")
    elseif not self.live then
        self.reason:SetText("Checking the auction house for a price...")
        UI.Color(self.reason, UI.GREY)
    elseif self.priceEdited then
        self.reason:SetText(self.suggested and ("Your own price. Suggested: %s"):format(UI.Money(self.suggested)) or "Your own price.")
        UI.Color(self.reason, UI.GREY)
    else
        local text = self.reasonText or ""
        if self.competitor and self.reasonText and not self.reasonText:find("own") then
            text = ("%s (%s)"):format(text, UI.Money(self.competitor))
        end
        self.reason:SetText(text)
        UI.Color(self.reason, self.suggested and UI.WHITE or UI.RED)
    end

    local qty, price = self.qty:GetNumber(), self.money:GetValue()
    local deposit = has and qty > 0 and price > 0 and A:SellTerms(item, qty, price, self.duration or 2)
    self.deposit:SetText(deposit and UI.Money(deposit) or "-")
    UI.Color(self.deposit, deposit and deposit > GetMoney() and UI.RED or UI.WHITE)
    self.totalPrice:SetText(has and qty > 0 and price > 0 and UI.Money(qty * price) or "-")
    local ok = deposit ~= nil and deposit ~= false and deposit <= GetMoney() and (self.live or self.priceEdited)
    self.post:SetEnabled(ok or false)
end

function Sell:Post(acceptedDeposit, acceptedVendorTotal)
    local item = self.item
    if not item or not self.post:IsEnabled() then return end
    local qty, price, duration = self.qty:GetNumber(), self.money:GetValue(), self.duration
    self.money:ClearFocus()
    local posted, reason, deposit, vendorTotal = A:Post(item, qty, price, duration, acceptedDeposit, acceptedVendorTotal)
    if reason == "belowVendor" then
        local buyout = qty * price
        local text = ("Total buyout  %s\nDeposit  %s\nVendor value  %s\nPost for %s less than vendor?")
            :format(UI.Money(buyout), UI.Money(deposit), UI.Money(vendorTotal), UI.Money(vendorTotal - (buyout - deposit)))
        self.vendorDialog = A:Confirm(AuctionHouseFrame, text, function()
            if not self:IsVisible() or self.stale then return end
            if self.item ~= item or self.qty:GetNumber() ~= qty or self.money:GetValue() ~= price or self.duration ~= duration then
                self:Status("The listing changed. Review it and click Post again.", UI.RED)
                return
            end
            self:Post(deposit, vendorTotal)
        end)
    elseif reason == "vendorPending" then
        self:Status("Loading the vendor price. Click Post again in a moment.")
    elseif posted then
        self:Status(("Posted %s x%d at %s each."):format(item.name, qty, UI.Money(price)))
        local nextRow = A:Pricing().nextItem and self:NextRow(item.id)
        self.pendingNext = nextRow and nextRow.id or nil
        self.item = nil
        self:CancelQueries()
        self.listings:SetRows({})
        self.listings:SetEmpty("Choose an item to see who is selling it.")
        self:Paint()
    else
        self:Status("The item, price or deposit changed. Choose the item again.", UI.RED)
        self.item = nil
        self:PaintBags()
        self:Paint()
    end
end

function Sell:OnEvent(event, arg)
    if event == "BAG_UPDATE_DELAYED" then
        self:PaintBags()
        if self.pendingNext then
            local row = self:FindRow(self.pendingNext)
            self.pendingNext = nil
            if row then self:Select(row) end
        elseif self.item and not A:Resolve(self.item) then
            self.item = nil
            self:CancelQueries()
            self:Status("That item is no longer in your bags.", UI.RED)
        end
        self:Paint()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if self.live and self.item and self.item.key.itemID == arg and not self.competitor then self:UpdateSuggestion() end
        if not self.bagRefresh then
            self.bagRefresh = true
            C_Timer.After(0, function()
                self.bagRefresh = nil
                if self:IsVisible() then self:PaintBags() end
            end)
        end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        if self.histTab == 3 then self:ShowHistory(3) end
    elseif event == "PLAYER_MONEY" or event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        self:Paint()
    end
end
