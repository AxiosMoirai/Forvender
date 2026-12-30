return function(M, ns, mode, press)
	local all = M.stock
	local function pick(...) local out = {}; for _, i in ipairs({ ... }) do out[#out + 1] = all[i] end return out end
	M.names = { [1] = "Borya", [2] = "Darah", [3] = "Kaja", [4] = "Shimra", [5] = "Beneris", [6] = "Jim'bek" }
	local silk = { id = 7, price = 475 }
	for i = 1, 6 do M.looks[i] = 100 + i end; M.looks[3] = nil
	local trips = { { 6, 10, .496, .295, "The Barrens", "The Crossroads", all }, { 5, 10, .497, .298, "The Barrens", "The Crossroads", pick(1, 2, 3, 4, 5) }, { 3, 85, .523, .622, "Orgrimmar", "Valley of Strength", pick(16, 17) },
		{ 2, 85, .636, .503, "Orgrimmar", "The Drag", { silk, all[8], all[9] } }, { 1, 85, .632, .511, "Orgrimmar", "The Drag", pick(7, 8, 9, 10, 11, 18, 21) }, { 1, 85, .632, .511, "Orgrimmar", "The Drag", { { id = 7, price = 525 }, all[8], all[9], all[10], all[11], all[18], all[19], all[21], all[20] } }, { 4, 85, .48, .802, "Orgrimmar", "Valley of Strength", pick(1, 2) } }
	for i, t in ipairs(trips) do ns.window:Hide(); M.clock = M.clock + 40000; M.npc, M.map, M.x, M.y, M.zone, M.area, M.stock = unpack(t); M.Talk(); M.Wait(1) end
	ns.window:SetTab("atlas"); press("RIGHT")
	if mode == "atlas-vendor" then press("A RIGHT") elseif mode == "atlas-items" then press("X RIGHT RIGHT") elseif mode == "atlas-sellers" then press("X"); for _ = 1, 40 do local i = ns:GetFocusedItem(); if i.itemID == 7 then break end; press("RIGHT") end; press("A") elseif mode == "atlas-changes" then press("A Y") end
end
