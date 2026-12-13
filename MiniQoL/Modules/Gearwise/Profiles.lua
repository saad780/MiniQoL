-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Gearwise", function(...)
local _, ns = ...
local Profiles = {}
ns.Profiles = Profiles

-- WoW Forever 1.60.1.71346. Rounded relative values informed by SixtySim
-- (sixtysim.com/data, December 2026). See README.md for the assumptions.
-- Start without talent conversions. Add them once for the active character.
local melee = { str = 2, agi = 1.65, ap = 1, sta = 0.7, armor = 0.015,
	crit = 31.5, hit = 22, hasteRating = 1.9, expertiseRating = 2.4, armorPenRating = 0.45 }
local ranged = { str = 0.15, agi = 2.8, ap = 1, rap = 1, int = 0.25, sta = 0.7, armor = 0.015,
	crit = 35, hit = 24, hasteRating = 1.85, armorPenRating = 0.35 }
local rogue = { str = 1, agi = 2, ap = 1, sta = 0.7, armor = 0.015,
	crit = 24.5, hit = 22, hasteRating = 1.5, expertiseRating = 2.45, armorPenRating = 0.4 }
local caster = { int = 0.85, sta = 0.6, spi = 0.4, sp = 2.6, mp5 = 0.8, armor = 0.01,
	crit = 24.5, hit = 28, hasteRating = 2.5 }
local healer = { int = 1.7, sta = 0.65, spi = 1.7, heal = 1.4, sp = 0.25, mp5 = 3.5, armor = 0.01,
	crit = 14, hasteRating = 0.8 }
local tank = { str = 1.3, agi = 1.6, ap = 0.55, sta = 2.4, armor = 0.1, defense = 1.6,
	dodge = 12, crit = 10.5, hit = 20, hasteRating = 0.55, expertiseRating = 3.5 }
local shield = { parry = 12, block = 5, blockValue = 0.6 }

-- Flat rating per percentage point at every level. Derive the paired defaults
-- so the score does not depend on which tooltip format the item uses.
local rating = { crit = 14, hit = 10, dodge = 12, parry = 15, block = 5 }
Profiles.classes = {}
local function Add(class, key, label, base, changes, options)
	local profile = { class = class, key = key, label = label, weights = {} }
	local weights = profile.weights
	for k, v in pairs(base) do weights[k] = v end
	for k, v in pairs(options or {}) do profile[k] = v end
	if profile.shield then for k, v in pairs(shield) do weights[k] = v end end
	for k, v in pairs(changes or {}) do weights[k] = v end
	for stat, per in pairs(rating) do
		if weights[stat] then weights[stat .. "Rating"] = weights[stat] / per end
	end
	Profiles.classes[class] = Profiles.classes[class] or {}
	table.insert(Profiles.classes[class], profile)
end

-- Preserve talent tab order. Extra builds are manual choices after tab three.
-- A spare weapon is still worth a little damage for pulls or close quarters.
local spare = 0.25
Add("WARRIOR", "arms", "Arms", melee, nil, { meleeDPS = 15, rangedDPS = spare })
Add("WARRIOR", "fury", "Fury", melee, { agi = 1.8, hit = 25, hasteRating = 1.95, expertiseRating = 1.95, armorPenRating = 0.4 },
	{ meleeDPS = 10, rangedDPS = spare })
Add("WARRIOR", "protection", "Protection", tank, { armorPenRating = 0.15 },
	{ meleeDPS = 3.25, rangedDPS = spare, shield = true })

Add("PALADIN", "holy", "Holy", healer, { int = 2.5, spi = 0.9, crit = 35, mp5 = 4, hasteRating = 1.25 },
	{ role = "healer", schools = { holy = 1 } })
Add("PALADIN", "protection", "Protection", tank, { str = 1, agi = 2.5, sta = 4, ap = 0.4, sp = 2.2, int = 0.55,
	armor = 0.15, defense = 3.1, dodge = 18, parry = 18, block = 4, crit = 21, hit = 16,
	hasteRating = 1.55, expertiseRating = 6 }, { meleeDPS = 5, shield = true, schools = { holy = 1 } })
Add("PALADIN", "retribution", "Retribution", melee, { agi = 2.35, ap = 0.85, sp = 3, int = 0.5,
	crit = 45.5, hasteRating = 3.5, expertiseRating = 5, armorPenRating = 0.2 },
	{ meleeDPS = 11, schools = { holy = 1 } })

Add("HUNTER", "beast_mastery", "Beast Mastery", ranged, nil, { rangedDPS = 8, meleeDPS = spare, shoots = true })
Add("HUNTER", "marksmanship", "Marksmanship", ranged, { agi = 2.9, int = 0.3, hasteRating = 1.95 },
	{ rangedDPS = 9, meleeDPS = spare, shoots = true })
Add("HUNTER", "survival", "Survival", ranged, { str = 0.65, rap = 0.55, sta = 1, int = 0.35,
	crit = 31.5, hasteRating = 0.8, expertiseRating = 2, armorPenRating = 0.4 },
	{ rangedDPS = 6, meleeDPS = 7, shoots = true })
Add("HUNTER", "survival_melee", "Survival (Melee)", ranged, { str = 1.1, rap = 0.3, sta = 1, int = 0.6,
	crit = 45.5, hasteRating = 1.8, expertiseRating = 5.25, armorPenRating = 0.45 },
	{ rangedDPS = 0.5, meleeDPS = 12.5, shoots = true })

Add("ROGUE", "assassination", "Assassination", rogue, { agi = 2.05, crit = 28, hit = 25, hasteRating = 1.4,
	expertiseRating = 2.75, armorPenRating = 0.45 }, { meleeDPS = 7.5, rangedDPS = spare })
Add("ROGUE", "combat", "Combat", rogue, nil, { meleeDPS = 8, rangedDPS = spare })
Add("ROGUE", "subtlety", "Subtlety", rogue, { hit = 20, hasteRating = 1, expertiseRating = 1.95,
	armorPenRating = 0.25 }, { meleeDPS = 8.75, rangedDPS = spare })

Add("PRIEST", "discipline", "Discipline", healer, { int = 2, spi = 2.05, crit = 21, mp5 = 4.1, hasteRating = 0.45 },
	{ role = "healer", wand = true, schools = { holy = 1 } })
Add("PRIEST", "holy", "Holy", healer, { crit = 17.5 }, { role = "healer", wand = true, schools = { holy = 1 } })
Add("PRIEST", "shadow", "Shadow", caster, { int = 0.7, crit = 35, hasteRating = 0.75 },
	{ schools = { shadow = 1 }, wand = true })

Add("SHAMAN", "elemental", "Elemental", caster, { int = 0.65, spi = 0.35, hasteRating = 3.3 },
	{ schools = { nature = 0.85, fire = 0.15 } })
Add("SHAMAN", "enhancement", "Enhancement", melee, { str = 2.2, agi = 1.6, int = 0.6, sp = 1.65, mp5 = 1.2,
	crit = 42, hasteRating = 2.8, expertiseRating = 5.5, armorPenRating = 0.4 },
	{ meleeDPS = 14.25, schools = { nature = 0.6, fire = 0.3, frost = 0.1 } })
Add("SHAMAN", "restoration", "Restoration", healer, { int = 3.2, spi = 1.35, crit = 17.5, hasteRating = 1.05 },
	{ role = "healer", schools = { nature = 1 } })
Add("SHAMAN", "tank", "Enhancement Tank", tank, { int = 0.6, sp = 0.9, crit = 17.5, hasteRating = 1.35 },
	{ meleeDPS = 8, shield = true, schools = { nature = 0.7, fire = 0.3 } })

Add("MAGE", "arcane", "Arcane", caster, { int = 2.5, spi = 1.75, mp5 = 1.6, crit = 28, hasteRating = 2.65 },
	{ schools = { arcane = 0.6, fire = 0.4 }, wand = true })
Add("MAGE", "fire", "Fire", caster, { int = 1.55, spi = 1, mp5 = 1.5, crit = 28, hasteRating = 2 },
	{ schools = { fire = 0.9, arcane = 0.1 }, wand = true })
Add("MAGE", "frost", "Frost", caster, { spi = 0.85, mp5 = 1.2, hasteRating = 3.2 },
	{ schools = { frost = 1 }, wand = true })

Add("WARLOCK", "affliction", "Affliction", caster, { sta = 1.1, spi = 0.25, crit = 28, hasteRating = 0.9 },
	{ schools = { shadow = 1 }, wand = true })
Add("WARLOCK", "demonology", "Demonology", caster, { sta = 1.3, spi = 0.35, hit = 29.5, hasteRating = 2.3 },
	{ schools = { shadow = 0.85, fire = 0.15 }, wand = true })
Add("WARLOCK", "destruction", "Destruction", caster, { sta = 0.9, hit = 34 },
	{ schools = { shadow = 0.8, fire = 0.2 }, wand = true })

Add("DRUID", "balance", "Balance", caster, { int = 0.65, spi = 0.35, crit = 24.5, hit = 29, hasteRating = 2.6 },
	{ schools = { arcane = 0.6, nature = 0.4 } })
Add("DRUID", "feral", "Feral (Cat)", melee, { str = 2.35, agi = 2.7, feralAP = 1, crit = 28,
	hasteRating = 1.2, expertiseRating = 1.85, armorPenRating = 0.3 }, { feral = true, meleeDPS = 14 })
Add("DRUID", "restoration", "Restoration", healer, { int = 1.65, hasteRating = 0.65 },
	{ role = "healer", schools = { nature = 1 } })
Add("DRUID", "bear", "Feral (Bear)", tank, { armor = 0.22, sta = 2.8, agi = 2, str = 1.6, ap = 0.7,
	feralAP = 0.7, defense = 3, crit = 21, hit = 25, hasteRating = 0.7, expertiseRating = 4.5, armorPenRating = 0.4 },
	{ feral = true, meleeDPS = 10 })

local defaults = { WARRIOR = "arms", PALADIN = "retribution", HUNTER = "beast_mastery", ROGUE = "combat",
	PRIEST = "shadow", SHAMAN = "enhancement", MAGE = "frost", WARLOCK = "affliction", DRUID = "feral" }
local specIDs = {
	[71] = "arms", [72] = "fury", [73] = "protection", [65] = "holy", [66] = "protection", [70] = "retribution",
	[253] = "beast_mastery", [254] = "marksmanship", [255] = "survival", [259] = "assassination", [260] = "combat", [261] = "subtlety",
	[256] = "discipline", [257] = "holy", [258] = "shadow", [262] = "elemental", [263] = "enhancement", [264] = "restoration",
	[62] = "arcane", [63] = "fire", [64] = "frost", [265] = "affliction", [266] = "demonology", [267] = "destruction",
	[102] = "balance", [103] = "feral", [104] = "bear", [105] = "restoration",
}

function Profiles:Find(class, key)
	for _, profile in ipairs(self.classes[class] or {}) do if profile.key == key then return profile end end
end

---------------------------------------------------------------------------
-- Values set by hand
---------------------------------------------------------------------------
-- Every number above is a judgement, and a player may judge differently. Any
-- of a build's values can be replaced, per character and per build. The
-- defaults are never written over: a value set back to its default, or
-- cleared, is simply the build's own again.
--   max and step size the control the panel draws; hint is its tooltip.
local PER_POINT = "What one point is worth. "
Profiles.STATS = {
	{ key = "str", label = "Strength", max = 5, step = 0.05, hint = PER_POINT .. "Strength adds attack power for melee builds." },
	{ key = "agi", label = "Agility", max = 5, step = 0.05, hint = PER_POINT .. "Agility adds crit, dodge and armor, and attack power for rogues, hunters and cats." },
	{ key = "sta", label = "Stamina", max = 5, step = 0.05, hint = PER_POINT .. "Stamina is health. Leveling priorities add their own bonus on top of this." },
	{ key = "int", label = "Intellect", max = 5, step = 0.05, hint = PER_POINT .. "Intellect adds mana and spell crit. The default includes power from learned talents." },
	{ key = "spi", label = "Spirit", max = 5, step = 0.05, hint = PER_POINT .. "Spirit aids regeneration. The default includes Spiritual Guidance. Leveling adds a recovery bonus." },
	{ key = "ap", label = "Attack power", max = 3, step = 0.05, hint = PER_POINT .. "Attack power written on the item itself." },
	{ key = "rap", label = "Ranged attack power", max = 3, step = 0.05, hint = PER_POINT .. "Attack power that only counts for ranged attacks." },
	{ key = "feralAP", label = "Feral attack power", max = 3, step = 0.05, hint = PER_POINT .. "Attack power that only counts in cat and bear form." },
	{ key = "sp", label = "Spell power", max = 6, step = 0.05, hint = PER_POINT .. "Spell damage. Bonuses to one school count according to the build's usual mix of spells." },
	{ key = "heal", label = "Healing", max = 4, step = 0.05, hint = PER_POINT .. "Healing added to spells." },
	{ key = "mp5", label = "Mana per 5 seconds", max = 10, step = 0.1, hint = PER_POINT .. "Mana restored every five seconds." },
	{ key = "crit", label = "Crit chance", max = 50, step = 0.5, hint = "What each 1% chance to crit is worth." },
	{ key = "hit", label = "Hit chance", max = 50, step = 0.5, hint = "What each 1% chance to hit is worth." },
	{ key = "critRating", label = "Crit rating", max = 4, step = 0.05, hint = PER_POINT .. "14 rating adds 1% crit." },
	{ key = "hitRating", label = "Hit rating", max = 5, step = 0.05, hint = PER_POINT .. "10 rating adds 1% hit. Reduce the value if you have enough hit for your target." },
	{ key = "hasteRating", label = "Haste rating", max = 5, step = 0.05, hint = PER_POINT .. "10 rating adds 1% haste." },
	{ key = "expertiseRating", label = "Expertise rating", max = 8, step = 0.05, hint = PER_POINT .. "Expertise reduces the chance of melee attacks being dodged or parried." },
	{ key = "armorPenRating", label = "Armor penetration", max = 3, step = 0.05, hint = PER_POINT .. "Armor penetration lets physical attacks ignore some enemy armor." },
	{ key = "armor", label = "Armor", max = 0.5, step = 0.005, hint = PER_POINT .. "Small on purpose: armor comes in tens and hundreds." },
	{ key = "defense", label = "Defense", max = 6, step = 0.1, hint = PER_POINT .. "Defense makes a tank harder to hit and to crit." },
	{ key = "dodge", label = "Dodge chance", max = 50, step = 0.5, hint = "What each 1% chance to dodge is worth." },
	{ key = "parry", label = "Parry chance", max = 50, step = 0.5, hint = "What each 1% chance to parry is worth." },
	{ key = "block", label = "Block chance", max = 50, step = 0.5, hint = "What each 1% chance to block is worth." },
	{ key = "blockValue", label = "Block value", max = 3, step = 0.05, hint = PER_POINT .. "How much damage each block stops." },
	{ key = "dodgeRating", label = "Dodge rating", max = 3, step = 0.05, hint = PER_POINT .. "Rating is the small-number form of dodge chance." },
	{ key = "parryRating", label = "Parry rating", max = 3, step = 0.05, hint = PER_POINT .. "Rating is the small-number form of parry chance." },
	{ key = "blockRating", label = "Block rating", max = 3, step = 0.05, hint = PER_POINT .. "Rating is the small-number form of block chance." },
	{ key = "meleeDPS", label = "Melee weapon damage", max = 30, step = 0.25, hint = "What each point of damage per second on a melee weapon is worth. The off hand counts for half." },
	{ key = "rangedDPS", label = "Ranged weapon damage", max = 30, step = 0.25, hint = "What each point of damage per second on a bow, gun, crossbow or thrown weapon is worth." },
}
local statByKey = {}
for _, stat in ipairs(Profiles.STATS) do statByKey[stat.key] = stat end
-- Weapon damage is kept on the build itself, not among its stat weights.
local DAMAGE = { meleeDPS = true, rangedDPS = true }

-- The build's own value for a stat, or nil where the build has no use for it:
-- only what a build weighs can be set, so the list is short and is the
-- build's own.
function Profiles:Default(class, key, stat)
	local base = self:Find(class, key)
	if not base or not statByKey[stat] then return nil end
	local active = ns.profile
	if active and active.class == class and active.key == key and active.adjusted and active.adjusted[stat] then
		return active.adjusted[stat]
	end
	if DAMAGE[stat] then return base[stat] end
	return base.weights[stat]
end

local function Saved(key, create)
	local db = ns.db
	if not db or not key then return nil end
	if type(db.custom) ~= "table" then
		if not create then return nil end
		db.custom = {}
	end
	if type(db.custom[key]) ~= "table" then
		if not create then return nil end
		db.custom[key] = {}
	end
	return db.custom[key]
end

-- The value in use and the default it stands in for.
function Profiles:Value(class, key, stat)
	local default = self:Default(class, key, stat)
	if default == nil then return nil end
	local saved = Saved(key)
	local value = saved and saved[stat]
	return ns.Number(value) and value or default, default
end

function Profiles:SetValue(class, key, stat, value)
	local default = self:Default(class, key, stat)
	if default == nil then return false end
	local info = statByKey[stat]
	if ns.Number(value) then
		-- Sliders hand back floats a hair off the step.
		value = math.max(0, math.min(info.max, math.floor(value / info.step + 0.5) * info.step))
		value = tonumber(("%.4f"):format(value))
	end
	if not ns.Number(value) or math.abs(value - default) < info.step / 2 then
		local saved = Saved(key)
		if saved then
			saved[stat] = nil
			if next(saved) == nil then ns.db.custom[key] = nil end
		end
	else
		Saved(key, true)[stat] = value
	end
	return true
end

-- How many of a build's values differ from its own.
function Profiles:Changed(class, key)
	local count = 0
	for stat, value in pairs(Saved(key) or {}) do
		if ns.Number(value) and self:Default(class, key, stat) ~= nil then count = count + 1 end
	end
	return count
end

function Profiles:Reset(key)
	if ns.db and type(ns.db.custom) == "table" then ns.db.custom[key] = nil end
end

local function TalentPoints(tab, ranks)
	-- Classic-style talents expose the purchased rank as the fifth result.
	-- Sum ranks rather than guessing which numeric tab field contains points.
	if GetNumTalents and GetTalentInfo then
		local ok, count = pcall(GetNumTalents, tab)
		if ok and ns.Number(count) and count > 0 then
			local total = 0
			for index = 1, count do
				local success, name, _, _, _, rank = pcall(GetTalentInfo, tab, index)
				if success and ns.Number(rank) and rank > 0 and rank <= 10 then
					total = total + rank
					if ns.Text(name) then ranks[name] = rank end
				end
			end
			return total
		end
	end
	if GetTalentTabInfo then
		local ok, first, _, third, _, fifth = pcall(GetTalentTabInfo, tab)
		local points = type(first) == "string" and third or fifth
		if ok and ns.Number(points) and points >= 0 and points <= 100 then return points end
	end
	return 0
end

-- Forever exposes one class tree with three ordered groups. The specialization
-- ID can identify only the class. Read committed ranks, including off-tree
-- points for conversions, and leave previews in the talent window alone.
local function TraitName(configID, node)
	local entryID = node.activeEntry and node.activeEntry.entryID or (node.entryIDs and node.entryIDs[1])
	if not ns.Number(entryID) or not C_Traits.GetEntryInfo or not C_Traits.GetDefinitionInfo then return end
	local entry = C_Traits.GetEntryInfo(configID, entryID)
	local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
	if not def then return end
	if ns.Text(def.overrideName) then return def.overrideName end
	local spellID = def.overriddenSpellID or def.spellID
	if ns.Number(spellID) and C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
end

local function ActiveTraits(class)
	local traits, specs = C_Traits, C_SpecializationInfo
	if not traits or not traits.GetConfigInfo or not traits.GetGroupDisplayInfoByTreeID then return end
	local id = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
	if not ns.Number(id) and specs and specs.GetActiveSpecGroup and specs.GetCombatConfigIDForSpecGroup then
		local group = specs.GetActiveSpecGroup()
		if ns.Number(group) then id = specs.GetCombatConfigIDForSpecGroup(group) end
	end
	if not ns.Number(id) then return end
	local cache = Profiles.traits
	if cache and (cache.class ~= class or cache.id ~= id) then cache = nil end
	if cache and not Profiles.traitsDirty then return cache end
	if traits.ConfigHasStagedChanges and traits.ConfigHasStagedChanges(id) ~= false then return cache end
	local config = traits.GetConfigInfo(id)
	local tree = config and config.treeIDs and config.treeIDs[1]
	if not ns.Number(tree) then return cache end
	local groups = traits.GetGroupDisplayInfoByTreeID(tree)
	if type(groups) ~= "table" or #groups ~= 3 then return cache end
	if ns.Number(groups[1].orderIndex) and ns.Number(groups[2].orderIndex) and ns.Number(groups[3].orderIndex) then
		table.sort(groups, function(a, b) return a.orderIndex < b.orderIndex end)
	end
	local ids, tabs = {}, {}
	for tab, group in ipairs(groups) do
		ids[tab], tabs[group.groupID] = group.groupID, tab
	end
	local info = { class = class, id = id, points = { 0, 0, 0 }, ranks = {} }
	local nodes = traits.GetTreeNodes and traits.GetNodeInfo and traits.GetTreeNodes(tree)
	for _, nodeID in ipairs(nodes or {}) do
		local node = traits.GetNodeInfo(id, nodeID)
		local rank = node and (node.ranksPurchased or node.activeRank)
		if ns.Number(rank) and rank > 0 and node.isVisible ~= false then
			for _, groupID in ipairs(node.groupIDs or {}) do
				local tab = tabs[groupID]
				if tab then info.points[tab] = info.points[tab] + rank; break end
			end
			local ok, name = pcall(TraitName, id, node)
			if ok and ns.Text(name) then info.ranks[name] = rank end
		end
	end
	-- The group totals also work when individual nodes lack group IDs. Empty
	-- groups can be omitted and the returned order can differ from the UI.
	if traits.GetGroupCurrencyInfo then
		local ok, spent = pcall(traits.GetGroupCurrencyInfo, id, ids)
		for _, group in ipairs(ok and spent or {}) do
			local tab = tabs[group.traitNodeGroupID]
			local currency = group.currencyInfos and group.currencyInfos[1]
			if tab and currency and ns.Number(currency.spent) then info.points[tab] = currency.spent end
		end
	end
	if not nodes and not traits.GetGroupCurrencyInfo then return cache end
	Profiles.traits, Profiles.traitsDirty = info, nil
	return info
end

local function Talents(class)
	local ok, traits = pcall(ActiveTraits, class)
	if ok and traits then return traits.points, traits.ranks end
	local points, ranks = {}, {}
	for tab = 1, 3 do points[tab] = TalentPoints(tab, ranks) end
	return points, ranks
end

local dexterity = { 0.33, 0.66, 1 }
local guidance = { 0.01, 0.03, 0.05, 0.06, 0.08 }
local instinct = { 0.12, 0.25 }
local function Adjust(profile, ranks, level)
	local w, class, key = profile.weights, profile.class, profile.key
	local function Set(stat, value)
		-- Match the stat panel's steps. Keep the tuned default separate from
		-- saved overrides and the final leveling multiplier.
		local step = statByKey[stat].step
		value = tonumber(("%.4f"):format(math.floor(value / step + 0.500001) * step))
		profile.adjusted = profile.adjusted or {}
		profile.adjusted[stat] = value
		if DAMAGE[stat] then profile[stat] = value else w[stat] = value end
	end
	if profile.leveling and level < 20 and not profile.feral then
		local floor = level < 10 and 8 or 2
		if not profile.meleeDPS then profile.meleeDPS = floor
		elseif profile.meleeDPS < floor then Set("meleeDPS", floor) end
	end
	if class == "HUNTER" and ranks["Careful Aim"] then
		Set("int", w.int + 0.2 * ranks["Careful Aim"] * w.ap)
	elseif class == "SHAMAN" then
		local ap = dexterity[ranks["Mental Dexterity"]] or 0
		local power = 0.15 * (ranks["Mental Quickness"] or 0)
		if ap + power > 0 then Set("int", w.int + ap * (w.ap or 0) + power * (w.sp + (w.heal or 0))) end
	elseif class == "PALADIN" and ranks["Champion of the Light"] then
		Set("int", w.int + 0.12 * ranks["Champion of the Light"] * w.sp)
	elseif class == "PRIEST" and ranks["Spiritual Guidance"] then
		local rank = ranks["Spiritual Guidance"]
		Set("spi", w.spi + 0.05 * rank * (w.heal or 0) + (guidance[rank] or 0) * w.sp)
	elseif class == "DRUID" then
		if profile.feral and level < 10 then
			Set("meleeDPS", 10)
			Set("int", 0.6)
		elseif w.heal and ranks["Natural Instinct"] then
			Set("int", w.int + (instinct[ranks["Natural Instinct"]] or 0) * w.heal)
		end
	elseif key == "destruction" and (ranks["Fire and Brimstone"] or ranks["Emberstorm"]) then
		profile.schools = { fire = 0.8, shadow = 0.2 }
	end
end

local function ResourcePerPoint(index)
	if UnitStat then
		local ok, _, effective = pcall(UnitStat, "player", index)
		if ok and ns.Number(effective) and effective > 0 and effective < 20 then return 1 end
	end
	return 15
end

function Profiles:Detect()
	local className, class = UnitClass("player")
	local options = self.classes[class]
	if not options then return nil end
	-- On the level-up event the game can still report the old level; the level
	-- the event announced is kept in ns.level (Core.lua).
	local level = math.max(1, UnitLevel("player") or 1, ns.level or 1)
	local points, ranks = Talents(class)
	local key, source = ns.db and ns.db.spec or "auto", "Manual"
	if key == "auto" or not self:Find(class, key) then
		key, source = nil, "Auto"
		local best, count = 0, 0
		for tab = 1, 3 do
			if points[tab] > count then best, count = tab, points[tab] end
		end
		if best > 0 then key = options[best].key end
		if key == "feral" and ranks["Natural Reaction"] then key = "bear" end
		if not key then
			local getSpec = GetSpecialization or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
			local getInfo = GetSpecializationInfo or (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo)
			if getSpec and getInfo then
				local ok, index = pcall(getSpec)
				if ok and ns.Number(index) then
					local success, id = pcall(getInfo, index)
					if success then key = specIDs[id] end
				end
			end
		end
		if not self:Find(class, key) then key, source = defaults[class], "No talents yet" end
	end
	local base = self:Find(class, key)
	local profile = {}
	for k, v in pairs(base) do if k ~= "weights" then profile[k] = v end end
	profile.level, profile.className, profile.source = level, className, source
	profile.leveling = ns.db and (ns.db.mode == "leveling" or (ns.db.mode == "auto" and level < 60))
	profile.weights = {}
	for k, v in pairs(base.weights) do profile.weights[k] = v end
	Adjust(profile, ranks, level)
	-- Values set by hand stand in for the build's own.
	for stat, value in pairs(Saved(key) or {}) do
		if ns.Number(value) and statByKey[stat] and (profile.weights[stat] or (DAMAGE[stat] and profile[stat])) then
			if DAMAGE[stat] then profile[stat] = value else profile.weights[stat] = value end
			profile.custom = true
		end
	end
	if profile.leveling then
		profile.weights.sta = (profile.weights.sta or 0) * 1.35
		profile.weights.spi = (profile.weights.spi or 0.15) * (level < 40 and 1.5 or 1.15)
	end
	-- Materialize school weights for both scoring and the tooltip's sort order.
	for school, fraction in pairs(profile.schools or {}) do
		profile.weights[school] = profile.weights.sp * fraction
	end
	profile.weights.health = (profile.weights.sta or 0) / ResourcePerPoint(3)
	-- Flat mana does not give attack power or spell damage from Intellect.
	local mana = math.min(profile.weights.int or 0, base.weights.int or profile.weights.int or 0)
	profile.weights.mana = mana / ResourcePerPoint(4)
	profile.weights.hp5 = profile.leveling and 1 or 0.2
	return profile
end

end)
