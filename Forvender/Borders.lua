-- The borders of the larger boxes (UI.Card): one that fits each theme, and one for each class in the class theme.
-- Our own pictures, drawn by tools/make_borders.py: corners in Art\borders, and an edge that repeats for each.
-- They are grey and get the theme's colour here. Two pixels are one unit.
local ADDON, ns = ...

local Borders = {}
ns.Borders = Borders

local ART = "Interface\\AddOns\\Forvender\\Art\\"
local CORNER, OUT = 32, 10 -- size of a corner, and how far it reaches out of the box
local TILE, THICK = 32, 8 -- length of the part of an edge that repeats, and its width, half of it outside
local LIGHT = 0.92 -- the borders' brightest colour, so that dark border colours still show the drawing

local CELLS = {}
for i, name in ipairs({ "forever", "night", "goblin", "map", "tide", "warrior", "paladin", "hunter", "rogue", "priest",
	"shaman", "mage", "warlock", "druid" }) do
	CELLS[name] = i - 1
end
local NAMES = {
	{ "line", "Plain" }, { "forever", "Bronze (WoW Forever)" }, { "night", "Moon and stars" }, { "goblin", "Cogs" }, { "map", "Compass" },
	{ "tide", "Rope and anchors" }, { "druid", "Leaves (Druid)" }, { "hunter", "Arrows (Hunter)" }, { "mage", "Runes (Mage)" },
	{ "paladin", "Shields (Paladin)" }, { "priest", "Halo (Priest)" }, { "rogue", "Daggers (Rogue)" }, { "shaman", "Lightning (Shaman)" },
	{ "warlock", "Skulls (Warlock)" }, { "warrior", "Chains (Warrior)" },
}
-- How far from the corner the edges start. Less where the corner's picture has gaps.
local START = { hunter = 2, tide = 2, night = 2, warrior = 3 }

local TURNS = { { "TOPLEFT", -1, 1, false, false }, { "TOPRIGHT", 1, 1, true, false }, { "BOTTOMLEFT", -1, -1, false, true }, { "BOTTOMRIGHT", 1, -1, true, true } }

-- Whether to use Controller Forever's border: picked in the options, or because the theme mirrors that addon.
function Borders:IsTheirs()
	return ns.db.border == "controller" or not CELLS[ns.db.border] and ns.db.border ~= "line" and ns.Theme:Current().mirror or false
end

-- The one picked in the options, or else the one that belongs to the theme. nil for a thin line: Plain Dark has that,
-- and so does a class without a picture.
function Borders:Name()
	if ns.db.border == "line" then
		return nil
	elseif CELLS[ns.db.border] then
		return ns.db.border
	end
	local name = ns.Theme:Current().ornament
	if name == "class" then
		local class = ns.Theme:Class()
		name = class and class:lower()
	end
	return name and CELLS[name] and name
end

-- A whole number of repeats, so that every edge starts and ends the same way.
local function Fit(own)
	local width, height = own.panel:GetSize()
	local start = own.start or 0
	local across, down = width - start * 2, height - start * 2
	if across <= 0 or down <= 0 then
		return
	end
	local x, y = math.max(1, math.floor(across / TILE + 0.5)), math.max(1, math.floor(down / TILE + 0.5))
	-- Upper left, lower left, upper right, lower right. The top of the picture always points out of the box.
	own.top:SetTexCoord(0, 0, 0, 1, x, 0, x, 1)
	own.bottom:SetTexCoord(0, 1, 0, 0, x, 1, x, 0)
	own.left:SetTexCoord(0, 0, y, 0, 0, 1, y, 1)
	own.right:SetTexCoord(0, 1, y, 1, 0, 0, y, 0)
end

local function Build(panel)
	local own = { panel = panel, pieces = {}, corners = {} }
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		own[side] = panel:CreateTexture(nil, "BORDER", nil, 2)
		own.pieces[#own.pieces + 1] = own[side]
	end
	for i, turn in ipairs(TURNS) do
		local corner = panel:CreateTexture(nil, "ARTWORK", nil, 6)
		corner:SetSize(CORNER, CORNER)
		corner:SetPoint(turn[1], turn[2] * OUT, turn[3] * OUT)
		corner:SetTexture(ART .. "borders")
		own.corners[i] = corner
		own.pieces[#own.pieces + 1] = corner
	end
	panel:HookScript("OnSizeChanged", function() Fit(own) end)
	return own
end

local function Place(own, start)
	own.start = start
	local half = THICK / 2
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		own[side]:ClearAllPoints()
	end
	own.top:SetPoint("TOPLEFT", start, half); own.top:SetPoint("TOPRIGHT", -start, half); own.top:SetHeight(THICK)
	own.bottom:SetPoint("BOTTOMLEFT", start, -half); own.bottom:SetPoint("BOTTOMRIGHT", -start, -half); own.bottom:SetHeight(THICK)
	own.left:SetPoint("TOPLEFT", -half, -start); own.left:SetPoint("BOTTOMLEFT", -half, start); own.left:SetWidth(THICK)
	own.right:SetPoint("TOPRIGHT", half, -start); own.right:SetPoint("BOTTOMRIGHT", half, start); own.right:SetWidth(THICK)
	Fit(own)
end

-- Draws the theme's border on a box, or takes it away. Returns whether the box has one now.
function Borders:Draw(panel, wanted)
	local name = wanted and self:Name()
	local own = panel.ornament
	if name and not own then
		own = Build(panel)
		panel.ornament = own
	end
	if own then
		for _, piece in ipairs(own.pieces) do
			piece:SetShown(name and true or false)
		end
	end
	if not name then
		return false
	end
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		own[side]:SetTexture(ART .. "edge_" .. name, "REPEAT", "CLAMP")
	end
	local x, y = CELLS[name] % 4 / 4, math.floor(CELLS[name] / 4) / 4
	for i, turn in ipairs(TURNS) do
		local l, r, t, b = x, x + 0.25, y, y + 0.25
		if turn[4] then l, r = r, l end
		if turn[5] then t, b = b, t end
		own.corners[i]:SetTexCoord(l, r, t, b)
	end
	Place(own, START[name] or 6)
	local r, g, b = ns.Theme:Get("border")
	local lift = LIGHT / math.max(r, g, b, 0.01)
	for _, piece in ipairs(own.pieces) do
		piece:SetVertexColor(r * lift, g * lift, b * lift)
	end
	return true
end

-- For the options.
Borders.optionRow = { key = "border", name = "Border", section = "look",
	help = "Around item details, the preview, the options and other large boxes. Drawn in the color of your theme.",
	fill = function(row)
		row.values, row.labels = { "theme" }, { "Match theme" }
		for _, entry in ipairs(NAMES) do
			row.values[#row.values + 1] = entry[1]
			row.labels[#row.labels + 1] = entry[2]
		end
		if ns.Mirror:HasBorder() or ns.db.border == "controller" then
			row.values[#row.values + 1] = "controller"
			row.labels[#row.labels + 1] = ns.Mirror:HasBorder() and "Controller Forever" or "Controller Forever is off"
		end
	end }
