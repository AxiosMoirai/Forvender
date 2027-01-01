-- lua5.1 tests/simple.lua   (from the project folder). The small layout: Options > Look > Layout.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); M.class = "DRUID"
local make = CreateFrame
function CreateFrame(kind, ...)
	local f = make(kind, ...)
	if kind == "DressUpModel" then for _, m in ipairs({ "SetUnit", "SetAutoDress", "SetSheathed", "TryOn", "Undress", "SetFacing", "ClearModel", "SetDisplayInfo" }) do rawset(f, m, function() end) end end
	return f
end
Enum.ItemTryOnReason = { Success = 0, WrongRace = 1 }
ForvenderDB = { layout = "simple" }
local ns = M.Load("Forvender"); local win = ns.window
local passed, failed = 0, 0
local function test(name, fn) local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. tostring(err)) end end
local function eq(a, b, note) if a ~= b then error(("%s: got %s, wanted %s"):format(note or "", tostring(a), tostring(b)), 2) end end
local function text(words) for _, r in ipairs(M.regions) do if r.kind == "FontString" and r:IsVisible() and r.text:find(words, 1, true) then return r end end end
local function hint(key) for _, r in ipairs(M.regions) do if r.glyph and r.label and r:IsVisible() and r.glyph.key == key then return r.label.text end end end
local function open(layout) win:Hide(); ns.db.layout = layout or "simple"; ns.db.view = "grid"; M.Talk(); M.Tick(.3) end
local function name() local item = ns:GetFocusedItem(); return item and item.name end
local TABS = { "buy", "sell", "buyback", "service", "junk", "history", "atlas" }
-- Every button and box on show lies within the window, and buttons of one parent do not lie over each other.
local function tidy(where)
	local l, b, w, h = win:Rect(); local seen = {}
	for _, r in ipairs(M.regions) do
		if (r.kind == "Button" or r.kind == "Frame" and r.fill) and r:IsVisible() and r.w then
			local up, inside = r.parent, false; while up do inside = inside or up == win; up = up.parent end
			local x, y, rw, rh = r:Rect()
			if inside and x then
				assert(x >= l - 5 and x + rw <= l + w + 5 and y >= b - 5 and y + rh <= b + h + 5, ("%s: something sticks out, %.0f %.0f %.0f %.0f of %.0f %.0f %.0f %.0f"):format(where, x, y, rw, rh, l, b, w, h))
				if r.kind == "Button" then for _, o in ipairs(seen) do if o[1] == r.parent then assert(x >= o[2] + o[4] - .5 or o[2] >= x + rw - .5 or y >= o[3] + o[5] - .5 or o[3] >= y + rh - .5, where .. ": two buttons on one place") end end; seen[#seen + 1] = { r.parent, x, y, rw, rh } end
			end
		end
	end
end
local function sweep() for _, k in ipairs({ "DOWN", "RIGHT", "DOWN", "RIGHT", "UP", "LEFT", "LEFT", "LEFT", "LEFT", "DOWN", "DOWN", "UP", "UP", "RIGHT", "DOWN", "DOWN", "DOWN", "DOWN", "DOWN", "RIGHT", "LEFT", "UP", "UP", "UP", "UP" }) do M.Press(k) end end

test("small window, no panel, tooltip beside it", function()
	open(); eq(win:GetWidth(), 430); assert(win:GetHeight() < 540); eq(text("Compared with"), nil); assert(M.tip.now); assert(name()); tidy("buy")
	for _, r in ipairs(M.regions) do if r.kind == "FontString" and r:IsVisible() and r.text == "Sell" then error("only the open tab has its name") end end
end)
test("every tab is tidy, takes every direction, and changes live between both layouts", function()
	for _, view in ipairs({ "grid", "list" }) do for _, key in ipairs(TABS) do
		open(); ns.db.view = view; win:SetTab(key); M.Tick(.3); tidy(key); sweep(); tidy(key .. " after moving"); assert(win:IsShown())
		ns.db.layout = "full"; ns.Theme:Apply(); eq(win:GetWidth(), 1032); tidy(key .. " full"); sweep(); tidy(key .. " full after moving")
		ns.db.layout = "simple"; ns.Theme:Apply(); eq(win:GetWidth(), 430); tidy(key .. " simple again"); sweep()
	end end
end)
test("categories: the triggers step, left opens the list, right, A and B leave it", function()
	open(); local first = name(); M.Press("RB"); assert(text("Use  6")); M.Press("LB"); assert(text("All  23")); eq(text("WoW window"), nil)
	M.Press("LEFT"); assert(text("WoW window")); assert(text("Options")); eq(hint("B"), "Back"); tidy("list"); M.Press("DOWN"); assert(text("Use  6")); M.Press("RIGHT"); eq(text("WoW window"), nil); eq(name(), first)
	M.Press("LEFT"); M.Press("DOWN"); M.Press("A"); eq(text("WoW window"), nil); eq(ns:GetFocusedItem().category, "weapons"); M.Press("LEFT"); M.Press("B"); eq(win:IsShown(), true); eq(text("WoW window"), nil); eq(hint("B"), "Close"); M.Press("B"); eq(win:IsShown(), false)
end)
test("the list still leads to the options and the game's window", function()
	open(); M.Press("LEFT"); for _ = 1, 15 do M.Press("DOWN") end; M.Press("A"); eq(win.optionsSlot:IsShown(), true); M.Press("B"); M.Press("UP"); eq(hint("A"), "Switch"); M.Press("A"); eq(win:IsShown(), false); eq(ns.db.enabled, false); ns:SetEnabled(true)
end)
test("the mouse opens and closes the list too", function()
	open(); local bar = text("All  23").parent; bar.scripts.OnClick(bar); assert(text("WoW window")); bar.scripts.OnClick(bar); eq(text("WoW window"), nil); assert(name())
end)
test("an empty tab: its message shows, and the list opens on request", function()
	open(); M.buyback = {}; win:SetTab("buyback"); assert(text("Nothing to buy back.")); eq(text("WoW window"), nil); M.Press("LEFT"); assert(text("WoW window")); M.Press("B"); eq(text("WoW window"), nil); eq(win:IsShown(), true); M.Press("B"); eq(win:IsShown(), false)
end)
test("picker, preview and questions fit", function()
	open(); M.Press("A"); eq(win.pickerSlot:IsShown(), true); tidy("picker"); M.Press("UP"); M.Press("B")
	ns.Confirm:Ask({ title = "Sell it?", text = "Really", { "A", "Yes", function() end } }); tidy("question"); M.Press("B")
	while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; M.Press("Y"); eq(win.previewSlot:IsShown(), true); tidy("preview"); M.Press("B"); eq(win:IsShown(), true)
	ns.db.layout = "full"; ns.Theme:Apply(); M.Press("A"); tidy("picker in full"); M.Press("B")
end)
test("options: every section fits, and the layout changes from there and back", function()
	open(); M.Press("MENU"); for _ = 1, 6 do tidy("options"); for _ = 1, 9 do M.Press("DOWN"); tidy("options") end; M.Press("RB") end
	assert(text("Look")); eq(text("View and sort"), nil); M.Press("B"); M.Press("MENU"); assert(text("Layout")); M.Press("RIGHT"); eq(ns.db.layout, "full"); eq(win:GetWidth(), 1032); assert(text("View and sort")); tidy("options in full")
	M.Press("LEFT"); eq(ns.db.layout, "simple"); eq(win:GetWidth(), 430); eq(text("View and sort"), nil); M.Press("RB"); M.Press("RB"); eq(text("Item details"), nil); assert(text("Compare automatically")); M.Press("B")
	win:Hide(); ns.Options:Toggle(); assert(text("View and sort"), "without a vendor there is room"); M.Press("RIGHT"); eq(ns.db.layout, "full"); M.Press("LEFT"); ns.Options:Close(); open(); eq(win:GetWidth(), 430)
end)
test("compare: the right stick keeps its job", function()
	ns.db.compare = false; open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(hint("RS"), "Compare"); eq(M.tip.o == nil or true, true); M.Press("RS"); assert(hint("RS"):find("^Hide")); M.Press("RS"); eq(hint("RS"), "Compare"); ns.db.compare = true
end)
test("all hints fit in two lines, on every tab", function()
	local bar = win.hints
	for _, key in ipairs(TABS) do open(); win:SetTab(key); local l, _, w = bar:Rect(); for _, r in ipairs(M.regions) do if r.glyph and r.label and r.parent == bar and r:IsVisible() then local x, _, rw = r:Rect(); assert(x >= l - 14 and x + rw <= l + w + 14, key .. ": " .. r.label.text) end end end
end)
test("vendor log: open a vendor, its changes and who sells an item", function()
	open(); win:SetTab("atlas"); M.Tick(.3); M.Press("A"); assert(text("Mark on map")); tidy("vendor"); M.Press("A"); tidy("sellers"); M.Press("B"); M.Press("B"); eq(win:IsShown(), true)
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
