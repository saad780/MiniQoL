-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Wayfinder", function(...)
-- One matching policy for service locations in both map views. Choose recorded
-- anchors before grouping temporary addon locations; proximity is not transitive.
local _, ns = ...
local Locations = ns:NewModule("ServiceLocations")
local MATCH_YARDS = 60 -- the largest possible match, including screen overlap

function Locations:Less(a,b)
	local ai,bi=a.id or 0,b.id or 0
	if ai~=bi then return ai<bi end
	if a.x~=b.x then return a.x<b.x end
	if a.y~=b.y then return a.y<b.y end
	local ac,bc=ns.CategoryByID[a.cat],ns.CategoryByID[b.cat]
	local ao,bo=ac and ac.order or 100,bc and bc.order or 100
	if ao~=bo then return ao<bo end
	return (a.n or "")<(b.n or "")
end

function Locations:Same(a,b)
	local distance=ns.Distance(a.x,a.y,b.x,b.y)
	if a.c and b.c and a.c ~= b.c then return false end
	local ai=type(a.id)=="number" and a.id>0 and a.id or nil
	local bi=type(b.id)=="number" and b.id>0 and b.id or nil
	local af = a.cat == "flight" or a.cats and a.cats.flight
	local bf = b.cat == "flight" or b.cats and b.cats.flight
	-- Taxi-node names describe a town, while its NPC has a personal name.
	if af and bf and distance <= 40 and not (ai and bi) and
		(a.kind == "taxi" or b.kind == "taxi" or a.seed or b.seed) then return true end
	if distance>25 then return false end
	if ai and bi then return ai==bi end
	local shared=a.cat and a.cat==b.cat
	for cat in pairs(a.cats or {}) do if b.cats and b.cats[cat] then shared=true;break end end
	-- A built-in location is one person at a counter, and Seeds.lua has already
	-- paired each with the recorded location that stands for it. One still
	-- showing beside a record, or beside another built-in one, is somebody
	-- else: three auctioneers are three icons. Only a temporary addon marker,
	-- which nothing has paired off, is still matched to it by place.
	if a.seed or b.seed then
		if a.seed and b.seed then return shared and distance<2 or false end
		local other=a.seed and b or a
		if other.kind then return false end
		if shared then return true end
	end
	local named=a.n and b.n and a.n~="Map icon" and b.n~="Map icon"
	if named and a.n~=b.n then return false end
	if named and (ai or bi) then return true end
	return shared and distance<2 or false
end

-- Nearby bankers/auctioneers share one readable icon at wider zooms. So do two
-- built-in locations of any one kind: each is its own icon once there is room
-- to draw it, and never a pile of them when there is not. `cat` says what both
-- are being drawn as, for callers holding records rather than entries.
function Locations:Overlaps(a, b, pixels, cat)
	local kind = cat or a.cat
	if kind ~= (cat or b.cat) or pixels >= 14 then return false end
	if not (kind == "bank" or kind == "auction" or kind == "flight" or (a.seed and b.seed)) then return false end
	return (not a.c or not b.c or a.c == b.c) and ns.Distance(a.x,a.y,b.x,b.y) <= MATCH_YARDS
end

-- Feed pins in display priority order. Only the kept pins can hide a later
-- one, and a match must be in the same cell or one of its eight neighbors.
function Locations:NewDuplicateCheck(matches)
	local columns = {}
	return function(entry, x, y)
		local col, row = math.floor(x / MATCH_YARDS), math.floor(y / MATCH_YARDS)
		for i = col - 1, col + 1 do
			local column = columns[i]
			if column then
				for j = row - 1, row + 1 do
					local bucket = column[j]
					if bucket then
						for _, prior in ipairs(bucket) do
							if matches(entry, prior) then return true end
						end
					end
				end
			end
		end
		local column = columns[col]
		if not column then column = {}; columns[col] = column end
		local bucket = column[row]
		if not bucket then bucket = {}; column[row] = bucket end
		bucket[#bucket + 1] = entry
		return false
	end
end

function Locations:Select(entries)
	local function Quality(e)
		return e.rec.seed and 1 or e.rec.ephemeral and 2 or e.rec.kind == "taxi" and 3 or 4
	end
	table.sort(entries, function(a,b)
		local aq,bq = Quality(a),Quality(b)
		if aq ~= bq then return aq > bq end
		return self:Less(a,b)
	end)
	local kept = {}
	local duplicate = self:NewDuplicateCheck(function(a, b)
		return (a.c or 0) == (b.c or 0) and (self:Same(a, b) or self:Overlaps(a, b,
			ns.Distance(a.screenX, a.screenY, b.screenX, b.screenY)))
	end)
	for _, entry in ipairs(entries) do
		if entry.cat == "quest" or not duplicate(entry, entry.x, entry.y) then
			kept[#kept+1] = entry
		end
	end
	return kept
end

end)
