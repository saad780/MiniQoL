local root = ...
strmatch = string.match
local noop = function() end
local Frame = {}
local function widget(parent)
    return setmetatable({ parent = parent, scripts = {}, registered = {}, shown = true, enabled = true }, {__index = Frame})
end
function CreateFrame(_, _, parent) return widget(parent) end
function Frame:CreateFontString() return widget(self) end
function Frame:CreateTexture() return widget(self) end
function Frame:SetScript(key, f) self.scripts[key] = f end
function Frame:SetShown(value)
    if self.shown == value then return end
    self.shown = value
    local f = self.scripts[value and "OnShow" or "OnHide"]
    if f then f(self) end
end
function Frame:Hide() self:SetShown(false) end
function Frame:Show() self:SetShown(true) end
function Frame:SetText(value)
    self.text = tostring(value)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Frame:GetText() return self.text or "" end
function Frame:GetNumber() return tonumber(self.text) or 0 end
function Frame:GetUnboundedStringWidth() return #self:GetText() * 6 end
function Frame:SetEnabled(b) assert(type(b) == "boolean"); self.enabled = b end
function Frame:IsEnabled() return self.enabled end
function Frame:IsObjectType(t) return t == "Frame" end
function Frame:RegisterEvent(e) self.registered[e] = true end
function Frame:UnregisterAllEvents() self.registered = {} end
for _, name in ipairs({"SetPoint","SetWidth","SetSize","SetWordWrap","SetNumeric","SetAutoFocus","SetMaxLetters",
    "SetJustifyH","SetTexture","SetHighlightTexture","SetBackdropColor","EnableMouseWheel","SetHitRectInsets",
    "ClearFocus","SetPrimary"}) do Frame[name] = noop end
function Mixin(obj, mix) for k, v in pairs(mix) do obj[k] = v end; return obj end
function hooksecurefunc(obj, name, hook)
    local orig = obj[name]
    obj[name] = function(...) orig(...); hook(...) end
end
PanelTemplates_TabResize, PanelTemplates_DeselectTab, PanelTemplates_SelectTab = noop, noop, noop
FrameUtil = {
    RegisterFrameForEvents = function(f, events) for _, e in ipairs(events) do f:RegisterEvent(e) end end,
    UnregisterFrameForEvents = function(f) f:UnregisterAllEvents() end,
}
local timers = {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local ns = { db = {}, Theme = { Color = noop, Chrome = noop,
    Button = function(_, p, s, w, h, fn) local b = widget(p); b:SetText(s); b:SetScript("OnClick", fn); return b end,
    Text = function(_, p, s) local t = widget(p); t:SetText(s); return t end } }
Enum = { AuctionHouseSortOrder = {Price = 0, Buyout = 1}, BagIndex = {ReagentBag = 5},
    ItemCommodityStatus = {Unknown = 0, Item = 1, Commodity = 2}, PlayerInteractionType = {Auctioneer = 5} }
AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE = "2 hours", "8 hours", "24 hours"
BACKPACK_CONTAINER = 0
GetMoneyString = tostring
local cash = 90000
function GetMoney() return cash end
function GetCVar() return "3" end
function UnitGUID() return "my-character" end
AuctionHouseUtil = {SanitizeAuctionHousePrice = math.ceil, GetErrorText = tostring}
local function key(id, suffix) return {itemID = id, itemLevel = 0, itemSuffix = suffix or 0, battlePetSpeciesID = 0} end
local herb, sword, other = key(1), key(2, 37), key(2, 38)
local herbRows = {{unitPrice=12, quantity=5, numOwnerItems=2}, {unitPrice=20, quantity=6, numOwnerItems=0}}
local swordRows = {{auctionID=70, buyoutAmount=1000, quantity=1, containsAccountItem=true},
    {auctionID=71, buyoutAmount=1280, quantity=2}, {auctionID=72, minBid=800, quantity=1}}
local bag = {{itemName="Herb", stackCount=4, key=herb, guid="H"}, {itemName="Sword", stackCount=1, key=sword, guid="S"}}
ItemLocation = {CreateFromBagAndSlot = function(_, b, s) return {bag=b, slot=s} end}
C_Item = {
    DoesItemExist = function(loc) return bag[loc.slot] ~= nil end,
    GetItemGUID = function(loc) return bag[loc.slot].guid end,
}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
    GetContainerItemInfo = function(b, s) return bag[s] end,
}
local ready, cached, full, copper = true, true, true, true
local calls, results = {}, {{itemKey=herb, minPrice=12, totalQuantity=11}, {itemKey=sword, minPrice=800, totalQuantity=4}}
local function record(name) return function(...) calls[#calls+1] = {name, ...} end end
C_AuctionHouse = {
    GetItemKeyInfo = function(k) if cached then return {itemName=k.itemID == 1 and "Herb" or "Sword", isCommodity=k.itemID == 1} end end,
    IsThrottledMessageSystemReady = function() return ready end,
    GetBrowseResults = function() return results end, HasFullBrowseResults = function() return full end,
    SendBrowseQuery = record("browse"), RequestMoreBrowseResults = record("more browse"),
    SendSearchQuery = record("search"), RequestMoreCommoditySearchResults = record("more commodity"),
    HasFullItemSearchResults = function() return true end, HasFullCommoditySearchResults = function() return full end,
    GetNumCommoditySearchResults = function() return #herbRows end,
    GetCommoditySearchResultInfo = function(_, i) return herbRows[i] end,
    GetNumItemSearchResults = function() return #swordRows end, GetItemSearchResultInfo = function(_, i) return swordRows[i] end,
    GetItemKeyFromItem = function(loc) return bag[loc.slot].key end,
    GetItemCommodityStatus = function(loc) return bag[loc.slot].key.itemID == 1 and 2 or 1 end,
    IsSellItemValid = function(loc) return not bag[loc.slot].bound end,
    GetAvailablePostCount = function(loc) return bag[loc.slot].stackCount end,
    SupportsCopperValues = function() return copper end,
    CalculateItemDeposit = function() return 5 end, CalculateCommodityDeposit = function(_, d, q) return d * q end,
    PostItem = function(...) record("post item")(...); return true end,
    PostCommodity = function(...) record("post commodity")(...); return true end,
}
local function loadAddon(file) assert(loadfile(root .. "/" .. file))("MiniQoL", ns) end
loadAddon("Vendor/LibAHTab/LibStub.lua")
loadAddon("Vendor/LibAHTab/LibAHTab.lua")
loadAddon("Auctions/Market.lua")
loadAddon("Auctions/Tabs.lua")
local A = ns.Auctions
A:Start()
assert(not A.attached)
local function cachePost(name)
    return function(self, ...) self.pendingPost = {...}; record(name)(self, ...) end
end
AuctionHouseFrame = { Tabs = {widget(), widget(), widget()}, SetDisplayMode = noop, SetTitle = noop, SetDialogOverlayShown = noop,
    StartCommoditiesPurchase = record("quote"), StartItemBuyout = record("buyout"), StartItemBid = record("bid"),
    ItemSellFrame = { CachePendingPost = cachePost("confirm item") }, CommoditiesSellFrame = {CachePendingPost = cachePost("confirm commodity")} }
local tabs = LibStub("LibAHTab-1-0")
tabs:CreateTab("OtherAddon", widget(), "Other")
A.listener.scripts.OnEvent(nil, "ADDON_LOADED", "Blizzard_AuctionHouseUI")
A:Attach()
assert(#AuctionHouseFrame.Tabs == 3 and #tabs.internalState.Tabs == 3)
local buy, sell = tabs:GetButton("MiniQoLBuy").frameRef, tabs:GetButton("MiniQoLSell").frameRef
local function click(b) assert(b:IsEnabled()); b.scripts.OnClick(b) end
local function event(f, e, ...) assert(f.registered[e]); f:Event(e, ...) end
local function last(name) local c = calls[#calls]; assert(c[1] == name, tostring(c[1])); return c end
tabs:SetSelected("MiniQoLBuy")
buy.search:SetText("  Herbs  "); click(buy.save); assert(A:Saved()[1] == "Herbs")
assert(A:SavedIndex("HERBS") == 1)
ready = false
click(buy.go)
assert(#calls == 0 and not buy.action:IsEnabled())
local expired = timers[#timers]
ready = true
event(buy, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(last("browse")[2].searchString == "Herbs")
full = false
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(buy.left.more)
buy.left.more()
last("more browse")
full = true
event(buy, "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
cached = false
click(buy.left.rows[1])
assert(not buy.request.sent)
cached = true
event(buy, "ITEM_KEY_ITEM_INFO_RECEIVED", 1)
assert(last("search")[2] == herb)
expired()
assert(buy.request.sent)
event(buy, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
buy.qty:SetText("5")
assert(buy.quote == 76)
herbRows[2].unitPrice = 21
local before = #calls
click(buy.action)
assert(#calls == before and buy.quote == 78, "price changed before confirmation")
click(buy.action)
local c = last("quote")
assert(c[3] == 1 and c[4] == 5 and c[6] == 78)
buy.qty:SetText("10"); assert(not buy.action:IsEnabled())
click(buy.left.rows[2])
event(buy, "ITEM_SEARCH_RESULTS_UPDATED", other)
assert(not buy.live, "unrelated suffix reply")
event(buy, "ITEM_SEARCH_RESULTS_UPDATED", sword)
click(buy.market.rows[1]); assert(not buy.action:IsEnabled(), "own auction")
click(buy.market.rows[2]); click(buy.action); assert(last("buyout")[3] == 71)
click(buy.market.rows[3]); click(buy.action); assert(last("bid")[3] == 72)
click(buy.market.rows[2])
swordRows[2].auctionID = 99
before = #calls
click(buy.action)
assert(#calls == before and not buy.action:IsEnabled(), "same price, different auction")

tabs:SetSelected("MiniQoLSell")
assert(not buy.shown and not next(buy.registered))
sell.search:SetText("sw"); assert(#sell.left.data == 1)
click(sell.left.rows[1])
event(sell, "ITEM_SEARCH_RESULTS_UPDATED", sword)
click(sell.match)
assert(sell:Price() == 1000 and sell.action.enabled)
bag[2].guid = "replacement"
before = #calls
click(sell.action)
assert(#calls == before and not sell.item, "bag slot reused before the click")
click(sell.left.rows[1]); event(sell, "ITEM_SEARCH_RESULTS_UPDATED", sword)
click(sell.market.rows[2]); click(sell.action)
c = calls[#calls-1]
assert(c[1] == "post item" and c[4] == 1 and c[5] == nil and c[6] == 1280)
last("confirm item")
assert(AuctionHouseFrame.ItemSellFrame.pendingPost)
AuctionHouseFrame:SetDialogOverlayShown(false)
assert(not AuctionHouseFrame.ItemSellFrame.pendingPost, "dismissed warning cannot confirm an old sale")
assert(not sell.action.enabled, "double click cannot repost")
sell.search:SetText("her"); click(sell.left.rows[1])
event(sell, "COMMODITY_SEARCH_RESULTS_UPDATED", 1)
click(sell.match)
sell.qty:SetText("5"); assert(not sell.action.enabled)
click(sell.all); assert(sell.qty:GetNumber() == 4); click(sell.length)
assert(sell.duration == 1)
cash = 3; event(sell, "PLAYER_MONEY"); assert(not sell.action.enabled)
cash = 1000; event(sell, "PLAYER_MONEY"); click(sell.action)
c = calls[#calls-1]
assert(c[1] == "post commodity" and c[3] == 1 and c[4] == 4 and c[5] == 12)
last("confirm commodity")
local otherPost = {}
AuctionHouseFrame.CommoditiesSellFrame.pendingPost = otherPost
AuctionHouseFrame:SetDialogOverlayShown(false)
assert(AuctionHouseFrame.CommoditiesSellFrame.pendingPost == otherPost, "keep a newer posting from the stock UI")
ready = false
click(sell.left.rows[1])
local pending = timers[#timers]
tabs:SetSelected("OtherAddon")
assert(not sell.shown and not next(sell.registered))
pending()
ready = true
tabs:SetSelected("MiniQoLBuy")
assert(#buy.left.data == 1 and buy.left.data[1].saved, "saved search survives visits")
click(buy.left.rows[1])
event(buy, "AUCTION_HOUSE_BROWSE_FAILURE")
assert(not buy.request and buy.go.enabled)
click(buy.save); assert(#A:Saved() == 0)
AuctionHouseFrame:SetDisplayMode({"BrowseResultsFrame"})
assert(not buy.shown and not sell.shown)
print("Auction tabs, shared tab lifecycle, live queries, listings, quotes, exact bag sales and confirmations passed")
