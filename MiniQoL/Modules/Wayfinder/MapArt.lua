-- Mini QoL packaging adapter; upstream source and credits follow.
MiniQoLRuntime:Execute("Wayfinder", function(...)
-- Complete cartography underneath exploration fog. Loading an artwork texture
-- never discovers its area: discovery still comes from the character's own data.
local _, ns = ...
local complete = {}

local function Key(info)
	return table.concat({info.textureWidth,info.textureHeight,info.offsetX,info.offsetY}, ":")
end

function ns.GetExplorationOverlays(mapID)
	local native = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}
	if ns:GetSetting("unexploredTerrain")==ns.UNEXPLORED_HIDDEN then return native end
	local art = C_Map.GetMapArtID and C_Map.GetMapArtID(mapID)
	local records = art and ns.MapOverlayData[art]
	if not records then return native end
	if not complete[art] then
		local result = {}
		for _,record in ipairs(records) do
			local files={};for i=5,#record do files[#files+1]=record[i] end
			result[#result+1]={textureWidth=record[1],textureHeight=record[2],
				offsetX=record[3],offsetY=record[4],fileDataIDs=files}
		end
		complete[art]=result
	end
	local found,result={},{}
	for _,overlay in ipairs(native) do found[Key(overlay)]=true end
	for _,overlay in ipairs(complete[art]) do
		if not found[Key(overlay)] then result[#result+1]=overlay end
	end
	-- Prefer the client's live metadata for anything it already exposes.
	for _,overlay in ipairs(native) do result[#result+1]=overlay end
	return result
end

-- Shift+M's larger view lives on our own frame. Keep Blizzard's small canvas,
-- its discovery state, its providers and its saved position untouched.
local Zone = { zooms = { 8, 5, 3, 2, 1.5, 1 }, defaultZoom = 4 }
ns.ExpandedZone = Zone
local min, max = math.min, math.max

local function DrawArt(view, mapID, rect)
	local layers = C_Map.GetMapArtLayers(mapID)
	local layer = layers and layers[1]
	local files = layer and C_Map.GetMapArtLayerTextures(mapID, 1)
	if not files or not files[1] then return false end
	local w, h, tw, th = layer.layerWidth, layer.layerHeight, layer.tileWidth, layer.tileHeight
	if not (w and h and tw and th and min(w, h, tw, th) > 0) then return false end
	if not view.art then
		view.art = CreateFrame("Frame", nil, view.view)
		view.art:SetFrameLevel(view.view:GetFrameLevel())
		view.art:EnableMouse(false)
	end
	local width, height = rect.width * view.scale, rect.height * view.scale
	view.art:SetSize(width, height)
	local sx, sy, used = width / w, height / h, 0
	local function Tile(file, x, y, dx, dy, u, v, level)
		used = used + 1
		local tex = view.textures[used] or view.art:CreateTexture(nil, "ARTWORK")
		view.textures[used] = tex
		tex:SetDrawLayer("ARTWORK", level or 0)
		tex:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR")
		tex:SetTexCoord(0, u, 0, v)
		tex:SetPoint("TOPLEFT", view.art, "TOPLEFT", x * sx, -y * sy)
		tex:SetSize(dx * sx, dy * sy)
		tex:Show()
	end
	local cols = math.ceil(w / tw)
	for i, file in ipairs(files) do
		local x, y = (i - 1) % cols * tw, math.floor((i - 1) / cols) * th
		local dx, dy = min(tw, w - x), min(th, h - y)
		if dx > 0 and dy > 0 then Tile(file, x, y, dx, dy, dx / tw, dy / th) end
	end
	for _, overlay in ipairs(ns.GetExplorationOverlays(mapID)) do
		ns.LayoutExplorationOverlay(overlay, tw, th, Tile)
	end
	for i = used + 1, #view.textures do view.textures[i]:Hide() end
	return true
end

function Zone:Clamp(north, west)
	local r, dy, dx = self.rect, self.halfHeight / self.scale, self.halfWidth / self.scale
	return max(r.top - r.height + dy, min(r.top - dy, north)),
		max(r.left - r.width + dx, min(r.left - dx, west))
end

function Zone:Update()
	local mapID = ns:GetSetting("zoneMap") and self.options.map:GetMapID()
	local rect = mapID and ns.GetMapRect(mapID)
	if not rect or self.indoor.expanded then
		self.open:Hide()
		if self.expanded then self:SetExpanded(false) end
		return
	end
	self.open:SetShown(not self.expanded)
	if not self.expanded then return end
	if self.mapID ~= mapID then
		self.mapID, self.rect, self.cont = mapID, rect, rect.cont
		self.drawn = nil
		self:Center()
	end
	local ratio = rect.width / rect.height
	local screen = UIParent:GetEffectiveScale() / self.frame:GetEffectiveScale()
	local width = min(780, UIParent:GetWidth() * screen * 0.75, UIParent:GetHeight() * screen * ratio * 0.75)
	local height = width / ratio
	if self.width ~= width or self.height ~= height then
		self.width, self.height, self.drawn = width, height, nil
		self.frame:SetSize(width + 8, height + 8)
		self.halfWidth, self.halfHeight = width / 2, height / 2
	end
	local redraw = not self.drawn
	if redraw then
		self.scale = width / rect.width * Zone.zooms[self.zoom]
		if not DrawArt(self, mapID, rect) then self:SetExpanded(false); return end
		self.drawn, self.pinsAt = true, nil
	end
	self:Pan()
	local px, py = ns.AntTrails.PlayerWorld(self.cont)
	local north, west = self:Clamp(self.panNorth or px or rect.top - rect.height / 2,
		self.panWest or py or rect.left - rect.width / 2)
	if self.panNorth then self.panNorth, self.panWest = north, west end
	if redraw or self.north ~= north or self.west ~= west then
		self.north, self.west, redraw = north, west, true
		self.art:SetPoint("TOPLEFT", self.view, "CENTER", (west - rect.left) * self.scale, (rect.top - north) * self.scale)
	end
	if not self.frame:IsShown() then self.frame:Show() end
	self:UpdateOverlays(px, py, redraw)
end

end)
