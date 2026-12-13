-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Gearwise", function(...)
local addonName, ns = ...
Gearwise = ns
ns.name, ns.revision = addonName, 0

function ns.Readable(value)
	if issecretvalue and issecretvalue(value) then return false end
	if canaccessvalue and not canaccessvalue(value) then return false end
	return value ~= nil
end

function ns.Number(value)
	return ns.Readable(value) and type(value) == "number" and value == value
		and value > -math.huge and value < math.huge
end

function ns.Text(value)
	return ns.Readable(value) and type(value) == "string" and value ~= "" and value or nil
end

function ns.Print(text)
	print("|cff8bc5e8Gear|r: " .. text)
end

ns.slotNames = {
	[1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest",
	[6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands",
	[11] = "Ring", [12] = "Ring", [13] = "Trinket", [14] = "Trinket",
	[15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged", [19] = "Tabard",
}

function ns:Invalidate(items)
	self.revision = self.revision + 1
	self.Compare:Clear()
	if items then self.Items:Clear() end
	self.profile = self.Profiles:Detect()
	self.Display:Schedule()
	if self.Upgrades then self.Upgrades:Schedule() end
	if self.Options.Refresh then self.Options:Refresh() end
end

-- Game events come in bursts: one swap is several equipment and bag events,
-- and each used to wipe the caches and read every talent again on the spot.
-- They now only mark what is stale, and one pass on the next frame does the
-- work once.
local staleItems, flushing
local function Flush()
	local items = staleItems
	staleItems, flushing = nil, nil
	ns:Invalidate(items)
end

function ns:Stale(items)
	staleItems = staleItems or items
	if flushing then return end
	flushing = true
	C_Timer.After(0, Flush)
end

function ns:SetOption(key, value)
	self.db[key] = value
	self:Invalidate(false)
end

local events = CreateFrame("Frame")
local talentEvents = { PLAYER_TALENT_UPDATE = true, CHARACTER_POINTS_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true,
	TRAIT_CONFIG_UPDATED = true, TRAIT_CONFIG_LIST_UPDATED = true, PLAYER_SPECIALIZATION_CHANGED = true,
	SPELLS_CHANGED = true, PLAYER_ENTERING_WORLD = true, PLAYER_REGEN_ENABLED = true }
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == addonName then
			GearwiseDB = type(GearwiseDB) == "table" and GearwiseDB or {}
			ns.db = GearwiseDB
			for key, default in pairs({ spec = "auto", mode = "auto", bags = true, quests = true,
				tooltips = true, unusable = true, popups = true, styles = true, spaceToEquip = true }) do
				if ns.db[key] == nil then ns.db[key] = default end
			end
			if type(ns.db.styleRejected) ~= "table" then ns.db.styleRejected = {} end
		elseif ns.loggedIn then
			ns.Display:InstallHooks()
		end
	elseif event == "PLAYER_LOGIN" then
		ns.loggedIn = true
		ns.profile = ns.Profiles:Detect()
		ns.Display:Init()
		ns.Upgrades:Init()
		ns.Sidegrades:Init()
		ns.Options:Init()
		for _, name in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
			"SKILL_LINES_CHANGED", "UPDATE_FACTION",
			"GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_ITEM_UPDATE",
			"QUEST_LOG_UPDATE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
			"PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED" }) do
			pcall(events.RegisterEvent, events, name)
		end
		for name in pairs(talentEvents) do pcall(events.RegisterEvent, events, name) end
	elseif ns.loggedIn then
		if event == "QUEST_DETAIL" or event == "QUEST_COMPLETE" or event == "QUEST_LOG_UPDATE" or event == "QUEST_ITEM_UPDATE" then
			ns.Display:Schedule()
		elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
			-- These fire for every item any addon loads. Only one Gearwise is
			-- waiting on changes anything here.
			if ns.Items:Arrived(...) then ns:Stale(true) end
		else
			if talentEvents[event] then ns.Profiles.traitsDirty = true end
			if event == "PLAYER_LEVEL_UP" then
				local level = ...
				if ns.Number(level) then ns.level = level end
			end
			ns:Stale(event ~= "BAG_UPDATE_DELAYED" and event ~= "PLAYER_REGEN_ENABLED")
		end
	end
end)

end)
