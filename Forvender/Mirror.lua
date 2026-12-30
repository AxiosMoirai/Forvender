-- "Mirror Controller Forever": the look set in that addon, read while it runs. Its Window Skins part draws our
-- window with its own code and pictures; nothing of it is copied here. Without that part there is no mirror.
-- Checked against Controller Forever 4.2.11. If a later version changes, the mirror gives up quietly and the
-- window uses our first theme.
local ADDON, ns = ...

local Mirror = {}
ns.Mirror = Mirror

local WINDOW = "vendor" -- its name for the vendor window; follows All Windows unless that one has its own style
local drawn, rims = {}, {} -- per window of ours: its record, and the frame that carries its border
local cards = {} -- per box of ours: what its border is made of
local broken
local failed = {} -- its borders or its button pictures, once they gave an error: then ours are used

local function Style()
	local cf = ControllerForever
	local style = type(cf) == "table" and cf.WindowStyle
	return not broken and type(style) == "table" and type(style.make) == "function" and type(style.paint) == "function"
		and type(style.get) == "function" and type(style.rgb) == "function" and style or nil
end

function Mirror:Available()
	return Style() ~= nil
end

-- Its gold for headings, or the colour picked there (CF Window Color, or a look another addon brought).
local function Accent()
	local ok, r, g, b = pcall(function()
		local addonLook = ControllerForever.AddonLook and ControllerForever.AddonLook.on()
		if addonLook then
			return unpack(addonLook.accent)
		end
		local spec = ControllerForever.WinLook.spec()
		if spec.tone == "grey" then
			return 0.86, 0.86, 0.88
		elseif spec.rgb then
			return unpack(spec.rgb)
		end
	end)
	if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
		return { r, g, b, 1 }
	end
	return { 1, 0.80, 0.33, 1 }
end

local function Read(style)
	local base = ns.BaseTheme
	local edge, back = style.rgb(WINDOW, "EdgeColor"), style.rgb(WINDOW, "BackColor")
	local box = style.lookOf(WINDOW).box
	local boxes = style.get(WINDOW, "Boxes")
	local dark = boxes == "dark" or boxes == "both"
	local light = style.get(WINDOW, "Bright") / 100 * 0.5 -- its textures come out at about half the colour
	local accent = Accent()
	return setmetatable({
		key = "mirror", mirror = true, ornament = false, corner = style.get(WINDOW, "Corners"),
		back = { math.min(1, back[1] * light), math.min(1, back[2] * light), math.min(1, back[3] * light), 1 },
		panel = { box[1], box[2], box[3], dark and style.get(WINDOW, "BoxOpacity") / 100 or 0.25 },
		border = { edge[1] * 0.85, edge[2] * 0.85, edge[3] * 0.85, 1 },
		accent = accent,
		focus = { accent[1] + (1 - accent[1]) * 0.2, accent[2] + (1 - accent[2]) * 0.2, accent[3] + (1 - accent[3]) * 0.2, 1 },
	}, { __index = base })
end

local function GiveUp(problem)
	broken = true
	ns:Print("could not read Controller Forever's look, so it uses its own theme until you /reload.")
	geterrorhandler()(problem)
end

-- Its look as one of our themes, or nil.
function Mirror:Read()
	local style = Style()
	if not style then
		return nil
	end
	local ok, theme = pcall(Read, style)
	if ok then
		return theme
	end
	GiveUp(theme)
end

local function Deeper(frame, parent)
	if frame then
		local level = frame:GetFrameLevel()
		frame:SetParent(parent)
		frame:SetFrameLevel(level)
	end
end

-- Draws the window in its look. Returns how far the border reaches outside the window, or nil if it can't.
function Mirror:Draw(window)
	local style = Style()
	if not style then
		return nil
	end
	local ok, reach = pcall(function()
		if not drawn[window] then
			rims[window] = rims[window] or CreateFrame("Frame", nil, window)
			rims[window]:SetAllPoints()
			drawn[window] = style.make(window, rims[window])
			-- Its two frames with a scale of their own go one deeper, for the reason given in Skin.lua.
			Deeper(drawn[window].edge, CreateFrame("Frame", nil, rims[window]))
			Deeper(drawn[window].cutOn, CreateFrame("Frame", nil, CreateFrame("Frame", nil, window)))
		end
		local record = drawn[window]
		style.paint(record, WINDOW, false, true) -- true: a window with its own title and close button
		record.base:Show()
		rims[window]:Show()
		return record.out
	end)
	if ok then
		return reach
	end
	self:Hide(window)
	GiveUp(reach)
end

function Mirror:Hide(window)
	if rims[window] then
		rims[window]:Hide()
	end
	for _, piece in ipairs(drawn[window] and { "base", "shade", "bar", "rule" } or {}) do
		drawn[window][piece]:Hide()
	end
end

-- Runs one of its functions. After an error that part of the mirror stays off; the rest goes on.
local function Try(part, call, ...)
	if failed[part] then
		return nil
	end
	local ok, result = pcall(call, ...)
	if ok then
		return result
	end
	failed[part] = true
	geterrorhandler()(result)
end

local function DrawCard(panel, lit)
	if not cards[panel] then
		cards[panel] = ControllerForever.Menu.look.cardFrame(panel)
	end
	cards[panel].paint(lit, true)
	cards[panel].show(true)
	if not ns.Theme:Current().mirror and cards[panel].back then
		cards[panel].back:Hide() -- only its border was picked: the box keeps our theme's background
	end
	return true
end

-- Whether its border can be had: that takes its Window Skins part, like the mirror.
function Mirror:HasBorder()
	local menu = self:Available() and ControllerForever.Menu
	local look = type(menu) == "table" and menu.look
	return type(look) == "table" and type(look.cardFrame) == "function" and not failed.borders
end

-- Its border for the boxes in its own windows: a thin gold line with an ornament in each corner, or what its Window
-- Look has instead. It repaints them itself. Returns false if it can't; then the box keeps our outline.
function Mirror:Card(panel, lit)
	if not self:HasBorder() then
		return false
	end
	local drew = Try("borders", DrawCard, panel, lit)
	if not drew then
		self:HideCard(panel)
	end
	return drew or false
end

function Mirror:HideCard(panel)
	if cards[panel] then
		pcall(cards[panel].show, false)
	end
end

-- Our names for the buttons, and its names.
local BUTTONS = {
	A = "A", B = "B", X = "X", Y = "Y", LB = "LB", RB = "RB", LT = "LT", RT = "RT", LS = "LSTICK", RS = "RSTICK",
	MENU = "START", VIEW = "SELECT", UP = "UP", DOWN = "DOWN", LEFT = "LEFT", RIGHT = "RIGHT",
}

local function FindGlyph(key)
	local file, wide
	for ours, theirs in pairs(BUTTONS) do
		local picture, width = ControllerForever.RuleBar.glyphFile(theirs)
		if type(picture) ~= "string" then
			return nil -- one without a picture, or all of them (its "Game's Own"): don't mix two styles
		elseif ours == key then
			file, wide = picture, width
		end
	end
	return { file = file, wide = tonumber(wide) or 1 }
end

-- Its picture for a button: file and wide, how many times as wide as it is tall. nil when it doesn't have them all.
-- It picks the style, the brand, and Create or the touchpad for Select.
function Mirror:Glyph(key)
	local bar = ControllerForever and ControllerForever.RuleBar
	return BUTTONS[key] and type(bar) == "table" and type(bar.glyphFile) == "function" and Try("buttons", FindGlyph, key) or nil
end

-- Follow changes made in its menu. One change can call these several times, so draw once, a moment later.
local waiting
local function Changed()
	if waiting or ns.db.theme ~= "mirror" then
		return
	end
	waiting = true
	C_Timer.After(0, function()
		waiting = false
		if ns.db.theme == "mirror" then
			ns.Theme:Apply()
		end
	end)
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	local style = Style()
	if not style then
		return
	end
	local bar = ControllerForever.RuleBar
	if type(bar) == "table" and type(bar.refreshFaceStyle) == "function" then
		hooksecurefunc(bar, "refreshFaceStyle", Changed) -- another style or another controller
	end
	if type(style.repaint) == "function" then
		hooksecurefunc(style, "repaint", Changed)
	end
	local colors = ControllerForever.WinLook
	if type(colors) == "table" and type(colors.apply) == "function" then
		hooksecurefunc(colors, "apply", Changed)
	end
end)
