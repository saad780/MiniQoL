local _, ns = ...
-- Settings for the bundled modules (Maps, Gear, Vendor, Experience), Dialogue,
-- Alt Mail and the panel itself, rendered by the Mini QoL panel. Each feature's
-- page is its module's id. The modules register no settings category of their
-- own, so the game's AddOns list holds a single Mini QoL entry and nothing is
-- stranded in a second window.

local function feature(spec)
    ns:RegisterFeature(spec)
end

local function checkbox(id, page, group, label, addon, get, set, tooltip, reload, available)
    feature({ id = id, page = page, group = group, label = label, addon = addon,
        kind = "check", get = get, set = set, tooltip = tooltip or label,
        reload = reload, available = available })
end

-- A button that opens a window of its own closes this panel first. Both open
-- in the middle of the screen, so leaving the panel up would cover the other.
local function handOff(open)
    if ns.panel then ns.panel:Hide() end
    open()
end

-- Slider values arrive as floats, so round before formatting rather than
-- handing a fractional number to "%d".
local function Percent(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end
local function Yards(value)
    return value == 0 and "Minimap" or ("%d yd"):format(math.floor(value + 0.5))
end

checkbox("professions.workingOvertime", "professions", "Skill-up chance", "Estimate Working Overtime", nil,
    function() return ns.db.professionWorkingOvertime == true end,
    function(value)
        ns.db.professionWorkingOvertime = value
        if ns.Professions then ns.Professions:QueueRefresh() end
    end,
    "Adjust yellow and green recipe estimates by 4% of the base chance for each rank in the Legacy talent. The lower ranks are estimated from testing at rank 5.")

---------------------------------------------------------------------------
-- Dialogue
---------------------------------------------------------------------------
-- Both halves follow every change at once: the hotkeys on the game's own
-- windows (Dialogue.lua) and Mini QoL's window in their place (DialogueWindow.lua).
local function dialogueChanged()
    if ns.Dialogue then ns.Dialogue:Refresh() end
    if ns.DialogueWindow then ns.DialogueWindow:Apply() end
end
local function dialogueOn() return ns.db.dialogue.enabled == true end
local function dialogueWindowOn() return ns.db.dialogue.enabled == true and ns.db.dialogue.window == true end

for _, item in ipairs({
    { "enabled", "Hotkeys", "Dialogue", "Use 1-9 and 0, including numpad digits, for visible NPC options and reward choices. Hotkeys yield to typing, combat, popups, settings and gamepad mode." },
    { "window", "Window", "Mini QoL dialogue window", "Talk to NPCs in Mini QoL's own window instead of the game's gossip and quest windows. It sits where the game's would, shows the NPC, the quest text and its rewards on parchment, and has its keys built in: 1-9 and 0 pick options and rewards, Space accepts, continues or completes, Escape leaves. Drag its header to move it.\n\nOff: the game's own windows, with the same number keys on top of them." },
    { "hints", "Hotkeys", "Show key hints", "Small key caps beside each option, reward and button. With the game's windows they sit outside the window, so quest text, icons and reward markers stay as they are." },
    { "advance", "Hotkeys", "Space advances quests", "Space uses the Accept, Continue or Complete Quest button. Choosing a reward and handing in the quest remain separate actions." },
}) do
    local key, group, label, tooltip = item[1], item[2], item[3], item[4]
    -- The first is the module's own switch; the others wait for it.
    feature({ id = "dialogue." .. key, page = "dialogue", group = group, label = label, kind = "check",
        get = function() return ns.db.dialogue[key] end,
        set = function(value) ns.db.dialogue[key] = value; dialogueChanged() end,
        tooltip = tooltip,
        available = key ~= "enabled" and dialogueOn or nil,
        unavailable = key ~= "enabled" and "Switch Dialogue on first." or nil })
end
feature({ id = "dialogue.look", page = "dialogue", group = "Window", label = "Look", kind = "select",
    choices = { { "parchment", "Parchment" }, { "bronze", "Bronze" } },
    get = function() return ns.db.dialogue.look end,
    set = function(value) ns.db.dialogue.look = value; dialogueChanged() end,
    available = dialogueWindowOn, unavailable = "Switch the Mini QoL dialogue window on first.",
    tooltip = "Parchment: dark ink on aged paper between bronze bars.\nBronze: the warm dark of the Mini QoL panel." })
feature({ id = "dialogue.scale", page = "dialogue", group = "Window", label = "Window size", kind = "slider",
    min = 0.8, max = 1.3, step = 0.05, format = Percent,
    get = function() return ns.db.dialogue.scale end,
    set = function(value) ns.db.dialogue.scale = math.floor(value * 100 + 0.5) / 100; dialogueChanged() end,
    available = dialogueWindowOn, unavailable = "Switch the Mini QoL dialogue window on first.",
    tooltip = "Makes the whole window, text included, larger or smaller." })
feature({ id = "dialogue.position", page = "dialogue", group = "Window", label = "Window position", kind = "action",
    button = "Reset",
    run = function() if ns.DialogueWindow then ns.DialogueWindow:ResetPosition() end end,
    available = dialogueWindowOn, unavailable = "Switch the Mini QoL dialogue window on first.",
    tooltip = "Puts the window back where the game's quest window opens, at the left of the screen." })

---------------------------------------------------------------------------
-- Maps (Wayfinder)
---------------------------------------------------------------------------
local function mapReady() return Wayfinder and Wayfinder.db and true or false end

local function wayfinder(key, group, label, tooltip, reload)
    checkbox("wayfinder." .. key, "maps", group, label, "Wayfinder",
        function() return Wayfinder:GetSetting(key) end,
        function(value) Wayfinder:SetSetting(key, value) end,
        tooltip, reload, mapReady)
end

local function wayfinderSlider(key, group, label, tooltip, minValue, maxValue, step, format)
    feature({ id = "wayfinder." .. key, page = "maps", group = group, label = label, addon = "Wayfinder",
        kind = "slider", min = minValue, max = maxValue, step = step, format = format,
        get = function() return Wayfinder:GetSetting(key) end,
        set = function(value) Wayfinder:SetSetting(key, value) end,
        tooltip = tooltip or label, available = mapReady })
end

wayfinder("continuousMap", "Map view", "Continuous world map",
    "Pan and zoom smoothly across continents, zones and cities, down to minimap terrain.", true)
wayfinder("detailEnabled", "Map view", "Zoom past the map into minimap detail",
    "Blend into the minimap's own terrain as you zoom closer. With the continuous map off, scrolling past the normal map's limit opens the separate detail view.")
feature({ id = "wayfinder.fog", page = "maps", group = "Map view", label = "Unexplored terrain",
    addon = "Wayfinder", kind = "select",
    choices = { { 1, "Hidden" }, { 2, "Darkened" }, { 3, "Shown" } },
    get = function() return Wayfinder:GetSetting("unexploredTerrain") end,
    set = function(value) Wayfinder:SetSetting("unexploredTerrain", value) end,
    available = mapReady,
    tooltip = "How unexplored areas appear.\n\nHidden: detailed terrain shows only explored areas.\nDarkened: unexplored areas are dimmed.\nShown: map art and terrain at full brightness." })
wayfinderSlider("unexploredBrightness", "Map view", "Darkened terrain brightness",
    "How bright unexplored terrain is when it is darkened.", 0.15, 0.8, 0.05, Percent)
wayfinder("shareExploration", "Map view", "Share exploration between characters",
    "Show terrain explored by any of your characters, not only this one.")
wayfinder("showLiveQuests", "Map view", "Show quest markers",
    "Mark available quests and completed quests ready to turn in, using the game's map locations.")
wayfinderSlider("detailIconScale", "Map view", "Detail view icon size", nil, 0.6, 2, 0.1, Percent)
wayfinder("indoorView", "Map view", "Indoor view",
    "Inside a building, cave or tunnel, show the rooms around you in the bottom right corner of the world map and the zone map (Shift+M), drawn from the game's own room maps. The floor shown is worked out from the stairs and doorways you take; pick another with the buttons on its left. Scroll over it to zoom.")
wayfinderSlider("revealRadius", "Map view", "Reveal radius",
    "How far around you counts as explored. Minimap uses whatever your minimap currently shows.",
    0, 300, 10, Yards)

wayfinder("showMinimapServices", "Minimap", "Add service markers to the minimap",
    "Keeps the game's own service blips and tracking checkboxes in step with the map, and adds the service types the game has no blip for, without doubling any up.")
wayfinder("nativeMinimapTurnIns", "Minimap", "Prefer Blizzard's turn-in markers",
    "Keep the game's quest turn-in tracking on the corner minimap and hide duplicate fixed turn-in pins.")

wayfinder("showArrow", "Waypoints", "Show the waypoint arrow",
    "Middle-click the map (or any icon) to set a waypoint; a floating arrow then points the way. Several can stand at once: type /way 42 65, or let an addon that speaks TomTom's language add them. Drag the arrow to move it, middle-click it to remove the one it is on, right-click it for the whole list.")
wayfinder("followWalkingRoute", "Waypoints", "Follow walking turns with the arrow",
    "Aim ahead along the walking route to your objective or next transport stop. Turn this off to point straight at that destination.")
feature({ id = "wayfinder.routeStyle", page = "maps", group = "Waypoints", label = "Route style",
    addon = "Wayfinder", kind = "select",
    choices = { { "fastest", "Direct" }, { "balanced", "Balanced" }, { "roads", "Roads Always" } },
    get = function() return Wayfinder.Navigation:GetRouteStyle() end,
    set = function(value) Wayfinder:SetSetting("routeStyle", value) end,
    available = mapReady,
    tooltip = "Direct favors the shortest walkable route. Balanced uses roads when the detour is small. Roads Always strongly favors roads and avoids steep terrain.\n\nWalking maps cover Eastern Kingdoms, Kalimdor, and Zephras Isle." })
wayfinder("antTrails", "Waypoints", "Show ant trails",
    "Follow the dots on the continuous world map and minimap to walk the route to your waypoint or the next transport stop. Outside walking map coverage, the dots lead straight to that point.")
local function antTrails() return mapReady() and Wayfinder:GetSetting("antTrails") and true or false end
feature({ id = "wayfinder.antTrailsWhere", page = "maps", group = "Waypoints", label = "Ant trails on",
    addon = "Wayfinder", kind = "select",
    choices = { { "both", "Map and minimap" }, { "map", "World map" }, { "minimap", "Minimap" } },
    get = function() return Wayfinder:GetSetting("antTrailsWhere") end,
    set = function(value) Wayfinder:SetSetting("antTrailsWhere", value) end,
    available = antTrails,
    tooltip = "Where the ant trails show. The world map's is on the continuous map." })
feature({ id = "wayfinder.antTrailColor", page = "maps", group = "Waypoints", label = "Ant trail color",
    addon = "Wayfinder", kind = "select",
    choices = { { "cyan", "Arrow cyan" }, { "gold", "Gold" }, { "green", "Green" }, { "white", "White" } },
    get = function() return Wayfinder:GetSetting("antTrailColor") end,
    set = function(value) Wayfinder:SetSetting("antTrailColor", value) end,
    available = antTrails,
    tooltip = "The dots' color. Each has a dark edge so it shows on any ground." })
wayfinder("travelHearth", "Waypoints", "Use Hearthstone in travel routes",
    "Suggest your ready Hearthstone when casting it and traveling from your bound inn gets you to the waypoint sooner.")
wayfinder("travelFlights", "Waypoints", "Use flight points in travel routes",
    "Guide you to the flight master and name the destination to select. If a useful departure is new, the arrow prompts you to learn it.")
wayfinder("travelTransports", "Waypoints", "Use boats, zeppelins and other transports",
    "Guide you to the departure for the next boat, zeppelin, airship, tram or portal. Travel times include the expected wait.")
wayfinder("clearOnArrival", "Waypoints", "Remove the waypoint when you arrive")
wayfinder("corpseWaypoint", "Waypoints", "Point the arrow at your corpse",
    "When you release your spirit, a waypoint is set on your corpse and the arrow points to it. Coming back to life completes it, wherever that happens, and the arrow returns to the waypoint it was on before.")
wayfinder("questMiddleClick", "Waypoints", "Middle-click a quest to follow it",
    "Middle-click a quest in the quest log, the objective tracker (its title, lines or quest icon) or Questie's tracker. The arrow then points at where its creatures or objects stand thickest for what you still need or, once it is complete, at where to hand it in. The waypoint moves on as objectives are done and goes when the quest is handed in. Middle-click the same quest again to stop. Uses Questie's quest data when Questie is loaded, otherwise the game's quest markers.")
wayfinder("questAreas", "Waypoints", "Outline a quest's area once you're in it",
    "A quest you follow by middle-click leads to the camp where its creatures or objects stand thickest, not the nearest stray one. Once you're among them, the arrow rests and the area they're spread over is outlined with the ant trail's dots on the world map and minimap: what you're after is somewhere inside it.")
feature({ id = "wayfinder.targetFinder", page = "maps", group = "Waypoints", addon = "Wayfinder",
    kind = "action", label = "Target Finder", button = "Open", available = mapReady,
    run = function() handOff(function() Wayfinder.TargetFinder:Open() end) end,
    tooltip = "Search for nearby mobs and objects with all or part of a name. Shift + middle-click a mob in the world or on its nameplate to track it, or a tracker quest to watch its targets. Ctrl-drag its list of names to show more or fewer at once." })
-- Only listed with Polestar installed: there is nothing to follow without it.
local function polestar()
    return mapReady() and Wayfinder.PolestarFollow ~= nil and Wayfinder.PolestarFollow:Available()
end
feature({ id = "wayfinder.followPolestar", page = "maps", group = "Waypoints", addon = "Wayfinder",
    kind = "check", label = "Show Polestar's guide on this arrow",
    get = function() return Wayfinder:GetSetting("followPolestar") end,
    set = function(value) Wayfinder:SetSetting("followPolestar", value) end,
    available = mapReady, hidden = function() return not polestar() end,
    tooltip = "Polestar's next goal becomes a waypoint on this arrow and moves along as the guide does: to the end of the leg you are on (the flight master to walk to, the boat to catch), then the goal itself. Polestar moves it on when a goal is done, so it isn't removed when you arrive. Removing it lets that goal go in Polestar too, until the guide moves on.\n\nTo hide Polestar's own arrow, turn on \"Let a following addon show the way\" in Polestar's options, under Guide, Arrow & routes, Other waypoints." })
feature({ id = "wayfinder.polestarArrow", page = "maps", group = "Waypoints", addon = "Wayfinder",
    kind = "info", label = "Polestar's own arrow", available = mapReady,
    hidden = function() return not (polestar() and Wayfinder:GetSetting("followPolestar")) end,
    get = function() return Wayfinder.PolestarFollow:Status() end })
wayfinder("arrowTime", "Waypoints", "Show the time to get there",
    "Under the arrow's distance, how long that walk takes at the speed you're moving (or would run or ride at, standing still). The distance is the walk itself, not the straight line. On a trip with a flight, boat or portal it is the walk to the next stop.")
wayfinderSlider("arrowScale", "Waypoints", "Arrow size", nil, 0.5, 2, 0.1, Percent)

wayfinder("questRoute", "Zone quest route", "Show my zone quest route",
    "Number the stops for your current quests on the world map, zone map and minimap. Explore's Zone planner can also start a route when you arrive at a destination.")
wayfinder("questRouteTurnins", "Zone quest route", "Include turn-ins")
wayfinder("questRoutePickups", "Zone quest route", "Include worthwhile quest pickups")
wayfinderSlider("questRouteWorth", "Zone quest route", "Detour per new quest",
    "The extra walking distance worth spending on a new quest.", 100, 5000, 100, Yards)
feature({ id = "wayfinder.questRouteLevelWindow", page = "maps", group = "Zone quest route", label = "Pickup quest levels",
    kind = "select", addon = "Wayfinder", available = mapReady,
    choices = { { "range", "Within level range" }, { "above", "Up to levels above" }, { "below", "Down to levels below" },
        { "green", "Green quests only" }, { "any", "Any available level" } },
    get = function() return Wayfinder:GetSetting("questRouteLevelWindow") end,
    set = function(value) Wayfinder:SetSetting("questRouteLevelWindow", value) end })
wayfinderSlider("questRouteAbove", "Zone quest route", "Levels above me", nil, 0, 10, 1)
wayfinderSlider("questRouteBelow", "Zone quest route", "Levels below me", nil, 0, 20, 1)
wayfinder("questRouteWalk", "Zone quest route", "Follow walking paths")
wayfinder("questRouteAvoidTowns", "Zone quest route", "Avoid enemy towns",
    "Route around enemy towns. Enter one for a quest already in your log if its stop has no location outside town.")
wayfinder("questRouteRoads", "Zone quest route", "Prefer roads for quest routes")
wayfinder("questRouteDry", "Zone quest route", "Prefer dry ground")
wayfinder("questRouteArrow", "Zone quest route", "Point the arrow at the next stop")
wayfinder("questRouteMove", "Zone quest route", "Re-plan as I move")
wayfinder("questRouteOutline", "Zone quest route", "Outline the camp when I arrive")
wayfinder("questRouteShowSkipped", "Zone quest route", "Show skipped stops")
wayfinder("questRouteDashed", "Zone quest route", "Draw a dashed line")
wayfinderSlider("questRouteOpacity", "Zone quest route", "Line opacity", nil, 0.1, 1, 0.05, Percent)
wayfinderSlider("questRouteMarkerSize", "Zone quest route", "Stop marker size", nil, 12, 36, 1)

wayfinder("shareGroupWaypoint", "Group waypoint", "Share my waypoint as group leader",
    "When you lead a party or raid, the waypoint your arrow is on goes to the group members who have Mini QoL, and lands on their arrow. As your arrow moves on, theirs follows; with no waypoint left, or sharing switched off, theirs goes. A waypoint on your corpse is never shared.")
wayfinder("reportGroupWaypoint", "Group waypoint", "Tell me who got it",
    "As leader, a few seconds after your waypoint changes, chat lists who got it, who has following turned off, and who didn't answer (no Mini QoL, or an older one).")
wayfinder("followGroupWaypoint", "Group waypoint", "Take the group leader's waypoint",
    "Your arrow takes the waypoint your group leader shares and follows it as theirs moves on. It goes when they have none left, stop sharing or hand on the lead, or when you leave the group. Remove it yourself and it stays gone until they pick another.")

wayfinder("showOnWorldMap", "Where icons show", "Show icons on the world map")
wayfinder("showOnContinent", "Where icons show", "Also show icons on continent maps")
wayfinderSlider("iconScale", "Where icons show", "World map icon size", nil, 0.6, 2, 0.1, Percent)
wayfinder("tooltipDistance", "Where icons show", "Distance in icon tooltips",
    "Adds how far away an icon or waypoint is, and in which direction, to its tooltip on the maps: \"240 yd northeast\".")
wayfinder("zoneMap", "Zone map (Shift+M)", "Maps on the zone map",
    "The small zone map (Shift+M) shows the map's icons, your waypoints, the ant trail to the one the arrow is on and the area of a followed quest, as the world map does. The icons you've switched on are the same on both.")
wayfinder("zoneMapQuests", "Zone map (Shift+M)", "Quest objectives on the zone map",
    "Mark where the quests you're on take you, from the game's own quest markers, which the zone map otherwise leaves out. Hover one for its objectives; middle-click it to follow the quest with the arrow.")
feature({ id = "wayfinder.mapButton", page = "maps", group = "Where icons show", label = "Map menu button",
    addon = "Wayfinder", kind = "action", button = "Reset",
    run = function() Wayfinder.Options:ResetMapButtonPosition() end, available = mapReady,
    tooltip = "Hold Shift and drag the Maps button on the world map to move it. Reset places it beside the top-right buttons." })

-- Every service category Wayfinder knows about, in its own order.
feature({ id = "wayfinder.cats.all", page = "maps", group = "Service icons", label = "Every service icon",
    addon = "Wayfinder", kind = "action", button = "Show all",
    run = function()
        for _, cat in ipairs(Wayfinder.CategoryList) do Wayfinder:SetCategoryEnabled(cat.id, true) end
    end, available = mapReady, tooltip = "Turns on every category below." })
feature({ id = "wayfinder.cats.none", page = "maps", group = "Service icons", label = "No service icons",
    addon = "Wayfinder", kind = "action", button = "Hide all",
    run = function()
        for _, cat in ipairs(Wayfinder.CategoryList) do Wayfinder:SetCategoryEnabled(cat.id, false) end
    end, available = mapReady, tooltip = "Turns off every category below." })
if Wayfinder and Wayfinder.CategoryList then
    for _, cat in ipairs(Wayfinder.CategoryList) do
        local id = cat.id
        -- A category only one race can use is listed for that race alone.
        feature({ id = "wayfinder.cat." .. id, page = "maps", group = "Service icons", label = cat.label,
            addon = "Wayfinder", kind = "check",
            get = function() return Wayfinder:IsCategoryEnabled(id) end,
            set = function(value) Wayfinder:SetCategoryEnabled(id, value) end,
            tooltip = "Show " .. cat.label:lower() .. " on the map and minimap." .. (cat.hint and (" " .. cat.hint) or ""),
            reload = false, available = mapReady,
            hidden = cat.race and function() return Wayfinder.playerRace ~= cat.race end or nil })
    end
end

wayfinder("recordMouseover", "Discovery", "Record NPCs you mouse over",
    "Besides NPCs you talk to, remember service NPCs you mouse over or target nearby. Their position is approximate until you get closer or talk to them.")
wayfinder("showApproximate", "Discovery", "Show approximate locations",
    "Show NPCs whose position is only known roughly (drawn slightly faded).")
wayfinder("useSeedData", "Discovery", "Built-in town services",
    "Mailboxes, bankers, innkeepers, trainers and flight masters known in advance. Each one only appears once you have explored the spot.")
wayfinder("importExploration", "Discovery", "Import explored areas from the world map",
    "Count every area the world map shows as discovered as explored terrain, so characters who explored before installing Mini QoL start with their map filled in.")
wayfinder("showOtherFaction", "Discovery", "Show the other faction's NPCs")
wayfinder("showAllClassTrainers", "Discovery", "Show trainers for every class")

feature({ id = "wayfinder.reimport", page = "maps", group = "Map data", label = "Explored areas",
    addon = "Wayfinder", kind = "action", button = "Re-import", available = mapReady,
    run = function()
        Wayfinder.Exploration:QueueImportAll(true)
        Wayfinder.Print("Re-importing explored areas from the world map in the background.")
    end, tooltip = "Read the world map's discovered areas again for this character." })
feature({ id = "wayfinder.erasePois", page = "maps", group = "Map data", label = "Recorded locations",
    addon = "Wayfinder", kind = "action", button = "Erase...", available = mapReady,
    run = function() Wayfinder:ConfirmReset("pois") end,
    tooltip = "Forget every location you have recorded. Built-in ones come back." })
feature({ id = "wayfinder.eraseExploration", page = "maps", group = "Map data", label = "Exploration",
    addon = "Wayfinder", kind = "action", button = "Erase...", available = mapReady,
    run = function() Wayfinder:ConfirmReset("exploration") end,
    tooltip = "Forget this character's explored terrain." })

---------------------------------------------------------------------------
-- Gear (Gearwise)
---------------------------------------------------------------------------
local function gearReady() return Gearwise and Gearwise.db and true or false end

feature({ id = "gearwise.nearby", page = "gear", group = "Find gear", label = "Nearby upgrades",
    addon = "Gearwise", kind = "action", button = "Open", available = gearReady,
    run = function() ns:ShowPage("nearby") end,
    tooltip = "Find upgrades from local quests, vendors and drops." })

feature({ id = "gearwise.status", page = "gear", group = "Build", label = "Reading your talents...",
    addon = "Gearwise", kind = "info", available = gearReady,
    get = function()
        local p = Gearwise.profile
        if not p then return "Class data unavailable." end
        return ("Scoring for %s %s  \194\183  %s  \194\183  %s  \194\183  level %d%s")
            :format(p.label, p.className, p.source, p.leveling and "Leveling" or "Standard", p.level,
                p.custom and "  \194\183  your values" or "")
    end })
feature({ id = "gearwise.spec", page = "gear", group = "Build", label = "Build", addon = "Gearwise",
    kind = "select", available = gearReady,
    options = function()
        local _, class = UnitClass("player")
        local list = { { "auto", "Automatic (talents)" } }
        for _, profile in ipairs(Gearwise.Profiles.classes[class] or {}) do
            list[#list + 1] = { profile.key, profile.label }
        end
        return list
    end,
    get = function() return Gearwise.db.spec end,
    set = function(value) Gearwise:SetOption("spec", value) end,
    tooltip = "Automatic follows your applied talent points. For Feral, Natural Reaction selects Bear. "
        .. "Survival mixes shots and melee. Choose Survival (Melee) for a melee rotation." })
feature({ id = "gearwise.mode", page = "gear", group = "Build", label = "Stat priorities", addon = "Gearwise",
    kind = "select", available = gearReady,
    choices = { { "auto", "Automatic" }, { "leveling", "Leveling" }, { "standard", "Standard" } },
    get = function() return Gearwise.db.mode end,
    set = function(value) Gearwise:SetOption("mode", value) end,
    tooltip = "Leveling gives health and recovery more value. Automatic uses it below level 60." })

for _, item in ipairs({
    { "bags", "Bag upgrade arrows", "An arrow on every bag item that beats what you are wearing." },
    { "quests", "Quest reward advice", "Arrows on quest rewards, and a coin on the one worth the most gold." },
    { "unusable", "Shade unusable equipment", "Tints equipment your class or level cannot use." },
    { "popups", "Upgrade notifications", "A prompt when something you loot scores higher than your current gear." },
    { "spaceToEquip", "Space equips the upgrade", "While the upgrade prompt is open, Space equips the item instead of jumping, the way it accepts a quest at an NPC. It yields to typing, combat, popups and NPC windows, and the prompt shows a Space chip when this is on." },
    { "styles", "Equal-value look offers", "When a looted item ties with what you are wearing, a small badge appears at the edge of the screen. Hover it to see your character in both versions, then keep either one. Declined items never ask again." },
    { "tooltips", "Item comparison tooltips", "Adds the score difference and stat changes to item tooltips." },
}) do
    local key, label, tooltip = item[1], item[2], item[3]
    checkbox("gearwise." .. key, "gear", "Advice", label, "Gearwise",
        function() return Gearwise.db[key] end,
        function(value)
            Gearwise:SetOption(key, value)
            -- The hotkey has to be armed or cleared on a prompt that is
            -- already open, not only on the next one.
            if key == "spaceToEquip" then Gearwise.Upgrades:RefreshKeys() end
        end, tooltip, false, gearReady)
end

feature({ id = "gearwise.reviewUpgrades", page = "gear", group = "Bag review", label = "Upgrades in your bags",
    addon = "Gearwise", kind = "action", button = "Review", available = gearReady,
    run = function()
        if Gearwise.db.popups then Gearwise.Upgrades:Review()
        else Gearwise.Print("Turn on upgrade notifications first.") end
    end, tooltip = "Compares everything in your bags and prompts for each upgrade." })
feature({ id = "gearwise.reviewStyles", page = "gear", group = "Bag review", label = "Equal-value looks",
    addon = "Gearwise", kind = "action", button = "Review", available = gearReady,
    run = function() Gearwise.Sidegrades:Review() end,
    tooltip = "Offers every bag item worth exactly what you are wearing, so you can choose on looks." })
feature({ id = "gearwise.forgetStyles", page = "gear", group = "Bag review", label = "Declined looks",
    addon = "Gearwise", kind = "action", button = "Forget", available = gearReady,
    run = function()
        local count = Gearwise.Sidegrades:ClearDeclined()
        Gearwise.Print(("Forgot %d declined item%s."):format(count, count == 1 and "" or "s"))
    end, tooltip = "Lets items you turned down ask again next time you loot one." })

-- Stat values: what one point of each stat is worth to the build in use. One
-- row per stat Gearwise knows; a row steps aside where the build does not
-- weigh that stat, so a rogue and a priest see different lists. The rows are
-- only declared when the module is loaded, since the stat list is its own.
if Gearwise and Gearwise.Profiles and Gearwise.Profiles.STATS then
    local Profiles = Gearwise.Profiles
    local function Build()
        local p = gearReady() and Gearwise.profile
        if p then return p.class, p.key, p end
    end
    -- As many decimals as the step needs: 0.5 is one, 0.25 two, 0.005 three.
    local function Places(step)
        for places = 0, 3 do
            local scaled = step * 10 ^ places
            if math.abs(scaled - math.floor(scaled + 0.5)) < 0.0001 then return "%." .. places .. "f" end
        end
        return "%.3f"
    end
    local function Plain(value, step)
        -- "2" rather than "2.00", "0.015" rather than "0.0150".
        return (Places(step):format(value):gsub("(%..-)0+$", "%1"):gsub("%.$", ""))
    end

    feature({ id = "gearwise.values.about", page = "gear", group = "Stat values", label = "Stat values",
        addon = "Gearwise", kind = "info", available = gearReady,
        hidden = function() return Build() == nil end,
        get = function()
            local _, _, p = Build()
            return ("%s %s  \194\183  %s"):format(p.label, p.className, p.leveling
                and "Leveling totals appear beside the sliders."
                or "Each value is the score for one point of that stat.")
        end })
    for _, stat in ipairs(Profiles.STATS) do
        feature({ id = "gearwise.value." .. stat.key, page = "gear", group = "Stat values", label = stat.label,
            addon = "Gearwise", kind = "slider", min = 0, max = stat.max, step = stat.step, available = gearReady,
            -- Only what the build weighs is listed.
            hidden = function()
                local class, key = Build()
                return not key or Profiles:Default(class, key, stat.key) == nil
            end,
            -- A changed value names the default it replaced.
            text = function()
                local class, key, p = Build()
                if not p then return stat.label end
                local value, default = Profiles:Value(class, key, stat.key)
                local note = ""
                if value ~= default then
                    note = "default " .. Plain(default, stat.step)
                elseif p.adjusted and p.adjusted[stat.key] and (stat.key == "spi" or stat.key == "int") and not p.feral then
                    note = "includes talents"
                end
                if p.leveling and value and (stat.key == "sta" or stat.key == "spi") and p.weights[stat.key] ~= value then
                    note = note .. (note ~= "" and ", " or "") .. "leveling " .. Plain(p.weights[stat.key], 0.001)
                end
                if note == "" then return stat.label end
                return ("%s  |cff9d9d9d(%s)|r"):format(stat.label, note)
            end,
            format = function(value) return Places(stat.step):format(value) end,
            get = function()
                local class, key = Build()
                return (Profiles:Value(class, key, stat.key))
            end,
            set = function(value)
                local class, key = Build()
                Profiles:SetValue(class, key, stat.key, value)
                Gearwise:Invalidate(false)
            end,
            tooltip = stat.hint .. "\n\nGear adds these up to compare two items, so a higher number makes this stat count for more. "
                .. "It applies to this build on this character; the build's own value comes back when you set it back or reset." })
    end
    feature({ id = "gearwise.values.reset", page = "gear", group = "Stat values", label = "Reset stat values",
        addon = "Gearwise", kind = "action", button = "Reset", wide = true,
        hidden = function() return Build() == nil end,
        available = function()
            local class, key = Build()
            return key ~= nil and Profiles:Changed(class, key) > 0
        end,
        unavailable = "Every value is the build's own.",
        text = function()
            local class, key, p = Build()
            local count = Profiles:Changed(class, key)
            return ("%d of %s's values %s yours"):format(count, p.label, count == 1 and "is" or "are")
        end,
        run = function()
            local _, key, p = Build()
            Profiles:Reset(key)
            Gearwise:Invalidate(false)
            Gearwise.Print(p.label .. " is back on its own values.")
        end,
        tooltip = "Puts every value for this build back to the build's defaults. Other builds keep what you set for them." })
end

---------------------------------------------------------------------------
-- Vendor (Peddler)
---------------------------------------------------------------------------
local function sellReady() return ns:Loaded("Peddler") end

local function remark()
    local module = MiniQoLRuntime and MiniQoLRuntime.namespaces.Peddler
    if module and module.markWares then module.markWares() end
end

local function peddler(key, group, label, tooltip, reload)
    checkbox("peddler." .. key, "vendor", group, label, "Peddler",
        function() return not not _G[key] end,
        function(value) _G[key] = value; remark() end,
        tooltip, reload, sellReady)
end

peddler("AutoSellGreyItems", "Automatic marking", "Automatically sell junk",
    "Marks every poor quality item for sale as soon as it reaches your bags. Set for this character only; a new character starts with it off.")
peddler("SoulboundOnly", "Automatic marking", "Restrict automatic marks to soulbound",
    "Automatic marks skip anything you could still sell or trade. Junk is always marked.")
peddler("AutoSellWhiteItems", "Automatic marking", "Automatically mark common equipment")
peddler("AutoSellGreenItems", "Automatic marking", "Automatically mark uncommon equipment")
peddler("AutoSellBlueItems", "Automatic marking", "Automatically mark rare equipment")
peddler("AutoSellPurpleItems", "Automatic marking", "Automatically mark epic equipment")
peddler("AutoSellUnwantedItems", "Automatic marking", "Mark equipment unusable by my class",
    "For example, a priest marks every piece of plate.")

peddler("SellLimit", "At the vendor", "Respect the buyback item limit",
    "Sells at most twelve items at a time, so everything stays in the buyback tab.")
peddler("Silent", "At the vendor", "Quiet sale messages",
    "Stops the per-item price lines in chat.")
peddler("SilenceSaleSummary", "At the vendor", "Hide sale summaries",
    "Stops the total earned line after a sale.")

feature({ id = "peddler.modifier", page = "vendor", group = "Marking by hand", label = "Marking modifier",
    addon = "Peddler", kind = "select", available = sellReady,
    choices = { { "CTRL", "Ctrl" }, { "ALT", "Alt" }, { "SHIFT", "Shift" },
        { "CTRL-SHIFT", "Ctrl-Shift" }, { "CTRL-ALT", "Ctrl-Alt" }, { "ALT-SHIFT", "Alt-Shift" } },
    get = function() return ModifierKey or "CTRL" end,
    set = function(value) ModifierKey = value end,
    tooltip = "Hold this and right-click an item in your bags to mark or unmark it for sale. Marking for auction has its own keys on the Auction House page; when a click matches both, it marks for sale." })
feature({ id = "peddler.icon", page = "vendor", group = "Marking by hand", label = "Coin icon corner",
    addon = "Peddler", kind = "select", available = sellReady, reload = true,
    choices = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" },
        { "BOTTOMLEFT", "Bottom left" }, { "BOTTOMRIGHT", "Bottom right" } },
    get = function() return IconPlacement or "BOTTOMLEFT" end,
    set = function(value) IconPlacement = value end,
    tooltip = "Which corner of a bag slot shows the coin on items marked for sale." })
feature({ id = "peddler.clear", page = "vendor", group = "Marking by hand", label = "Items you marked",
    addon = "Peddler", kind = "action", button = "Clear", available = sellReady,
    run = function() ItemsToSell = {}; remark() end,
    tooltip = "Forgets every item you marked by hand on this character. Automatic marking rules are untouched." })

---------------------------------------------------------------------------
-- Experience (XP Counter)
---------------------------------------------------------------------------
local function xp()
    return MiniQoLRuntime and MiniQoLRuntime.namespaces.XPCounter
end
local function xpReady()
    local module = xp()
    return module ~= nil and module.MiniQoLSetPopups ~= nil
end

feature({ id = "xp.nextUp", page = "experience", group = "Leveling", label = "Next Up",
    kind = "action", button = "Open", available = function() return ns.Explorer and ns.Explorer.Leveling ~= nil end,
    run = function() ns:ShowPage("leveling") end,
    tooltip = "Compare nearby quests, turn-ins and grinding by estimated XP per minute." })

checkbox("xp.popups", "experience", "Floating text", "Floating XP and reputation text", "XPCounter",
    function() return XPCounterDB and XPCounterDB.popupsEnabled end,
    function(value) xp().MiniQoLSetPopups(value) end,
    "Shows each gain on screen as well as in chat. Chat reports stay on either way.",
    false, xpReady)
feature({ id = "xp.move", page = "experience", group = "Floating text", label = "On-screen position",
    addon = "XPCounter", kind = "action", button = "Move", available = xpReady,
    run = function()
        if not (XPCounterDB and XPCounterDB.popupsEnabled) then
            ns:Print("Turn floating text on first.")
            return
        end
        if ns.panel then ns.panel:Hide() end
        xp().MiniQoLStartMoving()
    end,
    tooltip = "Closes this panel and lets you drag the floating text. Right-click it when you are done." })
feature({ id = "xp.test", page = "experience", group = "Floating text", label = "Sample message",
    addon = "XPCounter", kind = "action", button = "Show", available = xpReady,
    run = function() xp().MiniQoLPreview() end,
    tooltip = "Shows one example message where the floating text will appear." })
feature({ id = "xp.reset", page = "experience", group = "Floating text", label = "Text position",
    addon = "XPCounter", kind = "action", button = "Reset", available = xpReady,
    run = function() xp().MiniQoLResetPosition() end,
    tooltip = "Puts the floating text back above the centre of the screen." })

---------------------------------------------------------------------------
-- Alt Mail. Its files only load while it is switched on, so its page is
-- declared here, where it exists either way.
---------------------------------------------------------------------------
local function altMailReady() return ns.AltMail ~= nil and ns.AltMail.loaded == true end

-- Both buttons span the page so they line up on the right, one above the other.
feature({ id = "mail.altMail", page = "altmail", group = "Mail groups", label = "Recipients and marked stacks",
    kind = "action", button = "Open", primary = true, wide = true, available = altMailReady,
    run = function() handOff(ns.AltMail.OpenPanel) end,
    tooltip = "Set the alt each mail group goes to, choose whether it sends by itself at a mailbox, and review or remove the stacks marked for it. The envelope beside your bags and /altmail open it too." })
feature({ id = "altmail.keys", page = "altmail", group = "Mail groups", label = "Marking keys", kind = "action",
    button = "Key bindings", wide = true,
    available = function() return altMailReady() and Settings ~= nil and Settings.OpenToCategory ~= nil end,
    -- The game's own Key Bindings page, where Mini QoL Alt Mail has its keys.
    run = function() handOff(function() Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID) end) end,
    tooltip = "Opens the game's key bindings, where Mark for Mail Group 1 and 2 are under Mini QoL Alt Mail. Ctrl+Shift+1 and Ctrl+Shift+2 work until you bind your own." })
feature({ id = "altmail.howto", page = "altmail", group = "Mail groups", kind = "info", available = altMailReady,
    label = "Hover a stack in your bags and press a group's key to mark it.",
    get = function()
        local keys = {}
        for slot = 1, 2 do
            keys[slot] = ns.AltMail.GetMarkShortcut and ns.AltMail.GetMarkShortcut(slot) or "no key"
        end
        return ("Hover a stack in your bags and press %s (group 1) or %s (group 2) to mark it."):format(keys[1], keys[2])
    end })

---------------------------------------------------------------------------
-- Mini QoL itself
---------------------------------------------------------------------------
do
    local MIN_SCALE, MAX_SCALE = 0.35, 1.15
    local UI_REFERENCE_HEIGHT = 768
    local TEXT_SIZES = { 10, 12, 14 }
    local previousScale, appliedScale, pending

    local function scaleAvailable()
        return UIParent and UIParent.GetScale and UIParent.SetScale
    end

    local function scaleEnabled()
        return ns.db and ns.db.uiScaleEnabled == true
    end

    local function normalizeScale(value)
        local number = tonumber(value)
        if not number or number ~= number then number = UIParent:GetScale() end
        return math.max(MIN_SCALE, math.min(MAX_SCALE, number))
    end

    local function sameScale(a, b)
        return a and b and math.abs(a - b) < 0.0000001
    end

    local function scalePercent(scale)
        return ("%.2f"):format(scale * 100):gsub("0+$", ""):gsub("%.$", "") .. "%"
    end

    local function pixelScale()
        if not GetPhysicalScreenSize then return end
        local _, height = GetPhysicalScreenSize()
        if type(height) == "number" and height > 0 then return UI_REFERENCE_HEIGHT / height end
    end

    local function smallFontSize()
        if GameFontNormalSmall and GameFontNormalSmall.GetFont then
            local _, size = GameFontNormalSmall:GetFont()
            if type(size) == "number" and size > 0 then return size end
        end
        return 10
    end

    local function scalePresets()
        local choices = {}
        local onePixel = pixelScale()
        if not onePixel then return choices end
        local fontSize = smallFontSize()
        if onePixel >= MIN_SCALE and onePixel <= MAX_SCALE then
            choices[#choices + 1] = {
                onePixel, ("Pixel perfect (1:1) · %s · %g px text"):format(scalePercent(onePixel), fontSize),
            }
        end
        for _, pixels in ipairs(TEXT_SIZES) do
            local scale = onePixel * pixels / fontSize
            if scale >= MIN_SCALE and scale <= MAX_SCALE and not sameScale(scale, onePixel) then
                choices[#choices + 1] = { scale, ("%d px small text · %s"):format(pixels, scalePercent(scale)) }
            end
        end
        return choices
    end

    local function selectedScale()
        return normalizeScale(ns.db.uiScale)
    end

    local function applyScale()
        local current, target = UIParent:GetScale(), selectedScale()
        if not sameScale(current, appliedScale) then previousScale = current end
        if not sameScale(current, target) then UIParent:SetScale(target) end
        appliedScale = UIParent:GetScale()
    end

    local function restoreScale()
        local current = UIParent:GetScale()
        if sameScale(current, appliedScale) then
            local scale = previousScale
            if C_CVar and C_CVar.GetCVar then
                if C_CVar.GetCVar("useUiScale") == "1" then
                    scale = tonumber(C_CVar.GetCVar("uiScale")) or scale
                elseif GetDefaultScale then
                    scale = GetDefaultScale() or scale
                end
            end
            if type(scale) == "number" and scale > 0 and not sameScale(current, scale) then UIParent:SetScale(scale) end
        end
        previousScale, appliedScale = nil, nil
    end

    local function syncScale()
        -- Root scale changes can relayout Blizzard's tracker and Edit Mode systems.
        if not scaleAvailable() or InCombatLockdown()
            or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then return end
        local edit = EditModeManagerFrame
        if edit and (edit:IsShown() or (edit.IsEditModeActive and edit:IsEditModeActive())) then return end
        if scaleEnabled() then applyScale()
        elseif appliedScale then restoreScale() end
    end

    local function setScale(value)
        ns.db.uiScale = normalizeScale(value)
        syncScale()
    end

    local function queueScale()
        if pending or (not scaleEnabled() and not appliedScale) then return end
        pending = true
        -- Read the root scale after the game's handlers have applied their value.
        C_Timer.After(0, function()
            pending = nil
            syncScale()
        end)
    end

    local scaleEvents = CreateFrame("Frame")
    scaleEvents:RegisterEvent("PLAYER_LOGIN")
    scaleEvents:SetScript("OnEvent", function(frame, event)
        if event == "PLAYER_LOGIN" then
            frame:RegisterEvent("UI_SCALE_CHANGED")
            frame:RegisterEvent("PLAYER_REGEN_ENABLED")
            frame:RegisterEvent("PLAYER_ENTERING_WORLD")
            frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        end
        queueScale()
    end)
    if EventRegistry then EventRegistry:RegisterCallback("EditMode.Exit", queueScale, scaleEvents) end

    checkbox("miniqol.uiScaleEnabled", "settings", "UI scale", "Use Mini QoL UI scale", nil, scaleEnabled,
        function(value)
            ns.db.uiScaleEnabled = value == true
            if value then
                setScale(selectedScale())
            else
                syncScale()
            end
        end,
        "Scales the whole game interface. Turn this off to use the scale from WoW's Graphics settings.",
        false, scaleAvailable)
    feature({ id = "miniqol.uiScalePreset", page = "settings", group = "UI scale", label = "Recommended scales",
        kind = "select", wide = true, controlWidth = 274, placeholder = "Choose a preset",
        options = scalePresets, get = selectedScale, set = setScale,
        available = function() return scaleAvailable() and scaleEnabled() and #scalePresets() > 0 end,
        unavailable = "Enable Mini QoL UI scale. Available presets depend on the game's window height.",
        tooltip = "Calculated from the current game window. Pixel perfect maps one UI unit to one screen pixel. "
            .. "The other presets target a whole-pixel size for the game's standard small font." })
    feature({ id = "miniqol.uiScale", page = "settings", group = "UI scale", label = "Interface scale",
        kind = "slider", min = MIN_SCALE, max = MAX_SCALE, step = 0.01, format = scalePercent, applyOnRelease = true,
        available = function() return scaleAvailable() and scaleEnabled() end,
        unavailable = "Turn on Use Mini QoL UI scale first.",
        get = selectedScale,
        set = function(value) setScale(math.floor(value * 100 + 0.5) / 100) end,
        tooltip = "Applies the new size when you release the slider." })
    feature({ id = "miniqol.uiScaleCurrent", page = "settings", group = "UI scale", label = "Current UI scale",
        kind = "info", available = scaleAvailable,
        get = function()
            local scale, onePixel = UIParent:GetScale(), pixelScale()
            local text = "Current UI scale: " .. scalePercent(scale)
            if onePixel then text = text .. (" · Small text ≈ %.1f px"):format(smallFontSize() * scale / onePixel) end
            return text
        end })
end

checkbox("miniqol.icon", "settings", "Panel", "Show minimap button", nil,
    function() return not ns.db.minimap.hide end,
    function(value) ns.db.minimap.hide = not value; ns:UpdateMinimapButton() end,
    "The Mini QoL button beside the minimap opens this panel. Use /mqol icon to bring it back.")
checkbox("miniqol.tips", "settings", "Panel", "A tip in chat when you log in", nil,
    function() return ns.db.tips ~= false end,
    function(value) ns.db.tips = value and true or false end,
    "One line in chat at login about a click or command that's easy to miss. Each tip shows once, and they stop when you've seen them all. /mqol tip shows the next one now.")
feature({ id = "miniqol.resetpos", page = "settings", group = "Panel", label = "Panel and button position",
    kind = "action", button = "Reset",
    run = function()
        ns.db.position, ns.db.minimap.angle = nil, 220
        if ns.panel then ns.panel:ClearAllPoints(); ns.panel:SetPoint("CENTER") end
        ns:UpdateMinimapButton()
    end,
    tooltip = "Moves this panel back to the centre of the screen and the minimap button back to its default spot." })
