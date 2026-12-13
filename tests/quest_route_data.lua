local root = ...
local ns = {}
function ns:NewModule(name) self[name] = {}; return self[name] end
local secret = {}
function ns.Readable(x) return x ~= nil and x ~= secret end
function ns.MapToWorld(map, x, y) return 1, x * 1000, y * 1000 end
function ns.Distance(x, y, xx, yy) return ((xx-x)^2+(yy-y)^2)^0.5 end
MiniQoLRuntime = { Execute=function(_, _, fn) return fn("Wayfinder", ns) end }
assert(loadfile(root .. "/Modules/Wayfinder/QuestWaypoints.lua"))("Wayfinder", ns)
assert(loadfile(root .. "/Modules/Wayfinder/QuestRouteData.lua"))("Wayfinder", ns)
local data = ns.QuestRouteData
local opts = {pickups=true, turnins=true, avoidTowns=true, levelWindow="range", levelBelow=4, levelAbove=4}
local origin = {cont=1,x=0,y=0}
assert(data:Collect(106, origin, opts) == nil)
local function where(x, area) return {[area or 6]={{x,20}}} end
local npcs = {
	[1]={name="Guide", spawns=where(10)}, [2]={name="Cook", spawns=where(20)},
	[3]={name="Foreign mayor", spawns={[6]={{3,75}}}, friendlyToFaction="H"},
	[4]={name="Border agent", spawns=where(80,9)},
	[5]={name="Hostile flight master", spawns={[6]={{5,75}}}, friendlyToFaction="H"},
	[6]={name="Banker",spawns=where(40),friendlyToFaction="A"},
	[7]={name="Wolves",spawns={[6]={{5,10,7},{30,30},{30.2,30},{30.4,30}},[9]={{90,1}}}}
}
local objects = {[5]={name="Fallen branch",spawns=where(34)}}
local function get(rows) return function(id,k) return rows[id] and rows[id][k] end end
local quests, active, available = {}, {}, {}
local function quest(id, name, targets, pickup)
	local q = { Id=id, name=name, questLevel=19, zoneOrSort=6, startedBy={{1}},
		Finisher={NPC={3,2}}, ObjectiveData=targets or {}, SpecialObjectives={} }
	quests[id]=q
	if pickup then available[id]=true else active[id]={quest=q} end
	return q
end
local here = {Type="monster", Id=7, Text="Kill wolves"}
local there = {Type="monster", Id=4, Text="Speak with the border agent"}
local gather = {Type="item", Id=6, Text="Gather branches"}
local log = quest(81, "Wolves at the gate", {here, gather})
log.Objectives={
	{NativeIndex=1,Description="Wolves",Collected=1,Needed=7,Completed=false,
		spawnList={{Name="Wolf",Spawns=npcs[7].spawns}}},
	{NativeIndex=2,Description="Branches",Collected=2,Needed=2,Completed=true}
}
local partly = quest(82,"Border troubles",{here,there})
partly.Objectives={{NativeIndex=1,Needed=2},{NativeIndex=2,Needed=1}}
local ready = quest(83,"Already complete"); ready.isComplete=true
local completeMarker = {questID=83,x=0.51,y=0.4}
local localQuest = quest(90,"Gather in the valley",{gather},true)
localQuest.startedBy={nil,{5}}
local external = quest(91,"Cross-zone chain",{here,there},true)
local expert = quest(92,"Seasoned smith",{},true); expert.requiredSkill={164,100}
local high = quest(93,"Hard road",{},true); high.questLevel=33
local phase = quest(94,"Phased quest",{{Type="event",Coordinates={[6]={{10,15,7},{-1,-1}}}}},true)
local distant = quest(95,"Distant giver",{},true); distant.startedBy={{4}}
local gated = quest(96,"Unavailable",{},true)
local other = quest(97,"Other finisher",{here},true); other.Finisher={NPC={4}}
local hints = quest(98,"Hidden lever",{{Type="spell",Id=123}},true)
hints.SpecialObjectives={{RealObjectiveIndex=1,spawnList={{Name="Lever",Spawns=where(16)}}}}
local itemStarter = quest(99,"Read the note",{},true); itemStarter.startedBy={[3]={6}}
local tradeCategory = quest(100,"Trade commission",{},true); tradeCategory.zoneOrSort=-121
C_QuestLog={
	IsComplete=function(id) return id==83 end,
	GetQuestsOnMap=function() return {completeMarker, {questID=secret,x=0,y=0}} end,
	GetNumQuestLogEntries=function() return 24,10 end, GetMaxNumQuestsCanAccept=function() return 15 end
}
local db = {QueryNPCSingle=get(npcs),QueryObjectSingle=get(objects),QueryQuestSingle=get(quests),
	GetQuest=function(id) return quests[id] end, QuestPointers=quests,
	IsDoable=function(id) return id~=96 end,IsFriendlyToPlayer=function(f) return f~="H" end,
	GetItem=function() return {Sources={{Type="object",Id=5}}} end}
local service = {townsfolk={Innkeeper={3},["Flight Master"]={5},Banker={6},Auctioneer={}}}
npcs[8]={name="Rival flight master in a neutral port",spawns=where(76),friendlyToFaction="H"}
table.insert(service.townsfolk["Flight Master"],8)
npcs[9]={name="Friendly flight master in the port",spawns=where(78),friendlyToFaction="A"}
table.insert(service.townsfolk["Flight Master"],9)
local m={QuestieDB=db,ActiveQuests={GetAll=function() return active end},AvailableQuests={__availableQuests=available},
	QuestiePlayer={GetPlayerLevel=function() return 20 end, faction="Alliance"},
	Phasing={IsSpawnVisible=function(p) return p~=7 end},Townsfolk=service,
	ZoneDB={GetUiMapIdByAreaId=function(_,a) return a+100 end,GetAreaIdByUiMapId=function(_,a) return a-100 end},
	TrackerMapEligibility={RefreshAndGetCapabilities=function(id) return quests[id] end},
	QuestieProfessions={HasProfessionAndSkillLevel=function() return false,false end,
		professionKeys={BLACKSMITHING=164}, GetSortIdByProfessionId=function() return -121 end}}
QuestieLoader={_modules=m}; Questie={API={isReady=true}}
local calls=0
local original=ns.QuestWaypoints.Camps
ns.QuestWaypoints.Camps=function(...) calls=calls+1; return original(...) end
local ticks=0
local function collect()
	local report=assert(data:Collect(106,origin,opts,function() ticks=ticks+1 end))
	local rows={}
	for _,t in ipairs(report.tasks) do
		assert(not rows[t.key] and #t.candidates>0)
		rows[t.key]=t
	end
	return report,rows
end
local r,rows=collect()
assert(r.slots==5 and r.activeIDs[81] and r.availableIDs[95] and r.levels=="19")
assert(#r.towns==1 and r.towns[1].radius>=100 and ticks>0)
assert(rows["81:o1:106"].progress=="1/7" and not rows["81:o2:106"])
assert(rows["81:end:106"].after[1]=="81:o1:106" and rows["81:end:106"].candidates[1].name=="Cook")
assert(rows["81:o1:106"].candidates[1].x>=300 and rows["81:o1:106"].candidates[1].area)
assert(rows["82:o1:106"] and not rows["82:end:106"] and rows["83:end:106"].candidates[1].name=="Cook")
assert(rows["90:o1:106"].after[1]=="90:start:106" and rows["90:end:106"].after[1]=="90:o1:106")
assert(rows["81:o1:106"].targetID==7 and rows["81:o1:106"].objectiveIndex==1)
assert(rows["90:o1:106"].unknownCount and rows["90:o1:106"].targetID==6)
opts.requirements={[90]={12}}
r,rows=collect()
assert(rows["90:o1:106"].remaining==12 and not rows["90:o1:106"].unknownCount)
opts.requirements=nil
assert(not rows["99:start:106"],"an object dropping an item isn't a direct quest starter")
assert(rows["90:start:106"].candidates[1].name=="Fallen branch","a direct world object remains a pickup")
assert(rows["91:start:106"] and not rows["91:o1:106"] and not rows["91:end:106"])
assert(rows["94:start:106"] and not rows["94:end:106"])
assert(not rows["92:start:106"] and not rows["93:start:106"] and not rows["95:start:106"] and not rows["96:start:106"])
assert(not rows["100:start:106"], "a profession category can identify the required trade without a skill pair")
assert(rows["97:start:106"] and not rows["97:o1:106"] and rows["98:o1:106"])
local why=table.concat(r.why," ")
assert(why:find("Border troubles") and why:find("required profession") and why:find("level window"))
local before=calls
log.Objectives[1].Collected=4
origin.x=250
r,rows=collect()
assert(rows["81:o1:106"].progress=="4/7" and calls==before, "reuse static camp geometry during movement and progress")
log.Objectives[1].Description=secret; log.Objectives[1].Collected=secret
data:Invalidate(81)
r,rows=collect()
assert(calls>before and not rows["81:o1:106"].progress and rows["81:o1:106"].label=="Kill wolves")
opts.pickups,opts.turnins=false,false
r,rows=collect()
assert(not rows["90:start:106"] and not rows["83:end:106"] and rows["81:o1:106"])

-- The densest camp and nearest pickup are guarded. A safe alternative must
-- survive both the density cutoff and the limit on retained candidates.
opts.avoidTowns, opts.pickups = true, true
m.Townsfolk = service
m.QuestiePlayer.faction = "Alliance"
local spawns = {{3,75},{3.4,75},{3.6,75},{3.8,75},{50,45}}
local alt = quest(101,"Choose a camp",{{Type="monster",Id=7}})
alt.Objectives={{NativeIndex=1,Needed=10,spawnList={{Spawns={[6]=spawns}}}}}
local trapped = quest(102,"Guarded camp",{{Type="event",Coordinates={[6]={{3,75}}}}})
trapped.Objectives=trapped.ObjectiveData
local pickup = quest(103,"Recover the satchel",{},true)
pickup.startedBy={nil,{8}}
objects[8]={name="Satchel",spawns={[6]={{1,75},{2,75},{3,75},{4,75},{5,75},{6,75},{60,75}}}}
local guardedOffer = quest(104,"A new guarded quest",trapped.ObjectiveData,true)
guardedOffer.Finisher={NPC={2}}
objects[9]={name="Guarded hand-in",spawns={[6]={{3,75}}}}
trapped.Finisher={GameObject={9}}
opts.turnins=true
origin.x,origin.y=30,750
r,rows=collect()
assert(#rows["101:o1:106"].candidates==1 and rows["101:o1:106"].candidates[1].x==500)
assert(rows["102:o1:106"] and rows["102:end:106"].after[1]=="102:o1:106",
	"the route must include required stops inside a town when there is no alternative")
assert(rows["104:start:106"] and not rows["104:o1:106"] and not rows["104:end:106"],
	"avoid routing optional work into an enemy town")
assert(rows["103:start:106"].candidates[1].x==600)
opts.avoidTowns=false
r,rows=collect()
assert(rows["104:o1:106"], "turning avoidance off restores optional guarded work")

-- Never flatten item sources into physical pickups. Includes a quest with
-- several starter items, two mixed starts, and a missing or banked item.
local bags={}
C_Item={GetItemCount=function(id,bank,uses,reagent,account)
    if bank or uses or reagent or account then return 99 end
    return bags[id] or 0
end}
local items={[10]={name="Torn note",startQuest=105},[11]={name="Folded note",startQuest=105},
    [12]={name="Contract",startQuest=106,requiredLevel=35},[13]={name="Other",startQuest=999}}
db.QueryItemSingle=get(items)
local note=quest(105,"A lost message",{{Type="item",Id=11}},true)
note.startedBy={[3]={10,11}}
quest(106,"License",{},true).startedBy={[3]={12}}
quest(107,"Alternate",{},true).startedBy={{1},nil,{10}}
quest(108,"Direct interaction",{},true).startedBy={nil,{5},{10}}
quest(109,"Bad reverse link",{},true).startedBy={[3]={13}}
quest(110,"Stale offer",{},true).requiredLevel=25
quest(111,"No spell target",{{Type="spell", Id=777, ItemSourceId=6}},true)
objects[19]={name="Placeholder",spawns={[6]={{0,0},{-1,-1}}}}
quest(112,"Broken location",{},true).startedBy={nil,{19}}
quest(113,"Unknown starter",{},true).startedBy={}
local farNote=quest(114,"A delivery abroad",{},true)
farNote.startedBy,farNote.Finisher={[3]={14}},{NPC={4}}
bags[14]=1
bags[6],bags[10],bags[11],bags[12],bags[13]=secret,0,1,1,1
r,rows=collect()
assert(not rows["99:start:106"] and not rows["106:start:106"] and not rows["109:start:106"] and not rows["110:start:106"])
assert(rows["107:start:106"].candidates[1].name=="Guide" and rows["108:start:106"].candidates[1].name=="Fallen branch")
assert(rows["108:start:106"].candidates[1].object and not rows["107:start:106"].candidates[1].object)
assert(not rows["111:end:106"] and not rows["111:o1:106"], "a tool's source isn't its spell target")
assert(not rows["112:start:106"] and not rows["113:start:106"],"no zero, dungeon or invented pickup coordinates")
assert(not rows["114:start:106"],"carrying an item does not tie its quest to every zone")
assert(rows["105:start:106"].bagItem==11 and rows["105:start:106"].label:find("Folded note"))
assert(not rows["105:o1:106"] and rows["105:end:106"],"do not farm an already carried hand-in")
opts.requirements={[105]={3}}
r,rows=collect()
assert(rows["105:o1:106"].remaining==2,"only the missing copies need collecting")
bags[11]=nil
r,rows=collect()
assert(not rows["105:start:106"] and not rows["105:end:106"],"no cached possession")
bags[10]=1
Questie.db={char={hidden={[105]=true},complete={[107]=true}}}
r,rows=collect()
assert(not rows["105:start:106"] and not rows["107:start:106"],"hidden and completed offers cannot leak through")
print("Quest starts distinguish inventory, direct objects, mixed sources, stale offers and repeat objectives")
print("Quest route data: local camps, progress, outside work, special objectives, real log slots, filters and hostile towns passed")
