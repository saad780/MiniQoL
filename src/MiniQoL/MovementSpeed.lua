local _, ns = ...
local Speed = {}
ns.MovementSpeed = Speed

local RUN_SPEED = 7
local DEFAULT_POINT = { "TOP", "TOP", 0, -64 }
local DEFAULTS = { enabled = false, hideNormal = true, hideStill = true, colors = false, size = 12 }

function Speed:Place()
    local point, relativePoint, x, y = unpack(self.db.point or DEFAULT_POINT)
    self.frame:ClearAllPoints()
    self.frame:SetPoint(point, UIParent, relativePoint, x, y)
end

function Speed:StopMoving()
    if not self.moving then return end
    self.moving = nil
    self.frame:StopMovingOrSizing()
    self.frame:SetUserPlaced(false)
    local point, _, relativePoint, x, y = self.frame:GetPoint()
    self.db.point = { point, relativePoint, x, y }
end

function Speed:Build()
    local frame = CreateFrame("Frame", nil, UIParent)
    self.frame = frame
    frame:Hide()
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        if not self.unlocked then return end
        frame:StartMoving()
        self.moving = true
    end)
    frame:SetScript("OnDragStop", function() self:StopMoving() end)
    frame:SetScript("OnHide", function() self:StopMoving() end)

    frame.preview = frame:CreateTexture(nil, "BACKGROUND")
    frame.preview:SetAllPoints()
    frame.preview:SetColorTexture(0.12, 0.09, 0.05, 0.85)
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetPoint("CENTER")
    self:Place()
end

function Speed:Update()
    local current = GetUnitSpeed and GetUnitSpeed("player")
    local percent
    if not (issecretvalue and issecretvalue(current)) and type(current) == "number" then
        percent = math.floor(current / RUN_SPEED * 100 + 0.5)
    end

    local db, frame = self.db, self.frame
    if not self.unlocked and (not percent or (db.hideNormal and percent == 100) or (db.hideStill and current == 0)) then
        if frame:IsShown() then frame:Hide() end
        return
    end

    local shown = percent or 100
    if self.lastPercent ~= shown or self.lastColors ~= db.colors then
        self.lastPercent, self.lastColors = shown, db.colors
        frame.text:SetFormattedText("%d%%", shown)
        if db.colors and shown > 100 then
            frame.text:SetTextColor(0.45, 1, 0.55)
        elseif db.colors and shown < 100 then
            frame.text:SetTextColor(1, 0.65, 0.35)
        else
            frame.text:SetTextColor(1, 1, 1)
        end
    end
    if not frame:IsShown() then frame:Show() end
end

function Speed:Apply()
    local db = self.db
    if not db.enabled then
        if self.ticker then self.ticker:Cancel(); self.ticker = nil end
        self.unlocked = false
        if self.frame then self.frame:Hide() end
        return
    end
    if not self.frame then self:Build() end
    if not self.unlocked then self:StopMoving() end
    local frame = self.frame
    frame:EnableMouse(self.unlocked == true)
    frame:SetFrameStrata(self.unlocked and "FULLSCREEN_DIALOG" or "MEDIUM")
    frame.preview:SetShown(self.unlocked == true)
    frame.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", db.size, "OUTLINE")
    frame:SetSize(db.size * 4, db.size + 6)
    self:Update()
    -- Keep sampling while the readout is hidden so it can reappear on its own.
    if not self.ticker then self.ticker = C_Timer.NewTicker(0.1, function() self:Update() end) end
end

function Speed:Start()
    if self.db then return end
    local db = type(ns.db.speed) == "table" and ns.db.speed or {}
    for key, value in pairs(DEFAULTS) do
        if type(db[key]) ~= type(value) then db[key] = value end
    end
    db.size = math.max(8, math.min(24, math.floor(db.size + 0.5)))
    ns.db.speed, self.db = db, db
    self:Apply()
end

local function Feature(spec)
    spec.page = "speed"
    if not spec.available then spec.available = function() return Speed.db and Speed.db.enabled end end
    ns:RegisterFeature(spec)
end

local function Check(key, group, label, tooltip, available)
    Feature({ id = "speed." .. key, group = group, kind = "check", label = label, tooltip = tooltip,
        available = available, get = function() return Speed.db[key] end,
        set = function(value) Speed.db[key] = value == true; Speed:Apply() end })
end

Check("enabled", nil, "Show movement speed", "Shows a small percentage on screen.", function() return Speed.db ~= nil end)
Check("hideNormal", "Visibility", "Hide at 100%", "Hides the indicator when you move at normal running speed.")
Check("hideStill", "Visibility", "Hide while standing still", "Hides the indicator at zero movement speed.")
Check("colors", "Appearance", "Color by speed", "Green above 100%, orange below it, and white at 100%.")
Feature({ id = "speed.size", group = "Appearance", kind = "slider", label = "Text size", min = 8, max = 24, step = 1,
    format = function(value) return ("%d px"):format(value) end,
    get = function() return Speed.db.size end,
    set = function(value) Speed.db.size = math.floor(value + 0.5); Speed:Apply() end })
Feature({ id = "speed.unlocked", group = "Position", kind = "check", label = "Unlock to move",
    tooltip = "Drag the highlighted percentage to move it. Untick this to lock it in place.",
    get = function() return Speed.unlocked == true end,
    set = function(value) Speed.unlocked = value == true; Speed:Apply() end })
Feature({ id = "speed.reset", group = "Position", kind = "action", label = "Position", button = "Reset",
    tooltip = "Moves the indicator back near the top center of the screen.",
    run = function()
        Speed:StopMoving()
        Speed.db.point = nil
        Speed:Place()
    end })
