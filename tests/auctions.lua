local root, dumpPath, vendorDisabled = ...
strmatch = string.match
local noop = function() end

---------------------------------------------------------------------------
-- A small widget model: anchors, sizes, text, scripts and visibility, enough
-- to drive the tabs and to lay them out for a preview.
---------------------------------------------------------------------------
local Widget, all = {}, {}
local function widget(kind, parent, template)
    local w = setmetatable({ kind = kind, template = template, parent = parent, scripts = {}, hooks = {},
        registered = {}, shown = true, enabled = true, points = {}, children = {} }, { __index = function(_, key)
            local method = Widget[key]
            if method ~= nil then return method end
            if type(key) == "string" and key:match("^[A-Z]") then return noop end
        end })
    if parent then table.insert(parent.children, w) end
    all[#all + 1] = w
    return w
end
function Widget:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if a == nil or type(a) == "number" then rel, relPoint, x, y = self.parent, point, a or 0, b or 0
    else rel, relPoint, x, y = a, b or point, c or 0, d or 0 end
    self.points[point] = { rel = rel, relPoint = relPoint, x = x, y = y }
end
function Widget:SetAllPoints(rel)
    rel = rel or self.parent
    self.points = { TOPLEFT = { rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
        BOTTOMRIGHT = { rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function Widget:ClearAllPoints() self.points = {} end
function Widget:SetSize(w, h) self.w, self.h = w, h end
function Widget:SetWidth(w) self.w = w end
function Widget:SetHeight(h) self.h = h end
function Widget:GetWidth() return self.w or 0 end
function Widget:SetID(id) self.id = id end
function Widget:GetID() return self.id end
function Widget:GetHeight() return self.h or 0 end
function Widget:Fire(key, ...)
    if not self.enabled and not self.motionWhileDisabled and (key == "OnEnter" or key == "OnLeave") then return end
    local f = self.scripts[key]
    if f then f(self, ...) end
    for _, h in ipairs(self.hooks[key] or {}) do h(self, ...) end
end
function Widget:SetScript(key, f) self.scripts[key] = f end
function Widget:GetScript(key) return self.scripts[key] end
function Widget:HookScript(key, f) self.hooks[key] = self.hooks[key] or {}; table.insert(self.hooks[key], f) end
function Widget:SetText(v)
    self.text = v ~= nil and tostring(v) or ""
    if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end
end
function Widget:GetText() return self.text or "" end
function Widget:GetNumber() return tonumber(self.text) or 0 end
function Widget:GetStringWidth() return #(self.text or "") * 6 end
function Widget:Click(button)
    if self.kind == "CheckButton" then self.checked = not self.checked end
    self:Fire("OnClick", button or "LeftButton")
end
function Widget:SetShown(v)
    v = not not v
    if self.shown == v then return end
    self.shown = v
    self:Fire(v and "OnShow" or "OnHide")
end
function Widget:Show() self:SetShown(true) end
function Widget:Hide() self:SetShown(false) end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
    local w = self
    while w do if not w.shown then return false end; w = w.parent end
    return true
end
function Widget:SetEnabled(v) assert(type(v) == "boolean", "SetEnabled needs a boolean"); self.enabled = v end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:IsEnabled() return self.enabled end
function Widget:SetMotionScriptsWhileDisabled(v) self.motionWhileDisabled = v end
function Widget:SetChecked(v) self.checked = not not v end
function Widget:GetChecked() return self.checked end
function Widget:CreateTexture(_, layer) local w = widget("Texture", self); w.layer = layer; return w end
function Widget:CreateFontString(_, layer, font) local w = widget("FontString", self); w.font, w.layer = font, layer; return w end
function Widget:SetFrameStrata(strata) self.strata = strata end
function Widget:SetAtlas(a) self.atlas = a end
function Widget:SetTexture(t) self.file = t end
function Widget:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Widget:SetTextColor(r, g, b) self.textColor = { r, g, b } end
function Widget:SetVertexColor(r, g, b) self.vertex = { r, g, b } end
function Widget:SetFontObject(f) self.font = f end
function Widget:SetJustifyH(j) self.justify = j end
function Widget:GetFontString()
    if not self.fontString then self.fontString = widget("FontString", self); self.fontString.font = "GameFontHighlightSmall" end
    self.fontString.text = self.text
    return self.fontString
end
function Widget:SetID(i) self.id = i end
function Widget:GetID() return self.id or 0 end
function Widget:GetFrameLevel() return 4 end
function Widget:RegisterEvent(e) self.registered[e] = true end
function Widget:UnregisterEvent(e) self.registered[e] = nil end
function Widget:UnregisterAllEvents() self.registered = {} end
function Widget:IsMouseOver() return false end
function Widget:GetParent() return self.parent end
function Widget:IsObjectType(t) return t == self.kind or t == "Frame" end
function Widget:SetFocus() self.focused = true end
function Widget:ClearFocus() self.focused = false end
function Widget:SetDataProvider(provider)
    self.rowFrames = self.rowFrames or {}
    local extent = self.view and self.view.extent or 20
    for i, data in ipairs(provider.list) do
        local row = self.rowFrames[i]
        if not row then row = widget("Button", self); self.rowFrames[i] = row end
        row.shown = true
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(i - 1) * extent)
        row:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -(i - 1) * extent)
        row:SetHeight(extent)
        self.view.init(row, data)
    end
    for i = #provider.list + 1, #self.rowFrames do self.rowFrames[i].shown = false end
end

local templates = {
    SearchBoxTemplate = function(w) w.Instructions = widget("FontString", w); w.Instructions.font = "GameFontDisableSmall" end,
}
function CreateFrame(kind, _, parent, template)
    local w = widget(kind, parent, template)
    if template and templates[template] then templates[template](w) end
    return w
end
function Mixin(obj, ...)
    for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do obj[k] = v end end
    return obj
end
function hooksecurefunc(obj, name, hook)
    local orig = obj[name]
    obj[name] = function(...) orig(...); hook(...) end
end
function PanelTemplates_TabResize(tab, padding) tab.w, tab.h = #(tab.text or "") * 7 + (padding or 10) * 2, 28 end
function PanelTemplates_SelectTab(tab) tab.selected = true end
function PanelTemplates_DeselectTab(tab) tab.selected = false end
function PanelTemplates_SetNumTabs(frame, n) frame.numTabs = n end
function PanelTemplates_SetTab(frame, id) for i, tab in ipairs(frame.Tabs) do tab.selected = i == id end end
NineSliceUtil = { ApplyLayoutByName = function(frame, layout) frame.layout = layout end }
function CreateScrollBoxListLinearView()
    return { SetElementExtent = function(v, e) v.extent = e end,
        SetElementInitializer = function(v, _, init) v.init = init end }
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) box.view = view end }
function CreateDataProvider(list) return { list = list } end
FrameUtil = {
    RegisterFrameForEvents = function(f, events) for _, e in ipairs(events) do f:RegisterEvent(e) end end,
    UnregisterFrameForEvents = function(f) f:UnregisterAllEvents() end,
}
local timers = {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
function C_Timer.NewTimer(delay, fn)
    local timer = { delay = delay, Cancel = function(self) self.cancelled = true end }
    C_Timer.After(delay, function() if not timer.cancelled then fn() end end)
    return timer
end
local function runTimers() local list = timers; timers = {}; for _, f in ipairs(list) do f() end end
local tooltipCalls = {}
GameTooltip = widget("GameTooltip")
function GameTooltip:SetOwner(frame) self.owner = frame end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsOwned(frame) return self.owner == frame end
function GameTooltip:ClearLines() self.lines = nil end
function GameTooltip:SetBagItem(bagID, slot)
    local info = assert(C_Container.GetContainerItemInfo(bagID, slot))
    self.bag, self.slot, self.lines = bagID, slot, nil
    for _, callback in ipairs(tooltipCalls) do callback(self, { id = info.key.itemID, hyperlink = info.hyperlink, guid = info.guid }) end
    self:Show()
end
function GameTooltip:SetHyperlink(link) self.link = link end
function GameTooltip:SetItemKey(id, level, suffix) self.itemKey = { id, level, suffix } end
function GameTooltip:AddDoubleLine(left, right) self.lines = self.lines or {}; table.insert(self.lines, { left, right }) end
function GameTooltip:AddLine(text) self:AddDoubleLine(text) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end; return t end
function GetMoneyString(v) local n = math.floor(v); return ("%dg %ds %dc"):format(math.floor(n / 10000), math.floor(n / 100) % 100, n % 100) end
function BreakUpLargeNumbers(n) return tostring(n) end
function SecondsToTime(s) return math.floor(s / 60) .. " Min" end
local now = 20000 * 86400 + 3600
date = os.date
function GetServerTime() return now end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Horde" end
function UnitLevel() return 30 end
function UnitGUID() return "my-character" end
function GetCVar() return nil end
local function classInfo(id) return ({ [7] = "Trade Goods", [2] = "Weapons" })[id] or "Miscellaneous" end
ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.12, g = 1, b = 0 } }
AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE = "2 Hours", "8 Hours", "24 Hours"
BACKPACK_CONTAINER = 0
Enum = { AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Buyout = 4 },
    AuctionHouseFilter = { UsableOnly = 2, ExactMatch = 5, RareQuality = 9 }, BagIndex = { ReagentBag = 5 },
    ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }, PlayerInteractionType = { Auctioneer = 5 },
    TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, f) tooltipCalls[#tooltipCalls + 1] = f end }

local cash = 90000
function GetMoney() return cash end
AuctionHouseUtil = { SanitizeAuctionHousePrice = math.ceil, GetErrorText = tostring }
local function key(id, suffix) return { itemID = id, itemLevel = 0, itemSuffix = suffix or 0, battlePetSpeciesID = 0 } end
local herb, sword, ore = key(1), key(2, 37), key(3)
local vendorValue = 15
local herbRows = { { unitPrice = 12, quantity = 5, numOwnerItems = 2, containsOwnerItem = true }, { unitPrice = 20, quantity = 6 } }
local swordRows = { { auctionID = 70, buyoutAmount = 1000, quantity = 1, containsAccountItem = true },
    { auctionID = 71, buyoutAmount = 1280, quantity = 2 }, { auctionID = 72, minBid = 800, quantity = 1 } }
local oreRows = {}
local bag = {
    { itemName = "Herb", stackCount = 4, key = herb, guid = "H1", iconFileID = 11, hyperlink = "|Hitem:1|h[Herb]|h" },
    { itemName = "Sword", stackCount = 1, key = sword, guid = "S", iconFileID = 22, quality = 2 },
    { itemName = "Herb", stackCount = 6, key = herb, guid = "H2", iconFileID = 11 },
    { itemName = "Ore", stackCount = 20, key = ore, guid = "O", iconFileID = 33 },
}
local modified, vendorMarks = false, {}
local altDown, controlDown = false, false
local mouseFocus, combat
function IsAltKeyDown() return altDown end
function IsControlKeyDown() return controlDown end
function IsShiftKeyDown() return false end
function GetMouseFoci() return { mouseFocus } end
function InCombatLockdown() return combat end
function GetCursorInfo() end
function SpellIsTargeting() return false end
local auctionBadge, baganatorRefreshes = nil, 0
Baganator = { API = {
    RegisterCornerWidget = function(_, id, update, create) auctionBadge = { id = id, update = update, create = create } end,
    RequestItemButtonsRefresh = function() baganatorRefreshes = baganatorRefreshes + 1 end,
} }
local peddler = {
    isMarkClick = function(button) return modified and button == "RightButton" end,
    isBagItemMarked = function(_, slot) return vendorMarks[bag[slot].key] end,
    toggleBagMark = function(_, slot)
        local key = bag[slot].key
        vendorMarks[key] = not vendorMarks[key]
    end,
}
MiniQoLRuntime = { namespaces = { Peddler = not vendorDisabled and peddler or nil } }
local classes = { [1] = 7, [2] = 2, [3] = 7 }
local requestedItems = {}
ItemLocation = { CreateFromBagAndSlot = function(_, b, s)
    return { bag = b, slot = s, IsBagAndSlot = function() return true end, GetBagAndSlot = function() return b, s end }
end }
C_Item = {
    GetItemInfo = function() if vendorValue then return "Cached", nil, nil, nil, nil, nil, nil, nil, nil, nil, vendorValue end end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, classes[id] end,
    GetItemClassInfo = function(id) return classInfo(id) end,
    GetItemName = function(loc) return bag[loc.slot].itemName end,
    RequestLoadItemDataByID = function(id) requestedItems[id] = true end,
    DoesItemExist = function(loc) return bag[loc.slot] ~= nil end,
    GetItemGUID = function(loc) return bag[loc.slot] and bag[loc.slot].guid end,
    GetItemLocation = function(guid)
        for slot, item in pairs(bag) do
            if item.guid == guid then return ItemLocation:CreateFromBagAndSlot(0, slot) end
        end
    end,
}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 4 or 0 end,
    GetContainerItemInfo = function(_, s) return bag[s] end,
}
local ready, cached, full, copper = true, true, true, true
local calls = {}
local results = { { itemKey = herb, minPrice = 12, totalQuantity = 11 }, { itemKey = sword, minPrice = 800, totalQuantity = 4 } }
local function record(name) return function(...) calls[#calls + 1] = { name, ... } end end
local favorite = false
local slotFilters = { { classID = 4, subClassID = 1, inventoryType = 5 } }
AuctionCategories = { { name = "Armor", HasFlag = noop, subCategories = { { name = "Cloth", HasFlag = noop,
    subCategories = { { name = "Chest", filters = slotFilters, implicitFilter = 2, HasFlag = noop } } } } } }
function GetAHFilterName(id) return ({ [2] = "Usable only", [9] = "Rare" })[id] end
function GetAHFilterCategoryName() return "Item filters" end
local owned = {}
local replicate = {}
local names = { [1] = "Herb", [2] = "Sword", [3] = "Ore" }
local function countOf(id)
    local n = 0
    for _, item in pairs(bag) do if item.key.itemID == id then n = n + item.stackCount end end
    return n
end
C_AuctionHouse = {
    HasFavorites = function() return favorite end, IsFavoriteItem = function() return favorite end,
    FavoritesAreAvailable = function() return true end, HasMaxFavorites = function() return false end,
    SetFavoriteItem = function(_, value) favorite = value end, SearchForFavorites = record("favorites"),
    GetFilterGroups = function() return { { category = 1, filters = { 2, 9 } } } end,
    GetItemKeyInfo = function(k)
        if cached then return { itemName = names[k.itemID], isCommodity = k.itemID ~= 2, iconFileID = k.itemID * 11,
            quality = k.itemID == 2 and 2 or 1 } end
    end,
    GetItemKeyRequiredLevel = function() return 0 end,
    IsThrottledMessageSystemReady = function() return ready end,
    GetBrowseResults = function() return results end, HasFullBrowseResults = function() return full end,
    SendBrowseQuery = record("browse"), RequestMoreBrowseResults = record("more browse"),
    SendSearchQuery = record("search"), RequestMoreCommoditySearchResults = record("more commodity"),
    RequestMoreItemSearchResults = record("more items"),
    HasFullItemSearchResults = function() return true end, HasFullCommoditySearchResults = function() return full end,
    GetNumCommoditySearchResults = function(id) return id == 1 and #herbRows or #oreRows end,
    GetCommoditySearchResultInfo = function(id, i) return (id == 1 and herbRows or oreRows)[i] end,
    GetNumItemSearchResults = function() return #swordRows end, GetItemSearchResultInfo = function(_, i) return swordRows[i] end,
    GetItemKeyFromItem = function(loc) local item = bag[loc.slot]; if not item.keyLoading then return item.key end end,
    GetItemCommodityStatus = function(loc) return bag[loc.slot].key.itemID == 2 and 1 or 2 end,
    IsSellItemValid = function(loc) return bag[loc.slot] ~= nil and not bag[loc.slot].bound end,
    GetAvailablePostCount = function(loc) local item = bag[loc.slot]; return item.key.itemID == 2 and 1 or countOf(item.key.itemID) end,
    SupportsCopperValues = function() return copper end,
    CalculateItemDeposit = function() return 5 end, CalculateCommodityDeposit = function(_, d, q) return d * q end,
    PostItem = function(...) record("post item")(...); return true end,
    PostCommodity = function(...) record("post commodity")(...); return true end,
    QueryOwnedAuctions = record("owned"), GetNumOwnedAuctions = function() return #owned end,
    GetOwnedAuctionInfo = function(i) return owned[i] end,
    CanCancelAuction = function() return true end, GetCancelCost = function() return 10 end,
    CancelAuction = record("cancel"),
    ReplicateItems = record("replicate"), GetNumReplicateItems = function() return #replicate end,
    GetReplicateItemInfo = function(i) local r = replicate[i + 1]; return nil, nil, r.count, nil, nil, nil, nil, nil, nil, r.buyout,
        nil, nil, nil, nil, nil, nil, r.id end,
    GetReplicateItemLink = function(i) return replicate[i + 1].link end,
}
C_WowTokenUI = { ShouldDisplayInAuctionHouse = function() return false end }

local ns = { db = { auctionPricing = { mode = "match", percent = 6, fixed = 1, fallback = "vendor", multiplier = 2 },
    auctionSearches = { "Herbs" } }, RegisterFeature = noop }
local playerKey = "test@Forever"
ns.Characters = { PlayerKey = function() return playerKey end, Realm = GetRealmName }
local addonList = { "MiniQoL", "Blizzard_AuctionHouseUI", "MarketeerMarketSnapshots", "MarketeerForever",
    "Auctionator", "AHledger", "OtherAuctionTools" }
local activeAddons = { MiniQoL = true, Blizzard_AuctionHouseUI = true, MarketeerMarketSnapshots = true,
    MarketeerForever = true, Auctionator = true, OtherAuctionTools = true }
local addonCategories = { MiniQoL = "Auctions", Blizzard_AuctionHouseUI = "Auctions", OtherAuctionTools = "Auctions" }
C_AddOns = {
    GetNumAddOns = function() return #addonList end,
    GetAddOnInfo = function(i) return addonList[i] end,
    GetAddOnMetadata = function(name, field) if field == "Category-enUS" then return addonCategories[name] end end,
}
function ns:Loaded(name) return activeAddons[name] == true end
local notices = {}
function ns:Print(message) notices[#notices + 1] = message end
local lastMenu
local function menuRoot()
    local menu = { entries = {} }
    local function add(kind) return function(self, text, a, b) table.insert(self.entries, { kind = kind, text = text, a = a, b = b }) end end
    menu.CreateRadio, menu.CreateButton, menu.CreateTitle, menu.CreateCheckbox = add("radio"), add("button"), add("title"), add("check")
    menu.CreateDivider = noop
    return menu
end
function ns.SetupDropdown(d, generator)
    function d:GenerateMenu()
        local menu = menuRoot()
        generator(self, menu)
        self.entries = menu.entries
        for _, e in ipairs(menu.entries) do if e.kind == "radio" and e.a() then self.text = e.text end end
    end
    d:GenerateMenu() -- Blizzard evaluates the selected radios during SetupMenu.
end
function ns.ContextMenu(owner, generator) local menu = menuRoot(); generator(owner, menu); lastMenu = menu.entries end
local function pick(entries, text)
    for _, e in ipairs(entries) do
        if e.text == text then if e.kind == "radio" then e.b() else e.a() end; return end
    end
    error("no menu entry " .. text)
end
local function choose(dropdown, text) dropdown:GenerateMenu(); pick(dropdown.entries, text) end

local function loadAddon(file) assert(loadfile(root .. "/" .. file))("MiniQoL", ns) end
loadAddon("Theme.lua")
loadAddon("Vendor/LibAHTab/LibStub.lua")
loadAddon("Vendor/LibAHTab/LibAHTab.lua")
for _, file in ipairs({ "Market", "Data", "Widgets", "Search", "Settings", "Tabs", "Buy", "Sell", "Cancel" }) do
    loadAddon("Auctions/" .. file .. ".lua")
end
local A = ns.Auctions

---------------------------------------------------------------------------
-- Settings migrate; tabs attach
---------------------------------------------------------------------------
A:Start()
runTimers()
assert(#notices == 1 and notices[1]:find("Auctionator, Marketeer, OtherAuctionTools", 1, true)
    and not notices[1]:find("AHledger") and not notices[1]:find("MarketSnapshots") and not notices[1]:find("Blizzard_"),
    "one notice names loaded auction providers and skips disabled addons, Blizzard UI and price data packs")
assert(not A.attached)
assert(A:Pricing().mode == "percent" and A:Pricing().percent == 6, "a percentage that was set but never used is switched on")
assert(A:Pricing().duration == 2 and A:Pricing().nextItem and A:Pricing().keepOwn)
assert(#tooltipCalls == 1, "tooltip prices hooked at login")
local function cachePost(name)
    return function(self, ...) self.pendingPost = { ... }; record(name)(self, ...) end
end
AuctionHouseFrame = widget("Frame")
AuctionHouseFrame.w, AuctionHouseFrame.h = 800, 538
AuctionHouseFrame.Tabs = { widget("Button"), widget("Button"), widget("Button") }
-- The stock frames the tabs line up with, hidden as on a Mini QoL tab.
AuctionHouseFrame.SearchBar = widget("Frame", AuctionHouseFrame)
AuctionHouseFrame.SearchBar:SetPoint("TOPLEFT", 64, -29)
AuctionHouseFrame.SearchBar:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -10, -55)
AuctionHouseFrame.CategoriesList = widget("Frame", AuctionHouseFrame)
AuctionHouseFrame.CategoriesList:SetPoint("TOPLEFT", 4, -73)
AuctionHouseFrame.CategoriesList:SetPoint("BOTTOMLEFT", 4, 26)
AuctionHouseFrame.CategoriesList.w = 168
AuctionHouseFrame.BrowseResultsFrame = widget("Frame", AuctionHouseFrame)
AuctionHouseFrame.BrowseResultsFrame:SetPoint("TOPLEFT", 180, -73)
AuctionHouseFrame.BrowseResultsFrame:SetPoint("BOTTOMRIGHT", -4, 26)
for _, f in ipairs({ AuctionHouseFrame.SearchBar, AuctionHouseFrame.CategoriesList, AuctionHouseFrame.BrowseResultsFrame }) do f.shown = false end
AuctionHouseFrame.SetDisplayMode, AuctionHouseFrame.SetTitle, AuctionHouseFrame.SetDialogOverlayShown = noop, noop, noop
AuctionHouseFrame.StartCommoditiesPurchase = record("quote")
AuctionHouseFrame.StartItemBuyout, AuctionHouseFrame.StartItemBid = record("buyout"), record("bid")
AuctionHouseFrame.ItemSellFrame = { CachePendingPost = cachePost("confirm item") }
AuctionHouseFrame.CommoditiesSellFrame = { CachePendingPost = cachePost("confirm commodity") }
local tabs = LibStub("LibAHTab-1-0")
tabs:CreateTab("OtherAddon", widget("Frame"), "Other")
A.listener:Fire("OnEvent", "ADDON_LOADED", "Blizzard_AuctionHouseUI")
assert(A.listener.registered.ADDON_LOADED)
A.listener:Fire("OnEvent", "ADDON_LOADED", "Auctionator")
activeAddons.AHledger = true
A.listener:Fire("OnEvent", "ADDON_LOADED", "AHledger")
runTimers()
assert(#notices == 2 and notices[2]:find("AHledger") and not notices[2]:find("Auctionator") and A.attached,
    "a newly loaded provider gets one warning even after the auction tabs attach")
assert(A.attached and #tabs.internalState.Tabs == 4)
local buy, sell, cancel = A.buyView, A.sellView, A.cancelView
do
    for _, t in ipairs(all) do if t.columns and t.Layout then t:Layout(500) end end
end
local function click(b, button) assert(b:IsEnabled(), "clicking a disabled button"); b:Click(button) end
local function type_(box, text) box.text = text; box:Fire("OnTextChanged", true) end
local function event(f, e, ...) assert(f.registered[e], "not listening for " .. e); f:Event(e, ...) end
local function last(name) local c = calls[#calls]; assert(c and c[1] == name, "last call was " .. tostring(c and c[1])); return c end
local function rows(t) return t.box.rowFrames or {} end
local function visibleRows(t) local n = 0; for _, r in ipairs(rows(t)) do if r.shown then n = n + 1 end end; return n end

---------------------------------------------------------------------------
-- Buying
---------------------------------------------------------------------------
tabs:SetSelected("MiniQoLBuy")
assert(buy:IsVisible() and buy.registered.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED)
assert(A:Lists()[1].name == "Saved searches" and A:Lists()[1].terms[1].text == "Herbs", "saved searches became a list")
assert(visibleRows(buy.terms) == 1 and buy.listDropdown.text == "Saved searches (1)")
type_(buy.search, "  Herb  ")
ready = false
click(buy.go)
assert(#calls == 0 and buy.note:GetText():find("Waiting"))
ready = true
event(buy, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(last("browse")[2].searchString == "Herb")
assert(A:Recent()[1].text == "Herb", "searches are remembered")
full = false
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(visibleRows(buy.results) == 2 and buy.more:IsShown(), "results, with more to load")
assert(A:PriceOf("1") == 12 and A:PriceOf("2:37") == 800, "browse prices recorded")
click(buy.more); last("more browse")
full = true
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
assert(not buy.more:IsShown())
-- Sorting by a column header and back.
buy.results.headers[4]:Click()
assert(buy.results.shown[1].price == 12)
buy.results.headers[4]:Click()
assert(buy.results.shown[1].price == 800 and buy.results.headers[4].arrow.shown)
buy.results.headers[4]:Click()

-- A commodity: price tiers, a quote, and a check that the price held.
cached = false
rows(buy.results)[1]:Click()
assert(buy.page == "item" and buy.itemPage.shown)
assert(not buy.request.sent, "waits for the item's details")
cached = true
event(buy, "ITEM_KEY_ITEM_INFO_RECEIVED", 1)
assert(last("search")[2] == herb)
event(buy, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(buy.tiers.shown and not buy.auctions.shown and visibleRows(buy.tiers) == 2)
assert(A:PriceOf("1") == 12)
type_(buy.qty, "5")
assert(buy.quote == 76 and buy.buyNow.enabled)
herbRows[2].unitPrice = 21
local before = #calls
click(buy.buyNow)
assert(#calls == before and buy.quote == 78 and buy.itemInfo:GetText():find("changed"), "price changed before buying")
click(buy.buyNow)
local c = last("quote")
assert(c[3] == 1 and c[4] == 5 and c[6] == 78)
rows(buy.tiers)[1]:Click()
assert(buy.qty:GetText() == "3", "a tier click takes everything up to it")
cash = 50
click(buy.maxQty); assert(buy.qty:GetText() == "3")
cash = 90000
type_(buy.qty, "10"); assert(not buy.buyNow.enabled, "not that many for sale")
click(buy.favorite); assert(favorite and buy.favorite:GetText() == "Unfavorite")
click(buy.back)
assert(buy.page == "results" and buy.resultsPage.shown)

-- An item: own auctions cannot be bought; buyout and bid.
rows(buy.results)[2]:Click()
event(buy, "ITEM_SEARCH_RESULTS_UPDATED", key(2, 38))
assert(not buy.live, "an unrelated suffix does not answer")
event(buy, "ITEM_SEARCH_RESULTS_UPDATED", sword)
assert(buy.auctions.shown and not buy.tiers.shown)
rows(buy.auctions)[1]:Click(); assert(not buy.buyNow.enabled, "own auction")
rows(buy.auctions)[2]:Click(); assert(rows(buy.auctions)[2].select.shown, "selected row shows")
click(buy.buyNow); assert(last("buyout")[3] == 71)
rows(buy.auctions)[3]:Click(); assert(not buy.buyNow.enabled); click(buy.bid); assert(last("bid")[3] == 72)
rows(buy.auctions)[2]:Click()
swordRows[2].auctionID = 99
before = #calls
click(buy.buyNow)
assert(#calls == before and not buy.buyNow.enabled, "same price, different auction")
click(buy.back)

-- Shopping lists: add searches, run them all, manage and import.
type_(buy.search, "Ore")
click(buy.addTerm)
local list = A:Lists()[1]
assert(#list.terms == 2 and list.terms[2].text == "Ore")
click(buy.addTerm); assert(#list.terms == 2, "no duplicates")
click(buy.searchList)
assert(last("browse")[2].searchString == "Herbs" and buy.stop:IsShown())
results = { { itemKey = herb, minPrice = 12, totalQuantity = 11 } }
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(last("browse")[2].searchString == "Ore", "the next term follows")
results = { { itemKey = ore, minPrice = 40, totalQuantity = 3 }, { itemKey = herb, minPrice = 12, totalQuantity = 11 } }
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(not buy.listRun and visibleRows(buy.results) == 2, "results gathered without repeats")
assert(buy.note:GetText():find("2 items"))
rows(buy.terms)[2]:Click("RightButton")
pick(lastMenu, "Move up"); assert(list.terms[1].text == "Ore")
rows(buy.terms)[1]:Click("RightButton")
pick(lastMenu, "Remove"); assert(#list.terms == 1)
choose(buy.listDropdown, "New list...")
type_(A.askDialog.box, "Bank alts"); click(A.askDialog.ok)
assert(A:FindList("Bank alts") and buy:CurrentList().name == "Bank alts")
choose(buy.listDropdown, "Rename list...")
type_(A.askDialog.box, "Mats"); click(A.askDialog.ok)
assert(buy:CurrentList().name == "Mats" and ns.db.auctionList == "Mats")
AUCTIONATOR_SHOPPING_LISTS = { { name = "SkillUp: Cooking", isTemporary = false,
    items = { '"Lion Meat";;;;;;;;;;;#;;25', "Linen;;;;10;20;;;;5" } }, { name = "Temp", isTemporary = true, items = { "x" } } }
choose(buy.listDropdown, "Import Auctionator lists")
local imported = A:FindList("SkillUp: Cooking")
assert(imported and #imported.terms == 2 and not A:FindList("Temp"))
assert(imported.terms[1].flags[5] and imported.terms[1].text == "Lion Meat" and imported.terms[1].quantity == 25)
assert(imported.terms[2].minLevel == 10 and imported.terms[2].maxLevel == 20 and imported.terms[2].maxPrice == 50000)
local again = select(2, A:ImportAuctionator()); assert(again == 0, "importing twice adds nothing")
choose(buy.listDropdown, "Delete list")
click(A.confirmDialogs[buy.shopping].yes)
assert(not A:FindList("Mats"))

-- Filters: validation, categories, flags, a price limit and exact names.
click(buy.filterButton)
local filters = buy.filterDialog
assert(filters.shown and filters.shield.shown and filters.sort.text == "Lowest price first")
type_(filters.min, "40"); type_(filters.max, "20"); click(filters.apply)
assert(filters.shown and filters.error:GetText() ~= "")
type_(filters.min, "10"); type_(filters.max, "25")
filters.price.copper.text = "19"
local categories = {}
for _, child in ipairs(filters.children) do if child.kind == "DropdownButton" then categories[#categories + 1] = child end end
choose(categories[1], "Armor"); choose(categories[2], "Cloth"); choose(categories[3], "Chest")
choose(filters.sort, "Highest price first")
click(filters.checks[9]); click(filters.checks[2])
type_(buy.search, "")
click(filters.apply)
local query = last("browse")[2]
assert(query.searchString == "" and query.minLevel == 10 and query.maxLevel == 25)
assert(query.itemClassFilters == slotFilters and #query.filters == 2 and query.sorts[1].reverseSort)
assert(buy.filterButton:GetText() == "Filters (6)")
click(buy.filterButton)
assert(filters.sort.text == "Highest price first" and categories[3].text == "Chest")
click(filters.reset); click(filters.close)
click(buy.filterButton)
assert(filters.sort.text == "Highest price first" and categories[3].text == "Chest", "closing discards draft changes")
click(filters.reset); click(filters.apply)
assert(buy.queued and last("browse")[2] == query, "a new search waits for the last reply")
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(last("browse")[2].minLevel == nil, "then runs")
results = { { itemKey = herb, minPrice = 12, totalQuantity = 11 }, { itemKey = sword, minPrice = 800, totalQuantity = 4 } }
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
type_(buy.search, "|cff00ff00|Hitem:2|h[Sword]|h|r"); click(buy.go)
assert(last("browse")[2].searchString == "Sword")
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
click(buy.filterButton); click(filters.checks[5]); click(filters.apply)
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(visibleRows(buy.results) == 1 and buy.results.shown[1].key == sword, "exact name")
click(buy.favorites); last("favorites")
event(buy, "AUCTION_HOUSE_BROWSE_FAILURE")
assert(not buy.request and buy.note:GetText():find("failed"))

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
click(buy.settings)
local settings = A.settingsDialogs[AuctionHouseFrame]
assert(settings.shown and settings.modes.percent.checked and settings.percent:GetText() == "6")
assert(settings.highlightSell.checked and settings.vendorPremium:GetText() == "5", "existing profiles get the default Sell highlight")
settings.modes.match:Click()
assert(A:Pricing().mode == "match" and not settings.modes.percent.checked)
type_(settings.percent, "150"); assert(A:Pricing().percent == 6 and settings.error:GetText() ~= "")
type_(settings.percent, "5"); assert(A:Pricing().mode == "percent" and A:Pricing().percent == 5, "typing a percentage picks it")
settings.durations[1]:Click(); assert(A:Pricing().duration == 1)
settings.fixed.silver.text = "1"; settings.fixed.copper.text = "25"; settings.fixed.copper:Fire("OnTextChanged", true)
assert(A:Pricing().mode == "fixed" and A:Pricing().fixed == 125)
type_(settings.percent, "6")
settings.keepOwn:Click(); assert(A:Pricing().keepOwn == false)
settings.keepOwn:Click()
click(settings.done)
assert(not settings.shown)

---------------------------------------------------------------------------
-- Selling
---------------------------------------------------------------------------
tabs:SetSelected("MiniQoLSell")
assert(not buy.shown and not next(buy.registered))
local bagRows = sell.bags.shown
assert(bagRows[1].heading == "Trade Goods" and bagRows[4].heading == "Weapons" and bagRows[5].name == "Sword")
assert(bagRows[2].name == "Herb" and bagRows[2].count == 10 and bagRows[3].name == "Ore", "stacks counted together")
do
    bag[2].itemName = nil
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    assert(sell:FindRow("2:37").name == "Item #2", "a known auction key keeps its row while the name loads")
    local inventory = sell.inventory
    event(sell, "GET_ITEM_INFO_RECEIVED", 99, true)
    runTimers()
    assert(sell.inventory == inventory, "loading a market item never rebuilds the bag list")
    bag[2].itemName = "Sword"
    event(sell, "ITEM_DATA_LOAD_RESULT", 2, true)
    runTimers()
    assert(sell:FindRow("2:37").name == "Sword", "loading a pending bag item fills in its name")
end
if not vendorDisabled then
    local herbRow = rows(sell.bags)[2]
    local callsBefore = #calls
    modified = true
    local swordInBag = bag[2]
    bag[2] = nil
    rows(sell.bags)[5]:Click("RightButton")
    assert(not next(vendorMarks) and #calls == callsBefore, "a vanished item cannot mark a replacement")
    bag[2] = swordInBag
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    bag[1], bag[4] = bag[4], bag[1]
    herbRow:Click("RightButton")
    assert(vendorMarks[herb] and not vendorMarks[ore] and not sell.item and #calls == callsBefore,
        "the mark follows a moved stack without selecting or posting it")
    assert(herbRow.cells[1].text:GetText():find("coins", 1, true), "a marked item shows Peddler's coin")
    herbRow:Click("RightButton")
    assert(not vendorMarks[herb] and herbRow.cells[1].text:GetText() == "Herb", "the same gesture removes the mark")
    peddler.toggleBagMark(0, 3)
    assert(herbRow.cells[1].text:GetText():find("coins", 1, true), "bag-side changes also repaint the sell list")
    peddler.toggleBagMark(0, 3)
    bag[1], bag[4] = bag[4], bag[1]
    modified = false
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
end
do
    local herbRow, oreRow = rows(sell.bags)[2], rows(sell.bags)[3]
    vendorValue = 100
    A:RecordPrice("1", 105)
    A:RecordPrice("3", 104)
    sell.bags:Repaint()
    assert(herbRow.tint:IsShown() and not oreRow.tint:IsShown() and not rows(sell.bags)[1].tint:IsShown(),
        "exactly 5% above vendor highlights the item; one copper below and headings stay plain")
    click(sell.settings)
    type_(settings.vendorPremium, "4")
    assert(oreRow.tint:IsShown(), "the changed threshold repaints visible rows immediately")
    type_(settings.vendorPremium, "")
    assert(A:Pricing().vendorPremium == 4 and settings.error:GetText() ~= "")
    click(settings.highlightSell)
    assert(not herbRow.tint:IsShown() and not settings.vendorPremium:IsEnabled())
    click(settings.done); click(sell.settings)
    assert(settings.vendorPremium:GetText() == "4" and not settings.highlightSell.checked, "highlight preferences survive reopening")
    assert(not settings.highlightSellAmount.checked and not settings.vendorPremiumAmount.gold:IsEnabled())
    click(settings.highlightSellAmount)
    assert(settings.vendorPremiumAmount:GetValue() == 100 and not herbRow.tint:IsShown(), "the initial amount is one silver per item")
    type_(settings.vendorPremiumAmount.gold, "1"); type_(settings.vendorPremiumAmount.silver, "2")
    type_(settings.vendorPremiumAmount.copper, "3")
    assert(A:Pricing().vendorPremiumAmount == 10203, "gold, silver and copper set the per-item margin")
    type_(settings.vendorPremiumAmount.gold, "0")
    type_(settings.vendorPremiumAmount.silver, "0")
    type_(settings.vendorPremiumAmount.copper, "5")
    assert(herbRow.tint:IsShown() and not oreRow.tint:IsShown(), "amount-only includes the exact threshold")
    type_(settings.vendorPremiumAmount.copper, "4")
    click(settings.highlightSell); type_(settings.vendorPremium, "5")
    assert(herbRow.tint:IsShown() and not oreRow.tint:IsShown(), "both checked requires the percentage too")
    type_(settings.vendorPremium, "4"); type_(settings.vendorPremiumAmount.copper, "5")
    assert(herbRow.tint:IsShown() and not oreRow.tint:IsShown(), "both checked requires the amount too")
    click(settings.done); click(sell.settings)
    assert(settings.highlightSell.checked and settings.highlightSellAmount.checked and settings.vendorPremiumAmount:GetValue() == 5)
    click(settings.highlightSellAmount); click(settings.highlightSell)
    click(settings.highlightSell); type_(settings.vendorPremium, "5"); click(settings.done)
    for _, missing in ipairs({ false, 0 }) do
        vendorValue = missing
        sell.bags:Repaint()
        assert(not herbRow.tint:IsShown(), "unknown and zero vendor values have no percentage premium")
    end
    vendorValue = 100
    assert(not A:HighlightSellItem({ id = "unpriced", key = herb }), "an unknown auction price never highlights")
    vendorValue = 15
end
type_(sell.search, "her"); assert(visibleRows(sell.bags) == 2)
type_(sell.search, "")
do
    local extra = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        local owner = tip:GetOwner()
        local info = assert(C_Container.GetContainerItemInfo(owner:GetBagID(), owner:GetID()))
        assert(owner:GetItemLocation().slot == tip.slot and owner:GetBagID() == tip.bag and info.key.itemID == data.id)
        if extra then tip:AddLine("Extra bag details") end
    end)
    local row = rows(sell.bags)[2]
    row:Fire("OnEnter")
    assert(GameTooltip:IsOwned(row) and GameTooltip.bag == 0 and GameTooltip.slot == 1)
    assert(GameTooltip.lines[#GameTooltip.lines][1] == "Extra bag details")
    extra = false
    row:UpdateTooltip()
    for _, line in ipairs(GameTooltip.lines) do assert(line[1] ~= "Extra bag details", "refresh respects the other addon's setting") end
    local originalOre = bag[4]
    bag[1], bag[4] = bag[4], bag[1]
    row:UpdateTooltip()
    assert(GameTooltip.slot == 3, "after a bag move the tooltip follows a matching stack")
    type_(sell.search, "ore"); row:UpdateTooltip()
    assert(GameTooltip.slot == 1, "a recycled row shows its new item's bag tooltip")
    bag[1] = nil
    row:UpdateTooltip()
    assert(not GameTooltip:IsShown() and not row:GetBagID(), "a vanished item clears its tooltip")
    bag[1], bag[4] = bag[4], originalOre
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    type_(sell.search, "")
    table.remove(tooltipCalls)
end
cached = false
rows(sell.bags)[2]:Click()
assert(sell.item.name == "Herb" and sell.qty:GetText() == "10", "the whole stack by default")
assert(sell.request.sent and last("search")[2] == herb, "a known bag commodity can query before auction key details arrive")
assert(sell.useSuggested:IsShown() and sell.useSuggested:GetText() == "Use last price" and not sell.post.enabled,
    "the recorded price is offered explicitly and never used automatically")
ready = false
click(sell.useSuggested)
assert(sell.priceEdited and sell.money:GetValue() == A:PriceOf("1") and sell.deposit:GetText() ~= "-"
    and not sell.post.enabled, "the deposit is calculated locally while the server is busy")
ready, cached = true, true
event(sell, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(sell.post.enabled and not sell.live, "an explicitly accepted price can post before the live search returns")
sell.iconFrame:Fire("OnEnter")
assert(GameTooltip:IsOwned(sell.iconFrame) and GameTooltip:IsShown() and GameTooltip.bag == 0 and GameTooltip.slot == 1)
sell.iconFrame:Fire("OnLeave")
assert(not GameTooltip:IsShown(), "leaving the selected icon hides its item tooltip")
assert(sell.duration == 1 and sell.durations[1].checked, "the default duration from settings")
event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(sell.money:GetValue() == 105 and sell.useSuggested:GetText() == "Use suggested", "a new quote does not override the chosen price")
click(sell.useSuggested)
assert(sell.money:GetValue() == 12 and sell.reason:GetText():find("own"), "keeps your own cheapest price")
do
    local callCount = #calls
    tabs:SetSelected("OtherAddon"); tabs:SetSelected("MiniQoLSell")
    assert(#calls == callCount and sell.post.enabled and sell.money:GetValue() == 12,
        "returning to an item with a fresh live quote requires no additional server request")
    now = now + 21
    tabs:SetSelected("OtherAddon"); tabs:SetSelected("MiniQoLSell")
    assert(#calls == callCount + 1 and sell.request.sent and not sell.post.enabled, "expired quotes are searched again")
    event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
    callCount = #calls
    A.listener:Fire("OnEvent", "AUCTION_CANCELED")
    tabs:SetSelected("OtherAddon"); tabs:SetSelected("MiniQoLSell")
    assert(#calls == callCount + 1 and sell.request.sent, "an auction change invalidates the cached quote")
    event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
end
A:Pricing().keepOwn = false
A:SettingsChanged()
assert(sell.money:GetValue() == 11, "6% below 12, rounded down")
assert(sell.post.enabled and sell.deposit:GetText() ~= "-")
rows(sell.listings)[2]:Click()
assert(sell.money:GetValue() == 19 and sell.priceEdited and sell.useSuggested:IsShown(), "priced against a clicked listing")
click(sell.useSuggested); assert(sell.money:GetValue() == 11 and not sell.priceEdited)
type_(sell.qty, "11"); assert(not sell.post.enabled, "more than you have")
type_(sell.qty, "10")
cash = 3; event(sell, "PLAYER_MONEY"); assert(not sell.post.enabled, "the deposit is more than you have")
cash = 90000; event(sell, "PLAYER_MONEY")
before = #calls
vendorValue = nil
click(sell.post)
assert(#calls == before and sell.item and sell.note:GetText():find("vendor price"), "uncached vendor data keeps the listing for review")
vendorValue = 15
type_(sell.money.copper, "16"); click(sell.durations[2])
click(sell.post)
local warning = sell.vendorDialog
assert(warning:IsVisible() and warning:GetParent() == AuctionHouseFrame and warning.title:GetText():find(GetMoneyString(160), 1, true)
    and warning.title:GetText():find(GetMoneyString(20), 1, true)
    and warning.title:GetText():find(GetMoneyString(150), 1, true)
    and warning.title:GetText():find(GetMoneyString(10), 1, true), "the deposit alone can put a stack below vendor")
click(warning.no)
assert(not warning:IsShown() and sell.item and #calls == before and #A:Postings("1") == 0, "declining leaves the post untouched")
click(sell.post)
type_(sell.qty, "9"); click(warning.yes)
assert(sell.item and #calls == before and sell.note:GetText():find("changed"), "an old confirmation cannot post a changed listing")
click(sell.durations[1]); type_(sell.qty, "10"); click(sell.useSuggested)
click(sell.post)
assert(warning:IsShown() and #calls == before, "the suggested undercut also needs confirmation")
vendorValue = 16; click(warning.yes)
assert(warning:IsShown() and warning.title:GetText():find(GetMoneyString(160), 1, true) and #calls == before,
    "a changed vendor value requires a fresh confirmation")
click(warning.yes); vendorValue = 15
c = calls[#calls - 1]
assert(c[1] == "post commodity" and c[3] == 1 and c[4] == 10 and c[5] == 11)
last("confirm commodity")
assert(A:Postings("1")[1].p == 11 and A:Postings("1")[1].q == 10, "posting remembered")
assert(not sell.item and sell.pendingNext == "3", "the next item waits for the bags to update")
assert(not sell.post.enabled, "double click cannot repost")
assert(not sell.iconFrame:IsShown(), "the empty form has no item hover target")
sell:RefreshInventory()
assert(not sell.item and sell.pendingNext == "3", "refreshing item details cannot advance before the bag update")
AuctionHouseFrame:SetDialogOverlayShown(false)
assert(not AuctionHouseFrame.CommoditiesSellFrame.pendingPost, "dismissed warning cannot confirm an old sale")
bag[1], bag[3] = nil, nil
A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
assert(sell.item and sell.item.name == "Ore" and sell.qty:GetText() == "20", "moves on to the next item")
event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 3)
assert(sell.money:GetValue() == 30 and sell.reason:GetText():find("vendor"), "nobody selling: twice the vendor price")
A:Pricing().fallback = "manual"; A:SettingsChanged()
assert(sell.money:GetValue() == 0 and not sell.post.enabled)
A:Pricing().fallback = "vendor"
click(sell.skip)
assert(sell.item and sell.item.name == "Sword", "skip moves on")
assert(sell.item.name == "Sword" and sell.qty:GetText() == "1" and not sell.qty.enabled)
sell.iconFrame:Fire("OnEnter")
assert(GameTooltip.slot == 2 and bag[GameTooltip.slot].key.itemSuffix == 37, "selected gear uses its actual bag slot even without a cached link")
sell.iconFrame:Fire("OnLeave")
event(sell, "ITEM_SEARCH_RESULTS_UPDATED", sword)
assert(sell.money:GetValue() == 1203, "6% under the cheapest buyout that is not yours")
bag[2].guid = "replacement"; bag[2].key = key(2, 99)
before = #calls
sell.post.enabled = true
sell:Post()
assert(#calls == before and not sell.item and sell.note:GetText():find("changed"), "bag slot reused before the click")
bag[2].key, bag[2].guid = sword, "S"
A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
sell.histTabs:Select(2)
rows(sell.bags)[4]:Click()
assert(sell.prices.shown and visibleRows(sell.prices) == 1, "price history for the item")
sell.histTabs:Select(3)
assert(visibleRows(sell.posts) == 0)
sell.histTabs:Select(1)
event(sell, "ITEM_SEARCH_RESULTS_UPDATED", sword)
sell.money.gold:SetText("0"); sell.money.silver:SetText("0"); type_(sell.money.copper, "19"); click(sell.post)
assert(warning:IsShown(), "gear uses its own quoted deposit")
tabs:SetSelected("MiniQoLBuy")
assert(not warning:IsShown(), "leaving the sell tab dismisses the warning")
tabs:SetSelected("MiniQoLSell")
event(sell, "ITEM_SEARCH_RESULTS_UPDATED", sword)
sell.money.gold:SetText("0"); sell.money.silver:SetText("0"); type_(sell.money.copper, "20"); click(sell.post)
assert(not warning:IsShown() and not sell.item, "a buyout minus deposit equal to vendor posts directly")
last("confirm item")
AuctionHouseFrame:SetDialogOverlayShown(false)

---------------------------------------------------------------------------
-- Cancelling
---------------------------------------------------------------------------
owned = {
    { auctionID = 501, itemKey = herb, quantity = 10, buyoutAmount = 15, status = 0, timeLeftSeconds = 7200 },
    { auctionID = 502, itemKey = sword, quantity = 1, buyoutAmount = 1100, status = 0, timeLeftSeconds = 600 },
    { auctionID = 503, itemKey = ore, quantity = 5, buyoutAmount = 40, status = 1 },
    { auctionID = 504, itemKey = sword, quantity = 1, buyoutAmount = 1500, bidAmount = 900, bidder = "someone", status = 0 },
}
herbRows = { { unitPrice = 14, quantity = 9 }, { unitPrice = 15, quantity = 10, numOwnerItems = 10, containsOwnerItem = true } }
swordRows = { { auctionID = 502, buyoutAmount = 1100, quantity = 1, containsOwnerItem = true }, { auctionID = 80, buyoutAmount = 1200, quantity = 1 } }
tabs:SetSelected("MiniQoLCancel")
last("owned")
event(cancel, "OWNED_AUCTIONS_UPDATED")
assert(visibleRows(cancel.list) == 4 and cancel.note:GetText():find("3 auctions"))
assert(not cancel.cancelNext.enabled)
click(cancel.scanButton)
assert(last("search")[2] == herb)
event(cancel, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(last("search")[2] == sword, "each item once")
event(cancel, "ITEM_SEARCH_RESULTS_UPDATED", sword)
assert(not cancel.scanRun)
local status = {}
for _, row in ipairs(cancel.rows) do status[row.id] = cancel:StatusOf(row) end
assert(status[501] == "undercut" and status[502] == "lowest" and status[503] == "sold" and status[504] == "bid")
assert(cancel.cancelNext.enabled and cancel.cancelNext:GetText() == "Cancel undercut (1)")
click(cancel.cancelNext)
assert(last("cancel")[2] == 501 and not cancel.cancelNext.enabled, "one cancel per click")
for i, row in ipairs(cancel.list.shown) do if row.id == 504 then rows(cancel.list)[i]:Click() end end
assert(not cancel.cancelButton.enabled, "an auction with a bid cannot be cancelled")
for i, row in ipairs(cancel.list.shown) do if row.id == 502 then rows(cancel.list)[i]:Click() end end
click(cancel.cancelButton); assert(last("cancel")[2] == 502)
type_(cancel.search, "sw"); assert(visibleRows(cancel.list) == 2)
type_(cancel.search, "")
event(cancel, "AUCTION_CANCELED", 502)
last("owned")

---------------------------------------------------------------------------
-- Full scan, history and tooltips
---------------------------------------------------------------------------
tabs:SetSelected("MiniQoLBuy")
replicate = { { id = 1, count = 20, buyout = 200 }, { id = 1, count = 5, buyout = 45 },
    { id = 2, count = 1, buyout = 5000, link = "|cff1eff00|Hitem:2::::::37::60|h[Sword]|h|r" } }
for i = 4, 1202 do replicate[i] = { id = 9, count = 1, buyout = 100 + i } end
replicate[1203] = { id = 10, count = 2, buyout = 7 }
local requestedAt = now
buy.scanButton:Fire("OnEnter")
assert(GameTooltip.lines[1][2] == "No completed scan yet" and GameTooltip.lines[2][2] == "Ready now")
buy.scanButton:Fire("OnLeave")
click(buy.scanButton)
last("replicate")
assert(not buy.scanButton.enabled and buy.scanButton:GetText():find("Waiting for listings", 1, true))
assert(not A:FullScan(), "a scan waiting for its listings blocks a second request")
assert(A.scanBar:IsVisible() and A.scanBar.label:GetText():find("0%%") and A.scanBar.label:GetText():find("Waiting"))
tabs:SetSelected("MiniQoLSell")
do
    local inventory = sell.inventory
    local swordRow = assert(sell:FindRow("2:37"))
    bag[2].keyLoading = true
    event(sell, "GET_ITEM_INFO_RECEIVED", 99, true)
    tabs:SetSelected("MiniQoLBuy"); tabs:SetSelected("MiniQoLSell")
    assert(sell.inventory == inventory and sell:FindRow("2:37") == swordRow,
        "switching back during a full scan keeps the known items even if an item key is temporarily unavailable")
    type_(sell.search, "sword")
    assert(#sell.bagRows == 1 and sell.bagRows[1] == swordRow, "filtering uses the same bag inventory during a scan")
    type_(sell.search, "")
    bag[2].keyLoading = nil

    tabs:SetSelected("MiniQoLBuy")
    bag[1] = { itemID = 8, itemName = "New Ore", stackCount = 3, key = key(8), guid = "new", keyLoading = true }
    bag[4].stackCount = 21
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    tabs:SetSelected("MiniQoLSell")
    assert(sell:FindRow("3").count == 21 and not sell:FindRow("8") and requestedItems[8],
        "real bag updates are reflected across tabs during a scan and missing keys request item data")
    bag[1].keyLoading = nil
    event(sell, "ITEM_DATA_LOAD_RESULT", 8, true)
    tabs:SetSelected("MiniQoLCancel"); tabs:SetSelected("MiniQoLSell")
    assert(not sell:FindRow("8"), "loading scan data leaves bag list membership stable until completion")
end
now = now + 6
A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
assert(A.scan and A.scan.index == 1000, "a thousand a frame")
assert(not buy.scanButton.enabled and buy.scanButton:GetText():find("Reading listings", 1, true))
assert(A.scanBar:IsVisible() and A.scanBar.label:GetText():find("83%%"), "progress stays visible across tabs")
runTimers()
assert(not A.scan and A:PriceOf("1") == 9 and A:PriceOf("2:37") == 5000 and A:PriceOf("9") == 104)
assert(A:PriceOf("10") == 4 and A.scanBar.label:GetText():find("100%%"), "reads the last listing before completing")
assert(not buy.scanButton.enabled and buy.scanButton:GetText() == "Scanned · 14:54", "cooldown starts at request time")
assert(sell:FindRow("8").count == 3 and sell:FindRow("2:37"), "finishing the scan reconciles the pending bag entries")
bag[1], bag[4].stackCount = nil, 20
A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
tabs:SetSelected("MiniQoLBuy")
buy.scanButton:Fire("OnEnter")
local finishedAt = date("%Y-%m-%d %H:%M:%S", now)
local nextScanAt = date("%Y-%m-%d %H:%M:%S", requestedAt + 900)
assert(GameTooltip:IsOwned(buy.scanButton) and GameTooltip:IsShown(), "hover works while the scan button is disabled")
assert(GameTooltip.lines[1][1] == "Last completed" and GameTooltip.lines[1][2] == finishedAt)
assert(GameTooltip.lines[2][1] == "Next scan" and GameTooltip.lines[2][2] == nextScanAt .. " (14:54 remaining)")
now = requestedAt + 899
buy.scanButton:Fire("OnUpdate", 1)
assert(not buy.scanButton.enabled and buy.scanButton:GetText() == "Scanned · 0:01")
assert(#GameTooltip.lines == 2 and GameTooltip.lines[2][2] == nextScanAt .. " (0:01 remaining)", "the hovered countdown refreshes")
now = now + 1
buy.scanButton:Fire("OnUpdate", 1)
assert(buy.scanButton.enabled and buy.scanButton:GetText() == "Scan again", "the button re-enables while the tab stays open")
assert(GameTooltip.lines[1][2] == finishedAt and GameTooltip.lines[2][2] == "Ready now")
buy.scanButton:Fire("OnLeave")
assert(not GameTooltip:IsShown())
click(buy.scanButton)
assert(last("replicate") and A.scan and not A.scan.total, "fresh prices do not prevent another manual scan")
A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
runTimers()
assert(A:LastScan() == now and buy.scanButton:GetText() == "Scanned · 15:00")
assert(A:LinkKey("|Hitem:2::::::37::60|h") == "2:37" and A:LinkKey("|Hitem:5:0:0:0:0:0:0:0|h") == "5")
assert(A:LinkKey("|Hbattlepet:1234:25|h") == "p1234")
A:RecordPrice("1", 7, A:Today() - 1)
assert(A:PriceOf("1") == 9 and #A:History("1") == 2 and A:History("1")[1].price == 9)
A:RecordPrice("1", 5, A:Today() + 40)
assert(#A:History("1") == 1, "history older than thirty days is dropped")
A:RecordPrice("900000", 17, 100)
A:RecordPrice("900000", 12, 99)
local history = A:History("900000")
assert(history[1].day == 100 and history[1].price == 17 and history[2].day == 99 and history[2].price == 12,
    "price history uses numeric day keys and keeps saved prices paired with their days")
local tip = widget("GameTooltip")
tip.lines = nil
tip.GetItem = function() return "Sword", "|Hitem:2::::::37|h" end
tip.AddDoubleLine = GameTooltip.AddDoubleLine
tip.AddLine = function(self, text) self:AddDoubleLine(text) end
tooltipCalls[1](tip)
assert(tip.lines[2][1] == "Mini QoL" and tip.lines[3][1] == "Vendor" and tip.lines[3][2] == GetMoneyString(vendorValue))
assert(tip.lines[4][1] == "Auction" and tip.lines[4][2] == GetMoneyString(5000))
assert(ns:Loaded("Auctionator")); tip.lines = nil; tooltipCalls[1](tip)
assert(tip.lines[4][2] == GetMoneyString(5000), "enabled Mini QoL prices also work alongside Auctionator")
ns.Theme:RegisterItemTooltip(function(t, data, header)
    if data and data.gear then header(); t:AddLine("Gear") end
end)
assert(#tooltipCalls == 1, "all Mini QoL sections share the same post-call")
tip.lines = nil; tooltipCalls[1](tip, { gear = true })
assert(#tip.lines == 5 and tip.lines[5][1] == "Gear", "one header for gear and prices together")
tip.GetItem = function() return "New item", "|Hitem:999|h" end
tip.lines = nil; tooltipCalls[1](tip)
assert(#tip.lines == 3 and tip.lines[3][1] == "Vendor", "vendor price works without an auction listing")
vendorValue = 0
tip.lines = nil; tooltipCalls[1](tip)
assert(not tip.lines, "no empty header for items with no prices")
vendorValue = 15
click(settings.tooltip); tip.lines = nil; tooltipCalls[1](tip)
assert(not tip.lines, "the price switch hides both rows"); click(settings.tooltip)

do
    local tooltipEvents
    for _, frame in ipairs(all) do
        if frame.registered.MODIFIER_STATE_CHANGED then tooltipEvents = frame; break end
    end
    assert(tooltipEvents, "price tooltips listen for Shift")
    local slots, containerInfo = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
    local stacks = {
        [0] = { { itemID = 1, stackCount = 4 }, { itemID = 1, stackCount = 6 },
            { itemID = 2, stackCount = 1, hyperlink = "|Hitem:2::::::37|h" },
            { itemID = 2, stackCount = 2, hyperlink = "|Hitem:2::::::38|h" } },
        [1] = { { itemID = 2, stackCount = 1, hyperlink = "|Hitem:2::::::37|h" } },
        [5] = { { itemID = 1, stackCount = 3 } },
        [6] = { { itemID = 1, stackCount = 50 } },
    }
    C_Container.GetContainerNumSlots = function(bagID) return #(stacks[bagID] or {}) end
    C_Container.GetContainerItemInfo = function(bagID, slot) return stacks[bagID][slot] end
    local shift, refreshes = false, 0
    IsShiftKeyDown = function() return shift end
    GameTooltip.IsTooltipType = function(_, kind) return kind == Enum.TooltipDataType.Item end
    GameTooltip.RefreshDataNextUpdate = function(self)
        refreshes = refreshes + 1
        self.lines = nil
        tooltipCalls[1](self, { id = 1 })
    end
    GameTooltip:Show()
    tooltipEvents:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    local herbPrice = A:PriceOf("1")
    assert(GameTooltip.lines[3][1] == "Vendor ×13" and GameTooltip.lines[3][2] == GetMoneyString(vendorValue * 13))
    assert(GameTooltip.lines[4][1]:find("×13", 1, true) and GameTooltip.lines[4][2] == GetMoneyString(herbPrice * 13),
        "both values include every carried stack, including the reagent bag")
    shift = true
    tooltipEvents:Fire("OnEvent", "MODIFIER_STATE_CHANGED", "LSHIFT")
    assert(GameTooltip.lines[3][2] == GetMoneyString(vendorValue * 13) .. " (" .. GetMoneyString(vendorValue) .. " each)")
    assert(GameTooltip.lines[4][2] == GetMoneyString(herbPrice * 13) .. " (" .. GetMoneyString(herbPrice) .. " each)")
    shift = false
    tooltipEvents:Fire("OnEvent", "MODIFIER_STATE_CHANGED", "LSHIFT")
    assert(GameTooltip.lines[3][2] == GetMoneyString(vendorValue * 13) and refreshes == 3, "releasing Shift restores the same tooltip")
    stacks[5][1].stackCount = 5
    tooltipEvents:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    assert(GameTooltip.lines[3][1] == "Vendor ×15", "bag updates invalidate the quantity cache")
    tip.lines = nil
    tooltipCalls[1](tip, { hyperlink = "|Hitem:2::::::37|h" })
    assert(tip.lines[4][1] == "Auction ×2" and tip.lines[4][2] == GetMoneyString(10000), "auction value counts the exact suffix")
    IsShiftKeyDown = function() return false end
    C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = slots, containerInfo
    GameTooltip:Hide()
    tooltipEvents:Fire("OnEvent", "BAG_UPDATE_DELAYED")
end

A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
assert(buy.stale and sell.stale and cancel.stale)
local completed = A:LastScan()
now = completed + 86400
A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
assert(not A.scan and A.scanTimer.delay == 1, "prices exactly one day old are still fresh")
now = now + 1
runTimers()
local auto = A.scan
assert(auto and A.scanBar:IsShown(), "a stale full scan refreshes from any tab")
A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
assert(A.scan == auto and not A:FullScan(), "only one scan per request")
replicate[1] = { id = 66, count = 1, buyout = 6 }
A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
assert(A:LastScan() == completed and not A:PriceOf("66") and not A.scanBar:IsShown(), "closing discards partial prices")
A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
assert(not A.scan and A:ScanWait() == 900, "the server cooldown also applies to interrupted requests")
assert(not buy.scanButton.enabled and buy.scanButton:GetText() == "Retry in 15:00", "a stopped scan does not claim completion")
buy.scanButton:Fire("OnEnter")
assert(GameTooltip.lines[1][2] == date("%Y-%m-%d %H:%M:%S", completed), "the last successful scan survives an interruption")
assert(GameTooltip.lines[3][1] == "The most recent attempt did not finish.")
buy.scanButton:Fire("OnLeave")
now = now + 900; runTimers()
assert(A.scan and not A.scan.total, "an open auction house retries when the cooldown ends")
replicate = {}
A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
assert(A:LastScan() == now and A.scanBar.label:GetText():find("100%%"), "an empty market completes")
A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
ns.db.auctionScans = nil
A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
assert(A.scan, "the first visit starts a scan without previous prices")
runTimers()
assert(not A.scan and not A:LastScan(), "a timeout never marks prices fresh")
A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
now = now + 900; runTimers()
assert(not A.scan, "a scheduled retry cannot start after leaving the auction house")

-- Sell speed uses local, completed snapshots even with every data provider absent.
do
    C_AuctionHouse.GetReplicateItemTimeLeft = function(index) return replicate[index + 1].band end
    C_AuctionHouse.GetTimeLeftBandInfo = function(band) return ({ [0] = 0, 1800, 7200, 43200 })[band] end
    local function row(id, count, unit, band)
        return { id = id, count = count, buyout = count * unit, band = band }
    end
    local function pace(id)
        tip.lines = nil
        tooltipCalls[1](tip, { id = id, hyperlink = "|Hitem:" .. id .. "|h" })
        for _, line in ipairs(tip.lines or {}) do
            if line[1] == "Est. AH sales" then return line[2] end
        end
    end

    A:RecordPrice("1", 10)
    assert(pace(1) == "Needs two full scans")
    ns.db.auctionScans = { time = { [A:Realm()] = now } }
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
    assert(A.scanTimer and A.scanTimer.delay == 901, "existing prices do not postpone the first sales sample for a day")
    now = now + 901
    runTimers()
    assert(A.scan)
    replicate = { row(1, 13, 10, 1), row(1, 8, 10, 0), row(1, 4, 20, 2), row(2, 4, 5000, 3), row(3, 5, 12, 0) }
    A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
    assert(pace(1) == "Waiting for another full scan" and A.scanTimer.delay == 901)
    local first = now
    now = now + 901
    runTimers()
    assert(A.scan, "the second sample is requested after the normal cooldown")
    replicate = { row(1, 10, 10, 1), row(2, 4, 5000, 3), row(4, 2, 15, 2) }
    A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
    assert(pace(1) == "~288/day · fast", "expired and higher-priced losses are excluded")
    assert(pace(2) == "None seen in scans", "unchanged listings do not imply a sale")
    assert(pace(3) == "No recent estimate", "expired-only items have no measured rate")
    assert(A.scanTimer.delay > 900, "a completed pair returns to daily auto scans")

    now = now + 900
    assert(A:FullScan())
    replicate = { row(1, 4, 10, 1), { count = 3, buyout = 30, band = 1 } }
    A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
    assert(pace(1) == "~288/day · fast", "an incomplete snapshot cannot replace a measured rate")
    local faction = UnitFactionGroup
    UnitFactionGroup = function() return "Alliance" end
    A:RecordPrice("1", 10)
    assert(pace(1) == "Needs two full scans", "measurements never cross factions")
    UnitFactionGroup = faction
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
    now = first + 86400 * 8
    assert(pace(1) == "No recent estimate", "old measurements stop appearing")
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
    assert(A.scan)
    replicate = { row(1, 2, 10, 1), row(75, 50, 100, 2) }
    A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
    assert(pace(1) == "Waiting for another full scan", "a distant pair cannot be used to estimate new sales")

    A:PriceDB()["1"] = nil
    function GetCurrentRegion() return 1 end
    ns.AuctionSnapshot = { ["us/normal/horde"] = {
        time = now + 10, items = { [1] = { 70, 25, 20, 50, 24, 22 } },
    } }
    now = now + 10
    local function tipValue(label)
        tip.lines = nil
        tooltipCalls[1](tip, { id = 1, hyperlink = "|Hitem:1|h" })
        for _, line in ipairs(tip.lines or {}) do
            if line[1] == label then return line[2] end
        end
    end
    assert(A:PriceOf("1") == 70, "the newer market snapshot supplies the price outside the auction house")
    assert(tipValue("Est. AH sales (24h)") == "25 estimated (20 confirmed)")
    assert(tipValue("Stock turnover") == "~50% · steady")
    assert(A:SellPace({ id = "1" }) == "~25 sold · 24h observed · steady")
    assert(tipValue("Recent sales average") == "~22/day")
    assert(not A:PriceOf("1:5"), "an aggregated snapshot cannot price a suffix")

    now = now + 901
    assert(A:FullScan())
    replicate = { row(1, 1, 63, 1), row(75, 50, 120, 2) }
    A.listener:Fire("OnEvent", "REPLICATE_ITEM_LIST_UPDATE")
    assert(A:PriceOf("1") == 63, "a newer full scan wins over the hourly price")
    assert(tipValue("Est. AH sales") == "Limited scan data", "one missing unit cannot justify a daily projection")
    assert(tipValue("Last scan pair") and tipValue("Market estimate (24h)") == "25",
        "keep a day's market context separate from the short local pair")
    assert(A:SellPace({ id = "1" }) == "Scan pair ~1 in 15m · Market ~25/24h")
    assert(pace(75) == "None seen in scans", "a relisted stack at a higher price is not fifty sales")
    ns.AuctionSnapshot["us/normal/horde"].time = now + 1
    now = now + 1
    assert(A:PriceOf("1") == 70 and tipValue("Est. AH sales (24h)"), "a newer API sample wins again")

    local previousFaction = UnitFactionGroup
    UnitFactionGroup = function() return "Alliance" end
    assert(not tipValue("Est. AH sales (24h)"), "the snapshot cannot cross factions")
    UnitFactionGroup = previousFaction
    now = now + 6 * 3600
    assert(A:PriceOf("1") == 63 and not tipValue("Est. AH sales (24h)"), "stale snapshots leave local data usable")
    assert(A:SyncStatus():find("expired"), "an old file is visible in settings")

    -- Forever returns an empty realm name. Game rules identify the regional
    -- house even if the player has never visited a city on this character.
    local oldName = GetRealmName
    GetRealmName = function() return "" end
    assert(not A:MarketSnapshot(), "missing realm information cannot silently pick Normal")
    local flags = {}
    Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
    C_GameRules = { IsGameRuleActive = function(rule) return flags[rule] == true end }
    local normal = { time = now, count = 3, pages = {
        [0] = "1,30,12,8,4,23,-2," .. (now - 7200) .. ";2,104,-1,-1,0,0,-1,-1;",
        [1] = "129,70,0,-1,0,3,-1,-1;",
    } }
    ns.AuctionSnapshot = { ["us/normal/horde"] = normal }
    A:SelectMarket()
    assert(A:Realm() == "us/normal/horde" and A:PriceOf("1") == 30)
    assert(not normal.pages[0] and normal.pages[1] and normal.items[2] and not normal.items[129])
    assert(A:SyncStatus():find("3 items") and A:SellPace({ id = "1" }) == "~12 sold · 23h observed · fast")
    assert(tipValue("auctionhouse.tk.gg"):find("23/24h observed"))
    assert(tipValue("Recent sales average") == "<1/day")
    assert(tipValue("Last estimated sale") == "2h ago" and tipValue("Stock turnover") == "~300% · fast")
    assert(not A:SellPace({ id = "2" }), "no measured hours is different from observing zero sales")
    assert(A:SellPace({ id = "129" }) == "~0 sold · 3h observed", "sparse data cannot imply a daily pace")
    assert(A:SellPace({ id = "1:-3" }):find("all variants") and not A:PriceOf("1:-3"))
    A:RecordPrice("1", 31)
    assert(A:PriceOf("1") == 31, "an in-game observation wins on a timestamp tie")
    A:RecordListings("1", {}, false)
    assert(A:PriceOf("1") == 31, "an incomplete result cannot retire a known price")
    A:RecordListings("1", {}, true)
    assert(not A:PriceOf("1") and #A:History("1") == 1, "an empty market clears the quote but preserves history")
    A:RecordListings("1", { { price = 0 }, { price = 42 } })
    assert(A:PriceOf("1") == 42 and A:Cheapest({{price = 0}, {price = 42}}) == 42,
        "bid-only listings cannot set a zero buyout")
    now = now + 1
    A:FinishScan(false)
    replicate = { row(2, 1, 52, 1), { count = 2, buyout = 8 } }
    assert(A:FullScan())
    A:ScanEvent("REPLICATE_ITEM_LIST_UPDATE")
    assert(A:PriceOf("1") == 42 and A:PriceOf("2") == 52 and A:PriceOf("129") == 70,
        "an incomplete scan updates readable prices without erasing other quotes")
    assert(not A:LastScan() and A:ScanWait() == 900, "an incomplete scan observes the cooldown without claiming completion")
    now = now + 901
    replicate = { row(2, 1, 51, 1) }
    assert(A:FullScan())
    A:ScanEvent("REPLICATE_ITEM_LIST_UPDATE")
    assert(not A:PriceOf("1") and not A:PriceOf("129") and #A:History("1") == 1,
        "a newer complete scan retires missing listings without erasing price history")
    normal.time = now + 120
    assert(not A:MarketSnapshot(), "future snapshot rejected")
    flags[1] = true
    A:SelectMarket()
    assert(A:Realm() == "us/pvp/horde" and not A:PriceOf("2") and not A:LastScan())
    flags[2] = true
    A:SelectMarket()
    assert(A:Realm() == "us/rppvp/horde")
    flags[1] = false
    GetCurrentRegion = function() return 3 end
    A:SelectMarket()
    assert(A:Realm() == "eu/rp/horde")
    flags[3] = true
    A:SelectMarket()
    assert(A:Realm() == "eu/hardcore/horde")
    GetRealmName, C_GameRules, Enum.GameRule = oldName, nil, nil
    ns.AuctionSnapshot, GetCurrentRegion = nil, nil
    A:SelectMarket()
end
AuctionHouseFrame:SetDisplayMode({ "BrowseResultsFrame" })

---------------------------------------------------------------------------
-- Marking keys: Alt + right-click unless the Auction House page picks others
---------------------------------------------------------------------------
do
    local shiftDown, shift = false, IsShiftKeyDown
    IsShiftKeyDown = function() return shiftDown end
    altDown, controlDown = true, false
    assert(A:MarkModifier() == "ALT" and A:AuctionMarkClick("RightButton") and not A:AuctionMarkClick("LeftButton"),
        "Alt + right-click marks by default")
    controlDown = true
    assert(not A:AuctionMarkClick("RightButton"), "Ctrl-Alt is not Alt")
    ns.db.auctionMarkModifier = "CTRL-ALT"
    assert(A:AuctionMarkClick("RightButton") and A:MarkModifierName() == "Ctrl-Alt", "the chosen keys mark instead")
    controlDown = false
    assert(not A:AuctionMarkClick("RightButton"), "and Alt alone no longer does")
    ns.db.auctionMarkModifier, altDown, shiftDown = "SHIFT", false, true
    assert(A:AuctionMarkClick("RightButton"), "any listed keys work")
    ns.db.auctionMarkModifier = "MOUSE4"
    assert(A:MarkModifier() == "ALT" and not A:AuctionMarkClick("RightButton"), "an unknown saved choice falls back to Alt")
    ns.db.auctionMarkModifier, shiftDown = nil, false
    IsShiftKeyDown = shift
end

---------------------------------------------------------------------------
-- Persistent auction marks
---------------------------------------------------------------------------
do
    local savedBag, savedListings = bag, herbRows
    local variant = key(2, 37)
    variant.itemLevel = 40
    bag = {
        { itemID = 1, itemName = "Herb", stackCount = 4, key = herb, guid = "newH" },
        { itemID = 2, itemName = "Sword", stackCount = 1, key = sword, guid = "baseS" },
        { itemID = 2, itemName = "Sword", stackCount = 1, key = variant, guid = "highS" },
        { itemID = 3, itemName = "Ore", stackCount = 20, key = ore, guid = "newO" },
    }
    local stock = widget("Frame")
    local function bagButton(slot, bagID, parent)
        local frame = widget("ItemButton", parent)
        function frame:GetSlotAndBagID() return slot, bagID or 0 end
        return frame
    end
    local liveHerb, liveSword = bagButton(1, 0, stock), bagButton(3)
    function stock:EnumerateValidItems() return ipairs({ liveHerb }) end
    function ContainerFrameUtil_EnumerateContainerFrames() return ipairs({ stock }) end
    local function mouseEvent(name, button)
        assert(A.listener.registered[name])
        A.listener:Fire("OnEvent", name, button)
    end
    local function bagClick(frame, button)
        mouseFocus = widget("Frame", frame)
        mouseEvent("GLOBAL_MOUSE_DOWN", button)
        mouseEvent("GLOBAL_MOUSE_UP", button)
        runTimers()
    end
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
    altDown, controlDown = true, true
    bagClick(liveHerb, "RightButton")
    controlDown = false
    bagClick(liveHerb, "LeftButton")
    bagClick(bagButton(1, 6), "RightButton")
    bagClick(widget("Button"), "RightButton")
    combat = true
    bagClick(liveHerb, "RightButton")
    combat = false
    mouseFocus = liveHerb
    mouseEvent("GLOBAL_MOUSE_DOWN", "RightButton")
    bag[1].guid = "moved-before-release"
    mouseEvent("GLOBAL_MOUSE_UP", "RightButton")
    assert(not A:AuctionMarks(), "only Alt-right-click in a carried bag toggles an auction mark")
    bagClick(liveHerb, "RightButton")
    bagClick(liveSword, "RightButton")
    altDown = false
    assert(A:IsAuctionMarked(herb) and A:IsAuctionMarked(variant) and not A:IsAuctionMarked(sword),
        "marks distinguish auction variants")
    local badge = auctionBadge.create(liveSword)
    assert(auctionBadge.id == "miniqol_auction_mark" and auctionBadge.update(badge, { itemID = 2 })
        and not auctionBadge.update(badge, { itemID = 3 }) and baganatorRefreshes == 2,
        "Baganator refreshes the badge against the current item in the live slot")
    local stockBadge = assert(liveHerb.children[#liveHerb.children])
    assert(stockBadge:IsShown() and stockBadge.children[1]:GetText() == "AH")
    playerKey = "alt@Forever"
    assert(not A:IsAuctionMarked(herb))
    playerKey = "test@Forever"
    GameTooltip:SetBagItem(0, 1)
    assert(GameTooltip.lines[3][1] == "Marked for auction")

    herbRows = { { unitPrice = 1000, quantity = 15 } }
    local settings = A:Pricing()
    local oldMode, oldPercent, oldDuration = settings.mode, settings.percent, settings.duration
    settings.mode, settings.percent, settings.duration = "percent", 10, 1
    bag[1].guid = "replacementH"
    tabs:SetSelected("OtherAddon")
    local before = #calls
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
    runTimers()
    assert(sell:IsVisible() and sell.markedOnly and #sell.bagRows == 2 and sell.item.guid == "replacementH",
        "opening prepares marks for future copies without including unmarked variants or items")
    event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
    assert(sell.money:GetValue() == 900 and sell.duration == 1 and sell.qty:GetNumber() == 4)
    for i = before + 1, #calls do assert(not calls[i][1]:find("^post "), "opening never posts") end

    local posts = #A:Postings("1")
    click(sell.post)
    assert(last("confirm commodity")[6] == 900 and not sell.post:IsEnabled() and #A:Postings("1") == posts)
    AuctionHouseFrame:SetDialogOverlayShown(false)
    assert(not sell.pendingMarked and sell.post:IsEnabled() and #A:Postings("1") == posts,
        "cancelling the stock confirmation keeps the same listing ready to review")
    click(sell.post)
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_AUCTION_CREATED", 448)
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    assert(sell.pendingMarked and sell.item.key == herb, "wait for the bags to reflect the post")
    bag[1] = nil
    AuctionHouseFrame:SetDialogOverlayShown(false)
    A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
    assert(not stockBadge:IsShown(), "the bag badge clears when the slot is emptied")
    assert(not sell.pendingMarked and sell.item.key == variant and #A:Postings("1") == posts + 1)
    assert(A:IsAuctionMarked(herb), "successful posting leaves the mark in place")
    event(sell, "ITEM_SEARCH_RESULTS_UPDATED", variant)
    click(sell.skip)
    assert(not sell.item and A:IsAuctionMarked(variant), "skipping leaves the persistent mark in place")
    click(sell.marked)
    assert(not sell.markedOnly and sell:FindRow("2:37") and sell:FindRow("2:37@40"))
    for _, row in ipairs(rows(sell.bags)) do
        if row.data and row.data.key == variant then
            row:Click("RightButton")
            pick(lastMenu, "Remove auction mark")
            break
        end
    end
    assert(not A:IsAuctionMarked(variant) and not auctionBadge.update(badge, { itemID = 2 }))
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
    tabs:SetSelected("OtherAddon")
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_SHOW")
    runTimers()
    assert(not sell:IsVisible(), "marks with no carried copies leave the opening tab alone")
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
    settings.mode, settings.percent, settings.duration = oldMode, oldPercent, oldDuration
    bag, herbRows = savedBag, savedListings
    ContainerFrameUtil_EnumerateContainerFrames, mouseFocus = nil, nil
end
---------------------------------------------------------------------------
-- Right-hand categories, Gearwise filtering and percentage sorting
---------------------------------------------------------------------------
do
    local savedResults, savedListings = results, swordRows
    local stronger, weaker, waiting = key(2, 41), key(2, 42), key(2, 43)
    local scores = {
        [37] = { status = "upgrade", percent = 8 },
        [41] = { status = "upgrade", percent = 15 },
        [42] = { status = "downgrade", percent = -10 },
        [43] = { status = "upgrade", percent = 25 },
    }
    local function link(suffix) return ("|Hitem:2::::::%d|h[Sword]|h"):format(suffix) end
    local hasSample, requested = false, false
    C_AuctionHouse.GetItemKeySampleLink = function(k)
        if k == waiting and not hasSample then return end
        return link(k.itemSuffix)
    end
    Gearwise = {
        profile = {}, revision = 1, Items = { Request = function() requested = true end },
        Compare = {
            MayFit = function(_, id) return id == 2 end,
            Get = function(_, sample) return scores[tonumber(sample:match(":(%d+)|h"))] end,
        },
        Invalidate = function(self) self.revision = self.revision + 1 end,
    }
    results = {
        { itemKey = sword, minPrice = 100, totalQuantity = 4 },
        { itemKey = weaker, minPrice = 140, totalQuantity = 3 },
        { itemKey = stronger, minPrice = 180, totalQuantity = 2 },
        { itemKey = waiting, minPrice = 200, totalQuantity = 1 },
        { itemKey = herb, minPrice = 210, totalQuantity = 5 },
    }
    buy.filters = A:SearchSpec()
    buy.search:SetText("")
    tabs:SetSelected("MiniQoLBuy")
    assert(not buy.shopping:IsShown() and buy.categories:GetParent().points.TOPRIGHT.rel == buy.body)
    click(buy.shoppingButton)
    assert(buy.shopping:IsShown() and buy.leftTabs[1]:GetParent() == buy.shopping)
    click(buy.shopping.close)
    rows(buy.categories)[2]:Click()
    event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(buy.current.path[1] == 1 and rows(buy.categories)[3].data.name == "Cloth", "a category click browses and expands its children")
    rows(buy.categories)[3]:Click()
    event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    rows(buy.categories)[4]:Click()
    assert(last("browse")[2].itemClassFilters == slotFilters, "a category leaf uses the stock server filters")
    event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(visibleRows(buy.results) == 5, "ordinary browsing keeps all matching results")
    buy.results.headers[5]:Click()
    assert(buy.results.shown[1].key == stronger and rows(buy.results)[1].cells[5].text:GetText() == "+15.0%")
    buy.results.headers[5]:Click()
    assert(buy.results.shown[1].key == weaker, "the percentage heading toggles numeric sort direction")

    click(buy.filterButton)
    click(buy.filterDialog.upgrades)
    choose(buy.filterDialog.sort, "Highest upgrade %")
    click(buy.filterDialog.apply)
    assert(last("browse")[2].sorts[1].sortOrder == Enum.AuctionHouseSortOrder.Price)
    assert(buy.current.upgradesOnly and A:DescribeSearch(buy.current, true):find("Gearwise upgrades"))
    event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(visibleRows(buy.results) == 2 and buy.results.shown[1].key == stronger and requested)
    hasSample = true
    event(buy, "ITEM_DATA_LOAD_RESULT", 2, true)
    runTimers()
    assert(visibleRows(buy.results) == 3 and buy.results.shown[1].key == waiting, "late gear data refreshes the filtered ranking")
    scores[43] = { status = "equal", percent = 0 }
    Gearwise:Invalidate()
    runTimers()
    assert(visibleRows(buy.results) == 2 and buy.results.shown[1].key == stronger, "equipment or build changes refresh gear advice")

    swordRows = {
        { auctionID = 70, buyoutAmount = 1000, quantity = 1, itemLink = link(42) },
        { auctionID = 71, buyoutAmount = 1280, quantity = 1, itemLink = link(41) },
        { auctionID = 72, buyoutAmount = 800, quantity = 1, itemLink = link(37) },
    }
    rows(buy.results)[1]:Click()
    event(buy, "ITEM_SEARCH_RESULTS_UPDATED", stronger)
    assert(visibleRows(buy.auctions) == 2 and buy.auctions.shown[1].id == 71, "individual listings use their real item links")
    results, swordRows = savedResults, savedListings
    Gearwise, C_AuctionHouse.GetItemKeySampleLink = nil, nil
    buy.filters = A:SearchSpec()
    A.listener:Fire("OnEvent", "AUCTION_HOUSE_CLOSED")
end
print("Auction tabs: buying, categories, Gearwise upgrades, shopping lists, selling, auction marks, cancelling, full scans, history and tooltips passed")

---------------------------------------------------------------------------
-- Layout dump for previews
---------------------------------------------------------------------------
if not dumpPath then return end
local rects = {}
local function anchorPos(rect, point)
    local x = point:find("LEFT") and rect.l or point:find("RIGHT") and rect.r or (rect.l + rect.r) / 2
    local y = point:find("TOP") and rect.t or point:find("BOTTOM") and rect.b or (rect.t + rect.b) / 2
    return x, y
end
local naturalHeight = { FontString = 12, Button = 22, EditBox = 20, CheckButton = 24, DropdownButton = 26 }
local function rectOf(w, depth)
    if w == AuctionHouseFrame then return { l = 0, t = 0, r = 800, b = -538 } end
    if rects[w] ~= nil then return rects[w] or nil end
    if (depth or 0) > 60 or not next(w.points) then rects[w] = false; return nil end
    local l, r, t, b, cx, cy
    for point, p in pairs(w.points) do
        local rel = p.rel and rectOf(p.rel, (depth or 0) + 1)
        if rel then
            local x, y = anchorPos(rel, p.relPoint)
            x, y = x + p.x, y + p.y
            if point:find("LEFT") then l = x elseif point:find("RIGHT") then r = x else cx = x end
            if point:find("TOP") then t = y elseif point:find("BOTTOM") then b = y else cy = y end
        end
    end
    local width = w.w or (w.kind == "FontString" and w:GetStringWidth()) or 0
    local height = w.h or naturalHeight[w.kind] or 0
    if w.kind == "FontString" and w.font and w.font:find("Large") then height = 16 end
    if not l and not r and cx then l, r = cx - width / 2, cx + width / 2 end
    if l and not r then r = l + width elseif r and not l then l = r - width end
    if not t and not b and cy then t, b = cy + height / 2, cy - height / 2 end
    if t and not b then b = t - height elseif b and not t then t = b + height end
    if not (l and r and t and b) then rects[w] = false; return nil end
    rects[w] = { l = l, r = r, t = t, b = b }
    return rects[w]
end
local function json(v)
    local kind = type(v)
    if kind == "table" then
        if #v > 0 or next(v) == nil then
            local parts = {}
            for i, x in ipairs(v) do parts[i] = json(x) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = json(tostring(k)) .. ":" .. json(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif kind == "string" then
        return '"' .. v:gsub('[%c"\\]', function(ch) return ("\\u%04x"):format(ch:byte()) end) .. '"'
    elseif kind == "number" or kind == "boolean" then return tostring(v) end
    return "null"
end
local function dump(name)
    rects = {}
    -- Real widths for the tables once their frames are placed.
    for _, w in ipairs(all) do
        if w.columns and w.Layout and w:IsVisible() then
            local rect = rectOf(w)
            if rect then w:Layout(rect.r - rect.l) end
        end
    end
    rects = {}
    local out = {}
    for i, w in ipairs(all) do
        if w:IsVisible() and w.kind ~= "GameTooltip" then
            local rect = rectOf(w)
            local inAH = false
            local p = w
            while p do if p == AuctionHouseFrame then inAH = true end; p = p.parent end
            if rect and inAH then
                local depth, strata, clip, q = 0, nil, nil, w.parent
                while q do
                    depth = depth + 1
                    strata = strata or q.strata
                    if not clip and q.template == "WowScrollBoxList" then clip = rectOf(q) end
                    q = q.parent
                end
                strata = w.strata or strata
                out[#out + 1] = { i = i, kind = w.kind, template = w.template, atlas = w.atlas, file = w.file,
                    depth = depth, strata = strata, clip = clip, layer = w.layer, selected = w.selected, sized = w.w ~= nil,
                    text = w.text, font = w.font, color = w.color, textColor = w.textColor, vertex = w.vertex,
                    justify = w.justify, checked = w.checked, enabled = w.enabled, layout = w.layout,
                    l = rect.l, r = rect.r, t = rect.t, b = rect.b }
            end
        end
    end
    return out
end
local snapshots = {}
tabs:SetSelected("MiniQoLBuy")
buy:Search(A:SearchSpec("Linen"))
results = { { itemKey = herb, minPrice = 1234, totalQuantity = 341 }, { itemKey = sword, minPrice = 459900, totalQuantity = 2 },
    { itemKey = ore, minPrice = 2550, totalQuantity = 80 } }
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
snapshots.buy = dump()
rows(buy.results)[1]:Click()
event(buy, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
type_(buy.qty, "12")
snapshots.item = dump()
tabs:SetSelected("MiniQoLSell")
bag[1] = { itemName = "Herb", stackCount = 4, key = herb, guid = "H1", iconFileID = 11 }
A.listener:Fire("OnEvent", "BAG_UPDATE_DELAYED")
rows(sell.bags)[2]:Click()
event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
snapshots.sell = dump()
tabs:SetSelected("MiniQoLCancel")
event(cancel, "OWNED_AUCTIONS_UPDATED")
snapshots.cancel = dump()
A:OpenSettings(AuctionHouseFrame)
snapshots.settings = dump()
A.settingsDialogs[AuctionHouseFrame]:Hide()
tabs:SetSelected("MiniQoLBuy")
A:OpenFilters(buy)
snapshots.filters = dump()
local file = assert(io.open(dumpPath, "w"))
file:write(json(snapshots))
file:close()
