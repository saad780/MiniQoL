local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
---------------------------------------------------------------------------
-- The tabs
---------------------------------------------------------------------------
-- Each tab has a toolbar where the game's search bar sits and a body where its
-- category and result lists sit, so the three line up with the stock tabs.
local View = {}
A.View = View

local EVENTS = {
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_KEY_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
    "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_FAVORITES_UPDATED",
    "OWNED_AUCTIONS_UPDATED", "AUCTION_CANCELED",
}

function View:Status(text, colour)
    if not self.note then return end
    self.note:SetText(text or "")
    UI.Color(self.note, colour or UI.GOLD)
end

-- One server query at a time. q.send runs once the throttle allows (and
-- q.ready, if given, agrees); q.accept(event, ...) recognises the reply and
-- q.done handles it. A query asked for while another is out waits for that
-- reply, which is then dropped: the two could not be told apart.
function View:Query(q)
    if self.request and self.request.sent then
        self.queued = q
        return
    end
    self.request, self.queued = q, nil
    if q.waiting ~= false then
        self:Status(AH.IsThrottledMessageSystemReady() and "Searching the auction house..." or "Waiting for the auction house...")
    end
    self:SendQuery()
    C_Timer.After(12, function()
        if self.request ~= q then return end
        self.request = nil
        if self:RunQueued() then return end
        if q.failed then q.failed("The auction house did not answer. Try again.")
        else self:Status("The auction house did not answer. Try again.", UI.RED) end
        self:QueryEnded()
    end)
end

function View:SendQuery()
    local q = self.request
    if not q or q.sent or not AH.IsThrottledMessageSystemReady() then return end
    if q.ready and not q.ready() then return end
    q.sent = true
    q.send()
end

function View:RunQueued()
    local q = self.queued
    if not q then return false end
    self.queued = nil
    self:Query(q)
    return true
end

function View:Busy() return self.request ~= nil end

function View:QueryEnded() if self.Paint then self:Paint() end end

function View:CancelQueries()
    self.request, self.queued = nil, nil
end

function View:Event(event, ...)
    if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        self:SendQuery()
    end
    local q = self.request
    if q and q.sent then
        if event == "AUCTION_HOUSE_SHOW_ERROR" then
            self.request = nil
            if not self:RunQueued() then
                local text = AuctionHouseUtil.GetErrorText(...)
                if q.failed then q.failed(text) else self:Status(text, UI.RED) end
                self:QueryEnded()
            end
        elseif q.accept(event, ...) then
            self.request = nil
            if not self:RunQueued() then
                q.done(event, ...)
                self:QueryEnded()
            end
        end
    end
    if self.OnEvent then self:OnEvent(event, ...) end
end

-- A browse query for a search spec, answered by the browse events.
function View:BrowseQuery(spec, favorites, done, failed)
    local query, err = A:BrowseQuery(spec)
    if not query then return nil, err end
    self:Query({ kind = "browse", failed = failed,
        send = function()
            if favorites then AH.SearchForFavorites(query.sorts) else AH.SendBrowseQuery(query) end
        end,
        accept = function(event) return event:find("AUCTION_HOUSE_BROWSE", 1, true) ~= nil end,
        done = function(event)
            if event == "AUCTION_HOUSE_BROWSE_FAILURE" then
                if failed then failed("The search failed. Try again.") end
                return
            end
            local rows = A:BrowseRows()
            A:RecordBrowse(rows)
            done(rows)
        end })
    return true
end

-- Listings for one item. Commodity or not comes from the item key, which the
-- client may have to load first.
function View:ListingsQuery(item, done, failed, levels)
    self:Query({ kind = "listings", failed = failed,
        ready = function() return AH.GetItemKeyInfo(item.key) ~= nil end,
        send = function()
            local info = AH.GetItemKeyInfo(item.key)
            item.commodity = info.isCommodity
            item.name = item.name or info.itemName
            local sort = item.commodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout
            local range = not item.commodity and levels or nil
            AH.SendSearchQuery(item.key, {{sortOrder = sort, reverseSort = false}}, true,
                range and range.minLevel or 0, range and range.maxLevel or 0)
        end,
        accept = function(event, key)
            return (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED"
                or event == "COMMODITY_SEARCH_RESULTS_ADDED" or event == "ITEM_SEARCH_RESULTS_ADDED")
                and A:Matches(item, item.commodity, key)
        end,
        done = function()
            local rows = A:Listings(item.key, item.commodity)
            A:RecordListings(item.id or A:KeyString(item.key), rows)
            local full
            if item.commodity then full = AH.HasFullCommoditySearchResults(item.key.itemID)
            else full = AH.HasFullItemSearchResults(item.key) end
            done(rows, full)
        end })
end

function View:MoreListings(item, done)
    self:Query({ kind = "more",
        send = function()
            if item.commodity then AH.RequestMoreCommoditySearchResults(item.key.itemID)
            else AH.RequestMoreItemSearchResults(item.key) end
        end,
        accept = function(event, key)
            return (event == "COMMODITY_SEARCH_RESULTS_ADDED" or event == "ITEM_SEARCH_RESULTS_ADDED"
                or event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED")
                and A:Matches(item, item.commodity, key)
        end,
        done = function()
            local rows = A:Listings(item.key, item.commodity)
            local full
            if item.commodity then full = AH.HasFullCommoditySearchResults(item.key.itemID)
            else full = AH.HasFullItemSearchResults(item.key) end
            done(rows, full)
        end })
end

---------------------------------------------------------------------------
-- Building a tab
---------------------------------------------------------------------------
local function anchor(frame, point, target, targetPoint, x, y, fallbackX, fallbackY)
    if target then frame:SetPoint(point, target, targetPoint, x, y)
    else frame:SetPoint(point, AuctionHouseFrame, point, fallbackX, fallbackY) end
end

function A:NewView(name, title, mixin, header)
    local f = CreateFrame("Frame", nil, AuctionHouseFrame)
    f:Hide()
    f:SetAllPoints(AuctionHouseFrame)
    Mixin(f, View, mixin)
    local blizz = AuctionHouseFrame
    f.body = CreateFrame("Frame", nil, f)
    anchor(f.body, "TOPLEFT", blizz.CategoriesList, "TOPLEFT", 0, 0, 4, -73)
    anchor(f.body, "BOTTOMRIGHT", blizz.BrowseResultsFrame, "BOTTOMRIGHT", 0, 0, -4, 26)
    -- The row above the panels, as wide as they are: the portrait ends above it.
    f.toolbar = CreateFrame("Frame", nil, f)
    f.toolbar:SetPoint("BOTTOMLEFT", f.body, "TOPLEFT", 0, 8)
    f.toolbar:SetPoint("BOTTOMRIGHT", f.body, "TOPRIGHT", 0, 8)
    f.toolbar:SetHeight(26)
    f:Build()
    f:SetScript("OnShow", function(self)
        FrameUtil.RegisterFrameForEvents(self, EVENTS)
        self:Opened()
    end)
    f:SetScript("OnHide", function(self)
        self:CancelQueries()
        FrameUtil.UnregisterFrameForEvents(self, EVENTS)
        if self.Closed then self:Closed() end
    end)
    f:SetScript("OnEvent", View.Event)
    self.views = self.views or {}
    self.views[#self.views + 1] = f
    LibStub("LibAHTab-1-0"):CreateTab("MiniQoL" .. name, f, title, header)
    return f
end

-- The toolbar's settings button, the same on every tab.
function View:SettingsButton()
    local b = UI.Button(self.toolbar, "Settings", 84, function() A:OpenSettings(AuctionHouseFrame) end)
    b:SetPoint("RIGHT", self.toolbar, "RIGHT", 0, 0)
    return b
end

function A:Attach()
    if self.attached or not AuctionHouseFrame or not AuctionHouseFrame.Tabs then return end
    self.attached = true
    -- Blizzard also dismisses this overlay on cancellation and AH close.
    -- Its confirmation must never retain a cancelled Mini QoL posting.
    hooksecurefunc(AuctionHouseFrame, "SetDialogOverlayShown", function(_, shown)
        if not shown then self:ClearPendingPost() end
    end)
    self.buyView = self:NewView("Buy", "QoL Buy", A.BuyView, "Mini QoL - Buy")
    self.sellView = self:NewView("Sell", "QoL Sell", A.SellView, "Mini QoL - Sell")
    self.cancelView = self:NewView("Cancel", "QoL Cancel", A.CancelView, "Mini QoL - Your auctions")
end

function A:Start()
    if self.listener or not AH then return end
    self:Pricing()
    self:HookTooltips()
    self.listener = CreateFrame("Frame")
    self.listener:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    self.listener:RegisterEvent("ADDON_LOADED")
    self.listener:RegisterEvent("AUCTION_HOUSE_CLOSED")
    self.listener:SetScript("OnEvent", function(_, event, arg)
        if event == "REPLICATE_ITEM_LIST_UPDATE" or event == "AUCTION_HOUSE_CLOSED" then
            self:ScanEvent(event)
            -- Live listings are not worth keeping between visits.
            if event == "AUCTION_HOUSE_CLOSED" then
                for _, view in ipairs(self.views or {}) do view.stale = true end
            end
            return
        end
        if (event == "ADDON_LOADED" and arg == "Blizzard_AuctionHouseUI")
            or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and arg == Enum.PlayerInteractionType.Auctioneer) then
            self:Attach()
            if self.attached then
                self.listener:UnregisterEvent("ADDON_LOADED")
                self.listener:UnregisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
            end
        end
    end)
    if AuctionHouseFrame then
        self:Attach()
        if self.attached then
            self.listener:UnregisterEvent("ADDON_LOADED")
            self.listener:UnregisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        end
    end
end
