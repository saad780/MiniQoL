local _, ns = ...
local Codex = {}
ns.WorldCodex = Codex

local lower = strlower or string.lower

function Codex.Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g end
end

function Codex.Text(value)
    if type(value) == "string" and (not issecretvalue or not issecretvalue(value)) and value ~= "" then return value end
end

function Codex.Number(value)
    if type(value) == "number" and (not issecretvalue or not issecretvalue(value)) then return value end
end

local function Normalize(value)
    return lower(value):gsub("'", ""):gsub("’", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
end

local function Legacy()
    if Questie and Questie.API and Questie.API.isReady then return QuestieLoader and QuestieLoader._modules end
end

function Codex.Providers()
    local library = ns:QuestieData()
    local modules = Legacy()
    local fallback = modules and modules.QuestieDB
    local q, n, o, i = library and library.Quest, library and library.Npc, library and library.Object, library and library.Item
    if q and q.GetAllIds and q.Get then
        return { key = library, source = "QuestieDB", library = library, modules = modules,
            quest = q.Get, npc = n and n.Get, object = o and o.Get, item = i and i.Get,
            questIDs = q.GetAllIds, itemIDs = i and i.GetAllIds }
    end
    if fallback and fallback.QueryQuestSingle then
        return { key = fallback, source = "Questie", modules = modules,
            quest = fallback.QueryQuestSingle, npc = fallback.QueryNPCSingle,
            object = fallback.QueryObjectSingle, item = fallback.QueryItemSingle,
            questIDs = function() return Codex.Keys(fallback.QuestPointers) end,
            itemIDs = function() return Codex.Keys(fallback.ItemPointers) end }
    end
end

function Codex.Keys(values)
    local results = {}
    for id in pairs(values or {}) do
        if type(id) == "number" then results[#results + 1] = id end
    end
    return results
end

-- Index only the fields we need. Yield between batches to keep the game responsive.
function Codex.Index(state, key, getIDs, append, done)
    if not getIDs or state.key == key then return end
    state.key, state.entries, state.loading = key, {}, true
    local entries, ids, index = state.entries, nil, 1
    local function Step()
        if state.entries ~= entries then return end
        ids = ids or Codex.Read(getIDs) or {}
        local deadline = debugprofilestop and debugprofilestop() + 3
        local last = math.min(index + 149, #ids)
        while index <= last do
            append(entries, ids[index])
            index = index + 1
            if deadline and debugprofilestop() >= deadline then break end
        end
        if index <= #ids then C_Timer.After(0, Step); return end
        state.loading = false
        done()
    end
    C_Timer.After(0, Step)
end

local questIndex = {}
local function QuestResult(id, name, score)
    return { key = "quest:" .. id, questID = id, name = name, detail = "Quest", score = score }
end

local function QuestName(provider, id)
    return Codex.Text(Codex.Read(C_QuestLog and C_QuestLog.GetTitleForQuestID, id))
        or Codex.Text(Codex.Read(provider and provider.quest, id, "name"))
end

local function SortResults(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local ad, bd = a.distance or math.huge, b.distance or math.huge
    if ad ~= bd then return ad < bd end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end

local function MatchQuest(name, query)
    if name == query then return 120 end
    local at = name:find(query, 1, true)
    if at then return (at == 1 and 90 or 76) - math.min(#name - #query, 80) / 100 end
    local all, count = true, 0
    for word in query:gmatch("%S+") do
        count = count + 1
        if not name:find(word, 1, true) then all = false; break end
    end
    if all and count > 1 then return 65 - #name / 1000 end
end

local function QuestMatches(query, id, visit)
    local provider = Codex.Providers()
    if id then
        local name = QuestName(provider, id)
        if name then visit(QuestResult(id, name, 150)) end
        return false, provider ~= nil
    end
    if provider then
        Codex.Index(questIndex, provider.key, provider.questIDs, function(entries, questID)
            local name = Codex.Text(Codex.Read(provider.quest, questID, "name"))
            if name then entries[#entries + 1] = { id = questID, name = name, match = Normalize(name) } end
        end, function() Codex:IndexChanged("quests") end)
        local entries = questIndex.entries or {}
        local matched, strong = {}, 0
        for _, entry in ipairs(entries) do
            local score = MatchQuest(entry.match, query)
            if score then
                matched[entry.id], strong = true, strong + 1
                visit(QuestResult(entry.id, entry.name, score))
            end
        end
        if strong < 16 and #query >= 3 and not query:find(" ", 1, true) then
            for _, entry in ipairs(entries) do
                if not matched[entry.id] then
                    local score = Codex.FuzzyScore(query, entry.match, entry.match)
                    if score then visit(QuestResult(entry.id, entry.name, 36 + score / #query - #entry.match / 100)) end
                end
            end
        end
    end
    local q = C_QuestLog
    local count = Codex.Number(Codex.Read(q and q.GetNumQuestLogEntries)) or 0
    for i = 1, count do
        local info = Codex.Read(q.GetInfo, i)
        local questID, name = info and Codex.Number(info.questID), info and Codex.Text(info.title)
        local score = questID and questID > 0 and name and MatchQuest(Normalize(name), query)
        if score then visit(QuestResult(questID, name, score + 0.25)) end
    end
    return provider ~= nil and questIndex.loading, provider ~= nil
end

function Codex:Search(text, scope, limit)
    local query = Normalize(text)
    local questID = tonumber(text:match("|Hquest:(%d+)") or query:match("^quest:%s*(%d+)$") or query:match("^#(%d+)$"))
    if questID then scope = "quests" end
    questID = questID or tonumber(query:match("^#?(%d+)$"))
    if #query < 2 and not questID then return {}, false end

    local rows, byKey, loading, questData = {}, {}, false, false
    local function add(row)
        local previous = byKey[row.key]
        if not previous or row.score > previous.score then byKey[row.key] = row end
    end
    if scope == "all" or scope == "quests" then loading, questData = QuestMatches(query, questID, add) end
    local origin = ns.Explorer
    local world = origin and origin.loaded and origin.Search
    if world then
        local kind = scope == "quests" and "quest" or scope
        local results = origin:Search(scope == "quests" and questID and tostring(questID) or text, kind, limit)
        for _, row in ipairs(results) do
            local worldQuest = tonumber(row.key:match("^quest:(%d+)$"))
            if not questID or scope ~= "quests" or worldQuest == questID then
                row.questID = worldQuest
                row.score = 100 - row.rank * 16
                local match = byKey[row.key]
                if match then match.hint = row end
                add(row)
            end
        end
    end
    for _, row in pairs(byKey) do rows[#rows + 1] = row end
    table.sort(rows, SortResults)
    local total = #rows
    for n = total, limit + 1, -1 do rows[n] = nil end
    return rows, loading, total, questData, world ~= nil
end
