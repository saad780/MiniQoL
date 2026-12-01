local _, ns = ...
if not ns.Explorer.loaded then return end
local E = ns.Explorer
local sourceOrder = { vendor = 1, quest = 2, drop = 3, rare = 4, chest = 5, dungeon = 6 }

local npcPack, questRecords
local function QuestRecord(id)
    local pack = E:Data("npcs")
    if not pack then return end
    if pack ~= npcPack then
        npcPack, questRecords = pack, {}
        for _, npcs in pairs(pack.maps) do
            for _, npc in ipairs(npcs) do
                if npc[8] then
                    for _, quest in ipairs(npc[8]) do questRecords[quest[1]] = quest end
                end
            end
        end
    end
    return questRecords[id]
end

local function QuestFlag(fn, id)
    if not fn or not id then return end
    local ok, value = pcall(fn, id)
    if ok and (not Gearwise.Readable or Gearwise.Readable(value)) and type(value) == "boolean" then return value end
end

local originalRaces = { Alliance = { 1, 3, 4, 7 }, Horde = { 2, 5, 6, 8 } }
local function HasBit(mask, id)
    return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

local function Allows(mask, id, faction)
    if not mask or mask == 0 then return true end
    if not id or id < 1 then return nil end
    if HasBit(mask, id) then return true end
    -- Older faction-wide masks also cover Forever races added later.
    local races = originalRaces[faction]
    if not races then return false end
    for _, race in ipairs(races) do if not HasBit(mask, race) then return false end end
    return true
end

local function FactionValues(id)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(id)
        if data then return data.reaction, data.currentStanding end
    end
    if GetFactionInfoByID then
        local _, _, reaction, _, _, points = GetFactionInfoByID(id)
        return reaction, points
    end
end

-- An undiscovered faction (or unreadable value) cannot confirm a gated item.
-- Faction data is shared across candidates only for the duration of this scan.
local function HasReputation(player, id, field, minimum)
    local rep = player.reputation[id]
    if not rep then
        local ok, reaction, points = pcall(FactionValues, id)
        rep = {}
        if ok then rep.reaction, rep.points = reaction, points end
        player.reputation[id] = rep
    end
    local value = rep[field]
    return (not Gearwise.Readable or Gearwise.Readable(value))
        and type(value) == "number" and value >= minimum
end

local function SkillRank(id)
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        local info = C_SkillInfo.GetSkillLineInfoByID(id)
        if info and info.rank then return info.rank end
    end
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local _, _, rank, _, _, _, skillID = GetProfessionInfo(index)
            if skillID == id then return rank end
        end
    end
end

local function MeetsRequirements(limits, player)
    if not limits then return true end
    if not Allows(limits.classes, player.classID) or not Allows(limits.races, player.raceID, player.faction) then return false end
    if limits.reaction and not HasReputation(player, limits.reaction[1], "reaction", limits.reaction[2]) then return false end
    if limits.points and not HasReputation(player, limits.points[1], "points", limits.points[2]) then return false end
    if limits.skill then
        local ok, rank = pcall(SkillRank, limits.skill[1])
        return ok and (not Gearwise.Readable or Gearwise.Readable(rank)) and type(rank) == "number" and rank >= limits.skill[2]
    end
    return true
end

local function QuestNote(source, player, completed)
    if source[1] ~= "quest" then return true end
    local id, level = source[8], player.level
    local log = C_QuestLog or {}
    if QuestFlag(log.IsOnQuest, id) then return true end
    local done = id and completed(id)
    if done == nil or (done and not QuestFlag(log.IsRepeatableQuest, id)) then return false end
    local limits = player.requirements.quests[id]
    if not MeetsRequirements(limits, player) then return false end
    if limits and limits.exclusive then
        for _, other in ipairs(limits.exclusive) do
            if completed(other) ~= false or QuestFlag(log.IsOnQuest, other) ~= false then return false end
        end
    end
    local quest = source[12] == nil and id and QuestRecord(id)
    local classMask, raceMask = source[12] or (quest and quest[6]), source[13] or (quest and quest[9])
    local classOK, raceOK
    if classMask or quest then classOK = Allows(classMask, player.classID) end
    if raceMask or quest then raceOK = Allows(raceMask, player.raceID, player.faction) end
    if not classOK or not raceOK or (quest and not E.OwnFaction(quest[5], player.faction)) then return false end
    local required = source[9] or (quest and quest[3]) or 1
    if required > level then return false end
    local any = source[10] or (quest and quest[7]) or {}
    local unlocked = #any == 0
    for _, prerequisite in ipairs(any) do
        if completed(prerequisite) then unlocked = true; break end
    end
    if not unlocked then return false end
    for _, prerequisite in ipairs(source[11] or (quest and quest[8]) or {}) do
        if not completed(math.abs(prerequisite)) then return false end
    end
    local questLevel = source[6] or (quest and quest[4]) or 0
    if questLevel > level + 4 then return true, "Level " .. questLevel .. " quest" end
    return true
end

local function EligibleSource(source, id, player)
    if source[1] == "quest" or source[1] == "chest" then return source end
    -- Private locations can append an instance name or a reported drop rate.
    local name = source[5]
    if not name then return source end
    local vendors = player.requirements.vendors
    local merchant = name:match("^(.-) %(") or name
    local vendor = vendors[merchant]
    if not vendor then return source end
    -- Some catalog records also list the quartermaster's stock as its loot.
    local rank = vendor.ranks[id]
    if not rank or player.faction ~= vendor.side or not HasReputation(player, vendor.faction, "reaction", rank) then return end
    if source[1] == "vendor" then return source end
    return { "vendor", source[2], source[3], source[4], merchant, nil, vendor.side, source[8] }
end

local function RegionalCandidate(item, level)
    local required, itemLevel = item[2] or 0, item[3] or 0
    if required <= 1 and itemLevel == 0 then
        for _, source in ipairs(item[4]) do
            local questLevel = source[1] == "quest" and source[6]
            if questLevel and questLevel >= level - 6 and questLevel <= level + 4 then return true end
        end
    end
    if required <= 1 then return itemLevel >= level - 6 and itemLevel <= level + 10 end
    return required >= level - 6 and required <= level
end

-- One level's static item IDs, grouped by source zone. Quest availability,
-- faction, exact position and equipment are evaluated anew for each scan.
local levelIndex
local function IndexForLevel(items, level)
    if levelIndex and levelIndex.items == items and levelIndex.level == level then return levelIndex end
    local index = { items = items, level = level, all = {}, zones = {} }
    for id, item in pairs(items) do
        if (item[2] or 0) <= level then
            if RegionalCandidate(item, level) then index.all[#index.all + 1] = id end
            for _, source in ipairs(item[4]) do
                if sourceOrder[source[1]] and E.Located(source[2], source[3], source[4]) then
                    local zone = E.Zone(source[2])
                    local ids = index.zones[zone]
                    if not ids then ids = {}; index.zones[zone] = ids end
                    if ids[#ids] ~= id then ids[#ids + 1] = id end
                end
            end
        end
    end
    levelIndex = index
    return index
end

local function BetterSource(tier, note, order, distance, best)
    if not best then return true end
    if (note ~= nil) ~= (best.note ~= nil) then return note == nil end
    if tier ~= best.tier then return tier < best.tier end
    if order ~= best.order then return order < best.order end
    return distance < best.distance
end

local function BestSource(item, id, player, completed, localOnly)
    local best
    for index, record in ipairs(item[4]) do
        local mapID, x, y = record[2], record[3], record[4]
        local source = EligibleSource(record, id, player)
        local order = source and sourceOrder[source[1]]
        if order and E.OwnFaction(source[7], player.faction) and E.Located(mapID, x, y)
            and (E.Zone(mapID) == player.zone) == localOnly then
            local available, note = QuestNote(source, player, completed)
            if available then
                local tier, distance = E.Distance(player, mapID, x, y)
                if BetterSource(tier, note, order, distance, best) then
                    best = best or { itemID = id, name = item[1] }
                    best.tier, best.distance, best.note, best.order = tier, distance, note, order
                    best.mapID, best.x, best.y, best.source = mapID, x, y, source
                    best.rate = source[1] ~= "vendor" and item[5] and item[5][index] or nil
                end
            end
        end
    end
    return best
end

local function BetterUpgrade(a, b)
    if (a.note ~= nil) ~= (b.note ~= nil) then return a.note == nil end
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a.delta ~= b.delta then return a.delta > b.delta end
    if a.order ~= b.order then return a.order < b.order end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.itemID < b.itemID
end

local sharedSlot = { [12] = 11, [14] = 13 }
local function Score(candidate, compare)
    local result = compare:Get("item:" .. candidate.itemID)
    local planOnly = result.status ~= "upgrade" and candidate.tier == 0 and result.setPlan
    local breakEven = result.status ~= "upgrade" and candidate.tier == 0 and result.breakEven
    if result.status ~= "upgrade" and not planOnly and not breakEven then return nil, result.status == "pending" end
    candidate.slot = sharedSlot[result.slot] or result.slot
    candidate.empty, candidate.percent, candidate.delta = result.empty, result.percent, result.delta
    candidate.effects = result.effects
    candidate.effectNotes, candidate.planOnly = result.effectNotes, planOnly
    candidate.breakEven = breakEven
    candidate.estimatedProc = result.estimatedProc
    candidate.icon = result.item.icon
    candidate.detail = E.SourceLabel(candidate.source)
    return candidate
end

function E:CancelUpgrades()
    self.scan = nil
end

-- Only carried gear can change a comparison's stored-set options. Compare
-- links without bag positions so looting supplies and sorting bags are cheap.
local function BagEquipment()
    local bags = C_Container
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not (bags and bags.GetContainerNumSlots and bags.GetContainerItemID and bags.GetContainerItemLink and instant) then return end
    local links = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, bags.GetContainerNumSlots(bag) or 0 do
            local id = bags.GetContainerItemID(bag, slot)
            if issecretvalue and issecretvalue(id) then return end
            if id then
                local _, _, _, loc = instant(id)
                if loc ~= "" then
                    local link = bags.GetContainerItemLink(bag, slot)
                    if issecretvalue and issecretvalue(link) then return end
                    links[#links + 1] = link or tostring(id)
                end
            end
        end
    end
    table.sort(links)
    return table.concat(links, "\n")
end

-- Bound the work of a frame even when Gearwise needs several tooltip reads.
local function Batches(scan, list, visit, done, prioritize)
    local index = 1
    local function step()
        if E.scan ~= scan then return end
        if scan.visible and not scan.visible() then scan.nextBatch = step; return end
        if InCombatLockdown() then scan.nextBatch = step; scan.finished(); return end
        if prioritize and prioritize(step) then return end
        local start = debugprofilestop and debugprofilestop()
        local last, scored = math.min(index + 95, #list), 0
        while index <= last and scored < 18 do
            if visit(list[index]) ~= false then scored = scored + 1 end
            index = index + 1
            if start and debugprofilestop() - start >= 2 then break end
        end
        if index <= #list then C_Timer.After(0, step) else done() end
    end
    C_Timer.After(0, step)
end

function E:StartUpgrades(slot, finished, visible)
    local items = self:Data("gear").items
    local player = self.PlayerPosition()
    player.level, player.faction = UnitLevel("player"), UnitFactionGroup("player")
    player.classID = select(3, UnitClass("player"))
    player.raceID = UnitRace and select(3, UnitRace("player"))
    player.requirements = self:Data("gearRequirements") or { items = {}, quests = {}, vendors = {} }
    player.reputation = {}
    local index = IndexForLevel(items, player.level)
    local localResults, regionalBySlot, hasLocalSource, quests = {}, {}, {}, {}
    local readyLocal = 0
    local scan = { zone = player.zone, slot = slot, profile = Gearwise.profile, pending = {}, ready = {}, equipped = {},
        visible = visible, finished = finished, running = true, setOptions = {}, procOptions = {} }
    self.scan = scan
    local bagEquipment = BagEquipment()
    function scan:BagEquipmentChanged()
        if not self.checkBags then return false end
        self.checkBags = nil
        return bagEquipment == nil or bagEquipment ~= BagEquipment()
    end
    if GetInventoryItemID then
        for inventorySlot = 1, 19 do
            local id = GetInventoryItemID("player", inventorySlot)
            if id then scan.equipped[id] = true end
        end
    end

    local function completed(id)
        if quests[id] == nil then
            quests[id] = QuestFlag(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted, id)
        end
        return quests[id]
    end
    local function score(candidate)
        local upgrade, waiting = Score(candidate, Gearwise.Compare)
        scan.pending[candidate.itemID] = waiting and candidate or nil
        if not upgrade or (slot and upgrade.slot ~= slot) then return end
        if upgrade.planOnly then
            scan.setOptions[#scan.setOptions + 1] = upgrade
        elseif upgrade.breakEven then
            scan.procOptions[#scan.procOptions + 1] = upgrade
        elseif upgrade.tier == 0 then
            localResults[#localResults + 1] = upgrade
            if not upgrade.note then readyLocal = readyLocal + 1 end
        else
            local prior = regionalBySlot[upgrade.slot]
            if not prior or BetterUpgrade(upgrade, prior) then regionalBySlot[upgrade.slot] = upgrade end
        end
    end
    local function publish()
        table.sort(localResults, BetterUpgrade)
        table.sort(scan.setOptions, BetterUpgrade)
        table.sort(scan.procOptions, function(a, b)
            if a.breakEven ~= b.breakEven then return a.breakEven < b.breakEven end
            return BetterUpgrade(a, b)
        end)
        scan.nearby, scan.elsewhere = localResults, {}
        if readyLocal < 6 then
            for _, result in pairs(regionalBySlot) do scan.elsewhere[#scan.elsewhere + 1] = result end
            table.sort(scan.elsewhere, BetterUpgrade)
        else
            for id, candidate in pairs(scan.pending) do
                if candidate.tier ~= 0 then scan.pending[id], scan.ready[id] = nil, nil end
            end
        end
        scan.running, scan.checkingElsewhere = false, false
        finished(scan)
    end
    local function takeReady()
        local list = {}
        for id in pairs(scan.ready) do
            if scan.pending[id] then list[#list + 1] = scan.pending[id] end
        end
        scan.ready = {}
        return list
    end
    -- Item data can arrive while another batch is still being scored. Keep
    -- those arrivals and revisit only comparisons whose inputs just loaded.
    function scan:resume()
        if (visible and not visible()) or InCombatLockdown() then return end
        if self.nextBatch then
            C_Timer.After(0, self.nextBatch)
            self.nextBatch = nil
            return
        end
        if self.running or self.retryQueued or not next(self.ready) then return end
        self.retryQueued = true
        C_Timer.After(0.2, function()
            self.retryQueued = false
            if E.scan ~= self or (visible and not visible()) then return end
            local list = takeReady()
            if #list == 0 then return end
            self.running = true
            Batches(self, list, score, publish)
        end)
    end

    local function inspect(id, localOnly)
        if hasLocalSource[id] then return false end
        local compare = Gearwise.Compare
        if compare.MayFit and not compare:MayFit(id, slot) then return false end
        if not MeetsRequirements(player.requirements.items[id], player) then return false end
        local candidate = BestSource(items[id], id, player, completed, localOnly)
        -- Older local gear can fall outside the regional level window. Keep
        -- its reachable alternative when the nearby source is locked.
        if localOnly and (not candidate or candidate.note) then
            local other = BestSource(items[id], id, player, completed, false)
            if other and (not candidate or not other.note) then candidate = other end
        end
        if candidate then
            if localOnly then hasLocalSource[id] = true end
            score(candidate)
        end
        return candidate ~= nil
    end
    -- A cold cache can make a well-stocked zone look empty. Revisit arrivals
    -- before spending another frame on distant sources.
    local function prioritizeArrivals(resume)
        if readyLocal >= 6 then publish(); return true end
        if not next(scan.ready) then return false end
        Batches(scan, takeReady(), score, function() C_Timer.After(0, resume) end)
        return true
    end
    Batches(scan, index.zones[player.zone] or {}, function(id) return inspect(id, true) end, function()
        if readyLocal >= 6 then publish(); return end
        table.sort(localResults, BetterUpgrade)
        scan.nearby, scan.elsewhere, scan.checkingElsewhere = localResults, {}, true
        finished(scan)
        Batches(scan, index.all, function(id) return inspect(id, false) end, publish, prioritizeArrivals)
    end)
end

function E:UpgradeItemArrived(id)
    local scan = self.scan
    if not scan or not next(scan.pending) then return end
    if scan.equipped[id] then
        for waiting in pairs(scan.pending) do scan.ready[waiting] = true end
    elseif scan.pending[id] then
        scan.ready[id] = true
    else
        return
    end
    scan:resume()
end
