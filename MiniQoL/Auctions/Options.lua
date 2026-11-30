local _, ns = ...
local A, T = ns.Auctions, ns.Theme
local UI = {}
A.UI = UI

function UI.label(parent, text, x, y, width, color, font)
    local f = T:Text(parent, text, font or "GameFontHighlightSmall", width, color)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWordWrap(false)
    return f
end

function UI.button(parent, text, x, y, width, click)
    local b = T:Button(parent, text, width, 23, click)
    b:SetPoint("TOPLEFT", x, -y)
    return b
end

function UI.input(parent, x, y, width, digits)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x + 5, -y)
    box:SetSize(width - 5, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(digits or 63)
    box:SetNumeric(digits ~= nil)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

function UI.dialog(owner, title, width, height)
    local f = CreateFrame("Frame", nil, owner, "BackdropTemplate")
    f:Hide()
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetScript("OnHide", function(self) self:Hide() end)
    T:Chrome(f, T.BG, T.BORDER_HI)
    local shield = CreateFrame("Frame", nil, f)
    shield:SetAllPoints(owner)
    shield:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    shield:EnableMouse(true)
    UI.label(f, title, 18, 15, width - 38, T.GOLD, "GameFontNormalLarge")
    return f
end

-- Each choice is {value, caption}. Lists can be generated from the client on open.
function UI.choice(parent, x, y, width, title, choices, get, set)
    return UI.button(parent, "", x, y, width, function(owner)
        ns.ContextMenu(owner, function(_, menu)
            menu:CreateTitle(title)
            for _, choice in ipairs(choices()) do
                menu:CreateRadio(choice[2], function() return get() == choice[1] end,
                    function() set(choice[1]) end)
            end
        end)
    end)
end

local modes = {{"match", "Match lowest"}, {"fixed", "Fixed amount below"}, {"percent", "Percentage below"}}
local fallbacks = {{"vendor", "Vendor sell price multiplier"}, {"manual", "Enter price manually"}}
local function pricingDialog(owner)
    local f = UI.dialog(owner, "Auction pricing settings", 448, 310)
    UI.label(f, "When a buyout exists", 18, 61, 180, T.TEXT)
    UI.label(f, "Fixed undercut", 18, 99, 158, T.TEXT)
    UI.label(f, "Percentage below", 18, 136, 158, T.TEXT)
    UI.label(f, "Without a buyout", 18, 180, 166, T.TEXT)
    UI.label(f, "Vendor price multiplier", 18, 216, 164, T.TEXT)
    local function selector(key, y, title, list)
        local b
        local function choose(v)
            f[key] = v
            for _, entry in ipairs(list) do if entry[1] == v then b:SetText(entry[2]) end end
        end
        b = UI.choice(f, 190, y, 240, title, function() return list end, function() return f[key] end, choose)
        return choose
    end
    f.pickMode = selector("mode", 55, "Market price", modes)
    f.pickFallback = selector("fallback", 174, "Without a buyout", fallbacks)
    f.gold = UI.input(f, 190, 92, 76, 7)
    f.silver = UI.input(f, 292, 92, 42, 2)
    f.copper = UI.input(f, 365, 92, 42, 2)
    UI.label(f, "g", 270, 100, 16, T.GOLD)
    UI.label(f, "s", 339, 100, 17, T.TEXT)
    UI.label(f, "c", 411, 100, 17, T.MUTED)
    f.percent = UI.input(f, 190, 129, 76)
    UI.label(f, "%", 270, 136, 16, T.TEXT)
    f.multiplier = UI.input(f, 190, 209, 76)
    UI.label(f, "x vendor sell price", 273, 216, 146, T.MUTED)
    f.error = UI.label(f, "", 18, 244, 414, T.BAD)
    UI.button(f, "Cancel", 255, 271, 77, function() f:Hide() end)
    f.apply = UI.button(f, "Save", 342, 271, 88, function()
        local percent, multiplier = tonumber(f.percent:GetText()), tonumber(f.multiplier:GetText())
        local fixed = f.gold:GetNumber() * 10000 + f.silver:GetNumber() * 100 + f.copper:GetNumber()
        if f.mode == "fixed" and fixed <= 0 then f.error:SetText("Enter a positive undercut amount."); return end
        if f.mode == "percent" and not (percent and percent > 0 and percent < 100) then
            f.error:SetText("Enter a percentage greater than 0 and less than 100."); return
        end
        if f.fallback == "vendor" and not (multiplier and multiplier > 0 and multiplier < math.huge) then
            f.error:SetText("Enter a positive vendor multiplier, such as 1.5."); return
        end
        local old = A:Pricing()
        ns.db.auctionPricing = {mode = f.mode, fixed = fixed > 0 and fixed or old.fixed,
            percent = percent and percent > 0 and percent < 100 and percent or old.percent, fallback = f.fallback,
            multiplier = multiplier and multiplier > 0 and multiplier < math.huge and multiplier or old.multiplier}
        f:Hide()
        if A.sellView and A.sellView:IsVisible() and A.sellView.live then A.sellView:UpdateSuggestion() end
    end)
    return f
end

function A:OpenSettings(owner)
    if owner.filterDialog then owner.filterDialog:Hide() end
    if owner.search then owner.search:ClearFocus() end
    if not owner.pricingDialog then owner.pricingDialog = pricingDialog(owner) end
    local f, rules = owner.pricingDialog, self:Pricing()
    f.pickMode(rules.mode)
    f.pickFallback(rules.fallback)
    f.gold:SetText(tostring(math.floor(rules.fixed / 10000)))
    f.silver:SetText(tostring(math.floor(rules.fixed / 100) % 100))
    f.copper:SetText(tostring(rules.fixed % 100))
    f.percent:SetText(tostring(rules.percent))
    f.multiplier:SetText(tostring(rules.multiplier))
    f.error:SetText("")
    f:Show()
end

ns:RegisterFeature({ id = "auctions.pricing", label = "Selling price rules", page = "auctions",
    group = "Pricing", kind = "action", button = "Settings", run = function() A:OpenSettings(ns.panel) end })
