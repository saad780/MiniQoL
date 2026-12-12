local _, ns = ...

local QUEST_ITEMS = { "startedBy", "sourceItemId", "objectives", "requiredSourceItems", "extraObjectives" }
local QUEST_FIELDS = { "name", "requiredRaces", "requiredClasses", "questFlags", "specialFlags" }
local ITEM_FIELDS = { "startQuest", "relatedQuests", "questRewards", "teachesSpell" }
local empty = {}
local index, indexing, incomplete

local function readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function number(value)
    if readable(value) and type(value) == "number" then return value end
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, result = pcall(fn, ...)
    if ok and readable(result) then return result end
end

local function hasWayMarker()
    return ns:Loaded("WayMarker") or ns:Loaded("Waymarker")
end

local function enabled()
    return ns.db and ns.db.questItemAdvice ~= false and not hasWayMarker()
end

local function indexQuest(items, id, row)
    local function add(item, role)
        if type(item) ~= "number" or item <= 0 then return end
        local quests = items[item]
        if not quests then quests = {}; items[item] = quests end
        if not quests[id] or role == "starter" then quests[id] = role end
    end
    local starters, source, objectives, required, extra = unpack(row, 1, 5)
    for _, item in ipairs(starters and starters[3] or empty) do add(item, "starter") end
    add(source, "required")
    for _, objective in ipairs(objectives and objectives[3] or empty) do add(objective[1], "required") end
    for _, objective in ipairs(objectives and objectives[6] or empty) do add(objective[3], "required") end
    for _, item in ipairs(required or empty) do add(item, "required") end
    for _, objective in ipairs(extra or empty) do
        for _, ref in ipairs(objective[5] or empty) do
            if ref[1] == "item" then add(ref[2], "related") end
        end
    end
end

local function startIndex()
    if index or indexing or not enabled() then return end
    local db = ns:QuestieData()
    local quest = db and db.Quest
    local ids = quest and read(quest.GetAllIds)
    if type(ids) ~= "table" or not quest.GetAll then return end
    local items, position, partial = {}, 1, false
    indexing = true
    local function step()
        if not enabled() then indexing = nil; return end
        local started = debugprofilestop()
        while position <= #ids do
            local id = ids[position]
            local row = read(quest.GetAll, id, QUEST_ITEMS)
            if type(row) ~= "table" or not pcall(indexQuest, items, id, row) then partial = true end
            position = position + 1
            if debugprofilestop() - started >= 1.5 then
                C_Timer.After(0, step)
                return
            end
        end
        index, indexing, incomplete = items, nil, partial
    end
    C_Timer.After(0, step)
end

local function hasFlag(mask, bit)
    return type(mask) == "number" and bit and bit > 0 and mask % (bit * 2) >= bit
end

local function excluded(mask, bit)
    return type(mask) == "number" and mask > 0 and bit and bit > 0 and not hasFlag(mask, bit)
end

local function playerMasks(db)
    local masks = db and db.Enum and db.Enum.raceMaskById
    local race = UnitRace and number(select(3, UnitRace("player")))
    local class = UnitClass and number(select(3, UnitClass("player")))
    return masks and race and masks[race], class and class > 0 and 2 ^ (class - 1) or nil
end

local function bankBag(bag)
    local bags = Enum and Enum.BagIndex
    local first = bags and bags.CharacterBankTab_1
    return first and bag >= first and bag <= (bags.CharacterBankTab_9 or first)
end

local function bagLocation(data, tooltip, id)
    local guid = data.guid
    local location = readable(guid) and type(guid) == "string" and read(C_Item.GetItemLocation, guid)
    if location and location:IsBagAndSlot() then
        local bag, slot = location:GetBagAndSlot()
        return location, number(bag), number(slot)
    end
    local info = read(tooltip.GetProcessingTooltipInfo, tooltip)
    if not (info and info.getterName == "GetBagItem" and info.getterArgs and ItemLocation) then return end
    local bag, slot = number(info.getterArgs[1]), number(info.getterArgs[2])
    if bag and slot and C_Container and read(C_Container.GetContainerItemID, bag, slot) == id then
        return ItemLocation:CreateFromBagAndSlot(bag, slot), bag, slot
    end
end

local STATUS = {
    active = { 5, "Keep in bags", 1, 0.70, 0.34 },
    starter = { 4, "Keep in bags", 1, 0.70, 0.34 },
    unknown = { 3, "Keep until verified", 1, 0.81, 0.47 },
    future = { 2, "Keep for later", 0.53, 0.80, 1 },
    done = { 1, "Quest use complete", 0.67, 0.87, 0.65 },
    other = { 0, "For another race or class", 0.68, 0.68, 0.68 },
}

local function noItemUse(id)
    if not C_Item.GetItemSpell then return false end
    local ok, name, spell = pcall(C_Item.GetItemSpell, id)
    return ok and readable(name) and readable(spell) and not name and not spell
end

local function advice(tooltip, data, header)
    if not enabled() or not C_Item or (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) then return end
    if not readable(data) then return end
    local primary = read(tooltip.GetPrimaryTooltipData, tooltip)
    if primary and data and primary ~= data then return end
    data = data or primary or empty
    local id = number(data.id)
    if not id and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if readable(link) and type(link) == "string" then id = tonumber(link:match("item:(%d+)")) end
    end
    if not id or id <= 0 then return end

    startIndex()
    local db = ns:QuestieData()
    local itemData = db and db.Item and read(db.Item.GetAll, id, ITEM_FIELDS) or empty
    local starter, related, rewards, teaches = unpack(itemData, 1, 4)
    local links = index and index[id]
    local location, bag, slot = bagLocation(data, tooltip, id)
    local info = bag and slot and C_Container and read(C_Container.GetContainerItemQuestInfo, bag, slot)
    local nativeQuest = info and number(info.questID)
    local name, _, _, _, _, _, _, _, _, _, _, class, _, binding, _, _, reagent = C_Item.GetItemInfo(id)
    local itemClass, bind = Enum and Enum.ItemClass, Enum and Enum.ItemBind
    local questClass = itemClass and itemClass.Questitem and number(class) == itemClass.Questitem
    local questItem = questClass or (bind and bind.Quest and number(binding) == bind.Quest)
        or (info and readable(info.isQuestItem) and info.isQuestItem == true)
    if not (questItem or nativeQuest or starter or links or (related and next(related))) then return end

    local log, quest = C_QuestLog or empty, db and db.Quest
    local race, playerClass = playerMasks(db)
    local evaluated, state, questID, questName = {}, nil, nil, nil
    local finished, confirmedDone = 0, false
    local function consider(id, role, nativeActive)
        if not id or id <= 0 or evaluated[id] then return end
        evaluated[id] = true
        local onQuest = nativeActive or read(log.IsOnQuest, id)
        local turnedIn = read(log.IsQuestFlaggedCompleted, id)
        local row = quest and read(quest.GetAll, id, QUEST_FIELDS)
        local label, races, classes, flags, special = unpack(row or empty, 1, 5)
        local repeatable = read(log.IsRepeatableQuest, id) == true or hasFlag(special, 1)
            or hasFlag(flags, 4096) or hasFlag(flags, 32768) or hasFlag(flags, 65536)
        local verdict
        if onQuest == true then verdict = "active"
        elseif onQuest ~= false then verdict = role == "starter" and "starter" or "unknown"
        elseif excluded(races, race) or excluded(classes, playerClass) then verdict = "other"
        elseif turnedIn == true and not repeatable and row then verdict = "done"
        elseif role == "starter" then verdict = "starter"
        elseif type(turnedIn) ~= "boolean" or role == "related" then verdict = "unknown"
        else verdict = "future" end
        if verdict == "done" then
            finished = finished + 1
            confirmedDone = confirmedDone or role ~= "related"
        end
        if not state or STATUS[verdict][1] > STATUS[state][1]
            or (state == verdict and id < questID) then
            state, questID, questName = verdict, id, label
        end
    end

    local nativeActive = info and readable(info.isActive) and info.isActive == true
    if nativeActive then consider(nativeQuest, "required", true) end
    consider(number(starter), "starter")
    if info and readable(info.isActive) and info.isActive == false then consider(nativeQuest, "starter") end
    for linkedID, role in pairs(links or empty) do consider(linkedID, role) end
    consider(nativeQuest, "related")
    for _, linkedID in ipairs(related or empty) do
        local rewardOnly = false
        for _, reward in ipairs(rewards or empty) do
            if reward == linkedID then rewardOnly = true; break end
        end
        if not rewardOnly then consider(linkedID, "related") end
    end
    if not state then
        if not questItem then return end
        state = "unknown"
    end

    local style = STATUS[state]
    local text, detail = style[2], nil
    if questID then
        questName = questName or read(log.GetTitleForQuestID, questID) or ("Quest %d"):format(questID)
    end
    if state == "active" then
        if bag and bankBag(bag) then text = "Retrieve from bank" end
        detail = (read(log.ReadyForTurnIn, questID) == true and "Turn in: " or "In your quest log: ") .. questName
    elseif state == "starter" then
        detail = "Starts " .. questName .. "."
    elseif state == "future" then
        local bankType = Enum and Enum.BankType and Enum.BankType.Character
        detail = "Bring it for " .. questName .. "."
        if bag and bankBag(bag) then
            text = "Banked for later"
        elseif location and bankType and C_Bank then
            local allowed = read(C_Bank.IsItemAllowedInBankType, bankType, location)
            if allowed == true then text = "Bank for later"
            elseif allowed == false then detail = detail .. " Your character bank can't store it." end
        end
    elseif state == "done" then
        if index and not incomplete and confirmedDone and questClass and readable(name) and type(name) == "string"
            and readable(reagent) and not reagent and not (teaches and teaches > 0) and noItemUse(id) then
            text = "Can discard"
        end
        detail = "Finished: " .. questName
        if finished > 1 then detail = detail .. (" and %d more"):format(finished - 1) end
    elseif state == "other" then
        detail = questName
    elseif questName then
        detail = "Check whether you still need it for " .. questName .. "."
    else
        detail = indexing and "Checking QuestieDB…" or "Quest use could not be verified."
    end
    header()
    tooltip:AddLine("Quest item: " .. text, style[3], style[4], style[5], true)
    if detail then tooltip:AddLine(detail, 0.81, 0.79, 0.74, true) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    ns.Theme:RegisterItemTooltip(advice)
    startIndex()
end)

ns:RegisterFeature({
    id = "miniqol.questItemAdvice", page = "settings", group = "Item tooltips", label = "Quest item advice",
    available = function() return not hasWayMarker() end,
    unavailable = "WayMarker is providing quest item advice.",
    get = function() return ns.db.questItemAdvice ~= false end,
    set = function(value) ns.db.questItemAdvice = value == true; startIndex() end,
    tooltip = "Shows whether to carry, bank, or discard a quest item and names the quest. "
        .. "QuestieDB adds advice for quests outside your log.",
})
