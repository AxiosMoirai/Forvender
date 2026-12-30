-- Checks the themes and the mirror outside the game: lua5.1 tests/themes.lua
-- The Controller Forever here is a stand-in with made-up values. Run once more with "nobronze" as the argument
-- for a client that lacks WoW Forever's own bronze frame.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
local bronze = arg[1] ~= "nobronze"
if bronze then C_Texture.GetAtlasInfo = function(name) return name:find("^heavybronze") and { width = 120, height = 96 } or nil end end
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = xpcall(fn, debug.traceback)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. tostring(err)) end
end
local function near(a, b) assert(math.abs(a - b) < 0.002, ("expected %s, got %s"):format(b, a)) end

local set = { BackColor = { .2, .4, .6 }, EdgeColor = { 1, .5, 0 }, Corners = "cut", Boxes = "both", BoxOpacity = 60, Bright = 100 }
local paints = 0
ControllerForever = {
	WinLook = { spec = function() return { tone = "color", rgb = { 0, 1, 0 } } end, apply = function() end },
	WindowStyle = {
		make = function(back, rim) local h = { back = back, rim = rim }; for _, k in ipairs({ "base", "shade", "bar", "rule" }) do h[k] = back:CreateTexture() end return h end,
		paint = function(h) paints = paints + 1; h.out = 11 end, get = function(_, k) return set[k] end, rgb = function(_, k) return set[k] end,
		lookOf = function() return { box = { .1, .2, .3 } } end, repaint = function() end,
	},
}
ForvenderDB = { color = "gold" }
local ns = M.Load("Forvender")
local Theme, Skin = ns.Theme, ns.Skin
local function pick(key) ns.db.theme = key; Theme:Apply() end

test("starts plain, also with Controller Forever; old settings carry over", function()
	assert(ns.db.theme == "plain" and Theme:Current().name == "Plain Dark")
	for saved, want in pairs({ gold = "plain", nonsense = "plain", class = "class", mirror = "mirror", night = "night" }) do pick(saved); assert(ns.db.theme == want, saved) end
	ns.db.theme, ns.db.color = nil, "class"; Theme:Apply(); assert(ns.db.theme == "class"); ns.db.color = nil
end)
test("the mirror draws the window and gives its colours", function()
	pick("mirror"); M.Talk(); assert(ns.window:IsShown()); assert(paints > 0); assert(Skin:Reach() == 11)
	near(Theme:Get("border"), .85); near(select(2, Theme:Get("accent")), 1); near(select(4, Theme:Get("panel")), .6); assert(Theme:Current().corner == "cut")
	assert(Skin.optionRow.values[2] == "mirror" and Skin.optionRow.labels[2] == "Mirror Controller Forever")
end)
test("a change made there shows at once, drawn once", function()
	set.EdgeColor = { 0, 0, 1 }; local before = paints
	ControllerForever.WindowStyle.repaint(); ControllerForever.WinLook.apply(); M.Tick(.02)
	near(select(3, Theme:Get("border")), .85); assert(paints == before + 1, "painted " .. paints - before)
end)
test("every theme applies, reads well and leaves no trace of the mirror", function()
	for _, theme in ipairs(ns.Themes) do
		pick(theme.key)
		local shown = 0
		for _, r in ipairs(M.regions) do if r.parent == ns.window and r.kind == "Texture" and r.shown and type(r.tex) == "string" and r.tex:find("back_") then shown = shown + 1 end end
		assert(shown == (theme.pattern and not (bronze and theme.key == "forever") and 1 or 0), theme.key .. " backgrounds shown: " .. shown)
		local function light(name) local r, g, b = Theme:Get(name); return .2126 * r ^ 2.2 + .7152 * g ^ 2.2 + .0722 * b ^ 2.2 end
		for _, on in ipairs({ "back", "panel" }) do for _, words in ipairs({ "text", "dim", "accent" }) do
			local ratio = (light(words) + .05) / (light(on) + .05)
			assert(ratio >= 4.5, ("%s: %s on %s is %.1f"):format(theme.key, words, on, ratio))
		end end
	end
	set.EdgeColor = { 1, 1, 1 }; local before = paints
	ControllerForever.WindowStyle.repaint(); M.Tick(.02); assert(paints == before, "mirror drew while another theme was picked")
end)
test("the game's bronze frame, or our brass one where the client lacks it", function()
	pick("forever"); assert(Skin:Reach() == (bronze and 10 or 5)); pick("plain"); assert(Skin:Reach() == 3)
	for _, r in ipairs(M.regions) do if type(r.tex) == "string" and r.tex:find("heavybronze") then assert(not r:IsVisible(), "bronze stays behind") end end
end)
test("Controller Forever breaks: says so once, uses the first theme", function()
	ControllerForever.WindowStyle.rgb = function() error("changed") end
	pick("mirror"); pick("mirror"); assert(Theme:Current() == ns.Themes[1]); assert(not ns.Mirror:Available())
	local said = 0; for _, line in ipairs(M.chat) do if line:find("could not read") then said = said + 1 end end; assert(said == 1)
	assert(Skin.optionRow.labels[2] == "Controller Forever is off")
end)
print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
