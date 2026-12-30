-- The theme in use. Everything drawn with ns.UI follows it, so a change recolours the open window at once.
local ADDON, ns = ...

local Theme = {}
ns.Theme = Theme

local themes = {}
for _, theme in ipairs(ns.Themes) do
	themes[theme.key] = theme
end
local current = ns.Themes[1]
local painters = setmetatable({}, { __mode = "k" }) -- [region] = function(region) that colours it

local function Mix(a, b, share)
	return a + (b - a) * share
end

-- The classes of WoW Forever. Any character can use the look of any of them.
local CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

-- The class whose look the class theme has now.
function Theme:Class()
	for _, class in ipairs(CLASSES) do
		if class == ns.db.classLook then
			return class
		end
	end
	return (select(2, UnitClass("player")))
end

-- What can be picked in the options, by the names the game uses.
function Theme:ClassChoices()
	local values, labels = { "own" }, { "Your class" }
	for _, class in ipairs(CLASSES) do
		values[#values + 1] = class
		labels[#labels + 1] = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class:sub(1, 1) .. class:sub(2):lower()
	end
	return values, labels
end

-- Colours we use in the class theme instead of the game's, unless the player prefers those. Paladins are gold
-- rather than pink.
local INSTEAD = { PALADIN = { r = 0.96, g = 0.70, b = 0.18 } }

-- Class colours range from near white to deep blue, so headings are lifted until they read on the dark panel.
function Theme.FromClassColor(r, g, b)
	local brightness = 0.299 * r + 0.587 * g + 0.114 * b
	local lift = brightness < 0.55 and (0.55 - brightness) / (1 - brightness) or 0
	local ar, ag, ab = Mix(r, 1, lift), Mix(g, 1, lift), Mix(b, 1, lift)
	return setmetatable({
		back = { 0.025 + r * 0.120, 0.025 + g * 0.120, 0.030 + b * 0.120, 0.97 },
		panel = { 0.010 + r * 0.045, 0.010 + g * 0.045, 0.014 + b * 0.045, 0.72 },
		border = { r * 0.8, g * 0.8, b * 0.8, 1 },
		accent = { ar, ag, ab, 1 },
		focus = { Mix(ar, 1, 0.35), Mix(ag, 1, 0.35), Mix(ab, 1, 0.35), 1 },
	}, { __index = themes.class })
end

-- The theme's own colours, plus "bg": a solid version of the window's colour, for screens that cover the tiles.
function Theme:Get(name)
	if name == "bg" then
		local c = current.back
		return c[1] * 0.75, c[2] * 0.75, c[3] * 0.75, 0.98
	end
	local c = current[name]
	if type(c) ~= "table" then
		c = current.text
	end
	return c[1], c[2], c[3], c[4]
end

-- The whole theme table, see Themes.lua.
function Theme:Current()
	return current
end

function Theme:Paint(region, painter)
	painters[region] = painter
	painter(region)
end

local function Resolve(self, key)
	if key == "mirror" then
		local mirrored = ns.Mirror:Read()
		if mirrored then
			return mirrored
		end
	elseif key == "class" then
		local class = self:Class()
		local c = class and (ns.db.classColors ~= "blizzard" and INSTEAD[class] or C_ClassColor.GetClassColor(class))
		if c then
			return Theme.FromClassColor(c.r, c.g, c.b)
		end
	end
	return themes[key] or ns.Themes[1]
end

-- Everybody starts with the first theme. The class colour setting of 0.1.0 carries over, and a theme that no
-- longer exists counts as the first one. Nothing is saved before you pick one. A chosen mirror stays, even while Controller
-- Forever is off.
function Theme:Key()
	local key = ns.db.theme or ns.db.color
	return (key == "mirror" or themes[key]) and key or ns.Themes[1].key
end

function Theme:Apply()
	current = Resolve(self, self:Key())
	for region, painter in pairs(painters) do
		painter(region)
	end
	ns:Fire("THEME_CHANGED")
end

-- For the options: what can be picked now.
function Theme:Choices()
	local values, labels = {}, {}
	for i, theme in ipairs(ns.Themes) do
		values[#values + 1] = theme.key
		labels[#labels + 1] = theme.name
		if i == 1 and (ns.Mirror:Available() or ns.db.theme == "mirror") then
			values[#values + 1] = "mirror"
			labels[#labels + 1] = ns.Mirror:Available() and "Mirror Controller Forever" or "Controller Forever is off"
		end
	end
	return values, labels
end
