local root = ...
local ns = {}
for _, file in ipairs({ "Search", "Fuzzy", "Catalog", "Quests", "Library", "Character" }) do
    assert(loadfile(root .. "/WorldCodex/" .. file .. ".lua"))("MiniQoL", ns)
end
local codex = ns.WorldCodex
local serial = {}
C_Timer = { After = function(_, callback) serial[#serial + 1] = callback end }
function codex:IndexChanged() end
local function first(query, scope)
    return assert(codex:Search(query, scope or "all", 40)[1], "Missing " .. query)
end
local function rowText(rows, name)
    for _, row in ipairs(rows) do if row.text:find(name, 1, true) then return row end end
    error("Missing detail: " .. name)
end
local counts = {}
for _, group in ipairs({ "recipes", "professions", "maps", "areas", "extraItems" }) do
    local n = 0
    for _ in pairs(codex.Catalog(group)) do n = n + 1 end
    counts[group] = n
end
assert(counts.recipes >= 2000 and counts.professions == 12 and counts.areas > 900 and counts.maps >= 60)
assert(codex.catalogRelease.build:match("^1%.60%."))

-- The packaged reference works without QuestieDB, Explore or another addon.
function ns:QuestieData() end
local fields, detail, source = codex:LibraryDetails(first("recipe:2544"))
assert(fields:find("Cooking", 1, true) and fields:find("Skill 75", 1, true))
assert(source:find("ForeverDB", 1, true))
assert(rowText(detail, "Crawler Meat").link.query == "item:2674")
assert(rowText(detail, "Creates · Crab Cake").link.itemID == 2683)
assert(rowText(detail, "Yellow 115"))
assert(rowText(detail, "Where to learn"))
local hasMappedTrainer = false
for _, entry in ipairs(detail) do
    if entry.point and entry.link and entry.link.query:match("^npc:") then hasMappedTrainer = true end
end
assert(hasMappedTrainer, "Trainer names and map coordinates work without Questie installed")
local new = first("recipe:1244431")
assert(new.name == "Minor Healing Potion" and new.detail:find("First Aid", 1, true))
assert(first("recipe:smoked sagefish").id == 25704)
assert(first("sagefish cooking", "recipe").type == "recipe")
local _, item = codex:LibraryDetails(first("item:21071"))
assert(rowText(item, "Reagent for · Smoked Sagefish").link.query == "recipe:25704")
assert(first("item:266132").name:find("Blessed Moonwell Water", 1, true))
assert(first("place:elwynn forest").id == 1429)
assert(first("place:goldshire").type == "area")
local _, area = codex:LibraryDetails(first("place:goldshire"))
assert(area[1].link.mapID == 1429)

local function entity(data)
    return { GetAllIds = function() return { 7101 } end, Get = function(id, field) return id == 7101 and data[field] end }
end
local provider = {
    Quest = entity({ name = "The Missing Gatekeeper" }), Npc = entity({ name = "Obsidian Horror", minLevel = 25, rank = 4 }),
    Object = entity({ name = "Moonlit Crate", questStarts = { 7101 } }), Item = entity({ name = "Obsidian Shard" }),
}
function ns:QuestieData() return provider end
codex:Search("obsidian", "npc", 40)
codex:Search("moonlit", "object", 40)
while #serial > 0 do table.remove(serial, 1)() end
assert(first("obsidian", "npc").id == 7101)
assert(first("npc:7101").name == "Obsidian Horror")
local _, object = codex:LibraryDetails(first("moonlit", "object"))
assert(rowText(object, "The Missing Gatekeeper").link.query == "quest:7101")

local owner = { name = "Test Crafter", bags = { [0] = { [2674] = 6 } } }
ns.Characters = { records = { owner, { name = "Test Banker", bank = { [2674] = 9 } } }, Current = function() return owner end }
local shared, learned = false, false
C_TradeSkillUI = {
    IsTradeSkillLinked = function() return shared end,
    GetAllRecipeIDs = function() return { 2544 } end,
    GetBaseProfessionInfo = function() return { professionID = 185 } end,
    GetRecipeInfo = function() return { learned = learned } end,
}
codex:SaveRecipeKnowledge()
assert(codex:RecipeKnowledge(2544) == false)
shared, learned = true, true
codex:SaveRecipeKnowledge()
assert(codex:RecipeKnowledge(2544) == false, "An inspected or linked profession cannot replace the local snapshot")
shared = false
codex:SaveRecipeKnowledge()
assert(codex:RecipeKnowledge(2544) == true and owner.codexRecipes[2544] == true)
local _, inventory = codex:CharacterDetails(first("inventory:crawler meat"))
assert(rowText(inventory, "Test Banker · 9 in bank"))
assert(rowText(inventory, "Test Crafter · 6 in bags"))

function GetNumBindings() return 1 end
function GetBinding() return "TOGGLEWORLDMAP", "Interface", "M" end
BINDING_NAME_TOGGLEWORLDMAP = "World Map"
local _, binding = codex:CharacterDetails(first("key:world map"))
assert(rowText(binding, "TOGGLEWORLDMAP"))
function GetCategoryList() return { 17 } end
function GetCategoryNumAchievements() return 1 end
function GetAchievementInfo() return 18, "Master Angler", 10, true, nil, nil, nil, "Win a fishing contest", nil, 1234, "Fishing title" end
function GetAchievementNumCriteria() return 1 end
function GetAchievementCriteriaInfo() return "Win the contest", nil, true, 1, 1 end
local _, achievement = codex:CharacterDetails(first("achievement:master angler"))
assert(rowText(achievement, "Fishing title") and rowText(achievement, "Done · Win the contest"))

C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 2 } } end,
    GetTreeNodes = function() return { 3 } end,
    GetNodeInfo = function() return { entryIDs = { 4 }, activeEntry = { entryID = 4, rank = 2 } } end,
    GetEntryInfo = function() return { definitionID = 5, maxRanks = 3 } end,
    GetDefinitionInfo = function() return { overrideName = "Keen Aim", spellID = 7 } end,
}
local _, talents = codex:CharacterDetails(first("talent:keen aim"))
assert(rowText(talents, "Ranks selected · 2/3"))
print("World Codex ForeverDB snapshot, recipes, recipe knowledge, NPCs, objects, places and character searches passed")
