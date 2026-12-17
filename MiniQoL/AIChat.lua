local _, ns = ...
local T = ns.Theme
local AI = { history = {}, nextTurn = 0 }
ns.AIChat = AI

local MAX_PROMPT, MAX_REPLY, HISTORY_TURNS = 1000, 5000, 3
local MAX_PACKET = (HISTORY_TURNS * (MAX_PROMPT + MAX_REPLY) + MAX_PROMPT) * 3 + 100
local READY = "Type a question and press Enter. Keep the Windows companion running."
BINDING_NAME_MINIQOL_AI_CHAT = "Toggle Mini QoL AI Chat"

-- The clipboard carries single-line ASCII packets. Encode every byte outside
-- the unreserved set so WoW never sees pipes, line breaks or chat markup here.
local function Encode(text)
    return (text:gsub("[^A-Za-z0-9_.-]", function(byte) return ("%%%02X"):format(byte:byte()) end))
end

local function Decode(text)
    if text:find("[^A-Za-z0-9_.%%-]") or text:gsub("%%(%x%x)", ""):find("%%") then return end
    return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

function AI:IsEnabled()
    return ns.db and ns.db.aiChatEnabled ~= false
end

function AI:Display(role, text, color)
    local plain = text:gsub("[%z\1-\9\11-\31\127]", ""):gsub("|", "||")
    self.transcript:AddMessage(role, T.Color(color))
    self.transcript:AddMessage(plain, T.Color(T.TEXT))
    self.transcript:ScrollToBottom()
end

function AI:Compose(text, status, color)
    self.pending = nil
    self.input:SetMaxBytes(MAX_PROMPT)
    self.input:SetText(text or "")
    self.input:SetFocus()
    self.primary:SetText("Ask")
    self.cancel:Hide()
    self.status:SetText(status or READY)
    self.status:SetTextColor(T.Color(color or T.MUTED))
end

function AI:SelectPrompt()
    self.input:SetText(self.pending.packet)
    self.input:SetFocus()
    self.input:HighlightText()
    self.status:SetText("Ctrl+C to send. After the chime, Ctrl+A then Ctrl+V here.")
    self.status:SetTextColor(T.Color(T.INFO))
end

function AI:Submit()
    if self.pending then
        self:SelectPrompt()
        return
    end
    local prompt = self.input:GetText():match("^%s*(.-)%s*$")
    if prompt == "" then return end
    self.nextTurn = self.nextTurn + 1
    self.session = self.session or ("%d-%d"):format(time(), math.random(100000, 999999))
    local id = self.session .. "-" .. self.nextTurn
    local messages = {}
    for _, turn in ipairs(self.history) do
        messages[#messages + 1] = Encode(turn.prompt)
        messages[#messages + 1] = Encode(turn.reply)
    end
    messages[#messages + 1] = Encode(prompt)
    self.pending = { id = id, prompt = prompt, packet = "MQAI1 ASK " .. id .. " " .. table.concat(messages, "~") }
    self.input:SetMaxBytes(MAX_PACKET)
    self.primary:SetText("Select prompt")
    self.cancel:Show()
    self:SelectPrompt()
end

function AI:Receive(text)
    local turn = self.pending
    if not turn then return end
    local state, id, body = text:match("^MQAI1 (%u+) ([0-9-]+) (.+)$")
    if not state or (state ~= "OK" and state ~= "ERROR") then return end
    if id ~= turn.id then
        self.status:SetText("That reply belongs to an earlier question. Select the current prompt to copy it again.")
        self.status:SetTextColor(T.Color(T.BAD))
        return
    end
    local reply = Decode(body)
    if not reply or #reply == 0 or #reply > MAX_REPLY then
        self.status:SetText("The reply could not be read. Select the prompt to copy it again.")
        self.status:SetTextColor(T.Color(T.BAD))
        return
    end
    if state == "ERROR" then
        self:Compose(turn.prompt, reply, T.BAD)
        return
    end
    self.history[#self.history + 1] = { prompt = turn.prompt, reply = reply }
    if #self.history > HISTORY_TURNS then table.remove(self.history, 1) end
    self:Display("You", turn.prompt, T.GOLD)
    self:Display("AI", reply, T.INFO)
    self:Compose()
end

function AI:Build()
    local frame = CreateFrame("Frame", "MiniQoLAIChat", UIParent, "BackdropTemplate")
    self.frame = frame
    frame:SetSize(620, 380)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
    T:Window(frame, 42)

    T:Text(frame, "AI Chat", "GameFontNormalLarge", nil, T.GOLD):SetPoint("TOPLEFT", 15, -12)
    T:CloseButton(frame):SetPoint("TOPRIGHT", -10, -10)
    local reset = T:Button(frame, "New chat", 80, 22, function()
        self.history = {}
        self.transcript:Clear()
        self:Compose()
    end)
    reset:SetPoint("TOPRIGHT", -43, -10)

    local transcript = CreateFrame("ScrollingMessageFrame", nil, frame)
    self.transcript = transcript
    transcript:SetPoint("TOPLEFT", 16, -54)
    transcript:SetPoint("BOTTOMRIGHT", -16, 83)
    transcript:SetFontObject("GameFontHighlight")
    transcript:SetJustifyH("LEFT")
    transcript:SetFading(false)
    transcript:SetMaxLines(160)
    transcript:SetSpacing(4)
    transcript:EnableMouseWheel(true)
    transcript:SetScript("OnMouseWheel", function(box, delta)
        if delta > 0 then box:ScrollUp() else box:ScrollDown() end
    end)

    local rule = T:Rule(frame)
    rule:SetPoint("BOTTOMLEFT", 16, 77)
    rule:SetPoint("BOTTOMRIGHT", -16, 77)
    self.status = T:Text(frame, READY, "GameFontHighlightSmall", 588, T.MUTED)
    self.status:SetPoint("BOTTOMLEFT", 16, 49)

    local input = T:Input(frame, 402, 28)
    self.input = input
    input:SetPoint("BOTTOMLEFT", 16, 14)
    input:SetMaxBytes(MAX_PROMPT)
    input:SetScript("OnEnterPressed", function() self:Submit() end)
    input:SetScript("OnEscapePressed", function() frame:Hide() end)
    input:SetScript("OnTextChanged", function(box, userInput)
        if userInput and self.pending then self:Receive(box:GetText()) end
    end)

    self.primary = T:Button(frame, "Ask", 104, 28, function() self:Submit() end)
    self.primary:SetPoint("LEFT", input, "RIGHT", 8, 0)
    self.primary:SetPrimary(true)
    self.cancel = T:Button(frame, "Cancel", 66, 28, function() self:Compose(self.pending.prompt) end)
    self.cancel:SetPoint("LEFT", self.primary, "RIGHT", 8, 0)
    self.cancel:Hide()
    frame:SetScript("OnHide", function() input:ClearFocus() end)
    frame:Hide()
end

function AI:Open()
    if not self:IsEnabled() then
        ns:Print("Turn on AI Chat in /mqol ai.")
        return
    end
    if not self.frame then self:Build() end
    if ns.panel then ns.panel:Hide() end
    self.frame:Show()
    self.input:SetFocus()
end

function AI:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

ns:RegisterFeature({ id = "ai.enabled", page = "ai", kind = "check", label = "Enable AI Chat",
    available = function() return ns.db ~= nil end,
    get = function() return AI:IsEnabled() end,
    set = function(value)
        ns.db.aiChatEnabled = value and true or false
        if not value and AI.frame then AI.frame:Hide() end
    end })
ns:RegisterFeature({ id = "ai.open", page = "ai", group = "Chat", kind = "action", label = "AI chat window",
    button = "Open",
    tooltip = "Open with /mqol ask, or bind Toggle Mini QoL AI Chat in the game's Keybindings.",
    available = function() return AI:IsEnabled() end,
    run = function() AI:Open() end })
ns:RegisterFeature({ id = "ai.companion", page = "ai", group = "Chat", kind = "info",
    label = "Run tools/AIChat.py on Windows. Copy each prepared prompt and paste the reply into the same field." })
