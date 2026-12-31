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
	RuleBar = { refreshFaceStyle = function() end },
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

test("starts with WoW Forever, also with Controller Forever; old settings carry over", function()
	assert(ns.db.theme == nil and Theme:Current().name == "WoW Forever" and Skin.optionRow.get() == "forever")
	for saved, want in pairs({ gold = "forever", nonsense = "forever", plain = "plain", class = "class", mirror = "mirror", night = "night" }) do pick(saved); assert(Theme:Key() == want, saved) end
	ns.db.theme, AxiosMoiraiSharedDB.settings.color = nil, "class"; Theme:Apply(); assert(Theme:Key() == "class"); AxiosMoiraiSharedDB.settings.color = nil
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
-- Its box borders and button pictures. `missing` is a button it has no picture for.
local boxes, missing, brand = {}, nil, "PS_"
local function lend()
	ControllerForever.Menu = { look = { cardFrame = function(card)
		local f = { card = card, back = card:CreateTexture(nil, "BACKGROUND") }; boxes[#boxes + 1] = f
		function f.paint(lit, here) f.lit, f.here = lit, here end
		function f.show(on) f.on = on; f.back:SetShown(on) end
		return f
	end } }
	ControllerForever.RuleBar.glyphFile = function(which)
		if missing == "all" or which == missing then return nil end
		return "CF\\" .. brand .. which, (which == "LB" or which == "RB") and 2 or 1
	end
end
local KEYS = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "MENU", "VIEW", "UP", "DOWN", "LEFT", "RIGHT" }
local function look(g)
	local t = {}
	for _, p in ipairs({ "icon", "own", "theirs", "letter" }) do local r = g[p]
		if r:IsShown() then t[#t + 1] = table.concat({ p, tostring(r.tex or r.text), table.concat(r.coord or { 0, 1, 0, 1 }, ","), r.w, r.h, g.over }, " ") end
	end
	assert(#t == 1, "pictures shown at once: " .. #t); return t[1]
end
local function drawn(panel) return panel.ornament and panel.ornament.top:IsShown() or false end
local function outlined(panel) for _, p in ipairs(panel.edges) do if p:IsShown() then assert(not drawn(panel)); return true end end return drawn(panel) end
test("its border on the boxes while mirroring, ours in every other theme", function()
	lend(); pick("mirror"); local box = ns.UI.Card(ns.window, "bg", "accent"); local f = boxes[#boxes]
	assert(f.card == box and f.lit and f.here and f.back:IsShown() and not outlined(box) and box.fill:IsShown())
	assert(#boxes >= 2, "the item panel has it too"); local count = #boxes
	for _, theme in ipairs(ns.Themes) do
		pick(theme.key); for _, b in ipairs(boxes) do assert(outlined(b.card) and not b.back:IsShown(), theme.key) end
		pick("mirror"); for _, b in ipairs(boxes) do assert(not outlined(b.card) and b.back:IsShown(), theme.key) end
	end
	assert(#boxes == count, "made once for each box")
	assert(outlined(ns.UI.Panel(ns.window)), "rows and tiles keep ours")
end)
test("only its border, with a theme of ours", function()
	local box = ns.UI.Card(ns.window, "bg", "border"); local f = boxes[#boxes]; if not f or f.card ~= box then pick("mirror"); f = boxes[#boxes] end
	local bar = ControllerForever.Menu; local row = ns.Borders.optionRow; row:fill(); assert(row.labels[17] == "Controller Forever")
	for _, key in ipairs({ "night", "class", "plain" }) do
		ns.db.border = "controller"; pick(key); assert(f.on and not f.back:IsShown() and not outlined(box), key)
		ns.db.border = "theme"; pick(key); assert(not f.on and outlined(box), key)
	end
	ns.db.border = "druid"; pick("mirror"); assert(not f.on and drawn(box)); ns.db.border = "theme"; pick("mirror"); assert(f.on and f.back:IsShown() and not outlined(box))
	ns.db.border = "controller"; ControllerForever.Menu = nil; pick("night"); assert(not f.on and drawn(box)); ControllerForever.Menu = bar; ns.db.border = "theme"
end)
test("its button pictures while mirroring; a set picked by hand wins, and one missing picture means none", function()
	local info, set = C_Texture.GetAtlasInfo, InputIconTextureSetUtility
	C_Texture.GetAtlasInfo = function() return {} end; InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(k) return "auto-" .. k end }
	ns.db.bumpers = "categories"; local g = ns.UI.Glyph(ns.window, 24, "A"); ns.db.buttons = "auto"; pick("mirror")
	assert(look(g) == "theirs CF\\PS_A 0,1,0,1 24 24 0", look(g))
	g:SetKey("LB"); assert(look(g) == "theirs CF\\PS_LB 0,1,0,1 36 18 6", look(g)); g:SetKey("LT"); assert(g.over == 0)
	ns.db.bumpers = "tabs"; g:SetKey("LT"); assert(look(g):find("PS_LB")); ns.db.bumpers = "categories"
	g:SetKey("VIEW"); assert(look(g):find("PS_SELECT")); g:SetKey("LS"); assert(look(g):find("PS_LSTICK")); g:SetKey("MENU"); assert(look(g):find("PS_START"))
	for _, gone in ipairs({ "RSTICK", "all" }) do missing = gone; for _, k in ipairs(KEYS) do g:SetKey(k); assert(look(g):find("^icon atlas:auto"), look(g)) end end
	missing = nil; g:SetKey("A")
	brand = "Xbox_"; assert(look(g):find("PS_A")); ControllerForever.RuleBar.refreshFaceStyle(); M.Tick(.02); assert(look(g):find("Xbox_A"), "follows a change made there"); brand = "PS_"
	-- Every order of themes and icon sets: a button looks as it does on a hint that never showed anything else.
	local states = {}
	for _, theme in ipairs({ "mirror", "plain" }) do for _, icons in ipairs({ "auto", "xbox", "playstation", "generic" }) do states[#states + 1] = { theme, icons } end end
	local function go(s) ns.db.buttons = s[2]; pick(s[1]) end
	for _, k in ipairs({ "A", "LB", "VIEW", "UP" }) do for _, from in ipairs(states) do for _, to in ipairs(states) do
		go(from); g:SetKey(k); go(to); local fresh = ns.UI.Glyph(ns.window, 24, k)
		assert(look(g) == look(fresh), look(g) .. " / " .. look(fresh)); assert((look(g):find("^theirs") ~= nil) == (to[1] == "mirror" and to[2] == "auto"), look(g)); fresh.key = nil; fresh:Hide()
	end end end
	ns.db.buttons = "auto"; g.key = nil; g:Hide(); C_Texture.GetAtlasInfo, InputIconTextureSetUtility = info, set
end)
test("hints and tabs keep clear of its wide bumpers, bumpers and triggers either way", function()
	for _, bumpers in ipairs({ "tabs", "categories" }) do
		ns.db.bumpers, ns.db.buttons = bumpers, "auto"; pick("mirror"); M.Talk(); M.Press("RIGHT")
		local bar, last = ns.Hints.bar, nil; local left, right = bar:GetLeft(), bar:GetRight(); local list = {}
		for _, r in ipairs(M.regions) do if r.parent == bar and r.glyph and r:IsVisible() then list[#list + 1] = r end end
		table.sort(list, function(a, b) return a:GetLeft() < b:GetLeft() end); assert(#list > 3)
		for _, b in ipairs(list) do
			assert(b:GetLeft() >= (last or left) - .01, bumpers .. " " .. b.glyph.key); last = b:GetRight(); assert(last <= right + .01, "past the end: " .. b.glyph.key)
			assert(b.glyph.theirs:GetLeft() >= b:GetLeft() - .01); if b.label:GetText() ~= "" then assert(b.glyph.theirs:GetRight() <= b.label:GetLeft()) end
		end
	end
	ns.db.bumpers = "tabs"
end)
test("its border or its pictures fail: ours come back, the rest of the mirror stays", function()
	local box = ns.UI.Card(ns.window); pick("mirror"); assert(not outlined(box))
	ControllerForever.Menu.look.cardFrame = function() error("changed") end; ControllerForever.RuleBar.glyphFile = function() error("changed") end
	local other = ns.UI.Card(ns.window); assert(outlined(other)); pick("mirror"); assert(outlined(box) and outlined(other) and Theme:Current().mirror)
	local g = ns.UI.Glyph(ns.window, 24, "A"); assert(not g.theirs:IsShown()); look(g)
	ControllerForever.Menu, ControllerForever.RuleBar = nil, nil; pick("mirror"); assert(outlined(box)); look(g); g.key = nil; g:Hide()
end)
test("the class theme shows the talent page's picture: cut to fit, dimmed, only there, and optional", function()
	local info = C_Texture.GetAtlasInfo; local asked
	C_Texture.GetAtlasInfo = function(name) if name:find("^talent%-background") then asked = name; return { file = 4242, width = 900, height = 500, leftTexCoord = .1, rightTexCoord = .9, topTexCoord = .2, bottomTexCoord = .8 } end return info(name) end
	local function art() local n, found = 0, nil; for _, r in ipairs(M.regions) do if r.parent == ns.window and r.tex == 4242 and r.shown then n, found = n + 1, r end end assert(n <= 1); return found end
	ns.db.classArt = "soft"; pick("class"); local a = art(); assert(a and asked == "talent-background-druid" and a.mask)
	for _, w in ipairs({ 1032, 756, 1400 }) do
		ns.window:SetWidth(w); a.mask.parent:Run("OnSizeChanged"); local _, _, pw, ph = a:Rect(); local c = a.coord
		assert(math.abs((pw / ph) / (((c[2] - c[1]) / .8) / ((c[4] - c[3]) / .6)) - 1212 / 595) < .001, "stretched at " .. w)
		assert(c[1] >= .0999 and c[2] <= .9001 and c[3] >= .1999 and c[4] <= .8001); near(c[1] + c[2], 1); near(c[3] + c[4], 1)
	end
	ns.window:Place(); near(a.vertex[1], .35); assert(Skin.artRow.when()); ns.db.classArt = "strong"; pick("class"); near(a.vertex[1], .55)
	ns.db.classArt = "off"; pick("class"); assert(not art()); ns.db.classArt = "soft"
	for _, theme in ipairs(ns.Themes) do pick(theme.key); assert((art() ~= nil) == (theme.key == "class"), theme.key); assert(Skin.artRow.when() == (theme.key == "class")) end
	pick("mirror"); assert(not art()); C_Texture.GetAtlasInfo = info; pick("class"); assert(not art() and not Skin.artRow.when(), "a client without the picture")
end)
test("each theme and class has its own border on the boxes; Plain Dark a thin line, the mirror theirs", function()
	local box = ns.UI.Card(ns.window, "bg", "border"); box:SetPoint("TOPLEFT", 200, -100); box:SetSize(264, 400); local seen = {}
	local function edge() return box.ornament.top.tex:match("edge_(%w+)$") end
	for _, theme in ipairs(ns.Themes) do
		pick(theme.key); assert(drawn(box) == (theme.key ~= "plain"), theme.key); assert(box.edges[1]:IsShown() == (theme.key == "plain"))
		if drawn(box) and theme.key ~= "class" then assert(edge() == theme.key) end
	end
	for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
		M.class = class; pick("class"); assert(drawn(box) and edge() == class:lower()); local cell = table.concat(box.ornament.corners[1].coord, ","); assert(not seen[cell]); seen[cell] = true
		for _, name in ipairs({ "edge_" .. class:lower(), "borders" }) do assert(io.open("Forvender/Art/" .. name .. ".tga", "rb"), name):close() end
		for i, p in ipairs(box.ornament.pieces) do local v = p.vertex; assert(math.max(v[1], v[2], v[3]) < .93, "too bright") end
	end
	local across = box.ornament.top.coord[5]; assert(across == 8, "repeats " .. across); assert(box.ornament.left.coord[3] == 12)
	box:SetSize(520, 400); box:Run("OnSizeChanged"); assert(box.ornament.top.coord[5] == 16)
	M.class = "DEATHKNIGHT"; pick("class"); assert(not drawn(box) and box.edges[1]:IsShown(), "a class without one"); M.class = nil
	box:Hide(); pick("plain")
end)
test("a border picked apart from the theme: with every theme, in its color; Controller Forever's while it is there", function()
	local box = ns.UI.Card(ns.window, "bg", "border"); box:SetPoint("TOPLEFT", 200, -100); box:SetSize(264, 400)
	local row = ns.Borders.optionRow; row:fill(); assert(#row.values == 16 and #row.labels == 16 and row.values[1] == "theme")
	local function edge() return drawn(box) and box.ornament.top.tex:match("edge_(%w+)$") end
	for _, theme in ipairs({ "mirror", "plain", "class", "night" }) do
		for i = 3, 16 do ns.db.border = row.values[i]; pick(theme); assert(edge() == row.values[i], theme .. " " .. tostring(edge())) end
		local r, g = Theme:Get("border"); local v = box.ornament.top.vertex; near(v[1] * g, v[2] * r)
		ns.db.border = "line"; pick(theme); assert(not drawn(box) and box.edges[1]:IsShown())
	end
	local cf; ControllerForever.Menu = { look = { cardFrame = function(card) cf = { back = card:CreateTexture() }; function cf.paint() end; function cf.show(on) cf.on = on; cf.back:SetShown(on) end return cf end } }
	-- Its border gave an error in an earlier test, so it stays off.
	ns.db.border = "controller"; pick("night"); assert(edge() == "night", "falls back to the theme's"); row:fill(); assert(row.labels[17] == "Controller Forever is off")
	ControllerForever.Menu = nil; ns.db.border = "theme"; pick("plain"); box:Hide()
end)
test("paladins are gold in the class theme, not pink; other classes keep the game's colour", function()
	M.class = "PALADIN"; pick("class"); local r, g, b = Theme:Get("accent"); assert(r > g and g > b + .4, "not gold")
	local fr, fg, fb = Theme:Get("focus"); local er, eg, eb = Theme:Get("border"); assert(fr + fg + fb > er + eg + eb + .5, "the focus outline does not stand out")
	ns.db.classColors = "blizzard"; pick("class"); r, g, b = Theme:Get("accent"); assert(b > g, "not the game's pink"); ns.db.classColors = "forvender"
	M.class = "MAGE"; pick("class"); near(Theme:Get("accent"), .25); M.class = nil; pick("plain")
end)
test("any character can have any class's look: colour, border and picture; the rows only show with the class theme", function()
	local info = C_Texture.GetAtlasInfo; local asked
	C_Texture.GetAtlasInfo = function(name) if name:find("^talent%-background") then asked = name; return { file = 4242, width = 9, height = 5, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 } end return info(name) end
	M.class = "WARRIOR"; local values, labels = Theme:ClassChoices(); assert(#values == 10 and values[1] == "own" and labels[2] == "Druid")
	for _, class in ipairs(values) do
		ns.db.classLook = class; pick("class"); local want = (class == "own" and "WARRIOR" or class):lower()
		assert(Theme:Class():lower() == want and ns.Borders:Name() == want and asked == "talent-background-" .. want, class)
	end
	ns.db.classLook = "MAGE"; pick("class"); near(Theme:Get("accent"), .25); M.class = "DRUID"; pick("class"); near(Theme:Get("accent"), .25)
	ns.db.classLook = "gone"; pick("class"); assert(Theme:Class() == "DRUID"); ns.db.classLook = "own"
	for _, theme in ipairs(ns.Themes) do pick(theme.key); assert(Skin.classRow.when() == (theme.key == "class") and Skin.colorRow.when() == (theme.key == "class")) end
	C_Texture.GetAtlasInfo = info; M.class = nil; pick("plain")
end)
test("Controller Forever breaks: says so once, uses the first theme", function()
	ControllerForever.WindowStyle.rgb = function() error("changed") end
	pick("mirror"); pick("mirror"); assert(Theme:Current() == ns.Themes[1]); assert(not ns.Mirror:Available())
	local said = 0; for _, line in ipairs(M.chat) do if line:find("could not read") then said = said + 1 end end; assert(said == 1)
	assert(Skin.optionRow.labels[2] == "Controller Forever is off")
end)
print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
