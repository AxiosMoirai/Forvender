-- lua5.1 tests/favorites.lua   (from the project folder): Controller Forever's favorites are never sold, and the game's
-- bar of button hints keeps its size while our window covers the game's.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); require("profiteermock")(M)
M.loaded.ControllerForever = true
local favorites, readable = {}, true
ControllerForeverDB = { itemFavorites = favorites }
ControllerForever = { ItemFavorites = { isOn = function(id) assert(readable, "not now"); return favorites[id] == true end, toggle = function(id) favorites[id] = not favorites[id] or nil end } }
-- The game's bar: its width comes from texts measured at the scale it has then, and is only measured on a refresh.
local function Legend() local l = CreateFrame("Frame", nil, MerchantFrame); rawset(l, "promptContainerFrame", CreateFrame("Frame", nil, l)); rawset(l, "GetWidth", function(s) return s.w end); return l end
local function Measure(l) l:SetWidth(l:GetEffectiveScale() < .1 and 200 / l:GetEffectiveScale() or 200) end
local legend = Legend(); rawset(MerchantFrame, "footer", { inputLegend = legend }); Measure(legend)
local ns = M.Load("Forvender")
local win, FP = ns.window, ForeverProfiteer
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local bags = CopyTable(M.bags)
local function open(tab, ...)
	if win:IsShown() then win:Hide() end; if MerchantFrame:IsShown() then MerchantFrame:Hide() end; M.Wait(3)
	M.bags, M.buyback = CopyTable(bags), {}; wipe(favorites); readable = true; for _, id in ipairs({ ... }) do favorites[id] = true end
	ns.db.junkMarks = {}; FP.rows = { 13, 4, 24 }; FP.marks = nil; M.calls, M.chat = {}, {}
	M.Fire("MERCHANT_SHOW"); M.Talk(); win:SetTab(tab or "sell"); M.Tick(.02)
end
local function text(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(t, 1, true) then return f end end end
local function item() local i = ns:GetFocusedItem(); return i and i.name end
local function to(n) for _ = 1, 60 do if item() == n then return end M.Press("RIGHT") end error("no " .. n) end
local function sold() M.Wait(4); local s = " " .. table.concat(M.calls, " ") .. " "; return function(id) return s:find(" sell:" .. id .. " ") ~= nil end end

test("one by one: says why, sells nothing", function()
	open("sell", 4); to("Mutton Chop"); assert(text("Favorite, never sold")); M.Press("A"); assert(text("is a favorite")); eq(sold()(4), false); M.Press("A"); eq(sold()(4), false); M.Press("B"); eq(win:IsShown(), true); eq(text("is a favorite"), nil)
end)
test("any other item still sells", function() open("sell", 24); to("Mutton Chop"); M.Press("A"); eq(sold()(4), true) end)
test("the star shows on favorites only", function()
	open("sell", 4); local n = 0; for _, f in ipairs(M.regions) do if f.tex == "atlas:PetJournal-FavoritesIcon" and f:IsVisible() then n = n + 1; eq(f.parent.slot.item.itemID, 4) end end; eq(n, 1)
end)
test("junk: grey favorite and marked favorite stay, by hand and by itself", function()
	open("junk", 24, 4); ns.db.junkMarks[4] = true; win:Refresh(); eq(select(2, ns.Junk:Ready()), 1); M.Press("X"); M.Press("A"); local s = sold(); eq(s(24), false); eq(s(4), false); eq(s(25), true)
	open("sell", 24); ns.Junk:Sell(); s = sold(); eq(s(24), false); eq(s(25), true)
end)
test("junk: marking a favorite is refused with the reason", function() open("junk", 4); to("Mutton Chop"); M.Press("A"); assert(text("is a favorite")); eq(ns.db.junkMarks[4], nil) end)
test("a favorite made in the middle of a sale stays", function()
	open("junk"); for i = 1, 8 do M.bags[1][i] = { id = 24, n = 1 } end; M.bags[1].size = 16; win:Refresh(); M.Press("X"); M.Press("A"); ControllerForever.ItemFavorites.toggle(24); M.Wait(3)
	local left = 0; for i = 1, 8 do left = left + (M.bags[1][i] and 1 or 0) end; assert(left >= 4, left)
end)
test("vendor-best: off the list before that addon sells", function()
	open("sell", 13); eq(ns.Profiteer:Best(ns.Items.Sell()).count, 2); M.Press("RB"); M.Press("X"); M.Press("A"); local s = sold(); eq(s(13), false); eq(s(4), true); eq(s(24), true); eq(next(FP.Selling.vbSkip), nil)
end)
test("that addon selling by itself while ours is open", function() open("sell", 13); FP.Selling:SellAllVendorBest(FP.rows, true); local s = sold(); eq(s(13), false); eq(s(4), true) end)
test("sell list", function() open("sell", 4); FP.marks = { 4, 13 }; FP.Merchant:SellList(false); local s = sold(); eq(s(4), false); eq(s(13), true) end)
test("nothing changes in that addon while ours is closed", function() open("sell", 13); win:Hide(); eq(FP.Selling.vbSkip[13], nil); eq(FP.Selling.SetItems()[13], nil) end)
test("unreadable: no bulk sale of any kind, and the reason", function()
	open("sell"); readable = false; win:Refresh(); eq(select(2, ns.Junk:Ready()), 0); eq(ns.Junk:Sell(), false); eq(text("Vendor-best"), nil); M.Press("X"); assert(text("can't be read right now")); M.Press("A"); M.Press("B")
	ns.Profiteer:AskSell(); assert(text("can't be read right now")); M.Press("B"); FP.marks = { 4, 13 }; FP.Merchant:SellList(false); FP.Selling:SellAllVendorBest(FP.rows, true); local s = sold(); for _, id in ipairs({ 4, 13, 24, 25 }) do eq(s(id), false) end
	win:SetTab("junk"); assert(text("Favorites unreadable")); win:SetTab("sell"); to("Mutton Chop"); M.Press("A"); assert(text("so this could be one")); eq(sold()(4), false); M.Press("A"); eq(sold()(4), true)
	win:Hide(); M.chat = {}; M.Fire("MERCHANT_SHOW"); M.Talk(); assert(M.chat[1]:find("can't read"))
end)
test("without its saved settings it counts as unreadable; without the addon all is as before", function()
	open("sell"); local db = ControllerForeverDB; ControllerForeverDB = nil; eq(ns.Favorites:CanRead(), false); ControllerForeverDB = db
	favorites[4] = true; M.loaded.ControllerForever = nil; eq(ns.Favorites:Is(4), false); M.loaded.ControllerForever = true
end)
test("a favorite made in the bags shows at once", function() open("sell"); eq(ns.Favorites:Is(4), false); ControllerForever.ItemFavorites.toggle(4); to("Mutton Chop"); assert(text("Favorite, never sold")) end)

test("the game's bar is measured at its real size under ours", function()
	open(); assert(MerchantFrame:GetScale() < .01); Measure(legend); eq(legend:GetWidth(), 200); eq(legend:IsVisible(), true); eq(MerchantFrame:GetAlpha(), 0)
	ns:SetEnabled(false); eq(legend:GetWidth(), 200); eq(legend.ownScale, false); eq(legend:GetScale(), 1); eq(legend:GetEffectiveScale(), MerchantFrame:GetEffectiveScale()); eq(legend:GetAlpha(), 1); ns:SetEnabled(true)
end)
test("the game's other bar hides until it is measured again", function()
	open(); local other = Legend(); Measure(other); assert(other:GetWidth() > 10000); ns:SetEnabled(false); eq(other:GetAlpha(), 0); M.Tick(2); eq(other:GetAlpha(), 0); Measure(other); M.Tick(.02); eq(other:GetAlpha(), 1); eq(legend:GetAlpha(), 1); ns:SetEnabled(true)
end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
