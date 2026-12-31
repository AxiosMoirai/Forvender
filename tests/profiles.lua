-- lua5.1 tests/profiles.lua   (from the project folder): settings of one character, copying them, and covered outlines.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
-- A saved file from before there were profiles, and a later one with other characters in it.
ForvenderDB = { theme = "night", sort = "name", scale = 1.1, junkMarks = { [7] = false }, enabled = true, minimapAngle = 90 }
local ns = M.Load("Forvender")
local win = ns.window
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local function text(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(t, 1, true) then return f end end end
local function login(who) if win:IsShown() then win:Hide() end; M.Wait(2); M.player = who; ns:LoadSettings(); ns.Theme:Apply() end
local function open(tab) if win:IsShown() then win:Hide() end; M.Wait(6); M.Talk(); if tab then win:SetTab(tab) end end
local function profile() ns.Options:Open("profile"); M.Tick(.02) end
local function hint(k) for _, r in ipairs(M.regions) do if r.glyph and r.label and r:IsVisible() and r.glyph.key == k then return r.label.text end end end

test("an update changes nothing: everyone shares the old settings", function()
	eq(ns.Profile:IsOwn(), false); eq(ns.db.theme, "night"); eq(ns.db.sort, "name"); eq(ns.db.scale, 1.1); eq(ns.db.junkMarks[7], false); eq(ForvenderDB.theme, "night")
	login("Alt"); eq(ns.db.sort, "name"); ns.db.sort = "price"; login("Tester"); eq(ns.db.sort, "price"); ns.db.sort = "name"
end)
test("its own settings start as they are; changes stay on that character", function()
	open(); profile(); assert(text("This character uses")); assert(text("Shared settings")); eq(text("Copy settings from"), nil, "nobody to copy from")
	M.Press("RIGHT"); eq(ns.Profile:IsOwn(), true); eq(win:IsShown(), true); assert(text("Its own settings")); assert(text("Copy settings from")); eq(ns.db.theme, "night"); eq(ns.db.sort, "name"); eq(ns.db.scale, 1.1)
	M.Press("RB"); M.Press("DOWN"); M.Press("RIGHT"); assert(ns.db.theme ~= "night"); ns.db.sort = "level"; ns.db.view = "list"; ns.db.tilePrices = false; ns.db.theme = "tide"
	eq(ForvenderDB.theme, "night"); eq(ForvenderDB.sort, "name"); login("Alt"); eq(ns.db.theme, "night"); eq(ns.db.sort, "name"); eq(ns.db.tilePrices, true); login("Tester"); eq(ns.db.theme, "tide"); eq(ns.db.sort, "level"); eq(ns.db.tilePrices, false); eq(ns.Theme:Current().key, "tide")
end)
test("every setting in Options is per character", function()
	for key in pairs(ns.defaults) do if key ~= "junkMarks" and key ~= "seenDoing" then local was, shared = ns.db[key], ForvenderDB[key]; ns.db[key] = "x"; eq(ForvenderDB[key], shared, key); ns.db[key] = was end end
end)
test("junk marks and what other addons do are shared", function()
	ns.db.junkMarks[4] = false; ns.db.seenDoing.repair = "X"; eq(ForvenderDB.junkMarks[4], false); login("Alt"); eq(ns.db.junkMarks[4], false); eq(ns.db.seenDoing.repair, "X"); ns.db.junkMarks = {}; login("Tester"); eq(next(ns.db.junkMarks), nil); ns.db.seenDoing = {}
end)
test("back to shared, and its own are still there", function()
	open(); profile(); M.Press("RIGHT"); eq(ns.Profile:IsOwn(), false); eq(ns.db.theme, "night"); eq(ns.Theme:Current().key, "night"); M.Press("RIGHT"); eq(ns.db.theme, "tide"); eq(ns.Theme:Current().key, "tide"); M.Press("B"); eq(win:IsShown(), true)
end)
test("copy: a second press does it, moving away takes the first one back", function()
	login("Alt"); open(); profile(); M.Press("DOWN"); assert(text("Copy settings from")); assert(text("Tester")); eq(text("Tester-Forever"), nil); eq(hint("A"), "Copy")
	M.Press("A"); eq(ns.Profile:IsOwn(), false); assert(text("Press again to copy")); M.Press("UP"); eq(hint("A"), nil); M.Press("DOWN"); eq(text("Press again"), nil); M.Press("A"); eq(ns.Profile:IsOwn(), false); M.Press("RIGHT"); eq(text("Press again"), nil); M.Press("A"); M.Press("A")
	eq(ns.Profile:IsOwn(), true); assert(text("Copied.")); eq(ns.db.theme, "tide"); eq(ns.db.sort, "level"); assert(text("Copy settings from")); eq(ForvenderDB.theme, "night"); ns.db.sort = "quality"; ns.db.point = { "CENTER", "CENTER", 1, 1 }; login("Tester"); eq(ns.db.sort, "level", "a copy, not the same table"); eq(ns.db.point, nil)
end)
test("copy the shared settings over its own", function() open(); profile(); M.Press("DOWN"); assert(text("Shared settings")); M.Press("A"); M.Press("A"); eq(ns.db.theme, "night"); eq(ns.Profile:IsOwn(), true); ns.db.theme = "map"; eq(ForvenderDB.theme, "night"); M.Press("B") end)
test("the mouse: left does, right goes back", function()
	open(); profile(); local line = text("Copy settings from").parent; line.scripts.OnClick(line, "RightButton"); eq(ns.db.theme, "map"); line.scripts.OnClick(line, "LeftButton"); eq(ns.db.theme, "map"); line.scripts.OnClick(line, "LeftButton"); assert(ns.db.theme ~= "map")
end)
test("away from a vendor, with the other window in use on one of them", function()
	win:Hide(); login("Tester"); ns.Options:Toggle(); ns.Options:Close(); ns.db.enabled = false; ns.Options:Open("profile"); M.Press("RIGHT"); eq(ns.Profile:IsOwn(), false); eq(ns.db.enabled, true); M.Press("RIGHT"); eq(ns.db.enabled, false); ns.Options:Close(); ns.db.enabled = true
	open(); ns.Profile:SetOwn(false); ForvenderDB.characters["Tester-Forever"].settings.enabled = false; profile(); M.Press("RIGHT"); eq(win:IsShown(), false, "its own say the game's window"); eq(MerchantFrame:IsShown(), true); ns:SetEnabled(true); eq(win:IsShown(), true)
	login("Alt"); ns.db.enabled = true; ForvenderDB.characters["Tester-Forever"].settings.enabled = false; ns.Profile:Copy("Tester-Forever"); eq(ns.db.enabled, true, "copying doesn't close our window"); ForvenderDB.characters["Tester-Forever"].settings.enabled = true
end)
test("a setting a newer version adds, and a broken entry", function()
	login("Tester"); ns.Profile:SetOwn(true); ForvenderDB.characters["Tester-Forever"].settings.compare = nil; ForvenderDB.compare = false; ForvenderDB.characters["Bad-Forever"] = 5; login("Tester"); eq(ns.db.compare, false); assert(#ns.Profile:Sources() == 2)
	ForvenderDB.characters["Tester-Forever"] = { on = true }; login("Tester"); eq(ns.Profile:IsOwn(), false); ns.Profile:SetOwn(true); eq(ns.db.theme, "tide", "the look has its own place"); ForvenderDB.compare = true
end)
test("nothing shows from behind the preview, picker, questions and options", function()
	local function rings() local n = 0; for _, r in ipairs(M.regions) do if r.kind == "Frame" and r:IsVisible() and r:GetAlpha() > 0 and r.parent and (r.parent.focus == r or r.parent.ring == r) and r.parent.icon then n = n + 1 end end return n end
	open(); M.Press("RIGHT"); eq(rings(), 1); M.Press("A"); eq(win.pickerSlot:IsShown(), true); eq(rings(), 0); M.Press("B"); eq(rings(), 1)
	ns.Confirm:Ask({ title = "x", text = "y" }); eq(rings(), 0); M.Press("B"); eq(rings(), 1); M.Press("MENU"); eq(rings(), 0); M.Press("MENU"); eq(rings(), 1)
	win:SetTab("junk"); eq(rings(), 1); ns.Confirm:Ask({ title = "x", text = "y" }); eq(rings(), 0); win:SetTab("buy"); eq(rings(), 1)
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
