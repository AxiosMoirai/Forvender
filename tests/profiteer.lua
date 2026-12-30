-- lua5.1 tests/profiteer.lua   (from the project folder): Forever Profiteer's buttons as part of our window.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); require("profiteermock")(M)
local ns = M.Load("Forvender")
local win, FP = ns.window, ForeverProfiteer
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local bags = CopyTable(M.bags)
local function talk() M.Fire("MERCHANT_SHOW"); M.Talk() end
local function open(tab)
	if win:IsShown() then win:Hide() end; if MerchantFrame:IsShown() then MerchantFrame:Hide() end; M.Wait(3)
	M.bags, M.buyback = CopyTable(bags), {}; FP.db = {}; wipe(FP.Selling.vbSkip); ns.db.junkMarks = {}; ns.db.sort = "vendor"
	FP.rows = { 13, 4, 24 }; if M.fp then M.fpSupplies:Hide(); M.fpList:Hide() end
	M.calls = {}; talk(); win:SetTab(tab or "sell"); M.Tick(.02)
end
local function text(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(t, 1, true) then return f end end end
local function item() local i = ns:GetFocusedItem(); return i and i.name end
local function calls() return table.concat(M.calls, " ") end
local function toBest() M.Press("RB") end
local function key(t) for _, h in ipairs(ns.Hints.default()) do if h[2] == t then return h[1] end end end

test("a category with exactly its items, its count and its total", function()
	open(); assert(text("Vendor-best")); toBest()
	eq(ns.Profiteer:Best(ns.Items.Sell()).count, 3); assert(text("Sells for "))
	local seen = {}; for _ = 1, 5 do seen[item()] = true; M.Press("RIGHT") end
	assert(seen["Gleaming Claymore"] and seen["Mutton Chop"] and seen["Broken Fang"]); eq(seen["Cloak of Dusk"], nil)
end)
test("not on the other tabs", function() open("buy"); eq(text("Vendor-best"), nil) end)
test("X asks, B sells nothing, A lets that addon sell", function()
	open(); toBest(); eq(key("Sell all"), "X"); eq(key("Sell junk"), nil); M.Press("X"); assert(text("Sell vendor-best?")); eq(calls(), "")
	M.Press("B"); eq(calls(), ""); eq(win:IsShown(), true); M.Press("X"); M.Press("A"); M.Wait(1); eq(calls(), "best:true sell:13 sell:4 sell:24"); M.Wait(1); eq(text("Vendor-best"), nil)
end)
test("one press on the category asks too; right goes to the items", function()
	open(); toBest(); M.Press("LEFT"); eq(key("Sell all"), "A"); M.Press("A"); assert(text("Sell vendor-best?")); M.Press("B"); eq(calls(), ""); M.Press("RIGHT"); assert(item())
end)
test("A keeps an item and puts it back, in its own list", function()
	open(); toBest(); local first, id = item(), ns:GetFocusedItem().itemID; eq(key("Keep this"), "A"); M.Press("A"); eq(FP.Selling.vbSkip[id], true); eq(item(), first); eq(key("Sell this too"), "A"); eq(calls(), "")
	M.Press("X"); M.Press("A"); M.Wait(1); assert(not calls():find("sell:" .. id .. "%f[%D]")); eq(FP.Selling.vbSkip[id], true)
	open(); toBest(); M.Press("A"); M.Press("A"); eq(next(FP.Selling.vbSkip), nil)
end)
test("the heading and the category count what would be sold, not what you keep", function()
	open(); toBest(); assert(text("VENDOR-BEST  3") or text("VENDOR-BEST 3"), "heading"); local function side() for _, r in ipairs(M.regions) do if r.kind == "Button" and r:IsVisible() and r.name and r.count and r.name.text == "Vendor-best" then return tostring(r.count.text) end end end
	eq(side(), "3"); M.Press("A"); eq(side(), "2"); assert(text("VENDOR-BEST  2") or text("VENDOR-BEST 2"), "heading"); assert(item(), "it stays in the list"); M.Press("X"); assert(text("2 stacks")); assert(text("than at the auction house")); M.Press("B"); M.Press("A"); eq(side(), "3")
end)
test("everything kept: nothing to sell, the items stay reachable", function()
	open(); toBest(); for _, id in ipairs(FP.rows) do FP.Selling.vbSkip[id] = true end; win:Refresh(); eq(key("Sell all"), nil); M.Press("X"); eq(calls(), ""); M.Press("LEFT"); eq(key("Choose"), "A"); M.Press("A"); assert(item()); eq(text("Sell vendor-best?"), nil)
end)
test("our rules: kept on the Junk tab, or refundable", function()
	open(); ns.db.junkMarks[24] = false; local own = FP.Selling.vbSkip
	local real = ns.Items.IsRefundable; ns.Items.IsRefundable = function(s) return s.bag == 1 and s.slot == 1 end; win:Refresh(); toBest()
	eq(ns.Profiteer:Best(ns.Items.Sell()).count, 1); M.Press("X"); M.Press("A"); M.Wait(1); eq(calls(), "best:true sell:4"); ns.Items.IsRefundable = real
	eq(FP.Selling.vbSkip, own); eq(next(own), nil)
end)
test("asks again when the bags changed meanwhile", function() open(); toBest(); M.Press("X"); FP.rows = { 13 }; M.Press("A"); eq(calls(), ""); assert(text("Sell vendor-best?")); M.Press("A"); M.Wait(1); eq(calls(), "best:true sell:13") end)
test("12 at a time, and says so", function() open(); for s = 1, 14 do M.bags[1][s] = { id = 4, n = 1 } end; M.bags[1].size = 14; win:Refresh(); toBest(); M.Press("X"); assert(text("12 stacks")); assert(text("more stay for the next time")); M.Press("A"); M.Wait(1); eq(#M.calls, 13) end)
test("its settings: no question, or switched off", function()
	open(); FP.db.vendorBestNoAsk = true; toBest(); M.Press("X"); assert(calls():find("^best:true")); open(); FP.db.merchantVendorBest = false; win:Refresh(); eq(text("Vendor-best"), nil)
end)
test("filters do not hide what would be sold", function() open(); ns.db.rarity = 2; win:Refresh(); toBest(); eq(#ns.Profiteer:Best(ns.Items.Sell()).items, 3); local n = {}; for _ = 1, 4 do n[item()] = 1; M.Press("RIGHT") end; assert(n["Broken Fang"]); ns.db.rarity = 0 end)
test("the floating buttons: gone in ours, back in the game's window, place untouched", function()
	open(); eq(M.fp:IsShown(), true); eq(M.fp:IsVisible(), false); eq(M.fp:GetFrameStrata(), "HIGH")
	ns:SetEnabled(false); eq(win:IsShown(), false); eq(M.fp:GetParent(), UIParent); eq(M.fp:IsVisible(), true); eq(M.fp:GetFrameStrata(), "HIGH")
	ns:SetEnabled(true); eq(win:IsShown(), true); eq(M.fp:IsVisible(), false)
	win:Hide(); eq(M.fp:GetParent(), UIParent); ns:SetEnabled(false); talk(); eq(M.fp:IsVisible(), true); MerchantFrame:Hide(); ns:SetEnabled(true)
end)
test("its two other buttons are rows that ask first", function()
	open("buy"); M.Wait(1); eq(text("Shopping list"), nil); M.fpSupplies:Show(); M.Wait(1); assert(text("Shopping list")); eq(text("Sell list"), nil)
	M.Press("LEFT"); for _ = 1, 20 do if key("Buy") then break end M.Press("DOWN") end; M.Press("A"); assert(text("for 5s")); eq(calls(), ""); M.Press("A"); eq(calls(), "supplies")
	win:SetTab("sell"); M.fpList:Show(); M.Wait(1); assert(text("Sell list")); eq(text("Shopping list"), nil)
	M.Press("LEFT"); for _ = 1, 20 do if key("Sell") then break end M.Press("DOWN") end; M.Press("A"); M.Press("A"); eq(calls(), "supplies selllist:false")
end)
test("every category and action fits in the column", function()
	for i, class in ipairs({ 0, 2, 4, 6, 7, 9, 1, 15 }) do M.Item(200 + i, "Thing " .. i, class, 1, 5) end
	for _, details in ipairs({ "panel", "tooltip" }) do
		ns.db.details = details; open(); for i = 1, 8 do M.bags[1][i] = { id = 200 + i, n = 1 } end; M.bags[1].size = 16; M.bags[1][9] = { id = 24, n = 1 }; M.bags[1][10] = { id = 4, n = 1 }; M.fpList:Show(); win:Refresh()
		local boxes = {}; for _, t in ipairs({ "All", "Vendor-best", "Use", "Weapons", "Armor", "Ammo", "Trade Goods", "Recipes", "Bags", "Other", "Junk", "Sell list", "WoW window", "Options" }) do
			local row; for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text == t and f.parent.icon and f.parent.glow then row = f.parent end end; assert(row, "no row " .. t)
			local _, b, _, h = row:Rect(); for _, o in ipairs(boxes) do assert(b + h <= o[1] + .01, t .. " overlaps in " .. details) end; boxes[#boxes + 1] = { b } end
	end
	ns.db.details = "panel"
end)
test("an update that breaks it gives its buttons back", function()
	open(); local real, errors = FP.Selling.VendorBestList, 0; geterrorhandler = function() return function() errors = errors + 1 end end
	FP.Selling.VendorBestList = function() error("changed") end; win:Refresh(); eq(errors, 1); eq(text("Vendor-best"), nil); eq(M.fp:IsVisible(), true); assert(item()); win:Refresh(); eq(errors, 1); FP.Selling.VendorBestList = real
end)
test("without what we call, nothing shows and nothing is hidden", function()
	FP.Selling.Stacks = nil; ns.Profiteer:Connect(); open(); eq(text("Vendor-best"), nil); eq(M.fp:IsVisible(), true)
	ForeverProfiteer = nil; M.loaded = {}; ns.Profiteer:Connect(); win:Refresh(); eq(text("Vendor-best"), nil)
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
