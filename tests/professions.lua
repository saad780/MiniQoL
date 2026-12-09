local root = ...
local pending = {}
C_Timer = { After = function(_, callback) table.insert(pending, callback) end }
local function update()
    local callbacks = pending
    pending = {}
    for _, callback in ipairs(callbacks) do callback() end
end

local combat, skillUpLoaded, gamepad = false, false, false
function InCombatLockdown() return combat end
local function noop() end
local function widget()
    local frame = { scripts = {}, width = 260, shown = true }
    function frame:RegisterEvent() end
    function frame:SetScript(event, fn) self.scripts[event] = fn end
    frame.HookScript = frame.SetScript
    function frame:IsVisible() return self.shown end
    frame.IsShown = frame.IsVisible
    function frame:SetShown(shown) self.shown = shown end
    function frame:SetEnabled(enabled) self.enabled = enabled end
    function frame:SetSize(width) self.width = width end
    frame.SetWidth = frame.SetSize
    function frame:GetWidth() return self.width end
    function frame:SetText(text) self.text = text end
    function frame:GetText() return self.text end
    function frame:SetFormattedText(fmt, ...) self.text = fmt:format(...) end
    function frame:GetStringWidth() return #(self.text or "") * 6 end
    frame.GetUnboundedStringWidth = frame.GetStringWidth
    frame.ClearAllPoints, frame.SetPoint, frame.SetTextColor = noop, noop, noop
    function frame:CreateFontString() self.annotation = widget(); return self.annotation end
    return frame
end

local sortButton
function CreateFrame(kind)
    local frame = widget()
    if kind == "Button" then sortButton = frame end
    return frame
end
function hooksecurefunc(owner, method, hook)
    local original = owner[method]
    owner[method] = function(...) original(...); hook(...) end
end

local recipeEntered
EventRegistry = { RegisterCallback = function(_, event, fn, owner)
    assert(event == "Professions.RecipeListOnEnter")
    recipeEntered = function(...) fn(owner, ...) end
end }
GameTooltip = widget()
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetOwner(owner) self.owner = owner end
function GameTooltip:AddDoubleLine(label, value) self.chance = { label, value } end
function GameTooltip:Show() self:SetShown(true) end

local d = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 }
Enum = { TradeskillRelativeDifficulty = d }
local info = { skillLevel = 55, skillModifier = 5, maxSkillLevel = 100 }
local recipes = {
    [2149] = { recipeID = 2149, name = "Bronze", learned = true, canSkillUp = true, relativeDifficulty = d.Medium },
    [2152] = { recipeID = 2152, name = "Alpha", learned = true, canSkillUp = true, relativeDifficulty = d.Optimal },
    [2153] = { recipeID = 2153, name = "Hidden", learned = false, relativeDifficulty = d.Medium },
    [2158] = { recipeID = 2158, name = "Alder", learned = true, canSkillUp = false, relativeDifficulty = d.Trivial },
}
local craftable = { [2149] = 3, [2152] = 5, [2153] = 0, [2158] = 7 }
C_TradeSkillUI = {
    GetRecipeInfo = function(id) return recipes[id] end,
    GetCraftableCount = function(id) return craftable[id] end,
}
Professions = {
    InLocalCraftingMode = function() return true end,
    GetProfessionInfo = function() return info end,
    GetHighestLearnedRecipe = function(recipe) return recipe.learned and recipe end,
}

local box = { visibleRows = {} }
function box:SetDataProvider(provider) self.provider = provider end
function box:GetDataProvider() return self.provider end
function box:ForEachFrame(fn)
    for _, pair in ipairs(self.visibleRows) do fn(pair[1], pair[2]) end
end
ScrollUtil = { AddInitializedFrameCallback = function(_, fn, owner)
    box.initializeRow = function(row, node) fn(owner, row, node) end
end }
local list = widget()
list.ScrollBox, list.SearchBox, list.FilterDropdown = box, widget(), widget()

local choices, hideCategories, itemTooltip = {}, nil, nil
local ns = {
    db = {},
    OwnMenus = function() return gamepad end,
    Loaded = function(_, name) return name == "SkillUpForever" and skillUpLoaded end,
    Theme = { GOLD = { 1, 0.8, 0 }, MUTED = { 0.5, 0.5, 0.5 }, Color = unpack,
        RegisterItemTooltip = function(_, fn) itemTooltip = fn end },
    ContextMenu = function(button, open)
        open(button, {
            CreateTitle = noop,
            CreateDivider = noop,
            CreateRadio = function(_, _, checked, select, mode)
                choices[mode] = function() select(mode); assert(checked(mode)) end
            end,
            CreateCheckbox = function(_, label, checked, select)
                assert(label == "Hide categories")
                hideCategories = function()
                    local before = checked()
                    select()
                    assert(checked() ~= before)
                end
            end,
        })
    end,
}
assert(loadfile(root .. "/Professions/Thresholds.lua"))("MiniQoL", ns)
assert(loadfile(root .. "/Professions/RecipeList.lua"))("MiniQoL", ns)
ns.Professions:Start()
assert(not sortButton, "the professions UI loads on demand")
local form = { OutputIcon = widget(), GetRecipeInfo = function() return recipes[2149] end }
local page = widget()
page.RecipeList, page.SchematicForm = list, form
ProfessionsFrame = { CraftingPage = page }
local events = ns.Professions.listener
events.scripts.OnEvent(events, "ADDON_LOADED", "Blizzard_Professions")
assert(sortButton:GetText() == "Sort")
sortButton.scripts.OnClick(sortButton)

local function node(data, children)
    local parent = { nodes = children or {}, GetData = function() return data end,
        GetNodes = function(self) return self.nodes end, GetParent = function(self) return self.parent end }
    for _, child in ipairs(parent.nodes) do child.parent = parent end
    return parent
end
local bronze = node({ recipeInfo = recipes[2149] })
local alpha = node({ recipeInfo = recipes[2152] })
local unknown = node({ recipeInfo = recipes[2153] })
local divider = node({ isDivider = true })
local children = { bronze, divider, alpha, unknown }
local group = node({ categoryInfo = { name = "Group" } }, children)
local alder = node({ recipeInfo = recipes[2158] })
local second = node({ categoryInfo = { name = "Second" } }, { alder })
second.collapsed = true
local favorite = node({ recipeInfo = { recipeID = 2149, name = "Bronze", favoritesInstance = true } })
local favoriteGroup = node({ categoryInfo = { name = "Favorites" } }, { favorite })
local tree = node(nil, { favoriteGroup, group, second })
local selectedNode, invalidations = bronze, 0
list.selectionBehavior = { GetFirstSelectedElementData = function() return selectedNode end }
local function providerFor(rootNode)
    return { GetRootNode = function() return rootNode end, Invalidate = function() invalidations = invalidations + 1 end }
end
local storedCollapses
function page:StoreCollapses(scrollbox)
    local rootNode = scrollbox:GetDataProvider():GetRootNode()
    storedCollapses = rootNode:GetNodes()[3] and rootNode:GetNodes()[3].collapsed
end
box:SetDataProvider(providerFor(tree))
local row = widget()
row.Label, row.Count, row.SkillUps, row.LockedIcon = widget(), widget(), widget(), widget()
row.Label:SetText("Bronze")
row.SkillUps:SetWidth(26)
row.LockedIcon:SetShown(false)
row.Count:SetText("[3]")
box.visibleRows[1] = { row, bronze }
box.initializeRow(row, bronze)
assert(row.annotation:GetText() == "33%", "the estimate uses both the bundled thresholds and effective skill")
recipeEntered(row, bronze:GetData())
assert(GameTooltip.chance[2] == "33%", "hover displays the same estimate")
local headerDrawn = false
GameTooltip:SetOwner(form.OutputIcon)
itemTooltip(GameTooltip, nil, function() headerDrawn = true end)
assert(headerDrawn and GameTooltip.chance[2] == "33%", "the selected result item shows its chance")

local rank = 5
C_Traits = { GetConfigIDByTreeID = function(tree) assert(tree == 1187); return 1 end,
    GetNodeInfo = function(config, node) assert(config == 1 and node == 110290); return { activeRank = rank } end }
ns.db.professionWorkingOvertime = true
events.scripts.OnEvent(events, "TRAIT_CONFIG_UPDATED")
update()
assert(row.annotation:GetText() == "40%", "Working Overtime multiplies the unrounded base chance")
rank = 2
events.scripts.OnEvent(events, "TRAIT_CONFIG_UPDATED")
update()
assert(row.annotation:GetText() == "36%", "the estimate follows the current rank")
ns.db.professionWorkingOvertime = false
ns.Professions:QueueRefresh()
update()
assert(row.annotation:GetText() == "33%", "disabling the estimate restores the base chance")

choices.name()
update()
assert(children[1] == alpha and children[2] == divider and children[3] == bronze, "name sorts recipes only")
choices.default()
update()
assert(children[1] == selectedNode and children[3] == alpha, "game order restores the original nodes")
choices.name()
hideCategories()
update()
local flat = tree:GetNodes()
assert(#flat == 4 and flat[1] == alder and flat[2] == alpha and flat[3] == bronze and flat[4] == unknown,
    "the flat list sorts across categories, includes collapsed recipes, and shows favorites only once")
assert(selectedNode == flat[3] and alder:GetParent() == tree, "flattened rows keep the selection and share the root indent")
gamepad = true
events.scripts.OnEvent(events, "GAME_PAD_ACTIVE_CHANGED")
update()
assert(sortButton.enabled == false and tree:GetNodes()[2] == group and group:GetNodes()[1] == bronze,
    "gamepad mode restores game order and categories")
gamepad = false
events.scripts.OnEvent(events, "GAME_PAD_ACTIVE_CHANGED")
update()
flat = tree:GetNodes()
assert(sortButton.enabled and flat[1] == alder, "leaving gamepad mode restores the saved sorting and layout")
choices.default()
update()
assert(flat[1] == bronze and flat[2] == alpha and flat[3] == unknown and flat[4] == alder, "game order works in the flat view")
hideCategories()
update()
assert(tree:GetNodes()[2] == group and second.collapsed and alder:GetParent() == second and group:GetNodes()[2] == divider,
    "unchecking the box restores the exact category tree and its collapse state")

selectedNode = favorite
hideCategories()
update()
assert(tree:GetNodes()[1] == favorite, "a selected favorite stays selected in the flat view")
page.scripts.OnHide(page)
assert(storedCollapses and tree:GetNodes()[1] == favoriteGroup, "closing the page saves collapse state from its original tree")
list.scripts.OnShow(list)
update()
assert(tree:GetNodes()[1] == favorite, "the saved checkbox applies again when the page reopens")
local filteredGroup = node({ categoryInfo = { name = "Filtered" } }, { node({ recipeInfo = recipes[2152] }) })
local filteredTree = node(nil, { filteredGroup })
box:SetDataProvider(providerFor(filteredTree))
update()
assert(tree:GetNodes()[1] == favoriteGroup and #filteredTree:GetNodes() == 1
    and filteredTree:GetNodes()[1]:GetData().recipeInfo.recipeID == 2152, "the flat view follows the game's filtered provider")
hideCategories()
selectedNode = bronze
box:SetDataProvider(providerFor(tree))
update()
assert(filteredTree:GetNodes()[1] == filteredGroup, "changing providers restores the previous tree")
choices.chance()
update()
assert(children[1] == alpha and children[4] == unknown, "certain skill-ups come before partial or unknown chances")
choices.craftable()
update()
craftable[2149] = 9
events.scripts.OnEvent(events, "BAG_UPDATE_DELAYED")
update()
assert(children[1] == bronze, "the craftable order follows reagent changes")
local before = invalidations
combat = true
choices.name()
update()
assert(invalidations == before, "sorting defers until combat ends")
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
update()
assert(children[1] == alpha)
info.skillLevel = info.maxSkillLevel
events.scripts.OnEvent(events, "SKILL_LINES_CHANGED")
update()
assert(row.annotation:GetText() == "0%", "a capped profession cannot gain skill")
box.initializeRow(row, unknown)
assert(not row.annotation:IsShown(), "a recycled row does not show the previous recipe's estimate")

local sharedRow = widget()
skillUpLoaded = true
box.initializeRow(sharedRow, alpha)
assert(not sharedRow.annotation, "SkillUp's own row annotation takes precedence when it is loaded")
print("Professions: skill-up chances, inline sorting, flat lists, collapse state, filters and recycled rows passed")
