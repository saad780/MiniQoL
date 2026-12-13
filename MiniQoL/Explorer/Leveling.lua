local _, ns = ...
if not ns.Explorer.loaded then return end
local Guide = {}
ns.Explorer.Leveling = Guide

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

function Guide.Distance(a, b)
    if a.cont ~= b.cont then return math.huge end
    return sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
end

function Guide.KillXP(level, mob, rested)
    local gray = level <= 5 and 0 or (level <= 39 and level - 5 - floor(level / 10) or level - 1 - floor(level / 5))
    if mob <= gray or mob > level + 3 then return 0 end
    local difference = mob - level
    local scale = difference >= 0 and (1 + difference * 0.05) or (1 + difference / max(8, level - gray + 2))
    local base = (level * 5 + 45) * scale
    return base + min(base, rested / 2)
end

-- Rest is a budget for the whole itinerary. A measured kill already
-- reflects the actual party share, while a cold estimate uses equal shares.
function Guide.WithRest(base, rested)
    return base + min(base, (rested or 0) / 2)
end

function Guide.BaseKill(ctx, level, npc)
    local xp, pace
    if npc and ctx.counter and ctx.counter.TargetPace then
        xp, pace = ctx.counter.TargetPace(npc, ctx.level, ctx.party)
    end
    local base = Guide.KillXP(ctx.level, level, 0)
    if base == 0 then return 0, pace end
    return xp or base / (ctx.party or 1), pace
end

-- The native marker may represent several objectives. It has no reliable
-- camp identity, so never share those kills with another quest.
local function effort(stage, point, quest, ctx, camps)
    if stage.bagItem then return 5, 0 end
    if stage.kind == "pickup" then return 18, 0 end
    if stage.kind == "turnin" then return 12, 0 end
    if stage.parts then
        local seconds, xp = 0, 0
        for _, part in ipairs(stage.parts) do
            local work, gain = effort(part, point, quest, ctx, camps)
            seconds, xp = seconds + work, xp + gain
        end
        return max(40, seconds), xp
    end
    if stage.seconds then return stage.seconds, 0 end
    local kind, count = stage.objectiveType, stage.remaining or 1
    if kind == "object" or stage.gather then return 20 + count * 12, 0 end
    local kills = stage.kills or (kind == "monster" and count)
    if not kills or not ctx.level then
        return 20 + count * ctx.pace * (kind == "item" and 1.7 or 1), 0
    end
    local level = stage.mobLevel or quest.level or ctx.level
    local base, pace = Guide.BaseKill(ctx, level, stage.mobID)
    local setup, extra, credited = 20, kills, stage.unknownCount and min(1, kills) or kills
    -- Two active quests can progress from the same kill. Only merge
    -- confirmed targets at the same camp. A future pickup may come later.
    if stage.mobID and not stage.optional then
        local prior = camps[stage.mobID]
        if prior and Guide.Distance(prior.point, point) <= 90 then
            setup = 0
            extra, credited = max(0, kills - prior.count), max(0, credited - prior.count)
            prior.count = max(prior.count, kills)
        else
            camps[stage.mobID] = { count = kills, point = point }
        end
    end
    return (extra > 0 and setup or 0) + extra * max(8, pace or ctx.pace), base * credited
end

local order = { pickup = 1, objective = 2, turnin = 3 }
local function straight(a, b) return Guide.Distance(a, b) * 1.3 end

-- Use the zone planner for the whole pickup -> camp -> turn-in sequence.
-- Retain a small fallback for single markers and unavailable route modules.
local function route(tasks, ctx)
    if ctx.plan and #tasks > 1 then
        -- This is a fixed proposal. Check capacity in stop order below:
        -- the prerequisite turn-in can release the follow-up's slot.
        local plan = ctx.plan(tasks, ctx.origin, { distance = ctx.distance, tick = ctx.tick,
            slots = #tasks, worth = math.huge, preview = true })
        if #plan.stops == #tasks then return plan.stops end
        return
    end
    local remaining, stops, from = {}, {}, ctx.origin
    for i, stage in ipairs(tasks) do remaining[i] = stage end
    while #remaining > 0 do
        local index, point, best, priority
        for i, stage in ipairs(remaining) do
            for _, p in ipairs(stage.candidates) do
                local rank = order[stage.kind]
                local cost = ctx.distance(from, p) + (p.penalty or 0)
                if cost < math.huge and (not priority or rank < priority or (rank == priority and cost < best)) then
                    index, point, best, priority = i, p, cost, rank
                end
            end
        end
        if not point then return end
        stops[#stops + 1] = { task = table.remove(remaining, index), point = point }
        from = point
    end
    return stops
end

-- Apply the zone forecast to private task copies. A locked pickup must
-- follow every prerequisite. A child must be picked up before its parent
-- leaves the log. The route planner also rejects cycles in these edges.
local function linkQuests(quests, stages, records)
    local function after(task, before)
        if not task or not before then return false end
        if not rawget(task, "after") then
            local copy = {}
            for i, key in ipairs(task.after or {}) do copy[i] = key end
            task.after = copy
        end
        task.after[#task.after + 1] = before.key
        return true
    end
    for _, q in ipairs(quests) do
        local pickup = stages[q.id].pickup
        local record = records and records[q.id]
        if record then
            for _, other in ipairs(record.exclusive) do if stages[other] then return false end end
            local parent = stages[record.parent]
            if parent and pickup and not after(parent.turnin, pickup) then return false end
            for _, id in ipairs(record.breadcrumbs) do
                if pickup and stages[id] and not after(pickup, stages[id].turnin) then return false end
            end
        end
        for _, req in ipairs(q.gates or {}) do
            local pre = stages[req.id]
            local kind = req.accept and "pickup" or "turnin"
            if not pre or not after(pickup, pre[kind]) then return false end
        end
    end
    return true
end

local function itinerary(quests, ctx)
    local tasks, owners, titles, ids = {}, {}, {}, {}
    local reward, estimated, partial, uncertain = 0, false, false, false
    local stages, future = {}, 0
    for _, q in ipairs(quests) do
        if stages[q.id] then return end
        stages[q.id] = {}
        if q.gates then future = future + 1 end
        reward, estimated = reward + (q.xp or 0), estimated or q.estimatedXP
        partial = partial or q.partial
        for i, stage in ipairs(q.stages) do
            if stage.unknownCount then uncertain = true end
            local t = stage
            if #quests > 1 or not t.key or not t.questID then
                t = setmetatable({ key = stage.key or q.id .. ":" .. i, questID = q.id,
                    quest = q.title, future = q.gates ~= nil }, { __index = stage })
            end
            stages[q.id][t.kind] = t
            tasks[#tasks + 1], owners[t] = t, q
        end
    end
    if future > 0 and (not ctx.plan or partial or #quests == 1) then return end
    if #quests > 1 and not linkQuests(quests, stages, ctx.records) then return end
    local stops = route(tasks, ctx)
    if not stops or not stops[1] or stops[1].task.future then return end
    local free = ctx.slots or math.huge
    local from, trip, doing, base, camps, seen = ctx.origin, 0, 0, 0, {}, {}
    for _, stop in ipairs(stops) do
        local stage, point = stop.task, stop.point
        if stage.kind == "pickup" then
            if free < 1 then return end
            free = free - 1
        elseif stage.kind == "turnin" then free = free + 1 end
        local q = owners[stage]
        if not seen[q] then
            seen[q] = true
            ids[#ids + 1], titles[#titles + 1] = q.id, q.title
        end
        -- Items can be used wherever the previous stop ended, even when
        -- another turn-in must first release a log slot.
        if stage.bagItem then point = from end
        local yards = stage.bagItem and 0 or ctx.distance(from, point)
        if yards == math.huge then return end
        local seconds, gain = effort(stage, point, q, ctx, camps)
        trip = trip + yards / ctx.speed
        doing = doing + seconds + (point.penalty or 0) / ctx.speed
        base, from = base + gain, point
    end
    if partial then
        -- Reserve time to return from a known camp, plus any unmapped work.
        doing = doing + max(90, quests[1].missingWork or 0) + max(60, trip)
    end
    local first, stage = stops[1].point, stops[1].task
    local q = owners[stage]
    local label = stage.label
    if stage.kind == "pickup" or stage.kind == "turnin" then
        label = first.name or (stage.kind == "pickup" and "Quest giver" or "Quest turn-in")
    end
    local key, title, firstAction = "quest:" .. q.id, q.title
    local loop = #ids > 1
    if loop then
        local sorted = {}
        for i, id in ipairs(ids) do sorted[i] = id end
        table.sort(sorted)
        key, title = "loop:" .. table.concat(sorted, ","), ("%d-quest route"):format(#ids)
        local action = stage.kind == "pickup" and "Pick up" or stage.kind == "turnin" and "Turn in" or "Finish"
        firstAction = action .. " " .. q.title
        label = firstAction .. " · " .. label
    end
    if stage.bagItem then
        firstAction = stage.label
        label = stage.label .. " · " .. q.title
    elseif stage.kind == "pickup" and first.object and first.name then
        firstAction = "Interact with " .. first.name
        label = firstAction .. " · " .. q.title
    end
    local gain = Guide.WithRest(base, ctx.rested)
    local scale = ctx.timeScale and ctx.timeScale[loop and "loop" or stage.kind] or 1
    trip, doing = trip * scale, doing * scale
    return {
        key = key, ids = ids, kind = stage.kind, title = title, step = label, point = first,
        xp = reward + gain, questXP = reward, killXP = gain, estimatedXP = estimated or gain > 0,
        trip = trip, work = doing, partial = partial, uncertain = uncertain, stops = stops,
        loop = loop, titles = titles, nextQuest = q.nextQuest, scale = scale, firstAction = firstAction,
        forecast = future > 0 and future or nil, bagItem = stage.bagItem,
    }
end

local function context(origin, speed, pace, options)
    -- The same scan may first collect turn-ins (which need no kill pace).
    -- Keep that zero pace out of the subsequent grind and route scores.
    local ctx = { origin = origin, speed = speed, pace = pace, distance = options and options.distance or straight }
    if options then setmetatable(ctx, { __index = options }) end
    return ctx
end

function Guide.Quest(quest, origin, speed, pace, options)
    return itinerary({quest}, context(origin, speed, pace, options))
end

-- Share the walk only where both hand-ins can be reached at the same stop.
-- Leave bundle members addressable so a followed stop survives one turn-in.
local function bundle(rows)
    local grouped = {}
    for _, row in ipairs(rows) do
        local stop
        if row.kind == "turnin" then
            for _, other in ipairs(grouped) do
                if other.kind == "turnin" and row.point.name == other.point.name
                    and Guide.Distance(row.point, other.point) <= (row.point.name and 25 or 2) then
                    stop = other
                    break
                end
            end
        end
        if stop then
            stop.ids[#stop.ids + 1] = row.ids[1]
            stop.titles[#stop.titles + 1] = row.title
            stop.xp, stop.work = stop.xp + row.xp, stop.work + row.work
            stop.questXP = stop.xp
            stop.estimatedXP = stop.estimatedXP or row.estimatedXP
            stop.title = ("Turn in %d quests"):format(#stop.ids)
            stop.step = table.concat(stop.titles, ", ")
        else
            row.titles = { row.title }
            grouped[#grouped + 1] = row
        end
    end
    return grouped
end

function Guide.TurnIns(quests, origin, speed, options)
    local rows, count = {}, 0
    for _, quest in ipairs(quests) do
        if quest.complete and #quest.stages == 1 and quest.stages[1].kind == "turnin" then
            local row = Guide.Quest(quest, origin, speed, 0, options)
            if row then
                row.xp = row.xp or 0
                rows[#rows + 1] = row
                count = count + 1
            end
        end
    end
    rows = bundle(rows)
    table.sort(rows, function(a, b)
        if a.trip ~= b.trip then return a.trip < b.trip end
        return a.key < b.key
    end)
    return rows, count
end

local function rate(row)
    return row.xp * 60 / max(1, row.trip + row.work)
end

local function faster(a, b)
    if a.rate ~= b.rate then return a.rate > b.rate end
    if a.trip ~= b.trip then return a.trip < b.trip end
    if (a.nextQuest ~= nil) ~= (b.nextQuest ~= nil) then return a.nextQuest ~= nil end
    return a.key < b.key
end

local function related(a, b)
    for _, left in ipairs(a.stops) do
        for _, right in ipairs(b.stops) do
            if Guide.Distance(left.point, right.point) <= 240 then return true end
        end
    end
end

-- Keep individual choices available for following and permanent skips.
-- Limit the number of full terrain-aware solves in a busy zone. A combined
-- trip must outperform its constituents, fit the log and pay within 15 min.
local function bestLoop(rows, eligible, ctx, skipped)
    local short, byID = {}, {}
    for _, row in ipairs(rows) do
        if not row.partial and row.work + row.trip < 900 and #row.ids < 4 then
            short[#short + 1] = row
            for _, id in ipairs(row.ids) do byID[id] = row end
            if #short == 10 then break end
        end
    end
    local best, solves = nil, 0
    local function try(a, b)
        if #a.ids + #b.ids > 4 then return end
        if a.work + b.work > 900 or not related(a, b) then return end
        local group = {}
        for _, id in ipairs(a.ids) do
            if byID[id] == b then return end
            group[#group + 1] = eligible[id]
        end
        for _, id in ipairs(b.ids) do group[#group + 1] = eligible[id] end
        if ctx.tick then ctx.tick() end
        solves = solves + 1
        local row = itinerary(group, ctx)
        if not row or skipped[row.key] or row.work + row.trip > 900 then return end
        row.rate = rate(row)
        if row.rate > max(a.rate, b.rate) and (not best or faster(row, best)) then best = row end
    end
    for i = 1, #short - 1 do
        for j = i + 1, #short do
            try(short[i], short[j])
            if solves >= 18 then break end
        end
        if solves >= 18 then break end
    end
    for _ = 1, 2 do
        local seed = best
        if not seed or #seed.ids >= 4 then break end
        for _, other in ipairs(short) do try(seed, other) end
        if seed == best then break end
    end
    return best
end

-- Look beyond the local top ten: even a zero-XP errand may open a good
-- chain. Evaluate whole prefixes, including every branch of an AND gate.
-- A terminal reward never contributes without a mapped trip to collect it.
local function bestChain(ends, eligible, ctx, skipped)
    local best, solved = nil, 0
    local function consider(roots)
        local group, seen = {}, {}
        local function add(id)
            if seen[id] then return true end
            local q = eligible[id]
            if not q or q.partial or #group >= 6 then return false end
            seen[id] = true
            group[#group+1] = q
            for _, req in ipairs(q.gates or {}) do
                if not add(req.id) then return false end
            end
            return true
        end
        for _, id in ipairs(roots) do if not add(id) then return end end
        if ctx.tick then ctx.tick() end
        solved = solved + 1
        local row = itinerary(group, ctx)
        if not row or skipped[row.key] or row.trip + row.work > 1800 then return end
        row.rate = rate(row)
        if not best or faster(row, best) then best = row end
    end
    table.sort(ends, function(a, b)
        if a.xp ~= b.xp then return a.xp > b.xp end
        return a.id < b.id
    end)
    for _, q in ipairs(ends) do
        consider({q.id})
        if solved >= 18 then break end
    end
    -- Try siblings unlocked by the same trip, or an existing objective
    -- and hand-in at the same hub. Charge the walk and rested bonus once.
    if best and #best.ids < 6 then
        local seed = best
        local included, nearby = {}, {}
        for _, id in ipairs(seed.ids) do included[id] = true end
        for id, q in pairs(eligible) do
            if not included[id] and not q.partial and q.xp > 0 then
                local distance = math.huge
                for _, task in ipairs(q.stages) do
                    for _, stop in ipairs(seed.stops) do
                        distance = min(distance, Guide.Distance(stop.point, task.candidates[1]))
                    end
                end
                if distance <= 240 then nearby[#nearby+1] = { id=id, distance=distance } end
            end
        end
        table.sort(nearby, function(a, b)
            if a.distance ~= b.distance then return a.distance < b.distance end
            return a.id < b.id
        end)
        for i = 1, min(6, #nearby) do
            local roots = {nearby[i].id}
            for _, id in ipairs(seed.ids) do roots[#roots+1] = id end
            consider(roots)
        end
    end
    return best
end

function Guide.Rank(quests, activities, origin, speed, pace, skipped, ignored, options)
    local rows, eligible = {}, {}
    local ends = {}
    local ctx = context(origin, speed, pace, options)
    for _, quest in ipairs(quests) do
        if quest.xp and quest.xp >= 0 and not skipped["quest:" .. quest.id]
            and (not ignored or not ignored[quest.id] or quest.complete) then
            if ctx.tick then ctx.tick() end
            if quest.gates then
                eligible[quest.id] = quest
                if quest.xp > 0 then ends[#ends+1] = quest end
            else
                local row = itinerary({quest}, ctx)
                if row then
                    if quest.xp > 0 then rows[#rows + 1] = row end
                    eligible[quest.id] = quest
                end
            end
        end
    end
    rows = bundle(rows)
    for _, row in ipairs(rows) do row.rate = rate(row) end
    table.sort(rows, faster)
    local loop, following
    if ctx.plan and ctx.level then
        loop = bestLoop(rows, eligible, ctx, skipped)
        local chain = #ends > 0 and bestChain(ends, eligible, ctx, skipped)
        -- A selected route keeps its membership when a new suggestion wins.
        local group = {}
        for _, id in ipairs(ctx.followIDs or {}) do
            if eligible[id] then group[#group + 1] = eligible[id] end
        end
        if #group > 1 and #group == #ctx.followIDs then
            following = itinerary(group, ctx)
            if following then
                following.rate = rate(following)
                if loop and following.key == loop.key then loop = nil end
                if chain and following.key == chain.key then chain = nil end
                rows[#rows + 1] = following
            end
        end
        if loop then rows[#rows + 1] = loop end
        if chain then rows[#rows + 1] = chain end
    end
    for _, row in ipairs(activities) do
        if not skipped[row.key] then row.rate = rate(row); rows[#rows + 1] = row end
    end
    table.sort(rows, faster)
    return rows, following
end
