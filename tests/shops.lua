-- lua5.1 tests/shops.lua   (from the project folder). What stands where in shops that sell no gear, and that it stays there.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); M.class, M.sort = "PRIEST", "type"; local ns = M.Load("Forvender"); local win, L = ns.window, ns.Layout
local passed, failed = 0, 0
local function test(name, fn) local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. tostring(err)) end end
local function eq(a, b, note) if a ~= b then error(("%s: got %s, wanted %s"):format(note or "", tostring(a), tostring(b)), 2) end end
local function text(words) for _, r in ipairs(M.regions) do if r.kind == "FontString" and r:IsVisible() and r.text:find(words, 1, true) then return r end end end
-- Everything on the open tab in the order the D-pad goes through it.
local function walk() local out = {}; while ns:GetFocusedItem() and out[#out] ~= ns:GetFocusedItem().name do out[#out + 1] = ns:GetFocusedItem().name; M.Press("RIGHT") end return table.concat(out, ", ") end
local function visit(shop) win:Hide(); M.Shop(shop); M.Talk(); M.Tick(.3) end
local function load(on) for _, s in ipairs(M.stock) do M.items[s.id].unloaded = not on or nil end end

test("food, then drinks, then alcohol, the best you can use first", function()
	for _, view in ipairs({ "grid", "list" }) do for _, layout in ipairs({ "full", "simple" }) do
		ns.db.layout, ns.db.view, M.level = layout, view, 60; visit("inn"); assert(text("FOOD")); if layout == "full" and view == "grid" then assert(text("DRINKS")); assert(text("ALCOHOL")) end
		eq(walk(), "Homemade Cherry Pie, Soft Banana Bread, Mulgore Spice Bread, Moist Cornbread, Freshly Baked Bread, Tough Hunk of Bread, Morning Glory Dew, Moonberry Juice, Sweet Nectar, Melon Juice, Ice Cold Milk, Refreshing Spring Water, Flask of Stormwind Tawny, Bottle of Dalaran Noir")
	end end
	ns.db.layout, ns.db.view = "full", "grid"
end)
test("what you are too low for comes after the rest, the nearest first", function()
	M.level = 16; visit("inn"); eq(walk():match("^(.-), Melon"), "Moist Cornbread, Freshly Baked Bread, Tough Hunk of Bread, Mulgore Spice Bread, Soft Banana Bread, Homemade Cherry Pie"); M.level = 60
end)
test("in every language, and where nothing says which is which", function()
	local old = C_Spell.GetSpellName; for id in pairs(M.items) do local i = M.items[id]; if i.spell == "Food" then i.spell = "Essen" end end
	local item = { itemID = 4540 }; M.Shop("inn"); M.items[4540].spell, M.items[4540].spellID = "Irgendwas", 433; ns.Items.Facts(item, 0, 5); eq(item.meal, "food")
	M.items[159].spell = nil; local list = L.Sort({ { itemID = 159, classID = 0, subclassID = 5, name = "x" } }, "type"); eq(list[1].shelf, "Food and drink"); C_Spell.GetSpellName = old
end)
test("reagents: your own class first", function()
	visit("reagents"); assert(text("PRIEST")); local all = walk(); eq(all:match("^(.-, .-),"), "Sacred Candle, Holy Candle"); assert(all:find("Wild Thornroot, Wild Berries, Maple Seed", 1, true))
	M.class = "MAGE"; visit("reagents"); eq(ns:GetFocusedItem().name, "Arcane Powder"); M.class = "PRIEST"
end)
test("trade supplies: tools with them, not with weapons, and what isn't known still has a place", function()
	visit("trade"); assert(not text("All")); assert(not text("Weapons")); for _, h in ipairs({ "Tools", "Thread", "Dyes", "Vials" }) do assert(text(h:upper()), h) end
	local all = walk(); assert(all:find("Heavy Silken Thread, Silken Thread, Fine Thread, Coarse Thread", 1, true)); assert(all:find("Crystal Vial, Leaded Vial, Empty Vial", 1, true)); eq(all:match("[^,]+$"), " Odd Bobbin")
end)
test("ammunition by kind and level, bags the biggest first", function()
	visit("hunter"); assert(text("All")); M.Press("RB"); eq(walk():match("^(.-), Small Quiver") or walk(), "Jagged Arrow, Razor Arrow, Sharp Arrow, Rough Arrow, Solid Shot, Heavy Shot, Light Shot, Light Leather Quiver")
	M.Press("RB"); eq(walk(), "Heavy Brown Bag, Brown Leather Satchel, Small Brown Pouch")
end)
test("data that arrives late sorts the shop, unless you have started to choose", function()
	win:Hide(); M.Shop("inn"); load(false); M.Talk(); M.Tick(.3); load(true); for _, s in ipairs(M.stock) do M.Fire("GET_ITEM_INFO_RECEIVED", s.id) end M.Tick(.3)
	eq(ns:GetFocusedItem().name, "Homemade Cherry Pie", "nothing pressed yet: back at the start")
	win:Hide(); M.Shop("inn"); load(false); M.Talk(); M.Tick(.3); M.Press("RIGHT"); local at = ns:GetFocusedItem().name; local n = win.slotNumber
	M.Press("LEFT"); local before = walk(); load(true); for _, s in ipairs(M.stock) do M.Fire("GET_ITEM_INFO_RECEIVED", s.id) end M.Tick(.3); for _ = 1, 20 do M.Press("LEFT"); if ns:GetFocusedItem() == nil then M.Press("RIGHT"); break end end
	local after = ns:GetFocusedItem() and walk() or ""; assert(before:sub(-#after) == after and #after > 100, before .. "\n  " .. after)
	win:SetTab("sell"); win:SetTab("buy"); eq(ns:GetFocusedItem().name, "Homemade Cherry Pie", "sorted when the tab opens again")
end)
test("buying keeps the order, another sort order changes it", function()
	visit("inn"); M.Press("RIGHT"); M.money = M.money - 100; M.level = 5; M.Fire("PLAYER_MONEY"); M.Tick(.3); eq(ns:GetFocusedItem().name, "Soft Banana Bread"); M.Press("LEFT"); eq(ns:GetFocusedItem().name, "Homemade Cherry Pie")
	M.level = 60; ns.db.sort = "name"; win:Refresh(); local list = {}; for name in walk():gmatch("[^,]+") do list[#list + 1] = name end; ns.db.sort = "type"
	ns.db.sort = "level"; visit("inn"); eq(walk():match("^[^,]+, [^,]+"), "Homemade Cherry Pie, Morning Glory Dew"); ns.db.sort = "type"
end)
test("a mixed vendor: food and drinks apart in All, the rest of Use in one", function()
	win:Hide(); M.Shop("inn"); local old = M.stock; M.Shop("hunter"); for _, s in ipairs(old) do M.stock[#M.stock + 1] = s end M.Item(858, "Lesser Healing Potion", 0, 1, 25, 5); M.items[858].subclass = 1; M.stock[#M.stock + 1] = { id = 858, price = 100 }
	M.Talk(); M.Tick(.3); assert(text("All")); local all = walk(); assert(all:find("Tough Hunk of Bread, Morning Glory Dew", 1, true)); assert(all:find("Dalaran Noir, Lesser Healing Potion, ", 1, true))
end)
test("the Sell tab and the Vendor Log sort the same way", function()
	visit("inn"); win:SetTab("sell"); assert(ns:GetFocusedItem()); local goods = ns.Atlas:Goods({ items = { [159] = { name = "Refreshing Spring Water", price = 25 }, [4540] = { name = "Tough Hunk of Bread", price = 25 }, [8950] = { name = "Homemade Cherry Pie", price = 900 } } }); eq(goods[1].name, "Homemade Cherry Pie"); eq(goods[3].name, "Refreshing Spring Water")
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
