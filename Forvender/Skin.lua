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
	s.shade = s.window:CreateTexture(nil, "BACKGROUND", nil, -7)
	s.mask = s.area:CreateMaskTexture()
	s.mask:SetAllPoints(s.area)
	Slice(s.mask, ART .. "window_mask")
	for _, texture in ipairs({ s.base, s.shade }) do
		texture:SetAllPoints(s.area)
		texture:AddMaskTexture(s.mask)
	end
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
	end
	s.shade:SetShown(not bronze and theme.shade > 0)
	s.shade:SetTexture("Interface\\Buttons\\WHITE8X8")
	s.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, theme.shade), CreateColor(0, 0, 0, 0))
end

local function HideOwn(s)
	for _, texture in ipairs({ s.base, s.shade, s.frame }) do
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
Skin.optionRow = { key = "theme", name = "Theme", section = "look", get = function() return ns.Theme:Key() end }

local function FillRow()
	Skin.optionRow.values, Skin.optionRow.labels = ns.Theme:Choices()
end
FillRow()
ns:On("THEME_CHANGED", FillRow)
