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

local function reward(id, logged, level, questLevel, questXP, future)
    local native = logged and number(read(GetQuestLogRewardXP, id))
    if native and native >= 0 then return native end
    local dbXP = questXP and number(read(questXP.GetQuestLogRewardXP, questXP, id))
    if dbXP and dbXP > 0 then return dbXP, true end
    -- Do not promote a chain on a made-up level-based payoff.
    if future then return 0, true end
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

local function remaining(obj)
    if safe(obj.finished) == true then return 0 end
    local need, got = number(obj.numRequired), number(obj.numFulfilled)
    if need and need > 0 then return math.max(0, need - (got or 0)) end
    return 1
end

local function nativeParts(rows)
    local parts = {}
    for _, obj in ipairs(rows) do
        local left = remaining(obj)
        if left > 0 then
            parts[#parts + 1] = { remaining = left, objectiveType = safe(obj.type) }
        end
    end
    return parts
end

-- Save just the static requirements, never progress or character names.
-- Questie's unaccepted ObjectiveData often contains IDs but no counts.
local function requirements(log)
    local counts = ns.db and ns.db.nextUpCounts or {}
    if ns.db then ns.db.nextUpCounts = counts end
    local live = {}
    for id in pairs(log) do
        local rows = read(C_QuestLog.GetQuestObjectives, id) or empty
        live[id] = rows
        for i, obj in ipairs(rows) do
            local n = number(obj.numRequired)
            if n and n > 0 then
                counts[id] = counts[id] or {}
                counts[id][i] = n
            end
        end
    end
    return counts, live
end

-- Use only pure monster drops. Items from vendors, chests and mixed
-- sources must not generate phantom kill XP. Questie reports percentages.
local function itemWork(stage, db, ctx)
    local item = db and read(db.GetItem, db, stage.targetID)
    if not item or item.Hidden then return end
    local single, total, n = nil, 0, 0
    for _, source in ipairs(item.Sources or empty) do
        if source.Type ~= "monster" or source.Vendor then
            stage.gather = true
            return
        end
        local drop = read(db.GetItemDroprate, stage.targetID, source.Id)
        local percent = number(type(drop) == "table" and drop[1] or drop)
        if percent and percent > 0 and percent <= 100 then
            total, n = total + percent / 100, n + 1
        end
        single = source.Id
    end
    if not single then return end
    local chance = n > 0 and total / n or 1 / 1.7
    if #item.Sources == 1 then
        stage.mobID = single
        -- Blend a few observed drops with the prior, once per kill. Delayed
        -- loot and repeated log updates must not count as additional trials.
        if not stage.optional and ctx.counter and ctx.counter.TargetPace and stage.key then
            local old = Guide.drops[stage.key]
            local _, _, serial, kills = ctx.counter.TargetPace(single, ctx.level, ctx.party, old and old.serial)
            if not old or old.party ~= ctx.party or old.remaining < stage.remaining
                or GetTime() - old.time > 300 or old.npc ~= single then
                old = { npc = single, party = ctx.party, trials = 0, drops = 0, remaining = stage.remaining }
                kills = 0
            end
            old.trials = old.trials + kills
            old.drops = math.min(old.trials, old.drops + old.remaining - stage.remaining)
            old.remaining, old.serial, old.time = stage.remaining, serial, GetTime()
            Guide.drops[stage.key] = old
            chance = (chance * 6 + old.drops) / (6 + old.trials)
        end
    end
    stage.kills = stage.remaining / math.max(0.01, chance)
end

local function enrich(q, live, db, npcField, ctx)
    local mapped = {}
    for _, stage in ipairs(q.stages) do
        if stage.kind == "objective" and not stage.parts then
            local index = stage.objectiveIndex
            local obj = live and live[index]
            if obj and safe(obj.type) == stage.objectiveType and number(obj.numRequired) then
                stage.remaining = remaining(obj)
                mapped[index] = true
            end
            if stage.objectiveType == "monster" then
                stage.mobID = stage.targetID
            elseif stage.objectiveType == "item" and stage.targetID then
                itemWork(stage, db, ctx)
            end
            if stage.mobID then
                local lo = number(read(npcField, stage.mobID, "minLevel"))
                local hi = number(read(npcField, stage.mobID, "maxLevel"))
                if lo and lo > 0 then stage.mobLevel = hi and hi >= lo and (lo + hi) / 2 or lo end
            end
        end
    end
    if q.partial and not q.stages[1].parts then
        local seconds = 0
        for i, obj in ipairs(live or empty) do
            if not mapped[i] then seconds = seconds + remaining(obj) * ctx.pace end
        end
        q.missingWork = seconds
    end
end

-- Cache directed terrain legs separately from the Zone planner so Next Up
-- can learn paths without starting a zone route or cancelling its jobs.
local function walking(wf, origin, data, ctx)
    local walk = Guide.walk
    local style = wf.Navigation and wf.Navigation.GetRouteStyle and wf.Navigation:GetRouteStyle()
    local policy = table.concat({ tostring(style), tostring(wf:GetSetting("questRouteRoads")),
        tostring(wf:GetSetting("questRouteDry")), tostring(ctx.level) }, ":")
    if walk and (walk.mapID ~= origin.mapID or walk.cont ~= origin.cont or walk.policy ~= policy) then
        walk:Cancel()
        Guide.walk, walk = nil, nil
    end
    if not (wf.QuestRouteWalking and data) then return end
    if not walk then
        walk = wf.QuestRouteWalking.New(origin.cont, origin.mapID)
        walk.policy, Guide.walk = policy, walk
    end
    walk:SetTowns(data.towns or {}, ctx.tick)
    if walk.samples == 0 then walk.ratio = 1.3 end
    local metric = walk:Snapshot(ctx.tick)
    local cache = {}
    ctx.distance = function(a, b)
        if a.cont ~= b.cont then return math.huge end
        if a.mapID ~= origin.mapID or b.mapID ~= origin.mapID then return Guide.Distance(a, b) * 1.3 end
        local row = cache[a]
        if not row then row = {}; cache[a] = row end
        if not row[b] then row[b] = metric:Estimate(a, b) end
        return row[b]
    end
    if wf:GetSetting("questRouteWalk") then ctx.walk = walk end
end

Guide.drops = {}

local function point(c, x, y, mapID, name)
    if not (number(c) and number(x) and number(y) and number(mapID)) then return end
    return { cont = c, x = x, y = y, mapID = mapID, name = safe(name) }
end

local function forecast(origin, ctx, skipped, ignored, dungeonIDs)
    local prep = E.Prep
    if not (prep and prep.Unlocks and ctx.plan) then return end
    local db, providers = prep.Provider()
    if not (db and db.IsDoableVerbose and Questie and Questie.db and Questie.db.char and Questie.db.char.complete) then return end
    local zones = providers.ZoneDB
    local area = number(read(zones.GetAreaIdByUiMapId, zones, origin.mapID))
    if not area or area <= 0 then return end
    local records = prep.ZoneRecords(area)
    if not records and ctx.deferZone then
        ctx.scanArea = area
        return
    end
    ctx.records = records or prep.ZoneRecords(area, ctx.tick)
    local gates = prep.Unlocks(ctx.records, prep.Character(), ctx.tick)
    for id in pairs(gates) do
        if skipped["quest:" .. id] or ignored and ignored[id] or dungeonIDs[id]
            or repeatable(db, id) then gates[id] = nil end
    end
    return gates
end

local function collectQuests(wf, origin, ctx, log, provider, dungeonIDs, onlyTurnIns)
    local level, slots, tick = ctx.level, ctx.slots, ctx.tick
    local counts, live = requirements(log)
    local data, reason = wf.QuestRouteData:Collect(origin.mapID, origin, {
        pickups = not onlyTurnIns and (slots == nil or slots > 0), turnins = true, avoidTowns = wf:GetSetting("questRouteAvoidTowns"),
        levelAbove = 2, levelBelow = 5, skipLevelRange = true, requirements = counts, unlocks = ctx.unlocks,
    }, tick)
    walking(wf, origin, data, ctx)
    local groups = {}
    local function append(stage, gates)
        local id = stage.questID
        if not (stage.optional and dungeonIDs[id]) then
            local q = groups[id]
            if not q then
                q = { id = id, title = stage.quest, stages = {}, gates = gates }
                groups[id] = q
            end
            for _, p in ipairs(stage.candidates) do p.cont, p.mapID = origin.cont, origin.mapID end
            q.stages[#q.stages + 1] = stage
            if stage.kind == "turnin" then q.hasTurnin = true end
        end
    end
    for _, stage in ipairs(data and data.tasks or empty) do append(stage) end
    for _, stage in ipairs(data and data.forecast or empty) do
        local id = stage.questID
        local gates = ctx.unlocks and ctx.unlocks[id]
        if gates and not log[id] and (not groups[id] or groups[id].gates) then append(stage, gates) end
    end
    for id, info in pairs(log) do
        tick()
        local complete = read(C_QuestLog.IsComplete, id) == true
        local q = groups[id]
        -- Questie's model can lag behind the game immediately after acceptance
        -- or completion. Use the live state for the first waypoint in that case.
        local loggedStage = q and q.stages[1]
        if not loggedStage or loggedStage.optional or (complete ~= (loggedStage.kind == "turnin")) then
            groups[id] = nil
            if complete or (not onlyTurnIns and not dungeonIDs[id]) then
                local p = point(wf.QuestWaypoints:GetLocation(id, tick))
                if p and p.cont == origin.cont then
                    local title = safe(info.title) or ("Quest " .. id)
                    local stage = { kind = complete and "turnin" or "objective", candidates = { p },
                        label = complete and (p.name or "Quest turn-in") or (p.name or "Current objective") }
                    if not complete then stage.parts = nativeParts(live[id]) end
                    groups[id] = { id = id, title = title, stages = { stage }, hasTurnin = complete }
                end
            end
        end
    end
    local quests, db = {}, provider.QuestieDB
    local questField = db and db.QueryQuestSingle
    local npcField = db and db.QueryNPCSingle
    if ns.QuestieFieldReader then questField = ns:QuestieFieldReader("Quest", questField) end
    if ns.QuestieFieldReader then npcField = ns:QuestieFieldReader("Npc", npcField) end
    for id, q in pairs(groups) do
        tick()
        local info = log[id]
        local complete = info and read(C_QuestLog.IsComplete, id) == true
        local active = info and (complete or not dungeonIDs[id])
        local pickup = not info and q.stages[1].optional and q.hasTurnin and not repeatable(db, id)
        if complete or (not onlyTurnIns and (active or pickup)) then
            local questLevel = (info and number(info.level)) or number(read(questField, id, "questLevel"))
            q.xp, q.estimatedXP = reward(id, info, level, questLevel, provider.QuestXP, q.gates)
            q.level = questLevel and questLevel > 0 and questLevel or level
            q.complete = complete
            q.partial = not q.hasTurnin or (data and data.incomplete and data.incomplete[id]) or nil
            if not complete then enrich(q, live[id], db, npcField, ctx) end
            local record = ctx.records and ctx.records[id]
            local nextID = record and record.nextQuest or number(read(questField, id, "nextQuestInChain"))
            if nextID and nextID > 0 and not log[nextID] and not read(C_QuestLog.IsQuestFlaggedCompleted, nextID) then
                local name = read(questField, nextID, "name")
                if type(name) == "string" then q.nextQuest = name end
            end
            quests[#quests + 1] = q
        end
    end
    table.sort(quests, function(a, b) return a.id < b.id end)
    return quests, reason
end

local function visibleMobs(ctx)
    local rested, pace = ctx.rested, ctx.pace
    local rows, mobs, xp, seconds, seen = {}, 0, 0, 0, {}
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
            local npc = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
            local base, measured = 0, nil
            if mob and mob > 0 then base, measured = Guide.BaseKill(ctx, mob, npc) end
            local time = math.max(8, measured or pace)
            if base > 0 and (kind == "normal" or kind == "rare") then
                local title = kind == "rare" and read(UnitName, unit)
                if type(title) == "string" then
                    rows[#rows + 1] = { key = "rare:" .. guid, title = title, kind = "rare", step = "Rare in sight",
                        xp = Guide.WithRest(base, rested), estimatedXP = true, trip = 0, work = time + 10 }
                else
                    mobs, xp, seconds = mobs + 1, xp + base, seconds + time
                end
            end
        end
    end
    if mobs >= 3 then
        local kills = math.max(1, math.floor(300 / (seconds / mobs * (1 + 2 / mobs))))
        local base = xp / mobs * kills
        rows[#rows + 1] = { key = "grind", title = "Grind nearby mobs", kind = "grind", work = 300, trip = 0,
            step = ("%d suitable mobs in sight · about %d kills"):format(mobs, kills),
            xp = Guide.WithRest(base, rested), estimatedXP = true }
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

function Guide:Collect(origin, skipped, tick, turnInRun, ignored, deferZone)
    local result = { rows = {}, dungeons = {}, turnIns = {}, byTurnIn = {}, byQuest = {}, byKey = {}, origin = origin }
    local level = number(read(UnitLevel, "player"))
    local cap = number(read(GetMaxPlayerLevel)) or 60
    if not level or level < 1 then return result end
    local provider = modules()
    local log, slots = logEntries()
    local tracking = self.following
    local first = tracking and tracking.ids and tracking.ids[1]
    if first and not log[first] then result.unaccepted = first end
    result.logFull, result.hasQuestie = slots == 0, provider ~= empty
    local xpCounter = MiniQoLRuntime and MiniQoLRuntime.namespaces and MiniQoLRuntime.namespaces.XPCounter
    local pace = xpCounter and xpCounter.RecentKillSeconds and xpCounter.RecentKillSeconds() or 27
    pace = math.max(8, pace)
    local _, runSpeed = read(GetUnitSpeed, "player")
    local speed = math.max(7, number(runSpeed) or 7)
    local ctx = { level = level, slots = slots, tick = tick, pace = pace, counter = xpCounter,
        party = math.max(1, number(read(GetNumGroupMembers)) or 1),
        rested = math.max(0, number(read(GetXPExhaustion)) or 0),
        plan = Wayfinder.RoutePlanner and Wayfinder.RoutePlanner.Plan,
        followIDs = self.following and self.following.loop and self.following.ids,
        timeScale = self.timeScale }
    result.dungeons = collectDungeons(Wayfinder, origin, log, level, provider)
    local atCap, nearFull = level >= cap, slots and slots <= 10
    if atCap then result.message = "You are at the level cap." end
    if not atCap or nearFull or turnInRun then
        if not atCap and not turnInRun then
            ctx.deferZone = deferZone
            ctx.unlocks = forecast(origin, ctx, skipped, ignored, dungeonIDs)
            result.scanArea = ctx.scanArea
        end
        local quests, reason = collectQuests(Wayfinder, origin, ctx, log, provider, dungeonIDs, atCap)
        result.reason = reason
        result.walk = ctx.walk
        if nearFull or turnInRun then
            result.turnIns, result.turnInCount = self.TurnIns(quests, origin, speed, ctx)
            result.offerTurnIns = nearFull and result.turnInCount >= 5
            for _, row in ipairs(result.turnIns) do
                for _, id in ipairs(row.ids) do result.byTurnIn[id] = row end
            end
        end
        if not atCap then
            local activities = visibleMobs(ctx)
            result.rows, result.followedLoop = self.Rank(quests, activities, origin, speed, pace, skipped, ignored, ctx)
        end
    end
    for _, row in ipairs(result.rows) do
        result.byKey[row.key] = row
        if not row.loop then
            for _, id in ipairs(row.ids or empty) do result.byQuest[id] = row end
        end
    end
    for _, row in ipairs(result.dungeons) do result.byKey[row.key] = row end
    return result
end
