local _, ns = ...
local A = {}
ns.Auctions = A

local AH = C_AuctionHouse
local function sameKey(a, b)
    return a and b and a.itemID == b.itemID and a.itemLevel == b.itemLevel
        and a.itemSuffix == b.itemSuffix and a.battlePetSpeciesID == b.battlePetSpeciesID
end
A.SameKey = sameKey

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
-- mode: how a competing buyout is priced (match, fixed amount below, percent
-- below). fallback: with no buyout at all, a vendor-price multiple or manual.
-- duration: 1-3, the game's short, medium and long auction lengths.
local DEFAULTS = { mode = "match", fixed = 1, percent = 5, fallback = "vendor", multiplier = 2,
    keepOwn = true, nextItem = true, tooltip = true, highlightSell = true, vendorPremium = 5,
    highlightSellAmount = false, vendorPremiumAmount = 100 }
A.DEFAULTS = DEFAULTS

function A:Pricing()
    local rules = ns.db.auctionPricing
    if type(rules) ~= "table" then rules = {}; ns.db.auctionPricing = rules end
    if not rules.version then
        -- The first settings window kept the percentage apart from the choice
        -- that used it, so a percentage could be saved but never applied.
        -- One that was changed from the default was meant to be used.
        if rules.mode == "match" and type(rules.percent) == "number" and rules.percent ~= DEFAULTS.percent then
            rules.mode = "percent"
        end
        rules.version = 2
    end
    for key, value in pairs(DEFAULTS) do
        if rules[key] == nil then rules[key] = value end
    end
    if rules.duration ~= 1 and rules.duration ~= 2 and rules.duration ~= 3 then
        local stock = tonumber(GetCVar and GetCVar("auctionHouseDurationDropdown"))
        rules.duration = (stock == 1 or stock == 2 or stock == 3) and stock or 2
    end
    return rules
end

function A:Durations()
    return { AUCTION_DURATION_ONE or "Short", AUCTION_DURATION_TWO or "Medium", AUCTION_DURATION_THREE or "Long" }
end

function A:Tick()
    return AH.SupportsCopperValues() and 1 or 100
end

function A:VendorPrice(item)
    if item.hasNoValue or (item.key.battlePetSpeciesID or 0) > 0 then return 0 end
    return select(11, C_Item.GetItemInfo(item.link or item.key.itemID))
end

function A:HighlightSellItem(item)
    local rules = self:Pricing()
    if not rules.highlightSell and not rules.highlightSellAmount then return false end
    local auction = self:PriceOf(item.id)
    if not auction then return false end
    local vendor = self:VendorPrice(item)
    if not vendor or vendor <= 0 then return false end
    local premium = auction - vendor
    return (not rules.highlightSell or premium * 100 >= vendor * rules.vendorPremium)
        and (not rules.highlightSellAmount or premium >= rules.vendorPremiumAmount)
end

-- competitor and owned are the cheapest unit buyouts seen for this exact item.
-- With keepOwn, a player who already has the cheapest tier keeps that price.
function A:SuggestedPrice(item, competitor, owned, complete)
    local rules = self:Pricing()
    local tick = self:Tick()
    if rules.keepOwn and owned and (not competitor or owned <= competitor) then
        return owned, "Matches your own lowest auction"
    end
    if competitor then
        if rules.mode == "match" then return competitor, "Matches the lowest buyout" end
        local price, reason
        if rules.mode == "percent" then
            price = competitor * (100 - rules.percent) / 100
            reason = ("%s%% below the lowest buyout"):format(rules.percent)
        else
            price = competitor - rules.fixed
            reason = GetMoneyString(rules.fixed, true) .. " below the lowest buyout"
        end
        return math.max(tick, math.floor(price / tick + 0.0000001) * tick), reason
    end
    if not complete then return nil, "Load more listings to check for a buyout." end
    if rules.fallback ~= "vendor" then return nil, "No buyouts listed. Enter a price." end
    local vendor = self:VendorPrice(item)
    if not vendor then return nil, "Waiting for the item's vendor price." end
    if vendor <= 0 then return nil, "No vendor price and no buyouts. Enter a price." end
    local price = math.ceil(vendor * rules.multiplier / tick) * tick
    if price > (MAXIMUM_BID_PRICE or 99999999999) then return nil, "The vendor suggestion is over the auction limit." end
    return math.max(tick, price), ("No buyouts listed: %s x vendor price"):format(rules.multiplier)
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
-- The order item classes are listed in, the most often sold first.
local CLASS_ORDER = { [7] = 1, [0] = 2, [4] = 3, [2] = 4, [3] = 5, [9] = 6, [1] = 7, [5] = 8, [15] = 9, [16] = 10, [17] = 11 }

local function instant(id)
    if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(id) end
end

-- Price history can share a key across item levels. Bag rows and marks must
-- keep those variants separate so the player posts the one they chose.
function A:BagKey(key)
    local id = self:KeyString(key)
    local level = key.itemLevel or 0
    return level > 0 and (id .. "@" .. level) or id
end

function A:AuctionMarks(create)
    local marks = ns.db.auctionMarks
    if not marks and not create then return end
    local character = ns.Characters.PlayerKey()
    if not character then return end
    if not marks then marks = {}; ns.db.auctionMarks = marks end
    if not marks[character] and create then marks[character] = {} end
    return marks[character]
end

function A:IsAuctionMarked(key)
    local marks = self:AuctionMarks()
    return marks and marks[self:BagKey(key)] == true
end

-- Marking is a modifier plus right-click: Alt, unless the Auction House page
-- in the panel chooses other keys.
A.MARK_MODIFIERS = { { "ALT", "Alt" }, { "SHIFT", "Shift" }, { "ALT-SHIFT", "Alt-Shift" },
    { "CTRL", "Ctrl" }, { "CTRL-ALT", "Ctrl-Alt" }, { "CTRL-SHIFT", "Ctrl-Shift" } }
local MODIFIER_NAMES = {}
for _, option in ipairs(A.MARK_MODIFIERS) do MODIFIER_NAMES[option[1]] = option[2] end

function A:MarkModifier()
    local modifier = ns.db and ns.db.auctionMarkModifier
    return MODIFIER_NAMES[modifier] and modifier or "ALT"
end

function A:MarkModifierName(modifier) return MODIFIER_NAMES[modifier or self:MarkModifier()] end

-- Exactly the chosen keys: Alt is not Ctrl-Alt.
function A:AuctionMarkClick(button)
    if button ~= "RightButton" then return false end
    local modifier = self:MarkModifier()
    return IsAltKeyDown() == (modifier:find("ALT", 1, true) ~= nil)
        and IsControlKeyDown() == (modifier:find("CTRL", 1, true) ~= nil)
        and IsShiftKeyDown() == (modifier:find("SHIFT", 1, true) ~= nil)
end

local function playerBag(bag)
    return type(bag) == "number" and bag >= BACKPACK_CONTAINER and bag <= (Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS)
end

function A:MarkableBagItem(bag, slot)
    if not playerBag(bag) or type(slot) ~= "number" then return end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.isBound then return nil, info end
    local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return AH.GetItemKeyFromItem(loc), info
end

function A:ToggleAuctionMark(bag, slot)
    local key, info = self:MarkableBagItem(bag, slot)
    if not key then
        ns:Print(info and info.isBound and "Bound items can't be marked for auction."
            or "Couldn't read this item's auction details. Try again in a moment.")
        return
    end
    local marks = self:AuctionMarks(true)
    if not marks then return end
    local id = self:BagKey(key)
    marks[id] = not marks[id] or nil
    local name = info.hyperlink or info.itemName or ("Item #" .. key.itemID)
    ns:Print((marks[id] and "Marked %s for auction." or "Removed the auction mark from %s."):format(name))
    if self.sellView then self.sellView:RefreshInventory() end
    self:RefreshAuctionBagMarks()
    if GameTooltip.RefreshDataNextUpdate and not GameTooltip:IsForbidden() then GameTooltip:RefreshDataNextUpdate() end
end

local function bagButtonSlot(button)
    if button:IsForbidden() or not button.GetSlotAndBagID then return end
    local slot, bag = button:GetSlotAndBagID()
    if playerBag(bag) and type(slot) == "number" and slot > 0 then return bag, slot end
end

local function focusedBagSlot()
    local frame = (GetMouseFoci() or {})[1]
    while frame and not frame:IsForbidden() do
        local bag, slot = bagButtonSlot(frame)
        if bag then return frame, bag, slot end
        frame = frame:GetParent()
    end
end

local function slotGUID(bag, slot)
    local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return C_Item.DoesItemExist(loc) and C_Item.GetItemGUID(loc)
end

-- Handle the real input independently of which addon created the item button.
-- A bag may have copied Blizzard's click methods before Mini QoL started.
function A:AuctionMarkMouse(event, button)
    if button ~= "RightButton" then return end
    local pressed = self.auctionMarkPress
    self.auctionMarkPress = nil
    if not self:AuctionMarkClick(button) or InCombatLockdown() or GetCursorInfo() or SpellIsTargeting() then return end
    local peddler = MiniQoLRuntime and MiniQoLRuntime.namespaces.Peddler
    if peddler and peddler.isMarkClick(button) then return end
    local frame, bag, slot = focusedBagSlot()
    if not frame then return end
    local guid = slotGUID(bag, slot)
    if not guid then return end
    if event == "GLOBAL_MOUSE_DOWN" then
        self.auctionMarkPress = { frame = frame, bag = bag, slot = slot, guid = guid }
    elseif pressed and frame == pressed.frame and bag == pressed.bag and slot == pressed.slot and guid == pressed.guid then
        C_Timer.After(0, function()
            if not InCombatLockdown() and slotGUID(bag, slot) == guid then self:ToggleAuctionMark(bag, slot) end
        end)
    end
end

local function createAuctionBadge(button)
    local badge = CreateFrame("Frame", nil, button)
    badge:SetSize(19, 12)
    badge.button = button
    local text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("CENTER")
    text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    text:SetTextColor(0.4, 0.8, 1)
    text:SetText("AH")
    return badge
end

local function markedBagButton(button, expectedID)
    local bag, slot = bagButtonSlot(button)
    if not bag then return false end
    local key, info = A:MarkableBagItem(bag, slot)
    return key and (not expectedID or info.itemID == expectedID) and A:IsAuctionMarked(key) or false
end

function A:ConnectBaganatorMarks()
    local api = Baganator and Baganator.API
    if self.baganatorMarkBadge or not (api and api.RegisterCornerWidget) then return end
    self.baganatorMarkBadge = true
    api.RegisterCornerWidget("Auction mark", "miniqol_auction_mark", function(badge, details)
        local marks = self:AuctionMarks()
        return marks and next(marks) and details.itemID and markedBagButton(badge.button, details.itemID) or false
    end, createAuctionBadge, { corner = "top_right", priority = 2 }, true)
end

local stockAuctionBadges = setmetatable({}, { __mode = "k" })

function A:RefreshStockAuctionMarks()
    if InCombatLockdown() or not ContainerFrameUtil_EnumerateContainerFrames then return end
    local marks = self:AuctionMarks()
    for _, badge in pairs(stockAuctionBadges) do badge:Hide() end
    if not marks or not next(marks) then return end
    for _, container in ContainerFrameUtil_EnumerateContainerFrames() do
        if not container:IsForbidden() and container:IsVisible() then
            for _, button in container:EnumerateValidItems() do
                if markedBagButton(button) then
                    local badge = stockAuctionBadges[button]
                    if not badge then
                        badge = createAuctionBadge(button)
                        badge:SetPoint("TOPRIGHT", -1, -1)
                        stockAuctionBadges[button] = badge
                    end
                    badge:Show()
                end
            end
        end
    end
end

function A:RefreshAuctionBagMarks()
    self:RefreshStockAuctionMarks()
    local api = Baganator and Baganator.API
    if self.baganatorMarkBadge and api and api.RequestItemButtonsRefresh then api.RequestItemButtonsRefresh() end
end

-- One row per auctionable item, its stacks counted together. A row keeps the
-- first stack's location; posting finds the item again before using it.
function A:Bags(markedOnly)
    local rows, byKey, pending, itemIDs = {}, {}, {}, {}
    local marks = markedOnly and (self:AuctionMarks() or {})
    local function waitForItem(itemID)
        if not itemID or itemID <= 0 or pending[itemID] then return end
        pending[itemID] = true
        if C_Item.RequestLoadItemDataByID and (not C_Item.IsItemDataCachedByID or not C_Item.IsItemDataCachedByID(itemID)) then
            C_Item.RequestLoadItemDataByID(itemID)
        end
    end
    for bag = BACKPACK_CONTAINER, Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if AH.IsSellItemValid(loc, false) then
                    local key = AH.GetItemKeyFromItem(loc)
                    if key and (not marks or marks[self:BagKey(key)]) then
                        local itemID = key.itemID
                        itemIDs[itemID] = true
                        local bagKey = self:BagKey(key)
                        local row = byKey[bagKey]
                        if row then
                            row.count = row.count + (info.stackCount or 1)
                        else
                            local name = info.itemName or (info.hyperlink and info.hyperlink:match("|h%[(.-)%]|h"))
                                or C_Item.GetItemName(loc)
                            if not name or (not info.quality and C_Item.IsItemDataCachedByID
                                and not C_Item.IsItemDataCachedByID(itemID)) then waitForItem(itemID) end
                            local _, _, _, _, _, classID = instant(itemID)
                            row = { name = name or ("Item #%d"):format(itemID), icon = info.iconFileID,
                                link = info.hyperlink, key = key, id = self:KeyString(key), bagKey = bagKey,
                                count = info.stackCount or 1, quality = info.quality, hasNoValue = info.hasNoValue, loc = loc,
                                guid = C_Item.GetItemGUID(loc), bag = bag, slot = slot, classID = classID or 15 }
                            byKey[bagKey] = row
                            rows[#rows + 1] = row
                        end
                    elseif not key then
                        waitForItem(info.itemID)
                    end
                elseif not info.isBound and info.itemID and C_Item.IsItemDataCachedByID
                    and not C_Item.IsItemDataCachedByID(info.itemID) then
                    waitForItem(info.itemID)
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        local x, y = CLASS_ORDER[a.classID] or 50, CLASS_ORDER[b.classID] or 50
        if x ~= y then return x < y end
        if a.name ~= b.name then return a.name < b.name end
        return a.bagKey < b.bagKey
    end)
    return rows, pending, itemIDs
end

function A:StillInBag(row)
    if not row or not row.guid or not C_Item.DoesItemExist(row.loc) then return false end
    local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
    return info and not info.isLocked and C_Item.GetItemGUID(row.loc) == row.guid
        and sameKey(row.key, AH.GetItemKeyFromItem(row.loc)) and AH.IsSellItemValid(row.loc, false) or false
end

-- Points the row at a stack of the same item when its own stack has moved,
-- been posted or been used up. False when none is left.
function A:Resolve(row)
    if not row then return false end
    if self:StillInBag(row) then return true end
    for bag = BACKPACK_CONTAINER, Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if AH.IsSellItemValid(loc, false) and sameKey(row.key, AH.GetItemKeyFromItem(loc)) then
                    row.loc, row.bag, row.slot, row.guid = loc, bag, slot, C_Item.GetItemGUID(loc)
                    return true
                end
            end
        end
    end
    return false
end

function A:PostLimit(item)
    if not self:Resolve(item) then return 0 end
    return AH.GetAvailablePostCount(item.loc) or 0
end

---------------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------------
function A:BrowseRows()
    local rows = {}
    for _, result in ipairs(AH.GetBrowseResults()) do
        local key = result.itemKey
        local info = AH.GetItemKeyInfo(key)
        rows[#rows + 1] = { key = key, id = self:KeyString(key),
            name = info and info.itemName or ("Item #" .. key.itemID), icon = info and info.iconFileID,
            quality = info and info.quality, commodity = info and info.isCommodity,
            equipment = info and info.isEquipment,
            itemLevel = key.itemLevel and key.itemLevel > 0 and key.itemLevel or nil,
            count = result.totalQuantity, price = result.minPrice, owned = result.containsOwnerItem }
    end
    return rows
end

function A:Listings(key, commodity, maxPrice)
    local rows = {}
    local count = commodity and AH.GetNumCommoditySearchResults(key.itemID) or AH.GetNumItemSearchResults(key)
    for i = 1, count do
        local r
        if commodity then r = AH.GetCommoditySearchResultInfo(key.itemID, i)
        else r = AH.GetItemSearchResultInfo(key, i) end
        if r then
            local price = commodity and r.unitPrice or r.buyoutAmount
            if price and price <= 0 then price = nil end
            -- An item row may represent several identical auctions. Its buyout is for one.
            local own = r.containsOwnerItem or r.containsAccountItem or false
            if (price or not commodity) and (not maxPrice or (price and price <= maxPrice)) then
                rows[#rows + 1] = { id = r.auctionID, price = price, bid = r.minBid, bidder = r.bidder,
                    count = r.quantity, own = own, available = commodity and
                        math.max(0, r.quantity - (r.numOwnerItems or 0)) or r.quantity,
                    seller = table.concat(r.owners or {}, ", "), link = r.itemLink, index = i,
                    timeLeft = r.timeLeft, itemLevel = r.itemKey and r.itemKey.itemLevel }
            end
        end
    end
    table.sort(rows, function(a, b)
        local x, y = a.price or math.huge, b.price or math.huge
        if x ~= y then return x < y end
        return a.index < b.index
    end)
    return rows
end

-- The cheapest buyout from someone else and from the player, among listings.
function A:Cheapest(listings)
    local competitor, owned
    for _, r in ipairs(listings) do
        if r.price and r.price > 0 then
            if r.own then
                owned = owned or r.price
                -- A commodity tier can mix the player's stock with others'.
                if r.available and r.available > 0 and r.available < r.count then competitor = competitor or r.price end
            else
                competitor = competitor or r.price
            end
        end
    end
    return competitor, owned
end

-- Work out the displayed total across price tiers, including a partially used last tier.
function A:Quote(listings, quantity)
    if quantity < 1 then return end
    local remaining, total = quantity, 0
    for _, row in ipairs(listings) do
        local used = math.min(row.available, remaining)
        total = total + used * row.price
        remaining = remaining - used
        if remaining == 0 then return total end
    end
end

function A:Available(listings)
    local n = 0
    for _, row in ipairs(listings) do n = n + (row.available or 0) end
    return n
end

-- Check the listing identity and price again on the click that opens Blizzard's
-- confirmation. The server supplies the final commodity quote in that dialog.
function A:Buy(item, commodity, shown, quantity, displayedTotal, maxPrice, bid)
    if not item or not AH.IsThrottledMessageSystemReady() then return false end
    local live = self:Listings(item.key, commodity, maxPrice)
    if commodity then
        local total = self:Quote(live, quantity)
        if not total or total ~= displayedTotal or total > GetMoney() then return false end
        AuctionHouseFrame:StartCommoditiesPurchase(item.key.itemID, quantity,
            AuctionHouseUtil.SanitizeAuctionHousePrice(total / quantity), total)
        return true
    end
    if not shown or not shown.id then return false end
    for _, row in ipairs(live) do
        if row.id == shown.id and not row.own and row.price == shown.price and row.bid == shown.bid then
            if not bid and row.price and row.price > 0 and row.price <= GetMoney() then
                AuctionHouseFrame:StartItemBuyout(row.id, row.price)
                return true
            elseif (bid or not row.price) and row.bid and row.bid > 0 and row.bid <= GetMoney()
                and row.bidder ~= UnitGUID("player") then
                AuctionHouseFrame:StartItemBid(row.id, row.bid)
                return true
            end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Posting
---------------------------------------------------------------------------
function A:SellTerms(item, quantity, price, duration, limit)
    if quantity < 1 or price < 1 then return end
    limit = limit or self:PostLimit(item)
    if quantity > limit or (not AH.SupportsCopperValues() and price % 100 ~= 0) then return end
    local status = AH.GetItemCommodityStatus(item.loc)
    if status == Enum.ItemCommodityStatus.Unknown then return end
    local commodity = status == Enum.ItemCommodityStatus.Commodity
    local deposit
    if commodity then deposit = AH.CalculateCommodityDeposit(item.key.itemID, duration, quantity)
    else deposit = AH.CalculateItemDeposit(item.loc, duration, quantity) end
    if deposit then return AuctionHouseUtil.SanitizeAuctionHousePrice(deposit), commodity end
end

function A:ClearPendingPost()
    local frame = self.pendingFrame
    if frame and frame.pendingPost == self.pendingArgs then frame.pendingPost = nil end
    self.pendingFrame, self.pendingArgs = nil, nil
end

local function cacheConfirmation(frame, ...)
    frame:CachePendingPost(...)
    A.pendingFrame, A.pendingArgs = frame, frame.pendingPost
end

function A:Post(item, quantity, price, duration, acceptedDeposit, acceptedVendorTotal, deferRecord)
    if not AH.IsThrottledMessageSystemReady() or (self.pendingFrame and self.pendingArgs == self.pendingFrame.pendingPost) then
        return false
    end
    local deposit, commodity = self:SellTerms(item, quantity, price, duration)
    if not deposit or deposit > GetMoney() then return false end
    local vendor = self:VendorPrice(item)
    if not vendor then return false, "vendorPending" end
    local vendorTotal = vendor * quantity
    if price * quantity - deposit < vendorTotal
        and (deposit ~= acceptedDeposit or vendorTotal ~= acceptedVendorTotal) then
        return false, "belowVendor", deposit, vendorTotal
    end
    -- Some postings need a second server-requested confirmation. Supply the
    -- original arguments to the same confirmation path as the stock Sell tab.
    if commodity then
        if AH.PostCommodity(item.loc, duration, quantity, price) then
            cacheConfirmation(AuctionHouseFrame.CommoditiesSellFrame, item.loc, duration, quantity, price)
        end
    elseif AH.PostItem(item.loc, duration, quantity, nil, price) then
        cacheConfirmation(AuctionHouseFrame.ItemSellFrame, item.loc, duration, quantity, nil, price)
    end
    if not deferRecord then self:RecordPost(item.id or self:KeyString(item.key), price, quantity) end
    return true
end

function A:Matches(item, commodity, eventKey)
    if not item then return false end
    if type(eventKey) == "number" then return commodity and item.key.itemID == eventKey end
    return not commodity and sameKey(item.key, eventKey)
end

---------------------------------------------------------------------------
-- Your auctions
---------------------------------------------------------------------------
function A:OwnedRows()
    local rows = {}
    for i = 1, AH.GetNumOwnedAuctions() do
        local a = AH.GetOwnedAuctionInfo(i)
        if a and a.itemKey then
            local info = AH.GetItemKeyInfo(a.itemKey)
            local name = info and info.itemName or (a.itemLink and a.itemLink:match("%[(.-)%]")) or ("Item #" .. a.itemKey.itemID)
            rows[#rows + 1] = { id = a.auctionID, key = a.itemKey, keyID = self:KeyString(a.itemKey), link = a.itemLink,
                name = name, icon = info and info.iconFileID, quality = info and info.quality,
                commodity = info and info.isCommodity, sold = a.status == 1, count = a.quantity or 1,
                price = a.buyoutAmount, bid = a.bidAmount, bidder = a.bidder, timeLeft = a.timeLeftSeconds,
                band = a.timeLeft, index = i }
        end
    end
    return rows
end

function A:CanCancel(row)
    return row ~= nil and not row.sold and not row.cancelling and row.bidder == nil
        and AH.CanCancelAuction(row.id) and true or false
end

function A:Cancel(row)
    if not self:CanCancel(row) then return false end
    local cost = AH.GetCancelCost and AH.GetCancelCost(row.id) or 0
    if cost > GetMoney() then return false end
    AH.CancelAuction(row.id)
    return true
end
