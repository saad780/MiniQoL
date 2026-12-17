local _, ns = ...
if not ns.Explorer.loaded then return end
local E = ns.Explorer

E.searchKinds = {
    { "all", "All" }, { "npc", "NPCs" }, { "creature", "Creatures" }, { "quest", "Quests" },
    { "item", "Items" }, { "vendor", "Vendors" }, { "node", "Gathering" }, { "place", "Places" },
}

local ranks = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }
local flightTitles = { ["Wind Rider Master"] = true, ["Gryphon Master"] = true, ["Hippogryph Master"] = true,
    ["Bat Handler"] = true, ["Flight Master"] = true }
local function Normalize(text)
    text = text:lower()
    if text:find("%p") or text:find("’", 1, true) then
        text = text:gsub("’", ""):gsub("'", ""):gsub("[%p%s]+", " ")
    end
    return text
end

local aliases = {
    bags="bag", containers="container", sacks="sack", pouches="pouch", satchels="satchel", backpacks="backpack",
    merchants="vendor", merchant="vendor", vendors="vendor", buy="vendor", seller="vendor", sellers="vendor",
    shops="vendor", shop="vendor", mounts="mount", potions="potion", recipes="recipe", reagents="reagent",
    arrows="arrow", bullets="bullet", herbs="herb", ores="ore", trainers="trainer", drops="drop", loot="drop",
    repairs="repair", inns="inn", banks="bank", quests="quest", smithing="blacksmithing",
    bandages="bandage", flasks="flask", elixirs="elixir", quivers="quiver", weapons="weapon", materials="material",
    swords="sword", axes="axe", maces="mace", bows="bow", crossbows="crossbow", staves="staff", staffs="staff",
    daggers="dagger", polearms="polearm", guns="gun", wands="wand", shields="shield", rings="ring",
    necks="neck", trinkets="trinket", cloaks="cloak", belts="belt", helms="helm", hats="hat", armour="armor",
    pants="legs", boots="boot", gloves="glove", shoulders="shoulder", bracers="bracer", robes="robe",
    drinks="drink", foods="food", poisons="poison", scrolls="scroll", pets="pet", keys="key", tools="tool",
    patterns="pattern", plans="plan", schematics="schematic", bars="bar", gems="gem", dyes="dye",
    craft="crafted", crafting="crafted", gather="gathering",
}
-- These words describe the item itself. "Rare bow" must not match a
-- common bow merely because its source is a rare creature.
local categories = {}
for word in ([[consumable potion elixir flask scroll bandage food water drink poison reagent material bag
    quiver ammo ammunition arrow bullet weapon axe mace sword staff dagger bow gun crossbow polearm wand fist
    armor leather mail plate cloth shield shoulder cloak helm boot bracer glove legs belt ring trinket neck
    shirt robe tabard relic pet mount recipe herb ore bar key chest tool 1h 2h]]):gmatch("%S+") do categories[word] = true end
local qualitiesByName = {poor=true,common=true,uncommon=true,rare=true,epic=true,legendary=true}
local function Parse(text)
    local id = text:match("|Hitem:(%d+)") or text:match("^%s*item:(%d+)")
    local query = Normalize(id or text):match("^%s*(.-)%s*$"):gsub("^where can i ", ""):gsub("^where to ", "")
    query = query:gsub("^where do i ", ""):gsub("^find ", ""):gsub("^get ", ""):gsub("^how to get ", "")
    query = query:gsub("^buy an? ", "buy "):gsub(" near me$", "")
    query = query:gsub("(%d+)%s*slots?%f[%A]", "capacity%1s")
    query = query:gsub("level%s*(%d+)", "req%1lvl"):gsub("lvl%s*(%d+)", "req%1lvl")
    query = query:gsub("one hande?d?", "1h"):gsub("two hande?d?", "2h"):gsub("([12])%s*hande?d?", "%1h")
    local bagQuery = query:find("%f[%a]bags?%f[%A]")
    local words, has = {}, { literal = Normalize(id or text):match("^%s*(.-)%s*$") }
    for raw in query:gmatch("%S+") do
        local word = aliases[raw] or raw
        if bagQuery and raw:match("^%d%d?$") then word = "capacity" .. raw .. "s" end
        if not has[word] and not (word == "in" and #words > 0) then
            words[#words+1], has[word] = word, true
            if word:match("^capacity%d+s$") then has.capacity = true end
            if categories[word] then has.category = true end
        end
    end
    return query, words, has
end

local function Match(name, words, query, ...)
    local lower = Normalize(name)
    if lower == query then return 0 end
    if lower:sub(1, #query) == query then return 1 end
    if lower:find(query, 1, true) then return 2 end
    local text = Normalize(table.concat({ lower, ... }, " "))
    for _, word in ipairs(words) do
        if not text:find(word, 1, true) then return end
    end
    return 3
end

-- Only the static data packs are indexed. Player position, faction-specific
-- travel and Wayfinder's recorded NPCs are read at query time.
local indexedPacks = { npc = "npcs", quest = "npcs", creature = "creatures", node = "nodes" }
local function Pack(name)
    return E:Data(name) or E:Data("world_" .. name)
end
local indexes = {}
local function CreatureDetail(row)
    local detail = ranks[row[5]] or "Creature"
    if row[4] > 0 then
        if row[3] > 0 and row[3] ~= row[4] then return ("%s · Level %d–%d"):format(detail, row[3], row[4]) end
        return ("%s · Level %d"):format(detail, row[4])
    end
    return detail
end

local function NpcDetail(row)
    local title = row[6] or row[2]:gsub("_", " "):gsub("^%l", string.upper)
    if row[10] == "Event vendor" then title = "Event vendor · " .. title end
    if type(row[9]) == "table" and type(row[9][1]) == "number" then
        return title .. " · Bags " .. table.concat(row[9], "/") .. " slots"
    end
    return title
end

local nodeTypes = { herb = "Herb", ore = "Ore", fish = "Fishing pool" }

local function QuestDetail(quest, giver)
    return ("Quest from %s (level %d)"):format(giver[5], quest[4])
end

local function SearchIndex(kind, faction)
    if kind ~= "npc" and kind ~= "quest" then faction = nil end
    local data = Pack(indexedPacks[kind])
    if not data then return end
    local index = indexes[kind]
    if index and index.data == data and index.faction == faction then return index end
    index = { data = data, faction = faction }
    local function group(mapID)
        local bucket = { mapID = mapID, rows = {}, texts = {}, extra = {} }
        index[#index + 1] = bucket
        local zone = E.MapName(mapID) or ""
        return function(row, name, detail, id, extra)
            local i = #bucket.rows + 1
            bucket.rows[i], bucket.extra[i] = row, extra
            bucket.texts[i] = Normalize(name .. " " .. detail .. " " .. zone .. " " .. (id or ""))
        end
    end
    for mapID, rows in pairs(data.maps) do
        local add = group(mapID)
        for _, row in ipairs(rows) do
            if kind == "creature" then
                add(row, row[2], CreatureDetail(row), row[1])
            elseif kind == "node" then
                add(row, row[1], nodeTypes[row[2]] or "Gathering", row[4])
            elseif E.OwnFaction(row[7], faction) then
                if kind == "npc" then
                    local detail = NpcDetail(row) .. " " .. row[2]:gsub("_", " ")
                    if type(row[9]) == "table" and type(row[9][1]) == "number" then
                        detail = detail .. " bag vendor"
                        for _, size in ipairs(row[9]) do detail = detail .. " capacity" .. size .. "s" end
                    end
                    add(row, row[5], detail .. (flightTitles[row[6]] and " flight master" or ""), row[1])
                else
                    for _, quest in ipairs(row[8] or {}) do
                        if E.OwnFaction(quest[5], faction) then
                            add(quest, quest[2], QuestDetail(quest, row), quest[1], row)
                        end
                    end
                end
            end
        end
    end
    indexes[kind] = index
    return index
end

local function ContainsWords(text, words)
    for i = 1, #words do
        if not text:find(words[i], 1, true) then return false end
    end
    return true
end

local function NameRank(name, query)
    name = Normalize(name)
    local first, last = name:find(query, 1, true)
    if first == 1 then return last == #name and 0 or 1 end
    return first and 2 or 3
end

local function Better(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.capacity ~= b.capacity then return (a.capacity or 999) < (b.capacity or 999) end
    if a.tier ~= b.tier then return a.tier < b.tier end
    if (a.fit or 0) ~= (b.fit or 0) then return (a.fit or 0) > (b.fit or 0) end
    if a.distance ~= b.distance then return a.distance < b.distance end
    if (a.rate or 0) ~= (b.rate or 0) then return (a.rate or 0) > (b.rate or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end

local function BestPoint(player, mapID, points)
    local x, y, tier, distance
    for i = 1, #points - 1, 2 do
        local t, d = E.Distance(player, mapID, points[i], points[i + 1])
        if not tier or t < tier or (t == tier and d < distance) then
            x, y, tier, distance = points[i], points[i + 1], t, d
        end
    end
    return x, y
end

local function MapPoint(row)
    local board = type(row[10]) == "table" and row[10]
    local mapID, x, y = row[5], board and board.wx or row[3], board and board.wy or row[4]
    local rect = Wayfinder.GetMapRect(mapID)
    if rect and rect.cont == row[2] then
        x, y = Wayfinder.WorldToMapRect(rect, x, y)
        return mapID, x, y
    end
end

-- One result per item. The first line is the best matching source, while
-- the Sources button retains all the other locations for this faction.
local classes = { [0]="consumable", [1]="bag container", [2]="weapon", [4]="armor", [5]="reagent",
    [6]="ammo ammunition", [7]="trade goods material", [9]="recipe", [11]="quiver ammo ammunition",
    [12]="quest item", [13]="key", [15]="miscellaneous", [18]="token" }
local subclasses = {
    [0] = { [1]="potion", [2]="elixir", [3]="flask", [4]="scroll", [6]="enhancement", [7]="bandage first aid" },
    [1] = { [0]="standard general storage", [1]="soul", [2]="herb herbalism", [3]="enchanting",
        [6]="mining", [7]="skinning", [11]="reagent" },
    [2] = { [0]="1h axe", [1]="2h axe", [2]="bow ranged", [3]="gun rifle ranged", [4]="1h mace",
        [5]="2h mace", [6]="2h polearm", [7]="1h sword", [8]="2h sword", [9]="warglaive", [10]="2h staff",
        [13]="1h fist", [15]="1h dagger", [16]="thrown", [18]="crossbow ranged", [19]="wand ranged",
        [20]="fishing pole tool" },
    [4] = { [1]="cloth", [2]="leather", [3]="mail", [4]="plate", [6]="shield off hand",
        [7]="libram relic", [8]="idol relic", [9]="totem relic" },
    [6] = { [2]="arrow", [3]="bullet shot" },
    [7] = { [1]="engineering parts", [2]="explosive", [5]="cloth", [6]="leather hide", [7]="metal stone",
        [8]="cooking", [9]="herb herbalism", [10]="elemental", [12]="enchanting" },
    [9] = { [0]="book", [1]="leatherworking", [2]="tailoring", [3]="engineering", [4]="blacksmithing",
        [5]="cooking", [6]="alchemy", [7]="first aid", [8]="enchanting", [9]="fishing" },
    [11] = { [2]="arrow", [3]="bullet pouch" },
    [15] = { [1]="reagent", [2]="pet companion", [3]="holiday", [5]="mount" },
}
local slots = { "head helm hat", "neck necklace", "shoulder", "shirt", "chest", "waist belt", "legs pants",
    "feet boot", "wrist bracer", "hands glove", "finger ring", "trinket", "main hand off hand", "shield",
    "ranged", "back cloak cape", "two hand", "bag", "tabard", "chest robe", "main hand", "off hand",
    "off hand held", "ammo", "thrown", "ranged", "quiver", "relic" }
local qualities = { [0]="poor gray grey", "common white", "uncommon green", "rare blue", "epic purple",
    "legendary", "artifact", "heirloom" }

local function ItemIndex()
    local world = E:Data("world_items")
    -- The public search catalog covers gear too. Keep the separate upgrade
    -- scan lazy unless a private gear pack contributes more locations.
    local gear = (not world or E.privateGear) and E:Data("gear") or nil
    local index = indexes.item
    if index and index.gear == gear and index.world == world then return index end
    index = {gear=gear, world=world, sellers={}, texts={}, byID={}}
    local function add(id, item, extra)
        local row = extra or item
        local class, sub = extra and extra[2], extra and extra[3]
        local size = (class == 1 or class == 11) and extra[6] or nil
        local tags = classes[class] or ""
        if subclasses[class] then tags = tags .. " " .. (subclasses[class][sub] or "") end
        if size then tags = tags .. " slot capacity" .. size .. "s" end
        if extra then
            tags = table.concat({tags, slots[extra[10]] or "", qualities[extra[9]] or "", extra[12] or "",
                extra[11] and ("req" .. extra[11] .. "lvl") or ""}, " ")
        end
        local name = Normalize(row[1])
        if class == 2 and sub == 14 and (name:find("pick") or name:find("knife") or name:find("hammer")) then
            tags = tags .. " tool"
        end
        if class == 7 and sub == 7 and name:find(" ore$") then tags = tags .. " ore" end
        if class == 7 and sub == 7 and name:find(" bar$") then tags = tags .. " bar" end
        if class == 0 and name:find("poison", 1, true) then tags = tags .. " poison" end
        local entry = {id=id, name=row[1], literal=name:match("^%s*(.-)%s*$"),
            text=name .. " " .. id .. " " .. tags, tags=" " .. tags .. " ",
            size=size, standard=class == 1 and sub == 0, price=extra and extra[7], icon=extra and extra[8],
            class=class, quantity=extra and extra[13], more=extra and extra[14], level=extra and extra[11],
            sources=row[4], rates=row[5]}
        if extra and item then
            -- The search pack includes uncapped vendor lists. Keep private
            -- pack locations too, without repeating the same shop.
            local sources, rates, vendors = {}, {}, {}
            for _, pack in ipairs({extra, item}) do
                for i, src in ipairs(pack[4]) do
                    local shop = src[1] == "vendor" and (src[8] or src[5])
                    if not shop or not vendors[shop] then
                        sources[#sources+1] = src
                        if pack[5] then rates[#sources] = pack[5][i] end
                    end
                    if shop and pack == extra then vendors[shop] = true end
                end
            end
            entry.sources, entry.rates = sources, rates
        end
        index[#index+1] = entry
        index.byID[id] = entry
        for _, src in ipairs(entry.sources) do
            if src[1] == "vendor" and src[8] and src[2] then
                local locations = index.sellers[src[8]] or {}
                index.sellers[src[8]] = locations
                local stock = locations[src[2]] or {}
                locations[src[2]], stock[id] = stock, entry
            end
        end
    end
    local items, extras = gear and gear.items or {}, world and world.items or {}
    for id, item in pairs(items) do add(id, item, extras[id]) end
    for id, extra in pairs(extras) do if not items[id] then add(id, nil, extra) end end
    indexes.item = index
    return index
end

local sourceGroups = {vendor="vendor", quest="quest", crafted="craft", disenchant="craft",
    mining="gather", herbalism="gather", fishing="gather", skin="gather", chest="chest", container="chest"}
local function SourceGroup(src)
    return sourceGroups[src[1]] or "loot"
end
local sourceOrder = {vendor=1, gather=1.25, quest=2, craft=3, loot=4, chest=5}
local function SourceOrder(src)
    if src[1] == "vendor" then
        if src[9] == "Event vendor" then return 1.75 end
        if src[9] == "Limited stock" then return 1.5 end
    end
    return sourceOrder[SourceGroup(src)]
end
local sourceTypes = {vendor="Vendor", quest="Quest reward", crafted="Crafted", chest="Chest",
    rare="Rare drop", dungeon="Dungeon drop", drop="Creature drop", mining="Mining", herbalism="Herbalism",
    skin="Skinning", fishing="Fishing", container="Open container", disenchant="Disenchanting"}
local function SourceText(index, source)
    local text = index.texts[source]
    if not text then
        local group = SourceGroup(source)
        text = Normalize(table.concat({source[1], E.SourceLabel(source), E.MapName(source[2]) or "",
            sourceTypes[source[1]] or "", group == "gather" and "gathering" or "", source[8] or "",
            type(source[9]) == "string" and source[9] or ""}, " "))
        text = " " .. text .. " "
        index.texts[source] = text
    end
    return text
end

-- Reject impossible combinations once per query, rather than unpacking
-- every world drop when searching for e.g. "linen cloth".
local function CanMatchDrops(index, has, missing)
    has.dropMatches = has.dropMatches or {}
    local key = table.concat(missing)
    if has.dropMatches[key] == nil then
        has.dropMatches[key] = false
        for _, src in ipairs(index.world.lootSources) do
            if ContainsWords(SourceText(index, src), missing) then
                has.dropMatches[key] = true
                break
            end
        end
    end
    return has.dropMatches[key]
end

-- An overflow record is a pair of two-byte indexes into shared source and
-- chance tables. The generator keeps the best drop per zone in the main list.
local function MoreDrops(index, entry, emit)
    local more, world = entry.more, index.world
    for offset = 1, #more, 4 do
        local a, b, c, d = more:byte(offset, offset+3)
        local source = world.lootSources[(a-35)*91 + b-34]
        local rate = world.lootRates[(c-35)*91 + d-34]
        emit(source, rate > 0 and rate or nil, #entry.sources + (offset+3)/4)
    end
end

local nodeIndex
local function NodeLocation(player, src)
    local nodes = E:Data("world_nodes")
    if nodes then
        if not nodeIndex then
            nodeIndex = {}
            for id, rows in pairs(nodes.maps) do
                nodeIndex[id] = {}
                for _, node in ipairs(rows) do nodeIndex[id][node[4]] = node[3] end
            end
        end
        local points = nodeIndex[src[2]] and nodeIndex[src[2]][src[8]]
        if points then return BestPoint(player, src[2], points) end
    end
    return src[3], src[4]
end

local function ItemRow(entry, src, rate, i, player, rank)
    local x, y = src[3], src[4]
    if SourceGroup(src) == "gather" and src[1] ~= "skin" then x, y = NodeLocation(player, src) end
    local tier, distance = E.Distance(player, src[2], x, y)
    local related = src[1] == "container" and src[8] or (src[1] == "quest" and type(src[9]) == "string" and src[10])
    return { name=entry.name, itemID=entry.id, icon=entry.icon, size=entry.size, basePrice=entry.price,
        relatedID=related and indexes.item.byID[related] and related or nil,
        quantity=entry.quantity, level=entry.level, group=SourceGroup(src),
        note=src[1] == "vendor" and type(src[9]) == "string" and src[9] or nil,
        specialCost=src[1] == "vendor" and src[10] == true,
        detail=E.SourceLabel(src), mapID=src[2], x=x, y=y, tier=tier, distance=distance,
        source=src, rate=rate, rank=rank, key="item:" .. entry.id .. ":" .. i }
end

local function BetterSource(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.tier ~= b.tier then return a.tier < b.tier end
    -- A known high drop rate beats a slightly closer, speculative farm.
    if (a.rate or 0) ~= (b.rate or 0) then return (a.rate or 0) > (b.rate or 0) end
    return Better(a,b)
end

-- Every non-item term must match the SAME source. Never point to the
-- nearest seller in Mulgore for a search that specified Orgrimmar.
local function BestItem(index, entry, player, faction, query, words, has, stock, allowSourceOnly, sellerMatch)
    local exact = not stock and not has.vendorsOnly and (entry.literal == has.literal or tonumber(query) == entry.id)
    if exact then words, has, sellerMatch = {}, {}, nil end
    local matched = exact or stock or allowSourceOnly
    if not matched then
        for _, word in ipairs(words) do
            if entry.text:find(word, 1, true) then matched = true; break end
        end
        if not matched then return end
    end
    local missing, category = nil, has.category
    for _, word in ipairs(words) do
        local property = categories[word] or word:match("^req%d+lvl$") or (has.category and qualitiesByName[word])
        if property and not entry.tags:find(" " .. word .. " ", 1, true) then
            if not entry.text:find(word, 1, true) then return end
            category = false
        end
        if not entry.text:find(word, 1, true) then
            missing = missing or {}
            missing[#missing+1] = " " .. word .. " "
        end
    end
    if not entry.sources[1] then
        -- There are also legacy, starting and unverified items in the client.
        -- Make these discoverable by name or ID without inventing a waypoint.
        if stock or has.vendor or missing or has.drop or has.crafted then return end
        local rank = exact and 0 or NameRank(entry.name, query)
        if rank > 0 and (entry.text:find("deprecated", 1, true) or entry.text:find("monster ", 1, true)
            or entry.text:find(" test ", 1, true)) then return end
        return {name=entry.name, itemID=entry.id, icon=entry.icon, size=entry.size, level=entry.level,
            detail="No known source", rank=rank == 0 and 0.05 or 5, tier=3, distance=math.huge, key="item:" .. entry.id}
    end
    local best, bestRate, bestIndex, bestOrder, bestTier, bestDistance
    local count = 0
    local function consider(src, rate, i)
        if has.vendor and src[1] ~= "vendor" then return end
        if stock and (src[1] ~= "vendor" or src[8] ~= stock.npcID or src[2] ~= stock.mapID) then return end
        local order = SourceOrder(src)
        if best and order > bestOrder and not sellerMatch then return end
        if missing and not ContainsWords(SourceText(index, src), missing) then return end
        if sellerMatch then sellerMatch(entry, src) end
        if has.vendorsOnly then return end
        -- Keep just the winning source while scanning broad item categories.
        -- Thousands of temporary result tables would stall the search field.
        local tier, distance = E.Distance(player, src[2], src[3], src[4])
        if not best or order < bestOrder or (order == bestOrder and (tier < bestTier
            or (tier == bestTier and ((rate or 0) > (bestRate or 0)
            or (rate == bestRate and distance < bestDistance))))) then
            best, bestRate, bestIndex, bestOrder, bestTier, bestDistance = src, rate, i, order, tier, distance
        end
    end
    for i, src in ipairs(entry.sources) do
        if E.OwnFaction(src[7], faction) then
            count = count + 1
            consider(src, entry.rates and entry.rates[i], i)
        end
    end
    if entry.more then
        count = count + #entry.more/4
        if not stock and not has.vendor and missing and not best and CanMatchDrops(index, has, missing) then
            MoreDrops(index, entry, consider)
        end
    end
    if not best then
        if exact then
            return {name=entry.name, itemID=entry.id, icon=entry.icon, size=entry.size, level=entry.level,
                detail="No known source for your faction", rank=0.05, tier=3, distance=math.huge, key="item:" .. entry.id}
        end
        return
    end
    best = ItemRow(entry, best, bestRate, bestIndex, player, bestOrder)
    best.entry, best.sourceCount, best.key = entry, count, "item:" .. entry.id
    best.rank = stock and 1 or (exact and 0 or NameRank(entry.name, query))
    -- A source qualifier should not bury the exact item under longer names.
    if best.rank == 3 and missing then
        local terms = {}
        for _, word in ipairs(words) do
            if entry.text:find(word, 1, true) then terms[#terms+1] = word end
        end
        if #terms > 0 and Normalize(entry.name) == table.concat(terms, " ") then best.rank = 0 end
    end
    if (has.bag or has.capacity or has.quiver or stock) and entry.size then best.capacity = entry.size end
    if (has.bag or has.capacity) and entry.size and best.rank ~= 0 then
        if entry.standard and best.source[1] == "vendor" and best.note ~= "Event vendor" then best.rank = 0.25
        elseif entry.standard then best.rank = 0.8
        else best.rank = 0.9 end
    elseif category and best.rank ~= 0 then
        local accessory = entry.class == 1 and not has.bag or entry.class == 11 and not has.quiver
        best.rank = (best.group == "vendor" or best.group == "gather") and 0.35 or 0.65
        if (has.cloth or has.leather) and entry.class == 7 then best.rank = 0.2 end
        if has.herb and best.group == "gather" then best.rank = 0.2 end
        if has.reagent and (entry.class == 5 or entry.class == 15) then best.rank = 0.2 end
        if has.bandage and best.group == "craft" then best.rank = 0.2 end
        if accessory then best.rank = 1.5 end
        if best.note == "Event vendor" then best.rank = 0.95 end
        if player.level and entry.level and entry.level > 0 then
            if entry.level > player.level then best.rank = best.rank + 0.4
            else best.fit = entry.level end
        end
    end
    if best.rank > 0 and not category and has.category and best.rank < 2.7 and not best.capacity then
        best.rank = 2.7
    end
    return best
end

function E:SearchSources(result, filter)
    local player, faction, rows = self.PlayerPosition(), UnitFactionGroup("player"), {}
    local groups, entry = {}, result.entry
    local index = ItemIndex()
    local function append(src, rate, i)
        local group = SourceGroup(src)
        groups[group] = true
        if filter and filter ~= group and filter ~= src[1] then return end
        -- Keep the selected shop, zone or creature in view when expanding.
        local row = ItemRow(entry, src, rate, i, player, src == result.source and 0 or SourceOrder(src))
        row.sourceRow = true
        if group == "vendor" then
            local locations = index.sellers[src[8]]
            if locations and locations[src[2]] then row.npcID, row.stock = src[8], true end
        end
        if src[5] then
            row.name = src[5]
            row.detail = sourceTypes[src[1]] or src[1]
        end
        rows[#rows+1] = row
    end
    for i, src in ipairs(entry.sources) do
        if self.OwnFaction(src[7], faction) then append(src, entry.rates and entry.rates[i], i) end
    end
    if entry.more then
        groups.loot = true
        if not filter or filter == "loot" then MoreDrops(index, entry, append) end
    end
    table.sort(rows, BetterSource)
    return rows, #rows, groups
end

function E:SearchStock(result)
    local player, faction, rows = self.PlayerPosition(), UnitFactionGroup("player"), {}
    local index = ItemIndex()
    local locations = index.sellers[result.npcID]
    for _, entry in pairs(locations and locations[result.mapID] or {}) do
        local row = BestItem(index, entry, player, faction, "", {}, {}, result)
        if row then rows[#rows+1] = row end
    end
    table.sort(rows, Better)
    return rows, #rows
end

-- The Items tab doubles as a reverse lookup by source. Build this only
-- when requested. Shared source references also make zone matching cheap.
local function ItemsFrom(index, words, query, faction)
    if not index.reverse then
        index.reverse = {}
        for _, entry in ipairs(index) do
            for _, src in ipairs(entry.sources) do
                local ids = index.reverse[src] or {}
                ids[#ids+1] = entry.id
                index.reverse[src] = ids
            end
        end
    end
    local items, terms = {}, {}
    for i, word in ipairs(words) do terms[i] = " " .. word .. " " end
    for src, ids in pairs(index.reverse) do
        if E.OwnFaction(src[7], faction) and ContainsWords(SourceText(index, src), terms) then
            for _, id in ipairs(ids) do items[id] = true end
        end
    end
    -- A specific creature may occur only in a long tail of world drops.
    -- Search the packed bytes for its ID before decoding any drop records.
    for code, src in ipairs(index.world and index.world.lootSources or {}) do
        if Normalize(src[5]) == query then
            local id = code - 1
            local needle = string.char(35 + math.floor(id/91), 35 + id%91)
            for _, entry in ipairs(index) do
                if entry.more and entry.more:find(needle, 1, true) then items[entry.id] = true end
            end
        end
    end
    return items
end

function E:Search(text, kind, limit)
    local query, words, has = Parse(text)
    if #query < 2 then return {}, 0 end
    if kind == "all" and (text:find("|Hitem:", 1, true) or text:match("^%s*item:%d+")) then kind = "item" end
    local vendorsOnly = kind == "vendor"
    if vendorsOnly then has.vendor, has.vendorsOnly = true, true end
    local bestByKey = {}
    local player = self.PlayerPosition()
    player.level = UnitLevel and UnitLevel("player")
    local faction = UnitFactionGroup("player")
    local network = Wayfinder and Wayfinder.TravelNetwork
    local function wants(category) return kind == "all" or kind == category end
    local function match(name, detail, mapID, id)
        if name then return Match(name, words, query, detail or "", self.MapName(mapID) or "", tostring(id or "")) end
    end
    local function add(key, name, detail, mapID, x, y, rank, npcID, stock)
        if not rank then return end
        local tier, distance = self.Distance(player, mapID, x, y)
        local candidate = { name = name, detail = detail, mapID = mapID, x = x, y = y, rank = rank,
            tier = tier, distance = distance, key = key, npcID = npcID, stock = stock }
        local prior = bestByKey[key]
        if not prior or Better(candidate, prior) then bestByKey[key] = candidate end
    end

    local function visit(category, emit)
        if not wants(category) and not (vendorsOnly and category == "npc") then return end
        local index = SearchIndex(category, faction)
        if not index then return end
        for _, bucket in ipairs(index) do
            for i, text in ipairs(bucket.texts) do
                if ContainsWords(text, words) then emit(bucket.rows[i], bucket.mapID, bucket.extra[i]) end
            end
        end
    end

    visit("npc", function(row, mapID)
        if vendorsOnly and not row[11] and not row[2]:find("vendor", 1, true) then return end
        local rank = tonumber(query) == row[1] and 0 or NameRank(row[5], query)
        if rank == 3 then rank = 2.75 end
        if row[10] == "Event vendor" and rank > 0 then rank = 2.9 end
        if (has.bag or has.capacity) and row[9] and rank ~= 0 then
            local specialist = (row[6] or ""):lower():find("bag", 1, true)
            if row[10] == "Event vendor" then rank = 2.9
            elseif has.vendor and specialist then rank = 0.1
            elseif has.vendor and mapID == player.mapID then rank = 0.15
            elseif specialist or mapID == player.mapID then rank = 0.5
            else rank = has.vendor and 0.6 or 2.5 end
        end
        add("npc:" .. row[1] .. ":" .. mapID, row[5], NpcDetail(row), mapID, row[3], row[4], rank, row[1], row[11] == true)
    end)
    visit("quest", function(row, mapID, giver)
        local rank = tonumber(query) == row[1] and 0 or NameRank(row[2], query)
        add("quest:" .. row[1], row[2], QuestDetail(row, giver), mapID, giver[3], giver[4], rank)
    end)

    if wants("npc") or wants("place") then
        for _, row in ipairs(network and network.taxi or {}) do
            if (row[8] == 3 or row[8] == Wayfinder.playerFaction) and (not row[10] or row[10] == Wayfinder.playerClass) then
                local name, mapID = row[9], row[5]
                add("flight:" .. row[1], name, "Flight master", mapID, row[6], row[7], match(name, "Flight master", mapID))
            end
        end
    end

    if wants("npc") and Wayfinder and Wayfinder.db then
        for _, rec in pairs(Wayfinder.db.pois or {}) do
            if rec.kind == "npc" and rec.n and rec.m and (not rec.f or rec.f == 0 or rec.f == Wayfinder.playerFaction) then
                local tags = { rec.s or "" }
                for category in pairs(rec.cats or {}) do
                    local def = Wayfinder.CategoryByID and Wayfinder.CategoryByID[category]
                    if def then tags[#tags + 1] = def.label end
                end
                local detail = rec.s or tags[2] or "NPC"
                local rank = match(rec.n, table.concat(tags, " "), rec.m, rec.id)
                local rect = rank and Wayfinder.GetMapRect(rec.m)
                if rect and rect.cont == rec.c then
                    local x, y = Wayfinder.WorldToMapRect(rect, rec.x, rec.y)
                    local key = rec.id and ("npc:" .. rec.id .. ":" .. rec.m) or ("recorded:" .. rec.k)
                    add(key, rec.n, detail, rec.m, x, y, rank, rec.id)
                end
            end
        end
    end

    visit("creature", function(row, mapID)
        local x, y = BestPoint(player, mapID, row[6])
        add("npc:" .. row[1] .. ":" .. mapID, row[2], CreatureDetail(row), mapID, x, y, NameRank(row[2], query))
    end)
    visit("node", function(row, mapID)
        local x, y = BestPoint(player, mapID, row[3])
        local detail = nodeTypes[row[2]] or "Gathering"
        add("node:" .. row[1] .. ":" .. mapID, row[1], detail, mapID, x, y, NameRank(row[1], query))
    end)
    if wants("item") or vendorsOnly then
        local index = ItemIndex()
        local wares = kind == "item" and not tonumber(query) and ItemsFrom(index, words, query, faction) or {}
        local function Seller(entry, src)
            if not src[8] or not src[5] then return end
            local rank = src[9] == "Event vendor" and 3 or 2.8
            local name = src[5]
            local key = "npc:" .. src[8] .. ":" .. src[2]
            local old = bestByKey[key]
            if old and old.rank <= rank then return end
            local detail = (src[9] == "Event vendor" and "Event vendor · " or "") .. "Sells " .. entry.name
            add(key, name, detail, src[2], src[3], src[4], rank, src[8], true)
        end
        local showSellers = vendorsOnly or (kind == "all" and has.vendor)
        local candidates = tonumber(query) and {index.byID[tonumber(query)]} or index
        for _, entry in ipairs(candidates) do
            local result = BestItem(index, entry, player, faction, query, words, has, nil, wares[entry.id], showSellers and Seller)
            if result then bestByKey[result.key] = result end
        end
        for _, result in pairs(bestByKey) do
            if result.npcID then
                local locations = index.sellers[result.npcID]
                result.stock = locations and locations[result.mapID] ~= nil
            end
        end
    end

    if wants("place") then
        local data = Pack("dungeons")
        for id, dungeon in pairs(data and data.dungeons or {}) do
            local name, mapID = dungeon.name, dungeon.map
            add("dungeon:" .. id, name, "Dungeon entrance", mapID, dungeon.x, dungeon.y, match(name, "Dungeon", mapID))
        end
        local npcs = Pack("npcs")
        for mapID in pairs(npcs and npcs.maps or {}) do
            local name = self.MapName(mapID)
            add("zone:" .. mapID, name, "Zone", mapID, nil, nil, match(name, "Zone"))
        end
        local function route(kind, from, to)
            local mapID, x, y = MapPoint(from)
            if not mapID then return end
            local name = from[1] .. " to " .. to[1]
            local detail = kind:gsub("^%l", string.upper)
            add(kind .. ":" .. name, name, detail, mapID, x, y, match(name, detail, mapID))
        end
        for _, data in ipairs(network and network.transports or {}) do
            if data.faction == 3 or data.faction == Wayfinder.playerFaction then
                route(data.kind, data.a, data.b)
                route(data.kind, data.b, data.a)
            end
        end
        for _, data in ipairs(network and network.portals or {}) do route("portal", data.a, data.b) end
    end

    local results, total = {}, 0
    for _, result in pairs(bestByKey) do
        total = total + 1
        if not limit then
            results[#results+1] = result
        elseif limit > 0 and (#results < limit or Better(result, results[limit])) then
            local low, high = 1, #results + 1
            while low < high do
                local mid = math.floor((low + high) / 2)
                if Better(result, results[mid]) then high = mid else low = mid + 1 end
            end
            table.insert(results, low, result)
            results[limit + 1] = nil
        end
    end
    if not limit then table.sort(results, Better) end
    return results, total
end
