-- lua5.1 tests/stick.lua   (from the project folder). The right stick: from heading to heading, and from page to page.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); M.class, M.sort = "PRIEST", "type"; local ns = M.Load("Forvender"); local win = ns.window
local passed, failed = 0, 0
local function test(name, fn) local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. tostring(err)) end end
local function eq(a, b, note) if a ~= b then error(("%s: got %s, wanted %s"):format(note or "", tostring(a), tostring(b)), 2) end end
local function text(words) for _, r in ipairs(M.regions) do if r.kind == "FontString" and r:IsVisible() and r.text:find(words, 1, true) then return r end end end
local function name() return ns:GetFocusedItem() and ns:GetFocusedItem().name end
local function visit(shop) win:Hide(); M.Shop(shop); M.Talk(); M.Tick(.3) end
local function flick(way) local took = M.Stick(way == "UP" and 1 or way == "DOWN" and -1 or 0, nil, way == "RIGHT" and 1 or way == "LEFT" and -1 or 0); M.Stick(0); M.Tick(.05); return took end

test("one push from food to drinks to alcohol, and back, in every layout and view", function()
	for _, layout in ipairs({ "full", "simple" }) do for _, view in ipairs({ "grid", "list" }) do ns.db.layout, ns.db.view = layout, view; visit("inn")
		eq(name(), "Homemade Cherry Pie"); eq(flick("DOWN"), true); eq(name(), "Morning Glory Dew"); flick("DOWN"); eq(name(), "Flask of Stormwind Tawny"); flick("DOWN"); eq(name(), "Flask of Stormwind Tawny")
		flick("UP"); eq(name(), "Morning Glory Dew"); M.Press("RIGHT"); flick("UP"); eq(name(), "Morning Glory Dew", "first the start of this heading"); flick("UP"); eq(name(), "Homemade Cherry Pie"); flick("UP"); eq(name(), "Homemade Cherry Pie")
	end end ns.db.layout, ns.db.view = "full", "grid"
end)
test("left and right turn the page and stop at the ends", function()
	ns.db.layout = "simple"; visit("trade"); assert(text("Page 1 of 2")); flick("RIGHT"); assert(text("Page 2 of 2")); local first = name(); flick("RIGHT"); eq(name(), first); flick("LEFT"); assert(text("Page 1 of 2")); eq(name(), "Blacksmith Hammer"); flick("LEFT"); eq(name(), "Blacksmith Hammer"); ns.db.layout = "full"
end)
test("up and down cross pages, and turn them where there are no headings", function()
	ns.db.sort = "name"; ns.db.layout = "simple"; win:Hide(); M.Shop("inn"); for i = 1, 28 do M.stock[#M.stock + 1] = M.stock[i] end; M.Talk(); M.Tick(.3); assert(text("Page 1 of")); flick("DOWN"); assert(text("Page 2 of")); flick("UP"); assert(text("Page 1 of")); ns.db.sort, ns.db.layout = "type", "full"
end)
test("a held stick goes on, slower than the D-pad, and one push counts once", function()
	visit("trade"); M.Stick(-1); local one = name(); M.Stick(-.9); M.Tick(.2); eq(name(), one); for _ = 1, 5 do M.Tick(.1) end; assert(name() ~= one); local two = name(); M.Tick(.1); eq(name(), two); M.Stick(-.5); M.Stick(0); two = name(); for _ = 1, 20 do M.Tick(.1) end; eq(name(), two)
end)
test("the left stick always goes to the game, the right one where there is nothing to jump to", function()
	visit("inn"); local at = name(); eq(M.Stick(-1, "Movement"), false); eq(name(), at); win:Hide(); M.stock = { M.stock[2] }; M.Talk(); M.Tick(.3); eq(M.Stick(-1), false)
end)
test("nothing behind the picker, the options and a question", function()
	visit("inn"); local at = name(); M.Press("A"); eq(win.pickerSlot:IsShown(), true); eq(flick("DOWN"), false); M.Press("B"); eq(name(), at); ns.Options:Open(); flick("RIGHT"); M.Press("B"); eq(name(), at)
end)
test("the hints: headings only where there are some", function()
	visit("inn"); assert(text("Heading")); win:Hide(); M.stock = { M.stock[2] }; M.Talk(); M.Tick(.3); assert(not text("Heading"))
end)
test("every hint fits in its bar, also with all of them there, in a wider font and with larger pictures", function()
	win:Hide(); M.Tailor(); local gear = M.stock; M.Shop("trade"); for _, s in ipairs(M.stock) do gear[#gear + 1] = s end; M.stock = gear; ns.db.compare = false
	for _, letter in ipairs({ .52, .56, .6, .7 }) do M.letter = letter; for _, layout in ipairs({ "full", "simple" }) do for _, worn in ipairs({ false, true }) do
		win:Hide(); ns.db.layout = layout; M.Talk(); M.Tick(.3); if worn then M.Press("RS") end
		assert(text("Page")); assert(text("Heading")); assert(text(worn and "Hide" or "Compare"))
		local left, _, width = win.hints:Rect(); local seen = {}
		for _, r in ipairs(M.regions) do if r.parent == win.hints and r.glyph and r:IsVisible() then local l, b, w = r:Rect(); local note = layout .. " " .. letter .. " " .. r.label.text
			assert(l >= left - 1 and l + w <= left + width + 1, note .. " sticks out"); for _, o in ipairs(seen) do assert(o[2] ~= b or l >= o[1] + o[3] or o[1] >= l + w, note .. " lies over another") end; seen[#seen + 1] = { l, b, w }
			if letter <= .56 then assert(r.label.size >= 13, note .. " is small") end
		end end
	end end end M.letter = nil; ns.db.layout, ns.db.compare = "full", true
end)
test("from the category column", function() visit("hunter"); M.Press("LEFT"); eq(ns:GetFocusedItem(), nil); flick("DOWN"); eq(name(), "Heavy Brown Bag") end)
test("the other tabs", function()
	visit("inn"); for _, tab in ipairs({ "sell", "buyback", "service", "junk", "history", "atlas" }) do win:SetTab(tab); for _, way in ipairs({ "DOWN", "RIGHT", "UP", "LEFT" }) do flick(way) end end
	win:SetTab("junk"); M.Tick(.1); assert(text("Heading")); local at = name(); flick("DOWN"); assert(name() ~= at); flick("UP"); eq(name(), at)
end)
for _, set in ipairs({ "generic", "xbox", "playstation", "auto" }) do test("pictures: " .. set, function() ns.db.buttons = set; ns.db.layout = "simple"; visit("trade"); assert(text("Page 1 of 2")) end) end
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
