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

ns:RegisterFeature({ id = "auctions.pricing", label = "Auction settings", page = "auctions",
    group = "Pricing", kind = "action", button = "Settings", run = function() A:OpenSettings(ns.panel) end })
