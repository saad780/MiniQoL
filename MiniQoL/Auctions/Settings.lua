local _, ns = ...
local A, UI = ns.Auctions, ns.Auctions.UI
---------------------------------------------------------------------------
-- Settings window
---------------------------------------------------------------------------
-- Every choice applies at once. Each undercut rule carries its own box, and
-- typing in a box picks that rule, so a percentage can never sit unused.
local function settingsDialog(owner)
    local f = UI.Dialog(owner, "Auction settings", 500, 470)
    local X = 26
    local y = -52
    local function heading(text)
        local fs = UI.Text(f, "GameFontNormal", text)
        fs:SetPoint("TOPLEFT", X, y)
        y = y - 22
        return fs
    end
    local function changed()
        f:Paint()
        A:SettingsChanged()
    end

    heading("When others are selling the item")
    f.modes = {}
    local function mode(key, text)
        local b = UI.Check(f, text, function() A:Pricing().mode = key; changed() end, true)
        b:SetPoint("TOPLEFT", X + 4, y)
        f.modes[key] = b
        y = y - 26
        return b
    end
    mode("match", "Match the lowest buyout")
    local percent = mode("percent", "Undercut by")
    f.percent = UI.Input(f, 36, 2)
    f.percent:SetPoint("LEFT", percent.label, "RIGHT", 10, 0)
    local percentSign = UI.Text(f, "GameFontHighlight", "% below the lowest buyout")
    percentSign:SetPoint("LEFT", f.percent, "RIGHT", 6, 0)
    f.percent:SetScript("OnTextChanged", function(box, user)
        if not user then return end
        local value = tonumber(box:GetText())
        if value and value > 0 and value < 100 then
            local rules = A:Pricing()
            rules.percent, rules.mode = value, "percent"
            f.error:SetText("")
            changed()
        else
            f.error:SetText("Enter a percentage from 1 to 99.")
        end
    end)
    local fixed = mode("fixed", "Undercut by")
    f.fixed = UI.MoneyInput(f, function(money, user)
        if not user then return end
        local value = money:GetValue()
        if value > 0 then
            local rules = A:Pricing()
            rules.fixed, rules.mode = value, "fixed"
            f.error:SetText("")
            changed()
        else
            f.error:SetText("Enter an amount above zero.")
        end
    end)
    f.fixed:SetPoint("LEFT", fixed.label, "RIGHT", 6, 0)
    f.keepOwn = UI.Check(f, "Keep my price when my auction is already the cheapest", function(_, on)
        A:Pricing().keepOwn = on; changed()
    end)
    f.keepOwn:SetPoint("TOPLEFT", X, y)
    y = y - 34

    heading("When nobody else is selling it")
    f.fallbacks = {}
    local vendor = UI.Check(f, "Price at", function() A:Pricing().fallback = "vendor"; changed() end, true)
    vendor:SetPoint("TOPLEFT", X + 4, y)
    f.fallbacks.vendor = vendor
    f.multiplier = UI.Input(f, 36, nil)
    f.multiplier:SetMaxLetters(4)
    f.multiplier:SetPoint("LEFT", vendor.label, "RIGHT", 10, 0)
    local times = UI.Text(f, "GameFontHighlight", "x the vendor sell price")
    times:SetPoint("LEFT", f.multiplier, "RIGHT", 6, 0)
    f.multiplier:SetScript("OnTextChanged", function(box, user)
        if not user then return end
        local value = tonumber(box:GetText())
        if value and value > 0 and value < 1000 then
            local rules = A:Pricing()
            rules.multiplier, rules.fallback = value, "vendor"
            f.error:SetText("")
            changed()
        else
            f.error:SetText("Enter a multiplier above zero, such as 1.5.")
        end
    end)
    y = y - 26
    local manual = UI.Check(f, "Leave the price for me to enter", function() A:Pricing().fallback = "manual"; changed() end, true)
    manual:SetPoint("TOPLEFT", X + 4, y)
    f.fallbacks.manual = manual
    y = y - 34

    heading("Posting")
    local durationLabel = UI.Text(f, "GameFontHighlight", "Default duration")
    durationLabel:SetPoint("TOPLEFT", X + 4, y - 2)
    f.durations = {}
    local x = X + 130
    for i, text in ipairs(A:Durations()) do
        local b = UI.Check(f, text, function() A:Pricing().duration = i; changed() end, true)
        b:SetPoint("TOPLEFT", x, y)
        f.durations[i] = b
        x = x + b.label:GetStringWidth() + 40
    end
    y = y - 26
    f.nextItem = UI.Check(f, "Select the next item after posting", function(_, on) A:Pricing().nextItem = on; changed() end)
    f.nextItem:SetPoint("TOPLEFT", X, y)
    y = y - 34

    heading("Highlight Sell items that meet every checked minimum")
    f.highlightSell = UI.Check(f, "Percentage above vendor", function(_, on)
        A:Pricing().highlightSell = on; changed()
    end)
    f.highlightSell:SetPoint("TOPLEFT", X, y)
    f.vendorPremium = UI.Input(f, 46, 4)
    f.vendorPremium:SetPoint("TOPLEFT", X + 193, y - 2)
    local aboveVendor = UI.Text(f, "GameFontHighlight", "%")
    aboveVendor:SetPoint("LEFT", f.vendorPremium, "RIGHT", 6, 0)
    f.vendorPremium:SetScript("OnTextChanged", function(box, user)
        if not user then return end
        local value = tonumber(box:GetText())
        if value and value >= 0 and value <= 9999 and value == math.floor(value) then
            A:Pricing().vendorPremium = value
            f.error:SetText("")
            changed()
        else
            f.error:SetText("Enter a whole percentage from 0 to 9999.")
        end
    end)
    y = y - 26
    f.highlightSellAmount = UI.Check(f, "Amount above vendor", function(_, on)
        A:Pricing().highlightSellAmount = on; changed()
    end)
    f.highlightSellAmount:SetPoint("TOPLEFT", X, y)
    f.vendorPremiumAmount = UI.MoneyInput(f, function(money, user)
        if not user then return end
        A:Pricing().vendorPremiumAmount = money:GetValue()
        changed()
    end)
    f.vendorPremiumAmount:SetPoint("TOPLEFT", X + 188, y - 2)
    y = y - 32

    heading("Prices")
    f.tooltip = UI.Check(f, "Show auction and vendor prices in item tooltips", function(_, on) A:Pricing().tooltip = on; changed() end)
    f.tooltip:SetPoint("TOPLEFT", X, y)
    y = y - 26
    f.scanInfo = UI.Text(f, "GameFontHighlightSmall", "")
    f.scanInfo:SetPoint("TOPLEFT", X + 4, y)
    f.scanInfo:SetWidth(440)
    f.scanInfo:SetWordWrap(true)
    y = y - 30

    f.error = UI.Text(f, "GameFontRedSmall", "")
    f.error:SetPoint("TOPLEFT", X, y)
    f.done = UI.Button(f, "Done", 110, function() f:Hide() end)
    f.done:SetPoint("BOTTOMRIGHT", -24, 20)
    f.defaults = UI.Button(f, "Defaults", 110, function()
        local rules = A:Pricing()
        for key, value in pairs(A.DEFAULTS) do rules[key] = value end
        f.error:SetText("")
        changed()
        f:Load()
    end)
    f.defaults:SetPoint("BOTTOMLEFT", 24, 20)
    f:SetHeight(-y + 56)

    function f:Paint()
        local rules = A:Pricing()
        for key, b in pairs(self.modes) do b:SetChecked(rules.mode == key) end
        for key, b in pairs(self.fallbacks) do b:SetChecked(rules.fallback == key) end
        for i, b in ipairs(self.durations) do b:SetChecked(rules.duration == i) end
        self.keepOwn:SetChecked(rules.keepOwn)
        self.nextItem:SetChecked(rules.nextItem)
        self.highlightSell:SetChecked(rules.highlightSell)
        self.vendorPremium:SetEnabled(rules.highlightSell)
        self.highlightSellAmount:SetChecked(rules.highlightSellAmount)
        self.vendorPremiumAmount:SetEnabled(rules.highlightSellAmount)
        self.tooltip:SetChecked(rules.tooltip)
        local items = 0
        for _ in pairs(A:PriceDB()) do items = items + 1 end
        local last = A:LastScan()
        local scan = last and ("Last full scan: %s ago."):format(SecondsToTime(math.max(60, GetServerTime() - last), true))
            or "Prices will be scanned on your next visit to the auction house."
        self.scanInfo:SetText(("Prices known for %s items on this realm. %s"):format(
            BreakUpLargeNumbers and BreakUpLargeNumbers(items) or items, scan))
    end
    function f:Load()
        local rules = A:Pricing()
        self.percent:SetText(tostring(rules.percent))
        self.fixed:SetValue(rules.fixed)
        self.multiplier:SetText(tostring(rules.multiplier))
        self.vendorPremium:SetText(tostring(rules.vendorPremium))
        self.vendorPremiumAmount:SetValue(rules.vendorPremiumAmount)
        self:Paint()
    end
    return f
end

function A:SettingsChanged()
    for _, view in ipairs(self.views or {}) do
        if view:IsVisible() and view.SettingsChanged then view:SettingsChanged() end
    end
end

function A:OpenSettings(owner)
    owner = owner or AuctionHouseFrame or ns.panel
    if not owner then return end
    self.settingsDialogs = self.settingsDialogs or {}
    local f = self.settingsDialogs[owner]
    if not f then f = settingsDialog(owner); self.settingsDialogs[owner] = f end
    f:Load()
    f:Show()
    return f
end

---------------------------------------------------------------------------
-- The Auction House page in the Mini QoL panel
---------------------------------------------------------------------------
-- Marking for auction mirrors the Vendor page's marking by hand: a modifier
-- plus right-click on a bag item. It is the auction module's own feature, so
-- every row steps aside in a build without it.
local MODIFIERS = { { "ALT", "Alt" }, { "SHIFT", "Shift" }, { "ALT-SHIFT", "Alt-Shift" },
    { "CTRL", "Ctrl" }, { "CTRL-ALT", "Ctrl-Alt" }, { "CTRL-SHIFT", "Ctrl-Shift" } }
local MODIFIER_NAMES = {}
for _, option in ipairs(MODIFIERS) do MODIFIER_NAMES[option[1]] = option[2] end

local function marking() return A.AuctionMarks ~= nil and A.AuctionMarkClick ~= nil end
local function noMarking() return not marking() end

function A:MarkModifier()
    local key = ns.db and ns.db.auctionMarkModifier
    return MODIFIER_NAMES[key] and key or "ALT"
end

-- Exactly these keys: Alt is not Ctrl-Alt.
local function held(modifier)
    return IsAltKeyDown() == (modifier:find("ALT", 1, true) ~= nil)
        and IsControlKeyDown() == (modifier:find("CTRL", 1, true) ~= nil)
        and IsShiftKeyDown() == (modifier:find("SHIFT", 1, true) ~= nil)
end

if A.AuctionMarkClick then
    -- The panel's choice of keys stands in for the fixed Alt test.
    function A:AuctionMarkClick(button)
        return button == "RightButton" and held(self:MarkModifier())
    end
end

-- Vendor marking is checked first and only asks that its own keys be down,
-- so it takes any click that includes them (Ctrl takes Ctrl-Alt too).
local function vendorTakesIt()
    local vendor = ModifierKey or "CTRL"
    local mine = A:MarkModifier()
    if not (ns:Loaded("Peddler")) then return false end
    for key in vendor:gmatch("[^-]+") do
        if not mine:find(key, 1, true) then return false end
    end
    return true
end

local function markCount()
    local count = 0
    for _ in pairs(marking() and A:AuctionMarks() or {}) do count = count + 1 end
    return count
end

local function plural(count, one, many) return count == 1 and one or many end

ns:RegisterFeature({ id = "auctions.markHowTo", page = "auctions", group = "Marking for auction", kind = "info",
    label = "Alt + right-click an item in your bags to mark it for auction.", hidden = noMarking,
    get = function()
        return ("%s + right-click an item in your bags to mark or unmark it for auction (an AH badge shows on the slot), or use the right-click menu in QoL Sell. At the auction house, QoL Sell opens on your marked items and Post marked puts them up.")
            :format(MODIFIER_NAMES[A:MarkModifier()])
    end })
ns:RegisterFeature({ id = "auctions.markModifier", page = "auctions", group = "Marking for auction",
    label = "Marking modifier", kind = "select", choices = MODIFIERS, hidden = noMarking,
    get = function() return A:MarkModifier() end,
    set = function(value) ns.db.auctionMarkModifier = value end,
    tooltip = "Hold this and right-click an item in your bags to mark or unmark it for auction. Vendor marking has its own modifier on the Vendor page; pick keys that don't include it." })
ns:RegisterFeature({ id = "auctions.markClash", page = "auctions", group = "Marking for auction", kind = "info",
    label = "Vendor marking uses these keys.", wide = true,
    hidden = function() return noMarking() or not vendorTakesIt() end,
    get = function()
        return ("|cffe9c46aVendor marking uses %s + right-click, so it takes these clicks first. Choose keys without %s.|r")
            :format(MODIFIER_NAMES[ModifierKey or "CTRL"] or (ModifierKey or "Ctrl"), MODIFIER_NAMES[ModifierKey or "CTRL"] or "it")
    end })
ns:RegisterFeature({ id = "auctions.clearMarks", page = "auctions", group = "Marking for auction",
    label = "Items marked for auction", kind = "action", button = "Clear", hidden = noMarking,
    text = function()
        local count = markCount()
        if count == 0 then return "Nothing marked for auction" end
        return ("%d %s marked for auction"):format(count, plural(count, "item", "items"))
    end,
    available = function() return markCount() > 0 end,
    unavailable = "Nothing is marked for auction on this character.",
    run = function()
        local marks = A:AuctionMarks()
        if not marks then return end
        local count = markCount()
        for key in pairs(marks) do marks[key] = nil end
        if A.sellView and A.sellView.RefreshInventory then A.sellView:RefreshInventory() end
        ns:Print(("Cleared %d auction %s."):format(count, plural(count, "mark", "marks")))
    end,
    tooltip = "Forgets every auction mark on this character. Vendor marks are untouched." })

ns:RegisterFeature({ id = "auctions.pricing", label = "Undercut, posting and highlight rules", page = "auctions",
    group = "Pricing", kind = "action", button = "Settings", wide = true, run = function() A:OpenSettings(ns.panel) end,
    tooltip = "How QoL Sell prices an item when others are selling it and when nobody is, the default duration, and which Sell items are highlighted." })
ns:RegisterFeature({ id = "auctions.tooltip", label = "Auction and vendor prices in item tooltips", page = "auctions",
    group = "Pricing", kind = "check", wide = true,
    get = function() return A:Pricing().tooltip end,
    set = function(value) A:Pricing().tooltip = value and true or false; A:SettingsChanged() end,
    tooltip = "Adds the last known auction price and the vendor price to item tooltips." })
ns:RegisterFeature({ id = "auctions.scanInfo", label = "Auction prices are recorded each time you visit the auction house.",
    page = "auctions", group = "Pricing", kind = "info",
    get = function()
        local items = 0
        for _ in pairs(A:PriceDB()) do items = items + 1 end
        local last = A:LastScan()
        local scan = last and ("last full scan %s ago"):format(SecondsToTime(math.max(60, GetServerTime() - last), true))
            or "no full scan yet"
        return ("Prices known for %s items on this realm, %s."):format(BreakUpLargeNumbers and BreakUpLargeNumbers(items) or items, scan)
    end })
