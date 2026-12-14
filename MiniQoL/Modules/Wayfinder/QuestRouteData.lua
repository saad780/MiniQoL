-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Wayfinder", function(...)
-- Questie owns its records. Cache only our zone geometry and read character
-- progress afresh each pass. Nothing here changes the tracker or a map frame.
local _, ns = ...
local Data = ns:NewModule("QuestRouteData")
local QW = ns.QuestWaypoints
local empty = {}
local function noop() end
local function safe(value)
	if ns.Readable(value) then return value end
end
local function number(value)
	value = safe(value)
	if type(value) == "number" and value == value and math.abs(value) < math.huge then return value end
end
local function text(value)
	value = safe(value)
	if type(value) == "string" and value ~= "" then return value end
end
local function call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, a, b = pcall(fn, ...)
	if ok then return safe(a), safe(b) end
end
local function sortedKeys(rows)
	local keys = {}
	for key in pairs(rows or empty) do
		if number(key) then keys[#keys + 1] = key end
	end
	table.sort(keys)
	return keys
end

local geometry, levelsByArea
function Data:Invalidate(id)
	if id and geometry then
		geometry.quests[id], geometry.offers[id] = nil, nil
	else
		geometry = nil
	end
end

-- Questie's spawns are in percent on its AreaTable ID. A dungeon sentinel
-- (-1,-1) and a phased-out coordinate have no outdoor world position.
local function readSpawns(c, groups)
	local points, elsewhere, seen, count = {}, false, {}, 0
	for _, source in pairs(groups or empty) do
		for area, coords in pairs(source.Spawns or empty) do
			local mapped = c.maps[area]
			if mapped == nil then
				mapped = call(c.zones.GetUiMapIdByAreaId, c.zones, area) or false
				c.maps[area] = mapped
			end
			if mapped ~= c.mapID then
				if mapped and next(coords) then elsewhere = true end
			else
				for _, xy in ipairs(coords) do
					count = count + 1
					if count % 48 == 0 then c.tick() end
					local x, y = number(xy[1]), number(xy[2])
					local phase = safe(xy[3])
					if x and y and (x < 0 or y < 0) then elsewhere = true end
					if x and y and (x ~= 0 or y ~= 0) and x >= 0 and y >= 0 and x <= 100 and y <= 100
						and (not phase or not c.phased or call(c.phased, phase)) then
						local ys = seen[x]
						if not ys then ys = {}; seen[x] = ys end
						if not ys[y] then
							ys[y] = true
							local cont, wx, wy = ns.MapToWorld(mapped, x / 100, y / 100)
							if cont == c.origin.cont and number(wx) and number(wy) then
								points[#points + 1] = { x = wx, y = wy, name = text(source.Name), object = source.object }
							end
						end
					end
				end
			end
		end
	end
	return points, elsewhere
end

local function addEntity(c, groups, kind, id, friendly)
	if not number(id) or id <= 0 then return end
	local db = c.db
	local get = kind == "object" and c.objectField or c.npcField
	if friendly and kind ~= "object" and not db.IsFriendlyToPlayer(db.QueryNPCSingle(id, "friendlyToFaction")) then return end
	local list = get(id, "spawns")
	if list then groups[#groups + 1] = { Name = get(id, "name"), Spawns = list, object = kind == "object" } end
end

local function itemSources(c, groups, itemID)
	local item = call(c.db.GetItem, c.db, itemID)
	if not item or item.Hidden then return end
	for i, source in ipairs(item.Sources or empty) do
		if i % 24 == 0 then c.tick() end
		if source.Type == "monster" or source.Type == "object" then
			addEntity(c, groups, source.Type, source.Id, source.Vendor)
		end
	end
end

-- A creature dropping a starter item is not a quest giver. Only direct
-- interactions have static coordinates. Item sources belong to objectives.
local function participantPoints(c, who)
	if not who then return {} end
	local groups = {}
	for _, id in ipairs(who.NPC or who[1] or empty) do addEntity(c, groups, "monster", id, true) end
	for _, id in ipairs(who.GameObject or who[2] or empty) do addEntity(c, groups, "object", id) end
	return readSpawns(c, groups)
end

-- Resolve this on every pass, including for quests with no mapped item
-- source. Never count banked items, charges or an unreadable inventory.
local function carried(id)
	local count = call(C_Item and C_Item.GetItemCount or GetItemCount, id, false, false, false, false)
	return number(count) or 0
end

function Data:CarriedStarter(db, questID, ids, level)
	for _, id in ipairs(ids or empty) do
		if number(id) and id > 0 and carried(id) > 0 then
			local starts = number(call(db.QueryItemSingle, id, "startQuest"))
			local required = number(call(db.QueryItemSingle, id, "requiredLevel"))
			if (not starts or starts == questID) and (not required or required <= level) then
				local name = text(call(db.QueryItemSingle, id, "name"))
					or text(call(C_Item and C_Item.GetItemNameByID, id)) or ("item #" .. id)
				return id, "Right-click " .. name .. " in your bags"
			end
		end
	end
end

local function objectiveSources(c, obj)
	-- Spell items tell us what to use. Only the live spawn list or an
	-- explicit objective hint identifies the location to use them.
	if obj.spawnList and next(obj.spawnList) then return obj.spawnList end
	local kind, id = obj.Type, obj.Id
	local groups = {}
	if kind == "monster" or kind == "object" then addEntity(c, groups, kind, id)
	elseif kind == "item" then itemSources(c, groups, id)
	elseif kind == "killcredit" then
		for _, npc in ipairs(obj.IdList or empty) do addEntity(c, groups, "monster", npc) end
	elseif kind == "event" and obj.Coordinates then
		groups[1] = { Spawns = obj.Coordinates, Name = obj.Text }
	end
	return groups
end

local function sourceReaders(c)
	local shell = MiniQoL
	local function reader(entity, fallback)
		return shell and shell.QuestieFieldReader and shell:QuestieFieldReader(entity, fallback) or fallback
	end
	c.questField = reader("Quest", c.db.QueryQuestSingle)
	c.npcField = reader("Npc", c.db.QueryNPCSingle)
	c.objectField = reader("Object", c.db.QueryObjectSingle)
end

local function objectiveGroups(c, live, metadata)
	if live.spawnList and next(live.spawnList) then return live.spawnList end
	return objectiveSources(c, metadata)
end

local function eachObjective(quest, display, optional, add)
	local specials = display.SpecialObjectives or empty
	local hints = {}
	for _, index in ipairs(sortedKeys(specials)) do
		local obj = specials[index]
		if number(obj.RealObjectiveIndex) and obj.RealObjectiveIndex > 0 then hints[obj.RealObjectiveIndex] = obj end
	end
	local rows = optional and quest.ObjectiveData or display.Objectives
	for _, index in ipairs(sortedKeys(rows)) do
		local row = rows[index]
		local nativeIndex = number(row.NativeIndex) or index
		add("o" .. nativeIndex, row, quest.ObjectiveData and quest.ObjectiveData[nativeIndex] or row, hints[nativeIndex], nativeIndex)
	end
	for _, index in ipairs(sortedKeys(specials)) do
		local obj = specials[index]
		if not number(obj.RealObjectiveIndex) or obj.RealObjectiveIndex <= 0 then add("s" .. index, obj, obj) end
	end
end

-- A quest can have working sources in QuestieDB even when its tracker
-- snapshot has no locations enabled for the quest's map buttons.
function Data:WaypointObjectives(questID, display, tick)
	if not display or safe(display.objectivesLoaded) == false or safe(display.completionState) == -1 then return end
	local db = QuestieLoader and QuestieLoader._modules and QuestieLoader._modules.QuestieDB
	if not (db and db.QueryNPCSingle and db.QueryObjectSingle) then return end
	local quest = call(db.GetQuest, questID) or display.enrichment
	if not quest then return end
	local c = { db = db, tick = tick or noop }
	sourceReaders(c)
	local objectives = {}
	eachObjective(quest, display, false, function(_, live, metadata, hint)
		if safe(live.Completed) == true then return end
		objectives[#objectives + 1] = {
			Needed = number(live.Needed), Collected = number(live.Collected),
			spawnList = objectiveGroups(c, live, metadata),
			fallbackSpawns = hint and objectiveSources(c, hint),
		}
	end)
	return { Objectives = objectives }
end

-- Geometry is immutable until invalidated; candidate ranking is re-evaluated
-- from the current player position. Dense fields keep their best camp even
-- when there are several more isolated camps much closer to the player.
local function d2(a, b) return (a.x - b.x)^2 + (a.y - b.y)^2 end
local function inTown(c, point)
	for _, town in ipairs(c.towns) do
		if d2(point, town) < town.radius^2 then return true end
	end
end
local function nearer(a, b)
	if a.rank ~= b.rank then return a.rank < b.rank end
	if a.x ~= b.x then return a.x < b.x end
	return a.y < b.y
end
local function keepNearest(choices, candidate, limit)
	local j = #choices
	if j < limit or nearer(candidate, choices[j]) then
		while j > 0 and nearer(candidate, choices[j]) do j = j - 1 end
		table.insert(choices, j + 1, candidate)
		choices[limit + 1] = nil
	end
end
local function nearest(c, points, anchor, required)
	local choices, guarded = {}, {}
	for i, p in ipairs(points) do
		if i % 64 == 0 then c.tick() end
		local candidate = { x = p.x, y = p.y, name = p.name, object = p.object, rank = d2(p, anchor) }
		if not inTown(c, p) then
			keepNearest(choices, candidate, 6)
		elseif required and #choices == 0 then
			keepNearest(guarded, candidate, 6)
		end
	end
	return #choices > 0 and choices or guarded
end

local function outline(c, camp)
	if camp.outline == nil then
		camp.outline = false
		if #camp.spawns >= 3 then
			-- A fixed number of boundary points keeps hull work bounded even
			-- for a particularly dense nest of creatures.
			local edge = {}
			for i = 1, 12 do
				local angle = i * math.pi / 6
				local dx, dy = math.cos(angle), math.sin(angle)
				local best, score
				for index, p in ipairs(camp.spawns) do
					if index % 96 == 0 then c.tick() end
					local projection = p.x * dx + p.y * dy
					if not score or projection > score then best, score = p, projection end
				end
				edge[i] = best
			end
			local xs, ys = QW.Outline(edge)
			camp.outline = { c = c.origin.cont, xs = xs, ys = ys }
		end
	end
	return camp.outline or nil
end
local function campChoices(c, row, left, required)
	local choices, densest = {}, row.densest
	local allowGuarded = false
	if inTown(c, densest) then
		densest = nil
		for i, camp in ipairs(row.camps) do
			if i % 48 == 0 then c.tick() end
			if (not densest or camp.weight > densest.weight) and not inTown(c, camp) then densest = camp end
		end
		if not densest then
			if not required then return choices end
			densest, allowGuarded = row.densest, true
		end
	end
	for i, camp in ipairs(row.camps) do
		if i % 48 == 0 then c.tick() end
		if (left <= 1 or camp.weight >= math.min(left, densest.weight * 0.36))
			and (allowGuarded or not inTown(c, camp)) then
			local penalty = QW.CampCost(camp, left, camp.x, camp.y)
			local candidate = { x = camp.x, y = camp.y, penalty = penalty,
				rank = math.sqrt(d2(camp, c.origin)) + penalty, camp = camp }
			keepNearest(choices, candidate, 9)
		end
	end
	local candidates, kept = choices, false
	for _, p in ipairs(candidates) do if p.camp == densest then kept = true end end
	if not kept and densest then
		candidates[#candidates + 1] = { x = densest.x, y = densest.y, camp = densest,
			penalty = QW.CampCost(densest, left, densest.x, densest.y) }
	end
	for _, p in ipairs(candidates) do
		p.area = outline(c, p.camp)
		p.camp, p.rank = nil, nil
	end
	return candidates
end

local function key(c, id, role) return id .. ":" .. role .. ":" .. c.mapID end
local function task(c, quest, role, kind, label, candidates, after, optional)
	local t = { key = key(c, quest.Id, role), questID = quest.Id, quest = quest.name or ("Quest " .. quest.Id),
		label = label, kind = kind, candidates = candidates, after = after, optional = optional }
	return t
end

local function objectives(c, quest, display, cache, after, pickup)
	local optional = pickup ~= nil
	local tasks, missing = {}, nil
	local function add(role, live, metadata, hints, index)
		if not optional and safe(live.Completed) == true then return end
		local need, got
		if not optional then
			need, got = number(live.Needed), number(live.Collected)
		elseif c.opts.requirements and index then
			local counts = c.opts.requirements[quest.Id]
			need = number(metadata.Needed) or number(metadata.numRequired) or (counts and number(counts[index]))
			if need and need <= 0 then need = nil end
		end
		-- Some starts also list the very same item as a hand-in. Never
		-- plan to farm it again. The accepted log takes over after use.
		if optional and metadata.Type == "item" and number(metadata.Id) then
			if metadata.Id == pickup.bagItem or metadata.isSpecial then need = need or 1 end
			if need then
				got = carried(metadata.Id)
				if got >= need then return end
			end
		end
		if safe(live.Completed) == nil and need and got and need > 0 and got >= need then return end
		local left = need and math.max(1, need - (got or 0)) or (optional and 5 or 1)
		local label = text(live.Description) or text(metadata.Text) or text(metadata.Description)
		local identity = live.spawnList and next(live.spawnList) and live.spawnList or metadata
		local row = cache[role]
		if not row or row.identity ~= identity or row.hint ~= hints then
			local points, outside = readSpawns(c, objectiveGroups(c, live, metadata))
			if #points == 0 and hints then
				local fallback, off = readSpawns(c, objectiveSources(c, hints))
				points, outside = fallback, outside or off
			end
			local camps = QW.Camps(points, c.tick)
			local densest
			for _, camp in ipairs(camps) do
				if not densest or camp.weight > densest.weight then densest = camp end
			end
			row = { identity = identity, hint = hints, camps = camps, densest = densest,
				target = points[1] and points[1].name, outside = outside }
			cache[role] = row
		end
		label = label or row.target or "Quest objective"
		if not row.densest then
			missing = label .. (row.outside and " is outside this zone" or " has no visible local spawn")
			return
		end
		if optional and c.opts.requirements and not need then
			-- A single named target or an event is usually one interaction.
			if (metadata.Type ~= "monster" and metadata.Type ~= "item")
				or (metadata.Type == "monster" and #row.camps == 1 and row.densest.weight == 1) then
				left = 1
			end
		end
		local choices = campChoices(c, row, left, not optional)
		if #choices == 0 then
			missing = label .. " is inside an enemy town"
			return
		end
		local t = task(c, quest, role, "objective", label, choices, after, optional)
		t.remaining, t.objectiveType = left, metadata.Type
		t.objectiveIndex, t.targetID = index, number(metadata.Id)
		t.unknownCount = optional and not need or nil
		if got and need and need > 0 then t.progress = ("%d/%d"):format(got, need) end
		tasks[#tasks + 1] = t
	end
	eachObjective(quest, display, optional, add)
	return tasks, missing
end

local function markerPositions(c)
	local result = {}
	local markers = call(C_QuestLog and C_QuestLog.GetQuestsOnMap, c.mapID)
	for _, marker in ipairs(markers or empty) do
		local id, x, y = number(marker.questID), number(marker.x), number(marker.y)
		if id and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
			local cont, wx, wy = ns.MapToWorld(c.mapID, x, y)
			if cont == c.origin.cont then result[id] = { x = wx, y = wy } end
		end
	end
	return result
end

local function addQuest(c, result, quest, display, pickup, complete)
	local id, optional = quest.Id, pickup ~= nil
	local cache = c.cache.quests[id]
	if not cache then cache = {}; c.cache.quests[id] = cache end
	local after = pickup and {pickup.key} or {}
	local work, missing = {}, nil
	if not complete then
		work, missing = objectives(c, quest, display, cache, after, pickup)
		if optional and #work == 0 and math.floor((quest.specialFlags or 0) / 2) % 2 == 1 then
			missing = missing or "event location unknown"
		elseif not optional and #work == 0 then
			missing = missing or "waiting for Questie to locate the remaining work"
		end
	end
	-- An item travels with the player. Only propose using it in a zone
	-- with mapped work or a hand-in, never as a standalone map stop.
	if optional and not pickup.bagItem then result.tasks[#result.tasks + 1] = pickup end
	local finisher
	if c.opts.turnins ~= false and not missing then
		cache.finish = cache.finish or participantPoints(c, quest.Finisher or quest.finishedBy)
		local marker = complete and c.markers[id]
		local candidates = nearest(c, cache.finish, marker or c.origin, not optional)
		-- Use the native hint only to resolve alternate Questie finishers.
		-- A generic or stale map marker must not invent a local hand-in.
		if marker and candidates[1] and d2(marker, candidates[1]) < 100^2 then candidates = {candidates[1]} end
		if candidates[1] then
			local deps = {}
			for _, t in ipairs(work) do deps[#deps + 1] = t.key end
			if pickup and #deps == 0 then deps[1] = pickup.key end
			finisher = task(c, quest, "end", "turnin", "Turn in " .. quest.name, candidates, deps, optional)
		else
			result.why[#result.why + 1] = quest.name .. (#cache.finish > 0 and " — turn-in inside an enemy town"
				or " — turn-in outside this zone or unknown")
			if optional then return end
		end
	end
	if missing then result.why[#result.why + 1] = quest.name .. " — " .. missing end
	if optional and missing then return end
	if missing then result.incomplete[id] = true end
	if optional and pickup.bagItem then
		if #work == 0 and not finisher then return end
		result.tasks[#result.tasks + 1] = pickup
	end
	for _, t in ipairs(work) do result.tasks[#result.tasks + 1] = t end
	if finisher then result.tasks[#result.tasks + 1] = finisher end
end

local function allowsLevel(c, id, level)
	local mode = c.opts.levelWindow or "range"
	if mode == "any" then return true end
	if mode == "green" then
		local compat = c.modules.QuestieCompat
		local difficulty = compat and call(compat.GetQuestDifficulty, id)
		if number(difficulty) and Enum and Enum.RelativeContentDifficulty then
			return difficulty == Enum.RelativeContentDifficulty.Easy
		end
		local green = compat and call(compat.GetQuestGreenRange)
		return number(green) and level < c.level - 2 and level >= c.level - green
	end
	local above, below = c.opts.levelAbove or 3, c.opts.levelBelow or 6
	if mode == "above" then return level <= c.level + above end
	if mode == "below" then return level >= c.level - below end
	return level >= c.level - below and level <= c.level + above
end

-- A hypothetical pickup may be waiting on the planned quest steps only.
-- Reject other unmet conditions, even when the first blocker is a quest.
local questGate = { preQuestSingle=true, preQuestGroup=true, parentQuest=true, availableStartingWith=true }
local function onlyQuestGates(db, id)
	if not db.IsDoableVerbose then return false end
	local ok, _, _, reason, requirements = pcall(db.IsDoableVerbose, id, true, false, true)
	if not ok or type(requirements) ~= "table" then return false end
	local states = db.DoableStates
	if states and reason and reason ~= states.NO_PREQUESTSINGLE and reason ~= states.NO_PREQUESTGROUP
		and reason ~= states.PARENT_INACTIVE and reason ~= states.ENABLING_QUEST_MISSING
		and reason ~= states.BREADCRUMB_ACTIVE then return false end
	local blocked = states and reason ~= nil and reason == states.BREADCRUMB_ACTIVE
	for _, req in ipairs(requirements) do
		if not req.isMet then
			if not questGate[req.field] then return false end
			blocked = true
		end
	end
	return blocked
end

local function addOffer(c, result, id, future)
	local offer = c.cache.offers[id]
	if not offer then
		local who = c.db.QueryQuestSingle(id, "startedBy")
		offer = { points=participantPoints(c, who), items=who and (who.Item or who[3]) }
		c.cache.offers[id] = offer
	end
	local item, instruction = Data:CarriedStarter(c.db, id, offer.items, c.level)
	if not item and #offer.points == 0 then return end
	local char = Questie.db and Questie.db.char
	if char and char.hidden and char.hidden[id] then return end
	if call(C_QuestLog and C_QuestLog.IsOnQuest, id) == true then return end
	local quest = c.db.GetQuest(id)
	if not quest or not text(quest.name) then return end
	if not quest.IsRepeatable and ((char and char.complete and char.complete[id])
		or call(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id) == true) then return end
	local why
	local level = number(quest.level) or number(quest.questLevel) or c.level
	if level <= 0 then level = c.level end
	if (number(quest.requiredLevel) or 0) > c.level
		or ((number(quest.requiredMaxLevel) or 0) > 0 and quest.requiredMaxLevel < c.level)
		or not allowsLevel(c, id, level) then
		why = "outside the pickup level window"
	elseif c.modules.QuestieProfessions then
		local prof = c.modules.QuestieProfessions
		local required = quest.requiredSkill or c.professions[quest.zoneOrSort]
		if required then
			local learned, skilled = call(prof.HasProfessionAndSkillLevel, prof, required)
			if not learned or not skilled then why = "required profession or skill missing" end
		end
	end
	if not why and future then
		if not onlyQuestGates(c.db, id) then return end
	elseif not why and c.db.IsDoable and call(c.db.IsDoable, id) ~= true then
		why = "Questie reports unmet requirements"
	end
	if why then result.why[#result.why + 1] = quest.name .. " — " .. why; return end
	-- The origin is a zero-walk step for the planner only. No pin or
	-- navigation arrow should lead to the spot where the bag was checked.
	local choices = item and {{x=c.origin.x, y=c.origin.y, name=instruction}} or nearest(c, offer.points, c.origin)
	if #choices == 0 then
		result.why[#result.why + 1] = quest.name .. " — pickup inside an enemy town"
		return
	end
	local pickup = task(c, quest, "start", "pickup", instruction or "Pick up " .. quest.name, choices, {}, true)
	pickup.bagItem = item
	addQuest(c, result, quest, quest, pickup, false)
end

-- Enclose all guard posts belonging to the same settlement, including gates
-- away from the inn. Only nearby towns belong in the zone's visibility graph.
local function guardTowns(c, enemy)
	local map = ns.Walking and ns.Walking.PathData and ns.Walking.PathData[c.origin.cont]
	local rect = map and ns.GetMapRect(c.mapID)
	local towns = {}
	if not rect then return towns end
	for _, hub in ipairs(map.hubs or empty) do
		if hub.side == enemy and hub.disks[1] then
			local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
			for _, disk in ipairs(hub.disks) do
				local x, y, r = unpack(disk)
				minX, maxX = math.min(minX, x-r), math.max(maxX, x+r)
				minY, maxY = math.min(minY, y-r), math.max(maxY, y+r)
			end
			local x, y = (minX+maxX)/2, (minY+maxY)/2
			local radius = 0
			for _, disk in ipairs(hub.disks) do
				radius = math.max(radius, ns.Distance(x, y, disk[1], disk[2]) + disk[3])
			end
			radius = radius + 35 -- clearance beyond the outermost guard's reach
			if x+radius >= rect.top-rect.height and x-radius <= rect.top
				and y+radius >= rect.left-rect.width and y-radius <= rect.left then
				towns[#towns+1] = {x=x, y=y, radius=radius}
			end
			c.tick()
		end
	end
	return towns
end

local function hostileTowns(c)
	local module = c.modules.Townsfolk
	local groups = module and module.townsfolk
	local faction = c.modules.QuestiePlayer.faction or call(UnitFactionGroup, "player")
	local enemy = faction == "Alliance" and "Horde" or faction == "Horde" and "Alliance"
	if not enemy then return end
	if c.cache.towns and c.cache.enemy == enemy and c.cache.services == groups then return c.cache.towns end
	local towns = guardTowns(c, enemy)
	local enemyCode = enemy:sub(1,1)
	local ids = {}
	for _, category in ipairs({"Innkeeper", "Banker", "Auctioneer"}) do
		for _, id in ipairs(groups and groups[category] or empty) do ids[id] = true end
	end
	local function addService(id, friendlyFlights)
		c.tick()
		local get = c.db.QueryNPCSingle
		if get(id, "friendlyToFaction") == enemyCode then
			local points = readSpawns(c, {{Spawns = get(id, "spawns")}})
			for _, p in ipairs(points) do
				local closest, best = nil, 170^2
				for _, town in ipairs(towns) do
					local d = d2(p, town)
					if d < best then closest, best = town, d end
				end
				if closest then closest.radius = math.max(closest.radius, math.sqrt(best) + 95)
				else
					local shared = false
					for _, flight in ipairs(friendlyFlights or empty) do
						if d2(flight,p) <= 200^2 then shared = true; break end
					end
					if not shared then towns[#towns + 1] = {x=p.x, y=p.y, radius=95} end
				end
			end
		end
	end
	for _, id in ipairs(sortedKeys(ids)) do addService(id) end
	-- Neutral ports can have separate flight masters for each faction.
	-- Their flight point alone does not make the surrounding town hostile.
	local flights, friendlyFlights = groups and groups["Flight Master"] or empty, {}
	for _, id in ipairs(flights) do
		c.tick()
		local get = c.db.QueryNPCSingle
		if c.db.IsFriendlyToPlayer(get(id, "friendlyToFaction")) then
			for _, p in ipairs(readSpawns(c, {{Spawns=get(id, "spawns")}})) do friendlyFlights[#friendlyFlights+1] = p end
		end
	end
	for _, id in ipairs(flights) do
		if not ids[id] then addService(id, friendlyFlights) end
	end
	c.cache.towns, c.cache.enemy, c.cache.services = towns, enemy, groups
	return towns
end

-- Compute a zone's usual quest levels independently of the player's log
-- size or current availability filters. Count repeated levels in a histogram.
local function levelRange(c)
	if not c.db.QuestPointers or not c.zones.GetAreaIdByUiMapId then return end
	if not levelsByArea or levelsByArea.ids ~= c.db.QuestPointers then
		local histograms = {}
		local count = 0
		for id in pairs(c.db.QuestPointers) do
			count = count + 1
			if count % 12 == 0 then c.tick() end
			local area = c.questField(id, "zoneOrSort")
			if number(area) and area > 0 then
				local level = c.questField(id, "questLevel")
				if number(level) and level > 0 then
					local hist = histograms[area]
					if not hist then hist = { total = 0 }; histograms[area] = hist end
					hist[level] = (hist[level] or 0) + 1
					hist.total = hist.total + 1
				end
			end
		end
		levelsByArea = {ids=c.db.QuestPointers, histograms=histograms}
	end
	local zone = call(c.zones.GetAreaIdByUiMapId, c.zones, c.mapID)
	local hist = levelsByArea.histograms[zone]
	if not hist then return end
	local count, low = 0, nil
	for _, level in ipairs(sortedKeys(hist)) do
		count = count + hist[level]
		if not low and count >= hist.total * 0.1 then low = level end
		if count >= hist.total * 0.9 then
			return low == level and tostring(level) or ("%d–%d"):format(low, level)
		end
	end
end

local function collectActive(c, result, id, acceptance)
	local quest = acceptance.quest or c.db.GetQuest(id)
	if not quest or not text(quest.name) then
		result.why[#result.why + 1] = ("Quest %d — waiting for Questie data"):format(id)
		return
	end
	local display = call(c.modules.TrackerMapEligibility and c.modules.TrackerMapEligibility.RefreshAndGetCapabilities, id)
	display = display or quest
	local nativeComplete = call(C_QuestLog and C_QuestLog.IsComplete, id)
	if safe(display.completionState) == -1 then
		result.why[#result.why + 1] = quest.name .. " — quest failed"
	elseif safe(display.objectivesLoaded) == false and not nativeComplete then
		result.why[#result.why + 1] = quest.name .. " — waiting for quest objectives"
	else
		addQuest(c, result, quest, display, nil, nativeComplete == true or safe(display.isComplete) == true
			or safe(display.completionState) == 1)
	end
end

function Data:Collect(mapID, origin, opts, tick)
	local modules = QuestieLoader and QuestieLoader._modules
	if not (Questie and Questie.API and Questie.API.isReady and modules and modules.QuestieDB
		and modules.ActiveQuests and modules.ActiveQuests.GetAll and modules.ZoneDB and modules.QuestiePlayer) then
		return nil, "Waiting for Questie and its Forever quest database"
	end
	local db = modules.QuestieDB
	if not (db.QueryQuestSingle and db.QueryNPCSingle and db.QueryObjectSingle and db.GetQuest and db.IsFriendlyToPlayer) then
		return nil, "Questie's Forever quest API is unavailable"
	end
	if not geometry or geometry.mapID ~= mapID or geometry.db ~= db then
		geometry = { mapID = mapID, db = db, quests = {}, offers = {}, maps = {} }
	end
	local c = { mapID=mapID, origin=origin, opts=opts or {}, tick=tick or noop, db=db,
		modules=modules, zones=modules.ZoneDB, maps=geometry.maps, cache=geometry,
		level=call(modules.QuestiePlayer.GetPlayerLevel) or 1, phased=modules.Phasing and modules.Phasing.IsSpawnVisible }
	sourceReaders(c)
	c.markers, c.professions = markerPositions(c), {}
	local professions = modules.QuestieProfessions
	if (c.opts.pickups or c.opts.unlocks) and professions and professions.GetSortIdByProfessionId then
		for _, skill in pairs(professions.professionKeys or empty) do
			local sort = professions:GetSortIdByProfessionId(skill)
			if sort then c.professions[sort] = {skill, 1} end
		end
	end
	local result = {tasks={}, why={}, towns={}, slots=0, activeIDs={}, availableIDs={}, incomplete={}}
	if c.opts.avoidTowns then
		result.towns = hostileTowns(c)
		if not result.towns then return nil, "Waiting for your faction to avoid enemy towns" end
	end
	c.towns = result.towns
	local active = modules.ActiveQuests.GetAll()
	local ids = sortedKeys(active)
	-- Snapshot map membership before yielding. Questie replaces its active
	-- map during rebuilds and mutates the available set as quests change.
	local offers = modules.AvailableQuests and modules.AvailableQuests.__availableQuests
	for id, yes in pairs(offers or empty) do if yes then result.availableIDs[id] = true end end
	for _, id in ipairs(ids) do result.activeIDs[id] = true end
	local max = call(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept) or number(MAX_QUESTLOG_QUESTS)
	local _, used = call(C_QuestLog and C_QuestLog.GetNumQuestLogEntries)
	if number(max) then result.slots = math.max(0, max - math.max(number(used) or 0, #ids)) end
	for _, id in ipairs(ids) do
		c.tick()
		if active[id] then collectActive(c, result, id, active[id]) end
	end
	if c.opts.pickups then
		for _, id in ipairs(sortedKeys(result.availableIDs)) do
			c.tick()
			if not result.activeIDs[id] then addOffer(c, result, id) end
		end
	end
	-- Fit future work to exactly the same spawns, camps, town and level
	-- filters as live offers. Never put a locked pickup into the live list.
	if c.opts.unlocks then
		local future = { tasks={}, why={}, incomplete={} }
		local reachable, pending = {}, sortedKeys(c.opts.unlocks)
		for _, task in ipairs(result.tasks) do
			if task.kind == "turnin" then reachable[task.questID] = true end
		end
		for _ = 1, 5 do
			local later, progressed = {}, false
			for _, id in ipairs(pending) do
				c.tick()
				if not reachable[id] and not result.activeIDs[id] then
					local ready = true
					for _, req in ipairs(c.opts.unlocks[id]) do
						if not reachable[req.id] then ready = false; break end
					end
					if ready then
						addOffer(c, future, id, true)
						local last = future.tasks[#future.tasks]
						if last and last.questID == id and last.kind == "turnin" then
							reachable[id], progressed = true, true
						end
					else
						later[#later+1] = id
					end
				end
			end
			if not progressed or #later == 0 then break end
			pending = later
		end
		result.forecast = future.tasks
	end
	if not c.opts.skipLevelRange then result.levels = levelRange(c) end
	return result
end

end)
