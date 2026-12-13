local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
local sorts = {
    {"cheap", "Lowest price first", "Price"}, {"expensive", "Highest price first", "Price", true},
    {"name", "Name A-Z", "Name"}, {"level", "Highest level first", "Level", true},
    {"upgrade", "Highest upgrade %", "Price"},
}

function A:GearAdvisor()
    if Gearwise and Gearwise.profile and Gearwise.Compare and Gearwise.Compare.Get then return Gearwise end
end

-- A search: text, category path, filter flags, level range, price limit, sort,
-- and for shopping-list terms an optional quantity wanted.
function A:SearchSpec(value)
    local src = type(value) == "table" and value or {text = value}
    local spec = {text = src.text or "", sort = src.sort or "cheap", flags = {}, path = {},
        minLevel = src.minLevel, maxLevel = src.maxLevel, maxPrice = src.maxPrice, quantity = src.quantity,
        upgradesOnly = src.upgradesOnly == true or nil}
    for i, id in ipairs(src.path or {}) do spec.path[i] = id end
    for id, on in pairs(src.flags or {}) do if on then spec.flags[id] = true end end
    return spec
end

local function categoryNames(path)
    local list, node, names = AuctionCategories, nil, {}
    for _, id in ipairs(path) do
        node = list and list[id]
        if not node then return nil, nil end
        names[#names + 1] = node.name
        list = node.subCategories
    end
    return node, names
end

local function filterName(id)
    if id == Enum.AuctionHouseFilter.ExactMatch then return "Exact name only" end
    return GetAHFilterName(id)
end

local function sortedFlags(flags)
    local ids = {}
    for id in pairs(flags) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

local function sortInfo(key)
    for _, s in ipairs(sorts) do if s[1] == key then return s end end
    return sorts[1]
end

function A:FilterCount(s)
    return #sortedFlags(s.flags) + (#s.path > 0 and 1 or 0) + ((s.minLevel or s.maxLevel) and 1 or 0)
        + (s.sort ~= "cheap" and 1 or 0) + (s.maxPrice and 1 or 0) + (s.upgradesOnly and 1 or 0)
end

function A:DescribeSearch(s, short)
    local _, names = categoryNames(s.path)
    local parts = {}
    if s.text ~= "" then parts[1] = s.flags[Enum.AuctionHouseFilter.ExactMatch] and ('"' .. s.text .. '"') or s.text end
    if #s.path > 0 then parts[#parts + 1] = names and names[#names] or "Unavailable category" end
    if s.minLevel or s.maxLevel then parts[#parts + 1] = ("level %s-%s"):format(s.minLevel or 1, s.maxLevel or "max") end
    if s.maxPrice then parts[#parts + 1] = "up to " .. GetMoneyString(s.maxPrice, true) end
    if s.upgradesOnly then parts[#parts + 1] = "Gearwise upgrades" end
    if not short then
        for _, id in ipairs(sortedFlags(s.flags)) do
            if id ~= Enum.AuctionHouseFilter.ExactMatch then parts[#parts + 1] = filterName(id) end
        end
        if s.sort ~= "cheap" then parts[#parts + 1] = sortInfo(s.sort)[2] end
    end
    if s.quantity then parts[#parts + 1] = "x" .. s.quantity end
    return #parts > 0 and table.concat(parts, ", ") or "All auctions"
end

function A:BrowseQuery(s)
    if (s.upgradesOnly or s.sort == "upgrade") and not self:GearAdvisor() then
        return nil, "Gearwise must be active to search by upgrade."
    end
    if #s.text > 64 then return nil, "The auction house accepts up to 64 bytes of search text." end
    local category, names = categoryNames(s.path)
    if not names then return nil, "This category has changed. Pick a category again." end
    if s.flags[Enum.AuctionHouseFilter.ExactMatch] and s.text == "" then return nil, "Enter an item name for an exact search." end
    local flags = sortedFlags(s.flags)
    if category and category.implicitFilter and not s.flags[category.implicitFilter] then
        flags[#flags + 1] = category.implicitFilter
    end
    local sort = sortInfo(s.sort)
    return {searchString = s.text, minLevel = s.minLevel, maxLevel = s.maxLevel, filters = flags,
        itemClassFilters = category and category.filters,
        sorts = {{sortOrder = Enum.AuctionHouseSortOrder[sort[3]], reverseSort = sort[4] or false}}}
end

-- Browse rows that pass what the server cannot filter: an exact name and a
-- price limit.
function A:Passes(s, row)
    if s.maxPrice and (not row.price or row.price > s.maxPrice) then return false end
    if s.flags[Enum.AuctionHouseFilter.ExactMatch] and s.text ~= "" then
        if strcmputf8i then return strcmputf8i(row.name, s.text) == 0 end
        return row.name:lower() == s.text:lower()
    end
    return true
end

function A:Signature(s)
    return table.concat({s.text:lower(), table.concat(s.path, "."), table.concat(sortedFlags(s.flags), "."),
        s.minLevel or "", s.maxLevel or "", s.sort, s.maxPrice or "", s.quantity or "", s.upgradesOnly and "upgrades" or ""}, "\031")
end

---------------------------------------------------------------------------
-- Filters window
---------------------------------------------------------------------------
local function filtersDialog(view)
    local f = UI.Dialog(AuctionHouseFrame, "Search filters", 470, 420)
    -- Dropdown setup reads the current selection before the dialog is shown.
    f.draft = A:SearchSpec(view.filters)
    local LABEL, FIELD = 24, 132
    local y = -54
    local function label(text, top)
        local fs = UI.Text(f, "GameFontNormal", text)
        fs:SetPoint("TOPLEFT", LABEL, top - 4)
        return fs
    end

    local dropdowns = {}
    local function nodesAt(depth)
        local nodes = AuctionCategories
        for i = 1, depth - 1 do
            local node = nodes and nodes[f.draft.path[i]]
            nodes = node and node.subCategories
        end
        return nodes or {}
    end
    local function refreshCategories()
        for depth, d in ipairs(dropdowns) do
            local usable = depth == 1 or f.draft.path[depth - 1] ~= nil
            d:SetEnabled(usable and #nodesAt(depth) > 0)
            if d.GenerateMenu then d:GenerateMenu() end
        end
    end
    for depth, title in ipairs({"Category", "Subcategory", "Type or slot"}) do
        label(title, y)
        local d = UI.Dropdown(f, 300, function(_, root)
            root:CreateRadio("All", function() return f.draft.path[depth] == nil end, function()
                for j = #f.draft.path, depth, -1 do f.draft.path[j] = nil end
                refreshCategories()
            end)
            for index, node in ipairs(nodesAt(depth)) do
                if not (node.HasFlag and node:HasFlag("WOW_TOKEN_FLAG")) or C_WowTokenUI.ShouldDisplayInAuctionHouse() then
                    root:CreateRadio(node.name, function() return f.draft.path[depth] == index end, function()
                        for j = #f.draft.path, depth, -1 do f.draft.path[j] = nil end
                        f.draft.path[depth] = index
                        refreshCategories()
                    end)
                end
            end
        end)
        d:SetPoint("TOPLEFT", FIELD, y)
        dropdowns[depth] = d
        y = y - 30
    end

    label("Required level", y)
    f.min = UI.Input(f, 40, 3)
    f.min:SetPoint("TOPLEFT", FIELD + 5, y)
    local to = UI.Text(f, "GameFontHighlight", "to")
    to:SetPoint("LEFT", f.min, "RIGHT", 8, 0)
    f.max = UI.Input(f, 40, 3)
    f.max:SetPoint("LEFT", to, "RIGHT", 13, 0)
    f.mine = UI.Button(f, "Up to my level", 120, function()
        f.min:SetText(""); f.max:SetText(tostring(UnitLevel("player")))
    end)
    f.mine:SetPoint("LEFT", f.max, "RIGHT", 12, 0)
    y = y - 30

    label("Most per item", y)
    f.price = UI.MoneyInput(f)
    f.price:SetPoint("TOPLEFT", FIELD, y)
    y = y - 30

    label("Sort by", y)
    f.sort = UI.Dropdown(f, 300, function(_, root)
        for _, s in ipairs(sorts) do
            root:CreateRadio(s[2], function() return f.draft.sort == s[1] end, function() f.draft.sort = s[1] end)
        end
    end)
    f.sort:SetPoint("TOPLEFT", FIELD, y)
    y = y - 36

    label("Gearwise", y)
    f.upgrades = UI.Check(f, "Upgrades only", function(_, on) f.draft.upgradesOnly = on or nil end)
    f.upgrades:SetPoint("TOPLEFT", FIELD - 4, y + 2)
    y = y - 32

    f.checks = {}
    local seen = {}
    local function group(title, ids)
        if #ids == 0 then return end
        label(title, y)
        for i, id in ipairs(ids) do
            seen[id] = true
            local column, line = (i - 1) % 2, math.floor((i - 1) / 2)
            local b = UI.Check(f, filterName(id), function(box, on) f.draft.flags[id] = on or nil end)
            b:SetPoint("TOPLEFT", FIELD - 4 + column * 156, y + 2 - line * 24)
            f.checks[id] = b
        end
        y = y - math.ceil(#ids / 2) * 24 - 8
    end
    for _, section in ipairs(AH.GetFilterGroups()) do
        group(GetAHFilterCategoryName(section.category), section.filters)
    end
    local exact = Enum.AuctionHouseFilter.ExactMatch
    if not seen[exact] then group("Name", {exact}) end

    f.error = UI.Text(f, "GameFontRedSmall", "")
    f.error:SetPoint("TOPLEFT", LABEL, y - 2)
    f.error:SetWidth(420)
    y = y - 20
    f:SetHeight(-y + 50)

    function f:Load(s)
        self.draft = A:SearchSpec(s)
        refreshCategories()
        if self.sort.GenerateMenu then self.sort:GenerateMenu() end
        self.min:SetText(tostring(s.minLevel or ""))
        self.max:SetText(tostring(s.maxLevel or ""))
        if s.maxPrice then self.price:SetValue(s.maxPrice) else
            self.price.setting = true
            self.price.gold:SetText(""); self.price.silver:SetText(""); self.price.copper:SetText("")
            self.price.setting = false
        end
        for id, box in pairs(self.checks) do box:SetChecked(self.draft.flags[id] == true) end
        self.upgrades:SetChecked(self.draft.upgradesOnly == true)
        self.upgrades:SetEnabled(A:GearAdvisor() ~= nil or self.draft.upgradesOnly == true)
        self.error:SetText("")
    end
    f.reset = UI.Button(f, "Reset", 96, function() f:Load(A:SearchSpec()) end)
    f.reset:SetPoint("BOTTOMLEFT", 22, 20)
    f.apply = UI.Button(f, "Search", 120, function()
        local min, max = f.min:GetNumber(), f.max:GetNumber()
        if min > 0 and max > 0 and min > max then f.error:SetText("The lowest level is above the highest."); return end
        f.draft.minLevel, f.draft.maxLevel = min > 0 and min or nil, max > 0 and max or nil
        local cap = f.price:GetValue()
        f.draft.maxPrice = cap > 0 and cap or nil
        f.draft.text = view:SearchText()
        local _, err = A:BrowseQuery(f.draft)
        if err then f.error:SetText(err); return end
        view.filters = A:SearchSpec(f.draft)
        view.filters.text = ""
        f:Hide()
        view:Search()
    end)
    f.apply:SetPoint("BOTTOMRIGHT", -22, 20)
    return f
end

function A:OpenFilters(view)
    view.search:ClearFocus()
    if not view.filterDialog then view.filterDialog = filtersDialog(view) end
    view.filterDialog:Load(view.filters)
    view.filterDialog:Show()
end
