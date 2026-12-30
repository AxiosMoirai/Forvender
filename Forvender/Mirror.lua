-- "Mirror Controller Forever": the look set in that addon, read while it runs. Its Window Skins part draws our
-- window with its own code and pictures; nothing of it is copied here. Without that part there is no mirror.
-- Checked against Controller Forever 4.2.11. If a later version changes, the mirror gives up quietly and the
-- window uses our first theme.
local ADDON, ns = ...

local Mirror = {}
ns.Mirror = Mirror

local WINDOW = "vendor" -- its name for the vendor window; follows All Windows unless that one has its own style
local drawn, rims = {}, {} -- per window of ours: its record, and the frame that carries its border
local broken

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
	local base = ns.Themes[1]
	local edge, back = style.rgb(WINDOW, "EdgeColor"), style.rgb(WINDOW, "BackColor")
	local box = style.lookOf(WINDOW).box
	local boxes = style.get(WINDOW, "Boxes")
	local dark = boxes == "dark" or boxes == "both"
	local light = style.get(WINDOW, "Bright") / 100 * 0.5 -- its textures come out at about half the colour
	local accent = Accent()
	return setmetatable({
		key = "mirror", mirror = true, corner = style.get(WINDOW, "Corners"),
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
	if type(style.repaint) == "function" then
		hooksecurefunc(style, "repaint", Changed)
	end
	local colors = ControllerForever.WinLook
	if type(colors) == "table" and type(colors.apply) == "function" then
		hooksecurefunc(colors, "apply", Changed)
	end
end)
