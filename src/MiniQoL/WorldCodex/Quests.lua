local _, ns = ...
local Codex = ns.WorldCodex
local Read, Text, Number = Codex.Read, Codex.Text, Codex.Number
local empty = {}
local rewards, requests = {}, {}
local areaSource, areaMaps, areaOverrides

local function Support(provider, name)
    local library = provider.library
    return Read(library and library.Support and library.Support.Get, name)
end

local function ZoneTable(data)
    if type(data) == "table" then return data end
    -- QuestieDB packages these two static lookup tables as Lua strings.
    if type(data) == "string" and loadstring then return Read(loadstring(data)) or empty end
    return empty
end

function Codex.AreaMap(provider, area)
    local zones = provider.modules and provider.modules.ZoneDB
    local mapID = Number(Read(zones and zones.GetUiMapIdByAreaId, zones, area))
    if mapID then return mapID > 0 and mapID or nil end
    if areaSource ~= provider.key then
        local support = Support(provider, "ZoneDB")
        local private = support and support.private or empty
        areaSource = provider.key
        areaMaps, areaOverrides = ZoneTable(private.areaIdToUiMapId), ZoneTable(private.areaIdToUiMapIdOverride)
    end
    mapID = areaOverrides[area] or areaMaps[area]
    return mapID and mapID > 0 and mapID or nil
end

function Codex.MapName(mapID)
    local info = mapID and Read(C_Map and C_Map.GetMapInfo, mapID)
    return info and Text(info.name)
end

function Codex.Located(point)
    return point and point.mapID and point.x and point.y and (point.x > 0 or point.y > 0)
end

function Codex.Place(point)
    local place = point and (point.zone or Codex.MapName(point.mapID)) or nil
    if Codex.Located(point) then return ("%s  %.1f, %.1f"):format(place or ("Map #" .. point.mapID), point.x * 100, point.y * 100) end
    return place
end

function Codex.ItemName(provider, id)
    local recorded = Codex.Catalog and (Codex.Catalog("recipeItems")[id] or Codex.Catalog("extraItems")[id])
    return Text(Read(C_Item and C_Item.GetItemNameByID, id)) or Text(Read(GetItemInfo, id))
        or Text(Read(provider and provider.item, id, "name")) or recorded or ("Item #" .. id)
end

local function FactionName(id)
    local info = Read(C_Reputation and C_Reputation.GetFactionDataByID, id)
    return info and Text(info.name) or Text(Read(GetFactionInfoByID, id)) or ("Faction #" .. id)
end

function Codex.SpawnPlaces(provider, spawns, label, player)
    local placed, byMap = {}, {}
    local explorer = ns.Explorer
    local function distance(point)
        if player and explorer and explorer.Distance then return explorer.Distance(player, point.mapID, point.x, point.y) end
        return point.mapID == (player and player.mapID) and 0 or 2, math.huge
    end
    for area, coords in pairs(type(spawns) == "table" and spawns or empty) do
        local mapID = Codex.AreaMap(provider, area)
        local zone = Codex.MapName(mapID) or Text(Read(C_Map and C_Map.GetAreaInfo, area))
        local key = mapID or -area
        local place = byMap[key]
        for _, xy in ipairs(type(coords) == "table" and coords or empty) do
            local x, y = Number(xy[1]), Number(xy[2])
            if mapID and x and y and x >= 0 and y >= 0 and x <= 100 and y <= 100 and (x > 0 or y > 0) then
                local candidate = { mapID = mapID, x = x / 100, y = y / 100, zone = zone, name = label }
                candidate.tier, candidate.distance = distance(candidate)
                if not place or candidate.distance < place.distance then place = candidate end
            end
        end
        if place or zone then byMap[key] = place or { mapID = mapID, zone = zone, tier = 3, distance = math.huge } end
    end
    for _, point in pairs(byMap) do placed[#placed + 1] = point end
    table.sort(placed, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.distance ~= b.distance then return a.distance < b.distance end
        if a.zone ~= b.zone then return (a.zone or "") < (b.zone or "") end
        return (a.mapID or 0) < (b.mapID or 0)
    end)
    return placed
end

local AreaMap, ItemName, SpawnPlaces = Codex.AreaMap, Codex.ItemName, Codex.SpawnPlaces

local function HasLiveRewards(id)
    return Read(HaveQuestRewardData, id) == true
end

local function RequestRewards(id)
    if HasLiveRewards(id) or Read(InCombatLockdown) then return false end
    local request = C_QuestLog and C_QuestLog.RequestLoadQuestByID
    if not request or requests[id] ~= nil then return requests[id] == true end
    requests[id] = true
    Read(request, id)
    C_Timer.After(5, function()
        if requests[id] == true then Codex:RewardLoaded(id, false) end
    end)
    return requests[id]
end

function Codex:RewardLoaded(id, loaded)
    if not requests[id] then return end
    requests[id] = false
    self:IndexChanged("details", id)
    if not loaded then
        C_Timer.After(30, function() if requests[id] == false then requests[id] = nil end end)
    end
end

local function RewardItems(provider, id)
    if not provider.itemIDs or not provider.item then return end
    Codex.Index(rewards, provider.key, provider.itemIDs, function(entries, itemID)
        local questIDs = Read(provider.item, itemID, "questRewards")
        for _, questID in pairs(type(questIDs) == "table" and questIDs or empty) do
            if Number(questID) and questID > 0 then
                local list = entries[questID] or {}
                entries[questID] = list
                list[#list + 1] = itemID
            end
        end
    end, function() Codex:IndexChanged("details") end)
    return rewards.entries[id], rewards.loading
end

local function Experience(provider, id, confirmed, inLog)
    local xp, base = Read(GetQuestLogRewardXP, id)
    xp, base = Number(xp), Number(base)
    if xp and xp > 0 then return ("%s XP (game)"):format(xp) end
    if base and base > 0 then return ("%s base XP (game)"):format(base) end
    if xp == 0 and confirmed and inLog then return "0 XP (game)" end
    local module = provider.modules and provider.modules.QuestXP
    local static = Support(provider, "QuestXP")
    local data = (module and module.db) or (static and static.db)
    local row = data and data[id]
    if row and row[1] > 0 and row[2] > 0 then
        local amount = Number(Read(module and module.GetQuestLogRewardXP, module, id))
        if amount and amount >= 0 then return ("%s XP (Questie estimate, %s base)"):format(amount, row[2]) end
        return ("%s base XP (%s)"):format(row[2], provider.source)
    end
end

local function Money(amount)
    return Text(Read(GetMoneyString, amount, true))
        or ("%dg %ds %dc"):format(math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100)
end

local function NativeRewards(id, put)
    local itemsAdded = false
    local function Items(count, reader, prefix, links)
        for i = 1, math.min(Number(Read(count, id)) or 0, 30) do
            local name, _, quantity, _, _, itemID = Read(reader, i, id)
            local link = Text(Read(GetQuestLogItemLink, links, i, id))
            itemID = (link and tonumber(link:match("|Hitem:(%d+)"))) or Number(itemID)
            if Text(name) or (itemID and itemID > 0) then
                quantity = Number(quantity)
                put(prefix .. (Text(name) or ("Item #" .. itemID)) .. (quantity and quantity > 1 and (" ×" .. quantity) or ""),
                    nil, { itemID = itemID and itemID > 0 and itemID, link = link })
                itemsAdded = true
            end
        end
    end
    Items(GetNumQuestLogRewards, GetQuestLogRewardInfo, "Guaranteed · ", "reward")
    Items(GetNumQuestLogChoices, GetQuestLogChoiceInfo, "Choose · ", "choice")
    local api = C_QuestInfoSystem or empty
    for _, spellID in ipairs(Read(api.GetQuestRewardSpells, id) or empty) do
        local info = Read(api.GetQuestRewardSpellInfo, id, spellID)
        local name = info and Text(info.name) or Text(Read(C_Spell and C_Spell.GetSpellName, spellID))
        if name then put("Spell · " .. name) end
    end
    for _, currency in ipairs(Read(C_QuestLog and C_QuestLog.GetQuestRewardCurrencies, id) or empty) do
        local name = Text(currency.name)
        local amount = Number(currency.totalRewardAmount) or Number(currency.baseRewardAmount)
        if name and amount and amount > 0 then put(("%s ×%d"):format(name, amount)) end
    end
    return itemsAdded
end

function Codex:QuestDetails(row)
    local id, rows = row.questID, {}
    local provider = self.Providers() or empty
    local q = C_QuestLog or empty
    local logIndex = Number(Read(q.GetLogIndexForQuestID, id))
    local info = logIndex and logIndex > 0 and Read(q.GetInfo, logIndex)
    local function field(key) return Read(provider.quest, id, key) end
    local function put(text, point, link)
        rows[#rows + 1] = { text = text, point = point, link = link }
    end
    local function section(title)
        rows[#rows + 1] = { text = title, heading = true }
        return #rows
    end
    local function close(start, missing)
        if #rows == start then
            if missing then put(missing) else rows[start] = nil end
        end
    end
    local player = ns.Explorer and ns.Explorer.PlayerPosition and ns.Explorer.PlayerPosition()
        or { mapID = Read(C_Map and C_Map.GetBestMapForUnit, "player") }
    local function withSpawns(label, spawns, link)
        local places = SpawnPlaces(provider, spawns, label, player)
        if #places == 0 then put(label, nil, link); return end
        for index = 1, math.min(#places, 5) do put(label, places[index], link) end
        if #places > 5 then put(("%s · %d more areas"):format(label, #places - 5)) end
    end
    local function entity(kind, entityID, prefix)
        local get = provider[kind]
        local name = Text(Read(get, entityID, "name")) or ((kind == "npc" and "NPC" or "Object") .. " #" .. entityID)
        withSpawns((prefix or "") .. name, Read(get, entityID, "spawns"), { query = kind .. ":" .. entityID })
    end
    local function item(itemID, prefix, includeSources)
        put((prefix or "") .. ItemName(provider, itemID), nil, { itemID = itemID, query = "item:" .. itemID })
        if not includeSources then return end
        local kinds = { { "npcDrops", "npc", "Drops from " }, { "objectDrops", "object", "Loot from " },
            { "vendors", "npc", "Sold by " }, { "itemDrops", "item", "Contained in " } }
        for _, source in ipairs(kinds) do
            local ids = Read(provider.item, itemID, source[1]) or empty
            for i = 1, math.min(#ids, 5) do
                local sourceID = Number(ids[i])
                if sourceID and sourceID > 0 then
                    if source[2] == "item" then put(source[3] .. ItemName(provider, sourceID), nil, { itemID = sourceID, query = "item:" .. sourceID })
                    else entity(source[2], sourceID, source[3]) end
                end
            end
            if #ids > 5 then put(("%d more sources · %s"):format(#ids - 5, source[3]:gsub(" $", ""))) end
        end
    end
    local level = Number(info and info.level) or Number(field("questLevel"))
    local minimum, maximum = Number(field("requiredLevel")), Number(field("requiredMaxLevel"))
    local area = Number(field("zoneOrSort"))
    local zone = area and area > 0 and (Codex.MapName(AreaMap(provider, area)) or Text(Read(C_Map and C_Map.GetAreaInfo, area)))
    local status = Read(q.IsQuestFlaggedCompleted, id) == true and "Completed" or (info and "In quest log")
    local meta = { "Quest #" .. id }
    if level and level ~= 0 then meta[#meta + 1] = level < 0 and "Scales with level" or ("Level " .. level) end
    if minimum and minimum > 0 then meta[#meta + 1] = "Requires level " .. minimum end
    if maximum and maximum > 0 then meta[#meta + 1] = "Max level " .. maximum end
    if zone then meta[#meta + 1] = zone end
    if status then meta[#meta + 1] = status end

    local start = section("Starts at")
    local starters = field("startedBy") or empty
    for _, npcID in ipairs(starters[1] or empty) do entity("npc", npcID) end
    for _, objectID in ipairs(starters[2] or empty) do entity("object", objectID, "Interact with ") end
    for _, itemID in ipairs(starters[3] or empty) do item(itemID, "Use ", true) end
    local hint = row.hint or row
    if #rows == start and hint.mapID then put(hint.detail or row.name, hint) end
    close(start, "Start location unavailable")

    local finish = section("Turns in at")
    local finishers = field("finishedBy") or empty
    for _, npcID in ipairs(finishers[1] or empty) do entity("npc", npcID) end
    for _, objectID in ipairs(finishers[2] or empty) do entity("object", objectID, "Interact with ") end
    local trigger = field("triggerEnd")
    if trigger then withSpawns(Text(trigger[1]) or "Reach the completion area", trigger[2]) end
    if info and Read(q.IsAutoComplete, id) == true then put("Completes without a turn-in NPC") end
    close(finish, "Turn-in location unavailable")

    local progress = section(info and "Objectives and progress" or "Objectives")
    for _, objective in ipairs(Read(q.GetQuestObjectives, id) or empty) do
        local text = Text(objective.text)
        if text then
            local required, done = Number(objective.numRequired), Number(objective.numFulfilled)
            if info and required and required > 0 and done and not text:find("%d+/%d+") then
                text = ("%s  ·  %d/%d"):format(text, done, required)
            end
            put((info and objective.finished == true and "Done · " or "") .. text)
        end
    end
    if #rows == progress then
        local summary = field("objectivesText")
        if type(summary) == "string" then put(summary) end
        if type(summary) == "table" then
            for _, line in ipairs(summary) do if Text(line) then put(line) end end
        end
    end
    close(progress)

    local needed = section("What you need")
    local objectives = field("objectives") or empty
    local labels = { "Creature · ", "Object · ", "Collect ", "Reputation · ", "Kill credit · ", "Spell · " }
    local itemIDs = {}
    for group, label in ipairs(labels) do
        for _, objective in ipairs(objectives[group] or empty) do
            local target = Number(type(objective) == "table" and objective[1] or objective)
            if target and target > 0 then
                if group == 1 or group == 5 then entity("npc", target, label)
                elseif group == 2 then entity("object", target, label)
                elseif group == 3 then item(target, label, true); itemIDs[target] = true
                elseif group == 4 then put(label .. FactionName(target))
                else put(label .. (Text(Read(C_Spell and C_Spell.GetSpellName, target)) or ("#" .. target))) end
            end
        end
    end
    for _, itemID in ipairs(field("requiredSourceItems") or empty) do
        if not itemIDs[itemID] then item(itemID, "Required · ", true); itemIDs[itemID] = true end
    end
    local supplied = Number(field("sourceItemId"))
    if supplied and supplied > 0 then item(supplied, "Provided · ", false) end
    close(needed)

    local requirements = section("Other requirements")
    local spellID = Number(field("requiredSpell"))
    if spellID and spellID > 0 then
        put("Know " .. (Text(Read(C_Spell and C_Spell.GetSpellName, spellID)) or ("spell #" .. spellID)))
    end
    for _, rule in ipairs({ { "requiredMinRep", "Minimum reputation" }, { "requiredMaxRep", "Maximum reputation" } }) do
        local pair = field(rule[1])
        local factionID, value = pair and Number(pair[1]), pair and Number(pair[2])
        if factionID and factionID > 0 and value then put(("%s · %s (%d)"):format(rule[2], FactionName(factionID), value)) end
    end
    local skill = field("requiredSkill")
    if skill and Number(skill[1]) and skill[1] > 0 and Number(skill[2]) then
        local professions = provider.library and provider.library.Enum and provider.library.Enum.professionKeys
        local name
        for key, value in pairs(professions or empty) do
            if value == skill[1] then
                name = _G[key] or key:lower():gsub("_", " "):gsub("^%l", string.upper)
                break
            end
        end
        put(("%s · skill %d"):format(Text(name) or ("Profession #" .. skill[1]), skill[2]))
    end
    close(requirements)

    local reward = section("Rewards")
    local confirmed = HasLiveRewards(id)
    local pending = RequestRewards(id)
    local xp = Experience(provider, id, confirmed, info)
    if xp then put(xp) end
    local money = Number(Read(GetQuestLogRewardMoney, id))
    if money and money > 0 then put(Money(money)) end
    local native = NativeRewards(id, put)
    local reputation = field("reputationReward")
    for _, pair in ipairs(type(reputation) == "table" and reputation or empty) do
        local factionID, value = Number(pair[1]), Number(pair[2])
        if factionID and value and value ~= 0 then put(("%+d reputation · %s"):format(value, FactionName(factionID))) end
    end
    if not native and not confirmed then
        local items, indexing = RewardItems(provider, id)
        for _, itemID in ipairs(items or empty) do item(itemID, "Recorded reward · ", false) end
        if pending then put("Loading exact rewards from WoW…")
        elseif indexing then put("Checking QuestieDB for recorded item rewards…") end
        if items and #items > 0 then put("Recorded rewards may include choices. Exact quantities are unavailable.") end
        if not pending and not indexing and not items then put("Item and coin rewards unavailable") end
    end
    close(reward, confirmed and "No rewards listed for this quest" or "Reward details unavailable")

    local chain = section("Quest chain")
    local visited = {}
    local function related(ids, label)
        for _, questID in ipairs(type(ids) == "table" and ids or { ids }) do
            if Number(questID) and questID ~= 0 then
                questID = math.abs(questID)
                if questID ~= id and not visited[questID] then
                    visited[questID] = true
                    local name = Text(Read(provider.quest, questID, "name")) or ("Quest #" .. questID)
                    put(label .. name, nil, { questID = questID })
                end
            end
        end
    end
    related(field("preQuestGroup"), "Prerequisite group · ")
    related(field("preQuestSingle"), "Prerequisite option · ")
    related(field("parentQuest"), "Active parent · ")
    related(field("nextQuestInChain"), "Next in chain · ")
    related(field("childQuests"), "Follow-up · ")
    related(field("breadcrumbForQuestId"), "Leads to · ")
    close(chain)
    local description = info and Text(Read(GetQuestLogQuestText, logIndex))
    if description then section("Quest text"); put(description) end
    return table.concat(meta, "  ·  "), rows, provider.source
end
