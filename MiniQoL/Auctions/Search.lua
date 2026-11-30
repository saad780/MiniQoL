local _, ns = ...
local A, AH, UI = ns.Auctions, C_AuctionHouse, ns.Auctions.UI
local sorts = {
    {"cheap", "Lowest price first", "Price"}, {"expensive", "Highest price first", "Price", true},
    {"name", "Name A-Z", "Name"}, {"level", "Highest level first", "Level", true},
}

function A:SearchSpec(value)
    local src = type(value) == "table" and value or {text = value}
    local spec = {text = src.text or "", sort = src.sort or "cheap", flags = {}, path = {},
        minLevel = src.minLevel, maxLevel = src.maxLevel, maxPrice = src.maxPrice}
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
    if id == Enum.AuctionHouseFilter.ExactMatch then return "Exact name" end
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
        + (s.sort ~= "cheap" and 1 or 0) + (s.maxPrice and 1 or 0)
end

function A:DescribeSearch(s)
    local _, names = categoryNames(s.path)
    local parts = {}
    if s.text ~= "" then parts[1] = s.text end
    if #s.path > 0 then parts[#parts + 1] = names and table.concat(names, " / ") or "Unavailable category" end
    if s.minLevel or s.maxLevel then parts[#parts + 1] = ("Lv %s-%s"):format(s.minLevel or 1, s.maxLevel or "max") end
    if s.maxPrice then parts[#parts + 1] = "Up to " .. GetMoneyString(s.maxPrice, true) end
    for _, id in ipairs(sortedFlags(s.flags)) do parts[#parts + 1] = filterName(id) end
    if s.sort ~= "cheap" then parts[#parts + 1] = sortInfo(s.sort)[2] end
    return #parts > 0 and table.concat(parts, "  /  ") or "All auctions"
end

function A:BrowseQuery(s)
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

local function signature(s)
    return table.concat({s.text:lower(), table.concat(s.path, "."), table.concat(sortedFlags(s.flags), "."),
        s.minLevel or "", s.maxLevel or "", s.sort, s.maxPrice or ""}, "\031")
end

function A:SavedIndex(value)
    local wanted = signature(self:SearchSpec(value))
    for i, saved in ipairs(self:Saved()) do
        if signature(self:SearchSpec(saved)) == wanted then return i end
    end
end

function A:ToggleSaved(value)
    local s = self:SearchSpec(value)
    local simple = self:FilterCount(s) == 0
    if simple and s.text == "" then return end
    local saved, i = self:Saved(), self:SavedIndex(s)
    if i then table.remove(saved, i) else table.insert(saved, 1, simple and s.text or s) end
end

local function optionsDialog(view)
    local f = UI.dialog(view, "Buying filters", 556, 420)
    local categories = {}
    local function choices(depth)
        local nodes = AuctionCategories
        for i = 1, depth - 1 do
            local node = nodes and nodes[f.draft.path[i]]
            nodes = node and node.subCategories
        end
        local choices = {{0, "All"}}
        for index, node in ipairs(nodes or {}) do
            if not node:HasFlag("WOW_TOKEN_FLAG") or C_WowTokenUI.ShouldDisplayInAuctionHouse() then
                choices[#choices + 1] = {index, node.name}
            end
        end
        return choices
    end
    local function paintCategories()
        for depth, btn in ipairs(categories) do
            local options = choices(depth)
            btn:SetEnabled(#options > 1)
            btn:SetText("All")
            for _, entry in ipairs(options) do
                if entry[1] == f.draft.path[depth] then btn:SetText(entry[2]) end
            end
        end
    end
    for depth, title in ipairs({"Category", "Subcategory", "Type or slot"}) do
        local x = 18 + (depth - 1) * 177
        UI.label(f, title, x, 49, 166, ns.Theme.MUTED)
        categories[depth] = UI.choice(f, x, 68, 166, title, function() return choices(depth) end,
            function() return f.draft.path[depth] or 0 end, function(id)
                for j = #f.draft.path, depth, -1 do f.draft.path[j] = nil end
                if id ~= 0 then f.draft.path[depth] = id end
                paintCategories()
            end)
    end
    UI.label(f, "Required level", 18, 105, 150, ns.Theme.MUTED)
    f.min = UI.input(f, 18, 124, 57, 3)
    UI.label(f, "to", 81, 131, 22)
    f.max = UI.input(f, 104, 124, 57, 3)
    UI.button(f, "Up to my level", 171, 124, 111, function()
        f.min:SetText(""); f.max:SetText(tostring(UnitLevel("player")))
    end)
    UI.label(f, "Sort by", 319, 105, 207, ns.Theme.MUTED)
    f.sort = UI.choice(f, 319, 124, 216, "Sort by", function() return sorts end,
        function() return f.draft.sort end, function(v) f.draft.sort = v; f.sort:SetText(sortInfo(v)[2]) end)

    UI.label(f, "Maximum buyout each", 18, 169, 166, ns.Theme.TEXT)
    f.gold = UI.input(f, 200, 160, 72, 7)
    f.silver = UI.input(f, 304, 160, 44, 2)
    f.copper = UI.input(f, 387, 160, 44, 2)
    UI.label(f, "g", 277, 169, 18)
    UI.label(f, "s", 354, 169, 18)
    UI.label(f, "c", 436, 169, 18)
    local y, seen = 199, {}
    f.checks = {}
    local function group(title, ids)
        if title ~= "" then UI.label(f, title, 18, y, 508, ns.Theme.GOLD); y = y + 19 end
        for i, id in ipairs(ids) do
            seen[id] = true
            local x = 18 + ((i - 1) % 3) * 176
            local top = y + math.floor((i - 1) / 3) * 24
            local b = ns.Theme:Check(f, function(box) f.draft.flags[id] = box:GetChecked() or nil end)
            b:SetPoint("TOPLEFT", x, -top)
            b:SetHitRectInsets(0, -150, 0, 0)
            f.checks[id] = b
            UI.label(f, filterName(id), x + 22, top + 2, 152)
        end
        y = y + math.ceil(#ids / 3) * 24 + 7
    end
    for _, section in ipairs(AH.GetFilterGroups()) do
        group(GetAHFilterCategoryName(section.category), section.filters)
    end
    local exact = Enum.AuctionHouseFilter.ExactMatch
    if not seen[exact] then group("Name matching", {exact}) end
    f.error = UI.label(f, "", 18, y, 514, ns.Theme.BAD)
    y = y + 22
    f:SetHeight(y + 42)
    function f:Load(s)
        self.draft = A:SearchSpec(s)
        paintCategories()
        self.min:SetText(tostring(s.minLevel or "")); self.max:SetText(tostring(s.maxLevel or ""))
        self.gold:SetText(s.maxPrice and tostring(math.floor(s.maxPrice / 10000)) or "")
        self.silver:SetText(s.maxPrice and tostring(math.floor(s.maxPrice / 100) % 100) or "")
        self.copper:SetText(s.maxPrice and tostring(s.maxPrice % 100) or "")
        self.sort:SetText(sortInfo(s.sort)[2])
        for id, box in pairs(self.checks) do box:SetChecked(self.draft.flags[id] == true) end
        self.error:SetText("")
    end
    f.reset = UI.button(f, "Reset filters", 18, y, 110, function() f:Load(A:SearchSpec()) end)
    UI.button(f, "Cancel", 343, y, 80, function() f:Hide() end)
    f.apply = UI.button(f, "Search", 433, y, 102, function()
        local min, max = f.min:GetNumber(), f.max:GetNumber()
        if min > 0 and max > 0 and min > max then f.error:SetText("Minimum level exceeds maximum level."); return end
        f.draft.minLevel, f.draft.maxLevel = min > 0 and min or nil, max > 0 and max or nil
        local cap = f.gold:GetNumber() * 10000 + f.silver:GetNumber() * 100 + f.copper:GetNumber()
        f.draft.maxPrice = cap > 0 and cap or nil
        f.draft.text = view:SearchText()
        local _, err = A:BrowseQuery(f.draft)
        if err then f.error:SetText(err); return end
        view.filters = A:SearchSpec(f.draft)
        f:Hide()
        view:Search()
    end)
    return f
end

function A:OpenFilters(view)
    if view.pricingDialog then view.pricingDialog:Hide() end
    view.search:ClearFocus()
    if not view.filterDialog then view.filterDialog = optionsDialog(view) end
    view.filterDialog:Load(view.filters)
    view.filterDialog:Show()
end
