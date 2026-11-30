local _, ns = ...
local A = {}
ns.Auctions = A

local AH = C_AuctionHouse
local function sameKey(a, b)
    return a and b and a.itemID == b.itemID and a.itemLevel == b.itemLevel
        and a.itemSuffix == b.itemSuffix and a.battlePetSpeciesID == b.battlePetSpeciesID
end

function A:Saved()
    if type(ns.db.auctionSearches) ~= "table" then ns.db.auctionSearches = {} end
    return ns.db.auctionSearches
end

local defaults = { mode = "match", fixed = 1, percent = 5, fallback = "vendor", multiplier = 2 }

function A:Pricing()
    return ns.db.auctionPricing or defaults
end

-- competitor and owned are the cheapest unit buyouts seen for this exact item.
-- Keep the player's price if they already own the cheapest tier.
function A:SuggestedPrice(item, competitor, owned, complete)
    local rules = self:Pricing()
    local tick = AH.SupportsCopperValues() and 1 or 100
    if owned and (not competitor or owned <= competitor) then return owned, "Your lowest buyout" end
    if competitor then
        if rules.mode == "match" then return competitor, "Lowest buyout" end
        local price = competitor - rules.fixed
        if rules.mode == "percent" then price = competitor * (100 - rules.percent) / 100 end
        return math.max(tick, math.floor(price / tick + 0.0000001) * tick), "Undercut buyout"
    end
    if not complete then return nil, "Load more listings to check for a buyout." end
    if rules.fallback ~= "vendor" then return nil, "No buyout. Enter a price." end
    local name, _, _, _, _, _, _, _, _, _, vendor = C_Item.GetItemInfo(item.link or item.key.itemID)
    if not name then return nil, "Waiting for the item's vendor price." end
    if not vendor or vendor <= 0 then return nil, "No vendor sell price. Enter a price." end
    local price = math.ceil(vendor * rules.multiplier / tick) * tick
    if price > (MAXIMUM_BID_PRICE or 99999999999) then return nil, "Vendor suggestion exceeds the auction limit." end
    return math.max(tick, price), ("Vendor price x %g"):format(rules.multiplier)
end

function A:Bags(filter)
    local rows = {}
    for bag = BACKPACK_CONTAINER, Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if AH.IsSellItemValid(loc, false) then
                    local key = AH.GetItemKeyFromItem(loc)
                    local name = info.itemName or C_Item.GetItemName(loc)
                    if key and name and name:lower():find(filter:lower(), 1, true) then
                        rows[#rows + 1] = { name = name, icon = info.iconFileID, link = info.hyperlink,
                            key = key, count = info.stackCount, loc = loc, guid = C_Item.GetItemGUID(loc),
                            bag = bag, slot = slot }
                    end
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return rows
end

function A:StillInBag(row)
    if not row or not row.guid or not C_Item.DoesItemExist(row.loc) then return false end
    local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
    return info and not info.isLocked and C_Item.GetItemGUID(row.loc) == row.guid
        and sameKey(row.key, AH.GetItemKeyFromItem(row.loc)) and AH.IsSellItemValid(row.loc, false)
end

function A:BrowseRows()
    local rows = {}
    for _, result in ipairs(AH.GetBrowseResults()) do
        local key = result.itemKey
        local info = AH.GetItemKeyInfo(key)
        rows[#rows + 1] = { key = key, name = info and info.itemName or ("Item #" .. key.itemID),
            icon = info and info.iconFileID, count = result.totalQuantity, price = result.minPrice }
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
            -- An item row may represent several identical auctions. Its buyout is for one.
            local own = r.containsOwnerItem or r.containsAccountItem
            if not maxPrice or (price and price > 0 and price <= maxPrice) then
                rows[#rows + 1] = { id = r.auctionID, price = price, bid = r.minBid, bidder = r.bidder,
                    count = r.quantity, own = own, available = commodity and
                        math.max(0, r.quantity - (r.numOwnerItems or 0)) or r.quantity,
                    seller = table.concat(r.owners or {}, ", "), link = r.itemLink, index = i }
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

-- Check the listing identity and price again on the click that opens Blizzard's
-- confirmation. The server supplies the final commodity quote in that dialog.
function A:Buy(item, commodity, shown, quantity, displayedTotal, maxPrice)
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
            if row.price and row.price > 0 and row.price <= GetMoney() then
                AuctionHouseFrame:StartItemBuyout(row.id, row.price)
                return true
            elseif not row.price and row.bid and row.bid > 0 and row.bid <= GetMoney()
                and row.bidder ~= UnitGUID("player") then
                AuctionHouseFrame:StartItemBid(row.id, row.bid)
                return true
            end
        end
    end
    return false
end

function A:SellTerms(item, quantity, price, duration)
    if quantity < 1 or price < 1 or not AH.IsThrottledMessageSystemReady() or not self:StillInBag(item) then return end
    local status = AH.GetItemCommodityStatus(item.loc)
    if status == Enum.ItemCommodityStatus.Unknown then return end
    local commodity = status == Enum.ItemCommodityStatus.Commodity
    -- Gear is posted individually, preserving this exact bag item's modifiers.
    local limit = commodity and AH.GetAvailablePostCount(item.loc) or 1
    if quantity > limit or (not AH.SupportsCopperValues() and price % 100 ~= 0) then return end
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

function A:Post(item, quantity, price, duration)
    if self.pendingFrame and self.pendingArgs == self.pendingFrame.pendingPost then return false end
    local deposit, commodity = self:SellTerms(item, quantity, price, duration)
    if not deposit or deposit > GetMoney() then return false end
    -- Some postings need a second server-requested confirmation. Supply the
    -- original arguments to the same confirmation path as the stock Sell tab.
    if commodity then
        if AH.PostCommodity(item.loc, duration, quantity, price) then
            cacheConfirmation(AuctionHouseFrame.CommoditiesSellFrame, item.loc, duration, quantity, price)
        end
    elseif AH.PostItem(item.loc, duration, quantity, nil, price) then
        cacheConfirmation(AuctionHouseFrame.ItemSellFrame, item.loc, duration, quantity, nil, price)
    end
    return true
end

function A:Matches(item, commodity, eventKey)
    if not item then return false end
    if type(eventKey) == "number" then return commodity and item.key.itemID == eventKey end
    return not commodity and sameKey(item.key, eventKey)
end
