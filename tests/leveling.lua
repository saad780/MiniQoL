local root = ...
local ns = { Explorer = { loaded = true, Zone = function(id) return id end } }
for _, name in ipairs({ "Leveling", "LevelingDungeons", "LevelingData", "LevelingPage" }) do
    assert(loadfile(root .. "/Explorer/" .. name .. ".lua"))("MiniQoL", ns)
end
local guide = ns.Explorer.Leveling
local here = { cont = 1, x = 0, y = 10, mapID = 1436 }
local function stage(kind, x, name)
    return { kind = kind, label = name or kind, candidates = { { x = x, y = 10, cont = 1, name = name } } }
end
local function quest(id, xp, stages)
    return { id = id, title = "Quest " .. id, xp = xp, stages = stages }
end
local a = quest(1, 400, { stage("turnin", 70, "Innkeeper") })
local b = quest(2, 300, { stage("turnin", 70, "Innkeeper") })
local c = quest(3, 800, { stage("turnin", 210), stage("pickup", 35), stage("objective", 140) })
c.stages[3].remaining = 4
local single = guide.Quest(c, here, 7, 25)
assert(single.kind == "pickup" and single.point.x == 35 and single.trip == 39 and single.work == 150,
    "score includes pickup, all work, and the walk to the turn-in")
local ranked = guide.Rank({ a, b, c }, {}, here, 7, 25, {})
assert(#ranked == 2 and ranked[1].xp == 700 and #ranked[1].ids == 2 and ranked[1].trip == 13,
    "same-stop turn-ins share the walk and still carry both quest IDs")
assert(guide.Rank({ a, b }, {}, here, 7, 25, { ["quest:1"] = true })[1].xp == 300)
local kill = guide.KillXP(20, 20, 0)
assert(guide.KillXP(20, 20, 40) == kill + 20 and guide.KillXP(20, 20, 99999) == kill * 2)
assert(guide.KillXP(20, 5, 99999) == 0 and guide.KillXP(20, 27, 0) == 0)

local level, logSize, complete, questie = 20, 20, true, true
local elapsed, timer, job, shown, fighting = 100, nil, nil, true, false
function GetTime() return elapsed end
function debugprofilestop() return 0 end
function InCombatLockdown() return fighting end
function UnitLevel(unit) return unit == "player" and level or 20 end
function GetMaxPlayerLevel() return 60 end
function GetUnitSpeed() return 0, 7 end
function GetXPExhaustion() return 800 end
function GetQuestLogRewardXP(id) return id == 1 and 600 or id == 166 and 900 or 0 end
function UnitGUID(unit) return unit == "target" and "rare" or unit == "mouseover" and "rare" or unit end
function UnitCanAttack() return true end
function UnitIsPlayer() end
function UnitIsDeadOrGhost() end
function UnitClassification(unit) return (unit == "target" or unit == "mouseover") and "rare" or "normal" end
function UnitName() return "Rare wolf" end
C_NamePlate = { GetNamePlates = function() return {
    { namePlateUnitToken = "nameplate1" }, { namePlateUnitToken = "nameplate2" }, { namePlateUnitToken = "nameplate3" },
} end }
C_QuestLog = {
    GetNumQuestLogEntries = function() return 3, 2 end,
    GetMaxNumQuestsCanAccept = function() return logSize end,
    GetInfo = function(index)
        if index == 1 then return { isHeader = true } end
        return { questID = index == 2 and 1 or 166, title = index == 2 and "A hand-in" or "A dungeon quest", level = 20 }
    end,
    IsComplete = function(id) return id == 1 and complete end,
    IsRepeatableQuest = function(id) return id == 3 end,
    GetQuestObjectives = function() return { { type = "monster", numRequired = 8, numFulfilled = 6 } } end,
}
Questie, QuestieLoader = { API = { isReady = true } }, { _modules = {
    QuestieDB = { QueryQuestSingle = function(_, field) if field == "questLevel" then return 20 end end },
    QuestXP = { GetQuestLogRewardXP = function() return 750 end },
} }
local current = { source = "manual" }
local nav = { rec = nil }
function nav:GetWaypoint() return current end
function nav:GetSourceWaypoint() return self.rec end
function nav:PlaceSourceWaypoint(source, _, x, _, label, _, options)
    self.rec = { source = source, x = x, label = label, focus = options.focus }
    return self.rec
end
function nav:RemoveWaypoint(rec)
    assert(rec == self.rec and rec.source == "nextup")
    self.rec = nil
    Wayfinder.removed(rec)
end
Wayfinder = {
    db = {}, Navigation = nav,
    GetPlayerWorld = function() return here.cont, here.x, here.y, here.mapID end,
    GetSetting = function() return false end,
    MapToWorld = function(map, x, y) return 1, map + x, y end,
    QuestWaypoints = { GetLocation = function(_, id) if id == 1 then return 1, 70, 10, here.mapID, "Innkeeper" end end },
    QuestRouteData = { Collect = function(_, _, _, opts)
        if not questie then return nil, "Questie is unavailable" end
        local tasks = { stage(complete and "turnin" or "objective", complete and 70 or 140, "A hand-in") }
        tasks[1].questID, tasks[1].quest = 1, "A hand-in"
        if opts.pickups then
            for _, id in ipairs({ 2, 3, 166 }) do
                for _, kind in ipairs({ "pickup", "turnin" }) do
                    local task = stage(kind, kind == "pickup" and 175 or 210)
                    task.optional, task.questID, task.quest = true, id, "Quest " .. id
                    tasks[#tasks + 1] = task
                end
            end
        end
        return { tasks = tasks }
    end },
    Background = { Queue = function(_, name, fn) assert(name == "next up"); job = fn; return true end },
    On = function(self, name, fn) assert(name == "WAYPOINT_REMOVED"); self.removed = fn end,
}
function ns.Explorer.Located(map, x, y) return map and x and y end
function ns:Showing(tab) return shown and tab == "leveling" end
function ns:Refresh() end
function ns:Print() end
function CreateFrame()
    return { RegisterEvent = function() end, SetScript = function(self, name, fn) self[name] = fn end }
end
C_Timer = { NewTicker = function() end, NewTimer = function(_, fn) timer = fn; return {} end }
local function scan()
    assert(timer, "refresh was scheduled")
    timer()
    assert(job, "the shared background worker was used")
    job()
    timer, job = nil, nil
    return guide.result
end

guide:Start()
guide:Request()
local result = scan()
assert(result.byQuest[1].xp == 600 and not result.byQuest[1].estimatedXP, "logged XP comes from the client")
assert(result.byQuest[2].kind == "pickup" and result.byQuest[2].estimatedXP, "eligible pickups use an XP estimate")
assert(not result.byQuest[3] and not result.byQuest[166], "repeatable pickups and unfinished dungeon quests stay out of the ranking")
assert(result.byKey["rare:rare"] and result.byKey.grind, "visible enemies contribute distinct rare and grind options")
assert(result.byKey["dungeon:The Deadmines"].questXP == 900, "dungeon groups retain carried quest XP")

guide:Follow(result.byQuest[1])
assert(nav.rec.x == 70 and nav.rec.focus and nav.rec.nextUpIDs[1] == 1)
shown, complete = false, false
guide.events.OnEvent(guide.events, "QUEST_LOG_UPDATE")
result = scan()
assert(result.byQuest[1].kind == "objective" and nav.rec.x == 140 and not nav.rec.focus,
    "a followed quest updates without taking focus from another waypoint")
fighting = true
guide.events.OnEvent(guide.events, "QUEST_REMOVED", 1)
assert(nav.rec, "waypoint removal waits for combat to end")
fighting = false
guide.events.OnEvent(guide.events, "PLAYER_REGEN_ENABLED")
assert(not nav.rec and not guide.following and current.source == "manual", "only the recommendation waypoint was removed")

logSize, shown, complete = 2, true, true
result = guide:Collect(here, {}, function() end)
assert(result.logFull and not result.byQuest[2], "a full log omits pickups")
questie, Questie = false, nil
result = guide:Collect(here, {}, function() end)
assert(not result.hasQuestie and result.byQuest[1].point.x == 70 and not result.byQuest[2],
    "native markers still support logged quests without Questie")
level = 60
result = guide:Collect(here, {}, function() end)
assert(result.message and #result.rows == 0 and #result.dungeons > 0, "max level keeps dungeon advice usable")
print("Next Up XP ranking, sources and waypoint lifecycle passed")
