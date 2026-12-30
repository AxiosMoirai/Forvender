return function(M, ns, test, eq, open, item)
	local win = ns.window
	local function visit(npc, map, x, y, stock, who)
		if win:IsShown() then win:Hide() end; M.Wait(1)
		M.npc, M.map, M.x, M.y, M.player = npc, map, x, y, who or "Tester"
		if stock then M.stock = stock end; M.calls = {}; M.Talk(); M.Tick(.02)
	end
	local all = M.stock
	local function reset() if win:IsShown() then win:Hide() end; ForvenderAtlas = nil; ns.db.allClasses = false; M.stock = all end
	local function v(id) return ForvenderAtlas.vendors[id] end
	local function size(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end
	test("atlas log: a visit records vendor, place and goods", function()
		reset(); visit(3364, 85, .48, .80); eq(v(3364).name, "Zarena Cromwind"); eq(size(v(3364).items), #all); eq(#v(3364).changes, 0); local p = v(3364).places[1]; eq(p.zone, "Orgrimmar"); eq(p.region, "Kalimdor"); eq(v(3364).items[7].price, 500)
	end)
	test("atlas log: same spot once, another spot twice, visits per character", function()
		reset(); visit(1, 85, .48, .80); visit(1, 85, .485, .80); eq(#v(1).places, 1); visit(1, 85, .60, .80, nil, "Alt"); eq(#v(1).places, 2); eq(v(1).seenBy["Tester-Forever"], 2); eq(v(1).seenBy["Alt-Forever"], 1)
	end)
	test("atlas log: price and new goods are changes; missing goods only when all are shown", function()
		reset(); visit(1, 85, .5, .5, { { id = 7, price = 500 }, { id = 8, price = 10 } }); visit(1, 85, .5, .5, { { id = 7, price = 550 }, { id = 9, price = 10 } })
		eq(#v(1).changes, 2); eq(v(1).changes[1].kind, "price"); eq(v(1).changes[2].kind, "new"); assert(v(1).items[8])
		ns.db.allClasses = true; visit(1, 85, .5, .5, { { id = 7, price = 550 }, { id = 8, price = 10 } }); assert(v(1).items[9]); visit(1, 85, .5, .5, { { id = 7, price = 550 } }); eq(v(1).items[8], nil); eq(v(1).changes[#v(1).changes].kind, "gone")
	end)
	test("atlas log: another character's price is not a change; no map is fine", function() reset(); visit(1, nil, nil, nil, { { id = 7, price = 500 } }); visit(1, nil, nil, nil, { { id = 7, price = 450 } }, "Alt"); eq(#v(1).changes, 0); eq(#v(1).places, 1) end)
	test("atlas log: the same item in two batch sizes is no change", function() reset(); visit(1, 85, .5, .5, { { id = 1, price = 25, batch = 5 }, { id = 1, price = 5 } }); for _ = 1, 3 do M.Fire("MERCHANT_UPDATE") end; eq(#v(1).changes, 0); eq(v(1).items[1].batch, 5) end)
	test("vendor log: looks are learned at the vendor, and later for old entries", function()
		reset(); visit(3364, 85, .5, .5); M.Wait(1); eq(v(3364).display, 501); visit(77, 85, .5, .5); M.Wait(4); eq(v(77).display, nil); visit(88, 85, .5, .5); M.cached[77] = 702; win:SetTab("atlas"); M.Wait(3); eq(v(77).display, 702)
	end)
	if ns.HasTab and ns:HasTab("atlas") then dofile("tests/atlastab.lua")(M, ns, test, eq, open, item, visit, reset) end
	reset()
end
