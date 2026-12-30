-- Sets up what each preview picture shows.
return function(M, ns, mode)
	local function press(keys) for k in keys:gmatch("%S+") do M.Press(k) end end
	if mode:find("history") then
		M.Talk()
		local log = { { "buy", 7, 80, 40000, 9000 }, { "buy", 1, 25, 125, 8900 }, { "repair", nil, 1, 1234, 8800 }, { "sell", 13, 1, 2400, 5000 }, { "sell", 25, 3, 45, 4900 }, { "sell", 24, 5, 30, 4890 },
			{ "buyback", 13, 1, 2400, 4800 }, { "buy", 16, 1000, 50, 900 }, { "repair", nil, 1, 880, 800, true }, { "buy", 8, 40, 400, 200 }, { "sell", 4, 7, 175, 100 } }
		ForvenderLog = nil
		for _, e in ipairs(log) do ns.History:Add({ type = e[1], itemID = e[2], name = e[2] and M.items[e[2]].name or "Repaired everything", link = e[2] and select(2, C_Item.GetItemInfo(e[2])), icon = e[2] or "x", count = e[3], cost = e[4], guild = e[6] }) end
		for i, e in ipairs(ForvenderLog.entries) do e.time = time() - log[i][5] end
		ns.window:SetTab("history"); press("RIGHT")
	elseif mode == "options" then M.loaded = { Polestar = true }; Polestar = { QoL = { On = function() return true end } }; M.Talk(); ns.Options:Open("auto"); press("DOWN")
	elseif mode == "service" then M.loaded = { Polestar = true }; Polestar = { QoL = { On = function() return true end } };  M.Talk(); ns.window:SetTab("service"); press("RIGHT")
	elseif mode == "junk" then M.loaded = { ControllerForever = true }; M.titles = { ControllerForever = "Controller Forever" }; ControllerForever = { QuestItem = { autoSellJunkOn = function() return true end } }; ns.db.junkMarks = { [4] = true }; M.Talk(); ns.window:SetTab("junk"); press("RIGHT RIGHT")
	elseif mode:find("atlas") then require("atlasscene")(M, ns, mode, press) end
	M.Tick(.02)
end
