local _, ns = ...
if not ns.Explorer.loaded then return end
local E = ns.Explorer
local Guide = E.Leveling
local empty = {}

local function safe(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return safe(a), safe(b) end
end

local function number(value)
    value = safe(value)
    if type(value) == "number" and value == value and math.abs(value) < math.huge then return value end
end

local function modules()
    return Questie and Questie.API and Questie.API.isReady and QuestieLoader and QuestieLoader._modules or empty
end

local function reward(id, logged, level, questLevel, questXP)
    local native = logged and number(read(GetQuestLogRewardXP, id))
    if native and native >= 0 then return native end
    local dbXP = questXP and number(read(questXP.GetQuestLogRewardXP, questXP, id))
    if dbXP and dbXP > 0 then return dbXP, true end
    if not questLevel or questLevel <= 0 then return end
    local scale = math.max(0.1, 1 - math.max(0, level - questLevel - 5) * 0.2)
    return math.floor((questLevel * 95 + 100) * scale), true
end

local function logEntries()
    local entries, used = {}, 0
    local count, total = read(C_QuestLog.GetNumQuestLogEntries)
    for i = 1, number(count) or 0 do
        local info = read(C_QuestLog.GetInfo, i)
        local id = info and number(info.questID)
        if id and id > 0 and not safe(info.isHeader) then
            used = used + 1
            if read(C_QuestLog.IsFailed, id) ~= true and safe(info.isTask) ~= true then entries[id] = info end
        end
    end
    local limit = number(read(C_QuestLog.GetMaxNumQuestsCanAccept)) or number(MAX_QUESTLOG_QUESTS)
    return entries, limit and math.max(0, limit - (number(total) or used))
end

local function repeatable(db, id)
    if read(C_QuestLog.IsRepeatableQuest, id) == true then return true end
    local flags = db and number(read(db.QueryQuestSingle, id, "specialFlags"))
    return flags and flags % 2 == 1
end

local function objectiveWork(id, pace)
    local seconds = 0
    for _, obj in ipairs(read(C_QuestLog.GetQuestObjectives, id) or empty) do
        if safe(obj.finished) ~= true then
            local left = math.max(1, (number(obj.numRequired) or 1) - (number(obj.numFulfilled) or 0))
            local kind = safe(obj.type)
            seconds = seconds + 20 + left * (kind == "item" and pace * 1.7 or kind == "object" and 12 or pace)
        end
    end
    return math.max(40, seconds)
end

local function point(c, x, y, mapID, name)
    if not (number(c) and number(x) and number(y) and number(mapID)) then return end
    return { cont = c, x = x, y = y, mapID = mapID, name = safe(name) }
end

local function collectQuests(wf, origin, level, pace, log, slots, provider, dungeonIDs, onlyTurnIns, tick)
    local data, reason = wf.QuestRouteData:Collect(origin.mapID, origin, {
        pickups = not onlyTurnIns and (slots == nil or slots > 0), turnins = true, avoidTowns = wf:GetSetting("questRouteAvoidTowns"),
        levelAbove = 2, levelBelow = 5, skipLevelRange = true,
    }, tick)
    local groups = {}
    for _, stage in ipairs(data and data.tasks or empty) do
        local id = stage.questID
        if not (stage.optional and dungeonIDs[id]) then
            local q = groups[id]
            if not q then
                q = { id = id, title = stage.quest, stages = {} }
                groups[id] = q
            end
            for _, p in ipairs(stage.candidates) do p.cont, p.mapID = origin.cont, origin.mapID end
            q.stages[#q.stages + 1] = stage
            if stage.kind == "turnin" then q.hasTurnin = true end
        end
    end
    for id, info in pairs(log) do
        tick()
        local complete = read(C_QuestLog.IsComplete, id) == true
        local q = groups[id]
        -- Questie's model can lag behind the game immediately after acceptance
        -- or completion. Use the live state for the first waypoint in that case.
        local loggedStage = q and q.stages[1]
        if not loggedStage or loggedStage.optional or (complete and loggedStage.kind ~= "turnin") then
            groups[id] = nil
            if complete or (not onlyTurnIns and not dungeonIDs[id]) then
                local p = point(wf.QuestWaypoints:GetLocation(id, tick))
                if p and p.cont == origin.cont then
                    local title = safe(info.title) or ("Quest " .. id)
                    local stage = { kind = complete and "turnin" or "objective", candidates = { p },
                        label = complete and (p.name or "Quest turn-in") or (p.name or "Current objective") }
                    if not complete then stage.seconds = objectiveWork(id, pace) end
                    groups[id] = { id = id, title = title, stages = { stage }, hasTurnin = complete }
                end
            end
        end
    end
    local quests, db = {}, provider.QuestieDB
    local questField = db and db.QueryQuestSingle
    if ns.QuestieFieldReader then questField = ns:QuestieFieldReader("Quest", questField) end
    for id, q in pairs(groups) do
        local info = log[id]
        local complete = info and read(C_QuestLog.IsComplete, id) == true
        local active = info and (complete or not dungeonIDs[id])
        local pickup = not info and q.stages[1].optional and q.hasTurnin and not repeatable(db, id)
        if complete or (not onlyTurnIns and (active or pickup)) then
            local questLevel = (info and number(info.level)) or number(read(questField, id, "questLevel"))
            q.xp, q.estimatedXP = reward(id, info, level, questLevel, provider.QuestXP)
            q.complete = complete
            q.partial = not q.hasTurnin or (data and data.incomplete and data.incomplete[id]) or nil
            quests[#quests + 1] = q
        end
    end
    table.sort(quests, function(a, b) return a.id < b.id end)
    return quests, reason
end

local function visibleMobs(level, rested, pace)
    local rows, mobs, xp, seen = {}, 0, 0, {}
    local units = { "target", "mouseover" }
    for _, plate in ipairs(read(C_NamePlate and C_NamePlate.GetNamePlates) or empty) do
        local unit = safe(plate.namePlateUnitToken)
        if type(unit) == "string" then units[#units + 1] = unit end
    end
    for _, unit in ipairs(units) do
        local guid = read(UnitGUID, unit)
        if type(guid) == "string" and not seen[guid] and read(UnitCanAttack, "player", unit) == true
            and read(UnitIsPlayer, unit) ~= true and read(UnitIsDeadOrGhost, unit) ~= true
            and read(UnitIsTapDenied, unit) ~= true then
            seen[guid] = true
            local mob = number(read(UnitLevel, unit))
            local kind = read(UnitClassification, unit)
            local base = mob and mob > 0 and Guide.KillXP(level, mob, 0) or 0
            if base > 0 and (kind == "normal" or kind == "rare") then
                local title = kind == "rare" and read(UnitName, unit)
                if type(title) == "string" then
                    rows[#rows + 1] = { key = "rare:" .. guid, title = title, kind = "rare", step = "Rare in sight",
                        xp = Guide.KillXP(level, mob, rested), estimatedXP = true, trip = 0, work = pace + 10 }
                else
                    mobs, xp = mobs + 1, xp + base
                end
            end
        end
    end
    if mobs >= 3 then
        local kills = math.max(1, math.floor(300 / (pace * (1 + 2 / mobs))))
        local base = xp / mobs * kills
        rows[#rows + 1] = { key = "grind", title = "Grind nearby mobs", kind = "grind", work = 300, trip = 0,
            step = ("%d suitable mobs in sight · about %d kills"):format(mobs, kills),
            xp = base + math.min(base, rested / 2), estimatedXP = true }
    end
    return rows
end

local dungeonIDs = {}
for _, dungeon in ipairs(Guide.dungeons) do
    for _, id in ipairs(dungeon.quests) do dungeonIDs[id] = true end
end

local function dungeonPoint(wf, origin, dungeon, zoneDB)
    local best, distance
    local function consider(mapID, x, y)
        if not E.Located(mapID, x, y) then return end
        local c, wx, wy = wf.MapToWorld(mapID, x, y)
        local p = point(c, wx, wy, mapID)
        if not p then return end
        local yards = Guide.Distance(origin, p)
        if not best or yards < distance then best, distance = p, yards end
    end
    local e = dungeon.entrance
    if e then consider(e.mapID, e.x, e.y) end
    if best and e.mainDoor then return best end
    for _, entry in pairs(zoneDB and read(zoneDB.GetDungeons, zoneDB) or empty) do
        if entry[1] == dungeon.name then
            for _, loc in ipairs(entry[4] or empty) do
                local mapID = read(zoneDB.GetUiMapIdByAreaId, zoneDB, loc[1])
                if number(loc[2]) and number(loc[3]) then consider(mapID, loc[2] / 100, loc[3] / 100) end
            end
        end
    end
    return best
end

local function collectDungeons(wf, origin, log, level, provider)
    local rows = {}
    for _, dungeon in ipairs(Guide.dungeons) do
        local count, xp, unfinished, estimated = 0, 0, {}, false
        for _, id in ipairs(dungeon.quests) do
            local info = log[id]
            if info and not read(C_QuestLog.IsComplete, id) then
                count = count + 1
                local amount, estimate = reward(id, info, level, number(info.level), provider.QuestXP)
                xp, estimated = xp + (amount or 0), estimated or estimate
                unfinished[#unfinished + 1] = safe(info.title) or ("Quest " .. id)
            end
        end
        if count > 0 or (level >= dungeon.lo and level <= dungeon.hi) then
            local entrance = dungeonPoint(wf, origin, dungeon, provider.ZoneDB)
            local title = dungeon.name
            local summary = ("Levels %d–%d · %d unfinished quest%s in your log"):format(dungeon.lo, dungeon.hi, count, count == 1 and "" or "s")
            rows[#rows + 1] = { key = "dungeon:" .. title, title = title, kind = "dungeon", step = summary,
                point = entrance, questCount = count, questXP = xp, questNames = unfinished,
                estimatedXP = estimated,
                distance = entrance and Guide.Distance(origin, entrance) or math.huge }
        end
    end
    table.sort(rows, function(a, b)
        if a.questCount ~= b.questCount then return a.questCount > b.questCount end
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.title < b.title
    end)
    return rows
end

function Guide:Position()
    local wf = Wayfinder
    if not (wf and wf.db and wf.QuestRouteData and wf.QuestWaypoints) then return end
    local p = point(wf.GetPlayerWorld())
    if p then p.mapID = E.Zone(p.mapID) end
    return p
end

function Guide:Collect(origin, skipped, tick, turnInRun, ignored)
    local result = { rows = {}, dungeons = {}, turnIns = {}, byTurnIn = {}, byQuest = {}, byKey = {}, origin = origin }
    local level = number(read(UnitLevel, "player"))
    local cap = number(read(GetMaxPlayerLevel)) or 60
    if not level or level < 1 then return result end
    local provider = modules()
    local log, slots = logEntries()
    result.logFull, result.hasQuestie = slots == 0, provider ~= empty
    local xpCounter = MiniQoLRuntime and MiniQoLRuntime.namespaces.XPCounter
    local pace = xpCounter and xpCounter.RecentKillSeconds and xpCounter.RecentKillSeconds() or 27
    pace = math.max(8, pace)
    local _, runSpeed = read(GetUnitSpeed, "player")
    local speed = math.max(7, number(runSpeed) or 7)
    result.dungeons = collectDungeons(Wayfinder, origin, log, level, provider)
    local atCap, nearFull = level >= cap, slots and slots <= 10
    if atCap then result.message = "You are at the level cap." end
    if not atCap or nearFull or turnInRun then
        local quests, reason = collectQuests(Wayfinder, origin, level, pace, log, slots, provider, dungeonIDs, atCap, tick)
        result.reason = reason
        if nearFull or turnInRun then
            result.turnIns, result.turnInCount = self.TurnIns(quests, origin, speed)
            result.offerTurnIns = nearFull and result.turnInCount >= 5
            for _, row in ipairs(result.turnIns) do
                for _, id in ipairs(row.ids) do result.byTurnIn[id] = row end
            end
        end
        if not atCap then
            local activities = visibleMobs(level, math.max(0, number(read(GetXPExhaustion)) or 0), pace)
            result.rows = self.Rank(quests, activities, origin, speed, pace, skipped, ignored)
        end
    end
    for _, row in ipairs(result.rows) do
        result.byKey[row.key] = row
        for _, id in ipairs(row.ids or empty) do result.byQuest[id] = row end
    end
    for _, row in ipairs(result.dungeons) do result.byKey[row.key] = row end
    return result
end
