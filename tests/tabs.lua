-- lua5.1 tests/tabs.lua from a folder that holds Forvender/ and tests/
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
local ns = M.Load("Forvender")
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local win = ns.window
geterrorhandler = function() return error end
local fresh = CopyTable({ bags = M.bags, gear = M.gear, bagGear = M.bagGear })
local function open(key)
	if win:IsShown() then win:Hide() end; M.Wait(6)
	local c = CopyTable(fresh); M.bags = c.bags; M.gear = c.gear; M.bagGear = c.bagGear; M.buyback = {}; M.money = 252702; M.guild = nil; M.refuse = nil; M.noRepairMode = nil
	ForvenderLog = nil; ns.db.junkMarks = {}; ns.db.junkSafe = true; ns.db.junkAutoSell = false; ns.db.autoRepair = "off"; ns.db.anyway = nil; ns.db.seenDoing = {}; M.loaded = {}
	M.calls, M.chat = {}, {}; M.Talk(); if key then win:SetTab(key) end; M.Tick(.02)
end
local function item() local i = ns:GetFocusedItem(); return i and i.name end
local function to(n) for _ = 1, 60 do if item() == n then return end M.Press("RIGHT") end error("no " .. n) end
local function calls() return table.concat(M.calls, " ") end
local function entries() return ForvenderLog and ForvenderLog.entries or {} end

test("service: worn gear, summary, worst bag item first", function()
	open("service"); local worn, bags = ns.Service.Read(); eq(#worn, 4); eq(#bags, 2); eq(bags[1].name, "Cloak of Dusk")
	local s = ns.Service.Summary(worn); eq(s.damaged, 3); eq(s.broken, 1); eq(s.lowest.place, "Legs"); assert(s.share > .6 and s.share < .63)
end)
test("service: A repairs the focused worn item only", function() open("service"); eq(item(), "Gleaming Claymore"); M.Press("A"); eq(calls(), "fix:1"); M.Wait(1); eq(M.gear[1][2], 40); eq(M.gear[7][2], 0); eq(InRepairMode(), false); eq(#entries(), 1); eq(entries()[1].cost, 280); eq(entries()[1].name, "Repaired Gleaming Claymore") end)
test("service: A repairs a bag item, a whole item does nothing", function() open("service"); to("Cloak of Dusk"); M.Press("A"); eq(calls(), "fix:0:4"); M.Wait(1); M.Press("A"); eq(#M.calls, 1) end)
test("service: no repair mode means nothing is picked up", function() open("service"); M.noRepairMode = true; M.Press("A"); eq(calls(), "") end)
test("service: a vendor that can't repair", function() open("service"); M.canRepair = false; win:Refresh(); M.Press("A"); M.Press("Y"); eq(calls(), ""); eq(win.confirmSlot:IsShown(), false); M.canRepair = true end)
test("service: down to the buttons, guild repair asks", function()
	open("service"); M.guild = true; win:Refresh(); for _ = 1, 4 do M.Press("DOWN") end; M.Press("RIGHT"); M.Press("A"); eq(calls(), ""); eq(win.confirmSlot:IsShown(), true); M.Press("A"); eq(calls(), "repair:true"); M.Wait(1)
	eq(entries()[1].guild, true); eq(ForvenderLog.session.repairs, 0); M.Press("UP"); assert(item())
end)
test("service: Y repairs everything, logged once", function() open("service"); M.Press("Y"); M.Press("A"); M.Wait(1); eq(calls(), "repair:false"); eq(#entries(), 1); eq(entries()[1].cost, 280 + 400 + 20 + 300); eq(ForvenderLog.session.repairs, 1000) end)
test("junk: greys are junk; A keeps one and takes it back", function()
	open("junk"); eq(item(), "Broken Fang"); M.Press("A"); eq(ns.db.junkMarks[24], false); eq(select(2, ns.Junk:Ready()), 1); to("Broken Fang"); M.Press("A"); eq(next(ns.db.junkMarks), nil)
end)
test("junk: marking a common item sells it with the junk; quest item stays", function()
	open("junk"); to("Mutton Chop"); M.Press("A"); M.Press("X"); eq(calls(), ""); M.Press("A"); M.Wait(3)
	eq(M.bags[1][2], nil); eq(M.bags[0][1], nil); assert(M.bags[0][3]); assert(M.bags[0][4]); eq(#M.buyback, 3); eq(#entries(), 3); assert(M.chat[#M.chat]:find("sold 3 junk items"))
end)
test("junk: marking a rare item asks", function() open("junk"); to("Cloak of Dusk"); M.Press("A"); eq(ns.db.junkMarks[15], nil); M.Press("B"); eq(ns.db.junkMarks[15], nil); M.Press("A"); M.Press("A"); eq(ns.db.junkMarks[15], true) end)
test("junk: safe mode sells 12, the next pass sells the rest", function()
	open("junk"); for s = 1, 12 do M.bags[1][s] = { id = 24, n = 1 } end; win:Refresh(); M.Press("X"); M.Press("A"); M.Wait(4); eq(#M.buyback, 12); eq(select(2, ns.Junk:Ready()), 2); M.Press("X"); M.Press("A"); M.Wait(3); eq(select(2, ns.Junk:Ready()), 0)
end)
test("junk: safe mode off sells everything", function() open("junk"); ns.db.junkSafe = false; for s = 1, 12 do M.bags[1][s] = { id = 24, n = 1 } end; M.Press("X"); M.Press("A"); M.Wait(4); eq(#M.buyback, 14) end)
test("junk: left column toggles, all off by default", function()
	eq(ns.defaults.junkAutoSell, false); eq(ns.defaults.autoRepair, "off")
	open("junk"); M.Press("LEFT"); eq(ns:GetFocusedItem(), nil); M.Press("DOWN"); M.Press("A"); eq(ns.db.junkSafe, false); M.Press("DOWN"); M.Press("A"); eq(ns.db.junkAutoSell, true); M.Press("RIGHT"); assert(item())
end)
test("repair: the switch is on this tab", function() open("service"); for _ = 1, 4 do M.Press("DOWN") end; M.Press("RIGHT"); M.Press("RIGHT"); M.Press("A"); eq(ns.db.autoRepair, "own"); M.Press("A"); eq(ns.db.autoRepair, "guild"); M.Press("A"); eq(ns.db.autoRepair, "off") end)
local function other(on) M.loaded = { Polestar = true }; Polestar = { QoL = { On = function(k) return on[k] or false end } } end
test("others: a switched on addon turns ours off, by name; broken ones are ignored", function()
	open(); ns.db.junkAutoSell = true; ns.db.autoRepair = "own"; eq(ns.Options:Value("junkAutoSell"), true); other({ sellJunk = true }); eq(ns.Others:Handles("sellJunk"), "Polestar"); eq(ns.Options:Value("junkAutoSell"), false); eq(ns.Options:Value("autoRepair"), "own")
	Polestar = 5; eq(ns.Others:Handles("sellJunk"), nil); M.loaded = { ControllerForever = true, ForeverProfiteer = true, Baganator = true }; eq(ns.Others:Handles("repair"), nil); eq(ns.Others:Handles("bags"), nil)
	BAGANATOR_CURRENT_PROFILE = "DEFAULT"; BAGANATOR_CONFIG = { Profiles = { DEFAULT = { auto_open = { merchant = true } } } }; eq(ns.Others:Handles("bags"), "Baganator")
end)
test("others: turned on by hand stays on, and off again clears that", function()
	open("junk"); other({ sellJunk = true, autoRepair = true }); win:Refresh(); M.Press("LEFT"); M.Press("DOWN"); M.Press("DOWN"); M.Press("A"); eq(ns.Options:Value("junkAutoSell"), true); M.Press("A"); eq(ns.Options:Value("junkAutoSell"), false); eq(ns.db.anyway.junkAutoSell, nil)
end)
test("others: ours stays quiet while the other one is on", function() open(); win:Hide(); M.Wait(1); M.calls = {}; ns.db.junkAutoSell = true; ns.db.autoRepair = "own"; other({ sellJunk = true, autoRepair = true }); M.Talk(); M.Wait(4); eq(calls(), "") end)
test("others: an unknown addon seen doing it is remembered, and forgotten when it stops", function()
	open(); win:Hide(); M.Wait(7); M.loaded = { Mystery = true }; M.titles = { Mystery = "|cff8f7cffMystery|r Seller" }; M.vendor = true
	M.As("Mystery", function() C_Container.UseContainerItem(0, 1); RepairAllItems(false) end); M.Fire("MERCHANT_SHOW"); M.Talk(); M.Wait(1)
	eq(ns.Others:Handles("sellJunk"), "Mystery Seller"); eq(ns.Others:Handles("repair"), "Mystery Seller"); eq(#entries(), 2, "history sees it too"); M.Wait(7); eq(ns.Others:Handles("sellJunk"), "Mystery Seller")
	win:Hide(); M.Wait(1); M.Fire("MERCHANT_SHOW"); M.Talk(); M.Fire("MERCHANT_SHOW"); M.Wait(7); eq(ns.Others:Handles("sellJunk"), nil); eq(ns.Others:Handles("repair"), "Mystery Seller", "nothing to repair says nothing")
	M.loaded = {}; eq(ns.Others:Handles("repair"), nil)
end)
test("others: our own sales and your later clicks do not count", function() open("sell"); to("Broken Fang"); M.Press("A"); eq(next(ns.db.seenDoing), nil); M.Wait(4); M.loaded = { BagThing = true }; M.As("BagThing", function() C_Container.UseContainerItem(0, 2) end); eq(next(ns.db.seenDoing), nil) end)
test("junk: nothing happens by itself by default", function() open(); M.Wait(3); eq(calls(), "") end)
test("junk: auto sell then auto repair", function() open(); win:Hide(); M.Wait(1); M.calls = {}; ns.db.junkAutoSell = true; ns.db.autoRepair = "guild"; M.Talk(); M.Wait(4); eq(#M.buyback, 2); eq(calls(), "sell:24 sell:25 repair:false") end)
test("junk: leaving mid sale stops it", function() open("junk"); ns.db.junkSafe = false; for s = 1, 12 do M.bags[1][s] = { id = 24, n = 1 } end; M.Press("X"); M.Press("A"); win:Hide(); M.Wait(3); assert(#M.buyback <= 4); eq(ns.Junk:IsSelling(), false) end)
test("junk: the Sell tab uses the same rules", function() open("sell"); ns.db.junkMarks[4] = true; win:Refresh(); to("Mutton Chop"); eq(ns:GetFocusedItem().category, "junk"); M.Press("X"); eq(win.confirmSlot:IsShown(), true); M.Press("B") end)
test("history: ten single buys are one entry", function() open(); for _ = 1, 10 do M.Press("X"); M.Wait(.3) end; M.Wait(1); eq(#entries(), 1); eq(entries()[1].count, 50); eq(entries()[1].cost, 250); eq(ForvenderLog.session.spent, 250) end)
test("history: a bulk order is one entry", function() open(); M.Press("A"); for _ = 1, 4 do M.Press("UP") end; M.Press("A"); M.Wait(4); eq(#entries(), 1); eq(entries()[1].count, 80); eq(entries()[1].cost, 400) end)
test("history: a refused purchase is not logged", function() open(); M.refuse = true; M.Press("X"); M.Wait(7); eq(#entries(), 0) end)
test("history: sell and buy back", function() open("sell"); to("Mutton Chop"); M.Press("A"); M.Wait(1); eq(entries()[1].type, "sell"); eq(entries()[1].cost, 175); win:SetTab("buyback"); M.Press("A"); M.Wait(1); eq(#entries(), 2); eq(entries()[2].type, "buyback"); eq(ForvenderLog.session.spent, ForvenderLog.session.earned) end)
test("history: two visits are two entries", function() open(); M.Press("X"); M.Wait(1); win:Hide(); M.Wait(2); M.Talk(); M.Press("X"); M.Wait(1); eq(#entries(), 2) end)
test("history: pages, filters, clear asks", function()
	open(); for i = 1, 23 do ns.History:Add({ type = i % 2 == 0 and "sell" or "buy", name = "Thing " .. i, count = 1, cost = i, itemID = 7, icon = 7 }) end
	win:SetTab("history"); for _ = 1, 20 do M.Press("DOWN") end; for _ = 1, 30 do M.Press("RIGHT") end; M.Press("RB"); M.Press("RB"); M.Press("LB"); M.Press("LB"); M.Press("LB")
	M.Press("Y"); eq(#entries(), 23); M.Press("B"); eq(#entries(), 23); eq(win:IsShown(), true); M.Press("Y"); M.Press("A"); eq(#entries(), 0)
end)
test("history: broken saved data is replaced, 500 kept", function() open(); ForvenderLog = "x"; for i = 1, 520 do ns.History:Add({ type = "buy", name = "T" .. i, count = 1, cost = 1 }) end; eq(#entries(), 500); eq(entries()[1].name, "T21") end)
test("every tab stays inside the window with no overlapping buttons", function()
	for _, details in ipairs({ "panel", "tooltip" }) do ns.db.details = details
	for _, mode in ipairs({ "service", "junk", "history", "atlas" }) do if ns:HasTab(mode) then open(mode); if mode == "history" then for i = 1, 23 do ns.History:Add({ type = "buy", name = "Thing " .. i, count = 1, cost = i }) end; win:Refresh() end
		local wl, wb, ww, wh = win:Rect(); local boxes = {}
		for _, f in ipairs(M.regions) do if f.kind == "Button" and f ~= ForvenderMinimapButton and f:IsVisible() then local l, b, w, h = f:Rect()
			assert(l >= wl - .01 and b >= wb - .01 and l + w <= wl + ww + .01 and b + h <= wb + wh + .01, mode .. " button leaves the window")
			for _, o in ipairs(boxes) do assert(l >= o[1] + o[3] - .01 or o[1] >= l + w - .01 or b >= o[2] + o[4] - .01 or o[2] >= b + h - .01, mode .. " overlap " .. l .. "," .. b .. " " .. w .. "x" .. h .. " / " .. table.concat(o, ",")) end
			boxes[#boxes + 1] = { l, b, w, h } end end end end end
	ns.db.details = "panel"
end)
test("empty bags and no gear", function() open("service"); M.gear = {}; M.bags = { [0] = { size = 16 } }; win:Refresh(); for _, k in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "A", "X", "Y" }) do M.Press(k) end; win:SetTab("junk"); for _, k in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "A", "X" }) do M.Press(k) end; M.Press("B"); if win:IsShown() then M.Press("B") end; eq(win:IsShown(), false) end)
if ns.AtlasLog then dofile("tests/atlas.lua")(M, ns, test, eq, open, item) end
print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
