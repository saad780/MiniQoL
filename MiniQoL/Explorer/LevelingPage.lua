local _, ns = ...
if not ns.Explorer.loaded then return end
local Guide, T = ns.Explorer.Leveling, ns.Theme
local SOURCE, TAB = "nextup", "leveling"
local SKIP_SECONDS = 30 * 60
local filters = { "All", "Quests", "Grinding", "Dungeons" }
local names = { pickup = "Pick up", objective = "Finish", turnin = "Turn in", rare = "Rare", grind = "Grind" }
local skipped, filter = {}, "All"

local function combat() return InCombatLockdown and InCombatLockdown() end
local function nav() return Wayfinder and Wayfinder.db and Wayfinder.Navigation end
local function visible() return ns:Showing(TAB) end
local function paint() if visible() then ns:Refresh() end end

local function ignoredQuests(create)
    local key = ns.Characters and ns.Characters.PlayerKey()
    if not (key and ns.db) then return end
    if type(ns.db.nextUpIgnored) ~= "table" then
        if not create then return end
        ns.db.nextUpIgnored = {}
    end
    local ignored = ns.db.nextUpIgnored[key]
    if type(ignored) ~= "table" and create then
        ignored = {}
        ns.db.nextUpIgnored[key] = ignored
    end
    if type(ignored) == "table" then return ignored end
end

local function stop()
    Guide.following = nil
    local navigation = nav()
    local record = navigation and navigation:GetSourceWaypoint(SOURCE)
    if record then navigation:RemoveWaypoint(record, true) end
end

local function place(row, focus, tracking)
    local navigation, p = nav(), row.point
    if not (navigation and p) then return end
    local current = navigation:GetWaypoint()
    if focus and current and current.source == "corpse" then
        ns:Print("Follow this recommendation after you recover your corpse.")
        return false
    end
    local label = row.kind == "turnin" and #row.ids > 1 and row.title
        or (names[row.kind] and (names[row.kind] .. " " .. row.title) or row.title)
    local record = navigation:PlaceSourceWaypoint(SOURCE, p.cont, p.x, p.y, label, p.mapID, {
        focus = focus, kept = row.ids ~= nil, goal = row.step, note = "Mini QoL · Next Up",
    })
    if not record then return false end
    record.nextUpIDs = tracking and tracking.ids or row.ids
    record.nextUpKey, record.area = row.key, p.area
    record.nextUpRun = tracking and tracking.run or nil
    return true
end

local function followed(result)
    local tracking = Guide.following
    if not tracking then return end
    if not tracking.ids then return result.byKey[tracking.key] end
    local byQuest = tracking.run and result.byTurnIn or result.byQuest
    for _, id in ipairs(tracking.ids) do
        local row = byQuest[id]
        if row then return row end
    end
    if tracking.run then return result.turnIns[1] end
end

function Guide:Follow(row)
    if combat() then ns:Print("Set this waypoint after combat."); return end
    if self.result and followed(self.result) == row then stop(); paint(); return end
    local run = self.following and self.following.run and row.kind == "turnin"
    local tracking = { key = row.key, ids = row.ids, run = run }
    if place(row, true, tracking) then
        self.following = tracking
        paint()
    end
end

function Guide:StartTurnIns()
    if combat() then ns:Print("Start the turn-in run after combat."); return end
    local row = self.result and self.result.turnIns[1]
    if not row then return end
    local tracking = { key = row.key, ids = row.ids, run = true }
    if place(row, true, tracking) then
        self.following = tracking
        self:Request()
        paint()
    end
end

local function collect()
    Guide.timer = nil
    if combat() or Guide.pending or not (visible() or Guide.following) then return end
    local origin = Guide:Position()
    if not origin then return end
    local exclusions = {}
    local now = GetTime()
    for key, untilTime in pairs(skipped) do
        if untilTime > now then exclusions[key] = true else skipped[key] = nil end
    end
    local worker = Wayfinder.Background
    if not worker then return end
    Guide.pending = worker:Queue("next up", function()
        local work = coroutine.create(function()
            local started = debugprofilestop()
            return Guide:Collect(origin, exclusions, function()
                if debugprofilestop() - started >= 0.8 then
                    coroutine.yield()
                    started = debugprofilestop()
                end
            end, Guide.following and Guide.following.run, ignoredQuests())
        end)
        while true do
            local ok, result = coroutine.resume(work)
            if not ok then
                Guide.pending, Guide.lastRun, Guide.error = nil, GetTime(), true
                paint()
                error(result)
            end
            if coroutine.status(work) == "dead" then
                Guide.pending, Guide.lastRun, Guide.error = nil, GetTime(), nil
                local here = Guide:Position()
                if here and origin.cont == here.cont and origin.mapID == here.mapID then
                    Guide.result = result
                    local row = followed(result)
                    if not combat() and Guide.following then
                        local tracking = Guide.following
                        if row then
                            if tracking.run then tracking.ids, tracking.key = row.ids, row.key end
                            place(row, false, tracking)
                        elseif tracking.run and result.turnInCount ~= nil then
                            stop()
                            ns:Print("No more mapped turn-ins in this run.")
                        end
                    end
                end
                paint()
                if Guide.again then Guide.again = nil; Guide:Request() end
                return
            end
            coroutine.yield("frame")
        end
    end)
end

function Guide:Request()
    if not (visible() or self.following) then return end
    if self.pending then self.again = true; return end
    if self.timer then return end
    self.timer = C_Timer.NewTimer(0.35, collect)
end

function Guide:Start()
    if self.events then return end
    local frame = CreateFrame("Frame")
    self.events = frame
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN",
        "QUEST_REMOVED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "UPDATE_EXHAUSTION" }) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", function(_, event, id)
        if event == "PLAYER_ENTERING_WORLD" then
            local navigation = nav()
            local record = navigation and navigation:GetSourceWaypoint(SOURCE)
            if record and record.nextUpKey then
                self.following = { key = record.nextUpKey, ids = record.nextUpIDs, run = record.nextUpRun }
            end
        elseif (event == "QUEST_TURNED_IN" or event == "QUEST_REMOVED") and self.following and self.following.ids
            and not (issecretvalue and issecretvalue(id)) then
            local remaining = {}
            for _, questID in ipairs(self.following.ids) do
                if questID ~= id then remaining[#remaining + 1] = questID end
            end
            if #remaining == 0 and not self.following.run then
                if combat() then self.stopAfterCombat = true else stop() end
            else
                self.following.ids = remaining
            end
        elseif event == "PLAYER_REGEN_ENABLED" and self.stopAfterCombat then
            self.stopAfterCombat = nil
            stop()
        end
        self:Request()
    end)
    if Wayfinder and Wayfinder.On then
        Wayfinder:On("WAYPOINT_REMOVED", function(record)
            if record and record.source == SOURCE then self.following = nil; paint() end
        end)
    end
    C_Timer.NewTicker(3, function()
        if not visible() or self.pending or self.timer or combat() then return end
        local p = self:Position()
        local old = self.result and self.result.origin
        if p and (not old or old.mapID ~= p.mapID or self.Distance(old, p) >= 70
            or GetTime() - (self.lastRun or 0) >= 12) then self:Request() end
    end)
end

local function duration(seconds)
    if seconds < 60 then return ("%d s"):format(math.floor(seconds + 0.5)) end
    return ("%.1f min"):format(seconds / 60)
end

local function summary(row)
    if row.kind == "dungeon" then
        local xp = row.questXP > 0 and (" · %s%d quest XP"):format(row.estimatedXP and "~" or "", row.questXP) or ""
        return row.step .. xp
    end
    if not row.rate then return "Ready to turn in · " .. duration(row.trip) .. " walk" end
    local xp = ("%s%d XP"):format(row.estimatedXP and "~" or "", math.floor(row.xp + 0.5))
    return ("%s · ~%d XP/min · %s total%s"):format(xp, math.floor(row.rate + 0.5),
        duration(row.trip + row.work), row.partial and " · partial route" or "")
end

local function snooze(row, forever)
    if combat() then ns:Print("Skip this recommendation after combat."); return end
    if forever then
        local ignored = ignoredQuests(true)
        if not ignored then return end
        local id = row.ids[1]
        ignored[id] = row.title
        skipped["quest:" .. id] = nil
    else
        local untilTime = GetTime() + SKIP_SECONDS
        if row.ids then
            for _, id in ipairs(row.ids) do skipped["quest:" .. id] = untilTime end
        else
            skipped[row.key] = untilTime
        end
    end
    if Guide.result and followed(Guide.result) == row then stop() end
    row.hidden = true
    Guide:Request()
    paint()
end

local function clearTemporarySkips()
    skipped = {}
    Guide:Request()
    paint()
end

local function restoreSkips(button)
    local ignored = ignoredQuests()
    if not (ignored and next(ignored)) then clearTemporarySkips(); return end
    if combat() then ns:Print("Restore quests after combat."); return end
    local ids = {}
    for id in pairs(ignored) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return ignored[a] == ignored[b] and a < b or ignored[a] < ignored[b] end)
    ns.ContextMenu(button, function(_, root)
        if next(skipped) then root:CreateButton("Clear temporary skips", clearTemporarySkips) end
        root:CreateTitle("Suggest again")
        for _, id in ipairs(ids) do
            root:CreateButton(ignored[id], function()
                ignored[id] = nil
                Guide:Request()
                paint()
            end)
        end
    end)
end

local function controls(y)
    local row = ns:Row("nextup.controls", 28)
    row:SetPoint("TOPLEFT", 0, -y)
    if not row.buttons then
        row.buttons = {}
        for i, value in ipairs(filters) do
            local button = T:Button(row, value, 80, 25, function() filter = value; paint() end)
            button:SetPoint("TOPLEFT", (i - 1) * 86, 0)
            row.buttons[value] = button
        end
        row.stop = T:Button(row, "Stop following", 105, 25, function()
            if combat() then ns:Print("Stop this waypoint after combat."); return end
            stop(); paint()
        end)
        row.stop:SetPoint("TOPRIGHT", -91, 0)
        row.refresh = T:Button(row, "Refresh", 86, 25, function() Guide:Request(); paint() end)
        row.refresh:SetPoint("TOPRIGHT", 0, 0)
        row.undo = T:Button(row, "Restore skips", 99, 25, restoreSkips)
        row.undo:SetPoint("TOPRIGHT", -200, 0)
    end
    for value, button in pairs(row.buttons) do button:SetEnabled(filter ~= value) end
    row.stop:SetShown(Guide.following ~= nil)
    local ignored = ignoredQuests()
    row.undo:SetShown(next(skipped) ~= nil or (ignored and next(ignored) ~= nil) or false)
    row.refresh:SetEnabled(not Guide.pending and not Guide.timer and not combat())
    return y + 33
end

local function card(index, row, y, active, first)
    local frame = ns:Row("nextup.card." .. index, 60)
    if not frame.title then
        frame.title = T:Text(frame, "", "GameFontHighlight", 455, T.TEXT)
        frame.title:SetPoint("TOPLEFT", 10, -6)
        frame.title:SetWordWrap(false)
        frame.detail = T:Text(frame, "", "GameFontHighlightSmall", 455, T.MUTED)
        frame.detail:SetPoint("TOPLEFT", 10, -24)
        frame.detail:SetWordWrap(false)
        frame.metrics = T:Text(frame, "", "GameFontHighlightSmall", 455, T.MUTED)
        frame.metrics:SetPoint("TOPLEFT", 10, -40)
        frame.metrics:SetWordWrap(false)
        frame.follow = T:Button(frame, "Follow", 76, 24, function() Guide:Follow(frame.data) end)
        frame.follow:SetPoint("RIGHT", -10, 0)
        frame.skip = T:Button(frame, "Skip", 60, 24, function(button, mouse)
            local item = frame.data
            if mouse == "RightButton" then
                if (item.kind ~= "pickup" and item.kind ~= "objective") or combat() then return end
                ns.ContextMenu(button, function(_, root)
                    root:CreateButton("Never suggest this quest", function() snooze(item, true) end)
                end)
            else
                snooze(item)
            end
        end)
        frame.skip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        frame.skip:SetPoint("RIGHT", frame.follow, "LEFT", -5, 0)
        T:Tip(frame, function() return frame.title:GetText() end, function()
            local item = frame.data
            if item.kind == "dungeon" then return table.concat(item.questNames, "\n") end
            if not item.point then return item.step .. "\nUses visible enemies and your recent kill pace when available." end
            local note = item.partial and "\nSome quest locations are missing, so the estimate includes extra time." or ""
            local hint = (item.kind == "pickup" or item.kind == "objective") and "\nRight-click Skip to hide this quest until restored." or ""
            return ("%s\nEstimated walking: %s\nEstimated work: %s%s%s"):format(item.step,
                duration(item.trip), duration(item.work), note, hint)
        end)
    end
    T:Chrome(frame, (first or active) and { 0.20, 0.15, 0.075, 0.72 } or { 0.075, 0.075, 0.08, 0.58 },
        (first or active) and { 0.44, 0.34, 0.18, 0.9 } or { 0.18, 0.18, 0.19, 0.75 })
    frame.data = row
    local title = row.title
    if row.kind == "turnin" and #row.ids == 1 then title = "Turn in " .. title
    elseif row.kind == "pickup" then title = "Pick up " .. title
    elseif row.kind == "objective" then title = "Finish " .. title end
    frame.title:SetText(title)
    frame.title:SetTextColor(T.Color((first or active) and T.GOLD or T.TEXT))
    frame.detail:SetText(row.kind == "dungeon" and summary(row) or row.step)
    frame.metrics:SetText(row.kind == "dungeon" and table.concat(row.questNames, ", ") or summary(row))
    frame.follow:SetShown(row.point ~= nil)
    frame.follow:SetText(active and "Stop" or (row.kind == "dungeon" and "Waypoint" or "Follow"))
    frame.skip:SetShown(row.rate ~= nil)
    frame:SetPoint("TOPLEFT", 0, -y)
    return y + 66
end

function Guide:Render(y)
    if not nav() then return ns:Note("nextup.maps", "Enable Maps to find quest locations and follow recommendations.", y) end
    local origin = self:Position()
    if not origin then return ns:Note("nextup.pos", "Waiting for your map position.", y) end
    local result = self.result
    if not result or Guide.Distance(result.origin, origin) == math.huge or result.origin.mapID ~= origin.mapID then
        if not self.lastRun or GetTime() - self.lastRun >= 2 then self:Request() end
        result = nil
    end
    y = controls(y)
    if not result then
        local message = self.error and "Quest data could not be read. Choose Refresh to retry."
            or combat() and "Recommendations update after combat." or "Checking quests and nearby enemies…"
        return ns:Note("nextup.status", message, y)
    end
    local shown, active = 0, followed(result)
    if filter == "All" or filter == "Quests" then
        local running = self.following and self.following.run
        if running then
            y = ns:Section("nextup.turnins", ("Turn-in run · %d ready"):format(result.turnInCount or 0), y)
            if active then shown, y = 1, card(1, active, y, true) end
            for _, row in ipairs(result.turnIns) do
                if row ~= active then shown = shown + 1; y = card(shown, row, y) end
            end
            return y
        elseif result.offerTurnIns then
            y = ns:Notice("nextup.offerTurnIns", ("Free up quest log space. %d finished quests have a turn-in waypoint.")
                :format(result.turnInCount), y, T.GOLD_SOFT, "Start turn-in run", function() self:StartTurnIns() end)
        end
    end
    if result.message and filter ~= "Dungeons" then
        y = ns:Note("nextup.status", result.message, y)
    elseif filter ~= "Dungeons" then
        for _, row in ipairs(result.rows) do
            local quest = row.ids ~= nil
            if not row.hidden and (filter == "All" or filter == (quest and "Quests" or "Grinding")) then
                if shown == 0 then y = ns:Section("nextup.ranked", "Estimated XP per minute", y) end
                shown = shown + 1
                y = card(shown, row, y, active == row, shown == 1)
                if shown >= 6 then break end
            end
        end
        if shown == 0 then y = ns:Note("nextup.empty", "No XP recommendations in this view.", y) end
        if filter ~= "Grinding" and result.reason then
            y = ns:Note("nextup.questie", result.hasQuestie and result.reason
                or "Questie and QuestieDB add nearby pickups and more precise objective locations.", y)
        elseif filter ~= "Grinding" and result.logFull then
            y = ns:Note("nextup.full", "Your quest log is full. Pickups return when there is room.", y)
        end
    end
    if filter == "All" or filter == "Dungeons" then
        y = ns:Section("nextup.dungeons", "Dungeons", y)
        for i = 1, math.min(#result.dungeons, filter == "All" and 3 or #result.dungeons) do
            local row = result.dungeons[i]
            y = card(shown + i, row, y, active == row)
        end
        if #result.dungeons == 0 then y = ns:Note("nextup.noDungeons", "No recommended dungeons at your level.", y) end
    end
    return y
end
