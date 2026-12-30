-- The window itself: background texture, shade, rounded corners and the frame around it.
local ADDON, ns = ...

local Skin = {}
ns.Skin = Skin

local ART = "Interface\\AddOns\\Forvender\\Art\\"
local HALF = 0.5 -- frame pictures are drawn at half their size, so they stay sharp on large screens
local FRAME_REACH = { line = 3, corners = 3, brass = 5 } -- how far each frame sticks out of the window

local main -- what was dressed first: the vendor window

-- One picture stretched over any size with its corners kept as drawn.
local function Slice(texture, file)
	texture:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	texture:SetTextureSliceMargins(48, 48, 48, 48)
	texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

-- WoW Forever's own heavy bronze frame, the one around its character screens. nil if this client lacks it.
local BRONZE, BRONZE_BACK, BRACKET = "heavybronze-frame-basic", "heavybronze-frame-background", "heavybronze-horz-cornerbracket-"
local BRONZE_REACH, BRACKET_MAX = 10, 72

local function GameFrame(s)
	if s.game == nil then
		s.game = false
		if C_Texture.GetAtlasInfo(BRONZE) and C_Texture.GetAtlasInfo(BRONZE_BACK) then
			s.game = CreateFrame("Frame", nil, s.window)
			s.game:SetPoint("TOPLEFT", -BRONZE_REACH, BRONZE_REACH)
			s.game:SetPoint("BOTTOMRIGHT", BRONZE_REACH, -BRONZE_REACH)
			s.game.back = s.window:CreateTexture(nil, "BACKGROUND", nil, -6)
			s.game.back:SetAllPoints(s.window)
			s.game.back:SetAtlas(BRONZE_BACK)
			local edge = s.game:CreateTexture(nil, "BORDER")
			edge:SetAllPoints()
			edge:SetAtlas(BRONZE)
			for name, point in pairs({ TL = "TOPLEFT", TR = "TOPRIGHT", BL = "BOTTOMLEFT", BR = "BOTTOMRIGHT" }) do
				local info = C_Texture.GetAtlasInfo(BRACKET .. name)
				if info then
					local fit = math.min(1, BRACKET_MAX / math.max(info.width, info.height, 1))
					local bracket = s.game:CreateTexture(nil, "ARTWORK")
					bracket:SetPoint(point)
					bracket:SetAtlas(BRACKET .. name)
					bracket:SetSize(info.width * fit, info.height * fit)
				end
			end
		end
	end
	return s.game or nil
end

-- The picture behind the talents in the game's own window: one for each of WoW Forever's classes. Only its name is
-- here, the picture comes from the client. A class without one keeps the plain texture of the theme.
local TALENTS, TALENTS_SHAPE = "talent-background-", 1212 / 595 -- width to height, as the talent window shows it
local STRENGTH = { soft = 0.35, strong = 0.55 } -- how much of its light is left, so that words on it stay readable

local function TalentArt()
	local class = ns.Theme:Class()
	local info = class and C_Texture.GetAtlasInfo(TALENTS .. class:lower())
	local file = info and (info.file or info.filename)
	return file and info.leftTexCoord and info, file
end

-- Fills the window with the middle of the picture: what doesn't fit is cut off, nothing is stretched.
local function FitArt(s)
	local info = s.info
	local width, height = s.area:GetSize()
	if not info or width <= 0 or height <= 0 then
		return
	end
	local shape = width / height
	local across, down = math.min(1, shape / TALENTS_SHAPE), math.min(1, TALENTS_SHAPE / shape)
	local wide, high = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
	local x, y = info.leftTexCoord + wide * (1 - across) / 2, info.topTexCoord + high * (1 - down) / 2
	s.art:SetTexCoord(x, x + wide * across, y, y + high * down)
end

local function DrawArt(s, theme)
	local light = theme.key == "class" and STRENGTH[ns.db.classArt]
	local info, file
	if light then
		info, file = TalentArt()
	end
	s.info = info
	s.art:SetShown(info and true or false)
	if info then
		s.art:SetTexture(file)
		s.art:SetVertexColor(light, light, light)
		FitArt(s)
	end
end

local function Build(s)
	-- As big as the frame around the window. Two plain frames in between, because Controller Forever looks how far
	-- our window and the two levels of frames in it reach, and does not reckon with a scale of their own: with this
	-- one directly in the window it saw a window twice as wide, and made its bags small to fit beside that.
	s.area = CreateFrame("Frame", nil, CreateFrame("Frame", nil, CreateFrame("Frame", nil, s.window)))
	s.area:SetFrameLevel(s.window:GetFrameLevel() + 1)
	s.area:SetScale(HALF)
	s.frame = s.area:CreateTexture(nil, "OVERLAY")
	s.frame:SetAllPoints()
	s.base = s.window:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.art = s.window:CreateTexture(nil, "BACKGROUND", nil, -7)
	s.shade = s.window:CreateTexture(nil, "BACKGROUND", nil, -6)
	s.mask = s.area:CreateMaskTexture()
	s.mask:SetAllPoints(s.area)
	Slice(s.mask, ART .. "window_mask")
	for _, texture in ipairs({ s.base, s.art, s.shade }) do
		texture:SetAllPoints(s.area)
		texture:AddMaskTexture(s.mask)
	end
	s.area:SetScript("OnSizeChanged", function() FitArt(s) end) -- the window is wider with the item panel
end

local function DrawOwn(s, theme)
	local style = theme.frame
	local bronze = style == "game" and GameFrame(s)
	if style == "game" then
		style = "brass" -- what shows if the game's frame is missing
	end
	s.reach = bronze and BRONZE_REACH or FRAME_REACH[style]
	s.base:SetShown(not bronze)
	s.frame:SetShown(not bronze)
	if bronze then
		bronze:Show()
		bronze.back:Show()
	else
		s.area:ClearAllPoints()
		s.area:SetPoint("TOPLEFT", s.window, "TOPLEFT", -s.reach / HALF, s.reach / HALF)
		s.area:SetPoint("BOTTOMRIGHT", s.window, "BOTTOMRIGHT", s.reach / HALF, -s.reach / HALF)
		Slice(s.frame, ART .. "frame_" .. style)
		s.frame:SetVertexColor(unpack(theme.border))
		local r, g, b, a = unpack(theme.back)
		local mean = 1
		if theme.pattern then
			mean = ns.PatternMean[theme.pattern]
			s.base:SetTexture(ART .. "back_" .. theme.pattern, "REPEAT", "REPEAT")
		else
			s.base:SetTexture("Interface\\Buttons\\WHITE8X8")
		end
		s.base:SetHorizTile(theme.pattern and true or false)
		s.base:SetVertTile(theme.pattern and true or false)
		s.base:SetVertexColor(r / mean, g / mean, b / mean, a)
		DrawArt(s, theme)
	end
	s.shade:SetShown(not bronze and theme.shade > 0)
	s.shade:SetTexture("Interface\\Buttons\\WHITE8X8")
	s.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, theme.shade), CreateColor(0, 0, 0, 0))
end

local function HideOwn(s)
	for _, texture in ipairs({ s.base, s.art, s.shade, s.frame }) do
		texture:Hide()
	end
	if s.game then
		s.game:Hide()
		s.game.back:Hide()
	end
end

local function Draw(s)
	local theme = ns.Theme:Current()
	HideOwn(s)
	ns.Mirror:Hide(s.window)
	local outside = theme.mirror and ns.Mirror:Draw(s.window)
	if outside then
		s.reach = outside
	else
		DrawOwn(s, theme)
	end
end

-- Gives `window` the theme's background and frame, and keeps them up to date.
function Skin:Dress(window)
	local s = { window = window, reach = 0 }
	main = main or s
	Build(s)
	ns.Theme:Paint(s.area, function() Draw(s) end)
end

-- How far the vendor window's frame sticks out, for things that dock beside it.
function Skin:Reach()
	return main.reach
end

-- The theme row for the options. What can be picked depends on Controller Forever, so it is filled in later.
Skin.optionRow = { key = "theme", name = "Theme", section = "look", changesRows = true, get = function() return ns.Theme:Key() end }

-- Shown under it with the class theme.
local function ClassTheme()
	return ns.Theme:Key() == "class"
end
Skin.classRow = { key = "classLook", name = "Class look", section = "look", when = ClassTheme, changesRows = true,
	fill = function(row) row.values, row.labels = ns.Theme:ClassChoices() end,
	help = "The color, border and background of a class. Your class follows the character you play." }
Skin.colorRow = { key = "classColors", name = "Class colors", section = "look", when = ClassTheme, values = { "forvender", "blizzard" },
	labels = { "Forvender", "Blizzard" }, help = "They differ for paladins: Forvender makes them gold, Blizzard pink." }
-- Only if the game has a picture for this class.
Skin.artRow = { key = "classArt", name = "Talent page picture", section = "look", values = { "soft", "strong", "off" },
	labels = { "Dimmed", "Brighter", "Off" }, help = "The picture behind the talents of this class, as this window's background.",
	when = function() return ClassTheme() and TalentArt() ~= nil end }

local function FillRow()
	Skin.optionRow.values, Skin.optionRow.labels = ns.Theme:Choices()
end
FillRow()
ns:On("THEME_CHANGED", FillRow)
