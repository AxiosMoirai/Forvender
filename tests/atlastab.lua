return function(M, ns, test, eq, open, item, visit, reset)
	local win = ns.window
	local function shops()
		reset(); ns.db.atlasScope = "character"
		visit(1, 85, .48, .80, { { id = 7, price = 500 }, { id = 1, price = 25, batch = 5 } }); visit(2, 85, .6, .5, { { id = 7, price = 450 }, { id = 8, price = 10 } }); M.zone = "The Barrens"
		visit(3, 10, .5, .3, { { id = 7, price = 480 } }); visit(4, 10, .5, .3, { { id = 9, price = 100 } }, "Alt"); visit(3, 10, .5, .3, { { id = 7, price = 480 } }); win:SetTab("atlas")
	end
	test("atlas: scope and zones", function() shops(); eq(#ns.Atlas:Vendors(), 3); ns.db.atlasScope = "account"; eq(#ns.Atlas:Vendors(), 4); eq(table.concat(ns.Atlas:Zones(), ","), "The Barrens,Orgrimmar"); eq(#ns.Atlas:Vendors("Orgrimmar"), 2) end)
	test("atlas: best price first, per single item", function() shops(); local s = ns.Atlas:Sellers(7); eq(#s, 3); eq(s[1].id, 2); eq(s[3].id, 1); local n = 0; for _, i in ipairs(ns.Atlas:Items()) do n = n + 1; if i.itemID == 7 then eq(i.price, 450) end end; eq(n, 3) end)
	test("atlas: search finds items and vendors", function() shops(); eq(#ns.Atlas:Vendors(nil, "silken"), 3); eq(#ns.Atlas:Vendors(nil, "zarena"), 3); eq(#ns.Atlas:Items(nil, "coarse"), 1); eq(#ns.Atlas:Items(nil, "%"), 0) end)
	test("atlas: open a vendor, mark it, look an item up, and B walks back out", function()
		shops(); M.waypoint = nil; M.Press("A"); assert(item()); M.Press("X"); eq(M.waypoint[1], 10); eq(M.tracked, true); eq(item(), "Silken Thread"); M.Press("A"); eq(item(), "Silken Thread"); M.waypoint = nil; M.Press("X"); eq(M.waypoint[2], .6)
		M.Press("B"); M.Press("B"); eq(item(), nil); eq(win:IsShown(), true); M.Press("B"); eq(win:IsShown(), false)
	end)
	test("atlas: goods are filed by kind, nothing is junk", function() shops(); for _, i in ipairs(ns.Atlas:Items()) do assert(i.category ~= "junk", i.category) end end)
	test("atlas: X, Y, LB and RB on the first screen", function() shops(); M.Press("X"); assert(item()); M.Press("RB"); M.Press("RB"); M.Press("RB"); M.Press("LB"); M.Press("Y"); eq(ns.db.atlasScope, "account"); M.Press("X"); eq(item(), nil); M.Press("Y") end)
	test("atlas: changes screen opens only when there are any", function() shops(); M.Press("A"); M.Press("Y"); M.Press("B"); eq(win:IsShown(), true); visit(3, 10, .5, .3, { { id = 7, price = 600 } }); win:SetTab("atlas"); M.Press("A"); M.Press("Y"); eq(item(), "Silken Thread"); M.Press("B"); M.Press("B"); eq(win:IsShown(), true) end)
	test("atlas: a place without a map can't be marked", function() reset(); M.waypoint = nil; visit(1, nil, nil, nil, { { id = 7, price = 500 } }); win:SetTab("atlas"); M.Press("A"); M.Press("X"); eq(M.waypoint, nil) end)
	test("atlas: every screen survives every button, and an empty book", function()
		for _, k1 in ipairs({ "A", "X", "Y", "LB" }) do for _, k2 in ipairs({ "A", "X", "Y", "RB" }) do for _, k3 in ipairs({ "A", "X", "Y", "DOWN" }) do shops(); for _, k in ipairs({ k1, k2, k3, "RIGHT", "UP" }) do M.Press(k) end; win:Refresh() end end end
		reset(); visit(1, 85, .5, .5); ForvenderAtlas = nil; win:SetTab("atlas"); for _, k in ipairs({ "A", "X", "A", "Y", "LB", "RB", "DOWN", "X" }) do M.Press(k) end
	end)
	M.zone, M.map = nil, 85
end
