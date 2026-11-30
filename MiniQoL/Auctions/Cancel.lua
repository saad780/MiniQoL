local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
---------------------------------------------------------------------------
-- QoL Cancel: your auctions, an undercut scan and cancelling
---------------------------------------------------------------------------
local Cancel = {}
A.CancelView = Cancel

local FOOTER_H = 30
local STATUS = {
    undercut = { "Undercut", UI.RED, 1 }, lowest = { "Lowest", UI.GREEN, 3 },
    sold = { "Sold", UI.GREY, 5 }, bid = { "Has a bid", UI.GOLD, 4 }, unknown = { "", UI.GREY, 2 },
    cancelling = { "Cancelling", UI.GREY, 6 },
}

function Cancel:Build()
    self.market = {}
    local tb = self.toolbar
    self.settings = self:SettingsButton()
    self.cancelNext = UI.Button(tb, "Cancel undercut", 156, function() self:CancelNext() end)
    self.cancelNext:SetPoint("RIGHT", self.settings, "LEFT", -4, 0)
    UI.Tip(self.cancelNext, "Cancel undercut", "Cancels your next undercut auction. Each click cancels one, as the game requires.")
    self.scanButton = UI.Button(tb, "Undercut scan", 124, function() self:Scan() end)
    self.scanButton:SetPoint("RIGHT", self.cancelNext, "LEFT", -14, 0)
    UI.Tip(self.scanButton, "Undercut scan", "Checks the live price of each item you are selling and marks the auctions someone has undercut.")
    self.search = UI.SearchBox(tb, "Filter your auctions")
    self.search:SetPoint("LEFT", tb, "LEFT", 6, 0)
    self.search:SetWidth(300)
    self.search:HookScript("OnTextChanged", function() self:PaintList() end)

    local body = self.body
    local inset = UI.Inset(body)
    inset:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    inset:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, FOOTER_H)
    self.list = UI.Table(inset, {
        columns = {
            { title = "Item", icon = true, sort = function(r) return r.name end, draw = UI.Cells.Item },
            { title = "Quantity", width = 70, align = "RIGHT", sortDown = true, sort = function(r) return r.count end,
              draw = UI.Cells.Number("count") },
            { title = "Price each", width = 128, align = "RIGHT", sort = function(r) return r.price or math.huge end,
              draw = UI.Cells.Money("price") },
            { title = "Bid", width = 112, align = "RIGHT", sort = function(r) return r.bid or 0 end,
              draw = UI.Cells.Money("bid") },
            { title = "Time left", width = 90, sort = function(r) return r.timeLeft or 0 end, draw = function(cell, row)
                if row.sold then return end
                cell.text:SetText(row.timeLeft and SecondsToTime(row.timeLeft, true)
                    or (row.band and A.TIME_LEFT[row.band + 1]) or "")
            end },
            { title = "Status", width = 100, sort = function(r) return STATUS[self:StatusOf(r)][3] end,
              draw = function(cell, row)
                local s = STATUS[self:StatusOf(row)]
                cell.text:SetText(s[1])
                UI.Color(cell.text, s[2])
            end },
        },
        sort = 6,
        onClick = function(row) self.selected = row; self.list:Repaint(); self:Paint() end,
        onEnter = UI.ItemTooltip,
        selected = function(row) return self.selected ~= nil and self.selected.id == row.id end,
        empty = "You have no auctions up." })
    self.list:SetPoint("TOPLEFT", 4, -4)
    self.list:SetPoint("BOTTOMRIGHT", -4, 4)

    local footer = CreateFrame("Frame", nil, body)
    footer:SetPoint("BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", 0, 0)
    footer:SetHeight(FOOTER_H - 4)
    self.note = UI.Text(footer, "GameFontNormal", "")
    self.note:SetPoint("LEFT", 8, 0)
    self.note:SetPoint("RIGHT", -150, 0)
    self.cancelButton = UI.Button(footer, "Cancel auction", 140, function()
        local row = self.selected
        if A:Cancel(row) then
            row.cancelling = true
            self:Status(("Cancelling %s..."):format(row.name))
            self:PaintList()
        end
    end)
    self.cancelButton:SetPoint("RIGHT", 0, 0)
    UI.Tip(self.cancelButton, "Cancel auction", function()
        local row = self.selected
        if not row then return "Select one of your auctions first." end
        local cost = AH.GetCancelCost and AH.GetCancelCost(row.id)
        if cost and cost > 0 then return "Cancelling costs " .. UI.Money(cost) .. "." end
        return "Returns the item by mail."
    end)
end

function Cancel:StatusOf(row)
    if row.cancelling then return "cancelling" end
    if row.sold then return "sold" end
    if row.bidder then return "bid" end
    local market = row.price and self.market[row.keyID]
    if market == nil then return "unknown" end
    if market and market < row.price then return "undercut" end
    return "lowest"
end

function Cancel:Opened()
    if self.stale then self.stale, self.market = false, {} end
    self:Refresh()
end

function Cancel:Closed()
    self.search:ClearFocus()
    self.scanRun = nil
end

function Cancel:SettingsChanged() end

function Cancel:Refresh()
    self:Query({ kind = "owned",
        send = function() AH.QueryOwnedAuctions({ { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } }) end,
        accept = function(event) return event == "OWNED_AUCTIONS_UPDATED" end,
        done = function() self:GotOwned() end })
end

function Cancel:GotOwned()
    self.rows = A:OwnedRows()
    if self.selected then
        local id = self.selected.id
        self.selected = nil
        for _, row in ipairs(self.rows) do if row.id == id then self.selected = row end end
    end
    self:PaintList()
    if not self.scanRun then self:Summary() end
end

function Cancel:PaintList()
    local filter = self.search:GetText():lower()
    local rows = {}
    for _, row in ipairs(self.rows or {}) do
        if filter == "" or row.name:lower():find(filter, 1, true) then rows[#rows + 1] = row end
    end
    self.list:SetRows(rows)
    self:Paint()
end

function Cancel:Undercut()
    local list = {}
    for _, row in ipairs(self.rows or {}) do
        if self:StatusOf(row) == "undercut" and A:CanCancel(row) then list[#list + 1] = row end
    end
    return list
end

function Cancel:Summary()
    local active, sold, value, undercut = 0, 0, 0, #self:Undercut()
    for _, row in ipairs(self.rows or {}) do
        if row.sold then
            sold = sold + 1
        else
            active = active + 1
            value = value + (row.price or row.bid or 0) * (row.commodity and row.count or 1)
        end
    end
    local text = active == 0 and "No auctions up"
        or ("%d %s up, worth %s"):format(active, active == 1 and "auction" or "auctions", UI.Money(value))
    if undercut > 0 then text = text .. (", %d undercut"):format(undercut) end
    if sold > 0 then text = text .. (", %d sold"):format(sold) end
    self:Status(text)
end

function Cancel:Paint()
    local undercut = #self:Undercut()
    self.cancelNext:SetText(undercut > 0 and ("Cancel undercut (%d)"):format(undercut) or "Cancel undercut")
    self.cancelNext:SetEnabled(undercut > 0)
    self.scanButton:SetEnabled(self.scanRun == nil and self.rows ~= nil and #self.rows > 0)
    self.cancelButton:SetEnabled(A:CanCancel(self.selected))
end

function Cancel:QueryEnded() self:Paint() end

-- Each item once, in turn: the cheapest buyout that is not yours.
function Cancel:Scan()
    local keys, seen = {}, {}
    for _, row in ipairs(self.rows or {}) do
        if not row.sold and row.price and not seen[row.keyID] then
            seen[row.keyID] = true
            keys[#keys + 1] = row
        end
    end
    if #keys == 0 then return end
    local run = { keys = keys, index = 0 }
    self.scanRun, self.market = run, {}
    self:PaintList()
    self:ScanNext(run)
end

function Cancel:ScanNext(run)
    if self.scanRun ~= run then return end
    run.index = run.index + 1
    local row = run.keys[run.index]
    if not row then
        self.scanRun = nil
        local n = #self:Undercut()
        self:Status(n == 0 and "None of your auctions are undercut." or
            ("%d of your auctions %s undercut."):format(n, n == 1 and "is" or "are"), n > 0 and UI.RED or UI.GOLD)
        self:PaintList()
        return
    end
    local item = { key = row.key, id = row.keyID, name = row.name }
    self:ListingsQuery(item, function(listings)
        if self.scanRun ~= run then return end
        local competitor = A:Cheapest(listings)
        self.market[row.keyID] = competitor or false
        self.list:Repaint()
        self:ScanNext(run)
    end, function()
        if self.scanRun == run then self:ScanNext(run) end
    end)
    self:Status(("Scanning %d of %d: %s"):format(run.index, #run.keys, row.name))
    self:Paint()
end

function Cancel:CancelNext()
    local row = self:Undercut()[1]
    if row and A:Cancel(row) then
        row.cancelling = true
        self:Status(("Cancelling %s..."):format(row.name))
        self:PaintList()
    end
end

function Cancel:OnEvent(event)
    if event == "AUCTION_CANCELED" or event == "AUCTION_HOUSE_AUCTION_CREATED" then
        if not self.scanRun then self:Refresh() end
    elseif event == "OWNED_AUCTIONS_UPDATED" and not self:Busy() then
        self:GotOwned()
    elseif event == "PLAYER_MONEY" or event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        self:Paint()
    end
end
