-- Hidden bag buttons must leave the active set and resume on reuse.
local gearwise = ...
local ns = { profile = {}, db = { bags = true, quests = true }, loggedIn = true,
    Number = function(n) return type(n) == "number" and n end,
    Text = function(t) return t end, Compare = { Get = function() return nil end } }
MiniQoLRuntime = { Execute = function(_, name, chunk) return chunk(name, ns) end }
assert(loadfile(gearwise .. "/Display.lua"))("Gearwise", ns)
local display = ns.Display
local deferred, periodic, scans, reads = nil, nil, 0, 0
C_Timer = {
    After = function(_, fn) assert(not deferred); deferred = fn end,
    NewTicker = function(_, fn) periodic = fn end,
}
local function flush()
    local fn = deferred
    deferred = nil
    fn()
end
GameTooltip = { HookScript = function() end, IsShown = function() return false end }
ItemRefTooltip = GameTooltip
function display:Discover() scans = scans + 1 end
function display:Link() reads = reads + 1; return "item:1", 2 end
local button = { bag = 0, CreateTexture = function() end, GetID = function() return 1 end,
    IsVisible = function(self) return self.shown end, HookScript = function(self, name, fn) self[name] = fn end }
display:Init()
display:Track(button)
flush()
local initial = scans
periodic(); periodic(); periodic()
assert(reads == 0 and scans == initial, "no hidden item polling between discovery passes")
periodic()
assert(scans == initial + 1, "third-party discovery still runs")
button.shown = true
button:OnShow()
display:Schedule()
flush()
assert(reads == 1, "coalesced updates refresh a visible button once")
periodic()
assert(reads == 2, "refresh visible items without another discovery pass")
button.shown = false
button:OnHide()
periodic()
assert(reads == 2, "hidden buttons leave the active set")
button.shown = true
button:OnShow()
flush()
assert(reads == 3, "reused buttons rejoin the active set")
print("Gear display: hidden buttons, discovery, event coalescing and reuse passed")
