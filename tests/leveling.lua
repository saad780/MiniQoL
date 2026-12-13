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
    local callback = timer
    timer = nil
    callback()
    assert(job, "the shared background worker was used")
    local run = job
    job = nil
    run()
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
local ignored = guide:Collect(here, {}, function() end, true, { [1] = "A hand-in", [2] = "Quest 2" })
assert(not ignored.byQuest[2], "ignored quests are excluded from the XP ranking")
assert(ignored.byQuest[1] and ignored.byTurnIn[1], "an ignored quest still appears once it is ready to turn in")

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

-- The run works at the level cap and persists via its own waypoint.
local completed = { [501] = true, [502] = true, [503] = true, [504] = true, [505] = true }
local locations = { [501] = 70, [502] = 70, [503] = 150, [504] = 220, [505] = 380 }
local total = 34
logSize = 40
C_QuestLog.GetNumQuestLogEntries = function() return 5, total end
C_QuestLog.GetInfo = function(i) return { questID = 500 + i, title = "Quest " .. (500 + i), level = 60 } end
C_QuestLog.IsComplete = function(id) return completed[id] end
Wayfinder.QuestWaypoints.GetLocation = function(_, id) return 1, locations[id], 10, here.mapID, "Quest giver" end
guide:Request()
result = scan()
assert(result.offerTurnIns and result.turnInCount == 5 and #result.turnIns == 4 and result.turnIns[1].xp == 0,
    "a crowded quest log offers a run at the level cap and groups quests at one NPC")
guide:StartTurnIns()
assert(nav.rec.x == 70 and nav.rec.nextUpRun and #nav.rec.nextUpIDs == 2, "first click follows the nearest ready turn-in")
here.x, total = 350, 27
scan()
assert(nav.rec.x == 70, "walking closer to another quest does not retarget the run")
completed[501] = nil
guide.events.OnEvent(guide.events, "QUEST_TURNED_IN", 501)
scan()
assert(nav.rec.x == 70 and nav.rec.nextUpIDs[1] == 502, "finishing one quest keeps the shared turn-in stop")
guide.following = nil
guide.events.OnEvent(guide.events, "PLAYER_ENTERING_WORLD")
assert(guide.following.run, "a saved turn-in run resumes after a reload")
completed[502] = nil
scan()
assert(nav.rec.x == 380 and not nav.rec.focus, "the run advances to the nearest remaining stop without stealing arrow focus")
completed = {}
guide.events.OnEvent(guide.events, "QUEST_TURNED_IN", 505)
scan()
assert(not nav.rec and not guide.following and current.source == "manual", "finishing the run clears its own waypoint")

level, here.x = 45, 1418.652
Questie = { API = { isReady = true } }
QuestieLoader._modules.ZoneDB = { GetDungeons = function() return { { "Uldaman", nil, nil, { { 3, 65.2, 43.5 } } } } end,
    GetUiMapIdByAreaId = function() return 1418 end }
result = guide:Collect(here, {}, function() end)
local entrance = result.byKey["dungeon:Uldaman"].point
assert(entrance.mapID == 1418 and entrance.y == 0.120, "Uldaman goes to its main entrance even near the back entrance")
print("Next Up XP ranking, turn-in runs, dungeon entrances and waypoint lifecycle passed")

-- Exercise the same planner loaded by Wayfinder. A closer camp can be
-- farther from the eventual turn-in. The choice must cover the entire trip.
assert(loadfile(root .. "/../Modules/Wayfinder/QuestRoute.lua"))("Wayfinder", Wayfinder)
here.x = 0
local ctx = { level = 20, party = 1, rested = 0, plan = Wayfinder.RoutePlanner.Plan }
local camp = stage("objective", 0)
camp.candidates[1].y = 50
camp.candidates[2] = {cont=1,x=50,y=10}
local q = quest(401, 700, {camp,stage("turnin",150)})
local best = guide.Quest(q, here, 7, 27, ctx)
assert(best.point.x == 50 and math.abs(best.trip - 150*1.3/7)<0.01)
local function killQuest(id, xp, count, npc)
    local task = stage("objective",0)
    task.remaining, task.objectiveType, task.mobID = count, "monster", npc
    return quest(id, xp, {task,stage("turnin",700,"Mayor")})
end
local field = killQuest(101,900,2,1)
local town = quest(102,1000,{stage("turnin",700,"Mayor")})
town.complete = true
local function rank(list, options, skipped, ignored)
    return guide.Rank(list,{},here,7,27,skipped or {},ignored,options or ctx)
end
local loop = rank({town,field})[1]
assert(loop.loop and loop.point.x == 0 and loop.trip==130 and loop.work==98 and loop.questXP==1900
    and loop.killXP==290 and loop.xp==2190, "finish two kills first and walk 700 yards once")
assert(not rank({town,field},ctx,{[loop.key]=true})[1].loop, "skipping a route keeps the single quests")
assert(#rank({town,field},ctx,{}, {[field.id]=true})==1, "ignored objectives cannot join routes")
assert(#rank({town,field},ctx,{["quest:102"]=true})==1, "a skipped turn-in cannot join a route")
local shared = killQuest(103,1100,3,1)
ctx.rested=100
local grouped=rank({shared,field})[1]
assert(grouped.loop and grouped.killXP == 3*145+50 and grouped.work==20+3*27+24,
    "shared kills count once with one finite rested budget")
ctx.party=2
assert(rank({field,shared})[1].killXP == 3*145/2+50, "party share before rest")
shared.stages[1].mobID=2
assert(rank({field,shared})[1].killXP == 5*145/2+50, "different enemies count separately")
ctx.party,ctx.rested=1,0
field.stages[1].mobLevel=5
assert(rank({field})[1].killXP==0, "gray kills give no estimated XP")
field.stages[1].mobLevel=20
local long=killQuest(104,3000,45,3)
assert(#rank({town,long})==2,"do not recommend loops past the 15 minute horizon")
local function offer(id)
    local f = killQuest(id,1000,2,id)
    table.insert(f.stages,1,stage("pickup",0))
    for _, t in ipairs(f.stages) do t.optional=true end
    return f
end
ctx.slots=1
assert(#rank({offer(401),offer(402)})==2,"two pickups cannot share one slot")
ctx.slots=2
assert(rank({offer(401),offer(402)})[1].loop,"both fit, with both pickups before their objectives")
local nextQuest=quest(222,1000,{stage("turnin",-700,"Guide")})
nextQuest.nextQuest="A promising follow-up"
assert(rank({town,nextQuest})[1].key=="quest:222" and rank({town,nextQuest})[1].xp==1000,
    "break exact ties with chains without claiming unearned rewards")
assert(rank({town,quest(223,800,{stage("turnin",730,"Guide")})})[1].loop,
    "two nearby NPCs can be worth visiting on one trip")

-- Reproduce the level 20, six visible mobs, 10 kills, 350-yard hand-in
-- comparison end to end, including depletion and live progress.
local active, remaining, done, objType = {201}, 10, {}, "monster"
level, here.x, logSize = 20, 0, 20
ns.db = {}
GetXPExhaustion = function() return 0 end
GetQuestLogRewardXP = function(id) return id==201 and 1000 or 900 end
UnitGUID = function(unit) if unit:find("nameplate") then return unit end end
C_NamePlate.GetNamePlates=function()
    local plates={}
    for i=1,6 do plates[i]={namePlateUnitToken="nameplate"..i} end
    return plates
end
C_QuestLog.GetNumQuestLogEntries=function() return #active,#active end
C_QuestLog.GetInfo=function(i) return {questID=active[i], title="Quest "..active[i],level=20} end
C_QuestLog.GetQuestObjectives=function()
    return {{ type=objType, numRequired=10,numFulfilled=10-remaining }}
end
C_QuestLog.IsComplete=function(id) return done[id] end
local db = QuestieLoader._modules.QuestieDB
db.QueryNPCSingle=function(id,k) if k=="minLevel" then return 20 end end
local destination=350
Wayfinder.QuestRouteData.Collect=function(_,_,_,opts)
    local tasks={}
    assert(opts.requirements[201] and opts.requirements[201][1]==10)
    for _,id in ipairs(active) do
        if not done[id] then
            local t=stage("objective",0)
            t.questID,t.quest,t.objectiveIndex,t.objectiveType,t.targetID,t.key=id,"Test",1,objType,44,"obj"..id
            t.remaining=10 -- stale, the live log takes precedence
            tasks[#tasks+1]=t
        end
        local finish=stage("turnin",destination,"Mayor")
        finish.questID,finish.quest=id,"Test"
        tasks[#tasks+1]=finish
    end
    return {tasks=tasks}
end
local function refresh()
    guide:Request()
    return scan()
end
result=refresh()
local combatQuest = result.byQuest[201]
assert(result.rows[1]==combatQuest and combatQuest.xp==2450 and combatQuest.work==302 and combatQuest.trip==65)
assert(math.floor(combatQuest.rate+0.5)==401 and result.byKey.grind.rate==232)
assert(ns.db.nextUpCounts[201][1]==10)
remaining=2
assert(refresh().byQuest[201].killXP==290)
objType="item"
db.GetItem=function() return {Sources={{Type="monster", Id=12}}} end
db.GetItemDroprate=function(item,id) assert(item==44 and id==12); return {25,"questie"} end
local item=refresh().byQuest[201]
assert(item.work==20+8*27+12 and item.killXP==8*145, "item drop percentage sets expected kills")
db.GetItem=function() return {Sources={{Type="monster", Id=12, Vendor=true}}} end
assert(refresh().byQuest[201].killXP==0,"vendor purchases do not give kill XP")
objType="monster"
destination, active, done[201] = 700, {201,202}, true
logSize = 10
result=refresh()
assert(result.byKey.grind.rate==232, "collecting ready turn-ins must not overwrite kill pace")
local both=result.rows[1]
assert(both.loop and not result.byQuest[201].loop and result.byQuest[202].kind=="objective")
guide:Follow(both)
assert(nav.rec.nextUpLoop and #nav.rec.nextUpIDs==2 and nav.rec.x==0)
guide.following=nil
guide.events.OnEvent(guide.events, "PLAYER_ENTERING_WORLD")
assert(guide.following.loop, "route resumes after reload")
done[202]=true
result=scan()
assert(nav.rec.x==700 and not nav.rec.focus and result.followedLoop.killXP==0,
    "after objective completion the loop advances to the turn-in without counting completed kills")
active={201}
guide.events.OnEvent(guide.events,"QUEST_TURNED_IN",202)
scan()
assert(nav.rec.x==700 and #nav.rec.nextUpIDs==1 and nav.rec.nextUpIDs[1]==201)
guide.events.OnEvent(guide.events,"QUEST_TURNED_IN",201)
assert(not nav.rec and not guide.following)
print("Next Up kill XP, drop rates, party shares, shared routes and follow advancement passed")

-- Feed confirmed XP and target events through the real Experience module.
local xpFrame, xpModule, gain, serial, party = nil, {}, 0, 0, 2
local create = CreateFrame
CreateFrame = function() xpFrame = create(); return xpFrame end
function GetNumGroupMembers() return party end
function UnitIsDeadOrGhost(unit) return unit=="target" end
function UnitGUID(unit) if unit=="target" then return "Creature-0-1-2-3-12-"..serial end end
function UnitXP() return gain end
function UnitXPMax() return 40000 end
function GetXPExhaustion() return 3000 end
function wipe(t) for k in pairs(t) do t[k]=nil end end
SlashCmdList={}
C_Timer.After=function(_,fn) fn() end
assert(loadfile(root.."/../Modules/XPCounter/XPCounter.lua"))("XPCounter",xpModule)
local function event(name,...) xpFrame.OnEvent(xpFrame,name,...) end
event("PLAYER_XP_UPDATE","player")
local function defeat()
    elapsed,serial,gain = elapsed+19,serial+1,gain+160
    event("CHAT_MSG_COMBAT_XP_GAIN")
    event("PLAYER_XP_UPDATE","player")
end
for i=1,4 do defeat() end
local sample, pace, count = xpModule.TargetPace(12,20,2)
assert(sample==80 and pace==19 and count==4 and not xpModule.TargetPace(12,20,1))
event("QUEST_TURNED_IN",999)
event("CHAT_MSG_COMBAT_XP_GAIN")
gain=gain+2400
event("PLAYER_XP_UPDATE","player")
assert(xpModule.TargetPace(12,20,2)==80, "quest XP cannot inflate kill XP")
MiniQoLRuntime={namespaces={XPCounter=xpModule}}
done, active, remaining, objType = {}, {201}, 6, "item"
db.GetItem=function() return {Sources={{Type="monster", Id=12}}} end
local priorItem=refresh().byQuest[201]
assert(priorItem.killXP==24*80+1500 and priorItem.work==24*19+32)
for i=1,4 do defeat() end
remaining=4
local learned=refresh().byQuest[201]
assert(learned.work<16*19+32 and learned.work==refresh().byQuest[201].work,
    "item probability improves from observed drops and is stable across rescans")
elapsed=elapsed+301
assert(not xpModule.TargetPace(12,20,2))
-- Finished routes calibrate the session. Abandonment and reloads do not.
guide:Follow(learned)
elapsed=elapsed+(learned.work+learned.trip)*1.5
guide.events.OnEvent(guide.events,"QUEST_TURNED_IN",201)
assert(math.abs(guide.timeScale.objective-1.1)<0.001)
print("Next Up target pace, drop learning, XP classification and time calibration passed")

-- First use Wayfinder's detour estimate, then re-rank with the measured
-- directed leg. Requesting a fresh scan must not measure it twice.
Wayfinder.Distance=function(x,y,u,v) return math.sqrt((x-u)^2+(y-v)^2) end
Wayfinder.Readable=function(v) return v~=nil end
Wayfinder.Navigation.GetRouteStyle=function() return "balanced" end
Wayfinder.GetSetting=function(_,key) return key=="questRouteWalk" end
assert(loadfile(root.."/../Modules/Wayfinder/QuestRouteWalking.lua"))("Wayfinder",Wayfinder)
local measurements=0
Wayfinder.Walking={Nav={Path={Find=function(_,from,to,callback)
    measurements=measurements+1
    callback({from,{x=0,y=110},to})
    return true
end}}}
done[201]=true
local initial=refresh().byQuest[201]
assert(initial.trip==130 and measurements==1)
local updated=scan().byQuest[201]
assert(math.abs(updated.trip - (100+math.sqrt(700^2+100^2))/7)<0.01 and measurements==1)
assert(not timer, "no further work after the leg is cached")
print("Next Up cached walking costs and background reranking passed")
