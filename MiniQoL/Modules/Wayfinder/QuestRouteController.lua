-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Wayfinder", function(...)
-- Current-zone route lifecycle. Questie is read by the data adapter; the only
-- tracking we change is our own source waypoint. Private jobs can be replaced
-- between yields without cancelling anything else on Wayfinder's work queue.
local _, ns = ...
local Route = ns:NewModule("QuestRoute")
local SOURCE, MOVE_YARDS = "route", 118
local jobs, transient = {}, { skips = {}, completed = {} }
local function setting(key) return ns:GetSetting("questRoute" .. key) end
local function enabled() return ns.db and ns:GetSetting("questRoute") end
local function prefs()
    local key = ns:GetCharacterKey()
    if not key or key == "unknown" then return transient end
    local all = ns.db.questRoutes
    all[key] = all[key] or { skips = {} }
    local state = all[key]
    state.completed = state.completed or {}
    return state
end

local function queue(slot, fn)
    jobs[slot] = coroutine.create(function()
        local start = debugprofilestop()
        local function tick()
            if debugprofilestop() - start >= 1.4 then
                coroutine.yield()
                start = debugprofilestop()
            end
        end
        fn(tick)
    end)
    ns.Background:Queue("zone quest route " .. slot, function()
        while jobs[slot] do
            local co = jobs[slot]
            local ok, errorText = coroutine.resume(co)
            if jobs[slot] == co and (not ok or coroutine.status(co) == "dead") then jobs[slot] = nil end
            if not ok then
                Route.status = "The quest route could not be calculated."
                error(errorText)
            end
            if jobs[slot] then coroutine.yield("frame") end
        end
    end)
end

local function player()
    local cont, x, y, mapID = ns.GetPlayerWorld()
    if not (ns.Readable(cont) and ns.Readable(x) and ns.Readable(y) and ns.Readable(mapID)) then return end
    -- A micro map/floor shares the zone's route and the player's world position.
    for _ = 1, 10 do
        local info = C_Map.GetMapInfo(mapID)
        if not info or info.mapType ~= Enum.UIMapType.Micro or not info.parentMapID then break end
        mapID = info.parentMapID
    end
    return { x = x, y = y, cont = cont, mapID = mapID }
end

local function removeArrow()
    if InCombatLockdown() then Route.syncAfterCombat = true; return end
    local nav = ns.Navigation
    local rec = nav:GetSourceWaypoint(SOURCE)
    if rec then
        Route.removing = true
        nav:RemoveWaypoint(rec, true)
        Route.removing = nil
    end
end

-- A carried quest starter can be used anywhere. Its objectives and hand-in
-- are still forecasts until the quest enters the log. Keep those out of the
-- walking optimizer, including its slot budget and previous-stop ordering.
local function splitStarters(data, skipped, completed)
    local pending, actions, reasons = {}, {}, {}
    for _, task in ipairs(data.tasks) do
        if task.bagItem then
            pending[task.questID] = true
            if not skipped[task.key] and not completed[task.key] then
                if (data.slots or 0) > 0 then
                    actions[#actions + 1] = task
                else
                    reasons[#reasons + 1] = task.quest .. " — quest log has no free slots"
                end
            end
        end
    end
    if not next(pending) then return data.tasks, actions, reasons end
    local world = {}
    for _, task in ipairs(data.tasks) do
        if not pending[task.questID] then world[#world + 1] = task end
    end
    return world, actions, reasons
end

local function arrow(focus)
    if InCombatLockdown() then
        Route.syncAfterCombat, Route.focusAfterCombat = true, Route.focusAfterCombat or focus
        return
    end
    local v = Route.view
    local target = v and ((Route.followed and v.byKey[Route.followed]) or v.stops[1])
    local choice = v and Route.bagChoice and v.byKey[Route.bagChoice]
    local action = v and (choice and choice.task or v.actions[1])
    if action and (setting("Arrow") or Route.bagChoice) then
        if Route.bagPrompt ~= action.key then ns.Print(action.label .. " · " .. action.quest) end
        Route.bagPrompt = action.key
    else
        action, Route.bagPrompt = nil, nil
    end
    ns.Navigation:SetRouteAction(action)
    if not (target and (setting("Arrow") or Route.followed) and Route.dismissed ~= target.task.key) then
        removeArrow()
        return
    end
    local t, p = target.task, target.point
    local active = ns.Navigation:GetWaypoint()
    local label = t.kind == "objective" and t.label ~= t.quest and (t.quest .. " · " .. t.label) or t.label
    if t.kind == "pickup" and p.object and p.name then label = "Interact with " .. p.name .. " · " .. t.quest end
    local rec = ns.Navigation:PlaceSourceWaypoint(SOURCE, v.cont, p.x, p.y, label, v.mapID,
        { kept = true, focus = focus and not (active and active.source == "corpse"), note = "Zone planner quest route" })
    rec.routeKey, rec.questID = t.key, t.questID
    rec.area = setting("Outline") and p.area or nil
end

function Route:GetView() return self.view end
function Route:GetTownWalk(rec)
    if not setting("AvoidTowns") then return end
    local walk = self.walk
    if not walk or walk.cancelled or rec.c ~= walk.cont or not self.view or self.view.mapID ~= walk.mapID
        or not walk.towns or self.view.towns ~= walk.towns then return nil, true end
    if #walk.towns > 0 then return walk end
end
function Route:MeasuredPath(rec, x, y)
    if self.walk and self.view and rec.c == self.view.cont then
        return self.walk:MeasuredPath({ x = x, y = y }, rec)
    end
end
function Route:Destination() return enabled() and prefs().destination or nil end
function Route:Enabled() return enabled() end
function Route:Status()
    if not enabled() then return "Quest route is off." end
    local status = self.status or "Finding the quests on your route…"
    if self.view then
        for _, task in ipairs(self.view.actions) do status = status .. "\n" .. task.label .. " · " .. task.quest end
    end
    return status
end
local function announce()
    ns:Fire("QUEST_ROUTE_CHANGED")
end
local function clear(status)
    jobs.collect, jobs.solve = nil, nil
    Route.collectAgain = nil
    if Route.walk then Route.walk:Cancel() end
    Route.view, Route.data, Route.origin, Route.walk = nil, nil, nil, nil
    Route.footprint, Route.signature, Route.context = nil, nil, nil
    Route.lastLearned, Route.rounds, Route.solving = 0, 0, false
    Route.followed, Route.forced, Route.dismissed, Route.bagChoice = nil, nil, nil, nil
    local changed = Route.status ~= status
    Route.status = status
    arrow(false)
    if changed then announce() end
end

local function refreshPaths()
    local v, walk = Route.view, Route.walk
    if not (v and walk) then return end
    local previous = v.origin
    local paths = {}
    for i, stop in ipairs(v.stops) do
        paths[i] = walk:Line(previous, stop.point)
        previous = stop.point
    end
    v.paths = paths
end

local function measure()
    local v, walk = Route.view, Route.walk
    if not (v and walk and setting("Walk")) or walk.busy or InCombatLockdown() then return end
    local previous = v.origin
    for _, stop in ipairs(v.stops) do
        if walk:Measure(previous, stop.point, function()
            -- The engine may call back immediately. Yield to the game between legs.
            C_Timer.After(0, function()
                if Route.walk ~= walk then return end
                refreshPaths()
                ns:Fire("QUEST_ROUTE_PATHS_CHANGED")
                measure()
            end)
        end) then return end
        previous = stop.point
    end
    if not Route.solving and walk.revision > Route.lastLearned and Route.rounds < 3 then
        Route.lastLearned, Route.rounds = walk.revision, Route.rounds + 1
        Route:Solve(false)
    end
end

function Route:Solve(progressOnly)
    local data, origin, walk = self.data, self.origin, self.walk
    if not (data and walk) then return end
    local old = self.view
    local previous = {}
    for _, stop in ipairs(old and old.stops or {}) do previous[#previous + 1] = stop.task.key end
    local state = prefs()
    local skipped, completed = state.skips, state.completed
    local tasks, actions, reasons = splitStarters(data, skipped, completed)
    local forced = self.forced
    self.solving = true
    queue("solve", function(tick)
        local metric = walk:Snapshot(tick)
        local function publish(plan)
            local v = { stops = plan.stops, actions = actions, byKey = {}, skipped = {}, origin = origin, cont = origin.cont,
                mapID = origin.mapID, forced = forced, why = {}, levels = data.levels, towns = walk.towns }
            for _, stop in ipairs(v.stops) do v.byKey[stop.task.key] = stop end
            for _, task in ipairs(actions) do v.byKey[task.key] = { task = task } end
            for _, t in ipairs(data.tasks) do
                if skipped[t.key] and t.candidates[1] then
                    local pt = t.candidates[1]
                    for _, p in ipairs(t.candidates) do
                        if ns.Distance(p.x,p.y,origin.x,origin.y) < ns.Distance(pt.x,pt.y,origin.x,origin.y) then pt = p end
                    end
                    local stop = { task = t, point = pt }
                    v.skipped[#v.skipped + 1] = stop
                    v.byKey[t.key] = stop
                end
            end
            for _, list in ipairs({data.why or {}, plan.why or {}, reasons}) do
                for _, why in ipairs(list) do v.why[#v.why + 1] = why end
            end
            self.view = v
            self.status = ("%d route stops in %s."):format(#v.stops, (C_Map.GetMapInfo(v.mapID) or {}).name or "this zone")
            if v.levels then self.status = self.status .. " Usual quest levels " .. v.levels .. "." end
            self.plannerWhy = plan.why
            if self.followed and (not v.byKey[self.followed] or v.byKey[self.followed].task.bagItem) then self.followed = nil end
            local choice = self.bagChoice and v.byKey[self.bagChoice]
            if not choice or not choice.task.bagItem or skipped[self.bagChoice] then self.bagChoice = nil end
            if self.forced and not v.byKey[self.forced] then self.forced = nil; v.forced = nil end
            refreshPaths()
            arrow(self.takeFocus)
            self.takeFocus = nil
            announce()
        end
        local options = { previous = previous, forced = forced, skips = skipped, completed = completed, slots = data.slots,
            worth = setting("Worth"), progressOnly = progressOnly and #previous > 0,
            previousWhy = self.plannerWhy, tick = tick, distance = function(a,b) return metric:Estimate(a,b) end,
            publish = function(plan) publish(plan); measure() end }
        local plan = ns.RoutePlanner.Plan(tasks, origin, options)
        publish(plan)
        self.solving = false
        measure()
    end)
end

-- Differentiate an ordinary kill from a changed task set. A repeated
-- QUEST_LOG_UPDATE with identical evidence must not restart the optimizer.
local function signatures(data, tick)
    local structure, progress = {}, {}
    for _, t in ipairs(data.tasks) do
        local camps = {}
        if t.bagItem then
            -- Moving a bag is not a change to quest geometry.
            camps[1] = "bag/" .. t.bagItem
        else
            for i, p in ipairs(t.candidates) do
                camps[i] = ("%.1f/%.1f/%.1f"):format(p.x, p.y, p.penalty or 0)
            end
        end
        table.sort(camps)
        structure[#structure+1] = table.concat({t.key, t.optional and "?" or "+", table.concat(t.after or {}, ",")}, ":")
        progress[#progress+1] = table.concat({t.key, t.label, t.progress or "", table.concat(camps, ";")}, ":")
        tick()
    end
    table.sort(structure)
    table.sort(progress)
    return table.concat(structure, "|"), table.concat(progress, "|") .. "|" .. table.concat(data.why or {}, "|")
end

local function collect(force)
    if not enabled() then clear("Quest route is off."); return end
    local pos = player()
    if not pos then clear("Waiting for your position."); return end
    local target = prefs().destination
    if target and pos.mapID ~= target then
        clear("Your quest route starts when you enter " .. ((C_Map.GetMapInfo(target) or {}).name or "the selected zone") .. ".")
        return
    end
    if Route.context ~= pos.mapID or (Route.origin and pos.cont ~= Route.origin.cont) then
        clear("Finding quests in this zone…")
        Route.context = pos.mapID
        ns.QuestRouteData:Invalidate()
    end
    if not Route.walk then Route.walk = ns.QuestRouteWalking.New(pos.cont, pos.mapID) end
    if jobs.collect and not force then Route.collectAgain = true; return end
    queue("collect", function(tick)
        local data, reason = ns.QuestRouteData:Collect(pos.mapID, pos, {
            turnins = setting("Turnins"), pickups = setting("Pickups"), avoidTowns = setting("AvoidTowns"),
            levelWindow = setting("LevelWindow"), levelAbove = setting("Above"), levelBelow = setting("Below"),
        }, tick)
        if not data then
            clear(reason or "Waiting for Questie.")
            Route.context = pos.mapID
            return
        end
        if Route.collectAgain then
            Route.collectAgain = nil
            Route:Request(0.2)
        end
        local shape, stamp = signatures(data, tick)
        local same = shape == Route.footprint
        local oldOrigin = Route.origin
        local moved = setting("Move") and oldOrigin and ns.Distance(pos.x,pos.y,oldOrigin.x,oldOrigin.y) >= MOVE_YARDS
        local progressOnly = same and not force and not moved and data.slots == (Route.data and Route.data.slots)
        if not same or moved or not Route.data or data.slots ~= Route.data.slots then Route.rounds = 0 end
        local state = prefs()
        for _, marks in ipairs({ state.skips, state.completed }) do
            for k, entry in pairs(marks) do
                if data.activeIDs[entry.id] then
                    entry.logged = true
                elseif entry.logged then
                    local ok, logged = pcall(C_QuestLog and C_QuestLog.IsOnQuest, entry.id)
                    if ok and ns.Readable(logged) and logged == false then marks[k] = nil end
                elseif C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
                    local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, entry.id)
                    if ok and ns.Readable(done) and done == true then marks[k] = nil end
                end
            end
        end
        if Route.walk:SetTowns(data.towns, tick) then
            progressOnly, Route.rounds = false, 0
        end
        if progressOnly and stamp == Route.signature and (Route.view or Route.solving) then
            Route.data = data
            return
        end
        Route.data, Route.origin = data, pos
        Route.footprint, Route.signature = shape, stamp
        Route:Solve(progressOnly)
    end)
end

function Route:Request(delay, force)
    if not enabled() then return end
    self.pendingForce = self.pendingForce or force
    if self.timer and delay > 0 then return end
    local ticket = {}
    self.timer = ticket
    C_Timer.After(delay, function()
        if Route.timer ~= ticket then return end
        Route.timer = nil
        local needed = Route.pendingForce
        Route.pendingForce = false
        collect(needed)
    end)
end

function Route:Start(mapID)
    prefs().destination = mapID
    self.takeFocus, self.dismissed = true, nil
    if enabled() then self:Request(0, true) else ns:SetSetting("questRoute", true) end
end
function Route:Stop()
    ns:SetSetting("questRoute", false)
end

function Route:Click(key, action)
    local stop = self.view and self.view.byKey[key]
    if not stop then return end
    local state = prefs()
    local skips = state.skips
    if state.completed[key] then return end
    if stop.task.bagItem and action == "follow" then
        self.bagChoice = key
        arrow(false)
        return
    end
    if action == "follow" then
        self.followed, self.dismissed = key, nil
        arrow(true)
        return
    elseif action == "skip" or action == "complete" then
        if action == "complete" then
            if skips[key] then return end
            state.completed[key] = { id = stop.task.questID, logged = not stop.task.optional }
        elseif skips[key] then skips[key] = nil
        else skips[key] = { id = stop.task.questID, logged = not stop.task.optional } end
        if self.forced == key then self.forced = nil end
        if self.followed == key then self.followed = nil end
    elseif action == "next" then
        self.forced = self.forced ~= key and key or nil
        self.followed, self.dismissed, self.takeFocus = nil, nil, true
        skips[key] = nil
    else return end
    self.rounds = 0
    self:Solve(false)
end

function Route:Command(arg)
    if arg == "" or arg == "on" then self:Start(); ns.Print("Zone quest route enabled for your current zone.")
    elseif arg == "off" then self:Stop(); ns.Print("Zone quest route off.")
    elseif arg == "reset" then
        local state = prefs()
        state.skips, state.completed = {}, {}
        self.forced, self.followed, self.dismissed = nil, nil, nil
        self:Request(0, true)
        ns.Print("Reset skipped and manually completed quest route stops.")
    elseif arg == "why" or arg:match("^why%s+%d+$") then
        local list = self.view and self.view.why
        if not list or #list == 0 then ns.Print(self:Status() .. (self.view and " No omitted quests reported." or "")); return end
        local n = math.max(1, math.min(math.ceil(#list / 12), tonumber(arg:match("^why%s+(%d+)$")) or 1))
        ns.Print(("Quest route exclusions, page %d of %d"):format(n, math.ceil(#list / 12)))
        for i = (n-1)*12+1, math.min(n*12,#list) do ns.Print(list[i]) end
        if n*12 < #list then ns.Print("More: /mqol route why " .. (n+1)) end
    else ns.Print("Use /mqol route, /mqol route off, /mqol route reset or /mqol route why.") end
end

function Route:OnLogin()
    local function update() self:Request(0.95) end
    for _, event in ipairs({"QUEST_LOG_UPDATE","PLAYER_LEVEL_UP","SKILL_LINES_CHANGED","UPDATE_FACTION","BAG_UPDATE_DELAYED"}) do
        ns:RegisterEvent(event, update)
    end
    ns:RegisterEvent("QUEST_ACCEPTED", function()
        if enabled() then ns.QuestRouteData:Invalidate(); update() end
    end)
    for _, event in ipairs({"QUEST_TURNED_IN","QUEST_REMOVED"}) do
        ns:RegisterEvent(event, function(_, id)
            if ns.Readable(id) then
                local state = prefs()
                for _, marks in ipairs({ state.skips, state.completed }) do
                    for k, e in pairs(marks) do if e.id == id then marks[k] = nil end end
                end
            end
            if enabled() then ns.QuestRouteData:Invalidate(); update() end
        end)
    end
    for _, event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","UNIT_PHASE"}) do
        ns:RegisterEvent(event, function(_, unit)
            if enabled() and (event ~= "UNIT_PHASE" or ns.Readable(unit) and unit == "player") then
                ns.QuestRouteData:Invalidate()
                self:Request(0.2, true)
            end
        end)
    end
    ns:On("SETTING_CHANGED", function(key)
        if key == "questRoute" then
            if enabled() then self.takeFocus = true; self:Request(0, true)
            else self.timer = nil; clear("Quest route is off.") end
        elseif enabled() and (key:match("^questRoute") or key == "routeStyle") then
            if key == "questRouteArrow" or key == "questRouteOutline" then
                self.followed, self.dismissed, self.bagChoice = nil, nil, nil
                arrow(key == "questRouteArrow" and setting("Arrow"))
                announce()
            elseif key == "questRouteDashed" or key == "questRouteShowSkipped" or key == "questRouteOpacity"
                or key == "questRouteMarkerSize" then announce()
            else
                if self.walk then self.walk:Cancel(); self.walk = nil end
                self.rounds, self.lastLearned = 0, 0
                self:Request(0, true)
            end
        end
    end)
    ns:On("WAYPOINT_REMOVED", function(rec)
        if not self.removing and rec and rec.source == SOURCE then self.dismissed = rec.routeKey; self.followed = nil end
    end)
    ns:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if self.syncAfterCombat then
            arrow(self.focusAfterCombat)
            self.syncAfterCombat, self.focusAfterCombat = nil, nil
        end
        measure()
    end)
    if enabled() then self:Request(0, true) else removeArrow() end
    C_Timer.NewTicker(1.25, ns.Guarded(function()
        if not enabled() or self.timer or jobs.collect then return end
        local pos = player()
        if not pos then return end
        local target = prefs().destination
        if target and pos.mapID ~= target and not self.view then return end
        if not self.origin or pos.mapID ~= self.origin.mapID
            or setting("Move") and ns.Distance(pos.x,pos.y,self.origin.x,self.origin.y) >= MOVE_YARDS then
            self:Request(0, true)
        end
    end, "Wayfinder zone quest route"))
end

end)
