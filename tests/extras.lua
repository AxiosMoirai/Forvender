-- lua5.1 tests/extras.lua   (from the project folder): other currencies, refunds, the gear filter, dragging, and Controller
-- Forever's bags in both layouts.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
Enum.ItemTryOnReason = { Success = 0 }
-- Item 14 costs 30 badges (a currency) and 2 marks (an item, 26). Items 13 and 26 in the bags were bought with them.
local badge = "|cffffffff|Hcurrency:61:0|h[Badge]|h|r"
local COST = { { 901, 30, badge, "Badge" }, { 902, 2, "|cffffffff|Hitem:26|h[Quest Letter]|h|r" } }
M.badges = 12; M.currencies = { 61 }
local real = C_MerchantFrame.GetItemInfo
C_MerchantFrame.GetItemInfo = function(i) local x = real(i); x.hasExtendedCost = M.stock[i].id == 14; return x end
function GetMerchantItemCostInfo(i) return M.stock[i].id == 14 and #COST or 0 end
function GetMerchantItemCostItem(i, n) return unpack(COST[n]) end
C_CurrencyInfo.GetCurrencyInfo = function(id) return { name = id == 61 and "Badge" or "Token " .. id, iconFileID = 901, quantity = id == 61 and M.badges or 100 + id } end
M.refunds = {}
C_Container.GetContainerItemPurchaseInfo = function(b, s, worn) assert(worn == false); return M.refunds[b .. ":" .. s] end
C_Container.GetContainerItemPurchaseItem = function() return { iconFileID = 902, itemCount = 2, hyperlink = "|Hitem:26|h[Quest Letter]|h" } end
C_Container.GetContainerItemPurchaseCurrency = function() return { iconFileID = 901, currencyCount = 30, name = "Badge" } end
C_Container.ContainerRefundItemPurchase = function(b, s, worn) assert(worn == false); table.insert(M.calls, "refund:" .. M.bags[b][s].id); M.bags[b][s] = nil; M.refunds[b .. ":" .. s] = nil; M.Fire("BAG_UPDATE_DELAYED") end
local ns = M.Load("Forvender")
local win = ns.window
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local bags = CopyTable(M.bags)
local function open(tab) if win:IsShown() then win:Hide() end; M.Wait(6); M.held = nil; M.bags, M.buyback, M.errors, M.refunds = CopyTable(bags), {}, {}, {}; M.loaded = {}; ns.db.junkMarks = {}; ns.db.allClasses = false; ForvenderLog = nil; M.money = 252702; M.calls = {}; M.Talk(); win:SetTab(tab or "buy") end
local function item() local i = ns:GetFocusedItem(); return i and i.name end
local function to(n) for _ = 1, 60 do if item() == n then return end M.Press("RIGHT") end error("no " .. n) end
local function text(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(t, 1, true) then return f end end end
local function calls() return table.concat(M.calls, " ") end
local function label(k) for _, h in ipairs(ns.Hints.default()) do if h[1] == k then return h[2] end end end
local function catcher() local f = text("Drop it "); return f and f.parent end
local function drop() local c = assert(catcher(), "nothing to drop on"); c.scripts.OnReceiveDrag(c) end
local function tile(n) for _, f in ipairs(M.regions) do if f.slot and f.slot.item and f.slot.item.name == n and f:IsVisible() then return f end end end
local function drag(n) local t = tile(n); t.scripts.OnDragStart(t) end
local PAID = { money = 0, itemCount = 1, refundSeconds = 7000, currencyCount = 1, hasEnchants = false }

test("top bar: currencies and token items, once each", function() open(); eq(#ns.Items.Currencies(), 2); local f = text("12 |T901"); assert(f and f.text:find("1 |T902", 1, true)); M.badges = 40; M.Fire("CURRENCY_DISPLAY_UPDATE"); M.Tick(.02); assert(text("40 |T901")); M.badges = 12 end)
test("top bar: none for a vendor that wants only money", function() local s, c = M.stock, M.currencies; M.stock, M.currencies = { s[1], s[2] }, {}; open(); eq(text("|T901"), nil); M.stock, M.currencies = s, c end)
test("top bar: many of them never reach the name or the money", function()
	local c = M.currencies; M.currencies = {}; for i = 1, 30 do M.currencies[i] = 61 + i end
	for _, details in ipairs({ "panel", "tooltip" }) do ns.db.details = details; open()
		local f, name = assert(text("+")), text("Zarena"); local l = f:Rect(); local nl, _, nw = name:Rect(); assert(nl + nw <= l + .5, details .. " overlap " .. nl + nw .. " " .. l) end
	ns.db.details = "panel"; M.currencies = c
end)
test("panel: what an item costs against what you have", function() open(); to("Ice Cold Milk"); eq(text("12 of 30"), nil); to("Heavy Leather Belt"); assert(text("12 of 30")); assert(text("1 of 2")) end)

test("refund: has its own category, says what comes back, A returns it", function()
	open(); M.refunds["1:1"] = PAID; win:SetTab("sell"); assert(text("Refundable")); to("Gleaming Claymore"); eq(label("A"), "Refund..."); assert(text("Can be refunded")); M.Press("A"); eq(calls(), "")
	assert(text("2 |T902:14:14|t Quest Letter, 30 |T901:14:14|t Badge")); M.Press("A"); eq(calls(), "refund:13"); M.Wait(1); eq(text("Refundable"), nil)
end)
test("refund: B keeps it, X sells it instead", function() open(); M.refunds["1:1"] = PAID; win:SetTab("sell"); to("Gleaming Claymore"); M.Press("A"); M.Press("B"); eq(calls(), ""); M.Press("A"); M.Press("X"); M.Wait(1); eq(calls(), "sell:13") end)
test("refund: also for things without a price, which can't be sold", function() open(); M.refunds["0:3"] = PAID; win:SetTab("sell"); to("Quest Letter"); M.Press("A"); M.Press("X"); eq(calls(), ""); M.Press("A"); eq(calls(), "refund:26"); for _, i in ipairs(ns.Items.Sell()) do assert(i.itemID ~= 26) end end)
test("refund: warns about enchants", function() open(); local p = CopyTable(PAID); p.hasEnchants = true; M.refunds["1:1"] = p; win:SetTab("sell"); to("Gleaming Claymore"); M.Press("A"); assert(text("enchants")) end)
test("refund: a favorite stays", function() open(); M.refunds["1:1"] = PAID; M.loaded = { ControllerForever = true }; ControllerForeverDB = {}; ControllerForever = { ItemFavorites = { isOn = function(id) return id == 13 end } }; win:SetTab("sell"); to("Gleaming Claymore"); M.Press("A"); assert(text("is a favorite")); M.Press("A"); M.Press("B"); eq(calls(), "") end)
test("refund: never part of selling junk", function() open(); M.refunds["0:1"] = PAID; win:SetTab("sell"); M.Press("X"); M.Press("A"); M.Wait(2); eq(calls(), "sell:25") end)

test("gear filter: specializations from the game, then Binds on Equip and every class", function()
	M.specs = { "Balance", "Feral" }; open(); M.Press("LS"); assert(text("Show gear for")); for _ = 1, 2 do M.Press("DOWN") end; if not text("Druid") then error("no class") end
	for _ = 1, 9 do if M.filter ~= 2 then break end M.Press("RIGHT"); if M.filter == 2 then M.Press("LEFT"); M.Press("DOWN") end end
	eq(M.filter, 5); assert(text("Balance")); M.Press("RIGHT"); eq(M.filter, 6); M.Press("RIGHT"); eq(M.filter, 3); assert(text("Binds when equipped")); M.Press("RIGHT"); eq(M.filter, 1); M.Press("LEFT"); M.Press("B"); assert(text("Filtered"))
	M.Press("LS"); M.Press("X"); eq(M.filter, 2); M.Press("B"); eq(text("Filtered"), nil); SetMerchantFilter(3); open(); eq(M.filter, 2)
end)
test("gear filter: no specializations, or switched off by the game", function() M.specs = nil; open(); M.Press("LS"); assert(text("Show gear for")); M.Press("B"); M.noFilter = true; M.Press("LS"); eq(text("Show gear for"), nil); M.noFilter = nil end)
test("gear filter: the vendor log doesn't take it for a change in the shop", function()
	open(); win:Hide(); M.Wait(6); ns.db.allClasses = true; M.calls = {}; M.Talk(); win:Hide(); M.Wait(6); M.Talk(); eq(M.filter, 1); local _, v = ns.AtlasLog:Current(); local before = #v.changes
	SetMerchantFilter(3); local s = M.stock; M.stock = { s[1], s[2] }; M.Fire("MERCHANT_UPDATE"); M.Tick(.02); win:Refresh(); eq(#v.changes, before); M.stock = s; M.Fire("MERCHANT_UPDATE"); M.Tick(.02); eq(#v.changes, before)
end)

test("drag to buy: picks it up, the bags do the rest, History has it", function()
	open(); drag("Ice Cold Milk"); eq(M.held[1], "merchant"); assert(text("Drop it in your bags")); M.held = nil; M.Fire("CURSOR_CHANGED"); eq(catcher(), nil); M.bags[0][9] = { id = 2, n = 5 }; M.Wait(1)
	local e = ForvenderLog.entries[1]; eq(e.name, "Ice Cold Milk"); eq(e.count, 5); eq(e.cost, 125); eq(#ForvenderLog.entries, 1)
end)
test("drag to buy: dropped back on our window buys nothing", function() open(); drag("Ice Cold Milk"); drop(); eq(M.held, nil); eq(catcher(), nil); eq(calls(), ""); M.Wait(6); eq(ForvenderLog and #ForvenderLog.entries or 0, 0) end)
test("drag to buy: tokens and high prices ask first", function() open(); drag("Heavy Leather Belt"); eq(M.held, nil); eq(win.pickerSlot:IsShown(), true); M.Press("B"); M.money = 1e6; win:Refresh(); drag("Cloak of Dusk"); eq(M.held, nil); eq(win.pickerSlot:IsShown(), true) end)
test("drag to buy: not what you can't pay for", function() open(); M.money = 3; win:Refresh(); drag("Ice Cold Milk"); eq(M.held, nil); eq(#M.errors, 1) end)
test("closing the window puts it back", function() open(); drag("Ice Cold Milk"); win:Hide(); eq(M.held, nil) end)

local function hold(b, s) M.Hold({ "item", b, s }) end
test("drop to sell: common sells at once, from any tab", function() for _, tab in ipairs({ "buy", "sell", "history" }) do open(tab); hold(1, 2); assert(text("Drop it here")); drop(); eq(calls(), "drop:4"); eq(catcher(), nil) end end)
test("drop to sell: part of a stack is logged as that part", function() open(); hold(1, 2); drop(); M.bags[1][2].n = 5; M.Fire("BAG_UPDATE_DELAYED"); M.Wait(1); local e = ForvenderLog.entries[1]; eq(e.count, 2); eq(e.cost, 50) end)
test("drop to sell: rare asks, and is back in the bags meanwhile", function() open(); hold(0, 4); drop(); eq(calls(), ""); eq(M.held, nil); assert(text("valuable")); M.Press("B"); eq(calls(), ""); hold(0, 4); drop(); M.Press("A"); M.Wait(1); eq(calls(), "sell:15") end)
test("drop to sell: favorites and kept items stay", function()
	open(); M.loaded = { ControllerForever = true }; ControllerForeverDB = {}; ControllerForever = { ItemFavorites = { isOn = function(id) return id == 4 end } }
	hold(1, 2); drop(); eq(calls(), ""); eq(M.held, nil); assert(text("is a favorite")); M.Press("A"); M.Press("B"); eq(calls(), "")
	ns.db.junkMarks[7] = false; hold(0, 5); drop(); eq(calls(), ""); eq(M.held, nil); assert(text("You are keeping")); M.Press("A"); M.Press("B"); eq(calls(), "")
end)
test("drop to sell: unreadable favorites ask", function() open(); M.loaded = { ControllerForever = true }; ControllerForeverDB = nil; hold(1, 2); drop(); eq(calls(), ""); assert(text("can't be read")) end)
test("drop to sell: refundable offers the refund", function() open(); M.refunds["1:1"] = PAID; hold(1, 1); drop(); eq(calls(), ""); assert(text("You get back")); M.Press("A"); eq(calls(), "refund:13") end)
test("drop to sell: no price, right click, worn things and other cursors", function()
	open(); hold(0, 3); drop(); eq(calls(), ""); eq(#M.errors, 1); eq(M.held, nil)
	hold(1, 2); local c = catcher(); c.scripts.OnClick(c, "RightButton"); eq(M.held, nil); eq(calls(), ""); hold(nil, nil); eq(catcher(), nil); M.Hold({ "spell" }); eq(catcher(), nil)
end)
test("drop on top of the picker closes it first", function() open(); M.Press("A"); eq(win.pickerSlot:IsShown(), true); hold(0, 4); drop(); eq(win.pickerSlot:IsShown(), false); assert(text("valuable")) end)
-- Controller Forever's bags, in short: Select acts only while their hints show it, and the simple layout leaves it out.
local f = CreateFrame("Frame", "CFBags", UIParent); f:SetSize(500, 700); f:SetPoint("RIGHT", UIParent, "RIGHT", -10, 0); f.shown = false
local cf = { frame = f, spec = {}, id = "bags" }
local function theirs(simple) f:Hide(); cf.open, cf.away, cf.moves, cf.busy, cf.ah = false, nil, 0, nil, nil; ControllerForever = nil; open(); cf.open = true; f:Show()
	ControllerForever = { Kit = { live = { bags = cf }, get = function() return 1 end, isOn = function() return true end, place = noop, legendHas = function(i, k) return not simple and ControllerForever.Inv.selectVisit(i) ~= nil end },
		Inv = { WHERE = {}, visit = function(i) if i.stuck then return false end; i.away = "visit"; i.moves = i.moves + 1 end, comeBack = function() cf.away = nil end, selectVisit = function(i) if i.away or i.busy then return nil end return i.ah or "vendor" end } }
	M.Tick(.02); M.Tick(.3) end
local function select() -- a press goes to frames first, then to their key bindings
	local took = M.Press("VIEW"); if not took and not cf.away and ControllerForever.Kit.legendHas(cf, "SELECT") then ControllerForever.Inv.visit(cf) end; M.Tick(.02); return took end
for _, simple in ipairs({ false, true }) do
	local mode = simple and " (simple)" or " (full)"
	test("Select goes there and back five times" .. mode, function()
		theirs(simple); eq(cf.away, "visit"); eq(cf.moves, 1)
		for n = 1, 5 do eq(select(), true); eq(cf.away, nil); eq(M.Press("RIGHT"), false, "the bags have the controller"); eq(select(), simple); eq(cf.away, "visit"); eq(cf.moves, n + 1, "one step per press"); eq(M.Press("RIGHT"), true, "ours again") end
	end)
	test("Select stays theirs while they are busy" .. mode, function() theirs(simple); select(); cf.busy = true; eq(M.Press("VIEW"), false); eq(cf.away, nil); eq(M.Press("RIGHT"), false); cf.busy = nil; cf.ah = "ah"; eq(M.Press("VIEW"), false); cf.ah = nil; select(); eq(cf.away, "visit") end)
	local function basket() for _, r in ipairs(M.regions) do if r.scripts.OnReceiveDrag and r.parent == UIParent and r:IsVisible() then return r end end end
	test("drag onto their bags buys once, wherever it lands" .. mode, function()
		theirs(simple); eq(basket(), nil); drag("Ice Cold Milk"); local b = basket(); local x, y, w, h = b:Rect(); local X, Y, W, H = f:Rect(); eq(x, X); eq(y, Y); eq(w, W); eq(h, H); assert(text("to buy it for"))
		b.scripts.OnReceiveDrag(b); eq(M.held, nil); eq(basket(), nil); M.Wait(2); eq(calls(), "buy:2:5"); eq(#ForvenderLog.entries, 1)
	end)
	test("drag onto their bags: put back, sold out, closed, selling" .. mode, function()
		theirs(simple); drag("Ice Cold Milk"); local b = basket(); b.scripts.OnClick(b, "RightButton"); eq(M.held, nil); eq(calls(), ""); eq(basket(), nil)
		drag("Ice Cold Milk"); drop(); eq(calls(), ""); eq(basket(), nil)
		drag("Ice Cold Milk"); local id = GetMerchantItemID; GetMerchantItemID = function() return 99 end; b.scripts.OnReceiveDrag(b); GetMerchantItemID = id; M.Wait(2); eq(calls(), "")
		drag("Ice Cold Milk"); f:Hide(); M.Tick(.02); eq(basket(), nil); f:Show(); M.held = nil; M.Fire("CURSOR_CHANGED"); hold(1, 2); eq(basket(), nil); drop(); eq(calls(), "drop:4")
	end)
end
test("Select: bags that don't let go keep the controller", function() theirs(true); select(); cf.stuck = true; select(); eq(M.Press("RIGHT"), false); cf.stuck = nil end)
win:Hide(); f:Hide(); ControllerForever = nil
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
