-- Real zone forecast + Wayfinder data and planner. No forward link on
-- the starter: only the zone's reverse prerequisites reveal this payoff.
local root = ...
local function noop() end
local shell = { db={}, Explorer={loaded=true, Zone=function(id) return id end,
    Located=function(map,x,y) return map and x and y and x>0 and y>0 end} }
function shell:QuestieFieldReader(_, fallback) return fallback end
function shell:Showing() return true end
function shell:Refresh() end
function shell:Print() end
local wf = {db={}, GetSetting=function() return false end, Readable=function(v) return v~=nil end}
function wf:NewModule(name) self[name]={}; return self[name] end
function wf.MapToWorld(_,x,y) return 1,x*1000,y*1000 end
function wf.Distance(x,y,u,v) return math.sqrt((x-u)^2+(y-v)^2) end
Wayfinder=wf
MiniQoLRuntime = { Execute=function(_,_,fn) fn("Wayfinder", wf) end }
for _, name in ipairs({"QuestWaypoints","QuestRoute","QuestRouteData"}) do
    assert(loadfile(root.."/Modules/Wayfinder/"..name..".lua"))("Wayfinder",wf)
end
for _, name in ipairs({"PrepData","PrepRoute","Leveling","LevelingDungeons","LevelingData","LevelingPage"}) do
    assert(loadfile(root.."/Explorer/"..name..".lua"))("MiniQoL",shell)
end
local prep, guide = shell.Explorer.Prep, shell.Explorer.Leveling
local origin = {cont=1,x=100,y=200,mapID=106}
function wf.GetPlayerWorld() return 1,origin.x,origin.y,106 end
local npcs = {}
for id,x in ipairs({10,30,35,40,85,95}) do
    npcs[id]={name="NPC "..id,spawns={[6]={{x,20}}}}
end
local quests, active, offers, done, ready = {}, {}, {}, {}, {}
local function quest(id, a,b, xp, gate)
    quests[id]={Id=id, name="Quest "..id, startedBy={{a}},finishedBy={{b}},questLevel=20,
        ObjectiveData={}, zoneOrSort=6, xp=xp, preQuestSingle=gate and {gate} or nil}
    return quests[id]
end
quest(801,1,2,100)
quest(802,2,3,200,801)
quest(803,3,4,3000,802)
quest(804,5,6,1400)
quest(805,2,3,9000,801).requiredLevel=40
quest(806,2,3,9000,801).requiredRaces=8
quest(807,2,3,9000,801).otherBlock=true
quest(808,2,3,9000).preQuestGroup={801,899}
quest(809,2,3,9000,810)
quest(810,2,3,9000,809)
quest(811,2,3,9000,801).specialFlags=1
quest(812,2,3,9000,801).exclusiveTo={804}
quest(813,2,3,9000,801).preQuestGroup={899}
local joint=quest(814,6,5,0)
joint.preQuestSingle, joint.preQuestGroup={801,899},{804}
joint.ObjectiveData={{Type="monster",Id=5,Needed=3}}
quest(815,2,3,12000,801).ObjectiveData={{Type="monster",Id=999}}
local function get(rows) return function(id,key) return rows[id] and rows[id][key] end end
local reads=0
local db={QuestPointers=quests,QueryQuestSingle=get(quests),QueryNPCSingle=get(npcs),
    QueryObjectSingle=noop, QueryItemSingle=noop,GetQuest=function(id) return quests[id] end,
    IsFriendlyToPlayer=function() return true end,
    IsDoable=function(id) return offers[id] or false end,
    IsPreQuestGroupFulfilled=function(_,ids) return done[ids[1]] end,
    IsDoableVerbose=function(id, text, _, all)
        assert(text and all)
        local reqs={{field="preQuestSingle",isMet=false}}
        if quests[id].otherBlock then reqs[2]={field="requiredSkill",isMet=false} end
        return "",true,3,reqs
    end,DoableStates={NO_PREQUESTSINGLE=3}}
local modules = { QuestieDB=db, QuestiePlayer={GetPlayerLevel=function() return 20 end,
    HasRequiredRace=function(mask) reads=reads+1; return mask~=8 end, HasRequiredClass=function() return true end},
    ActiveQuests={GetAll=function() return active end},AvailableQuests={__availableQuests=offers},
    ZoneDB={GetUiMapIdByAreaId=function(_,id) return id+100 end,GetAreaIdByUiMapId=function(_,id) return id-100 end,
        GetParentZoneId=noop}, QuestXP={GetQuestLogRewardXP=function(_,id) return quests[id].xp end}}
QuestieLoader={_modules=modules}
Questie={API={isReady=true},db={char={complete=done}}}
function UnitLevel() return 20 end
function GetQuestLogRewardXP(id) return quests[id].xp end
local log = {801,804}
active[801],active[804],ready[801],ready[804]={},{},true,true
C_QuestLog={
    IsOnQuest=function(id) return active[id]~=nil end,
    IsComplete=function(id) return ready[id] end,
    GetInfo=function(i) return {questID=log[i],title=quests[log[i]].name,level=20} end,
    GetNumQuestLogEntries=function() return #log,#log end,
    GetMaxNumQuestsCanAccept=function() return 2 end,
}
local function collect(skipped,ignored)
    return guide:Collect(origin,skipped or {},noop,false,ignored)
end
local base=guide:Collect(origin,{},noop,false,nil,true)
assert(base.scanArea==6 and base.rows[1].ids[1]==804 and not base.rows[1].forecast,
    "live options remain available while the catalog is cold")
local report=collect()
local chain=report.rows[1]
assert(chain.forecast==2 and #chain.ids==3 and chain.xp==3300 and chain.firstAction=="Turn in Quest 801")
assert(chain.stops[1].point.x==300 and chain.stops[2].task.questID==802 and chain.stops[4].task.questID==803)
assert(chain.work==72 and math.abs(chain.trip-300*1.3/7)<0.001, "all pickup, turn-in, and travel time charged")
assert(report.logFull and not report.byQuest[802] and not report.byQuest[803],
    "a turn-in frees the slot before a forecast pickup, which is never offered alone")
local count=reads
local records=prep.ZoneRecords(6,noop)
assert(records[803] and reads==count)
local route=prep.Route(records,prep.Character(),{mapID=106,here=true,x=0.1,y=0.2},noop)
local seen={}
for i,stop in ipairs(route) do seen[stop.id.."."..stop.kind]=i end
assert(seen["801.3"]<seen["802.1"] and seen["802.3"]<seen["803.1"] and seen["804.3"],
    "completion still includes the less efficient errand")
assert(collect({["quest:801"]=true}).rows[1].ids[1]==804)
assert(collect(nil,{[802]="skip"}).rows[1].ids[1]==804)
assert(collect({[chain.key]=true}).rows[1].ids[1]==804)
Questie.db.char.hidden={[802]=true}
assert(collect().rows[1].ids[1]==804, "hiding a quest also removes its projected payoff")
Questie.db.char.hidden=nil
assert(collect().rows[1].forecast==2)
assert(reads==count,"reranking reuses the zone catalog")
joint.xp=120000
local joined=collect().rows[1]
local steps={}
for i,stop in ipairs(joined.stops) do steps[stop.task.questID..stop.task.kind]=i end
assert(steps["801turnin"]<steps["814pickup"] and steps["804turnin"]<steps["814pickup"]
    and steps["814pickup"]<steps["814objective"] and steps["814objective"]<steps["814turnin"],
    "both the introduction and the parallel group must be complete before the pickup")
assert(joined.killXP==3*145 and joined.work>=12*3+18+20+3*27, "forecast work and kill rewards counted once")
joint.ObjectiveData[1].Needed=80
assert(collect().rows[1].key==chain.key,"a long detour beyond the time horizon cannot win on its reward")
joint.xp=0
quests[803].xp=0
assert(collect().rows[1].ids[1]==804,"unknown future reward gets no level-based XP windfall")
quests[803].xp=3000
db.IsDoableVerbose=nil
assert(collect().rows[1].ids[1]==804,"unverified requirements fall back to live recommendations")
db.IsDoableVerbose=function() return "",true,3,{{field="preQuestSingle",isMet=false}} end
quests[807].xp=0
local record
wf.Navigation={ GetSourceWaypoint=function() return record end,GetWaypoint=noop,
    PlaceSourceWaypoint=function(_,_,_,x,y,label,_,opts)
        record={x=x,y=y,label=label,focus=opts.focus}
        return record
    end, RemoveWaypoint=function() record=nil end}
local now, timer, jobs=1,nil,{}
function GetTime() return now end
function debugprofilestop() return 0 end
function CreateFrame() return {RegisterEvent=noop,SetScript=function(self,key,fn) self[key]=fn end} end
C_Timer={NewTicker=noop,NewTimer=function(_,fn) timer=fn;return {} end}
wf.Background={Queue=function(_,key,fn) jobs[key]=fn;return true end}
local function scan(event,id)
    guide.events.OnEvent(nil,event,id)
    timer()
    jobs["next up"]()
end
guide:Start()
Questie.db.char={complete=done}
scan("PLAYER_ENTERING_WORLD")
assert(guide.result.scanArea==6 and guide.result.rows[1].ids[1]==804)
jobs["next up zone 6"]()
timer()
jobs["next up"]()
chain=guide.result.rows[1]
assert(not guide.result.scanArea and chain.forecast==2 and chain.ids[1]==801,
    "the cold-open background scan automatically upgrades the top recommendation")
guide:Follow(chain)
assert(record.x==300 and record.nextUpChain and record.focus)
active[801],ready[801],done[801],log=nil,nil,true,{804}
scan("QUEST_TURNED_IN",801)
assert(not guide.result.byQuest[802] and record.label==chain.step,"a delayed offer cannot become a pickup waypoint")
offers[802]=true
scan("QUEST_LOG_UPDATE")
assert(record.label:find("Pick up Quest 802",1,true) and not record.focus and #record.nextUpIDs==2)
active[802],ready[802],offers[802],log={},true,nil,{804,802}
scan("QUEST_ACCEPTED",802)
assert(record.x==350 and record.label:find("Turn in Quest 802",1,true))
active[802],ready[802],done[802],log=nil,nil,true,{804}
scan("QUEST_TURNED_IN",802)
now=now+3
scan("QUEST_LOG_UPDATE")
assert(not record and not guide.following, "a missing follow-up releases its stale waypoint")

-- The Corrupter. Questie marks the quest available and lists the Burning
-- Blade as item sources even when the character doesn't have the skin.
local skin, bag = 20310, 0
local first=quest(1480,1,2,2600)
first.startedBy,first.name,first.sourceItemId={[3]={skin}},"The Corrupter",skin
quest(1481,2,3,4500,1480)
db.QueryItemSingle=get({[skin]={name="Flayed Demon Skin",startQuest=1480,npcDrops={1}},
    [710]={name="Deed",startQuest=8100,vendors={2}},
    [711]={name="Map",startQuest=8101,itemDrops={712}},
    [712]={name="Chest",npcDrops={1}},
    [713]={name="Sealed Letter",startQuest=8102},
    [714]={name="Rare journal",startQuest=8103,npcDrops={1}}})
for id,item in pairs({[8100]=710,[8101]=711,[8102]=713,[8103]=714}) do
    quest(id,1,2,15000,id==8103 and 804 or nil).startedBy={[3]={item}}
    offers[id]=id~=8103
end
db.GetItem=function() return {Sources={{Type="monster",Id=1}}} end
C_Item={GetItemCount=function(id,bank) return bank and 1 or id==skin and bag or 0 end}
Questie.db.char={complete=done}
offers[1480]=true
local missing=collect()
assert(not missing.byQuest[1480] and not missing.rows[1].forecast and missing.rows[1].ids[1]==804,
    "a random drop cannot win solo or bring its follow-ups into the ranking")
assert(not missing.byQuest[8100] and not missing.byQuest[8101] and not missing.byQuest[8102])
local function prepStart(id)
    local steps,waiting=prep.Route(prep.ZoneRecords(6,noop),prep.Character(),nil,noop)
    for _,step in ipairs(steps) do if step.id==(id or 1480) and step.kind==1 then return step end end
    for _,step in ipairs(waiting) do if step.id==id then return step end end
end
assert(prepStart().label:find("Chance drop") and prepStart().place.name:find("Flayed Demon Skin"))
assert(prepStart(8100).label=="Buy Deed" and prepStart(8101).label=="Open Chest for Map")
assert(prepStart(8102).label:find("Sealed Letter") and not prepStart(8102).place)
assert(not prep.Unlocks(prep.ZoneRecords(6,noop),prep.Character(),noop)[8103],
    "a missing drop cannot inflate the score of its prerequisite")
record={nextUpKey="quest:1480",nextUpIDs={1480},label="Pick up The Corrupter"}
scan("PLAYER_ENTERING_WORLD")
now=now+3
scan("QUEST_LOG_UPDATE")
assert(not guide.following and not record,"release an outdated pickup restored from an earlier version")
bag=1
scan("BAG_UPDATE_DELAYED")
local held=guide.result.byQuest[1480]
assert(held.bagItem==skin and held.step:find("Right%-click Flayed Demon Skin in your bags"))
assert(held.work==17 and math.abs(held.trip-200*1.3/7)<0.001 and held.killXP==0)
assert(guide.result.rows[1].forecast==1 and guide.result.rows[1].bagItem==skin)
assert(not prepStart().place and prepStart().label:find("your bags"),"bag state is live in the cached zone plan")
guide:Follow(held)
assert(guide.following and not record,"do not place a waypoint at the player or a drop source")
bag=0
scan("BAG_UPDATE_DELAYED")
assert(not guide.result.byQuest[1480])
active[1480],ready[1480],offers[1480],log={},true,nil,{804,1480}
scan("QUEST_ACCEPTED",1480)
assert(record and record.x==300 and record.label:find("Turn in The Corrupter"),"acceptance resumes the real waypoint")
print("Next Up item starters, bag events, follow-up gating, completion hints and stale pin recovery passed")
print("Zone and Next Up share prerequisites, eligibility, cached records, live hand-off and conditional route ranking")
