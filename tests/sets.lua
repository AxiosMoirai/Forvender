-- lua5.1 tests/sets.lua   (from the project folder). Armor by place, and the Sets category.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); M.class = "DRUID"; local ns = M.Load("Forvender"); local win, L = ns.window, ns.Layout
local passed, failed = 0, 0
local function test(name, fn) local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. tostring(err)) end end
local function eq(a, b, note) if a ~= b then error(("%s: got %s, wanted %s"):format(note or "", tostring(a), tostring(b)), 2) end end
local function text(words) for _, r in ipairs(M.regions) do if r.kind == "FontString" and r:IsVisible() and r.text:find(words, 1, true) then return r end end end
local function piece(name, loc, sub, level, o) o = o or {}; return { name = name, equipLoc = "INVTYPE_" .. loc, classID = 4, subclassID = sub, level = level, category = o.category or "armor", setID = o.set, kind = "" } end
local function show(list) local out = {}; for _, s in ipairs(list) do local n = {}; for i, item in ipairs(s.items) do n[i] = item.equipLoc:sub(9) end; out[#out + 1] = s.name .. ":" .. table.concat(n, "+") end return table.concat(out, " | ") end
local function none() return "" end

test("armor by place, then material, then level", function()
	local list = { piece("a", "FEET", 1, 9), piece("b", "FINGER", 0, 9), piece("c", "HEAD", 4, 5), piece("d", "HEAD", 1, 3), piece("e", "ROBE", 1, 8), piece("f", "CHEST", 1, 9), piece("g", "CLOAK", 1, 4), piece("h", "SHIELD", 6, 4), piece("i", "HEAD", 1, 7), piece("j", "BODY", 0, 1), piece("k", "NEW_PLACE", 0, 1) }
	local got = L.Sort(list, "type"); local names = ""; for _, i in ipairs(got) do names = names .. i.name end; eq(names, "idcfeagbhjk")
	local groups, heads = L.ByPlace({ key = "armor", name = "Armor", items = got }), {}; for i, g in ipairs(groups) do heads[i] = g.section .. ">" .. g.name .. #g.items end
	eq(table.concat(heads, " "), "Armor>Head3 Armor>Chest2 Armor>Feet1 Cloaks and jewelry>Cloaks1 Cloaks and jewelry>Rings1 Shields and off-hand>Shields1 Shirts and tabards>Shirts1 Other armor>Other1")
end)
test("sets by name", function()
	eq(show(L.Sets({ piece("Thick Cloth Shoes", "FEET", 1, 18), piece("Thick Cloth Vest", "CHEST", 1, 22), piece("Thick Cloth Shoulder Pads", "SHOULDER", 1, 20) }, none)), "Thick Cloth:SHOULDER+CHEST+FEET")
	eq(show(L.Sets({ piece("Woven Vest", "CHEST", 1, 9), piece("Woven Belt", "WAIST", 1, 5), piece("Woven Pants", "LEGS", 1, 8) }, none)), "Woven:CHEST+WAIST+LEGS")
	eq(show(L.Sets({ piece("Bandit Gloves of the Owl", "HAND", 2, 20), piece("Bandit Boots of the Bear", "FEET", 2, 19), piece("Bandit Cinch of Power", "WAIST", 2, 21) }, none)), "Bandit:HAND+WAIST+FEET")
end)
test("not a set: two places, another material, far apart in level, only one loose word, no spaces, rings and cloaks", function()
	eq(#L.Sets({ piece("Thick Cloth Shoes", "FEET", 1, 18), piece("Thick Cloth Vest", "CHEST", 1, 22), piece("Thick Cloth Robe", "ROBE", 1, 22) }, none), 0)
	eq(#L.Sets({ piece("Heavy Vest", "CHEST", 1, 18), piece("Heavy Belt", "WAIST", 2, 18), piece("Heavy Gloves", "HAND", 3, 18) }, none), 0)
	eq(#L.Sets({ piece("Heavy Vest", "CHEST", 1, 8), piece("Heavy Belt", "WAIST", 1, 18), piece("Heavy Gloves", "HAND", 1, 38) }, none), 0)
	eq(#L.Sets({ piece("Heavy Linen Gloves", "HAND", 1, 9), piece("Heavy Woolen Pants", "LEGS", 1, 9), piece("Heavy Silk Belt", "WAIST", 1, 9) }, none), 0)
	eq(#L.Sets({ piece("Gilet en tissu", "CHEST", 1, 9), piece("Gants en tissu", "HAND", 1, 9), piece("Ceinture en tissu", "WAIST", 1, 9), piece("厚布外衣", "CHEST", 1, 9), piece("厚布手套", "HAND", 1, 9), piece("厚布腰带", "WAIST", 1, 9), piece("", "WAIST", 1, 9) }, none), 0)
	eq(#L.Sets({ piece("Fine Ring", "FINGER", 0, 9), piece("Fine Cloak", "CLOAK", 1, 9), piece("Fine Amulet", "NECK", 0, 9), piece("Fine Belt", "WAIST", 1, 9) }, none), 0)
end)
test("the longer name first, and every piece in one set", function()
	local list = {}; for _, n in ipairs({ "Heavy Weave ", "Heavy " }) do for _, p in ipairs({ { "Vest", "CHEST" }, { "Belt", "WAIST" }, { "Gloves", "HAND" } }) do list[#list + 1] = piece(n .. p[1], p[2], 1, #n) end end
	eq(show(L.Sets(list, none)), "Heavy Weave:CHEST+HAND+WAIST | Heavy:CHEST+HAND+WAIST")
	list = {}; for _, lvl in ipairs({ 8, 40 }) do for _, p in ipairs({ { "Vest", "CHEST" }, { "Belt", "WAIST" }, { "Gloves", "HAND" } }) do list[#list + 1] = piece("Padded " .. p[1], p[2], 1, lvl) end end; local got = L.Sets(list, none); eq(#got, 2); eq(got[1].level, 40); eq(got[2].level, 8)
end)
test("the game's own sets: their name, two pieces are enough, weapons too, one piece isn't", function()
	local names = { [7] = "Defias Leather", [8] = "Alone" }; local axe = piece("Defias Axe", "WEAPON", 0, 20, { set = 7, category = "weapons" }); axe.classID = 2
	eq(show(L.Sets({ piece("Boots of X", "FEET", 2, 20, { set = 7 }), axe, piece("Lonely Hat", "HEAD", 1, 20, { set = 8 }), piece("Y Gloves", "HAND", 2, 20, { set = 7 }), piece("Z", "HAND", 2, 20, { set = 7, category = "junk" }) }, function(id) return names[id] end)), "Defias Leather:WEAPON+HAND+FEET")
	eq(#L.Sets({ piece("A", "FEET", 2, 20, { set = 9 }), piece("B", "HAND", 2, 20, { set = 9 }) }, none), 0, "a name that hasn't loaded")
end)
test("in the window: after Armor, in both layouts and views, with every sort order", function()
	M.Tailor()
	for _, layout in ipairs({ "full", "simple" }) do for _, view in ipairs({ "grid", "list" }) do for _, sort in ipairs({ "type", "name", "vendor", "price" }) do
		win:Hide(); ns.db.layout, ns.db.view, ns.db.sort = layout, view, sort; M.Talk(); M.Tick(.3); eq(ns:GetFocusedItem().category, "armor")
		M.Press("RB"); if sort == "type" then assert(text("Head")); assert(text("ARMOR")) end
		M.Press("RB"); assert(text("THICK CLOTH")); eq(ns:GetFocusedItem().name, "Thick Cloth Vest"); local seen = {}; for _ = 1, 20 do seen[#seen + 1] = ns:GetFocusedItem().name; M.Press("RIGHT") end
		eq(seen[2], "Thick Cloth Bracers"); eq(seen[7], "Heavy Weave Vest"); eq(seen[18], "Woven Boots"); eq(seen[19], "Woven Boots"); M.Press("A"); eq(win.pickerSlot:IsShown(), true); M.Press("B"); M.Press("RB"); eq(ns:GetFocusedItem().category, "armor"); assert(not text("THICK CLOTH"))
	end end end
end)
test("the small grid puts three and three side by side", function()
	win:Hide(); ns.db.layout, ns.db.view, ns.db.sort = "simple", "grid", "type"; M.Talk(); M.Press("RB"); local a, b = text("Wrists"), text("Hands"); eq(select(2, a:Rect()), select(2, b:Rect()))
end)
test("a filter hides pieces, not the set; it goes when nothing is left", function()
	win:Hide(); ns.db.layout, ns.db.view, ns.db.sort = "full", "grid", "type"; M.Talk(); assert(text("Sets")); M.money = 100; M.Fire("PLAYER_MONEY"); M.Tick(.3); M.Press("RB"); M.Press("RB"); ns.db.rarity = 0; win:Refresh(); assert(text("WOVEN")); ns.db.rarity = 3; win:Refresh(); assert(not text("Sets")); ns.db.rarity = 0
end)
test("your bags too, and no Sets where there are none", function()
	M.money = 1e6; win:Hide(); M.Talk(); win:SetTab("sell"); assert(not text("Sets")); for i, id in ipairs({ 101, 102, 103 }) do M.bags[1][i] = { id = id, n = 1 } end; M.Fire("BAG_UPDATE_DELAYED"); M.Tick(.3); assert(text("Sets")); win:SetTab("buyback"); assert(not text("Sets"))
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
