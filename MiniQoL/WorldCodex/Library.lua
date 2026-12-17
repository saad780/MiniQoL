local _, ns = ...
local Codex = ns.WorldCodex
local Read, Text, Number, normalize = Codex.Read, Codex.Text, Codex.Number, Codex.Normalize
local empty, catalog = {}, {}
local ranks = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }

function Codex.Catalog(group)
    if not catalog[group] then
        local loaders = Codex.catalogLoaders
        local loader = loaders and loaders[group]
        catalog[group] = loader and loader() or empty
        if loader then loaders[group] = nil end
    end
    return catalog[group]
end

local function DataSource()
    return Codex.catalogRelease and ("ForeverDB · " .. Codex.catalogRelease.build) or "ForeverDB"
end

local function Row(kind, id, name, detail, score)
    return { key = kind .. ":" .. id, type = kind, id = id, name = name, detail = detail, score = score,
        npcID = kind == "npc" and id or nil, itemID = kind == "item" and id or nil }
end

local entityKinds = {
    { kind = "npc", ids = "npcIDs", detail = "NPC", index = {} },
    { kind = "object", ids = "objectIDs", detail = "World object", index = {} },
    { kind = "item", ids = "itemIDs", detail = "Item", index = {} },
}

local function LiveSpellName(id)
    return Text(Read(C_Spell and C_Spell.GetSpellName, id)) or Text(Read(GetSpellInfo, id))
end

local function EntityMatches(provider, spec, query, id, emit)
    if not provider then return false end
    local get = provider[spec.kind]
    if not get then return false end
    local function add(key, name, score)
        local detail, mapID = spec.detail, nil
        if spec.kind == "npc" then
            local level, rank, area = Number(Read(get, key, "minLevel")), Number(Read(get, key, "rank")), Number(Read(get, key, "zoneID"))
            if level and level > 0 then detail = (ranks[rank] or "NPC") .. " · Level " .. level end
            if area and area > 0 then mapID = Codex.AreaMap(provider, area) end
        end
        local result = Row(spec.kind, key, name, detail, score)
        result.mapID = mapID
        emit(result)
    end
    if id then
        local name = Text(Read(get, id, "name"))
        if name then add(id, name, 155) end
        return false
    end
    local index = spec.index
    Codex.Index(index, provider.key, provider[spec.ids], function(entries, key)
        local name = Text(Read(get, key, "name"))
        if not name then return end
        entries[#entries + 1] = { key, name, normalize(name) }
    end, function() Codex:IndexChanged("catalog") end)
    for _, entry in ipairs(index.entries or empty) do
        local score = Codex.Match(entry[3], query)
        if score then add(entry[1], entry[2], score) end
    end
    return index.loading == true
end

local recipeIndex, craftRelations
local function Recipes()
    if recipeIndex then return recipeIndex end
    recipeIndex, craftRelations = {}, {}
    local names = Codex.Catalog("recipeItems")
    local skills = Codex.Catalog("professions")
    for id, record in pairs(Codex.Catalog("recipes")) do
        local skill, output = skills[record[2]] or "Profession", names[record[4]]
        local words = { skill, "recipe", output or "" }
        local function relate(itemID, role)
            if itemID <= 0 then return end
            local links = craftRelations[itemID] or {}
            craftRelations[itemID] = links
            links[#links + 1] = { id, role }
        end
        relate(record[4], "Crafted by")
        for _, pair in ipairs(record[5]) do
            relate(pair[1], "Reagent for")
            if names[pair[1]] then words[#words + 1] = names[pair[1]] end
        end
        for _, itemID in ipairs(record[7]) do
            relate(itemID, "Teaches")
            if names[itemID] then words[#words + 1] = names[itemID] end
        end
        local localized
        if GetLocale and GetLocale() ~= "enUS" and GetLocale() ~= "enGB" then localized = LiveSpellName(id) end
        recipeIndex[id] = { name = localized or record[1], matched = normalize(localized or record[1]),
            context = normalize(record[1] .. " " .. table.concat(words, " ")), skill = skill }
    end
    return recipeIndex
end

local function RecipeMatches(query, id, emit)
    local rows = Recipes()
    local function add(i, row)
        local score = id and id == i and 165 or (not id and Codex.Match(row.matched, query, row.context))
        if score then emit(Row("recipe", i, row.name, "Recipe · " .. row.skill, score)) end
    end
    if id then if rows[id] then add(id, rows[id]) end; return end
    for i, row in pairs(rows) do add(i, row) end
end

local lookup = {}
local function NamedMatches(group, kind, query, id, emit, detail)
    local values = Codex.Catalog(group)
    local function add(i, value, normalized, context)
        local name = type(value) == "table" and value[1] or value
        local score = id and i == id and 155 or (not id and Codex.Match(normalized, query, context))
        if score then emit(Row(kind, i, name, detail, score)) end
    end
    if id then if values[id] then add(id, values[id]) end; return end
    if not lookup[group] then
        lookup[group] = {}
        for i, value in pairs(values) do
            local name = type(value) == "table" and value[1] or value
            local context = group == "talents" and normalize(value[2] .. " " .. value[3]) or nil
            if name then lookup[group][#lookup[group] + 1] = { i, value, normalize(name), context } end
        end
    end
    for _, row in ipairs(lookup[group]) do add(row[1], row[2], row[3], row[4]) end
end

function Codex:CatalogMatches(query, scope, id, explicit, emit)
    local all, loading = scope == "all", false
    local provider = self.Providers()
    for _, spec in ipairs(entityKinds) do
        if all or scope == spec.kind then
            local building = EntityMatches(provider, spec, query, id, emit)
            loading = loading or building
        end
    end
    if all or scope == "recipe" then RecipeMatches(query, id, emit) end
    if all or scope == "item" then
        NamedMatches("extraItems", "item", query, id, emit, "Item")
        NamedMatches("recipeItems", "item", query, id, emit, "Item")
        if id then
            local name = Text(Read(C_Item and C_Item.GetItemNameByID, id))
            if name then emit(Row("item", id, name, "Item", 155)) end
        end
    end
    if all or scope == "place" then
        NamedMatches("maps", "map", query, id, emit, "Map")
        NamedMatches("areas", "area", query, id, emit, "Subzone")
    end
    if all or scope == "character" or scope == "spell" then
        NamedMatches("spells", "spell", query, id, emit, "Spell")
        if id and explicit and scope == "spell" then
            local name = LiveSpellName(id)
            if name then emit(Row("spell", id, name, "Spell (game)", 160)) end
        end
    end
    if all or scope == "character" or scope == "talent" then NamedMatches("talents", "talent", query, id, emit, "Talent") end
    return loading
end

local function Add(rows, text, link, point)
    rows[#rows + 1] = { text = text, point = point, link = link }
end

local function Header(rows, text)
    rows[#rows + 1] = { heading = true, text = text }
end

local function Item(rows, provider, id, label)
    Add(rows, (label or "") .. Codex.ItemName(provider, id), { itemID = id, query = "item:" .. id })
end

local function Player()
    return ns.Explorer and ns.Explorer.PlayerPosition and ns.Explorer.PlayerPosition()
        or { mapID = Read(C_Map and C_Map.GetBestMapForUnit, "player") }
end

local function Spots(rows, provider, name, spawns, link)
    local locations = provider and Codex.SpawnPlaces(provider, spawns, name, Player()) or empty
    for n = 1, math.min(#locations, 12) do Add(rows, name, link, locations[n]) end
    if #locations > 12 then Add(rows, ("%d more mapped areas"):format(#locations - 12)) end
    return #locations
end

local function Trainer(rows, provider, id, cost)
    local packed = Codex.Catalog("trainers")[id] or empty
    local name = Text(Read(provider and provider.npc, id, "name")) or packed[1] or ("NPC #" .. id)
    local label = name
    if cost and cost > 0 then label = label .. " · " .. (Text(Read(GetMoneyString, cost, true)) or (cost .. " copper")) end
    local link = { query = "npc:" .. id }
    if Spots(rows, provider, label, Read(provider and provider.npc, id, "spawns"), link) > 0 then return end
    for _, place in ipairs(packed[2] or empty) do
        Add(rows, label, link, { mapID = place[1], x = place[2] / 1000, y = place[3] / 1000, name = name })
    end
    if not packed[2] or #packed[2] == 0 then Add(rows, label, link) end
end

local function RecipeDetails(row)
    local r, indexed = Codex.Catalog("recipes")[row.id], Recipes()[row.id]
    if not r then return end
    local lines, provider = {}, Codex.Providers()
    local skill = indexed.skill
    local meta = { skill, "Spell #" .. row.id }
    if r[3] > 0 then meta[#meta + 1] = "Skill " .. r[3] end
    local know = Codex.RecipeKnowledge and Codex:RecipeKnowledge(row.id)
    if know == nil then Add(lines, "Open this profession in WoW to check learned status.")
    else meta[#meta + 1] = know and "Learned" or "Unlearned" end
    if r[4] > 0 then Item(lines, provider, r[4], "Creates · ") end
    local focus = Codex.Catalog("focused")[r[9]]
    if focus then Add(lines, "Requires · " .. focus) end
    local skillups = r[8]
    if skillups[1] > 0 then
        Add(lines, ("Yellow %d  ·  Green %d  ·  Grey %d"):format(skillups[1], skillups[2], skillups[3]))
    end
    if #r[5] > 0 then
        Header(lines, "Reagents")
        for _, pair in ipairs(r[5]) do Item(lines, provider, pair[1], pair[2] .. " × ") end
    end
    Header(lines, "Where to learn")
    for _, id in ipairs(r[7]) do Item(lines, provider, id, "Recipe item · ") end
    if #r[6] > 0 then
        local costs = Codex.Catalog("trainingCosts")[row.id] or empty
        if #r[7] > 0 then Header(lines, "Trainers") end
        for _, id in ipairs(r[6]) do Trainer(lines, provider, id, costs[id]) end
    elseif #r[7] == 0 then Add(lines, "Learning source unavailable in the reference data.") end
    return table.concat(meta, "  ·  "), lines, DataSource()
end

local function EntityDetails(row)
    local provider = Codex.Providers()
    local kind, id = row.type or "npc", row.id or row.npcID
    local ref = provider and provider[kind]
    local lines, meta = {}, { (kind == "npc" and "NPC #" or "Object #") .. id }
    local title = Text(Read(ref, id, "subName"))
    local low, high = Number(Read(ref, id, "minLevel")), Number(Read(ref, id, "maxLevel"))
    local rank = ranks[Number(Read(ref, id, "rank"))]
    if title then meta[#meta + 1] = title end
    if low and low > 0 then meta[#meta + 1] = high and high > low and ("Level %d–%d"):format(low, high) or ("Level " .. low) end
    if rank then meta[#meta + 1] = rank end
    local spawns = Read(ref, id, "spawns")
    Header(lines, "Locations")
    if Spots(lines, provider, row.name, spawns) == 0 then
        local fallback = row.hint or row
        if Codex.Located(fallback) then Add(lines, Codex.Place(fallback), nil, fallback)
        else Add(lines, "No mapped location in the catalog.") end
    end
    for _, section in ipairs({ { "questStarts", "Starts quests" }, { "questEnds", "Turns in quests" } }) do
        local quests = Read(ref, id, section[1]) or empty
        if #quests > 0 then Header(lines, section[2]) end
        for _, questID in ipairs(quests) do
            local name = Text(Read(provider and provider.quest, questID, "name")) or ("Quest #" .. questID)
            Add(lines, name, { query = "quest:" .. questID })
        end
    end
    local linked = {}
    for recipeID, recipe in pairs(Codex.Catalog("recipes")) do
        for _, trainerID in ipairs(recipe[6]) do
            if trainerID == id and kind == "npc" then linked[#linked + 1] = { recipeID, recipe[1] }; break end
        end
    end
    if #linked > 0 then
        Header(lines, "Recorded recipes taught")
        table.sort(linked, function(a, b) return a[2] < b[2] end)
        for _, recipe in ipairs(linked) do Add(lines, recipe[2], { query = "recipe:" .. recipe[1] }) end
    end
    if kind == "npc" and ns.Explorer and ns.Explorer.loaded then
        Add(lines, "Search this creature's drops and stock", { query = "item:" .. row.name })
    end
    return table.concat(meta, "  ·  "), lines, provider and provider.source .. " · MiniQoL" or "MiniQoL"
end

local function ItemDetails(row)
    local provider, id = Codex.Providers(), row.itemID
    local meta, lines = { "Item #" .. id }, {}
    local name, link, rarity, level, required, category, subtype = Read(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
    if Number(level) and level > 0 then meta[#meta + 1] = "Item level " .. level end
    if Number(required) and required > 1 then meta[#meta + 1] = "Requires level " .. required end
    if Text(subtype) or Text(category) then meta[#meta + 1] = Text(subtype) or Text(category) end
    Add(lines, Text(name) or row.name, { itemID = id, link = Text(link) })
    local explore = ns.Explorer
    local original = row.entry and row or row.hint
    if explore and explore.loaded and explore.Search and not (original and original.entry) then
        original = explore:Search("item:" .. id, "item", 1)[1]
    end
    local shown = {}
    if original and original.entry and explore and explore.SearchSources then
        local sources = explore:SearchSources(original)
        if #sources > 0 then Header(lines, "World Search sources") end
        for i = 1, math.min(#sources, 24) do
            local source = sources[i]
            local location = Codex.Located(source) and source or nil
            local npcID = source.npcID or (source.source and source.source[8])
            local sourceKind = source.source and source.source[1]
            local target = Number(npcID) and (sourceKind == "vendor" or sourceKind == "drop" or sourceKind == "rare" or sourceKind == "dungeon")
                and { query = "npc:" .. npcID } or nil
            if source.detail ~= source.name then
                Add(lines, source.name .. (source.detail and (" · " .. source.detail) or ""), target, location)
            else Add(lines, source.name, target, location) end
            if target then shown[target.query] = true end
        end
        if #sources > 24 then Add(lines, ("%d more sources in World Search"):format(#sources - 24)) end
    end
    if provider then
        local kinds = { { "vendors", "npc", "Vendors" }, { "npcDrops", "npc", "Creature drops" },
            { "objectDrops", "object", "World objects" }, { "itemDrops", "item", "Containers" },
            { "questRewards", "quest", "Quest rewards" } }
        for _, source in ipairs(kinds) do
            local listed = {}
            for _, sourceID in ipairs(Read(provider.item, id, source[1]) or empty) do
                local query = source[2] .. ":" .. sourceID
                if not shown[query] then listed[#listed + 1] = { sourceID, query }; shown[query] = true end
            end
            if #listed > 0 then Header(lines, source[3] .. " · " .. provider.source) end
            for i = 1, math.min(#listed, 18) do
                local sourceID, query = unpack(listed[i])
                local name = Text(Read(provider[source[2]], sourceID, "name")) or (source[2] .. " #" .. sourceID)
                Add(lines, name, { query = query, itemID = source[2] == "item" and sourceID or nil })
            end
            if #listed > 18 then Add(lines, ("%d more entries recorded"):format(#listed - 18)) end
        end
    end
    local known = Recipes()
    local recipes = craftRelations[id] or empty
    if #recipes > 0 then
        Header(lines, "Professions")
        table.sort(recipes, function(a, b) return known[a[1]].name < known[b[1]].name end)
        for i = 1, math.min(#recipes, 18) do
            local relation = recipes[i]
            Add(lines, relation[2] .. " · " .. known[relation[1]].name, { query = "recipe:" .. relation[1] })
        end
        if #recipes > 18 then Add(lines, ("%d more. Search this item in Recipes."):format(#recipes - 18)) end
    end
    if Codex.InventoryDetails then Codex:InventoryDetails(id, lines) end
    return table.concat(meta, "  ·  "), lines, "WoW · World Search · QuestieDB · ForeverDB"
end

local function SpellDetails(row)
    local id, lines = row.id, {}
    local spell = C_Spell or empty
    local info = Read(spell.GetSpellInfo, id)
    local description = Text(Read(spell.GetSpellDescription, id))
    if description then Add(lines, description) end
    if info then
        local cast, range = Number(info.castTime), Number(info.maxRange)
        if cast then Add(lines, cast == 0 and "Instant" or ("Cast time · %.1f sec"):format(cast / 1000)) end
        if range and range > 0 then Add(lines, ("Range · %g yd"):format(range)) end
    end
    if Read(C_SpellBook and C_SpellBook.IsSpellKnown, id) == true then Add(lines, "In your spellbook") end
    Add(lines, row.name, { spellID = id })
    if Codex.Catalog("recipes")[id] then Add(lines, "Crafting recipe", { query = "recipe:" .. id }) end
    return "Spell #" .. id, lines, info and "WoW · ForeverDB" or DataSource()
end

local function TalentDetails(row)
    local data = Codex.Catalog("talents")[row.id]
    if not data then return end
    local lines = {}
    if data[6] then Add(lines, data[6]) end
    Header(lines, "Ranks")
    for i, id in ipairs(data[5]) do
        Add(lines, ("Rank %d · %s"):format(i, LiveSpellName(id) or Codex.Catalog("spells")[id] or row.name),
            { spellID = id, query = "spell:" .. id })
    end
    return ("%s  ·  %s  ·  Tier %d"):format(data[2], data[3], data[4]), lines, DataSource()
end

local function MapDetails(row)
    local group = row.type == "area" and "areas" or "maps"
    local data = Codex.Catalog(group)[row.id]
    if not data then return end
    local mapID = row.type == "area" and data[2] or row.id
    local parent = data[2] and Codex.MapName(data[2])
    local lines = {}
    Add(lines, Codex.MapName(mapID) or data[1], { mapID = mapID })
    if row.type == "area" and data[3] and data[4] then
        Add(lines, row.name, nil, { mapID = mapID, x = data[3] / 1000, y = data[4] / 1000, name = row.name })
    end
    if row.type == "map" then
        local children = {}
        for id, area in pairs(Codex.Catalog("areas")) do
            if area[2] == row.id then children[#children + 1] = { id, area[1] } end
        end
        table.sort(children, function(a, b) return a[2] < b[2] end)
        if #children > 0 then Header(lines, "Subzones") end
        for _, area in ipairs(children) do Add(lines, area[2], { query = "place:" .. area[1] }) end
    end
    return parent and (row.detail .. "  ·  " .. parent) or row.detail, lines, DataSource()
end

function Codex:LibraryDetails(row)
    local kind = row.type
    if kind == "recipe" then return RecipeDetails(row) end
    if kind == "object" or (kind == "npc" or row.npcID) and not row.itemID then return EntityDetails(row) end
    if kind == "item" or row.itemID then return ItemDetails(row) end
    if kind == "spell" then return SpellDetails(row) end
    if kind == "talent" then return TalentDetails(row) end
    if kind == "area" or kind == "map" then return MapDetails(row) end
end
