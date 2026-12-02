local _, ns = ...
local A, AH = ns.Auctions, C_AuctionHouse

local DAY = 86400
local KEEP_DAYS = 30
local KEEP_POSTS = 20
local KEEP_RECENT = 20
A.SCAN_COOLDOWN = 15 * 60

---------------------------------------------------------------------------
-- Item identity
---------------------------------------------------------------------------
-- Prices are kept per item and random suffix ("of the Bear"), which is what
-- separates otherwise identical items here; battle pets per species.
function A:KeyString(key)
    if key.battlePetSpeciesID and key.battlePetSpeciesID > 0 then return "p" .. key.battlePetSpeciesID end
    if key.itemSuffix and key.itemSuffix ~= 0 then return key.itemID .. ":" .. key.itemSuffix end
    return tostring(key.itemID)
end

-- item:ID:enchant:gem1:gem2:gem3:gem4:suffix:...
function A:LinkKey(link)
    if type(link) ~= "string" then return end
    local species = link:match("battlepet:(%d+)")
    if species then return "p" .. species end
    local id, rest = link:match("item:(%-?%d+):?([^|]*)")
    if not id then return end
    local fields, i = {}, 0
    for field in (rest .. ":"):gmatch("([^:]*):") do
        i = i + 1
        fields[i] = field
        if i >= 6 then break end
    end
    local suffix = tonumber(fields[6])
    if suffix and suffix ~= 0 then return id .. ":" .. suffix end
    return id
end

local function readable(value)
    return not (issecretvalue and issecretvalue(value)) and value ~= nil
end

---------------------------------------------------------------------------
-- Price database
---------------------------------------------------------------------------
-- Per realm and faction: { [key] = { p = latest lowest buyout, d = day it was
-- seen, h = { [day] = lowest that day } } }.
function A:Realm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName()
    return (realm or "?") .. "-" .. (UnitFactionGroup("player") or "")
end

local function bucket(name, realm)
    local all = ns.db[name]
    if type(all) ~= "table" then all = {}; ns.db[name] = all end
    local here = all[realm]
    if type(here) ~= "table" then here = {}; all[realm] = here end
    return here
end

function A:PriceDB() return bucket("auctionPrices", self:Realm()) end

function A:Today() return math.floor(GetServerTime() / DAY) end

function A:RecordPrice(id, price, day, db)
    if not id or type(price) ~= "number" or price <= 0 then return end
    day = day or self:Today()
    db = db or self:PriceDB()
    local entry = db[id]
    if not entry then entry = { h = {} }; db[id] = entry end
    if not entry.d or day >= entry.d then entry.p, entry.d = price, day end
    local low = entry.h[day]
    if not low or price < low then entry.h[day] = price end
    if low then return end
    -- A new day: let the oldest go.
    for old in pairs(entry.h) do
        if old <= day - KEEP_DAYS then entry.h[old] = nil end
    end
end

function A:PriceOf(id)
    local entry = id and self:PriceDB()[id]
    if entry then return entry.p, entry.d end
end

-- Newest first: { day, price }.
function A:History(id)
    local entry, list = id and self:PriceDB()[id], {}
    for day, price in pairs(entry and entry.h or {}) do list[#list + 1] = { day = day, price = price } end
    table.sort(list, function(a, b) return a.day > b.day end)
    return list
end

function A:RecordBrowse(rows)
    for _, row in ipairs(rows) do self:RecordPrice(row.id, row.price) end
end

function A:RecordListings(id, listings)
    local cheapest
    for _, row in ipairs(listings) do
        if row.price and (not cheapest or row.price < cheapest) then cheapest = row.price end
    end
    self:RecordPrice(id, cheapest)
end

function A:DayText(day)
    local ago = self:Today() - day
    if ago <= 0 then return "Today" elseif ago == 1 then return "Yesterday" end
    return date and date("%d %b", day * DAY + DAY / 2) or ("Day " .. day)
end

---------------------------------------------------------------------------
-- Full scan
---------------------------------------------------------------------------
-- The whole auction house in one reply, allowed every 15 minutes. It is read a
-- thousand auctions a frame so a large house does not stall the game.
function A:LastScan() return bucket("auctionScans", "time")[self:Realm()] end

function A:ScanWait()
    local requested = bucket("auctionScans", "requested")[self:Realm()]
    local completed = self:LastScan()
    -- The server's cooldown starts when the request is sent.
    local started = requested or completed or 0
    local readyAt = started + self.SCAN_COOLDOWN
    local wait = math.max(0, readyAt - GetServerTime())
    return wait, completed ~= nil and completed >= started, readyAt
end

function A:ScheduleAutoScan()
    if self.scanTimer then self.scanTimer:Cancel(); self.scanTimer = nil end
    if not self.atAuctionHouse or self.scan then return end
    local last, wait = self:LastScan(), self:ScanWait()
    if last then wait = math.max(wait, last + DAY + 1 - GetServerTime()) end
    if wait > 0 then
        self.scanTimer = C_Timer.NewTimer(wait, function()
            self.scanTimer = nil
            self:ScheduleAutoScan()
        end)
    else
        self:FullScan()
    end
end

function A:ScanEvent(event)
    local scan = self.scan
    if not scan then return end
    if event == "AUCTION_HOUSE_CLOSED" then
        self:FinishScan(false)
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" and not scan.total then
        scan.total, scan.index, scan.mins = AH.GetNumReplicateItems(), 0, {}
        self:ScanBatch()
    end
end

function A:ScanBatch()
    local scan = self.scan
    if not scan then return end
    local stop = math.min(scan.index + 1000, scan.total)
    for i = scan.index, stop - 1 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = AH.GetReplicateItemInfo(i)
        if itemID and buyout and buyout > 0 and count and count > 0 then
            local id = self:LinkKey(AH.GetReplicateItemLink(i)) or tostring(itemID)
            local unit = math.ceil(buyout / count)
            if not scan.mins[id] or unit < scan.mins[id] then scan.mins[id] = unit end
        end
    end
    scan.index = stop
    if stop >= scan.total then
        self:FinishScan(true)
    else
        self:PaintScan(scan)
        C_Timer.After(0, function() if self.scan == scan then self:ScanBatch() end end)
    end
end

function A:FinishScan(complete)
    local scan = self.scan
    if not scan then return end
    self.scan = nil
    self.listener:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    local items = 0
    if complete then
        local day, db = self:Today(), self:PriceDB()
        for id, price in pairs(scan.mins) do
            self:RecordPrice(id, price, day, db)
            items = items + 1
        end
        bucket("auctionScans", "time")[self:Realm()] = GetServerTime()
    end
    self:ScanFinished(scan, complete, items)
    self:ScheduleAutoScan()
end

function A:FullScan()
    if self.scan or not AH.ReplicateItems or self:ScanWait() > 0 then return false end
    local scan = { index = 0 }
    self.scan = scan
    if self.scanTimer then self.scanTimer:Cancel(); self.scanTimer = nil end
    bucket("auctionScans", "requested")[self:Realm()] = GetServerTime()
    self.listener:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    self:PaintScan(scan)
    AH.ReplicateItems()
    C_Timer.After(90, function()
        if self.scan == scan and not scan.total then self:FinishScan(false) end
    end)
    return true
end

---------------------------------------------------------------------------
-- Your postings
---------------------------------------------------------------------------
function A:RecordPost(id, price, quantity)
    if not id then return end
    local here = bucket("auctionPosts", self:Realm())
    local list = here[id]
    if type(list) ~= "table" then list = {}; here[id] = list end
    table.insert(list, 1, { t = GetServerTime(), p = price, q = quantity })
    for i = #list, KEEP_POSTS + 1, -1 do list[i] = nil end
end

function A:Postings(id)
    local list = id and bucket("auctionPosts", self:Realm())[id]
    return type(list) == "table" and list or {}
end

---------------------------------------------------------------------------
-- Shopping lists and recent searches
---------------------------------------------------------------------------
-- Each list is { name = "...", terms = { search spec, ... } }. Searches saved
-- before there were lists become the first one.
function A:Lists()
    local lists = ns.db.auctionLists
    if type(lists) ~= "table" then
        lists = {}
        ns.db.auctionLists = lists
        local saved = ns.db.auctionSearches
        if type(saved) == "table" and #saved > 0 then
            local terms = {}
            for _, value in ipairs(saved) do terms[#terms + 1] = self:SearchSpec(value) end
            lists[1] = { name = "Saved searches", terms = terms }
        end
    end
    return lists
end

function A:FindList(name)
    for i, list in ipairs(self:Lists()) do
        if list.name:lower() == name:lower() then return list, i end
    end
end

local function unique(base)
    local name, n = base, 1
    while A:FindList(name) do n = n + 1; name = ("%s (%d)"):format(base, n) end
    return name
end

function A:NewList(name)
    name = strtrim(name or "")
    if name == "" then return nil end
    local list = { name = unique(name), terms = {} }
    table.insert(self:Lists(), list)
    return list
end

function A:RenameList(list, name)
    name = strtrim(name or "")
    if name == "" or not list then return false end
    local other = self:FindList(name)
    if other and other ~= list then return false end
    list.name = name
    return true
end

function A:DeleteList(list)
    for i, other in ipairs(self:Lists()) do
        if other == list then table.remove(self:Lists(), i); return true end
    end
    return false
end

function A:TermIndex(list, spec)
    local wanted = self:Signature(self:SearchSpec(spec))
    for i, term in ipairs(list and list.terms or {}) do
        if self:Signature(term) == wanted then return i end
    end
end

function A:AddTerm(list, spec)
    if not list or self:TermIndex(list, spec) then return false end
    local term = self:SearchSpec(spec)
    if term.text == "" and self:FilterCount(term) == 0 then return false end
    table.insert(list.terms, term)
    return true
end

function A:RemoveTerm(list, index) if list then table.remove(list.terms, index) end end

function A:MoveTerm(list, index, delta)
    local to = index + delta
    if not list or not list.terms[to] then return end
    list.terms[index], list.terms[to] = list.terms[to], list.terms[index]
end

function A:Recent()
    if type(ns.db.auctionRecent) ~= "table" then ns.db.auctionRecent = {} end
    return ns.db.auctionRecent
end

function A:AddRecent(spec)
    local recent = self:Recent()
    local term = self:SearchSpec(spec)
    if term.text == "" and self:FilterCount(term) == 0 then return end
    local wanted = self:Signature(term)
    for i = #recent, 1, -1 do
        if self:Signature(self:SearchSpec(recent[i])) == wanted then table.remove(recent, i) end
    end
    table.insert(recent, 1, term)
    for i = #recent, KEEP_RECENT + 1, -1 do recent[i] = nil end
end

-- Auctionator keeps a term as name;category;item levels;levels;crafted
-- levels;price range in gold;quality;tier;expansion;quantity, with a quoted
-- name for an exact match.
function A:ParseAuctionatorTerm(text)
    if type(text) ~= "string" then return end
    local parts, i = {}, 0
    for field in (text .. ";"):gmatch("([^;]*);") do i = i + 1; parts[i] = field end
    local name = parts[1] or ""
    local exact = name:match('^"(.*)"$')
    local spec = self:SearchSpec(exact or name)
    if exact and exact ~= "" then spec.flags[Enum.AuctionHouseFilter.ExactMatch] = true end
    local min, max = tonumber(parts[5]), tonumber(parts[6])
    spec.minLevel = min and min > 0 and min or nil
    spec.maxLevel = max and max > 0 and max or nil
    local price = tonumber(parts[10])
    spec.maxPrice = price and price > 0 and math.floor(price * 10000) or nil
    local quantity = tonumber(parts[14])
    spec.quantity = quantity and quantity > 0 and quantity or nil
    if spec.text == "" and self:FilterCount(spec) == 0 then return end
    return spec
end

function A:CanImportAuctionator()
    return type(AUCTIONATOR_SHOPPING_LISTS) == "table" and #AUCTIONATOR_SHOPPING_LISTS > 0
end

-- Copies Auctionator's saved shopping lists; a list already copied gains any
-- new terms. Returns how many lists and terms were added.
function A:ImportAuctionator()
    local lists, terms = 0, 0
    if not self:CanImportAuctionator() then return lists, terms end
    for _, source in ipairs(AUCTIONATOR_SHOPPING_LISTS) do
        if type(source) == "table" and not source.isTemporary and type(source.name) == "string" then
            local list = self:FindList(source.name)
            if not list then
                list = { name = source.name, terms = {} }
                table.insert(self:Lists(), list)
                lists = lists + 1
            end
            for _, text in ipairs(type(source.items) == "table" and source.items or {}) do
                local spec = self:ParseAuctionatorTerm(text)
                if spec and self:AddTerm(list, spec) then terms = terms + 1 end
            end
        end
    end
    return lists, terms
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
function A:TooltipLine(tooltip, data, header)
    if not self:Pricing().tooltip then return end
    local link = data and data.hyperlink
    if not readable(link) and tooltip.GetItem then link = select(2, tooltip:GetItem()) end
    if not readable(link) then link = nil end
    local itemID = data and data.id
    local id = self:LinkKey(link) or (readable(itemID) and tostring(itemID))
    if not id then return end
    local price, day = self:PriceOf(id)
    local vendor = id:sub(1, 1) ~= "p" and select(11, C_Item.GetItemInfo(link or itemID))
    if readable(vendor) and type(vendor) == "number" and vendor > 0 then
        header()
        tooltip:AddDoubleLine("Vendor", GetMoneyString(vendor, true), 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if price then
        local ago = self:Today() - day
        local label = ago <= 0 and "Auction" or ("Auction (%dd ago)"):format(ago)
        header()
        tooltip:AddDoubleLine(label, GetMoneyString(price, true), 0.75, 0.75, 0.75, 1, 1, 1)
    end
end

function A:HookTooltips()
    ns.Theme:RegisterItemTooltip(function(tooltip, data, header) self:TooltipLine(tooltip, data, header) end)
end
