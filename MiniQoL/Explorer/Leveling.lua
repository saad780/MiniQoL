local _, ns = ...
if not ns.Explorer.loaded then return end
local Guide = {}
ns.Explorer.Leveling = Guide

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

function Guide.Distance(a, b)
    if a.cont ~= b.cont then return math.huge end
    return sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
end

local function travel(a, b, speed)
    return Guide.Distance(a, b) * 1.3 / speed
end

function Guide.KillXP(level, mob, rested)
    local gray = level <= 5 and 0 or (level <= 39 and level - 5 - floor(level / 10) or level - 1 - floor(level / 5))
    if mob <= gray or mob > level + 3 then return 0 end
    local difference = mob - level
    local scale = difference >= 0 and (1 + difference * 0.05) or (1 + difference / max(8, level - gray + 2))
    local base = (level * 5 + 45) * scale
    return base + min(base, rested / 2)
end

local function work(stage, pace)
    if stage.kind == "pickup" then return 18 end
    if stage.kind == "turnin" then return 12 end
    if stage.seconds then return stage.seconds end
    local kind = stage.objectiveType
    local per = kind == "item" and pace * 1.7 or kind == "object" and 12 or pace
    return 20 + (stage.remaining or 1) * per
end

-- A quest pays when handed in. Include each stage and the travel between
-- them. Among objectives at the same stage, prefer nearby, well-stocked camps.
local order = { pickup = 1, objective = 2, turnin = 3 }
function Guide.Quest(quest, origin, speed, pace)
    local remaining, from, trip, doing, first, firstStage = {}, origin, 0, 0
    for i, stage in ipairs(quest.stages) do remaining[i] = stage end
    while #remaining > 0 do
        local index, point, best, priority
        for i, stage in ipairs(remaining) do
            for _, p in ipairs(stage.candidates) do
                local rank = order[stage.kind]
                local cost = travel(from, p, speed) + (p.penalty or 0) / speed
                if cost < math.huge and (not priority or rank < priority or (rank == priority and cost < best)) then
                    index, point, best, priority = i, p, cost, rank
                end
            end
        end
        if not point then return end
        local stage = table.remove(remaining, index)
        first, firstStage = first or point, firstStage or stage
        trip = trip + travel(from, point, speed)
        doing = doing + work(stage, pace) + (point.penalty or 0) / speed
        from = point
    end
    if not first then return end
    if quest.partial then doing = doing + 150 end
    local label = firstStage.label
    if firstStage.kind == "pickup" or firstStage.kind == "turnin" then
        label = first.name or (firstStage.kind == "pickup" and "Quest giver" or "Quest turn-in")
    end
    return {
        key = "quest:" .. quest.id, ids = { quest.id }, kind = firstStage.kind,
        title = quest.title, step = label, point = first, xp = quest.xp, estimatedXP = quest.estimatedXP,
        trip = trip, work = doing, partial = quest.partial,
    }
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

function Guide.TurnIns(quests, origin, speed)
    local rows, count = {}, 0
    for _, quest in ipairs(quests) do
        if quest.complete and #quest.stages == 1 and quest.stages[1].kind == "turnin" then
            local row = Guide.Quest(quest, origin, speed, 0)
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

function Guide.Rank(quests, activities, origin, speed, pace, skipped, ignored)
    local rows = {}
    for _, quest in ipairs(quests) do
        if quest.xp and quest.xp > 0 and not skipped["quest:" .. quest.id]
            and (not ignored or not ignored[quest.id] or quest.complete) then
            local row = Guide.Quest(quest, origin, speed, pace)
            if row then rows[#rows + 1] = row end
        end
    end
    rows = bundle(rows)
    for _, row in ipairs(activities) do
        if not skipped[row.key] then rows[#rows + 1] = row end
    end
    for _, row in ipairs(rows) do row.rate = row.xp * 60 / max(1, row.trip + row.work) end
    table.sort(rows, function(a, b)
        if a.rate ~= b.rate then return a.rate > b.rate end
        if a.trip ~= b.trip then return a.trip < b.trip end
        return a.key < b.key
    end)
    return rows
end
