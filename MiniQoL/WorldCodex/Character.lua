local _, ns = ...
local Codex = ns.WorldCodex
local Read, Text, Number, Normalize = Codex.Read, Codex.Text, Codex.Number, Codex.Normalize
local empty = {}
local caches = {}

local function Character()
    return ns.Characters and ns.Characters.Current and ns.Characters:Current()
end

local function OwnProfession(api)
    return not (Read(api.IsTradeSkillLinked) or Read(api.IsTradeSkillGuild) or Read(api.IsNPCCrafting))
end

function Codex:SaveRecipeKnowledge()
    local owner, api = Character(), C_TradeSkillUI
    if not owner or not api or not OwnProfession(api) then return end
    local ids = Read(api.GetAllRecipeIDs)
    if type(ids) ~= "table" or #ids == 0 then return end
    local existing, changed = owner.codexRecipes or {}, false
    local accepted = self.Catalog("recipes")
    for _, id in ipairs(ids) do
        if accepted[id] then
            local info = Read(api.GetRecipeInfo, id)
            local learned = info and info.learned
            if type(learned) == "boolean" and (not issecretvalue or not issecretvalue(learned)) and existing[id] ~= learned then
                existing[id], changed = learned, true
            end
        end
    end
    if changed then
        owner.codexRecipes = existing
        self:IndexChanged("details")
    end
end

function Codex:RecipeKnowledge(id)
    local owner, api = Character(), C_TradeSkillUI
    if api and OwnProfession(api) then
        local skill = Read(api.GetBaseProfessionInfo)
        local row = self.Catalog("recipes")[id]
        if skill and row and Number(skill.professionID) == row[2] then
            local info = Read(api.GetRecipeInfo, id)
            if info and type(info.learned) == "boolean" and (not issecretvalue or not issecretvalue(info.learned)) then
                return info.learned
            end
        end
    end
    if owner and owner.codexRecipes then return owner.codexRecipes[id] end
end

local function Owners()
    return ns.Characters and ns.Characters.records or empty
end

local function Inventory(id)
    local owners = {}
    for _, owner in pairs(Owners()) do
        if type(owner) == "table" and Text(owner.name) then
            local bags, bank = 0, Number(owner.bank and owner.bank[id]) or 0
            for _, bag in pairs(owner.bags or empty) do bags = bags + (Number(bag[id]) or 0) end
            if bags > 0 or bank > 0 then
                owners[#owners + 1] = { name = owner.name, bags = bags, bank = bank, seen = owner.bankSeen }
            end
        end
    end
    table.sort(owners, function(a, b) return a.name < b.name end)
    return owners
end

local function Seen(value)
    local stamp = Number(value)
    if stamp and stamp > 0 then return Text(Read(date, "%Y-%m-%d", stamp)) end
end

function Codex:InventoryDetails(id, rows)
    local holders = Inventory(id)
    if #holders == 0 then return end
    rows[#rows + 1] = { heading = true, text = "Your bags and banks" }
    for _, owner in ipairs(holders) do
        local counts = {}
        if owner.bags > 0 then counts[#counts + 1] = owner.bags .. " in bags" end
        if owner.bank > 0 then
            local seen = Seen(owner.seen)
            counts[#counts + 1] = owner.bank .. " in bank" .. (seen and (" (as of " .. seen .. ")") or "")
        end
        rows[#rows + 1] = { text = owner.name .. " · " .. table.concat(counts, ", ") }
    end
end

local function InventoryRows()
    local itemOwners, rows = {}, {}
    for _, owner in pairs(Owners()) do
        if type(owner) == "table" and Text(owner.name) then
            local function merge(items)
                for item, count in pairs(items or empty) do
                    if Number(item) and Number(count) and count > 0 then
                        local row = itemOwners[item] or { count = 0, owners = {} }
                        row.count = row.count + count
                        row.owners[owner.name] = true
                        itemOwners[item] = row
                    end
                end
            end
            for _, bag in pairs(owner.bags or empty) do merge(bag) end
            merge(owner.bank)
        end
    end
    local provider = Codex.Providers()
    for id, record in pairs(itemOwners) do
        local names = {}
        for name in pairs(record.owners) do names[#names + 1] = name end
        rows[#rows + 1] = { key = "inventory:" .. id, type = "inventory", id = id, itemID = id,
            name = Codex.ItemName(provider, id), detail = ("Inventory · %d recorded"):format(record.count),
            context = table.concat(names, " ") .. " bags bank inventory" }
    end
    return rows
end

local function Spells()
    local rows, seen = {}, {}
    local api = C_SpellBook or empty
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local count = Number(Read(api.GetNumSpellBookSkillLines)) or 0
    if not bank then return rows end
    for line = 1, count do
        local data = Read(api.GetSpellBookSkillLineInfo, line)
        local offset, length = data and Number(data.itemIndexOffset), data and Number(data.numSpellBookItems)
        if offset and length then
            for i = offset + 1, offset + length do
                local spell = Read(api.GetSpellBookItemInfo, i, bank)
                local id = spell and (Number(spell.spellID) or Number(spell.actionID))
                local name = id and (Text(Read(C_Spell and C_Spell.GetSpellName, id)) or Text(spell.name))
                if id and id > 0 and name and not seen[id] and spell.isOffSpec ~= true then
                    rows[#rows + 1] = { key = "spell:" .. id, type = "spell", id = id, name = name,
                        detail = "Spellbook · " .. (Text(data.name) or "Spell"), context = Text(data.name) }
                    seen[id] = true
                end
            end
        end
    end
    return rows
end

local function Bindings()
    local rows = {}
    for i = 1, Number(Read(GetNumBindings)) or 0 do
        local command, category, k1, k2 = Read(GetBinding, i)
        if Text(command) and not command:find("^HEADER_") then
            local name = Text(_G["BINDING_NAME_" .. command]) or Text(Read(GetBindingName, command)) or command
            local keys = {}
            for _, key in ipairs({ Text(k1) or "", Text(k2) or "" }) do
                if key ~= "" then keys[#keys + 1] = Text(Read(GetBindingText, key, "KEY_")) or key end
            end
            local assigned = #keys > 0 and table.concat(keys, " / ") or "Unbound"
            rows[#rows + 1] = { key = "binding:" .. command, type = "binding", id = i, name = name,
                detail = "Keybinding · " .. assigned, command = command, category = Text(category),
                keys = assigned, context = table.concat({ command, assigned, Text(category) or "" }, " ") }
        end
    end
    return rows
end

local function Talents()
    local api, specs = C_Traits or empty, C_SpecializationInfo or empty
    local active = Read(specs.GetActiveSpecGroup)
    local configID = active and Read(specs.GetCombatConfigIDForSpecGroup, active)
        or Read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    local config = configID and Read(api.GetConfigInfo, configID)
    local rows = {}
    for _, treeID in ipairs(config and config.treeIDs or empty) do
        local tabs = {}
        for _, group in ipairs(Read(api.GetGroupDisplayInfoByTreeID, treeID) or empty) do
            if group.groupID then tabs[group.groupID] = Text(group.displayName) end
        end
        for _, nodeID in ipairs(Read(api.GetTreeNodes, treeID) or empty) do
            local node = Read(api.GetNodeInfo, configID, nodeID)
            if node and node.isVisible ~= false then
                local tab = tabs[node.groupIDs and node.groupIDs[1]] or "Current class"
                for _, entryID in ipairs(node.entryIDs or empty) do
                    local entry = Read(api.GetEntryInfo, configID, entryID)
                    local def = entry and Read(api.GetDefinitionInfo, entry.definitionID)
                    local spellID = def and (Number(def.overriddenSpellID) or Number(def.spellID))
                    local name = def and (Text(def.overrideName) or Text(Read(C_Spell and C_Spell.GetSpellName, spellID)))
                    if name then
                        local chosen = node.activeEntry and node.activeEntry.entryID == entryID
                        local rank = chosen and (Number(node.activeEntry.rank) or Number(node.activeRank)) or 0
                        rows[#rows + 1] = { key = "talent:live:" .. entryID, type = "liveTalent", id = entryID,
                            spellID = spellID, name = name, detail = "Active tree · " .. tab, context = tab,
                            rank = rank, ranks = Number(entry.maxRanks) or Number(node.maxRanks) }
                    end
                end
            end
        end
    end
    return rows
end

local function Achievements()
    local rows, seen = {}, {}
    for _, category in ipairs(Read(GetCategoryList) or empty) do
        local count = Number(Read(GetCategoryNumAchievements, category)) or 0
        for index = 1, count do
            local id, name, points, done, _, _, _, desc, _, _, reward = Read(GetAchievementInfo, category, index)
            if Number(id) and Text(name) and not seen[id] then
                rows[#rows + 1] = { key = "achievement:" .. id, type = "achievement", id = id, name = name,
                    detail = done == true and "Achievement · Completed" or "Achievement", points = Number(points),
                    context = Text(desc), description = Text(desc), reward = Text(reward) }
                seen[id] = true
            end
        end
    end
    return rows
end

local producers = { spell = Spells, talent = Talents, binding = Bindings, achievement = Achievements, inventory = InventoryRows }

function Codex:InvalidateCharacter(kind)
    caches[kind] = nil
end

function Codex:CharacterMatches(query, scope, id, emit)
    if scope ~= "all" and scope ~= "character" and not producers[scope] then return end
    for kind, produce in pairs(producers) do
        if scope == kind or scope == "character" or (scope == "all" and kind ~= "inventory") then
            if not caches[kind] then
                local rows = produce()
                for _, row in ipairs(rows) do
                    row.matched = Normalize(row.name)
                    row.searchTerms = Normalize(row.context or "")
                end
                caches[kind] = rows
            end
            for _, row in ipairs(caches[kind]) do
                local score = id and row.id == id and 162 or (not id and self.Match(row.matched, query, row.searchTerms))
                if score then
                    -- Query scores belong to the result, not to the cached game record.
                    local result = {}
                    for k, v in pairs(row) do result[k] = v end
                    result.score = score + (result.type == "liveTalent" and 4 or 0.5)
                    emit(result)
                end
            end
        end
    end
end

function Codex:CharacterDetails(row)
    if row.type == "inventory" then
        local rows = { { text = row.name, link = { itemID = row.id, query = "item:" .. row.id } } }
        self:InventoryDetails(row.id, rows)
        return row.detail, rows, "MiniQoL character snapshots"
    end
    if row.type == "binding" then
        return row.category or "Keybinding", { { text = row.keys }, { text = row.command } }, "WoW keybindings"
    end
    if row.type == "achievement" then
        local rows = {}
        if row.description then rows[#rows + 1] = { text = row.description } end
        if row.reward then rows[#rows + 1] = { text = row.reward } end
        if row.points and row.points > 0 then rows[#rows + 1] = { text = row.points .. " achievement points" } end
        for i = 1, math.min(Number(Read(GetAchievementNumCriteria, row.id)) or 0, 50) do
            local name, _, complete, quantity, needed = Read(GetAchievementCriteriaInfo, row.id, i)
            if Text(name) then
                local progress = Number(needed) and needed > 1 and ("  ·  %d/%d"):format(Number(quantity) or 0, needed) or ""
                rows[#rows + 1] = { text = (complete == true and "Done · " or "") .. name .. progress }
            end
        end
        return row.detail .. "  ·  #" .. row.id, rows, "WoW achievements"
    end
    if row.type == "liveTalent" then
        local rows, spell = {}, row.spellID
        if row.rank and row.ranks then rows[#rows + 1] = { text = ("Ranks selected · %d/%d"):format(row.rank, row.ranks) } end
        if spell and spell > 0 then
            local description = Text(Read(C_Spell and C_Spell.GetSpellDescription, spell))
            if description then rows[#rows + 1] = { text = description } end
            rows[#rows + 1] = { text = row.name, link = { spellID = spell, query = "spell:" .. spell } }
        end
        return row.detail, rows, "WoW talent tree"
    end
end
