-- Building blocks (text, panels, money) and the button hints along the bottom.
local ADDON, ns = ...

local UI = {}
ns.UI = UI

function UI.Text(parent, size, color)
	local text = parent:CreateFontString(nil, "OVERLAY")
	text:SetFont(STANDARD_TEXT_FONT, size, "")
	text:SetShadowOffset(1, -1)
	text:SetShadowColor(0, 0, 0, 0.8)
	text.color = color or "text"
	ns.Theme:Paint(text, function(region) region:SetTextColor(ns.Theme:Get(region.color)) end)
	function text:SetThemeColor(name)
		self.color = name
		self:SetTextColor(ns.Theme:Get(name))
	end
	return text
end

-- The heading over a group of items: capitals, or smaller for a group in a section.
local HEADING, LABEL = 15, 13

local function Heading(name, count, label)
	return ("%s  %d"):format(label and name or name:upper(), count)
end

-- Draws the headings of one page into `parent`. `pool` is a table that keeps the pieces between calls.
function UI.DrawHeadings(parent, pool, list)
	for i, info in ipairs(list) do
		local heading = pool[i]
		if not heading then
			heading = { big = UI.Text(parent, HEADING, "accent"), small = UI.Text(parent, LABEL, "dim"), line = parent:CreateTexture(nil, "ARTWORK") }
			heading.line:SetHeight(1)
			ns.Theme:Paint(heading.line, function(region)
				local r, g, b = ns.Theme:Get("border")
				region:SetColorTexture(r, g, b, 0.55)
			end)
			pool[i] = heading
		end
		local text = info.label and heading.small or heading.big
		heading.big:SetShown(not info.label)
		heading.small:SetShown(info.label and true or false)
		text:ClearAllPoints()
		text:SetPoint("TOPLEFT", info.x + 6, -info.y - (info.label and 1 or 4))
		text:SetText(Heading(info.name, info.count, info.label))
		heading.line:ClearAllPoints()
		heading.line:SetPoint("TOPLEFT", info.x + 6, -info.y - (info.label and 17 or 22))
		heading.line:SetWidth(info.width - 14)
		heading.line:SetShown(not info.section) -- the groups in it have their own
	end
	for i = #list + 1, #pool do
		pool[i].big:Hide()
		pool[i].small:Hide()
		pool[i].line:Hide()
	end
end

local PAGE_GLYPH = 24 -- the stick in front of "Page 1 of 3"
local rulers, hidden = {}, CreateFrame("Frame") -- texts that are only measured
hidden:Hide()
local function WidthOf(words, size)
	rulers[size] = rulers[size] or UI.Text(hidden, size)
	rulers[size]:SetText(words)
	return rulers[size]:GetStringWidth()
end

-- Layout.Paginate with real text widths. note(count) is the text in the top right corner when there are that many
-- pages; headings on the first row stay clear of it.
function UI.Paginate(groups, metrics, note)
	metrics.headingWidth = function(group)
		return WidthOf(Heading(group.name, group.count or #group.items, group.section), group.section and LABEL or HEADING) + 14
	end
	metrics.header, metrics.label, metrics.gap = 24, 19, metrics.gap or 6
	metrics.reserve = 0
	local pages, slots
	for _ = 1, 3 do -- less room can mean one more page, and a longer note
		pages, slots = ns.Layout.Paginate(groups, metrics)
		local words = note(#pages)
		local width = words ~= "" and WidthOf(words, 14) + 8 + (#pages > 1 and PAGE_GLYPH + 4 or 0) or 0
		if width <= metrics.reserve then
			break
		end
		metrics.reserve = width
	end
	return pages, slots
end

-- The boxes inside the window have the theme's corners: a little rounded, unless a mirrored look is square or cut.
local ART = "Interface\\AddOns\\Forvender\\Art\\"
local RADIUS = { 5, 5, 7 } -- by thickness

local function Shape()
	return ns.Theme:Current().corner
end

-- These pieces are pictures. SetColorTexture tints them, so callers can treat them like plain colour.
local function Tint(region, r, g, b, a)
	region:SetVertexColor(r, g, b, a or 1)
end

local CORNERS = { -- point, then which way the top left picture is turned
	{ "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 }, { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
}

-- Four thin edges and four corners. thickness (1, 2 or 3) is in UI units; pixel snapping is off so edges keep
-- the same width. Returns all the pieces: to recolour an outline, call SetColorTexture on each one.
function UI.Outline(frame, thickness, color, layer)
	local pieces = {}
	local radius = RADIUS[thickness]
	for i = 1, 4 do
		local edge = frame:CreateTexture(nil, layer or "BORDER")
		edge:SetSnapToPixelGrid(false)
		edge:SetTexelSnappingBias(0)
		ns.Theme:Paint(edge, function(region) region:SetColorTexture(ns.Theme:Get(color)) end)
		pieces[i] = edge
	end
	pieces[1]:SetPoint("TOPLEFT", radius, 0); pieces[1]:SetPoint("TOPRIGHT", -radius, 0); pieces[1]:SetHeight(thickness)
	pieces[2]:SetPoint("BOTTOMLEFT", radius, 0); pieces[2]:SetPoint("BOTTOMRIGHT", -radius, 0); pieces[2]:SetHeight(thickness)
	pieces[3]:SetPoint("TOPLEFT", 0, -radius); pieces[3]:SetPoint("BOTTOMLEFT", 0, radius); pieces[3]:SetWidth(thickness)
	pieces[4]:SetPoint("TOPRIGHT", 0, -radius); pieces[4]:SetPoint("BOTTOMRIGHT", 0, radius); pieces[4]:SetWidth(thickness)
	for i, turn in ipairs(CORNERS) do
		local corner = frame:CreateTexture(nil, layer or "BORDER")
		corner:SetSnapToPixelGrid(false)
		corner:SetTexelSnappingBias(0)
		corner:SetPoint(turn[1])
		corner:SetSize(radius, radius)
		corner.SetColorTexture = Tint
		ns.Theme:Paint(corner, function(region)
			region:SetTexture(ART .. "corner_" .. Shape() .. "_" .. thickness)
			region:SetTexCoord(turn[2], turn[3], turn[4], turn[5])
			region:SetColorTexture(ns.Theme:Get(color))
		end)
		pieces[4 + i] = corner
	end
	return pieces
end

function UI.Fill(frame, color)
	local fill = frame:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints()
	fill.SetColorTexture = Tint
	ns.Theme:Paint(fill, function(region)
		region:SetTexture(ART .. "fill_" .. Shape())
		region:SetTextureSliceMargins(8, 8, 8, 8)
		region:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
		region:SetColorTexture(ns.Theme:Get(color))
	end)
	return fill
end

function UI.Panel(parent, bg, border, frameType)
	local panel = CreateFrame(frameType or "Frame", nil, parent)
	panel.fill = UI.Fill(panel, bg or "panel")
	panel.edges = UI.Outline(panel, 1, border or "border")
	return panel
end

-- A panel for the larger boxes: item details, the amount picker, questions. It has the theme's own border. While the
-- theme mirrors Controller Forever, that addon draws its box border on it instead. The fill stays underneath, because its
-- background lets things shine through.
function UI.Card(parent, bg, border)
	local panel = UI.Panel(parent, bg, border)
	ns.Theme:Paint(panel, function()
		local theirs = ns.Borders and ns.Borders:IsTheirs() and ns.Mirror:Card(panel, border == "accent")
		if not theirs and ns.Mirror then
			ns.Mirror:HideCard(panel)
		end
		local ours = ns.Borders and ns.Borders:Draw(panel, not theirs)
		for _, piece in ipairs(panel.edges) do
			piece:SetShown(not theirs and not ours)
		end
	end)
	return panel
end

function UI.Money(copper)
	return C_CurrencyInfo.GetCoinTextureString(copper or 0)
end

-- For tiles: the two largest coins, as coloured letters. 12050 -> "1g 20s"
function UI.ShortMoney(copper)
	local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	if gold > 0 then parts[#parts + 1] = ("%d|cffffd700g|r"):format(gold) end
	if silver > 0 then parts[#parts + 1] = ("%d|cffc7c7cfs|r"):format(silver) end
	if rest > 0 and #parts < 2 and gold < 1 then parts[#parts + 1] = ("%d|cffeda55fc|r"):format(rest) end
	return table.concat(parts, " ")
end

---------------------------------------------------------------------------------------------------------------
-- Button hints
---------------------------------------------------------------------------------------------------------------

local Hints = {}
ns.Hints = Hints

local PAD = {
	A = "PAD1", B = "PAD2", X = "PAD3", Y = "PAD4", LB = "PADLSHOULDER", RB = "PADRSHOULDER",
	LT = "PADLTRIGGER", RT = "PADRTRIGGER", RS = "PADRSTICK", LS = "PADLSTICK", MENU = "PADFORWARD", VIEW = "PADBACK",
	UP = "PADDUP", DOWN = "PADDDOWN", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT", STICK = GAMEPAD_STICK_RIGHT_VERTICAL, STICKPAGE = GAMEPAD_STICK_RIGHT_HORIZONTAL,
}
local LETTERS = { UP = "^", DOWN = "v", LEFT = "<", RIGHT = ">", MENU = "M", VIEW = "V", STICK = "R", STICKPAGE = "R" }
local SWAP = { LB = "LT", RB = "RT", LT = "LB", RT = "RB" }
local glyphs = {}

-- In our code LT and RT always mean "change tab", and LB and RB "change category". By default the player has
-- them the other way round on the controller. This turns one into the other, in both directions.
function UI.SwapShoulders(key)
	return ns.db.bumpers == "tabs" and SWAP[key] or key
end

-- On a PlayStation controller the game's Select is the left side of the touchpad. Controller Forever can make the
-- Create button Select too, and then that is the button players know.
local function CreateIsSelect()
	local ok, on = pcall(function() return ControllerForever.ModButtons.createOn end)
	return ok and on == true
end

-- The game's own pictures for each kind of controller, for players who choose one in Options. The game can only
-- be asked about the controller in use.
local PICTURES = {
	xbox = {
		A = "buttona", B = "buttonb", X = "buttonx", Y = "buttony", LB = "trigger-lb", RB = "trigger-rb",
		LT = "trigger-lt", RT = "trigger-rt", LS = "stick-l3", RS = "stick-r3", STICK = "stick-updown", STICKPAGE = "stickr-leftright", MENU = "menu", VIEW = "view",
		UP = "dpadup", DOWN = "dpaddown", LEFT = "dpadleft", RIGHT = "dpadright",
	},
	playstation = {
		A = "buttoncrox", B = "buttoncircle", X = "buttonsquare", Y = "buttontriangle", LB = "triggerl1", RB = "triggerr1",
		LT = "triggerl2", RT = "triggerr2", LS = "stickl3", RS = "stickr3", STICK = "stickr-updown", STICKPAGE = "stickr-leftright", MENU = "menu", VIEW = "touchpad",
		UP = "dpadup", DOWN = "dpaddown", LEFT = "dpadleft", RIGHT = "dpadright",
	},
}
local PREFIX = { xbox = "gamepad-xbox1-", playstation = "gamepad-ps-" }

-- Our own pictures without a brand: places in Art\buttons, which has four in a row.
local GENERIC = {}
for i, key in ipairs({ "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "MENU", "VIEW", "UP", "DOWN", "LEFT", "RIGHT" }) do
	GENERIC[key] = i - 1
end

local function PictureFor(key)
	local set = PICTURES[ns.db.buttons]
	if set then
		return set[key] and PREFIX[ns.db.buttons] .. set[key] .. "-normal"
	end
	local ok, atlas = pcall(function()
		return InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture(PAD[key])
	end)
	return ok and atlas
end

-- Shows the button the way the player chose, by default as the game draws it for the controller in use, or a
-- plain letter if there is no picture.
local function SetGlyph(glyph, key)
	glyph:SetAlpha(ns.Input:UsesPad() and 1 or 0)
	key = UI.SwapShoulders(key)
	-- Controller Forever's, while the theme mirrors it. Its bumpers are twice as wide as tall: those are drawn a little
	-- lower, and stick out of the glyph's own square on both sides. The hint bar leaves room for that.
	local theirs = ns.db.buttons == "auto" and ns.Theme:Current().mirror and ns.Mirror:Glyph(key)
	glyph.theirs:SetShown(theirs and true or false)
	glyph.over = 0
	if theirs then
		local size = glyph:GetHeight()
		local height = theirs.wide > 1 and size * 0.75 or size
		glyph.over = math.max(0, (height * theirs.wide - size) / 2)
		glyph.theirs:SetTexture(theirs.file)
		glyph.theirs:SetSize(height * theirs.wide, height)
		glyph.own:Hide()
		glyph.icon:Hide()
		glyph.letter:Hide()
		return
	end
	local cell = ns.db.buttons == "generic" and GENERIC[key]
	if ns.db.buttons == "generic" and (key == "STICK" or key == "STICKPAGE") then
		glyph.own:SetTexture(ART .. "stick")
		if key == "STICK" then
			glyph.own:SetTexCoord(0, 1, 0, 0.5)
		else
			glyph.own:SetTexCoord(0, 1, 0.5, 1)
		end
		glyph.own:Show()
		glyph.icon:Hide()
		glyph.letter:Hide()
		return
	end
	glyph.own:SetShown(cell and true or false)
	if cell then
		glyph.own:SetTexture(ART .. "buttons")
		local x, y = cell % 4 / 4, math.floor(cell / 4) / 4
		glyph.own:SetTexCoord(x, x + 0.25, y, y + 0.25)
		glyph.icon:Hide()
		glyph.letter:Hide()
		return
	end
	local atlas = PictureFor(key)
	if atlas == "gamepad-ps-touchpad-normal" and CreateIsSelect() then
		atlas = "Gamepad_Shp_Share_64"
	end
	local known = atlas and C_Texture.GetAtlasInfo(atlas)
	glyph.icon:SetShown(known and true or false)
	glyph.letter:SetShown(not known)
	if known then
		glyph.icon:SetAtlas(atlas)
	else
		glyph.letter:SetText(LETTERS[key] or key)
	end
end

function UI.Glyph(parent, size, key)
	local glyph = CreateFrame("Frame", nil, parent)
	glyph:SetSize(size, size)
	glyph.icon = glyph:CreateTexture(nil, "ARTWORK")
	glyph.icon:SetAllPoints()
	-- A picture of its own: the game keeps the cut-out from SetTexCoord when a texture gets an atlas later.
	glyph.own = glyph:CreateTexture(nil, "ARTWORK")
	glyph.own:SetAllPoints()
	glyph.own:SetTexture(ART .. "buttons")
	glyph.own:Hide()
	glyph.theirs = glyph:CreateTexture(nil, "ARTWORK")
	glyph.theirs:SetPoint("CENTER")
	glyph.theirs:Hide()
	glyph.letter = UI.Text(glyph, size * 0.6, "accent")
	glyph.letter:SetPoint("CENTER")
	function glyph:SetKey(newKey)
		self.key = newKey
		SetGlyph(self, newKey)
	end
	glyphs[#glyphs + 1] = glyph
	if key then
		glyph:SetKey(key)
	end
	return glyph
end

-- The text "Page 1 of 3", with the stick that turns the pages in front of it. The glyph shows while there are pages.
function UI.PageText(parent, size)
	local text = UI.Text(parent, size, "text")
	local glyph = UI.Glyph(parent, PAGE_GLYPH, "STICKPAGE")
	glyph:SetPoint("RIGHT", text, "LEFT", -4, 0)
	glyph:Hide()
	function text:SetPages(at, count, more)
		local words = count > 1 and ("Page %d of %d"):format(at, count) or ""
		self:SetText(words .. (words ~= "" and more and more ~= "" and "   " or "") .. (more or ""))
		glyph:SetShown(count > 1)
	end
	return text
end

local function RefreshGlyphs()
	for _, glyph in ipairs(glyphs) do
		if glyph.key then
			glyph:SetKey(glyph.key)
		end
	end
end

local pool, current = {}, nil
local GAP, GLYPH = 18, 24

-- Without a controller. `click` on a hint is the mouse button that does it on an item; every other hint is a
-- button to click, with a key in front if there is one. Moving around needs no hint.
local MOUSE = { LEFT = { "newplayertutorial-icon-mouse-leftbutton", "Click" }, RIGHT = { "newplayertutorial-icon-mouse-rightbutton", "Right" } }
local MOVES = { LB = true, RB = true, LT = true, RT = true, UP = true, DOWN = true, LEFT = true, RIGHT = true, VIEW = true, STICK = true, STICKPAGE = true }

local function ForMouse(list)
	local shown = {}
	for _, hint in ipairs(list) do
		if not MOVES[hint[1]] or hint.shift then
			shown[#shown + 1] = hint
		end
	end
	return shown
end

-- Puts the picture or the word for the mouse in front of a hint. Returns the room it takes.
local function DrawMouse(button, hint)
	local mouse = MOUSE[hint.click]
	local known = mouse and C_Texture.GetAtlasInfo(mouse[1])
	button.mouse:SetShown(known and true or false)
	if known then
		button.mouse:SetAtlas(mouse[1])
	end
	button.word:SetText(known and "" or mouse and mouse[2] or hint.shift and "Shift" or hint[2] == "Close" and "Esc" or "")
	return known and button.mouse:GetWidth() + 6 or button.word:GetText() ~= "" and button.word:GetStringWidth() + 6 or 0
end

local function HintButton(i)
	local button = pool[i]
	if not button then
		button = CreateFrame("Button", nil, Hints.bar)
		button:SetHeight(30)
		button.glyph = UI.Glyph(button, GLYPH)
		button.glyph:SetPoint("LEFT")
		button.mouse = button:CreateTexture(nil, "ARTWORK")
		button.mouse:SetSize(GLYPH, GLYPH)
		button.mouse:SetPoint("LEFT")
		button.word = UI.Text(button, 15, "accent")
		button.word:SetPoint("LEFT")
		button.label = UI.Text(button, 15, "text")
		button:SetScript("OnClick", function(self) ns.Input:Dispatch(self.glyph.key) end)
		pool[i] = button
	end
	return button
end

-- What to try until all hints fit: the full words, the shorter ones, then smaller ones. `gap` is the least room between two.
local TRIES = {
	{ text = 15, glyph = GLYPH, gap = 7 },
	{ text = 15, glyph = GLYPH, gap = 5, short = true },
	{ text = 14, glyph = 22, gap = 5, short = true },
	{ text = 13, glyph = 20, gap = 5, short = true },
	{ text = 12, glyph = 18, gap = 5, short = true },
	{ text = 10, glyph = 16, gap = 5, short = true },
}

-- Fills one hint and gives it the width it needs.
local function Measure(button, hint, pad, try)
	if button.size ~= try.text then
		button.size = try.text
		button.label:SetFont(STANDARD_TEXT_FONT, try.text, "")
		button.word:SetFont(STANDARD_TEXT_FONT, try.text, "")
		button.glyph:SetSize(try.glyph, try.glyph)
		button.mouse:SetSize(try.glyph, try.glyph)
	end
	button.glyph:SetKey(hint[1])
	button.label:SetText(try.short and hint.short or hint[2])
	-- Two buttons that share a label stand close together: { "LB", "" }, { "RB", "Category" }
	local over = pad and button.glyph.over or 0
	local front = try.glyph + (try.short and 4 or 6) + over * 2
	button.glyph:SetPoint("LEFT", over, 0)
	if pad then
		button.mouse:Hide()
		button.word:SetText("")
	else
		front = DrawMouse(button, hint)
	end
	button.label:ClearAllPoints()
	button.label:SetPoint("LEFT", front, 0)
	button.shift = hint.shift
	button.space = hint[2] == "" and 4 or GAP
	button:SetWidth(hint[2] == "" and try.glyph + over * 2 or front + button.label:GetStringWidth())
end

-- The hints `first` to `last` side by side: their width without the gaps, the number of gaps, and the width with them.
local function RowWidth(first, last, gap)
	local width, spaces = 0, 0
	for i = first, last do
		width = width + pool[i]:GetWidth()
		if i < last then
			if pool[i].space == GAP then
				spaces = spaces + 1
			else
				width = width + pool[i].space
			end
		end
	end
	return width, spaces, width + spaces * gap
end

-- Where the first of two lines ends so that the wider one is as narrow as possible, and how wide that is. Never parts two
-- buttons that share a label.
local function Split(count, gap)
	local best, least = count, select(3, RowWidth(1, count, gap))
	for stop = 1, count - 1 do
		if pool[stop].space == GAP then
			local wider = math.max(select(3, RowWidth(1, stop, gap)), (select(3, RowWidth(stop + 1, count, gap))))
			if wider < least then
				best, least = stop, wider
			end
		end
	end
	return best, least
end

local function Draw()
	if not Hints.bar then
		return
	end
	local list = current or (Hints.default and Hints.default()) or {}
	local pad = ns.Input:UsesPad()
	if not pad then
		list = ForMouse(list)
	end
	local room = Hints.bar:GetWidth() - 8
	local count = #list
	local rows, stop, tight
	for _, try in ipairs(TRIES) do
		for i, hint in ipairs(list) do
			Measure(HintButton(i), hint, pad, try)
		end
		tight = select(3, RowWidth(1, count, try.gap))
		rows, stop = 1, count
		if Hints.bar.lines == 2 and select(3, RowWidth(1, count, 10)) > room then
			rows = 2
			stop, tight = Split(count, try.gap)
		end
		if tight <= room then
			break
		end
	end
	local start = 1
	for line = 1, rows do
		local last = line == rows and count or stop
		local width, spaces = RowWidth(start, last, 0)
		-- Many hints in the narrow window: move them closer together.
		local gap = math.max(5, math.min(GAP, (room - width) / math.max(spaces, 1)))
		local x = -(width + spaces * gap) / 2
		for i = start, last do
			local button = pool[i]
			button:ClearAllPoints()
			button:SetHeight(rows == 2 and 26 or 30)
			button:SetPoint("LEFT", Hints.bar, "CENTER", x, rows == 2 and (line == 1 and 13 or -13) or 0)
			x = x + button:GetWidth() + (button.space == GAP and gap or button.space)
		end
		start = last + 1
	end
	for i, button in ipairs(pool) do
		button:SetShown(i <= count)
	end
end

ns:On("INPUT_CHANGED", function()
	RefreshGlyphs()
	Draw()
end)

ns:On("THEME_CHANGED", function() -- after the settings have loaded and after every change in Options
	RefreshGlyphs()
	if Hints.bar and Hints.bar:IsVisible() then
		Draw() -- the pictures can have another width now
	end
end)

function Hints:Set(list)
	current = list
	Draw()
end

-- Back to the window's own hints.
function Hints:Reset()
	current = nil
	if Hints.bar:IsVisible() then
		Draw()
	end
end

-- Moves the hints to another window's bar.
function Hints:Use(bar)
	if bar ~= Hints.bar then
		Hints.bar = bar
		for _, button in ipairs(pool) do
			button:SetParent(bar)
			button:Hide()
		end
	end
end

-- The window's own hints depend on what is focused; redraw them unless a module has set its own.
function Hints:Refresh()
	if not current then
		Draw()
	end
end
