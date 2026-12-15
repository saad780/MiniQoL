local _, ns = ...
local A, AH = ns.Auctions, C_AuctionHouse

local DAY = 86400
local KEEP_DAYS = 30
local KEEP_POSTS = 20
local KEEP_RECENT = 20
local SALES_MIN_GAP = 10 * 60
local SALES_MAX_GAP = 28 * 60
local SALES_KEEP = 7 * DAY
local SNAPSHOT_KEEP = 6 * 60 * 60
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
    local id, start = link:match("item:(%-?%d+)()")
    if not id then return end
    -- Replicate listings can number in the hundreds of thousands. Avoid a
    -- table and a separate string for every field of every link.
    local suffix = tonumber(link:match("^:[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:(%-?%d+)", start))
    if suffix and suffix ~= 0 then return id .. ":" .. suffix end
    return id
end

local function readable(value)
    return not (issecretvalue and issecretvalue(value)) and value ~= nil
end

local function refreshItemTooltips()
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tip = _G[name]
        if tip and not tip:IsForbidden() and tip:IsShown() and tip.IsTooltipType and tip.RefreshDataNextUpdate
            and tip:IsTooltipType(Enum.TooltipDataType.Item) then
            tip:RefreshDataNextUpdate()
        end
    end
end

---------------------------------------------------------------------------
-- Price database
---------------------------------------------------------------------------
-- Forever can give an empty realm name and realm ID 0. Its auction houses
-- are shared across servers with the same region, game rules and faction.
local function regionName()
    local region = GetCurrentRegion and GetCurrentRegion()
    if region == 1 then return "us" end
    if region == 3 then return "eu" end
    if region and region ~= 0 then return end
    local portal = GetCVar and (GetCVar("portal") or ""):lower()
    if portal == "us" or portal == "eu" then return portal end
end

local function clientRules()
    local active, rule = C_GameRules and C_GameRules.IsGameRuleActive, Enum and Enum.GameRule
    if not (active and rule and rule.PvPRuleset and rule.RPRuleset and rule.HardcoreRuleset) then return end
    if active(rule.HardcoreRuleset) then return "hardcore" end
    local pvp, rp = active(rule.PvPRuleset), active(rule.RPRuleset)
    if pvp == nil or rp == nil then return end
    return rp and (pvp and "rppvp" or "rp") or (pvp and "pvp" or "normal")
end

local function namedRules()
    local realm = GetRealmName and GetRealmName()
    if not realm or realm == "" or realm:match("^%d+$") then return end
    realm = realm:lower()
    local pvp = realm:find("pvp", 1, true) or realm:match("%f[%a]jcj%f[%A]") or realm:match("%f[%a]jxj%f[%A]")
    local rp = realm:match("%f[%a]rp%f[%A]") or realm:match("%f[%a]jdr%f[%A]")
        or realm:match("%f[%a]gdr%f[%A]") or realm:match("%f[%a]rol%f[%A]") or realm:find("rppvp", 1, true)
    return realm:find("hardcore", 1, true) and "hardcore"
        or (pvp and rp and "rppvp") or (pvp and "pvp") or (rp and "rp") or "normal"
end

function A:MarketKey()
    local faction = UnitFactionGroup("player")
    if faction ~= "Alliance" and faction ~= "Horde" then return end
    if self.marketFaction == faction and self.marketKey then return self.marketKey, self.marketRules end
    if not C_GameRules and not ns.AuctionSnapshot then return end
    local region = regionName()
    local rules = clientRules()
    local group = rules or namedRules()
    if region and group then return region .. "/" .. group .. "/" .. faction:lower(), rules end
end

function A:SelectMarket()
    self.marketKey = nil
    local key, rules = self:MarketKey()
    if not rules then return end
    self.marketKey, self.marketRules, self.marketFaction = key, rules, UnitFactionGroup("player")
end

function A:Realm()
    local key, rules = self:MarketKey()
    if rules then return key end
    -- Keep existing per-realm records on clients without game rules.
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then
        realm = ns.Characters and ns.Characters.Realm() or GetRealmName()
    end
    return (realm or "?") .. "-" .. (UnitFactionGroup("player") or "")
end

local function bucket(name, realm)
    local all = ns.db[name]
    if type(all) ~= "table" then all = {}; ns.db[name] = all end
    local here = all[realm]
    if type(here) ~= "table" then here = {}; all[realm] = here end
    return here
end

function A:MarketSnapshot()
    local key = self:MarketKey()
    local snapshot = key and ns.AuctionSnapshot and ns.AuctionSnapshot[key]
    if not snapshot then return nil, key end
    local age = GetServerTime() - snapshot.time
    if age >= -60 and age < SNAPSHOT_KEEP then return snapshot, key, age end
    return nil, key, age
end

-- The companion packs rows into small pages of numeric text. Decode a page
-- once, only for the character's own market and items actually inspected.
-- Older companion files already contain an items table.
local function marketRow(snapshot, itemID)
    if not snapshot or not itemID then return end
    if snapshot.pages then
        local page = math.floor(itemID / 128)
        local data = snapshot.pages[page]
        if data then
            snapshot.items = snapshot.items or {}
            for id, price, sold, sure, stock, hours, average, last in
                data:gmatch("(%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+);") do
                snapshot.items[tonumber(id)] = { tonumber(price), tonumber(sold), tonumber(sure),
                    tonumber(stock), tonumber(hours), tonumber(average), tonumber(last) }
            end
            snapshot.pages[page] = nil
        end
    end
    return snapshot.items and snapshot.items[itemID]
end

function A:PriceDB() return bucket("auctionPrices", self:Realm()) end

function A:Today() return math.floor(GetServerTime() / DAY) end

function A:RecordPrice(id, price, day, db, seen)
    if not id or type(price) ~= "number" or price <= 0 then return end
    if not seen then
        seen = GetServerTime()
        if day and day < math.floor(seen / DAY) then seen = day * DAY end
    end
    day = day or math.floor(seen / DAY)
    db = db or self:PriceDB()
    local entry = db[id]
    if not entry then entry = { h = {} }; db[id] = entry end
    if not entry.d or (entry.t and seen > entry.t) or (day >= entry.d and (not entry.t or seen == entry.t)) then
        entry.p, entry.d, entry.t = price, day, seen
    end
    local low = entry.h[day]
    if not low or price < low then entry.h[day] = price end
    if low then return end
    -- A new day: let the oldest go.
    for old in pairs(entry.h) do
        if old <= day - KEEP_DAYS then entry.h[old] = nil end
    end
end

local function priceOf(self, id, snapshot)
    local realm = self:Realm()
    local entry = id and bucket("auctionPrices", realm)[id]
    local row = marketRow(snapshot, tonumber(id))
    local scanned = bucket("auctionScans", "time")[realm] or 0
    local seen = entry and (entry.t or entry.d * DAY) or 0
    if entry and not entry.t and entry.d == math.floor(scanned / DAY) then seen = scanned end
    if row and row[1] > 0 and snapshot.time > math.max(seen, scanned) then
        return row[1], math.floor(snapshot.time / DAY), snapshot.time
    end
    if entry and seen >= scanned then return entry.p, entry.d end
end

function A:PriceOf(id)
    return priceOf(self, id, self:MarketSnapshot())
end

-- Newest first: { day, price }.
function A:History(id)
    local entry, list = id and self:PriceDB()[id], {}
    for day, price in pairs(entry and entry.h or {}) do list[#list + 1] = { day = day, price = price } end
    table.sort(list, function(a, b) return a.day > b.day end)
    return list
end

function A:RecordBrowse(rows)
    local now, db = GetServerTime(), self:PriceDB()
    local day = math.floor(now / DAY)
    for _, row in ipairs(rows) do self:RecordPrice(row.id, row.price, day, db, now) end
end

function A:RecordListings(id, listings, full)
    local cheapest
    for _, row in ipairs(listings) do
        if row.price and row.price > 0 and (not cheapest or row.price < cheapest) then cheapest = row.price end
    end
    if cheapest then
        self:RecordPrice(id, cheapest)
    elseif full and id then
        -- A complete, unfiltered search with no buyout supersedes an older
        -- quote. Retain the historical lows and timestamp the observation.
        local db, now = self:PriceDB(), GetServerTime()
        local entry = db[id] or { h = {} }
        entry.p, entry.d, entry.t = nil, math.floor(now / DAY), now
        db[id] = entry
    end
end

function A:DayText(day)
    local ago = self:Today() - day
    if ago <= 0 then return "Today" elseif ago == 1 then return "Yesterday" end
    return date and date("%d %b", day * DAY + DAY / 2) or ("Day " .. day)
end

---------------------------------------------------------------------------
-- Full scan
---------------------------------------------------------------------------
-- The whole auction house in one reply, allowed every 15 minutes. Read at
-- most a thousand auctions or roughly two milliseconds per frame.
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

local function salesSupported()
    return AH.GetReplicateItemTimeLeft and AH.GetTimeLeftBandInfo
end

local function salesDB(self)
    return bucket("auctionSales", self:Realm())
end

local function addStock(stock, itemID, price, quantity)
    local prices = stock[itemID]
    if not prices then prices = {}; stock[itemID] = prices end
    prices[price] = (prices[price] or 0) + quantity
end

local function observeStock(scan, index, itemID, price, quantity)
    -- Only a usable pair needs the entire price ladder, and only for
    -- items which had non-expiring stock in the earlier observation.
    scan.hasStock = true
    if scan.before and scan.before[itemID] then addStock(scan.stock, itemID, price, quantity) end
    local band = AH.GetReplicateItemTimeLeft(index)
    if not readable(band) or type(band) ~= "number" or band < 0 or band > 3 then return end
    local minimum = scan.minimums[band]
    if not minimum then
        minimum = AH.GetTimeLeftBandInfo(band) or 0
        scan.minimums[band] = minimum
    end
    if minimum > SALES_MAX_GAP then addStock(scan.eligible, itemID, price, quantity) end
end

local function recordSales(self, scan)
    local db = salesDB(self)
    db.attempted = true
    if not scan.hasStock then return end
    if scan.before then
        db.estimates = db.estimates or {}
        for itemID, before in pairs(scan.before) do
            local after = scan.stock[itemID]
            local lowest, listed = nil, 0
            if after then
                for price, quantity in pairs(after) do
                    lowest = lowest and math.min(lowest, price) or price
                    listed = listed + quantity
                end
            end
            local moved, survivingTier = 0, false
            for price, quantity in pairs(before) do
                if after and after[price] then survivingTier = true end
                -- Count losses before expiry and discount removals above the cheapest remaining tier.
                if not lowest or price <= lowest then
                    moved = moved + math.max(0, quantity - (after and after[price] or 0))
                end
            end
            -- If every price changed, the remaining stock could just have
            -- been relisted. Only the missing units are evidence of sales.
            if not survivingTier then moved = math.max(0, moved - listed) end
            local old = db.estimates[itemID]
            local weight = old and math.max(0, 1 - (scan.time - old.time) / SALES_KEEP) or 0
            db.estimates[itemID] = { time = scan.time, listed = listed, elapsed = scan.elapsed, moved = moved,
                units = moved + (old and old.units or 0) * weight,
                seconds = scan.elapsed + (old and old.seconds or 0) * weight }
        end
        for itemID, estimate in pairs(db.estimates) do
            if scan.time - estimate.time >= SALES_KEEP then db.estimates[itemID] = nil end
        end
    end
    db.snapshot = { time = scan.time, eligible = scan.eligible, followUp = not scan.before and next(scan.eligible) ~= nil }
end

local function needsSalesScan(self, wait)
    if not salesSupported() then return false end
    local db = salesDB(self)
    local sample = db.snapshot
    return not db.attempted or (sample and sample.followUp and GetServerTime() + wait < sample.time + SALES_MAX_GAP)
end

function A:ScheduleAutoScan()
    if self.scanTimer then self.scanTimer:Cancel(); self.scanTimer = nil end
    if not self.atAuctionHouse or self.scan then return end
    local last, wait = self:LastScan(), self:ScanWait()
    if last then
        if not needsSalesScan(self, wait) then
            wait = math.max(wait, last + DAY + 1 - GetServerTime())
        elseif wait > 0 then
            -- Server timestamps are rounded to seconds. Send automatic follow-ups just after the boundary.
            wait = wait + 1
        end
    end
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
        if scan.timeout then scan.timeout:Cancel(); scan.timeout = nil end
        scan.total, scan.index, scan.mins, scan.time = AH.GetNumReplicateItems(), 0, {}, GetServerTime()
        scan.missing = 0
        if salesSupported() then
            scan.sales = { time = scan.time, stock = {}, eligible = {}, minimums = {} }
            local previous = salesDB(self).snapshot
            local elapsed = previous and scan.time - previous.time
            if elapsed and elapsed >= SALES_MIN_GAP and elapsed <= SALES_MAX_GAP and next(previous.eligible) then
                scan.sales.before, scan.sales.elapsed = previous.eligible, elapsed
            end
        end
        self:ScanBatch()
    end
end

function A:ScanBatch()
    local scan = self.scan
    if not scan then return end
    local stop = math.min(scan.index + 1000, scan.total)
    local deadline = debugprofilestop and debugprofilestop() + 2
    for i = scan.index, stop - 1 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = AH.GetReplicateItemInfo(i)
        if not readable(itemID) or itemID <= 0 or not readable(count) or count <= 0 or not readable(buyout) then
            scan.missing = scan.missing + 1
        elseif buyout > 0 then
            local link = AH.GetReplicateItemLink(i)
            local id = readable(link) and self:LinkKey(link) or tostring(itemID)
            local unit = math.ceil(buyout / count)
            if not scan.mins[id] or unit < scan.mins[id] then scan.mins[id] = unit end
            if scan.sales then observeStock(scan.sales, i, itemID, unit, count) end
        end
        if deadline and i % 64 == 63 and debugprofilestop() >= deadline then stop = i + 1; break end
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
    if scan.timeout then scan.timeout:Cancel(); scan.timeout = nil end
    self.listener:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    local items = 0
    if complete then
        local day, db = math.floor(scan.time / DAY), self:PriceDB()
        for id, price in pairs(scan.mins) do
            self:RecordPrice(id, price, day, db, scan.time)
            items = items + 1
        end
        -- An unreadable listing cannot prove that another item disappeared.
        -- Keep the prices actually seen, but don't infer sales or invalidate
        -- other prices until a fully readable scan arrives.
        if scan.missing == 0 then
            bucket("auctionScans", "time")[self:Realm()] = scan.time
            if scan.sales then recordSales(self, scan.sales) end
        end
        if self:Pricing().tooltip then refreshItemTooltips() end
    end
    self:ScanFinished(scan, complete, items)
    scan.mins, scan.sales = nil, nil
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
    scan.timeout = C_Timer.NewTimer(90, function()
        if self.scan == scan and not scan.total then self:FinishScan(false) end
    end)
    AH.ReplicateItems()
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
local bagCounts

local function carriedCount(id)
    if not bagCounts then
        bagCounts = {}
        for bag = BACKPACK_CONTAINER, Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and readable(info.stackCount) then
                    local link = info.hyperlink
                    if not readable(link) and C_Container.GetContainerItemLink then
                        link = C_Container.GetContainerItemLink(bag, slot)
                    end
                    local key = readable(link) and A:LinkKey(link)
                    if not key and readable(info.itemID) then key = tostring(info.itemID) end
                    if key then bagCounts[key] = (bagCounts[key] or 0) + info.stackCount end
                end
            end
        end
    end
    return math.max(1, bagCounts[id] or 0)
end

local function addValue(tooltip, label, unitPrice, count, shift)
    if count > 1 then label = ("%s ×%d"):format(label, count) end
    local value = GetMoneyString(unitPrice * count, true)
    if shift then value = ("%s (%s each)"):format(value, GetMoneyString(unitPrice, true)) end
    tooltip:AddDoubleLine(label, value, 0.75, 0.75, 0.75, 1, 1, 1)
end

local function paceFor(sold, stock, seconds)
    if sold <= 0 or stock <= 0 then return end
    local days = stock * seconds / (sold * DAY)
    if days < 1 then return "fast" end
    if days <= 3 then return "steady" end
    if days <= 14 then return "slow" end
    return "very slow"
end

local function pairVolume(estimate)
    return ("~%s in %dm"):format(BreakUpLargeNumbers(estimate.moved), math.floor(estimate.elapsed / 60 + 0.5))
end

-- A short pair of local scans and an overlapping market day are separate
-- observations. Never add them together or count confirmed units twice.
local function salesEstimate(self, itemID, knownPrice, snapshot)
    if not itemID then return end
    local db = salesSupported() and salesDB(self)
    local estimate = db and db.estimates and db.estimates[itemID]
    local now = GetServerTime()
    local freshLocal = estimate and estimate.seconds > 0 and now >= estimate.time and now - estimate.time < SALES_KEEP
    local row = marketRow(snapshot, itemID)
    local measured = row and row[2] >= 0 and row[5] > 0
    if measured and (not freshLocal or snapshot.time > estimate.time) then
        local sold, stock, hours = row[2], row[4], row[5]
        local pace = stock > 0 and hours >= 18 and paceFor(sold, stock, hours * 3600) or nil
        local volume = BreakUpLargeNumbers(sold) .. " estimated"
        if row[3] > 0 then volume = volume .. (" (%s confirmed)"):format(BreakUpLargeNumbers(row[3])) end
        return volume, row, nil, pace
    end
    if not db then return end
    local sample = db.snapshot
    if not freshLocal then
        if not knownPrice and not self:PriceDB()[tostring(itemID)] then return end
        if not sample then return "Needs two full scans" end
        if sample.followUp then
            if GetServerTime() < sample.time + SALES_MAX_GAP then return "Waiting for another full scan" end
            return "Needs two recent full scans"
        end
        return "No recent estimate"
    end
    if estimate.units == 0 then return "None seen in scans", measured and row or nil, estimate end
    -- One cancelled listing during a 15-minute sample could otherwise
    -- appear as 96 sales/day. Keep the measurement, omit the projection.
    if (estimate.seconds < 3600 and estimate.units < 3) or estimate.listed == 0 then
        return "Limited scan data", measured and row or nil, estimate
    end
    local rate = estimate.units * DAY / estimate.seconds
    local volume = rate < 1 and "<1/day" or ("~%s/day"):format(BreakUpLargeNumbers(math.floor(rate + 0.5)))
    local pace = paceFor(estimate.units, estimate.listed, estimate.seconds)
    return volume .. " · " .. pace, measured and row or nil, estimate, pace
end

function A:SellPace(item)
    local itemID = item.id and tonumber(item.id:match("^%d+"))
    local rate, row, estimate, pace = salesEstimate(self, itemID, nil, self:MarketSnapshot())
    local suffix = item.id and item.id:find(":", 1, true) and " (all variants)" or ""
    if estimate then
        if pace then return "Scans suggest " .. pace .. " sales" .. suffix end
        local sample = estimate.elapsed and ("Scan pair " .. pairVolume(estimate)) or rate
        if row then sample = sample .. (" · Market ~%s/24h"):format(BreakUpLargeNumbers(row[2])) end
        return sample .. suffix
    end
    if row then
        return ("~%s sold · %dh observed"):format(BreakUpLargeNumbers(row[2]), row[5])
            .. (pace and " · " .. pace or "") .. suffix
    end
end

local function ageText(seconds)
    if seconds < 3600 then return math.floor(math.max(0, seconds) / 60) .. "m ago" end
    if seconds < DAY then return math.floor(seconds / 3600) .. "h ago" end
    return math.floor(seconds / DAY) .. "d ago"
end

function A:SyncStatus()
    local snapshot, key, age = self:MarketSnapshot()
    if not key then return "Auction Sync is waiting for a supported market." end
    if not snapshot then
        if age and age < 0 then return "Auction Sync has a future timestamp. Check the system clock." end
        if age then return ("Auction Sync · %s · %s, expired. Use /reload after sync."):format(key, ageText(age)) end
        return ("Auction Sync · No snapshot loaded for %s."):format(key)
    end
    local count = snapshot.count and (" · %s items"):format(BreakUpLargeNumbers(snapshot.count)) or ""
    return ("Auction Sync · %s%s · %s. Use /reload to load updates."):format(key, count, ageText(age))
end

function A:TooltipLine(tooltip, data, header)
    if not self:Pricing().tooltip then return end
    local link = data and data.hyperlink
    if not readable(link) and tooltip.GetItem then link = select(2, tooltip:GetItem()) end
    local guid = data and data.guid
    if not readable(link) and readable(guid) and C_Item.GetItemLinkByGUID then link = C_Item.GetItemLinkByGUID(guid) end
    if not readable(link) then link = nil end
    local itemID = data and data.id
    local id = self:LinkKey(link) or (readable(itemID) and tostring(itemID))
    if not id then return end
    itemID = tonumber(id:match("^%d+"))
    local snapshot = self:MarketSnapshot()
    local price, day, priceSnapshot = priceOf(self, id, snapshot)
    local vendor = itemID and select(11, C_Item.GetItemInfo(link or itemID))
    local hasVendor = readable(vendor) and type(vendor) == "number" and vendor > 0
    local rate, row, estimate, pace = salesEstimate(self, itemID, price, snapshot)
    local history = row or marketRow(snapshot, itemID)
    local last = history and history[7]
    local showLast = last and last > 0 and last <= snapshot.time and (history[2] <= 0 or snapshot.time - last >= 3600)
    local baseline = history and history[6]
    local hasAverage = baseline and (baseline >= 0 or baseline == -2)
    if not (hasVendor or price or rate or showLast or hasAverage) then return end
    header()

    local count = (hasVendor or price) and carriedCount(id)
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    if hasVendor then addValue(tooltip, "Vendor", vendor, count, shift) end
    if price then
        local ago = self:Today() - day
        local label = priceSnapshot and "Auction (snapshot)" or ago <= 0 and "Auction" or ("Auction (%dd ago)"):format(ago)
        addValue(tooltip, label, price, count, shift)
    end
    if rate then
        local label = id:find(":", 1, true) and "Est. AH sales (all variants)" or "Est. AH sales"
        if row and not estimate then
            label = id:find(":", 1, true) and "Est. AH sales (24h, all variants)" or "Est. AH sales (24h)"
        end
        tooltip:AddDoubleLine(label, rate, 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if estimate and estimate.elapsed then
        local sample = pairVolume(estimate) .. " · " .. ageText(GetServerTime() - estimate.time)
        tooltip:AddDoubleLine("Last scan pair", sample, 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if row and estimate then
        tooltip:AddDoubleLine("Market estimate (24h)", BreakUpLargeNumbers(row[2]), 0.75, 0.75, 0.75, 1, 1, 1)
    elseif row and row[4] > 0 then
        local turnover = math.floor(row[2] * 100 / row[4] + 0.5)
        local text = turnover == 0 and row[2] > 0 and "<1%" or ("~%s%%"):format(BreakUpLargeNumbers(turnover))
        tooltip:AddDoubleLine("Stock turnover", text .. (pace and " · " .. pace or ""), 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if showLast then
        tooltip:AddDoubleLine("Last estimated sale", ageText(GetServerTime() - last), 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if hasAverage then
        local average = baseline == -2 and "<1/day" or ("~%s/day"):format(BreakUpLargeNumbers(baseline))
        tooltip:AddDoubleLine("Recent sales average", average, 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if priceSnapshot or row or showLast or hasAverage then
        local age = ageText(GetServerTime() - snapshot.time)
        if row and row[5] < 24 then age = ("%d/24h observed · %s"):format(row[5], age) end
        tooltip:AddDoubleLine("auctionhouse.tk.gg", age, 0.55, 0.55, 0.55, 0.8, 0.8, 0.8)
    end
end

function A:HookTooltips()
    ns.Theme:RegisterItemTooltip(function(tooltip, data, header)
        if tooltip == GameTooltip and self:AuctionMarks() and readable(data) and readable(data.guid)
            and C_Item.GetItemLocation then
            local loc = C_Item.GetItemLocation(data.guid)
            if loc and loc:IsBagAndSlot() then
                local key = self:MarkableBagItem(loc:GetBagAndSlot())
                if key and self:IsAuctionMarked(key) then
                    header()
                    tooltip:AddLine("Marked for auction", 0.4, 0.8, 1)
                end
            end
        end
        self:TooltipLine(tooltip, data, header)
    end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("MODIFIER_STATE_CHANGED")
    events:SetScript("OnEvent", function(_, event, key)
        if event == "PLAYER_ENTERING_WORLD" then self:SelectMarket() end
        if event ~= "MODIFIER_STATE_CHANGED" then
            bagCounts = nil
        elseif key ~= "LSHIFT" and key ~= "RSHIFT" then
            return
        end
        if self:Pricing().tooltip then refreshItemTooltips() end
    end)
end
