local ADDON_NAME, ns = ...
MiniQoL = ns
ns.name = ADDON_NAME
ns.version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "dev"
ns.features = {}
-- Mini QoL's own art: the logo and the Quick Bar's glyphs.
ns.media = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
ns.logo = ns.media .. "Logo"

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------
-- Every feature set is a module with one switch and one page. A module comes
-- in one of three kinds, which only decides how its switch takes effect:
--   runtime  a bundled addon the runtime loads at startup (switch: reload)
--   switch   a built-in whose own setting turns it on and off live
--   key      a built-in started at login only while switched on (reload)
-- Internal names (Wayfinder, Gearwise...) stay as they were, so saved
-- settings and module switches carry over untouched.
-- The last group is Mini QoL's own: the sidebar keeps it at the foot, by Settings.
ns.groups = { "World", "Character", "Bags & mail", "Mini QoL" }
ns.footGroup = "Mini QoL"
ns.modules = {
    { id = "maps", label = "Maps", group = "World", runtime = "Wayfinder",
      icon = "Interface\\Icons\\INV_Misc_Map_01",
      summary = "World map, minimap icons, waypoints and routes",
      description = "A world map that zooms into minimap detail, service icons on the map and minimap, and a waypoint arrow that walks you there.",
      tabs = {
          { label = "Map", groups = { "Map view", "Minimap", "Zone map (Shift+M)" } },
          { label = "Waypoints", groups = { "Waypoints", "Group waypoint" } },
          { label = "Quest route", groups = { "Zone quest route" } },
          { label = "Icons", groups = { "Where icons show", "Service icons" } },
          { label = "Discovery", groups = { "Discovery", "Map data" } },
      } },
    { id = "explore", label = "Explore", group = "World", key = "Explorer",
      icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
      summary = "Nearby upgrades, world search, zone routes and leveling advice",
      description = "Find gear, NPCs and places, plan a zone quest route, or compare your next leveling options.",
      -- Its files load straight away when switched on, rather than at login.
      running = function() return ns.Explorer ~= nil and ns.Explorer.loaded == true end,
      start = function() if ns.Explorer and ns.Explorer.Leveling then ns.Explorer.Leveling:Start() end end,
      -- Tools rather than settings: each tab draws itself.
      tabs = {
          { id = "nearby", label = "Nearby upgrades", render = function(y) return ns.Explorer:RenderNearby(y) end },
          { id = "worldsearch", label = "World search", render = function(y) return ns.Explorer:RenderSearch(y) end },
          { id = "prep", label = "Zone planner", render = function(y) return ns.Explorer.Prep:Render(y) end },
          { id = "leveling", label = "Next Up", render = function(y) return ns.Explorer.Leveling:Render(y) end },
      } },
    { id = "worldcodex", label = "World Codex", group = "World", key = "WorldCodex",
      icon = "Interface\\Icons\\INV_Misc_Book_09",
      summary = "Search quests, items, creatures, places, recipes and character records",
      description = "Press ` or type /mqol codex. Explore, QuestieDB and a bundled Forever reference supply world data. Recipes include reagents and learning sources, and Character searches your spellbook, achievements, keybindings and recorded inventory.",
      start = function() if ns.WorldCodex then ns.WorldCodex:Start() end end },
    { id = "dialogue", label = "Dialogue", group = "World", switch = "dialogue.enabled",
      icon = "Interface\\Icons\\INV_Scroll_03",
      summary = "A new NPC chat and quest window, with number keys",
      description = "Talks to NPCs in a parchment window of Mini QoL's own instead of the game's. Press 1-9 and 0 to pick options and rewards, Space to accept, continue or complete a quest, and Escape to leave.",
      start = function()
          if ns.Dialogue then ns.Dialogue:Initialize() end
          if ns.DialogueWindow then ns.DialogueWindow:Initialize() end
      end },
    { id = "experience", label = "Experience", group = "World", runtime = "XPCounter",
      icon = "Interface\\Icons\\XP_Icon",
      summary = "XP and reputation gains, kills to level",
      description = "Reports each XP and reputation gain in chat with kill and time estimates to the next level, with optional floating text." },
    { id = "fishing", label = "Fishing", group = "World", key = "Fishing",
      icon = "Interface\\Icons\\Trade_Fishing",
      summary = "Louder splash, one-key casting, catch log",
      description = "A louder splash, one-key casting, lures, an outfit swap and a record of everything you catch.",
      start = function() if ns.Fishing then ns.Fishing:Start() end end,
      register = function() if ns.Fishing and ns.Fishing.RegisterPage then ns.Fishing:RegisterPage() end end,
      tabs = {
          { label = "Casting", groups = { "Casting", "Splash" } },
          { label = "Outfit", groups = { "Fishing outfit", "Swapping" } },
          { label = "Record", groups = { "Fishing window", "Catch record" } },
      } },
    { id = "gear", label = "Gear", group = "Character", runtime = "Gearwise",
      icon = "Interface\\Icons\\INV_Chest_Chain_04",
      summary = "Upgrade arrows, loot prompts, item scores",
      description = "Scores every item for your build: arrows on upgrades in your bags, quest reward advice, a prompt when you loot something better.",
      tabs = {
          { label = "Advice", groups = { "Find gear", "Build", "Advice", "Bag review" } },
          { label = "Stat values", groups = { "Stat values" } },
      } },
    { id = "altgear", label = "Alt Gear", group = "Character", switch = "altGear.enabled",
      icon = "Interface\\Icons\\INV_Misc_GroupNeedMore",
      summary = "Your alts' gear on the character sheet",
      description = "Writes down what each of your characters wears, so you can look at any of them from the Alts button on the character sheet.",
      start = function() if ns.AltGear then ns.AltGear:Start() end end },
    { id = "professions", label = "Professions", group = "Character", key = "Professions",
      icon = "Interface\\Icons\\Trade_BlackSmithing",
      summary = "Skill-up chances and recipe sorting",
      description = "Shows the chance to gain skill from learned recipes and adds sorting controls to the Professions recipe list.",
      start = function() if ns.Professions then ns.Professions:Start() end end },
    { id = "regen", label = "Regen", group = "Character", switch = "regen.enabled",
      icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
      summary = "Times every health and power tick",
      description = "A slim bar under your player frame that times the five-second rule and every health and power tick.",
      start = function() if ns.Regen then ns.Regen:Start() end end,
      tabs = {
          { label = "Bar", groups = { "Regen bar" } },
          { label = "Look and size", groups = { "Look", "Size and position" } },
      } },
    { id = "speed", label = "Movement Speed", group = "Character", switch = "speed.enabled",
      icon = "Interface\\Icons\\Ability_Rogue_Sprint",
      summary = "A movable movement speed percentage",
      description = "Shows your current movement speed as a percentage of normal running speed.",
      start = function() if ns.MovementSpeed then ns.MovementSpeed:Start() end end },
    { id = "vendor", label = "Vendor", group = "Bags & mail", runtime = "Peddler",
      icon = "Interface\\Icons\\INV_Misc_Coin_01",
      summary = "Sells junk and marked items at vendors",
      description = "Marks junk and unwanted gear for sale, then sells it all when you talk to a vendor. Mark anything else by hand." },
    { id = "auctions", label = "Auction House", group = "Bags & mail", key = "Auctions",
      icon = "Interface\\Icons\\INV_Misc_Coin_02",
      summary = "Shopping lists, undercut pricing and an undercut scan",
      description = "Adds QoL Buy, QoL Sell and QoL Cancel tabs, refreshes auction prices when you visit the auction house, and shows auction and vendor prices in item tooltips.",
      start = function() if ns.Auctions then ns.Auctions:Start() end end },
    { id = "mail", label = "Mail", group = "Bags & mail", key = "Mail",
      icon = "Interface\\Icons\\INV_Letter_15",
      summary = "New mail alerts and a send-to list",
      description = "Says who new mail is from, marks each auction that sells, and lists your alts and recent contacts beside Send Mail.",
      start = function() if ns.Mail then ns.Mail:Start() end end,
      register = function() if ns.Mail and ns.Mail.RegisterPage then ns.Mail:RegisterPage() end end },
    { id = "altmail", label = "Alt Mail", group = "Bags & mail", key = "AltMail",
      icon = "Interface\\Icons\\INV_Misc_Bag_08",
      summary = "Mark bag stacks and mail them to alts",
      description = "Mark stacks in your bags for one of two alts with a key press, then send them at the next mailbox, by hand or automatically.",
      -- Its files load straight away when switched on, rather than at login.
      running = function() return ns.AltMail ~= nil and ns.AltMail.loaded == true end },
    { id = "quickbar", label = "Quick Bar", group = "Mini QoL", switch = "quickbar.enabled",
      icon = ns.media .. "QuickBar",
      summary = "Buttons on your screen for Mini QoL's tools",
      description = "A small bar you place anywhere on screen, with buttons for Mini QoL, Target Finder, the Zone planner, World search and Nearby upgrades.",
      start = function() if ns.QuickBar then ns.QuickBar:Start() end end },
}

-- The panel's pages: the overview, one per module, and the panel's own.
ns.pages = { { id = "home", label = "Overview", icon = ns.logo,
    description = "Every module at a glance. Switch any of them on or off, or click one for its settings." } }
for _, module in ipairs(ns.modules) do ns.pages[#ns.pages + 1] = module end
ns.pages[#ns.pages + 1] = { id = "settings", label = "Settings", icon = "Interface\\Icons\\INV_Misc_Wrench_01",
    description = "The panel and its minimap button, plus credits for everything bundled." }

-- Page ids before modules had their own names, for the page a profile remembers.
local RENAMED = { bags = "gear", selling = "vendor", quests = "experience", sound = "dialogue",
    alts = "altgear", miniqol = "settings" }
ns.renamedPages = RENAMED
function ns:Print(message)
    print("|cffe9c46aMini QoL|r: " .. tostring(message))
end

function ns:Initialize()
    MiniQoLDB = type(MiniQoLDB) == "table" and MiniQoLDB or {}
    self.db = MiniQoLDB
    if type(self.db.minimap) ~= "table" then self.db.minimap = {} end
    if type(self.db.minimap.angle) ~= "number" then self.db.minimap.angle = 220 end
    if type(self.db.favorites) ~= "table" then self.db.favorites = {} end
    self.db.page = RENAMED[self.db.page] or self.db.page or "home"
    if type(self.db.modules) ~= "table" then self.db.modules = {} end
    if type(self.db.tabs) ~= "table" then self.db.tabs = {} end
    if type(self.db.dialogue) ~= "table" then self.db.dialogue = {} end
    for key, default in pairs({ enabled = true, hints = true, advance = true, window = true, look = "parchment", scale = 1 }) do
        if self.db.dialogue[key] == nil then self.db.dialogue[key] = default end
    end
    -- A reload already applied changes requested in the previous session.
    self.reloadPending, self.settingWaits = false, false
end

local questieRequest, questieDB
function ns:QuestieData()
    local request = GetLibQuestieDB
    if type(request) ~= "function" then return end
    if questieRequest ~= request then
        questieRequest = request
        local ok, library = pcall(request, 6, self.name)
        questieDB = ok and library or nil
    end
    return questieDB
end

function ns:QuestieFieldReader(entity, fallback)
    local library = self:QuestieData()
    local reader = library and library[entity]
    local get = reader and reader.Get
    if type(get) ~= "function" then return fallback end
    return function(id, field)
        local ok, value = pcall(get, id, field)
        if ok and value ~= nil then return value end
        if fallback then return fallback(id, field) end
    end
end

function ns:Loaded(name)
    local api = MiniQoLRuntime and MiniQoLRuntime.api or C_AddOns
    return api.IsAddOnLoaded(name) and true or false
end

function ns:Refresh()
    if self.panel and self.panel:IsShown() then self:Render() end
end

function ns:RegisterFeature(feature)
    assert(feature.id and feature.label and feature.page, "Incomplete Mini QoL feature")
    self.features[#self.features + 1] = feature
end

function ns:Available(feature)
    return not not ((not feature.addon or self:Loaded(feature.addon))
        and (not feature.available or feature.available()))
end

function ns:Read(feature)
    if not self:Available(feature) then return nil end
    local ok, value = pcall(feature.get)
    if ok then return value end
    self.lastError = tostring(value)
end

-- `later` leaves the panel unpainted, for a caller that repaints it itself
-- once it is done (a slider, when its thumb is let go).
function ns:Write(feature, value, later)
    if not self:Available(feature) then return false end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("Change settings after combat.")
        return false
    end
    local ok, reason = pcall(feature.set, value)
    if not ok then
        self.lastError = tostring(reason)
        self:Print("Could not change " .. feature.label .. ". " .. self.lastError)
        return false
    end
    -- A setting that applies after a reload keeps the panel asking for one.
    if feature.reload then self.reloadPending, self.settingWaits = true, true end
    if not later then self:Refresh() end
    return true
end

-- Action features do something rather than hold a value.
function ns:Run(feature)
    if not self:Available(feature) then return false end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("Try that after combat.")
        return false
    end
    local ok, reason = pcall(feature.run)
    if not ok then
        self.lastError = tostring(reason)
        self:Print("Could not run " .. feature.label .. ". " .. self.lastError)
        return false
    end
    -- A setting that applies after a reload keeps the panel asking for one.
    if feature.reload then self.reloadPending, self.settingWaits = true, true end
    self:Refresh()
    return true
end

-- Call the addon's registered command directly. No macros or chat submission.
function ns:Command(command, argument)
    local wanted = command:lower()
    for key, handler in pairs(SlashCmdList) do
        if type(handler) == "function" then
            local index = 1
            while _G["SLASH_" .. key .. index] do
                if _G["SLASH_" .. key .. index]:lower() == wanted then
                    handler(argument or "")
                    return true
                end
                index = index + 1
            end
        end
    end
    return false
end

function ns:Page(id)
    for _, page in ipairs(self.pages) do if page.id == id then return page end end
end

-- By page id, saved key or runtime name.
function ns:Module(id)
    for _, module in ipairs(self.modules) do
        if module.id == id or module.key == id or module.runtime == id then return module end
    end
end

-- The saved switch of a built-in started at login. Safe to ask while files
-- are still loading, which is when Alt Mail asks.
function ns:ModuleOn(key)
    local saved = self.db and self.db.modules
    return not saved or saved[key] ~= false
end

function ns:SwitchFeature(module)
    if not module.switch then return nil end
    if not module.switchFeature then
        for _, feature in ipairs(self.features) do
            if feature.id == module.switch then module.switchFeature = feature; break end
        end
    end
    return module.switchFeature
end

-- Whether the player wants the module on.
function ns:ModuleWanted(module)
    if module.runtime then
        local runtime = MiniQoLRuntime
        return runtime ~= nil and runtime.modules[module.runtime] ~= nil
            and runtime:Enabled(module.runtime) and true or false
    elseif module.switch then
        local feature = self:SwitchFeature(module)
        return feature ~= nil and self:Read(feature) == true
    end
    return self:ModuleOn(module.key)
end

-- Whether it is running in this session.
function ns:ModuleRunning(module)
    if module.runtime then return self:Loaded(module.runtime) end
    if module.switch then return self:ModuleWanted(module) end
    if module.running then return module.running() and true or false end
    return module.started == true
end

-- Whether its switch can be used at all: a module missing from the build, or
-- a built-in that has not started yet, cannot be switched.
function ns:ModuleAvailable(module)
    if module.runtime then
        local runtime = MiniQoLRuntime
        return runtime ~= nil and runtime.modules[module.runtime] ~= nil
    elseif module.switch then
        local feature = self:SwitchFeature(module)
        return feature ~= nil and self:Available(feature)
    end
    return self.db ~= nil
end

-- "on", "off", or on its way to either at the next reload.
function ns:ModuleState(module)
    local wanted, running = self:ModuleWanted(module), self:ModuleRunning(module)
    if wanted == running then return wanted and "on" or "off" end
    return wanted and "starting" or "stopping"
end

function ns:PendingModules()
    local list = {}
    for _, module in ipairs(self.modules) do
        local state = self:ModuleState(module)
        if state == "starting" or state == "stopping" then list[#list + 1] = module end
    end
    return list
end

-- Runtime modules that need each other are switched together.
function ns:SetModuleEnabled(name, enabled)
    if InCombatLockdown() then self:Print("Change modules after combat."); return end
    local runtime = MiniQoLRuntime
    if not runtime then return end
    local visited = {}
    local function change(id, value)
        if visited[id] then return end
        visited[id] = true
        if value then
            for _, dependency in ipairs(runtime.modules[id].dependencies) do
                if runtime.modules[dependency] then change(dependency, true) end
            end
            runtime.api.EnableAddOn(id)
        else
            for other, module in pairs(runtime.modules) do
                for _, dependency in ipairs(module.dependencies) do
                    if dependency == id then change(other, false); break end
                end
            end
            runtime.api.DisableAddOn(id)
        end
    end
    change(name, enabled)
    self:Refresh()
end

function ns:SetModule(module, value)
    value = value and true or false
    if not self:ModuleAvailable(module) then return false end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("Change modules after combat.")
        return false
    end
    if module.runtime then
        self:SetModuleEnabled(module.runtime, value)
        return true
    elseif module.switch then
        return self:Write(self:SwitchFeature(module), value)
    end
    self.db.modules[module.key] = value
    self:Refresh()
    return true
end

-- Built-ins start once the saved variables exist. A module switched off
-- still lists its settings, greyed out, so its page shows what it offers.
function ns:StartModules()
    for _, module in ipairs(self.modules) do
        if module.start then
            if module.key and not self:ModuleOn(module.key) then
                if module.register then module.register() end
            else
                module.start()
                module.started = true
            end
        end
    end
end

-- A module's own credits, for the page footer.
function ns:ModuleSource(module)
    local runtime = MiniQoLRuntime
    local info = module.runtime and runtime and runtime.modules[module.runtime]
    if not info then return nil end
    local meta = info.metadata or {}
    local title = (meta.Title or module.runtime):gsub("%s*%-%s*WoW Forever$", "")
    return title, meta.Version, meta.Author
end

function ns:Matches(query, ...)
    if query == "" then return true end
    local parts = { ... }
    local haystack = table.concat(parts, " "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    for word in query:lower():gmatch("%S+") do
        if not haystack:find(word, 1, true) then return false end
    end
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON_NAME then
        ns:Initialize()
    elseif event == "PLAYER_LOGIN" then
        if not ns.db then ns:Initialize() end
        ns:CreateMinimapButton()
        ns:RegisterSettings()
        -- The character registry is shared (Alt Gear, Mail, Explore), so it
        -- starts first, whichever modules are on.
        if ns.Characters then ns.Characters:Start() end
        ns:StartModules()
        if ns.Tips then ns.Tips.OnLogin() end
    end
end)

SLASH_MINIQOL1, SLASH_MINIQOL2 = "/mqol", "/miniqol"
SlashCmdList.MINIQOL = function(input)
    input = (input or ""):match("^%s*(.-)%s*$")
    local command, rest = input:match("^(%S*)%s*(.-)$")
    command = command:lower()
    if command == "fish" then
        rest = rest:lower()
        -- The whole point is one action: into the fishing outfit, then back.
        if not ns.Fishing or not ns.Fishing.db then return end
        if rest == "show" then ns.Fishing:ToggleBar()
        elseif rest == "gear" or rest == "outfit" then ns.Fishing:ToggleOutfit()
        elseif rest == "bar" then ns.Fishing:Set("bar", not ns.Fishing:Get("bar"))
        else ns.Fishing:ToggleGear() end
    elseif command == "regen" then
        if ns.Regen and ns.Regen.db then ns.Regen:Report() end
    elseif command == "tip" then
        if ns.Tips then ns.Tips.ShowNext() end
    elseif command == "blocked" or command == "errors" then
        -- Which addon the game blamed for "Interface action failed", and the
        -- errors counted rather than repeated (Diagnostics.lua).
        if ns.Diagnostics then ns.Diagnostics.Print() end
    elseif command == "codex" then
        if ns.WorldCodex and ns.WorldCodex.running and ns:ModuleOn("WorldCodex") then
            if rest == "" then ns.WorldCodex:Toggle() else ns.WorldCodex:Open(rest) end
        else
            ns:ShowPage("worldcodex")
        end
    elseif command == "track" then
        if Wayfinder and Wayfinder.TargetFinder and Wayfinder.db then
            Wayfinder.TargetFinder:Open(rest)
        else
            ns:Print("Switch Maps on to use Target Finder.")
        end
    elseif command == "route" then
        if Wayfinder and Wayfinder.db and Wayfinder.QuestRoute then
            Wayfinder.QuestRoute:Command(rest:lower())
        else
            ns:Print("Switch Maps on to use the zone quest route.")
        end
    elseif command == "bar" and rest == "" then
        local module = ns:Module("quickbar")
        if ns:SetModule(module, not ns:ModuleWanted(module)) then
            ns:Print(ns:ModuleWanted(module) and "Quick Bar on. /mqol bar hides it again."
                or "Quick Bar off. /mqol bar brings it back.")
        end
    elseif (command == "prep" or command == "plan" or command == "planner" or command == "find" or command == "nearby" or command == "next")
        and not (ns.Explorer and ns.Explorer.loaded) then
        ns:Print("Switch Explore on to use that. /mqol explore opens its page.")
    elseif command == "prep" or command == "plan" or command == "planner" then
        ns.Explorer.Prep:Open(rest)
    elseif command == "find" then
        ns.Explorer:OpenSearch(rest)
    elseif command == "nearby" then
        ns:ShowPage("nearby")
    elseif command == "next" then
        ns:ShowPage("leveling")
    elseif command == "icon" and rest == "" then
        ns.db.minimap.hide = false
        ns:UpdateMinimapButton()
    elseif command == "resetpos" and rest == "" then
        ns.db.position, ns.db.minimap.angle = nil, 220
        if ns.panel then ns.panel:ClearAllPoints(); ns.panel:SetPoint("CENTER") end
        ns:UpdateMinimapButton()
    elseif input == "" then
        ns:Toggle()
    else
        -- /mqol maps, /mqol alt mail, /mqol settings: straight to that page.
        local wanted = input:lower():gsub("%s+", "")
        for _, page in ipairs(ns.pages) do
            if page.id == wanted or page.label:lower():gsub("%s+", "") == wanted then
                ns:ShowPage(page.id)
                return
            end
        end
        ns:Toggle()
    end
end
