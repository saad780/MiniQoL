local ns, root = ...
function ns:NewModule(name) self[name]={}; return self[name] end
function ns.Readable(v) return v~=nil end
function ns.Distance(x,y,xx,yy) return math.sqrt((x-xx)^2+(y-yy)^2) end
for _,name in ipairs({"QuestRoute", "QuestRouteWalking", "QuestRouteData"}) do
	assert(loadfile(root.."/"..name..".lua"))()
end
local function noop() end
local db={QueryQuestSingle=noop,QueryNPCSingle=noop,QueryObjectSingle=noop,GetQuest=noop,IsFriendlyToPlayer=noop}
local m={QuestieDB=db,QuestiePlayer={},ActiveQuests={GetAll=function() return {} end},ZoneDB={}}
QuestieLoader={_modules=m}
Questie={API={isReady=true}}
local data,opts=ns.QuestRouteData,{avoidTowns=true}

-- Guard coverage comes from the shipped Forever map even before Questie has
-- built its service lists. Exercise the actual zone data for each faction.
ns.GetMapRect = function() return {cont=0,top=400,left=1066.7,width=3200,height=2133.3} end
local hubs = {}
for _, hub in ipairs(ns.Walking.PathData[0].hubs) do hubs[hub.name] = hub end
local function hillsbrad(faction)
	m.QuestiePlayer.faction = faction
	ns.playerFaction = faction == "Horde" and 2 or 1
	return data:Collect(1424,{cont=0,x=-765,y=-150},opts).towns
end
local horde = hillsbrad("Horde")
local alliance = hillsbrad("Alliance")
local function covers(towns, disk)
	for _, t in ipairs(towns) do
		if ns.Distance(t.x,t.y,disk[1],disk[2]) + disk[3] <= t.radius then return true end
	end
end
for _, name in ipairs({"Southshore","Hillsbrad Fields","Dun Garok","Tarren Mill"}) do
	local enemy, friendly = horde, alliance
	if name == "Tarren Mill" then enemy, friendly = alliance, horde end
	for _, disk in ipairs(hubs[name].disks) do
		assert(covers(enemy,disk) and not covers(friendly,disk), name .. " guard coverage")
	end
end
local walk = ns.QuestRouteWalking.New(0,1424)
local a, b = {x=-765,y=-150}, {x=-765,y=-950}
walk:SetTowns(horde)
local path = walk:Line(a,b)
assert(#path>2 and walk:Estimate(a,b)>800, "crossing Southshore must cost the detour")
for i=2,#path do
	assert(ns.QuestRouteWalking.ClearSegment(horde,path[i-1].x,path[i-1].y,path[i].x,path[i].y))
end
walk:SetTowns(alliance)
assert(#walk:Line(a,b)==2, "Alliance keeps the direct line through Southshore")
opts.avoidTowns=false
assert(#hillsbrad("Horde")==0)

opts.avoidTowns=true
local function crossing(faction, from, to)
	walk:SetTowns(hillsbrad(faction))
	local estimate=walk:Estimate(from,to)
	local completed=false
	walk:FindPath(from,to,{profile=faction,style="balanced",walkLevel=26},{},function(points,cost)
		assert(points and #points>2 and cost>ns.Distance(from.x,from.y,to.x,to.y), faction.." terrain detour")
		for i=2,#points do
			local p,q=points[i-1],points[i]
			assert(ns.QuestRouteWalking.ClearSegment(walk.towns,p.x,p.y,q.x,q.y), "terrain cut through town")
		end
		completed=true
	end)
	RunRouteTimers()
	assert(completed and estimate>ns.Distance(from.x,from.y,to.x,to.y))
end
crossing("Alliance",{x=-80,y=-550},{x=-80,y=-1290})
crossing("Horde",a,b)
local sameSide={x=-765,y=680}
local tasks={{key="camp",kind="objective",questID=1,candidates={b,sameSide}}}
local plan=ns.RoutePlanner.Plan(tasks,a,{distance=function(p,q) return walk:Estimate(p,q) end})
assert(plan.stops[1].point==sameSide,"choose the farther camp when Southshore makes the nearer one a longer walk")

-- Dun Garok to Blacksmith Verringtan, with an inland detour around Southshore.
local from,to={x=-1159.4423,y=-1275.7},{x=-547.61186,y=39.18}
local inland
walk:FindPath(from,to,{profile="Horde",style="balanced",walkLevel=29},{},function(points)
	assert(points and points.wet<30, "avoid the long swim off Southshore")
	for i=2,#points do
		local p,q=points[i-1],points[i]
		assert(ns.QuestRouteWalking.ClearSegment(horde,p.x,p.y,q.x,q.y,from,to), "detour crossed a guarded town")
		if p.y < -556.9 and q.y >= -556.9 and p.x > -785.75 and q.x > -785.75 then inland=true end
	end
end)
RunRouteTimers()
assert(inland, "the route must pass north of Southshore")
