-- Mini QoL's own window for NPC chat and quests, in place of the game's
-- GossipFrame and QuestFrame. It takes the same corner of the screen, reads
-- the same data the game's windows read and makes the same calls their
-- buttons make, so quest givers, vendors, flight masters and confirmations
-- all behave as before. Keys are part of the window: 1-9 and 0 pick options
-- and reward choices, Space accepts, continues or completes, Escape leaves.
--
-- The game's windows are kept from opening by unregistering only the events
-- that open them (GOSSIP_SHOW on the gossip manager, the four quest page
-- events on QuestFrame), the way DialogueUI and Immersion do. Switching the
-- window off registers exactly those events again. If the window ever fails
-- to draw a page, the events go back to the game and the conversation is
-- handed to its window, so an error never leaves an NPC unanswerable.
local _, ns = ...
local T = ns.Theme
local Guarded = ns.Guarded or function(fn) return fn end

local W = { pools = {}, keys = {}, held = {}, muted = {}, hooked = {}, elapsed = 0, closeToken = 0 }
ns.DialogueWindow = W

local MEDIA = (ns.media or "Interface\\AddOns\\MiniQoL\\Media\\") .. "Dialogue\\"
local SOLID = "Interface\\Buttons\\WHITE8X8"
local HAIRLINE = { bgFile = SOLID, edgeFile = SOLID, tile = false, edgeSize = 1 }

-- About the size of the game's quest window (338 x 496), a little wider for
-- the two-column reward grid.
local WIDTH, HEIGHT = 356, 500
local HEADER_H, FOOTER_H, PAD = 64, 50, 22
local CONTENT_W = WIDTH - PAD * 2 - 4
local CELL_GAP, CELL_H = 8, 42
local CELL_W = (CONTENT_W - CELL_GAP) / 2
local MAX_KEYS = 10

-- The events that open the game's windows. Only these are taken from them:
-- the closing events stay, and close nothing because nothing opened.
local GOSSIP_OPEN = { "GOSSIP_SHOW" }
local QUEST_OPEN = { "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }
local PAGE_OF = { GOSSIP_SHOW = "gossip", QUEST_GREETING = "greeting", QUEST_DETAIL = "detail",
    QUEST_PROGRESS = "progress", QUEST_COMPLETE = "reward" }
local QUEST_PAGE = { greeting = true, detail = true, progress = true, reward = true }

---------------------------------------------------------------------------
-- Looks
---------------------------------------------------------------------------
-- Both looks share the dark bronze header and footer of every Mini QoL
-- window; they differ in the page between them. Parchment is ink on paper,
-- Bronze is the panel's own warm near-black.
local LOOKS = {
    parchment = {
        page = { texture = MEDIA .. "Parchment" },
        -- The brightest a coloured word may be on this paper (relative
        -- luminance): item qualities are made for dark windows, and the
        -- uncommon green read at about 2:1 here. 0.04 keeps them near 5.7:1
        -- on the tan page.
        ink = 0.04,
        -- Quest levels keep the game's bright difficulty colours on this.
        badge = { 0.16, 0.11, 0.06, 0.90 },
        title = { 0.33, 0.16, 0.05 },
        text = { 0.20, 0.13, 0.07 },
        heading = { 0.41, 0.22, 0.07 },
        muted = { 0.34, 0.26, 0.17 },
        faint = { 0.37, 0.33, 0.28 },
        alert = { 0.55, 0.10, 0.05 },
        rule = { 0.47, 0.32, 0.14, 0.85 },
        hover = { 0.55, 0.34, 0.10, 0.13 },
        bar = { 0.62, 0.40, 0.12, 0.9 },
        cell = { 0.42, 0.28, 0.12, 0.08 },
        cellEdge = { 0.47, 0.34, 0.18, 0.45 },
        cellHover = { 0.47, 0.34, 0.18, 0.85 },
        -- The chosen reward turns into a dark card, cut from the header's
        -- cloth, with its name back in the game's own colour: a tint of the
        -- paper was too close to the mouse-over to tell which was picked.
        selected = { 0.10, 0.077, 0.052, 0.96 },
        selectedEdge = { 0.85, 0.66, 0.30, 1 },
        selectedDark = true,
        thumb = { 0.36, 0.24, 0.11, 0.55 },
        shade = { 0.30, 0.18, 0.06 },
        shadow = false,
    },
    bronze = {
        page = { color = { 0.060, 0.054, 0.045, 0.98 } },
        ink = false,
        title = T.GOLD,
        text = T.TEXT,
        heading = T.GOLD_SOFT,
        muted = T.MUTED,
        faint = T.FAINT,
        alert = T.BAD,
        rule = { 0.74, 0.60, 0.32, 0.55 },
        hover = T.BG_HOVER,
        bar = T.GOLD,
        cell = { 0.70, 0.56, 0.26, 0.05 },
        cellEdge = { 0.42, 0.35, 0.21, 0.8 },
        cellHover = { 0.62, 0.50, 0.28, 1 },
        selected = { 0.70, 0.55, 0.23, 0.32 },
        selectedEdge = T.GOLD,
        thumb = { 0.74, 0.62, 0.35, 0.45 },
        shade = { 0, 0, 0 },
        shadow = true,
    },
}
W.looks = LOOKS
-- The strips above and below the page, the same in both looks.
local CHROME = { 0.095, 0.074, 0.052, 0.99 }
local EDGE = { 0.56, 0.43, 0.22, 1 }
local EDGE_INNER = { 0.16, 0.11, 0.06, 1 }
local NAME = { 0.97, 0.85, 0.56 }
local SUBTITLE = { 0.72, 0.62, 0.45 }

local function Color(c, alpha)
    return c[1], c[2], c[3], alpha or c[4] or 1
end

-- Relative luminance (as in WCAG contrast): 0 for black, 1 for white.
local function Luminance(c)
    local function linear(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
    return 0.2126 * linear(c[1]) + 0.7152 * linear(c[2]) + 0.0722 * linear(c[3])
end

-- The same hue, darkened until it is no brighter than `limit`: a bright
-- green or blue made for dark windows becomes an ink that reads on paper.
local function Ink(c, limit)
    if Luminance(c) <= limit then return c end
    local low, high = 0, 1
    for _ = 1, 12 do
        local mid = (low + high) / 2
        if Luminance({ c[1] * mid, c[2] * mid, c[3] * mid }) > limit then high = mid else low = mid end
    end
    return { c[1] * low, c[2] * low, c[3] * low }
end
W.Ink, W.Luminance = Ink, Luminance

---------------------------------------------------------------------------
-- Safe reads
---------------------------------------------------------------------------
-- Forever applies Midnight's secret values to some unit and quest data.
-- A secret can be shown (SetText takes it) but not compared or measured.
local function readable(value)
    return not (issecretvalue and issecretvalue(value)) and not (canaccessvalue and not canaccessvalue(value))
end

local function Has(value)
    if not readable(value) then return true end -- a secret is never nil
    return value ~= nil and value ~= ""
end

local function Number(value)
    if not readable(value) or type(value) ~= "number" then return 0 end
    return value
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end

local function Height(region, fallback)
    local value = region and region.GetStringHeight and region:GetStringHeight()
    if not readable(value) or type(value) ~= "number" or value <= 0 then return fallback or 14 end
    return value
end

local function Sound(kit)
    if PlaySound and SOUNDKIT and SOUNDKIT[kit] then pcall(PlaySound, SOUNDKIT[kit]) end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
function W:Settings()
    return ns.db and ns.db.dialogue
end

-- The window replaces the game's while the module and its window are on.
function W:Wanted()
    local s = self:Settings()
    return s ~= nil and s.enabled == true and s.window == true and not self.failed
end

function W:Look()
    local s = self:Settings()
    return LOOKS[s and s.look] or LOOKS.parchment
end

---------------------------------------------------------------------------
-- Taking over from the game's windows
---------------------------------------------------------------------------
-- The gossip window is opened by a manager frame (CustomGossipFrameManager
-- on current clients) rather than by GossipFrame itself. Both are checked,
-- and any other frame of the manager's kind the client lists for the event.
function W:GossipOwners()
    local owners, seen = {}, {}
    local function add(frame)
        if type(frame) ~= "table" or seen[frame] or not frame.IsEventRegistered then return end
        seen[frame] = true
        owners[#owners + 1] = frame
    end
    add(CustomGossipFrameManager)
    add(GossipFrame)
    if GetFramesRegisteredForEvent then
        local list = { GetFramesRegisteredForEvent("GOSSIP_SHOW") }
        for _, frame in ipairs(list) do
            if type(frame) == "table" and type(frame.HandleOpenEvent) == "function" then add(frame) end
        end
    end
    return owners
end

local function Take(self, frame, events)
    for _, event in ipairs(events) do
        if frame:IsEventRegistered(event) then
            frame:UnregisterEvent(event)
            self.muted[#self.muted + 1] = { frame = frame, event = event }
        end
    end
end

function W:Mute()
    for _, owner in ipairs(self:GossipOwners()) do Take(self, owner, GOSSIP_OPEN) end
    if QuestFrame and QuestFrame.IsEventRegistered then Take(self, QuestFrame, QUEST_OPEN) end
end

function W:Unmute()
    for _, entry in ipairs(self.muted) do
        if not entry.frame:IsEventRegistered(entry.event) then entry.frame:RegisterEvent(entry.event) end
    end
    self.muted = {}
end

-- Called whenever a setting that decides the takeover changes.
function W:Apply()
    if not self.events then return end
    if self:Wanted() then
        self:Mute()
    else
        self:Unmute()
        if self.frame and self.frame:IsShown() then self:Dismiss() end
    end
    if self.frame then
        self:Place()
        self:ApplyLook()
        if self.frame:IsShown() and self.page then self:Render(false) end
    end
end

-- A draw that fails hands the conversation back to the game.
function W:Fail(err, event, ...)
    if ns.Diagnostics and ns.Diagnostics.Report then ns.Diagnostics.Report(err, "Dialogue window")
    elseif geterrorhandler then geterrorhandler()(err) end
    if not PAGE_OF[event] or self.failed then return end
    self.failed = true
    self:Unmute()
    self:HideSilently()
    if ns.Print then
        ns:Print("The dialogue window ran into an error, so the game's own NPC windows are back until you /reload.")
    end
    local args = { ... }
    pcall(function()
        if event == "GOSSIP_SHOW" then
            for _, owner in ipairs(self:GossipOwners()) do
                if type(owner.HandleOpenEvent) == "function" then owner:HandleOpenEvent(unpack(args)); return end
            end
            if GossipFrame and GossipFrame.HandleShow then GossipFrame:HandleShow(unpack(args)) end
        elseif QuestFrame then
            local handler = QuestFrame:GetScript("OnEvent")
            if handler then handler(QuestFrame, event, unpack(args)) end
        end
    end)
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------
local function Outline(parent, layer, sublevel, inset)
    inset = inset or 0
    local edges = {}
    for index, spec in ipairs({
        { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil },
    }) do
        local line = parent:CreateTexture(nil, layer or "BORDER", nil, sublevel)
        local x = (spec[1]:find("RIGHT") and -inset or inset)
        line:SetPoint(spec[1], parent, spec[1], x, spec[1]:find("TOP") and -inset or inset)
        local x2 = (spec[2]:find("RIGHT") and -inset or inset)
        line:SetPoint(spec[2], parent, spec[2], x2, spec[2]:find("TOP") and -inset or inset)
        if spec[3] then line:SetWidth(spec[3]) else line:SetHeight(spec[4]) end
        edges[index] = line
    end
    function edges:SetColor(r, g, b, a) for _, line in ipairs(self) do line:SetColorTexture(r, g, b, a) end end
    function edges:SetShown(value) for _, line in ipairs(self) do line:SetShown(value) end end
    return edges
end

local function FontPath(object, fallback)
    local path = object and object.GetFont and object:GetFont()
    if type(path) == "string" and path ~= "" then return path end
    return fallback or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

function W:Fonts()
    if self.fonts then return self.fonts end
    local standard = FontPath(GameFontNormal)
    -- The game's own quest fonts follow the client's language.
    local fancy = FontPath(QuestTitleFont, standard)
    local body = FontPath(QuestFont, standard)
    local function make(name, path, size)
        local font = CreateFont(name)
        font:SetFont(path, size, "")
        return font
    end
    self.fonts = {
        name = make("MiniQoLDialogueNameFont", fancy, 17),
        title = make("MiniQoLDialogueTitleFont", fancy, 19),
        body = make("MiniQoLDialogueBodyFont", body, 13),
        heading = make("MiniQoLDialogueHeadingFont", standard, 11),
        small = make("MiniQoLDialogueSmallFont", standard, 11),
        subtitle = make("MiniQoLDialogueSubtitleFont", standard, 11),
        key = make("MiniQoLDialogueKeyFont", standard, 10),
        button = make("MiniQoLDialogueButtonFont", standard, 12),
        count = make("MiniQoLDialogueCountFont", standard, 11),
    }
    self.fonts.count:SetFont(standard, 11, "OUTLINE")
    for _, key in ipairs({ "name", "subtitle", "key", "button" }) do
        local font = self.fonts[key]
        if font then font:SetShadowOffset(1, -1); font:SetShadowColor(0, 0, 0, 0.9) end
    end
    return self.fonts
end

-- A small key cap: the digit, Space or Esc that does the same as a click.
function W:Chip(parent)
    local chip = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    chip:SetSize(16, 16)
    chip:EnableMouse(false)
    chip:SetBackdrop(HAIRLINE)
    chip:SetBackdropColor(0.13, 0.095, 0.055, 0.95)
    chip:SetBackdropBorderColor(0.60, 0.46, 0.23, 0.95)
    chip.text = chip:CreateFontString(nil, "OVERLAY")
    chip.text:SetFontObject(self:Fonts().key)
    chip.text:SetPoint("CENTER", 0, 0)
    chip.text:SetTextColor(0.98, 0.86, 0.55)
    function chip:SetKey(key)
        self.key = key
        self.text:SetText(key or "")
        self:SetWidth(#(key or "") <= 1 and 16 or (#key * 6 + 10))
    end
    return chip
end

function W:ActionButton(parent, width)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 28)
    button:SetBackdrop(HAIRLINE)
    button.label = button:CreateFontString(nil, "OVERLAY")
    button.label:SetFontObject(self:Fonts().button)
    button.chip = self:Chip(button)
    button.chip:SetPoint("LEFT", 7, 0)
    function button:Paint()
        local hot = self:IsMouseOver()
        if not self:IsEnabled() then
            self:SetBackdropColor(0.10, 0.08, 0.06, 0.7)
            self:SetBackdropBorderColor(0.30, 0.25, 0.17, 1)
            self.label:SetTextColor(0.45, 0.42, 0.37)
            self.chip:SetAlpha(0.45)
        elseif self.primary then
            self:SetBackdropColor(hot and 0.42 or 0.34, hot and 0.30 or 0.24, hot and 0.11 or 0.09, 1)
            self:SetBackdropBorderColor(Color(hot and T.BORDER_HI or T.GOLD_SOFT))
            self.label:SetTextColor(Color(T.GOLD))
            self.chip:SetAlpha(1)
        else
            self:SetBackdropColor(hot and 0.20 or 0.14, hot and 0.16 or 0.11, hot and 0.10 or 0.07, 1)
            self:SetBackdropBorderColor(Color(hot and T.BORDER_HI or T.BORDER))
            self.label:SetTextColor(Color(hot and T.GOLD or T.GOLD_SOFT))
            self.chip:SetAlpha(1)
        end
    end
    function button:Setup(label, key, run, enabled, primary)
        self.run, self.primary = run, primary and true or false
        self.label:SetText(label or "")
        local hints = W:Settings() and W:Settings().hints
        self.chip:SetShown(hints and key ~= nil)
        self.chip:SetKey(key)
        self.label:ClearAllPoints()
        if hints and key then
            self.label:SetPoint("LEFT", self.chip, "RIGHT", 7, 0)
            self.label:SetPoint("RIGHT", -8, 0)
            self.label:SetJustifyH("LEFT")
        else
            self.label:SetPoint("CENTER", 0, 0)
            self.label:SetJustifyH("CENTER")
        end
        self:SetEnabled(enabled ~= false)
        self:SetShown(label ~= nil)
        self:Paint()
    end
    button:SetScript("OnEnter", function(self) self:Paint() end)
    button:SetScript("OnLeave", function(self) self:Paint() end)
    button:SetScript("OnEnable", function(self) self:Paint() end)
    button:SetScript("OnDisable", function(self) self:Paint() end)
    button:SetScript("OnClick", function(self) if self.run then self.run() end end)
    return button
end

function W:Build()
    if self.frame then return self.frame end
    local fonts = self:Fonts()
    local f = CreateFrame("Frame", "MiniQoLDialogueFrame", UIParent, "BackdropTemplate")
    self.frame = f
    f:Hide()
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetBackdrop(HAIRLINE)
    f:SetBackdropColor(0, 0, 0, 0)
    f:SetBackdropBorderColor(Color(EDGE))
    -- Escape closes it like any game window while its own keys are paused.
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "MiniQoLDialogueFrame") end

    local shadow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -6, 6)
    shadow:SetPoint("BOTTOMRIGHT", 6, -6)
    shadow:SetColorTexture(0, 0, 0, 0.45)

    -- The page, then the strips over its ends.
    f.page = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.page:SetPoint("TOPLEFT", 1, -HEADER_H)
    f.page:SetPoint("BOTTOMRIGHT", -1, FOOTER_H)
    f.header = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    f.header:SetPoint("TOPLEFT", 1, -1)
    f.header:SetPoint("TOPRIGHT", -1, -1)
    f.header:SetHeight(HEADER_H - 1)
    f.header:SetColorTexture(Color(CHROME))
    f.footer = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    f.footer:SetPoint("BOTTOMLEFT", 1, 1)
    f.footer:SetPoint("BOTTOMRIGHT", -1, 1)
    f.footer:SetHeight(FOOTER_H - 1)
    f.footer:SetColorTexture(Color(CHROME))
    -- Gold seams where light catches the strips, and an inner dark line
    -- that sets the page into the frame.
    for _, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", -1, 0.40 }, { "TOPLEFT", "TOPRIGHT", -(HEADER_H - 1), 0.55 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", FOOTER_H - 1, 0.55 } }) do
        local seam = f:CreateTexture(nil, "BORDER")
        seam:SetPoint(spec[1], 1, spec[3])
        seam:SetPoint(spec[2], -1, spec[3])
        seam:SetHeight(1)
        seam:SetColorTexture(T.GOLD[1], T.GOLD[2], T.GOLD[3], spec[4])
    end
    f.inner = Outline(f, "BORDER", -1, 1)
    f.inner:SetColor(Color(EDGE_INNER))

    -- Header: a round portrait in a bronze ring, the speaker and what this is.
    f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.ring:SetSize(48, 48)
    f.ring:SetPoint("LEFT", f, "TOPLEFT", 12, -HEADER_H / 2)
    f.ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    f.ring:SetVertexColor(0.66, 0.50, 0.25, 1)
    f.portrait = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.portrait:SetSize(44, 44)
    f.portrait:SetPoint("CENTER", f.ring, "CENTER", 0, 0)
    if f.CreateMaskTexture then
        local mask = f:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(f.portrait)
        f.portrait:AddMaskTexture(mask)
    end
    f.name = f:CreateFontString(nil, "OVERLAY")
    f.name:SetFontObject(fonts.name)
    f.name:SetTextColor(Color(NAME))
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.name:SetWidth(WIDTH - 110)
    f.subtitle = f:CreateFontString(nil, "OVERLAY")
    f.subtitle:SetFontObject(fonts.subtitle)
    f.subtitle:SetTextColor(Color(SUBTITLE))
    f.subtitle:SetJustifyH("LEFT")
    f.subtitle:SetWordWrap(false)
    f.subtitle:SetWidth(WIDTH - 110)

    -- Dragging the header moves the window.
    local drag = CreateFrame("Frame", nil, f)
    drag:SetPoint("TOPLEFT", 1, -1)
    drag:SetPoint("TOPRIGHT", -32, -1)
    drag:SetHeight(HEADER_H - 2)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() f:StartMoving() end)
    drag:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        if f.SetUserPlaced then f:SetUserPlaced(false) end
        self:SavePosition()
    end)
    f.drag = drag
    f.close = T:CloseButton(f, function() self:Dismiss() end)
    f.close:SetPoint("TOPRIGHT", -5, -5)
    f.close:SetFrameLevel(drag:GetFrameLevel() + 5)

    -- The page scrolls; the wheel works anywhere over it.
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", PAD, -(HEADER_H + 14))
    scroll:SetPoint("BOTTOMRIGHT", -(PAD - 4), FOOTER_H + 10)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(CONTENT_W, 10)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnMouseWheel", function(_, delta) self:ScrollBy(-delta * 48) end)
    scroll:SetScript("OnScrollRangeChanged", function() self:UpdateScroll() end)
    f.scroll, self.child = scroll, child
    f.thumb = f:CreateTexture(nil, "OVERLAY")
    f.thumb:SetWidth(3)
    -- A soft shade at either end of the page says there is more that way.
    f.fadeTop = f:CreateTexture(nil, "ARTWORK", nil, 5)
    f.fadeTop:SetPoint("TOPLEFT", 1, -HEADER_H)
    f.fadeTop:SetPoint("TOPRIGHT", -1, -HEADER_H)
    f.fadeTop:SetHeight(14)
    f.fadeBottom = f:CreateTexture(nil, "ARTWORK", nil, 5)
    f.fadeBottom:SetPoint("BOTTOMLEFT", 1, FOOTER_H)
    f.fadeBottom:SetPoint("BOTTOMRIGHT", -1, FOOTER_H)
    f.fadeBottom:SetHeight(18)

    -- Grids keep a parent each, so Gearwise can tell choices from the rest.
    self.grids = {}
    for _, kind in ipairs({ "choice", "reward", "extra" }) do
        local grid = CreateFrame("Frame", nil, child)
        grid:SetSize(CONTENT_W, 1)
        grid.cells, grid.used = {}, 0
        self.grids[kind] = grid
    end

    f.secondary = self:ActionButton(f, 116)
    f.secondary:SetPoint("BOTTOMLEFT", 14, 11)
    f.primary = self:ActionButton(f, 160)
    f.primary:SetPoint("BOTTOMRIGHT", -14, 11)

    if f.CreateAnimationGroup then
        local open = f:CreateAnimationGroup()
        local alpha = open:CreateAnimation("Alpha")
        alpha:SetFromAlpha(0)
        alpha:SetToAlpha(1)
        alpha:SetDuration(0.14)
        if open.SetToFinalAlpha then open:SetToFinalAlpha(true) end
        f.opening = open
        local turn = child:CreateAnimationGroup()
        local fade = turn:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.15)
        fade:SetToAlpha(1)
        fade:SetDuration(0.16)
        if turn.SetToFinalAlpha then turn:SetToFinalAlpha(true) end
        f.turning = turn
    end

    -- Keys: a child that only holds a keyboard script while it is wanted.
    self.input = CreateFrame("Frame", nil, f)
    self.input:SetAllPoints()
    self.input:EnableMouse(false)

    f:SetScript("OnHide", function() self:OnHide() end)
    self.poll = Guarded(function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.1 then self.elapsed = 0; self:UpdateKeys() end
    end, "Dialogue window keys")
    f:SetScript("OnUpdate", self.poll)

    self:KeysOff()
    self:Place()
    self:ApplyLook()
    return f
end

function W:ApplyLook()
    local f = self.frame
    if not f then return end
    local look = self:Look()
    if look.page.texture then
        f.page:SetTexture(look.page.texture)
        f.page:SetVertexColor(1, 1, 1, 1)
    else
        f.page:SetColorTexture(Color(look.page.color))
    end
    f.thumb:SetColorTexture(Color(look.thumb))
    local r, g, b = Color(look.shade)
    for _, spec in ipairs({ { f.fadeTop, "VERTICAL", 0, 0.22 }, { f.fadeBottom, "VERTICAL", 0.26, 0 } }) do
        local texture, orientation, bottom, top = spec[1], spec[2], spec[3], spec[4]
        texture:SetColorTexture(1, 1, 1, 1)
        if texture.SetGradient and CreateColor then
            texture:SetGradient(orientation, CreateColor(r, g, b, bottom), CreateColor(r, g, b, top))
        else
            texture:SetColorTexture(r, g, b, math.max(bottom, top) * 0.5)
        end
    end
    local shadow = look.shadow and 1 or 0
    for _, key in ipairs({ "title", "body", "heading", "small", "count" }) do
        if key ~= "count" then self.fonts[key]:SetShadowOffset(shadow, -shadow) end
        self.fonts[key]:SetShadowColor(0, 0, 0, look.shadow and 0.8 or 0)
    end
end

function W:Place()
    local f = self.frame
    if not f then return end
    local s = self:Settings() or {}
    local scale = Number(s.scale)
    f:SetScale(scale > 0 and math.max(0.7, math.min(1.5, scale)) or 1)
    f:ClearAllPoints()
    local p = s.position
    if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        -- Where the game puts its own quest window.
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    end
end

function W:SavePosition()
    local s, f = self:Settings(), self.frame
    if not s or not f then return end
    local left, top = f:GetLeft(), f:GetTop()
    if readable(left) and readable(top) and type(left) == "number" and type(top) == "number" then
        s.position = { x = math.floor(left + 0.5), y = math.floor(top + 0.5) }
    end
    self:Place()
end

function W:ResetPosition()
    local s = self:Settings()
    if s then s.position = nil end
    self:Place()
end

---------------------------------------------------------------------------
-- Scrolling
---------------------------------------------------------------------------
function W:ScrollRange()
    local scroll = self.frame.scroll
    local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()
    return Number(range)
end

function W:ScrollBy(delta)
    local scroll = self.frame.scroll
    local range = self:ScrollRange()
    local value = Number(scroll:GetVerticalScroll()) + delta
    scroll:SetVerticalScroll(math.max(0, math.min(range, value)))
    self:UpdateScroll()
end

-- Brings a row or cell into view when a key picks it.
function W:Reveal(top, bottom)
    local scroll = self.frame.scroll
    local current, height = Number(scroll:GetVerticalScroll()), Number(scroll:GetHeight())
    if height <= 0 then return end
    if top < current then self:ScrollBy(top - current)
    elseif bottom > current + height then self:ScrollBy(bottom - current - height) end
end

function W:UpdateScroll()
    local f = self.frame
    if not f then return end
    local range, value = self:ScrollRange(), Number(f.scroll:GetVerticalScroll())
    local height = Number(f.scroll:GetHeight())
    f.fadeTop:SetShown(value > 1)
    f.fadeBottom:SetShown(range - value > 1)
    if range <= 1 or height <= 0 then f.thumb:Hide(); return end
    local total = height + range
    local thumb = math.max(24, height * height / total)
    local offset = (height - thumb) * (value / range)
    f.thumb:ClearAllPoints()
    f.thumb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -7, -(HEADER_H + 14) - offset)
    f.thumb:SetHeight(thumb)
    f.thumb:Show()
end

---------------------------------------------------------------------------
-- Content
---------------------------------------------------------------------------
function W:Acquire(kind, build)
    local pool = self.pools[kind]
    if not pool then pool = { items = {}, used = 0 }; self.pools[kind] = pool end
    pool.used = pool.used + 1
    local item = pool.items[pool.used]
    if not item then item = build(); pool.items[pool.used] = item end
    item:Show()
    return item
end

function W:Reset()
    for _, pool in pairs(self.pools) do
        for _, item in ipairs(pool.items) do item:Hide() end
        pool.used = 0
    end
    for _, grid in pairs(self.grids) do
        for _, cell in ipairs(grid.cells) do cell:Hide() end
        grid.used = 0
        grid:Hide()
    end
    self.y = 0
    self.keys, self.keyCount = {}, 0
    self.chooseLabel = nil
end

function W:NextKey()
    if self.keyCount >= MAX_KEYS then return nil end
    self.keyCount = self.keyCount + 1
    return tostring(self.keyCount % 10)
end

function W:Text(value, font, color, gap, indent)
    if not Has(value) then return nil end
    local label = self:Acquire("text", function()
        local text = self.child:CreateFontString(nil, "OVERLAY")
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        return text
    end)
    indent = indent or 0
    label:SetFontObject(font or self.fonts.body)
    label:SetWidth(CONTENT_W - indent)
    label:SetSpacing(font == self.fonts.body and 3 or 1)
    label:SetText(value)
    label:SetTextColor(Color(color or self:Look().text))
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", self.child, "TOPLEFT", indent, -self.y)
    self.y = self.y + Height(label) + (gap or 10)
    return label
end

function W:Title(value)
    return self:Text(value, self.fonts.title, self:Look().title, 10)
end

function W:Heading(value)
    if not Has(value) then return nil end
    if readable(value) and type(value) == "string" then value = value:gsub(":$", ""):upper() end
    return self:Text(value, self.fonts.heading, self:Look().heading, 7)
end

function W:Divider()
    local line = self:Acquire("divider", function()
        local texture = self.child:CreateTexture(nil, "ARTWORK")
        texture:SetTexture(MEDIA .. "Divider")
        texture:SetSize(224, 28)
        return texture
    end)
    line:SetVertexColor(Color(self:Look().rule))
    line:ClearAllPoints()
    line:SetPoint("TOP", self.child, "TOPLEFT", CONTENT_W / 2, -(self.y - 6))
    self.y = self.y + 22
end

-- Option rows: gossip choices and quests, each with its key.
function W:BuildRow()
    local row = CreateFrame("Button", nil, self.child)
    row:SetWidth(CONTENT_W)
    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints()
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("TOPLEFT", 0, 0)
    row.bar:SetPoint("BOTTOMLEFT", 0, 0)
    row.bar:SetWidth(2)
    row.chip = self:Chip(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.text = row:CreateFontString(nil, "OVERLAY")
    row.text:SetFontObject(self.fonts.body)
    row.text:SetJustifyH("LEFT")
    row.text:SetJustifyV("TOP")
    row.badge = row:CreateTexture(nil, "ARTWORK")
    row.tag = row:CreateFontString(nil, "OVERLAY")
    row.tag:SetFontObject(self.fonts.small)
    row.tag:SetJustifyH("RIGHT")
    function row:Paint()
        local look = W:Look()
        local hot = self:IsMouseOver()
        self.hover:SetColorTexture(Color(look.hover))
        self.hover:SetShown(hot)
        self.bar:SetColorTexture(Color(look.bar))
        self.bar:SetShown(hot)
    end
    row:SetScript("OnEnter", function(self) self:Paint() end)
    row:SetScript("OnLeave", function(self) self:Paint() end)
    row:SetScript("OnClick", function(self) W:Choose(self.entry) end)
    return row
end

-- The game's own difficulty colour, kept true; on parchment it sits on a
-- dark badge rather than being darkened into look-alike browns.
local DIFFICULTY_FALLBACK = { 0.75, 0.75, 0.75 }
local function LevelColor(level)
    if GetQuestDifficultyColor then
        local c = Call(GetQuestDifficultyColor, level)
        if type(c) == "table" and c.r then return { c.r, c.g, c.b } end
    end
    return DIFFICULTY_FALLBACK
end

local QUEST_ICON = {
    available = "Interface\\GossipFrame\\AvailableQuestIcon",
    complete = "Interface\\GossipFrame\\ActiveQuestIcon",
    active = "Interface\\GossipFrame\\IncompleteQuestIcon",
    option = "Interface\\GossipFrame\\GossipGossipIcon",
}

-- The game's own quest marks (daily, legendary, important...) where the
-- client has them, its plain ones otherwise.
local function QuestIcon(texture, entry)
    local q, applied = entry.quest or {}, false
    local repeatable = q.isRepeatable or q.repeatable
    if QuestUtil and q.questID then
        if entry.kind == "available" and QuestUtil.ApplyQuestIconOfferToTextureForQuestID then
            applied = pcall(QuestUtil.ApplyQuestIconOfferToTextureForQuestID, texture, q.questID,
                q.isLegendary, q.frequency, repeatable, q.isImportant, q.isMeta, q.questInfoID)
        elseif entry.kind == "active" and QuestUtil.ApplyQuestIconActiveToTextureForQuestID then
            applied = pcall(QuestUtil.ApplyQuestIconActiveToTextureForQuestID, texture, q.questID,
                q.isComplete, q.isLegendary, q.frequency, repeatable, q.isImportant, q.isMeta, q.questInfoID)
        end
    end
    if not applied then
        if entry.kind == "available" then texture:SetTexture(QUEST_ICON.available)
        elseif q.isComplete then texture:SetTexture(QUEST_ICON.complete)
        else texture:SetTexture(QUEST_ICON.active) end
    end
end

function W:Row(entry)
    local row = self:Acquire("row", function() return self:BuildRow() end)
    local look, hints = self:Look(), self:Settings().hints
    local key = self:NextKey()
    row.entry = entry
    row.chip:SetShown(hints and key ~= nil)
    row.chip:SetKey(key)
    row.chip:ClearAllPoints()
    row.chip:SetPoint("TOPLEFT", 6, -5)
    local x = (hints and key) and 30 or 8
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", x, -5)
    row.icon:SetTexCoord(0, 1, 0, 1)
    row.icon:SetVertexColor(1, 1, 1, 1)
    row.icon:SetDesaturated(false)
    if entry.kind == "option" then
        row.icon:SetTexture(entry.icon or QUEST_ICON.option)
    else
        QuestIcon(row.icon, entry)
    end
    row.icon:SetSize(16, 16) -- the game's atlases bring their own size
    if entry.trivial then row.icon:SetDesaturated(true); row.icon:SetAlpha(0.7) else row.icon:SetAlpha(1) end
    local level = Number(entry.level)
    row.tag:SetShown(level > 0)
    row.badge:SetShown(level > 0 and look.badge ~= nil)
    if level > 0 then
        row.tag:SetText(level)
        row.tag:SetTextColor(Color(LevelColor(level)))
        row.tag:ClearAllPoints()
        if look.badge then
            local width = Number(row.tag.GetStringWidth and row.tag:GetStringWidth())
            if width <= 0 then width = #tostring(level) * 7 end
            row.badge:SetColorTexture(Color(look.badge))
            row.badge:ClearAllPoints()
            row.badge:SetPoint("TOPRIGHT", -4, -5)
            row.badge:SetSize(math.ceil(width) + 10, 16)
            row.tag:SetPoint("CENTER", row.badge, "CENTER", 0, 0)
        else
            row.tag:SetPoint("TOPRIGHT", -6, -7)
        end
    end
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", x + 22, -6)
    row.text:SetWidth(CONTENT_W - (x + 22) - (level > 0 and 34 or 8))
    row.text:SetText(entry.text or "")
    row.text:SetTextColor(Color(entry.trivial and look.faint or look.text))
    local height = math.max(26, Height(row.text) + 12)
    row:SetHeight(height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.y)
    local top = self.y
    self.y = self.y + height + 2
    row:Paint()
    if key then
        self.keys[key] = function() self:Reveal(top, top + height); self:Choose(entry) end
    end
    return row
end

function W:Choose(entry)
    if not entry or not entry.run then return end
    Sound("IG_QUEST_LIST_SELECT")
    entry.run()
end

---------------------------------------------------------------------------
-- Reward cells
---------------------------------------------------------------------------
local function QualityColor(quality)
    quality = Number(quality)
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = Call(C_Item.GetItemQualityColor, quality)
        if type(r) == "number" then return { r, g, b } end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then return { c.r, c.g, c.b } end
    return { 1, 1, 1 }
end

-- Item names in their quality's colour; on paper, that hue as a dark ink
-- (unless the name sits on a dark card, as the chosen reward does).
local function NameColor(quality, look, dark)
    quality = Number(quality)
    if look.ink and not dark then
        if quality <= 0 then return look.faint end
        if quality == 1 then return look.text end
        return Ink(QualityColor(quality), look.ink)
    end
    return QualityColor(quality)
end

function W:BuildCell(grid)
    local cell = CreateFrame("Button", nil, grid)
    cell:SetSize(CELL_W, CELL_H)
    cell.bg = cell:CreateTexture(nil, "BACKGROUND")
    cell.bg:SetAllPoints()
    cell.edge = Outline(cell, "BORDER")
    cell.Icon = cell:CreateTexture(nil, "ARTWORK")
    cell.Icon:SetSize(34, 34)
    cell.Icon:SetPoint("LEFT", 4, 0)
    cell.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.iconFrame = CreateFrame("Frame", nil, cell)
    cell.iconFrame:SetPoint("TOPLEFT", cell.Icon, "TOPLEFT", -1, 1)
    cell.iconFrame:SetPoint("BOTTOMRIGHT", cell.Icon, "BOTTOMRIGHT", 1, -1)
    cell.iconEdge = Outline(cell.iconFrame, "OVERLAY")
    cell.Count = cell:CreateFontString(nil, "OVERLAY", nil, 2)
    cell.Count:SetFontObject(self.fonts.count)
    cell.Count:SetPoint("BOTTOMRIGHT", cell.Icon, "BOTTOMRIGHT", -1, 2)
    cell.Name = cell:CreateFontString(nil, "OVERLAY")
    cell.Name:SetFontObject(self.fonts.small)
    cell.Name:SetJustifyH("LEFT")
    cell.Name:SetJustifyV("MIDDLE")
    cell.Name:SetPoint("LEFT", cell.Icon, "RIGHT", 7, 0)
    cell.Name:SetWidth(CELL_W - 50)
    if cell.Name.SetMaxLines then cell.Name:SetMaxLines(2) end
    cell.chip = self:Chip(cell)
    cell.chip:SetPoint("TOPLEFT", cell, "TOPLEFT", -4, 4)
    cell.chip:SetFrameLevel(cell:GetFrameLevel() + 12)
    -- A check in the opposite corner to the key marks the chosen reward.
    cell.mark = self:Chip(cell)
    cell.mark:SetKey(nil)
    cell.mark:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 4, 4)
    cell.mark:SetFrameLevel(cell:GetFrameLevel() + 12)
    cell.mark.check = cell.mark:CreateTexture(nil, "OVERLAY")
    cell.mark.check:SetTexture(MEDIA .. "Check")
    cell.mark.check:SetSize(14, 14)
    cell.mark.check:SetPoint("CENTER", 0, 0)
    cell.mark.check:SetVertexColor(0.98, 0.86, 0.55)
    cell.mark:Hide()
    function cell:Paint()
        local look = W:Look()
        local chosen = self.selectable and W.choice ~= nil and W.choice == self.index
        local hot = self:IsMouseOver()
        self.bg:SetColorTexture(Color(chosen and look.selected or (hot and look.hover) or look.cell))
        self.edge:SetColor(Color(chosen and look.selectedEdge or (hot and look.cellHover) or look.cellEdge))
        self.Name:SetTextColor(Color(NameColor(self.quality, look, chosen and look.selectedDark)))
        self.mark:SetShown(chosen and true or false)
    end
    cell:SetScript("OnEnter", function(self) self:Paint(); W:CellTooltip(self) end)
    cell:SetScript("OnLeave", function(self)
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
        if ResetCursor then ResetCursor() end
    end)
    cell:SetScript("OnClick", function(self)
        if IsModifiedClick and IsModifiedClick() and self.link and HandleModifiedItemClick then
            if HandleModifiedItemClick(self.link) then return end
        end
        if self.selectable then W:SelectChoice(self.index) end
    end)
    return cell
end

function W:CellTooltip(cell)
    if not GameTooltip then return end
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    local shown = false
    if cell.spellID and GameTooltip.SetSpellByID then
        shown = pcall(GameTooltip.SetSpellByID, GameTooltip, cell.spellID)
    elseif cell.objectType == "currency" and GameTooltip.SetQuestCurrency then
        shown = pcall(GameTooltip.SetQuestCurrency, GameTooltip, cell.type, cell.index)
    elseif cell.type and GameTooltip.SetQuestItem then
        shown = pcall(GameTooltip.SetQuestItem, GameTooltip, cell.type, cell.index)
    end
    if not shown and cell.link and GameTooltip.SetHyperlink then
        shown = pcall(GameTooltip.SetHyperlink, GameTooltip, cell.link)
    end
    if not shown then GameTooltip:Hide(); return end
    if cell.objectType == "item" and GameTooltip_ShowCompareItem and IsModifiedClick
        and (IsModifiedClick("COMPAREITEMS") or (GetCVarBool and GetCVarBool("alwaysCompareItems"))) then
        pcall(GameTooltip_ShowCompareItem, GameTooltip)
    end
    GameTooltip:Show()
    if cell.link and IsModifiedClick and IsModifiedClick("DRESSUP") and ShowInspectCursor then ShowInspectCursor() end
end

-- items: { name, texture, count, quality, usable, type, index, objectType, link, spellID }
function W:Grid(kind, items, selectable)
    if #items == 0 then return end
    local grid = self.grids[kind]
    local hints = self:Settings().hints
    grid:ClearAllPoints()
    grid:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.y)
    local rows = math.ceil(#items / 2)
    grid:SetHeight(rows * CELL_H + (rows - 1) * CELL_GAP)
    grid:Show()
    local gearwise = Gearwise and Gearwise.Display
    for index, item in ipairs(items) do
        grid.used = grid.used + 1
        local cell = grid.cells[grid.used]
        if not cell then cell = self:BuildCell(grid); grid.cells[grid.used] = cell end
        local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", grid, "TOPLEFT", column * (CELL_W + CELL_GAP), -line * (CELL_H + CELL_GAP))
        -- The fields the game's reward buttons carry, which Gearwise reads.
        cell.type, cell.index, cell.objectType = item.type, item.index, item.objectType
        cell.link, cell.spellID, cell.questOffer = item.link, item.spellID, true
        cell.selectable, cell.quality = selectable, item.quality
        if cell.SetID then cell:SetID(item.index or 0) end
        cell.Icon:SetTexture(item.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        if item.usable == false then cell.Icon:SetVertexColor(0.9, 0.15, 0.15) else cell.Icon:SetVertexColor(1, 1, 1) end
        local edge = Number(item.quality) > 1 and QualityColor(item.quality) or { 0.55, 0.43, 0.24 }
        cell.iconEdge:SetColor(edge[1], edge[2], edge[3], 1)
        local count = Number(item.count)
        cell.Count:SetText(count > 1 and count or "")
        cell.Name:SetText(Has(item.name) and item.name or (RETRIEVING_ITEM_INFO or "Loading..."))
        local key = selectable and self:NextKey() or nil
        cell.chip:SetShown(hints and key ~= nil)
        cell.chip:SetKey(key)
        if key then
            local top = self.y + line * (CELL_H + CELL_GAP)
            self.keys[key] = function() self:Reveal(top, top + CELL_H); self:SelectChoice(item.index) end
        end
        cell:Show()
        cell:Paint()
        if gearwise and gearwise.Track and item.objectType then pcall(gearwise.Track, gearwise, cell, "quest") end
    end
    self.y = self.y + grid:GetHeight() + 10
end

function W:SelectChoice(index)
    if self.choice == index then return end
    self.choice = index
    Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    for _, cell in ipairs(self.grids.choice.cells) do if cell:IsShown() then cell:Paint() end end
    self:Footer()
end

---------------------------------------------------------------------------
-- Quest data
---------------------------------------------------------------------------
function W:QuestItems(kind, count)
    local items = {}
    for index = 1, count do
        local lootType = kind ~= "required" and GetQuestItemInfoLootType and Call(GetQuestItemInfoLootType, kind, index)
        if lootType == 1 and C_QuestOffer and C_QuestOffer.GetQuestRewardCurrencyInfo then
            local info = Call(C_QuestOffer.GetQuestRewardCurrencyInfo, kind, index) or {}
            items[#items + 1] = { type = kind, index = index, objectType = "currency", name = info.name,
                texture = info.texture, count = info.totalRewardAmount or info.baseRewardAmount or info.quantity,
                quality = info.quality }
        else
            local name, texture, amount, quality, usable = Call(GetQuestItemInfo, kind, index)
            items[#items + 1] = { type = kind, index = index, objectType = "item", name = name, texture = texture,
                count = amount, quality = quality, usable = usable,
                link = GetQuestItemLink and Call(GetQuestItemLink, kind, index) or nil }
        end
    end
    return items
end

function W:RewardSpells()
    local spells = {}
    local system = C_QuestInfoSystem
    local questID = GetQuestID and Number(Call(GetQuestID))
    if not system or not system.GetQuestRewardSpells or not questID or questID == 0 then return spells end
    for _, spellID in ipairs(Call(system.GetQuestRewardSpells, questID) or {}) do
        local info = system.GetQuestRewardSpellInfo and Call(system.GetQuestRewardSpellInfo, questID, spellID)
        if type(info) == "table" and Has(info.name) then
            spells[#spells + 1] = { type = "spell", index = #spells + 1, spellID = spellID,
                name = info.name, texture = info.texture }
        end
    end
    return spells
end

-- The rewards block for an offer ("detail") or a hand-in ("reward").
function W:Rewards(mode)
    local look = self:Look()
    local choices, rewards = Number(Call(GetNumQuestChoices)), Number(Call(GetNumQuestRewards))
    local money, xp = Number(Call(GetRewardMoney)), Number(Call(GetRewardXP))
    local spells = self:RewardSpells()
    local title = GetRewardTitle and Call(GetRewardTitle)
    local hasTitle = Has(title)
    if choices + rewards + money + xp + #spells == 0 and not hasTitle then return end
    self:Divider()
    self:Heading(REWARDS or "Rewards")
    if choices > 0 then
        local selectable = mode == "reward" and choices > 1
        local label
        if mode == "reward" then
            label = choices > 1 and (REWARD_CHOOSE or "Choose your reward:") or (REWARD_ITEMS_ONLY or "You will receive:")
        else
            label = choices > 1 and (REWARD_CHOICES or "You will be able to choose one of these rewards:")
                or (REWARD_ITEMS_ONLY or "You will receive:")
        end
        local label_ = self:Text(label, self.fonts.small, look.muted, 6)
        if selectable then self.chooseLabel = label_ end
        self:Grid("choice", self:QuestItems("choice", choices), selectable)
    end
    if rewards + money + xp + #spells > 0 or hasTitle then
        if choices > 0 then self:Text(REWARD_ITEMS or "You will also receive:", self.fonts.small, look.muted, 6) end
        self:Grid("reward", self:QuestItems("reward", rewards), false)
        local parts = {}
        if money > 0 and GetCoinTextureString then parts[#parts + 1] = GetCoinTextureString(money) end
        if xp > 0 then
            parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp)) .. " " .. (XP or "XP")
        end
        if #parts > 0 then self:Text(table.concat(parts, "      "), self.fonts.body, look.text, 8) end
        if #spells > 0 then
            self:Text(REWARD_SPELL or "You will learn:", self.fonts.small, look.muted, 6)
            self:Grid("extra", spells, false)
        end
        if hasTitle then
            local label = readable(title) and ("Title: " .. title) or title
            self:Text(label, self.fonts.body, look.text, 8)
        end
    end
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function GossipQuests(list, kind, run)
    local entries = {}
    for _, quest in ipairs(list or {}) do
        entries[#entries + 1] = { kind = kind, quest = quest, text = quest.title, level = quest.questLevel,
            trivial = quest.isTrivial, run = function() run(quest.questID) end }
    end
    return entries
end

function W:GossipEntries()
    local G = C_GossipInfo or {}
    local available = GossipQuests(Call(G.GetAvailableQuests), "available",
        function(id) G.SelectAvailableQuest(id) end)
    local active = GossipQuests(Call(G.GetActiveQuests), "active", function(id) G.SelectActiveQuest(id) end)
    local options = Call(G.GetOptions) or {}
    table.sort(options, function(a, b) return Number(a.orderIndex) < Number(b.orderIndex) end)
    local entries = {}
    for _, list in ipairs({ available, active }) do
        for _, entry in ipairs(list) do entries[#entries + 1] = entry end
    end
    for _, option in ipairs(options) do
        entries[#entries + 1] = { kind = "option", option = option, text = option.name,
            icon = option.overrideIconID or option.icon,
            run = function()
                if G.SelectOptionByIndex and option.orderIndex then G.SelectOptionByIndex(option.orderIndex)
                else G.SelectOption(option.gossipOptionID) end
            end }
    end
    return entries, options, #available + #active
end

function W:RenderGossip()
    local G = C_GossipInfo or {}
    local entries, options, quests = self:GossipEntries()
    -- The game skips the window for a lone option that asks to be taken
    -- straight away (a flight master's only route, a vendor).
    if quests == 0 and #options == 1 and options[1].selectOptionWhenOnlyOption
        and not (G.ForceGossip and Call(G.ForceGossip)) then
        if G.SelectOptionByIndex then G.SelectOptionByIndex(options[1].orderIndex)
        else G.SelectOption(options[1].gossipOptionID) end
        return false
    end
    self:Text(Call(G.GetText), self.fonts.body, nil, 14)
    for _, entry in ipairs(entries) do self:Row(entry) end
    return true
end

function W:RenderGreeting()
    self:Text(Call(GetGreetingText), self.fonts.body, nil, 14)
    local active, available = Number(Call(GetNumActiveQuests)), Number(Call(GetNumAvailableQuests))
    if active > 0 then
        self:Heading(CURRENT_QUESTS or "Current Quests")
        for index = 1, active do
            local title, isComplete = Call(GetActiveTitle, index)
            local quest = { questID = GetActiveQuestID and Call(GetActiveQuestID, index), isComplete = isComplete }
            self:Row({ kind = "active", quest = quest, text = title,
                level = GetActiveLevel and Call(GetActiveLevel, index),
                trivial = IsActiveQuestTrivial and Call(IsActiveQuestTrivial, index),
                run = function() SelectActiveQuest(index) end })
        end
        self.y = self.y + 8
    end
    if available > 0 then
        self:Heading(AVAILABLE_QUESTS or "Available Quests")
        for index = 1, available do
            local isTrivial, frequency, isRepeatable, isLegendary, questID, isImportant, isMeta, questInfoID =
                Call(GetAvailableQuestInfo, index)
            local quest = { questID = questID, frequency = frequency, isRepeatable = isRepeatable,
                isLegendary = isLegendary, isImportant = isImportant, isMeta = isMeta, questInfoID = questInfoID }
            self:Row({ kind = "available", quest = quest, text = Call(GetAvailableTitle, index),
                level = GetAvailableLevel and Call(GetAvailableLevel, index), trivial = isTrivial,
                run = function() SelectAvailableQuest(index) end })
        end
    end
    return true
end

function W:RenderDetail()
    local look = self:Look()
    self:Title(Call(GetTitleText))
    self:Text(Call(GetQuestText), self.fonts.body, nil, 12)
    local objectives = Call(GetObjectiveText)
    if Has(objectives) then
        self:Divider()
        self:Heading(QUEST_OBJECTIVES or "Quest Objectives")
        self:Text(objectives, self.fonts.body, nil, 8)
    end
    local group = Number(GetSuggestedGroupSize and Call(GetSuggestedGroupSize))
    if group > 0 then
        local text = QUEST_SUGGESTED_GROUP_NUM and QUEST_SUGGESTED_GROUP_NUM:format(group) or ("Suggested players: " .. group)
        self:Text(text, self.fonts.small, look.alert, 8)
    end
    self:Rewards("detail")
    return true
end

function W:RenderProgress()
    local look = self:Look()
    self:Title(Call(GetTitleText))
    self:Text(Call(GetProgressText), self.fonts.body, nil, 12)
    local items = Number(Call(GetNumQuestItems))
    local money = Number(GetQuestMoneyToGet and Call(GetQuestMoneyToGet))
    if items > 0 or money > 0 then
        self:Divider()
        self:Heading(TURN_IN_ITEMS or "Required items")
        self:Grid("extra", self:QuestItems("required", items), false)
        if money > 0 and GetCoinTextureString then
            self:Text((REQUIRED_MONEY or "Required Money:") .. "  " .. GetCoinTextureString(money), self.fonts.body, look.text, 8)
        end
    end
    return true
end

function W:RenderReward()
    self:Title(Call(GetTitleText))
    self:Text(Call(GetRewardText), self.fonts.body, nil, 12)
    -- A single choice is taken without asking, as the game does.
    if Number(Call(GetNumQuestChoices)) == 1 then self.choice = 1 end
    self:Rewards("reward")
    return true
end

local RENDER = { gossip = W.RenderGossip, greeting = W.RenderGreeting, detail = W.RenderDetail,
    progress = W.RenderProgress, reward = W.RenderReward }

---------------------------------------------------------------------------
-- Header and footer
---------------------------------------------------------------------------
function W:Portrait()
    local f = self.frame
    local guid = UnitGUID and Call(UnitGUID, "npc")
    local kind = readable(guid) and type(guid) == "string" and guid:match("^(%a+)") or nil
    local item = self.page == "detail" and Number(self.args and self.args[1]) or 0
    local exists = UnitExists and Call(UnitExists, "npc")
    if readable(exists) and exists and kind ~= "GameObject" and kind ~= "Item" and SetPortraitTexture then
        SetPortraitTexture(f.portrait, "npc")
        f.portrait:SetTexCoord(0, 1, 0, 1)
        return
    end
    local icon = item > 0 and C_Item and C_Item.GetItemIconByID and Call(C_Item.GetItemIconByID, item)
    f.portrait:SetTexture(icon or (kind == "GameObject" and "Interface\\Icons\\INV_Misc_Note_01")
        or "Interface\\Icons\\INV_Misc_Book_09")
    f.portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local SUBTITLES = {
    greeting = function() return QUESTS_LABEL or "Quests" end,
    detail = function() return "Offers a quest" end,
    progress = function() return Call(IsQuestCompletable) and "Ready to hand in" or "Quest in progress" end,
    reward = function() return "Quest complete" end,
}

function W:Header()
    local f = self.frame
    local name = UnitName and Call(UnitName, "npc")
    if readable(name) and not Has(name) then
        name = QUEST_PAGE[self.page] and Call(GetTitleText) or ""
    end
    f.name:SetText(name)
    local subtitle = SUBTITLES[self.page] and SUBTITLES[self.page]() or nil
    f.subtitle:SetText(subtitle or "")
    f.name:ClearAllPoints()
    f.subtitle:ClearAllPoints()
    if Has(subtitle) then
        f.name:SetPoint("BOTTOMLEFT", f.ring, "RIGHT", 10, 1)
        f.subtitle:SetPoint("TOPLEFT", f.ring, "RIGHT", 11, -3)
    else
        f.name:SetPoint("LEFT", f.ring, "RIGHT", 10, 0)
    end
    self:Portrait()
end

-- The two footer buttons for the page, or a confirmation's own pair.
function W:Footer()
    local f = self.frame
    local s = self:Settings()
    local space = s.advance and "Space" or nil
    local primary
    if self.confirm then
        primary = { label = self.confirm.button or ACCEPT or "Accept", run = function() self:Confirmed() end }
        f.primary:Setup(primary.label, space, primary.run, true, true)
        f.secondary:Setup(CANCEL or "Cancel", "Esc", function() self:CancelConfirm() end, true)
        self.primaryAction = primary.run
        return
    end
    local page = self.page
    if page == "detail" then
        local auto = QuestGetAutoAccept and Call(QuestGetAutoAccept)
        primary = { label = auto and (OKAY or "Okay") or (ACCEPT or "Accept"), run = function() self:Accept() end }
        f.secondary:Setup(not auto and (DECLINE or "Decline") or nil, "Esc", function() self:Dismiss() end, true)
    elseif page == "progress" then
        primary = { label = CONTINUE or "Continue", run = function() self:Continue() end,
            enabled = Call(IsQuestCompletable) and true or false }
        f.secondary:Setup(GOODBYE or "Goodbye", "Esc", function() self:Dismiss() end, true)
    elseif page == "reward" then
        local choices = Number(Call(GetNumQuestChoices))
        primary = { label = COMPLETE_QUEST or "Complete Quest", run = function() self:Complete() end,
            enabled = choices <= 1 or self.choice ~= nil }
        f.secondary:Setup(GOODBYE or "Goodbye", "Esc", function() self:Dismiss() end, true)
    else
        f.secondary:Setup(GOODBYE or "Goodbye", "Esc", function() self:Dismiss() end, true)
    end
    if primary then
        f.primary:Setup(primary.label, space, primary.run, primary.enabled, true)
        self.primaryAction = primary.run
        self.primaryEnabled = primary.enabled ~= false
    else
        f.primary:Setup(nil)
        f.primary:Hide()
        self.primaryAction, self.primaryEnabled = nil, false
    end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
function W:Ask(text, button, run)
    self.confirm = { text = text, button = button, run = run }
    self:Render(false)
    self:ScrollBy(10000)
end

function W:Confirmed()
    local confirm = self.confirm
    self.confirm = nil
    if confirm and confirm.run then confirm.run() end
    if self.frame:IsShown() and self.page then self:Render(false) end
end

function W:CancelConfirm()
    self.confirm = nil
    self:Render(false)
end

function W:Accept()
    if QuestFlagsPVP and Call(QuestFlagsPVP) then
        self:Ask(CONFIRM_ACCEPT_PVP_QUEST or "Accepting this quest will flag you for PvP. Accept it anyway?",
            ACCEPT or "Accept", function() self:AcceptNow() end)
        return
    end
    self:AcceptNow()
end

function W:AcceptNow()
    if QuestGetAutoAccept and Call(QuestGetAutoAccept) and AcknowledgeAutoAcceptQuest then
        AcknowledgeAutoAcceptQuest()
    else
        AcceptQuest()
    end
end

function W:Continue()
    if not Call(IsQuestCompletable) then return end
    CompleteQuest()
end

-- Lights up "Choose your reward" when Space or a click comes first.
function W:Nudge()
    local label = self.chooseLabel
    if not label then return end
    label:SetTextColor(Color(self:Look().alert))
    if C_Timer then
        C_Timer.After(0.7, function()
            if label:IsShown() then label:SetTextColor(Color(self:Look().muted)) end
        end)
    end
end

function W:Complete()
    local choices = Number(Call(GetNumQuestChoices))
    local choice = choices == 1 and 1 or (self.choice or 0)
    if choices > 1 and choice == 0 then self:Nudge(); return end
    local cost = Number(GetQuestMoneyToGet and Call(GetQuestMoneyToGet))
    if cost > 0 then
        local coins = GetCoinTextureString and GetCoinTextureString(cost) or tostring(cost)
        self:Ask(("Completing this quest takes %s. Hand it in?"):format(coins), COMPLETE_QUEST or "Complete Quest",
            function() GetQuestReward(choice) end)
        return
    end
    GetQuestReward(choice)
end

-- Leaving: the X, Escape, Goodbye or Decline.
function W:Dismiss()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:EndInteraction() end
end

function W:EndInteraction()
    local gossip, quest = self.gossipOpen, self.questOpen
    self.gossipOpen, self.questOpen = false, false
    if quest and CloseQuest then CloseQuest() end
    if gossip and C_GossipInfo and C_GossipInfo.CloseGossip then C_GossipInfo.CloseGossip() end
end

function W:OnHide()
    if not self.silent then
        self:EndInteraction()
        Sound("IG_QUEST_LIST_CLOSE")
    end
    self.page, self.confirm, self.choice = nil, nil, nil
    self.closeToken = self.closeToken + 1
    self:KeysOff()
    -- A reward's tooltip would otherwise outlive the window it describes.
    local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip.GetOwner and GameTooltip:GetOwner()
    for _ = 1, 4 do
        if not owner then break end
        if owner == self.frame then GameTooltip:Hide(); break end
        owner = owner.GetParent and owner:GetParent()
    end
end

-- Hides without telling the game: the conversation ended on its side, or
-- moved to a window of the game's own.
function W:HideSilently()
    if not self.frame or not self.frame:IsShown() then return end
    self.silent = true
    self.frame:Hide()
    self.silent = false
end

---------------------------------------------------------------------------
-- Drawing a page
---------------------------------------------------------------------------
-- fresh: a new page from the game, scrolled to the top. Otherwise the same
-- page is drawn again (an item loaded, a setting changed) where it stood.
function W:Render(fresh)
    local f = self:Build()
    local draw = RENDER[self.page]
    if not draw then return false end
    local scroll = Number(f.scroll:GetVerticalScroll())
    self:Reset()
    if draw(self) == false then return false end
    if self.confirm then
        self:Divider()
        self:Text(self.confirm.text, self.fonts.body, self:Look().alert, 8)
    end
    self.child:SetHeight(math.max(10, self.y))
    if f.scroll.UpdateScrollChildRect then f.scroll:UpdateScrollChildRect() end
    f.scroll:SetVerticalScroll(fresh and 0 or math.min(scroll, self:ScrollRange()))
    self:Header()
    self:Footer()
    self:UpdateScroll()
    local gearwise = Gearwise and Gearwise.Display
    if gearwise and gearwise.Schedule then pcall(gearwise.Schedule, gearwise) end
    return true
end

function W:Open(page, ...)
    local f = self:Build()
    self.closeToken = self.closeToken + 1
    local shown = f:IsShown()
    self.page, self.args = page, { ... }
    self.choice, self.confirm = nil, nil
    if not self:Render(true) then
        if not shown then self.page = nil end
        return
    end
    if not shown then
        self:Place()
        f:Show()
        if f.opening then f.opening:Play() end
        Sound("IG_QUEST_LIST_OPEN")
    elseif f.turning then
        f.turning:Play()
    end
    self.elapsed = 0
    self:UpdateKeys()
end

-- The game says a conversation ended. The next page of the same visit (a
-- quest picked from gossip, the reward after Continue) usually follows at
-- once, so the window waits a moment before going, a little longer when the
-- game says the visit carries on.
function W:CloseSoon(delay)
    self.closeToken = self.closeToken + 1
    local token = self.closeToken
    local close = function()
        if self.closeToken ~= token then return end
        self:HideSilently()
    end
    if C_Timer then C_Timer.After(delay or 0.1, close) else close() end
end

function W:RefreshSoon()
    if self.refreshQueued or not (self.frame and self.frame:IsShown()) then return end
    self.refreshQueued = true
    local run = function()
        self.refreshQueued = false
        if self.frame:IsShown() and self.page then self:Render(false) end
    end
    if C_Timer then C_Timer.After(0.05, run) else run() end
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------
function W:KeysOff()
    self.keysOn = false
    local input = self.input
    if not input then return end
    input:SetScript("OnKeyDown", nil)
    input:SetScript("OnKeyUp", nil)
    input:EnableKeyboard(false)
    if not (InCombatLockdown and InCombatLockdown()) then input:SetPropagateKeyboardInput(true) end
    self.held = {}
end

function W:KeysOn()
    if self.keysOn then return end
    local input = self.input
    input:SetPropagateKeyboardInput(true)
    input:SetScript("OnKeyDown", function(_, key) self:KeyDown(key) end)
    input:SetScript("OnKeyUp", function(_, key) self:KeyUp(key) end)
    input:EnableKeyboard(true)
    self.keysOn = true
end

-- Keys are taken only while nothing else wants them: typing, combat,
-- popups, settings windows and gamepad mode all keep theirs.
function W:UpdateKeys()
    if not self.frame then return end
    local s = self:Settings()
    -- No root passed: the window's own fade-in must not hold the keys back.
    local blocked = not ns.Dialogue or ns.Dialogue:Blocked()
    if s and s.enabled and self.frame:IsShown() and not blocked then self:KeysOn() else self:KeysOff() end
end

function W:KeyDown(key)
    if InCombatLockdown and InCombatLockdown() then self:KeysOff(); return end
    self.input:SetPropagateKeyboardInput(true)
    if not self.keysOn or (ns.Dialogue and ns.Dialogue:Blocked()) then self:KeysOff(); return end
    if (IsAltKeyDown and IsAltKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
        or (IsShiftKeyDown and IsShiftKeyDown()) then return end
    local normalized = key:match("^NUMPAD(%d)$") or key
    local action
    if normalized == "ESCAPE" then
        action = self.confirm and function() self:CancelConfirm() end or function() self:Dismiss() end
    elseif normalized == "SPACE" then
        if self:Settings().advance and self.primaryAction then
            action = self.primaryEnabled and self.primaryAction or function()
                if self.page == "reward" then self:Nudge() end
            end
        end
    elseif normalized:match("^%d$") then
        action = self.keys[normalized]
    end
    if not action and not self.held[key] then return end
    self.input:SetPropagateKeyboardInput(false)
    if self.held[key] then return end
    self.held[key] = true
    action()
end

function W:KeyUp(key)
    self.held[key] = nil
    if self.input and not (InCombatLockdown and InCombatLockdown()) then self.input:SetPropagateKeyboardInput(true) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
function W:OnEvent(event, ...)
    local page = PAGE_OF[event]
    if page then
        if not self:Wanted() then return end
        -- The game's window got there first by some other route: it keeps it.
        local theirs = page == "gossip" and GossipFrame or QuestFrame
        if theirs and theirs:IsShown() then return end
        if page == "gossip" then self.gossipOpen = true else self.questOpen = true end
        self:Open(page, ...)
    elseif event == "GOSSIP_CLOSED" then
        local continuing = ...
        self.gossipOpen = false
        if self.page == "gossip" then self:CloseSoon(continuing == true and 0.3 or 0) end
    elseif event == "QUEST_FINISHED" then
        self.questOpen = false
        if QUEST_PAGE[self.page] then self:CloseSoon() end
    elseif event == "QUEST_ITEM_UPDATE" or event == "GET_ITEM_INFO_RECEIVED" then
        if QUEST_PAGE[self.page] then self:RefreshSoon() end
    elseif event == "QUEST_LOG_UPDATE" or event == "GOSSIP_OPTIONS_REFRESHED" then
        if self.page == "gossip" then self:RefreshSoon() end
    elseif event == "UNIT_PORTRAIT_UPDATE" or event == "PORTRAITS_UPDATED" then
        local unit = ...
        if self.frame and self.frame:IsShown() and (event == "PORTRAITS_UPDATED" or unit == "npc") then self:Portrait() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        self:KeysOff()
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UpdateKeys()
    elseif event == "ADDON_LOADED" then
        -- A Blizzard window loaded late is taken over as it arrives.
        if self:Wanted() then self:Mute() end
        self:HookGameWindows()
    end
end

-- If the game's own window opens anyway (a path this file does not know),
-- it keeps the conversation and this window steps aside.
function W:HookGameWindows()
    for _, frame in ipairs({ GossipFrame or false, QuestFrame or false }) do
        if frame and frame.HookScript and not self.hooked[frame] then
            self.hooked[frame] = true
            frame:HookScript("OnShow", function()
                if self.frame and self.frame:IsShown() then self:HideSilently() end
            end)
        end
    end
end

function W:Initialize()
    if self.events then self:Apply(); return end
    local events = CreateFrame("Frame")
    self.events = events
    for _, event in ipairs({ "GOSSIP_SHOW", "GOSSIP_CLOSED", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS",
        "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_ITEM_UPDATE", "GET_ITEM_INFO_RECEIVED", "QUEST_LOG_UPDATE",
        "GOSSIP_OPTIONS_REFRESHED", "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED", "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED", "ADDON_LOADED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, ...)
        local ok, err = pcall(self.OnEvent, self, event, ...)
        if not ok then self:Fail(err, event, ...) end
    end)
    self:HookGameWindows()
    self:Apply()
end
