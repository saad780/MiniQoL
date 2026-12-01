local _, ns = ...
local E = ns.Explorer
if not E.loaded then return end

local function Readable(value)
    return not (issecretvalue and issecretvalue(value)) and value ~= nil
end

local function MerchantOffer(index)
    local info = C_MerchantFrame.GetItemInfo(index)
    if not info or not Readable(info.name) or not Readable(info.price) or not Readable(info.stackCount)
        or info.stackCount < 1 or info.price < 0 or not Readable(info.hasExtendedCost) then return end
    local parts = {}
    if info.hasExtendedCost then
        local count = GetMerchantItemCostInfo and GetMerchantItemCostInfo(index)
        if not Readable(count) or count < 1 or not GetMerchantItemCostItem then return end
        for i = 1, count do
            local _, amount, link, name = GetMerchantItemCostItem(index, i)
            if not Readable(name) or name == "" then
                name = Readable(link) and link:match("%[(.-)%]")
            end
            if not name or name == "" or not Readable(amount) or amount <= 0 then return end
            parts[#parts + 1] = amount .. " " .. name
        end
    end
    return { info.price, info.stackCount, #parts > 0 and table.concat(parts, " + ") or nil }
end

-- Keep the last complete quote for this character and merchant. Reputation
-- discounts and token costs can differ even when two merchants sell one item.
function E:RecordMerchantPrices()
    local character = ns.Characters and ns.Characters.current
    if not character or not (C_MerchantFrame and C_MerchantFrame.GetItemInfo and GetMerchantItemID
        and GetMerchantNumItems and C_Item and C_Item.GetItemInfoInstant) then return end
    local vendor = UnitCreatureID and UnitCreatureID("npc")
    if not Readable(vendor) or vendor == 0 then
        local guid = UnitGUID and UnitGUID("npc")
        vendor = Readable(guid) and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    end
    if not vendor then return end
    local changed = false
    for index = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(index)
        if Readable(id) then
            local _, _, _, loc, _, class = C_Item.GetItemInfoInstant(id)
            if Readable(loc) and loc ~= "" and Readable(class) and (class == 2 or class == 4) then
                local offer = MerchantOffer(index)
                if offer then
                    character.merchantPrices = character.merchantPrices or {}
                    local offers = character.merchantPrices[vendor] or {}
                    character.merchantPrices[vendor] = offers
                    local old = offers[id]
                    if not old or old[1] ~= offer[1] or old[2] ~= offer[2] or old[3] ~= offer[3] then
                        offers[id], changed = offer, true
                    end
                end
            end
        end
    end
    return changed
end

local function PriceText(offer)
    local money, stack, tokens = offer[1], offer[2], offer[3]
    local text = money > 0 and GetMoneyString(money, true) or ""
    if tokens then text = text ~= "" and (text .. " + " .. tokens) or tokens end
    if text == "" then text = "Free" end
    if stack > 1 then text = text .. " for " .. stack end
    return text
end

local loot = { chest = true, drop = true, rare = true, dungeon = true, container = true }

function E:SourceDetails(result)
    local source = result.source
    if not source then return end
    local kind = source[1]
    if kind == "vendor" then
        local prices = self:Data("gearPrices")
        local vendor = source[8] or (prices and prices.merchants[(source[5] or ""):gsub(" %(.+$", "")])
        local character = ns.Characters and ns.Characters.current
        local offers = character and character.merchantPrices and character.merchantPrices[vendor]
        if offers and offers[result.itemID] then
            return "Last seen price  " .. PriceText(offers[result.itemID])
        end
        local base = prices and prices.base[result.itemID]
        if base then
            return "Base coin price  " .. PriceText(base), "The merchant may apply a discount or require trade-ins. Visit to record your price."
        end
        return "Price unknown", "Visit this merchant to record the coin, currency or items required."
    elseif loot[kind] then
        -- Older location packs can carry a percentage inside the source name.
        local rate = result.rate and result.rate / 100 or tonumber((source[5] or ""):match("([%d.]+)%%%)$"))
        if not rate or rate <= 0 or rate > 100 then return "Drop chance unknown" end
        local chance = ("%.2f"):format(rate):gsub("0+$", ""):gsub("%.$", "")
        local unit = (kind == "chest" or kind == "container") and " per opening" or " per kill"
        return "Estimated drop chance  " .. chance .. "%" .. unit
    end
end
