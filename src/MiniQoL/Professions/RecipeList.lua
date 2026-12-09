local _, ns = ...
local Trade = C_TradeSkillUI
local P = {}
ns.Professions = P

local sorts = {
    { "default", "Game order" },
    { "name", "Name (A–Z)" },
    { "chance", "Highest skill-up chance" },
    { "craftable", "Most craftable" },
}
local originalPosition = setmetatable({}, { __mode = "k" })
local rowLabels = setmetatable({}, { __mode = "k" })

local function workingOvertimeMultiplier()
    if not ns.db.professionWorkingOvertime or not (C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo) then return 1 end
    local legacy = Constants and Constants.LegacyConsts
    local ok, config = pcall(C_Traits.GetConfigIDByTreeID, legacy and legacy.LEGACY_TREE_PROFESSIONS_ID or 1187)
    if not ok or (issecretvalue and issecretvalue(config)) or not config then return 1 end
    local infoOK, info = pcall(C_Traits.GetNodeInfo, config, 110290)
    if not infoOK or (issecretvalue and issecretvalue(info)) or type(info) ~= "table" then return 1 end
    local rank = info.activeRank
    if issecretvalue and issecretvalue(rank) then return 1 end
    if type(rank) ~= "number" then rank = info.currentRank end
    if (issecretvalue and issecretvalue(rank)) or type(rank) ~= "number" then return 1 end
    return 1 + math.max(0, math.min(5, rank)) * 0.04
end

local function skillContext()
    if not Professions.InLocalCraftingMode() then return end
    local info = Professions.GetProfessionInfo()
    if not info or type(info.skillLevel) ~= "number" or info.skillLevel <= 0 then return end
    local cap = info.maxSkillLevel
    return info.skillLevel + (info.skillModifier or 0), cap and cap > 0 and info.skillLevel >= cap
end

local function currentRecipe(info)
    if not info then return end
    local rank = Professions.GetHighestLearnedRecipe(info) or info
    return Trade.GetRecipeInfo(rank.recipeID) or rank
end

local function skillUpChance(info, skill, capped)
    if not skill or not info.learned then return end
    local difficulty = Enum.TradeskillRelativeDifficulty
    if capped or info.canSkillUp == false or info.relativeDifficulty == difficulty.Trivial then return 0 end
    if info.relativeDifficulty == difficulty.Optimal then return 100 end
    local thresholds = ns.RecipeThresholds[info.recipeID]
    if not thresholds then return end
    local yellow, grey = thresholds[1], thresholds[2]
    if skill < yellow then return 100 end
    if skill >= grey then return 0 end
    local chance = 100 * (grey - skill) / (grey - yellow) * (P.chanceMultiplier or 1)
    return math.min(100, math.floor(chance + 0.5))
end

local function paintRow(row, node, skill, capped)
    local data = node and node:GetData()
    local info = data and currentRecipe(data.recipeInfo)
    if not info then return end
    local chance = skillUpChance(info, skill, capped)
    local label = rowLabels[row]
    if not label and chance then
        label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rowLabels[row] = label
    end
    if not label then return end

    local locked = row.LockedIcon:IsShown()
    local lockWidth = locked and row.LockedIcon:GetWidth() or 0
    local countWidth = row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local chanceWidth = 0
    label:SetShown(chance ~= nil)
    if chance then
        label:ClearAllPoints()
        label:SetPoint("RIGHT", row, "RIGHT", -lockWidth - 4, 0)
        label:SetFormattedText("%d%%", chance)
        label:SetTextColor(ns.Theme.Color(chance > 0 and ns.Theme.GOLD or ns.Theme.MUTED))
        chanceWidth = label:GetStringWidth() + 5
    end
    local width = row:GetWidth() - row.SkillUps:GetWidth() - countWidth - lockWidth - chanceWidth - 10
    row.Label:SetWidth(math.max(1, math.min(width, row.Label:GetUnboundedStringWidth())))
end

local function sortGroup(parent, positions, mode, skill, capped)
    local changed, recipes, slots = false, {}, {}
    local children = parent:GetNodes()
    for slot, child in ipairs(children) do
        local data = child:GetData()
        if data and data.recipeInfo then
            positions[child] = positions[child] or slot
            local value = positions[child]
            if mode == "name" then
                value = data.recipeInfo.name:lower()
            elseif mode == "chance" then
                local chance = skillUpChance(currentRecipe(data.recipeInfo), skill, capped)
                value = chance and -chance or 1
            elseif mode == "craftable" then
                local count = Trade.GetCraftableCount(currentRecipe(data.recipeInfo).recipeID)
                if not (issecretvalue and issecretvalue(count)) then value = -(count or 0) else value = 0 end
            end
            recipes[#recipes + 1] = { node = child, value = value }
            slots[#slots + 1] = slot
        elseif sortGroup(child, positions, mode, skill, capped) then
            changed = true
        end
    end
    table.sort(recipes, function(a, b)
        if a.value ~= b.value then return a.value < b.value end
        return positions[a.node] < positions[b.node]
    end)
    for index, recipe in ipairs(recipes) do
        local slot = slots[index]
        if children[slot] ~= recipe.node then
            children[slot] = recipe.node
            changed = true
        end
    end
    return changed
end

local function collectRecipes(parent, recipes, indexes, selected)
    for _, child in ipairs(parent:GetNodes()) do
        local data = child:GetData()
        local info = data and data.recipeInfo
        if info then
            local index = indexes[info.recipeID]
            local previous = index and recipes[index]
            if not previous or child == selected or (previous ~= selected and not info.favoritesInstance) then
                index = index or #recipes + 1
                recipes[index] = child
                indexes[info.recipeID] = index
            end
        else
            collectRecipes(child, recipes, indexes, selected)
        end
    end
end

function P:HideCategories(provider)
    local root = provider:GetRootNode()
    -- Start in game order so ties and the default sort match the grouped list.
    sortGroup(root, originalPosition, "default")
    local selection = self.list.selectionBehavior
    local selected = selection and selection:GetFirstSelectedElementData()
    local recipes, parents, positions = {}, {}, {}
    collectRecipes(root, recipes, {}, selected)
    self.flatLayout = { provider = provider, root = root, groups = root:GetNodes(), parents = parents, positions = positions }
    -- Keep the existing nodes so the game retains the selected recipe.
    for index, node in ipairs(recipes) do
        parents[node], positions[node] = node:GetParent(), index
        node.parent = root
    end
    root.nodes = recipes
    self.sortedProvider = nil
end

function P:RestoreCategories()
    local flat = self.flatLayout
    if not flat then return end
    flat.root.nodes = flat.groups
    for node, parent in pairs(flat.parents) do node.parent = parent end
    self.flatLayout = nil
    return flat.provider
end

function P:GetSort()
    local saved = ns.db.professionRecipeSort
    for _, option in ipairs(sorts) do
        if saved == option[1] then return saved end
    end
    return "default"
end

function P:Refresh()
    if not self.list:IsVisible() or InCombatLockdown() then return end
    self.chanceMultiplier = workingOvertimeMultiplier()
    local skill, capped = skillContext()
    self.gamepad = ns.OwnMenus and ns.OwnMenus() or false
    local box, mode = self.list.ScrollBox, self.gamepad and "default" or self:GetSort()
    self.sortButton:SetEnabled(not self.gamepad)
    local provider = box:GetDataProvider()
    local hideCategories = not self.gamepad and ns.db.professionHideCategories == true
    local changed = false
    local flat = self.flatLayout
    if flat and (flat.provider ~= provider or not hideCategories) then
        local restored = self:RestoreCategories()
        changed = restored == provider
        if not changed then restored:Invalidate() end
    end
    if provider and provider.GetRootNode then
        local root = provider:GetRootNode()
        if hideCategories then
            if not self.flatLayout then
                self:HideCategories(provider)
                changed = true
            end
            changed = sortGroup(root, self.flatLayout.positions, mode, skill, capped) or changed
        elseif mode ~= "default" or self.sortedProvider == provider then
            self.sortedProvider = mode ~= "default" and provider or nil
            changed = sortGroup(root, originalPosition, mode, skill, capped) or changed
        end
        if changed then provider:Invalidate() end
    end
    if not ns:Loaded("SkillUpForever") then
        box:ForEachFrame(function(row, node) paintRow(row, node, skill, capped) end)
    end
end

function P:QueueRefresh()
    if not self.list or self.refreshPending then return end
    self.refreshPending = true
    C_Timer.After(0, function()
        self.refreshPending = nil
        self:Refresh()
    end)
end

function P:Attach()
    if self.list or InCombatLockdown() then return end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local list = page and page.RecipeList
    if not (list and list.SearchBox and list.FilterDropdown and list.ScrollBox) then return end
    self.list = list

    local sort = CreateFrame("Button", nil, list, "UIPanelButtonTemplate")
    self.sortButton = sort
    sort:SetSize(54, 22)
    sort:SetPoint("RIGHT", list.FilterDropdown, "LEFT", -4, 0)
    sort:SetText("Sort")
    list.SearchBox:SetPoint("RIGHT", sort, "LEFT", -4, 0)
    sort:SetScript("OnClick", function(button)
        ns.ContextMenu(button, function(_, root)
            root:CreateTitle("Sort recipes")
            for _, option in ipairs(sorts) do
                root:CreateRadio(option[2], function(mode) return self:GetSort() == mode end, function(mode)
                    ns.db.professionRecipeSort = mode
                    self:QueueRefresh()
                end, option[1])
            end
            root:CreateDivider()
            root:CreateCheckbox("Hide categories", function() return ns.db.professionHideCategories == true end, function()
                ns.db.professionHideCategories = ns.db.professionHideCategories ~= true
                self:QueueRefresh()
            end)
        end)
    end)

    local box = list.ScrollBox
    hooksecurefunc(box, "SetDataProvider", function() self:QueueRefresh() end)
    list:HookScript("OnShow", function() self:QueueRefresh() end)
    page:HookScript("OnHide", function()
        local provider = self:RestoreCategories()
        if provider then
            -- The game's OnHide already ran, so save collapse state from the restored tree.
            if box:GetDataProvider() == provider then page:StoreCollapses(box) end
            provider:Invalidate()
        end
    end)
    ScrollUtil.AddInitializedFrameCallback(box, function(_, row, node)
        if not InCombatLockdown() and not ns:Loaded("SkillUpForever") then
            local skill, capped = skillContext()
            paintRow(row, node, skill, capped)
        end
    end, self)
    EventRegistry:RegisterCallback("Professions.RecipeListOnEnter", function(_, row, data)
        local label = rowLabels[row]
        if not label or not label:IsShown() or ns:Loaded("SkillUpForever") then return end
        local info = data and currentRecipe(data.recipeInfo)
        if not info then return end
        if not GameTooltip:IsOwned(row.Label) then
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetText(info.name)
        end
        GameTooltip:AddDoubleLine("Skill-up chance (est.)", label:GetText())
        GameTooltip:Show()
    end, self)
    local form = page.SchematicForm
    if form and form.OutputIcon then
        ns.Theme:RegisterItemTooltip(function(tooltip, _, header)
            if tooltip ~= GameTooltip or not tooltip:IsOwned(form.OutputIcon) or ns:Loaded("SkillUpForever") then return end
            local info = currentRecipe(form:GetRecipeInfo())
            if not info then return end
            local skill, capped = skillContext()
            local chance = skillUpChance(info, skill, capped)
            if not chance then return end
            header()
            tooltip:AddDoubleLine("Skill-up chance (est.)", ("%d%%"):format(chance))
        end)
    end
    self:QueueRefresh()
end

function P:Start()
    if not Trade or self.listener then return end
    local listener = CreateFrame("Frame")
    self.listener = listener
    listener:RegisterEvent("ADDON_LOADED")
    listener:RegisterEvent("BAG_UPDATE_DELAYED")
    listener:RegisterEvent("SKILL_LINES_CHANGED")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    listener:RegisterEvent("CVAR_UPDATE")
    pcall(listener.RegisterEvent, listener, "TRAIT_CONFIG_UPDATED")
    pcall(listener.RegisterEvent, listener, "GAME_PAD_ACTIVE_CHANGED")
    listener:SetScript("OnEvent", function(_, event, name)
        if event == "ADDON_LOADED" and name ~= "Blizzard_Professions" then return end
        if event == "CVAR_UPDATE" and (ns.OwnMenus and ns.OwnMenus() or false) == self.gamepad then return end
        self:Attach()
        self:QueueRefresh()
    end)
    self:Attach()
end
