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
    "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "AUCTION_HOUSE_FAVORITES_UPDATED",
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

local function readListings(item, done)
    local rows = A:Listings(item.key, item.commodity)
    local full
    if item.commodity then full = AH.HasFullCommoditySearchResults(item.key.itemID)
    else full = AH.HasFullItemSearchResults(item.key) end
    if not item.restrictedLevels then A:RecordListings(item.id or A:KeyString(item.key), rows, full) end
    done(rows, full)
end

-- Listings for one item. Commodity or not comes from the item key, which the
-- client may have to load first.
function View:ListingsQuery(item, done, failed, levels, knownCommodity)
    local info
    self:Query({ kind = "listings", failed = failed,
        ready = function()
            if knownCommodity ~= nil then return true end
            info = AH.GetItemKeyInfo(item.key)
            return info ~= nil
        end,
        send = function()
            if info then
                item.commodity = info.isCommodity
                item.name = item.name or info.itemName
            else
                item.commodity = knownCommodity
            end
            local sort = item.commodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout
            local range = not item.commodity and levels or nil
            item.restrictedLevels = range and ((range.minLevel or 0) > 0 or (range.maxLevel or 0) > 0)
            AH.SendSearchQuery(item.key, {{sortOrder = sort, reverseSort = false}}, true,
                range and range.minLevel or 0, range and range.maxLevel or 0)
        end,
        accept = function(event, key)
            return (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED"
                or event == "COMMODITY_SEARCH_RESULTS_ADDED" or event == "ITEM_SEARCH_RESULTS_ADDED")
                and A:Matches(item, item.commodity, key)
        end,
        done = function() readListings(item, done) end })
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
        done = function() readListings(item, done) end })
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

-- The scan belongs to the auction house. Keep its progress visible even
-- when the player stays on a Blizzard tab or switches tabs mid-scan.
function A:PaintScan(scan, complete)
    if self.buyView then self.buyView:PaintScanButton() end
    if not AuctionHouseFrame then return end
    local bar = self.scanBar
    if not bar then
        bar = CreateFrame("StatusBar", nil, AuctionHouseFrame)
        bar:SetSize(200, 18)
        bar:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -6, 2)
        bar:SetClampedToScreen(true)
        bar:SetFrameLevel(AuctionHouseFrame:GetFrameLevel() + 8)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(0.43, 0.32, 0.13)
        bar:SetMinMaxValues(0, 100)
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.08, 0.07, 0.06, 0.95)
        bar.label = UI.Text(bar, "GameFontHighlightSmall", nil, "CENTER")
        bar.label:SetPoint("CENTER")
        self.scanBar = bar
    end
    local percent = complete and 100 or (scan.total and scan.total > 0 and math.floor(scan.index * 100 / scan.total)) or 0
    bar:SetValue(percent)
    bar.label:SetText(scan.total and ("Full scan  %d%%"):format(percent) or "Full scan  0% · Waiting for listings")
    bar:Show()
end

function A:ScanFinished(scan, complete, items)
    if complete then
        self:PaintScan(scan, true)
        C_Timer.After(2, function() if not self.scan and self.scanBar then self.scanBar:Hide() end end)
    else
        if self.scanBar then self.scanBar:Hide() end
        if self.buyView then self.buyView:PaintScanButton() end
    end
    local text = complete and ("Full scan complete. Prices for %s items."):format(BreakUpLargeNumbers(items))
        or "The full scan stopped before it finished."
    if complete and scan.missing > 0 then
        text = ("Partial scan. Prices for %s items. Skipped %s unreadable listings."):format(
            BreakUpLargeNumbers(items), BreakUpLargeNumbers(scan.missing))
    end
    if ns.Print then ns:Print(text) end
    if self.sellView and not self.sellView.stale then self.sellView:ScanEnded() end
end

function A:Attach()
    if self.attached or not AuctionHouseFrame or not AuctionHouseFrame.Tabs then return end
    self.attached = true
    -- Blizzard also dismisses this overlay on cancellation and AH close.
    -- Its confirmation must never retain a cancelled Mini QoL posting.
    hooksecurefunc(AuctionHouseFrame, "SetDialogOverlayShown", function(_, shown)
        if not shown then
            local frame = self.pendingFrame
            -- The stock ConfirmPost clears its saved arguments when accepted.
            local confirmed = frame and frame.pendingPost ~= self.pendingArgs
            self:ClearPendingPost()
            local sell = self.sellView
            if frame and sell and sell.pendingMarked then
                if confirmed or sell.pendingMarked.created then sell:WaitForMarkedPost()
                else sell:FailedMarkedPost("Post cancelled.") end
            end
        end
    end)
    self.buyView = self:NewView("Buy", "QoL Buy", A.BuyView, "Mini QoL - Buy")
    self.sellView = self:NewView("Sell", "QoL Sell", A.SellView, "Mini QoL - Sell")
    self.cancelView = self:NewView("Cancel", "QoL Cancel", A.CancelView, "Mini QoL - Your auctions")
    if self.scan then self:PaintScan(self.scan) end
end

-- Some addons with auction tools use a broader category or omit it entirely.
local auctionAddons = {
    Auctionator = "Auctionator", AHledger = "AHledger", MarketeerForever = "Marketeer",
    Mastercraft = "Mastercraft", TradeSkillMaster = "TradeSkillMaster",
    ["Auc-Advanced"] = "Auctioneer", Auctioneer = "Auctioneer", ["aux-addon"] = "aux",
}

function A:CheckAuctionAddon(name)
    if name == "MiniQoL" or name:match("^Blizzard_") then return end
    local title = auctionAddons[name]
    if not title then
        local category = C_AddOns.GetAddOnMetadata(name, "Category-enUS") or C_AddOns.GetAddOnMetadata(name, "Category")
        if category ~= "Auctions" and category ~= "Auction House" then return end
        title = name
    end
    if self.warnedAddons[title] then return end
    self.warnedAddons[title] = true
    if not self.newAuctionAddons then
        self.newAuctionAddons = {}
        C_Timer.After(0, function()
            local names = self.newAuctionAddons
            self.newAuctionAddons = nil
            table.sort(names)
            ns:Print(("Auction features may overlap with %s. You can turn off Mini QoL's Auction House module in /mqol auctions."):format(table.concat(names, ", ")))
        end)
    end
    table.insert(self.newAuctionAddons, title)
end

function A:Start()
    if self.listener or not AH then return end
    self:SelectMarket()
    self:Pricing()
    self:HookTooltips()
    self:ConnectBaganatorMarks()
    if EventRegistry then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function()
            C_Timer.After(0, function() self:RefreshStockAuctionMarks() end)
        end, self)
    end
    self.warnedAddons = {}
    for i = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(i)
        if name and ns:Loaded(name) then self:CheckAuctionAddon(name) end
    end
    self.listener = CreateFrame("Frame")
    self.listener:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    self.listener:RegisterEvent("ADDON_LOADED")
    self.listener:RegisterEvent("AUCTION_HOUSE_SHOW")
    self.listener:RegisterEvent("AUCTION_HOUSE_CLOSED")
    self.listener:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR")
    self.listener:RegisterEvent("BAG_UPDATE_DELAYED")
    self.listener:RegisterEvent("GLOBAL_MOUSE_DOWN")
    self.listener:RegisterEvent("GLOBAL_MOUSE_UP")
    self.listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    local priceChanges = { AUCTION_HOUSE_AUCTION_CREATED = true, AUCTION_CANCELED = true, AUCTION_HOUSE_PURCHASE_COMPLETED = true }
    for event in pairs(priceChanges) do self.listener:RegisterEvent(event) end
    self.listener:SetScript("OnEvent", function(_, event, arg)
        if event == "GLOBAL_MOUSE_DOWN" or event == "GLOBAL_MOUSE_UP" then
            self:AuctionMarkMouse(event, arg)
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            self:RefreshStockAuctionMarks()
            return
        end
        if event == "BAG_UPDATE_DELAYED" then
            self:RefreshStockAuctionMarks()
            if self.sellView then self.sellView:RefreshInventory(true) end
            return
        end
        if priceChanges[event] then
            if self.sellView then self.sellView.quotes = nil end
            if event == "AUCTION_HOUSE_AUCTION_CREATED" and self.sellView then self.sellView:MarkedPostCreated() end
            return
        end
        if event == "AUCTION_HOUSE_SHOW_ERROR" then
            if self.sellView and self.sellView.pendingMarked and not self.sellView.pendingMarked.created then
                self.sellView:FailedMarkedPost(AuctionHouseUtil.GetErrorText(arg))
            end
            return
        end
        if event == "AUCTION_HOUSE_SHOW" then
            if not self.atAuctionHouse then
                self.atAuctionHouse = true
                local visit = {}
                self.auctionVisit = visit
                local marks = self:AuctionMarks()
                if marks and next(marks) then
                    -- Give the stock auction house a chance to select its opening tab.
                    C_Timer.After(0, function()
                        if self.auctionVisit ~= visit or not self.sellView or not AuctionHouseFrame:IsShown() then return end
                        if #self:Bags(true) == 0 then return end
                        LibStub("LibAHTab-1-0"):SetSelected("MiniQoLSell")
                        self.sellView:SetMarkedMode(true)
                    end)
                end
                self:ScheduleAutoScan()
            end
            return
        end
        if event == "REPLICATE_ITEM_LIST_UPDATE" or event == "AUCTION_HOUSE_CLOSED" then
            -- Live listings are not worth keeping between visits.
            if event == "AUCTION_HOUSE_CLOSED" then
                self.atAuctionHouse = false
                self.auctionVisit = nil
                if self.sellView then
                    self.sellView.pendingMarked, self.sellView.markedOnly, self.sellView.skippedMarks = nil, nil, nil
                end
                self:ScheduleAutoScan()
                if self.scanBar then self.scanBar:Hide() end
                for _, view in ipairs(self.views or {}) do view.stale = true end
            end
            self:ScanEvent(event)
            return
        end
        if event == "ADDON_LOADED" then
            self:CheckAuctionAddon(arg)
            if arg == "Baganator" then self:ConnectBaganatorMarks() end
        end
        if (event == "ADDON_LOADED" and arg == "Blizzard_AuctionHouseUI")
            or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and arg == Enum.PlayerInteractionType.Auctioneer) then
            self:Attach()
            if self.attached then
                self.listener:UnregisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
            end
        end
    end)
    if AuctionHouseFrame then
        self:Attach()
        if self.attached then
            self.listener:UnregisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        end
    end
end
