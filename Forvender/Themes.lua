-- The themes. To add one, add an entry: everything else picks it up.
--   back     the window's colour, before its texture    pattern  Art\back_<pattern>, or nil for plain
--   panel    rows, boxes and tiles (with alpha)         frame    Art\frame_<frame>, or "game" for WoW Forever's own
--   border, accent (headings), focus                    shade    how much darker the window gets toward the bottom
--   ornament border of the larger boxes, see Borders.lua; "class" for the character's class, nil for a thin line
--   corner   "round", "cut" or "square", for the boxes inside the window
-- Everybody starts with the first one. Anything left out comes from Plain Dark.
local ADDON, ns = ...

ns.Themes = {
	{
		key = "forever", name = "WoW Forever", ornament = "forever", pattern = "paper", frame = "game", shade = 0.45,
		back = { 0.120, 0.090, 0.065, 0.98 }, panel = { 0.045, 0.032, 0.022, 0.78 },
		border = { 0.560, 0.410, 0.220, 1 }, accent = { 1.000, 0.820, 0.000, 1 }, focus = { 1.000, 0.860, 0.420, 1 },
		text = { 1.000, 0.970, 0.900, 1 }, dim = { 0.680, 0.610, 0.520, 1 },
	},
	{
		key = "plain", name = "Plain Dark", pattern = false, frame = "line", corner = "round", shade = 0,
		back = { 0.055, 0.057, 0.065, 0.97 }, panel = { 0.105, 0.108, 0.120, 0.90 },
		border = { 0.380, 0.390, 0.420, 1 }, accent = { 1.000, 0.820, 0.250, 1 }, focus = { 1.000, 0.880, 0.450, 1 },
		text = { 0.960, 0.960, 0.960, 1 }, dim = { 0.620, 0.630, 0.660, 1 },
		good = { 0.350, 0.900, 0.400, 1 }, bad = { 1.000, 0.350, 0.300, 1 },
	},
	{ key = "class", name = "Class", ornament = "class", pattern = "cloth", shade = 0.35 }, -- colours are filled in from the character's class
	{
		key = "night", name = "Night Market", ornament = "night", pattern = "stars", frame = "corners", shade = 0.40,
		back = { 0.130, 0.075, 0.215, 0.97 }, panel = { 0.045, 0.022, 0.085, 0.70 },
		border = { 0.560, 0.400, 0.800, 1 }, accent = { 1.000, 0.700, 0.330, 1 }, focus = { 1.000, 0.780, 0.450, 1 },
		text = { 0.970, 0.945, 1.000, 1 }, dim = { 0.670, 0.610, 0.760, 1 },
	},
	{
		key = "goblin", name = "Goblin Workshop", ornament = "goblin", pattern = "hammered", frame = "brass", shade = 0.45,
		back = { 0.120, 0.145, 0.085, 0.98 }, panel = { 0.040, 0.050, 0.026, 0.76 },
		border = { 0.800, 0.590, 0.260, 1 }, accent = { 0.780, 0.930, 0.300, 1 }, focus = { 0.860, 1.000, 0.400, 1 },
		text = { 0.970, 0.970, 0.900, 1 }, dim = { 0.650, 0.670, 0.540, 1 },
	},
	{
		key = "map", name = "Cartographer", ornament = "map", pattern = "map", frame = "corners", shade = 0.35,
		back = { 0.200, 0.150, 0.100, 0.98 }, panel = { 0.070, 0.048, 0.030, 0.74 },
		border = { 0.740, 0.590, 0.390, 1 }, accent = { 0.970, 0.820, 0.560, 1 }, focus = { 1.000, 0.880, 0.600, 1 },
		text = { 0.980, 0.950, 0.890, 1 }, dim = { 0.720, 0.650, 0.560, 1 },
	},
	{
		key = "tide", name = "Booty Bay", ornament = "tide", pattern = "map", frame = "line", shade = 0.45,
		back = { 0.040, 0.170, 0.180, 0.97 }, panel = { 0.012, 0.062, 0.070, 0.74 },
		border = { 0.300, 0.680, 0.660, 1 }, accent = { 1.000, 0.620, 0.450, 1 }, focus = { 1.000, 0.720, 0.540, 1 },
		text = { 0.940, 0.980, 0.970, 1 }, dim = { 0.540, 0.700, 0.700, 1 },
	},
}

for _, theme in ipairs(ns.Themes) do
	if theme.key == "plain" then
		ns.BaseTheme = theme
	end
end
for _, theme in ipairs(ns.Themes) do
	if theme ~= ns.BaseTheme then
		setmetatable(theme, { __index = ns.BaseTheme })
	end
end

-- How light each background texture is on average, so that a theme's `back` is the colour you see.
-- Printed by tools/make_art.py.
ns.PatternMean = { cloth = 0.72, hammered = 0.72, paper = 0.72, map = 0.68, stars = 0.62 }
