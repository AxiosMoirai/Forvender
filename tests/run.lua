-- lua5.1 tests/run.lua   (from the project folder)
package.path = "tests/?.lua;" .. package.path
local M = require("mock")
M.World(); require("tabsmock")(M)
local press = M.Press; M.Press = function(...) local took = press(...); M.Tick(.1); M.Tick(.1); return took end -- time for the server to answer
local win
local GAMEICONS = require("gameicons")
local log, plain = {}, {}
local function Fake(ns, key, order, extra)
	local t = { key = key, name = key, order = order, Build = function(_, page) plain[key] = page end, Refresh = function() log[#log + 1] = key .. " refresh" end,
		OnButton = function(_, k) log[#log + 1] = key .. " " .. k; return k == "A" end, Hints = function() return { { "A", "Do it" } } end, Close = function() log[#log + 1] = key .. " close" end }
	for k, v in pairs(extra or {}) do t[k] = v end; ns:AddTab(t)
end
local ns = M.Load("Forvender", function(ns)
	Fake(ns, "third", 83); Fake(ns, "first", 81, { usesPanel = true }); Fake(ns, "second", 82)
	for i = 1, 3 do ns.defaults["extra" .. i] = 1; ns.Options:AddRow({ key = "extra" .. i, name = "Extra " .. i, values = { 1, 2 }, labels = { "One", "Two" }, onChange = function(v) log.changed = v end }) end
end)
local function visible(text) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(text, 1, true) then return f end end end
local function details(v) ns.db.details = v; if win then win:Place() end end
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 700) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
win = ns.window
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local function name() local i = ns:GetFocusedItem(); return i and i.name end
local function open() if win:IsShown() then win:Hide() end; M.calls = {}; M.Talk() end
local function last() return M.calls[#M.calls] end

test("opens in place of the game's window", function() open(); eq(win:IsShown(), true); eq(MerchantFrame:IsShown(), true); eq(MerchantFrame:GetAlpha(), 0); assert(MerchantFrame:GetScale() < .01); eq(name(), "Refreshing Spring Water"); eq(M.tip.now, nil, "the panel alone describes the item") end)
test("every tile, header and row stays in its area; no overlaps", function()
	for _, d in ipairs({ "tooltip", "panel" }) do details(d); open()
	for _, mode in ipairs({ "buy", "sell", "buyback", "service", "junk", "history", "atlas", "first", "second", "third" }) do win:SetTab(mode); M.Tick(.02)
		local wl, wb, ww, wh = win:Rect(); local boxes = {}
		for _, f in ipairs(M.regions) do if f.kind == "Button" and f ~= ForvenderMinimapButton and f:IsVisible() then local l, b, w, h = f:Rect()
			assert(l >= wl - .01 and b >= wb - .01 and l + w <= wl + ww + .01 and b + h <= wb + wh + .01, mode .. " button leaves the window")
			for _, o in ipairs(boxes) do assert(l >= o[1] + o[3] - .01 or o[1] >= l + w - .01 or b >= o[2] + o[4] - .01 or o[2] >= b + h - .01, mode .. " buttons overlap at " .. l .. "," .. b .. " / " .. o[1] .. "," .. o[2]) end
			boxes[#boxes + 1] = { l, b, w, h } end end end end
end)
test("D-pad reaches every item, by RIGHT and back by LEFT", function()
	open(); local seen, n = {}, 0
	repeat local k = ns:GetFocusedItem().key; if seen[k] then break end; seen[k] = true; n = n + 1; M.Press("RIGHT") until false
	eq(n, #M.stock)
end)
test("DOWN reaches the last page and UP comes back", function()
	open(); for _ = 1, 20 do M.Press("DOWN") end; local a = name(); M.Press("DOWN"); eq(name(), a, "stays at end"); for _ = 1, 20 do M.Press("UP") end; eq(ns:GetFocusedItem().key, "buy:1")
end)
test("holding the D-pad repeats", function() open(); M.Press("RIGHT", 6); assert(ns:GetFocusedItem().index > 2) end)
test("category column: LEFT enters, DOWN filters, RIGHT returns", function()
	open(); M.Press("LEFT"); eq(name(), nil); eq(M.tip.now, nil); M.Press("DOWN"); M.Press("DOWN"); M.Press("RIGHT"); eq(ns:GetFocusedItem().category, "weapons")
end)
test("LB and RB walk all categories and wrap", function() open(); local first = name(); for _ = 1, 8 do M.Press("RB") end; eq(name(), first); M.Press("LB"); eq(ns:GetFocusedItem().category, "bags") end)
test("X buys one batch in a single call", function() open(); M.Press("X"); eq(#M.calls, 1); eq(last(), "buy:1:5") end)
test("A opens the picker; big order goes through as full stacks", function()
	open(); M.Press("A"); eq(win.pickerSlot:IsShown(), true); for _ = 1, 2 do M.Press("UP") end; M.Press("A"); for _ = 1, 30 do M.Tick(.1) end
	local total, most = 0, 0; for _, c in ipairs(M.calls) do local n = tonumber(c:match("buy:1:(%d+)")); total = total + n; most = math.max(most, n) end
	assert(total >= 40, "bought " .. total); eq(most, 20); assert(#M.calls <= math.ceil(total / 20) + 1, #M.calls .. " calls for " .. total)
	eq(win.pickerSlot:IsShown(), false, "picker closed")
end)
test("B in the picker goes back, not out", function() open(); M.Press("A"); M.Press("B"); eq(win.pickerSlot:IsShown(), false); eq(win:IsShown(), true); eq(#M.calls, 0) end)
test("expensive item: X asks through the picker", function() open(); while name() ~= "Cloak of Dusk" do M.Press("RIGHT") end; M.Press("X"); eq(#M.calls, 0); eq(win.pickerSlot:IsShown(), true); M.Press("B") end)
test("sell: common sells at once, focus moves on; rare asks", function()
	open(); M.Press("RT"); eq(ns:GetFocusedItem().source, "sell")
	while name() ~= "Mutton Chop" do M.Press("RIGHT") end; M.Press("A"); eq(last(), "sell:4"); assert(ns:GetFocusedItem())
	while name() ~= "Cloak of Dusk" do local a = ns:GetFocusedItem().key; M.Press("RIGHT"); if a == ns:GetFocusedItem().key then for _ = 1, 9 do M.Press("UP") end end end
	M.calls = {}; M.Press("A"); eq(#M.calls, 0); M.Press("B"); eq(#M.calls, 0); eq(win:IsShown(), true); M.Press("A"); M.Press("A"); eq(last(), "sell:15")
end)
test("quest items without a price are not offered for sale", function() open(); M.Press("RT"); for _, i in ipairs(ns.Items.Sell()) do assert(i.itemID ~= 26) end end)
test("sell junk asks, then sells only junk", function() open(); M.Press("RT"); M.Press("X"); eq(#M.calls, 0); M.Press("A"); eq(table.concat(M.calls, " "), "sell:24 sell:25"); eq(ns.Items.JunkTotal(ns.Items.Sell()), 0) end)
test("buy back shows the last sale first", function() details("both"); open(); M.Press("RT"); M.Press("RT"); eq(name(), "Cracked Bill"); eq(M.tip.now, "buyback:" .. #M.buyback); details("panel"); M.Press("A"); eq(last(), "buyback:25") end)
test("repair asks, then repairs", function() open(); ns:AskRepair(); eq(#M.calls, 0); M.Press("A"); eq(last(), "repair:false"); ns:AskRepair(); eq(ns.window.confirmSlot:IsShown(), false) end)
test("options: class color recolors, choice is saved, B returns", function()
	win:Hide(); ContainerFrameCombinedBags:SetSize(1, 1); open(); local r0, g0 = ns.Theme:Get("border"); M.Press("LEFT"); for _ = 1, 12 do M.Press("DOWN") end; M.Press("A"); eq(win.optionsSlot:IsShown(), true)
	M.Press("DOWN"); M.Press("RIGHT"); eq(AxiosMoiraiSharedDB.settings.theme, "plain"); M.Press("RIGHT"); eq(AxiosMoiraiSharedDB.settings.theme, "class"); local r, g, b = ns.Theme:Get("border"); eq(r, .8); M.Press("LEFT"); M.Press("LEFT"); eq(select(2, ns.Theme:Get("border")), g0)
	M.Press("DOWN"); M.Press("DOWN"); M.Press("RIGHT"); eq(win:GetScale(), 1.1); M.Press("LEFT"); M.Press("RB"); M.Press("RB"); M.Press("DOWN"); M.Press("RIGHT"); eq(ns.db.compare, false); M.Press("RIGHT"); M.Press("B"); eq(win:IsShown(), true); eq(win.optionsSlot:IsShown(), false); ContainerFrameCombinedBags:SetSize(400, 500)
end)
test("class colors stay readable", function() for _, c in ipairs({ { 0, .44, .87 }, { .77, .12, .23 }, { 1, 1, 1 }, { .53, .53, .93 }, { .67, .83, .45 } }) do local a = ns.Theme.FromClassColor(unpack(c)).accent; assert(.299 * a[1] + .587 * a[2] + .114 * a[3] >= .54) end end)
test("a game popup gets the controller, and gives it back", function() open(); M.popup = true; M.Tick(.02); eq(M.Press("A"), false); M.popup = false; M.Tick(.02); eq(M.Press("RIGHT"), true) end)
test("unused buttons pass through, except in combat", function() open(); eq(M.Press("PADX"), false); eq(M.Press("RIGHT"), true); M.Fire("PLAYER_REGEN_DISABLED"); M.combat = true; eq(M.Press("PADX"), true); eq(M.Press("RIGHT"), true); M.combat = false end)
test("B closes and ends the visit; vendor closing hides us", function() open(); M.closed = 0; M.Press("B"); eq(win:IsShown(), false); eq(M.closed, 1); eq(M.tip.now, nil); open(); M.vendor = false; M.interaction.hideFunc(); eq(win:IsShown(), false) end)
test("closing mid-order stops buying", function() open(); M.Press("A"); M.Press("Y"); M.Press("A"); win:Hide(); local n = #M.calls; for _ = 1, 20 do M.Tick(.1) end; eq(#M.calls, n) end)
test("empty tab still navigates", function() open(); M.buyback = {}; M.Press("RT"); M.Press("RT"); eq(name(), nil); M.Press("DOWN"); M.Press("LT"); assert(name()) end)
test("many items: pages, no lost items", function()
	local keep = #M.stock; for i = 1, 80 do M.stock[#M.stock + 1] = { id = 12, price = 81 } end; open()
	local n, k = 1, nil; repeat k = ns:GetFocusedItem().key; M.Press("RIGHT"); n = n + 1 until k == ns:GetFocusedItem().key; eq(n - 1, #M.stock); while #M.stock > keep do table.remove(M.stock) end
end)
test("resting mouse does not steal focus", function() open(); M.Press("RIGHT"); local a = name(); for _, f in ipairs(M.regions) do if f.scripts.OnEnter and f.slot and f:IsVisible() then f:Run("OnEnter") end end; eq(name(), a) end)
test("if our window breaks, the game's vendor window opens and the visit goes on", function()
	open(); win:Hide(); local real = ns.Items.Buy; local f = win.Refresh; win.Refresh = function() error("boom") end; M.vendor = true; M.interaction.showFunc(); eq(MerchantFrame:IsShown(), true); eq(M.vendor, true); eq(win:IsShown(), false); win.Refresh = f; ns.failed = nil; MerchantFrame:Hide()
end)
test("panel: text of the focused item, comparison with worn, follows the focus", function()
	open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end
	assert(visible("38 - 58 Damage")); assert(visible("Speed 3.20")); assert(visible("Item level 22")); assert(visible("Compared with")); assert(visible("Mining Pick")); assert(visible("+7")); assert(visible("-3")); assert(not visible("Sell Price"))
	open(); while name() ~= "Silken Thread" do M.Press("RIGHT") end; assert(visible("A fine thread")); assert(not visible("Compared with"))
end)
test("panel: long text moves by itself and starts over", function()
	open(); local old = M.items[1].text; M.items[1].text = {}; for i = 1, 30 do M.items[1].text[i] = "line " .. i end; win:Refresh()
	local s; for _, f in ipairs(M.regions) do if f.child then s = f end end; eq(s.scroll, 0); M.Tick(3); M.Tick(1); assert(s.scroll > 0); local top = 0; for _ = 1, 60 do M.Tick(1); top = math.max(top, s.scroll) end
	assert(math.abs(top - (s.child:GetHeight() - s:GetHeight())) < .01, "reaches the end"); M.Press("RIGHT"); eq(s.scroll, 0); M.items[1].text = old
end)
test("panel: text that loads late is drawn when it arrives", function() open(); M.items[1].text = { "Fresh text" }; M.Fire("TOOLTIP_DATA_UPDATE", ns.Panel.waitingFor); M.Tick(.02); assert(visible("Fresh text")) end)
test("details setting: tooltip only, both, panel", function()
	details("tooltip"); open(); eq(win:GetWidth(), 756); eq(M.tip.now, "buy:1"); assert(not visible("Item text")); assert(not visible("Fresh text"))
	details("both"); open(); eq(win:GetWidth(), 1032); eq(M.tip.now, "buy:1"); assert(visible("Fresh text")); details("panel"); open(); eq(M.tip.now, nil)
end)
test("tabs from other files: order, buttons, panel, close", function()
	open(); win:SetTab("atlas"); M.Press("RT"); assert(plain.first:IsVisible()); eq(plain.first:GetWidth(), 724); eq(name(), nil); assert(visible("No item selected")); assert(visible("Do it"))
	ns:SetFocusedItem({ source = "equipped", slot = 16, name = "Mining Pick", link = GetInventoryItemLink("player", 16), quality = 1 }); assert(visible("Equipped")); assert(visible("Mining Pick"))
	log[#log + 1] = "mark"; M.Press("A"); eq(log[#log], "first A"); M.Press("UP"); eq(log[#log], "first UP"); M.Fire("PLAYER_MONEY"); M.Tick(.02); eq(log[#log], "first refresh")
	ns.Confirm:Ask({ title = "Sure?", text = "x", { "A", "Yes", function() log[#log + 1] = "yes" end } }); assert(visible("Sure?")); M.Press("A"); eq(log[#log], "yes")
	M.Press("RT"); eq(plain.first:IsVisible(), false); assert(math.abs(plain.second:GetWidth() - 1000) < .01); eq(visible("No item selected"), nil); M.Press("RT"); assert(plain.third:IsVisible()); M.Press("RT"); assert(name()); M.Press("LT")
	M.Press("B"); eq(win:IsShown(), false); eq(log[#log], "third close"); open(); assert(name()); assert(not visible("Repair everything")); eq(plain.third:IsVisible(), false)
end)
test("options: sections, added rows, clear, open from any tab", function()
	open(); M.Press("MENU"); eq(win.optionsSlot:IsShown(), true); assert(visible("Window size")); M.Press("MENU"); eq(win.optionsSlot:IsShown(), false)
	win:SetTab("atlas"); M.Press("MENU"); assert(visible("Window size")); M.Press("LT"); assert(visible("This character uses")); M.Press("LT"); assert(visible("Open bags with the vendor")); M.Press("B"); eq(win:IsShown(), true); assert(not visible("Window size")); win:SetTab("buy")
	M.Press("MENU"); for _ = 1, 2 do M.Press("RB") end; assert(visible("Item details")); M.Press("RIGHT"); eq(ns.db.details, "tooltip"); eq(win:GetWidth(), 756); M.Press("LEFT"); eq(ns.db.details, "panel"); M.Press("B")
	M.Press("MENU"); for _ = 1, 4 do M.Press("DOWN") end; for _ = 1, 9 do if visible("Extra 1").parent.focus:IsShown() then break end; M.Press("DOWN") end; M.Press("RIGHT"); eq(log.changed, 2); eq(ns.db.extra1, 2); M.Press("B")
end)
test("bumpers change tabs, triggers change category; can be flipped, hints follow", function()
	open(); local function raw(b) for _, f in ipairs(M.regions) do local d = f.scripts.OnGamePadButtonDown; if d and f:IsVisible() then d(f, b); f.scripts.OnGamePadButtonUp(f, b) end end; M.Tick(.02) end
	raw("PADRSHOULDER"); eq(ns:GetFocusedItem().source, "sell"); raw("PADLSHOULDER"); raw("PADRTRIGGER"); eq(ns:GetFocusedItem().category, "use"); eq(visible("RT").text, "RT")
	ns.db.bumpers = "categories"; ns.Theme:Apply(); open(); raw("PADRTRIGGER"); eq(ns:GetFocusedItem().source, "sell"); ns.db.bumpers = "tabs"; ns.Theme:Apply()
end)
test("sorting and filters", function()
	open(); ns.db.sort = "price"; win:Refresh(); local last = 0; win:SetTab("buy"); repeat local i = ns:GetFocusedItem(); if i.category == "use" then assert(i.price >= last); last = i.price end; M.Press("RIGHT") until i.category ~= "use"
	ns.db.sort = "type"; M.items[12].subclass, M.items[13].subclass, M.items[22].subclass = 14, 8, 15; win:SetTab("buy"); M.Press("RB"); M.Press("RB"); eq(name(), "Fishing Pole"); assert(visible("TWO-HANDED")); assert(visible("Swords")); assert(visible("ONE-HANDED")); assert(visible("Daggers")); assert(visible("OTHER WEAPONS")); assert(visible("Miscellaneous")); M.Press("RB"); eq(ns:GetFocusedItem().category, "armor")
	win:SetTab("buy"); M.Press("LS"); assert(visible("Sort by")); M.Press("DOWN"); M.Press("DOWN"); M.Press("RIGHT"); eq(ns.db.kind ~= "all", true); M.Press("DOWN"); M.Press("DOWN"); M.Press("RIGHT"); M.Press("B")
	assert(visible("filtered out")); for _, f in ipairs(M.regions) do if f.slot and f:IsVisible() then eq(f.slot.item.kind, ns.db.kind) end end
	M.Press("LS"); M.Press("X"); M.Press("B"); eq(ns.db.kind, "all"); eq(ns.db.usable, false); eq(visible("filtered out"), nil)
	ns.db.rarity = 4; win:Refresh(); assert(visible("Your filters hide everything")); open(); eq(ns.db.rarity, 0); assert(name()); ns.db.sort = "vendor"
end)
test("by type: one-handed, two-handed, ranged, other; each by level, whatever the slot, language or order they came in", function()
	local want, L = { 0, 4, 7, 15, 13, 1, 5, 8, 6, 10, 2, 18, 3, 16, 19, 14, 20 }, ns.Layout
	local list = {}; for s = 20, 0, -1 do for _, s2 in ipairs(want) do if s2 == s then list[#list + 1] = { classID = 2, subclassID = s, name = "x", kind = "k" .. s, equipLoc = "L" .. s % 3, level = 5 } end end end
	table.insert(list, 1, { classID = 4, subclassID = 1, name = "a", kind = "Cloth", equipLoc = "Z" })
	local got = L.Sort(list, "type"); for i, s in ipairs(want) do eq(got[i].subclassID, s) end; eq(got[#got].classID, 4)
	local swords = L.Sort({ { classID = 2, subclassID = 7, name = "b", level = 3, equipLoc = "INVTYPE_WEAPON" }, { classID = 2, subclassID = 7, name = "c", level = 9, equipLoc = "INVTYPE_WEAPONOFFHAND" }, { classID = 2, subclassID = 7, name = "a", level = 3, equipLoc = "INVTYPE_WEAPONMAINHAND" } }, "type")
	eq(swords[1].name .. swords[2].name .. swords[3].name, "cab")
	table.remove(got); local hands = L.ByHand({ key = "weapons", name = "Weapons", items = got }); eq(#hands, 4); eq(hands[1].name, "One-handed"); eq(#hands[1].items, 5); eq(#hands[2].items, 5); eq(#hands[3].items, 5); eq(hands[4].name, "Other weapons")
	local was = { M.items[12].subclass, M.items[13].subclass, M.items[22].subclass, M.items[23].subclass }; M.items[12].subclass, M.items[13].subclass, M.items[22].subclass, M.items[23].subclass = 0, 8, 15, 20
	for _, view in ipairs({ "grid", "list" }) do ns.db.view, ns.db.sort = view, "type"; open(); win:SetTab("buy")
		assert(visible("ONE-HANDED") or visible("One-handed")); assert(visible("TWO-HANDED") or visible("Two-handed")); assert(visible("OTHER WEAPONS") or visible("Other weapons")); assert(not visible("RANGED"))
		local order = {}; for _ = 1, 40 do local i = ns:GetFocusedItem(); if i and i.category == "weapons" and order[#order] ~= i.name then order[#order + 1] = i.name end; M.Press("RIGHT") end
		eq(table.concat(order, ", "), "Mining Pick, Skinning Knife, Gleaming Claymore, Fishing Pole"); end
	ns.db.view, ns.db.sort = "grid", "vendor"; open(); assert(not visible("ONE-HANDED")); M.items[12].subclass, M.items[13].subclass, M.items[22].subclass, M.items[23].subclass = unpack(was, 1, 4)
end)
test("pages always come to an end, however low they are, and a hair less room changes nothing", function()
	local L = ns.Layout; local function lay(n, height, section) local g = { name = "Axes", section = section, items = {} }; for i = 1, n do g.items[i] = { key = i } end return L.Paginate({ g }, { columns = 4, cellWidth = 67, height = height, header = 24, label = 19, gap = 6, cellHeight = 78 }) end
	for _, height in ipairs({ 0, 50, 101, 102, 300 }) do for _, section in ipairs({ false, "One-handed" }) do local p, s = lay(9, height, section or nil); eq(#s, 9); assert(#p <= 3); for _, page in ipairs(p) do assert(#page.lines > 0) end end end
	eq(#lay(8, 180), 1); eq(#lay(8, 179.99), 1); eq(#lay(8, 179), 2)
end)
test("small groups share a row: no overlaps, no lost room, the D-pad reaches everything", function()
	local L = ns.Layout; local function G(name, n) local g = { name = name, items = {} }; for i = 1, n do g.items[i] = { key = name .. i } end return g end
	local function lay(groups, o) o = o or {}; return L.Paginate(groups, { columns = o.columns or 8, cellWidth = 67, height = o.height or 420, header = 22, gap = 6, cellHeight = 78, reserve = o.reserve, headingWidth = function(g) return #g.name * 10 + 18 end }) end
	local p, s = lay({ G("Axes", 2), G("Maces", 2), G("Swords", 3), G("Staves", 2) }); eq(#p[1].lines, 2); eq(p[1].headers[3].y, p[1].headers[1].y); eq(p[1].headers[4].y > 0, true); eq(p[1].headers[4].x, 0) -- 2 + 2 + 3, then no room for 2 more
	eq(L.Move(p, s, s[2], "RIGHT"), s[3]); eq(L.Move(p, s, s[3], "LEFT"), s[2]); eq(L.Move(p, s, s[8], "LEFT"), "side"); eq(L.Move(p, s, s[7], "DOWN"), s[9]); eq(L.Move(p, s, s[7], "RIGHT"), s[8]); eq(L.Move(p, s, s[9], "UP"), s[2])
	p = lay({ G("Two-handed swords", 2), G("Staves", 2) }); eq(p[1].headers[2].x, 67 * 3) -- the long heading needs three columns
	p, s = lay({ G("Two-handed swords", 1), G("Axes", 1) }); eq(L.Move(p, s, s[1], "RIGHT"), s[2]); eq(s[2].col, 4)
	p = lay({ G("Axes", 6), G("Bows", 2) }, { reserve = 90 }); eq(p[1].headers[2].x, 0); p = lay({ G("Axes", 6), G("Bows", 2) }); eq(p[1].headers[2].y, 0) -- the page number's corner
	p = lay({ G("Use", 12), G("Bows", 2) }); eq(p[1].headers[2].y, 22 + 2 * 78 + 6)
	math.randomseed(5)
	for _ = 1, 400 do
		local columns, reserve, groups, total = math.random(2, 9), math.random(0, 2) * 60, {}, 0
		for i = 1, math.random(1, 12) do local n = math.random() < .7 and math.random(1, 3) or math.random(1, 40); groups[i] = G(("x"):rep(math.random(1, 9)) .. i, n); total = total + n end
		local o = { columns = columns, reserve = reserve, height = math.random(110, 500) }; local pages, slots = lay(groups, o); eq(#slots, total)
		local n = 0; for _, g in ipairs(groups) do for _, item in ipairs(g.items) do n = n + 1; eq(slots[n].item, item) end end
		for pi, page in ipairs(pages) do
			assert(#page.headers > 0 and #page.lines > 0)
			for li, line in ipairs(page.lines) do for i, a in ipairs(line) do eq(a.page, pi); eq(a.line, li); assert(a.y + 78 <= o.height or #page.lines == 1); assert(a.col <= columns); assert(i == 1 and a.col == 1 or i > 1 and a.col > line[i - 1].col) end end
			for i, h in ipairs(page.headers) do
				local g; for _, x in ipairs(groups) do if x.name == h.name then g = x end end; local w = #h.name * 10 + 18; local next = page.headers[i + 1]
				if next and next.y == h.y then assert(h.x + w <= next.x + .01, "headings overlap") end
				if h.x > 0 then assert(h.x + w <= columns * 67 - (h.y == 0 and reserve or 0) + .01, "off the edge") end
				local under = false; for _, a in ipairs(slots) do if a.page == pi and a.y == h.y + 22 and a.x == h.x then under = true end end; assert(under, "a heading stands over its first item")
				if h.y > 0 and h.x == 0 then -- a new row: it would not have fitted on the one before
					local before = page.headers[i - 1]; local top = before.y; local cols, lines = 0, {}; for _, a in ipairs(slots) do if a.page == pi and a.y > top and a.y < h.y then lines[a.y] = true; cols = math.max(cols, a.col) end end
					local c = 0; for _ in pairs(lines) do c = c + 1 end
					if c == 1 then local used = math.max(cols, before.x / 67 + math.ceil((#before.name * 10 + 18) / 67)); assert(used + math.max(#g.items, math.ceil(w / 67)) > columns or top == 0 and used * 67 + w > columns * 67 - reserve or h.count ~= #g.items, "room was left") end
				end
			end
		end
		for _, a in ipairs(slots) do for _, k in ipairs({ "UP", "DOWN" }) do local t = L.Move(pages, slots, a, k); if t then assert(k == "DOWN" and t.n > a.n or k == "UP" and t.n < a.n) end end end
	end
end)
test("sections: a heading each, a new row each, groups inside them line up", function()
	local L = ns.Layout; local function G(section, name, n) local g = { section = section, name = name, items = {} }; for i = 1, n do g.items[i] = { key = section .. name .. i } end return g end
	local o = { columns = 8, cellWidth = 67, height = 436, header = 24, label = 19, gap = 6, cellHeight = 78, snap = 2, headingWidth = function(g) return #g.name * 7 + 14 end }
	local vendor = { G("One", "Axes", 2), G("One", "Maces", 2), G("One", "Swords", 2), G("One", "Daggers", 2), G("Two", "Axes", 2), G("Two", "Maces", 2), G("Two", "Swords", 2), G("Two", "Staves", 2), G("Ranged", "Bows", 2) }
	local p, s = L.Paginate(vendor, o); eq(#p, 1); eq(#p[1].lines, 3); eq(#p[1].lines[1], 8); eq(#p[1].lines[2], 8); eq(#p[1].headers, 12); eq(p[1].headers[1].count, 8); eq(p[1].headers[1].section, true); eq(p[1].headers[2].label, true); eq(p[1].headers[3].x, 134)
	eq(L.Move(p, s, s[5], "DOWN"), s[13]); eq(L.Move(p, s, s[16], "DOWN"), s[18]); eq(L.Move(p, s, s[8], "RIGHT"), s[9]); eq(L.Move(p, s, s[9], "LEFT"), "side")
	math.randomseed(9)
	for _ = 1, 300 do
		local groups, total = {}, 0; for i = 1, math.random(1, 14) do groups[i] = G("S" .. math.floor(i / 4), "x" .. i, math.random() < .8 and math.random(1, 5) or math.random(1, 30)); total = total + #groups[i].items end
		local pages, slots = L.Paginate(groups, o); eq(#slots, total)
		for pi, page in ipairs(pages) do
			eq(page.headers[1].section, true, "a page starts with its section")
			local current; for _, h in ipairs(page.headers) do if h.section then current = h.name; eq(h.x, 0) else eq(h.x % 134, 0, "steady columns"); assert(h.x + h.width <= 536); for _, a in ipairs(slots) do if a.page == pi and a.y == h.y + 19 and a.x == h.x then assert(a.item.key:find(current .. h.name, 1, true) == 1) end end end end
			for _, a in ipairs(slots) do if a.page == pi then assert(a.y + 78 <= 436); for _, h in ipairs(page.headers) do assert(h.y + (h.label and 19 or 24) <= a.y or h.y >= a.y + 78, "a heading over a tile") end end end
		end
	end
end)
test("the first row of groups stays clear of the page number, also when it gets longer", function()
	local groups = {}; for i = 1, 30 do groups[i] = { name = "Group" .. i, items = { {}, {} } } end
	local pages = ns.UI.Paginate(groups, { columns = 8, cellWidth = 67, height = 420, header = 22, gap = 6, cellHeight = 78 }, function(n) return n > 1 and "12 filtered out   Page 1 of " .. n or "" end)
	assert(#pages > 1); for _, p in ipairs(pages) do for _, h in ipairs(p.headers) do if h.y == 0 and h.x > 0 then assert(h.x + #h.name * 15 * .52 < 536 - 27 * 13 * .52) end end end
end)
test("the tooltip gets room beside the window, and never lands on the bags", function()
	details("both"); win:Hide(); ContainerFrameCombinedBags:Hide(); open(); M.Tick(.3); local s = win:GetScale(); local gap = ContainerFrameCombinedBags:GetLeft() - win:GetRight() * s; assert(gap >= 150, "room between"); eq(M.tip.side, "RIGHT"); eq(M.tip.insets.right, 0)
	assert(M.tip.limits.right * s <= gap + .01); details("panel")
end)
test("panel: beside the window only what you wear", function()
	open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(M.tip.now, "worn:16"); M.Press("LEFT"); while name() ~= "Red Dye" do M.Press("RIGHT") end; eq(M.tip.now, nil)
	local loc = M.items[13].loc; M.items[13].loc = "INVTYPE_WEAPON"; M.gear[17] = { 22, 1, 40 }; open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(M.tip.now, "worn:16,17")
	M.gear[17] = { 14, 1, 40 }; win:Refresh(); eq(M.tip.now, "worn:16"); M.gear[17] = nil; M.items[13].loc = loc; ns.db.compare = false; win:Refresh(); eq(M.tip.now, nil); IsShiftKeyDown = function() return true end; M.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1); eq(M.tip.now, "worn:16"); IsShiftKeyDown = function() return false end; M.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0); eq(M.tip.now, nil); ns.db.compare = true
end)
test("compare button when comparing is not automatic", function()
	ns.db.compare = false; open(); assert(not visible("Compare")); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; assert(visible("Compare")); eq(M.tip.now, nil); M.Press("RS"); eq(M.tip.now, "worn:16"); assert(visible("Hide worn")); M.Press("RS"); eq(M.tip.now, nil)
	M.Press("RS"); open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(M.tip.now, nil, "starts hidden at each vendor"); ns.db.compare = true; win:Refresh(); eq(M.tip.now, "worn:16"); assert(visible("Hide worn"))
	M.Press("RS"); eq(M.tip.now, nil, "hides while automatic"); assert(visible("Compare")); eq(ns.db.view, "grid"); M.Press("LEFT"); M.Press("RIGHT"); eq(name(), "Gleaming Claymore"); eq(M.tip.now, nil, "stays hidden"); M.Press("RS"); eq(M.tip.now, "worn:16"); M.Press("RS"); open(); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(M.tip.now, "worn:16", "automatic again at the next vendor")
	local x = {}; for _, k in ipairs({ "LT", "RT", "LS", "RS", "V", "M" }) do for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text == k and f.parent.key then local at = f:Rect(); x[#x + 1] = at end end end; eq(#x, 6); for i = 2, 6 do assert(x[i] > x[i - 1], "left before right") end
end)
test("list view: names, kinds, two columns, remembered, works on Sell and Buy Back", function()
	open(); M.Press("LS"); assert(visible("Show items as")); M.Press("RIGHT"); M.Press("LS"); eq(win.optionsSlot:IsShown(), false); eq(ForvenderDB.view, "list"); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end
	assert(visible("Item level 22, Two-Handed Swords"));
	local seen, n = {}, 0; open(); repeat local k = ns:GetFocusedItem().key; if seen[k] then break end; seen[k] = true; n = n + 1; M.Press("RIGHT") until false; eq(n, #M.stock)
	for _, mode in ipairs({ "buy", "sell", "buyback" }) do win:SetTab(mode); M.Tick(.02); local wl, wb, ww = win:Rect(); local boxes = {}
		for _, f in ipairs(M.regions) do if f.kind == "Button" and f ~= ForvenderMinimapButton and f:IsVisible() then local l, b, w, h = f:Rect(); assert(b >= wb - .01 and l + w <= wl + ww + .01)
			for _, o in ipairs(boxes) do assert(l >= o[1] + o[3] - .01 or o[1] >= l + w - .01 or b >= o[2] + o[4] - .01 or o[2] >= b + h - .01, "list rows overlap") end; boxes[#boxes + 1] = { l, b, w, h } end end end
	M.Press("LS"); assert(visible("Show items as"), "on Buy Back too"); M.Press("LEFT"); M.Press("B"); win:SetTab("buy"); eq(ForvenderDB.view, "grid")
end)
local bags = ContainerFrameCombinedBags
local function clear() local l, b, w, h = win:Rect(); local x, y, v, z = bags:Rect(); return l + w <= x or x + v <= l or b + h <= y or y + z <= b end
test("bags open with the vendor, beside it, and close with it", function()
	win:Hide(); bags:Hide(); open(); eq(bags:IsShown(), true); assert(clear()); assert(win:GetLeft() >= 0); eq(M.Press("RIGHT"), true, "the controller stays with us"); eq(ns:GetFocusedItem().index, 2); win:Hide(); eq(bags:IsShown(), false)
end)
test("bags you had open stay open", function() bags:Hide(); OpenAllBags(); open(); assert(clear()); win:Hide(); eq(bags:IsShown(), true); CloseAllBags() end)
test("bags: narrow screens, late bags, dragging", function()
	bags:SetSize(700, 500); open(); assert(clear()); assert(win:GetScale() < 1); bags:SetSize(400, 500); win:Hide()
	open(); bags:Hide(); win:Place(); M.Tick(.3); bags:Show(); M.Tick(.3); assert(clear(), "moves aside"); win:Hide(); open(); win:ClearAllPoints(); win:SetPoint("CENTER"); ns.Bags.dragged = true; M.Tick(.3); assert(not clear()); win:Hide()
end)
-- Whose turn it is.
local function focused() return GamepadMode.FrameControlsManager.focusedFrame end
test("gamepad UI, the game's bags: Select goes there and back, the game moves the controller", function()
	open(); eq(focused(), MerchantFrame); while name() ~= "Gleaming Claymore" do M.Press("RIGHT") end; eq(M.tip.now, "worn:16"); assert(visible("V"))
	M.Press("VIEW"); eq(focused(), bags); eq(M.Press("RIGHT"), false, "the bags have the controller"); eq(M.tip.now, nil); assert(visible("Back to the vendor"))
	M.Press("VIEW"); eq(focused(), MerchantFrame); eq(M.tip.now, "worn:16", "compare is back with bags open"); eq(name(), "Gleaming Claymore"); eq(M.Press("RIGHT"), true)
	M.focus(bags); M.Tick(.02); eq(M.Press("A"), false, "the game moved there itself"); M.focus(MerchantFrame); M.Tick(.02); eq(M.Press("LEFT"), true)
	M.Press("VIEW"); M.Fire("PLAYER_REGEN_DISABLED"); M.combat = true; M.Tick(.02); M.combat = false; M.focus(MerchantFrame); M.Tick(.02); M.Press("B"); eq(bags:IsShown(), false); eq(M.bind, nil); eq(MerchantFrame:GetScale(), 1); eq(MerchantFrame:GetAlpha(), 1)
end)
test("the game's hand and its tooltip stay away while we have the controller", function()
	open(); eq(SmartNavigation:GetAlpha(), 0); local b = CreateFrame("Button", nil, MerchantFrame); GameTooltip.owner = b; GameTooltip:Show(); M.Tick(.02); eq(GameTooltip:IsShown(), false)
	GameTooltip.owner = UIParent; GameTooltip:Show(); M.Tick(.02); eq(GameTooltip:IsShown(), true); GameTooltip:Hide(); GameTooltip.owner = nil
	M.Press("VIEW"); eq(SmartNavigation:GetAlpha(), 1); M.Press("VIEW"); eq(SmartNavigation:GetAlpha(), 0); win:Hide(); eq(SmartNavigation:GetAlpha(), 1)
end)
local function glyph(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text == t and f.parent:GetAlpha() > 0 then return true end end return false end
local function style(pad) M.gamepadUI = pad; M.focus(pad and MerchantFrame or nil); M.Fire("INPUT_DEVICE_INTERFACE_TRANSITION", pad and 1 or 0, pad and 0 or 1); M.Tick(.02) end
test("standard UI: mouse hints, a controller still works, the setting can change while open", function()
	open(); assert(glyph("RB")); assert(not visible("Esc")); style(false); assert(visible("Esc")); assert(not glyph("RB"))
	eq(M.Press("RIGHT"), true); assert(glyph("RB"), "a pad was used"); local old = GetCursorPosition; GetCursorPosition = function() return 5, 5 end; M.Tick(.02); assert(not glyph("RB")); assert(visible("Esc")); GetCursorPosition = old
	eq(M.Press("VIEW"), false); eq(bags:IsShown(), true); win:Hide(); open(); eq(win:IsShown(), true); eq(bags:IsShown(), true); assert(clear()); win:Hide(); eq(bags:IsShown(), false); open(); style(true); assert(glyph("RB")); assert(not visible("Esc")); M.Press("VIEW"); eq(focused(), bags); M.Press("VIEW"); eq(M.Press("RIGHT"), true); win:Hide()
end)
test("Controller Forever's bags: usual size, their own way back, Create icon", function()
	local f = CreateFrame("Frame", "CFBags", UIParent); f:SetSize(1240, 700); f.shown = false; local kit = { live = {}, get = function() return .7 end, isOn = function() return true end }
	local cf = { frame = f, spec = {}, id = "bags" }; kit.live.bags = cf
	-- the way its window finds its place, in short: right of ours, smaller when there is no room
	kit.place = function(i) local scale, x = .7, 0; if win:IsVisible() then local left = win:GetRight() * win:GetScale() + 12; local room = 1600 - 8 - left; if 1240 * scale > room and room > 620 then scale = room / 1240 end; if room > 620 then x = left + 1240 * scale / 2 - 800 end end
		f:SetScale(scale); f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "CENTER", x / scale, 0); i.place = { scale = scale } end
	ControllerForever = { Kit = kit, Inv = { WHERE = {}, visit = function(i) i.away = "visit"; cf.visits = (cf.visits or 0) + 1 end, comeBack = function() cf.away = nil end }, ModButtons = { createOn = true } }
	open(); cf.open = true; f:Show(); kit.place(cf); M.Tick(.02); M.Tick(.3)
	eq(cf.visits, 1); eq(cf.away, "visit"); assert(math.abs(f:GetScale() - .7) < .001, "bags at " .. f:GetScale()); assert(win:GetRight() * win:GetScale() <= f:GetLeft() * f:GetScale() + .01); eq(M.Press("RIGHT"), true)
	eq(M.Press("VIEW"), true); eq(cf.away, nil); eq(M.Press("RIGHT"), false); cf.away = "visit"; M.Tick(.02); eq(M.Press("RIGHT"), true, "their own Select came back to us")
	win:Hide(); cf.open, cf.away = false, nil; f:Hide(); ControllerForever = nil
end)
test("Select's icon: the touchpad as the game draws it, or Create when Controller Forever makes that Select", function()
	local info, set = C_Texture.GetAtlasInfo, InputIconTextureSetUtility; C_Texture.GetAtlasInfo = function() return {} end
	InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(k) return k == "PADBACK" and "gamepad-ps-touchpad-normal" or "other" end }
	local g = ns.UI.Glyph(win, 24, "VIEW"); local shown; g.icon.SetAtlas = function(_, a) shown = a end
	g:SetKey("VIEW"); eq(shown, "gamepad-ps-touchpad-normal"); ControllerForever = { ModButtons = { createOn = true } }; g:SetKey("VIEW"); eq(shown, "Gamepad_Shp_Share_64"); g:SetKey("A"); eq(shown, "other")
	ControllerForever = nil; C_Texture.GetAtlasInfo, InputIconTextureSetUtility = info, set; g:SetKey("VIEW")
end)
test("button icons: automatic, Xbox, PlayStation or generic, changed at once from Options", function()
	local info = C_Texture.GetAtlasInfo; C_Texture.GetAtlasInfo = function() return {} end; open()
	local keys, g = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "MENU", "VIEW", "UP", "DOWN", "LEFT", "RIGHT" }, ns.UI.Glyph(win, 24, "A")
	local function pick(v) ns.db.buttons = v; ns:Fire("THEME_CHANGED") end
	local function known(set) for _, k in ipairs(keys) do g:SetKey(k); local n = g.icon.tex:match("^atlas:(.+)$"); assert(GAMEICONS[n], tostring(n)); assert(n:find(set, 1, true), n) end g:SetKey("A") end
	pick("xbox"); eq(g.icon.tex, "atlas:gamepad-xbox1-buttona-normal"); known("xbox1"); pick("playstation"); eq(g.icon.tex, "atlas:gamepad-ps-buttoncrox-normal"); known("-ps-")
	g:SetKey("VIEW"); ControllerForever = { ModButtons = { createOn = true } }; pick("playstation"); eq(g.icon.tex, "atlas:Gamepad_Shp_Share_64"); pick("xbox"); eq(g.icon.tex, "atlas:gamepad-xbox1-view-normal"); ControllerForever = nil
	pick("generic"); local seen = {}; for _, k in ipairs(keys) do g:SetKey(k); assert(g.own.tex:find("Art.buttons$")); local c = table.concat(g.own.coord, ","); assert(not seen[c]); seen[c] = true; assert(g.own:IsShown()); assert(not g.icon:IsShown()); assert(not g.letter:IsShown()) end
	-- From every choice to every other one, each button must look as it does on a hint that never showed anything else.
	-- The mock keeps the cut-out of a texture when it gets an atlas, as the game does.
	local set = InputIconTextureSetUtility; InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(k) return "auto-" .. k end }
	local function look(h) local t = {}; for _, p in ipairs({ "icon", "own", "letter" }) do local r = h[p]; if r:IsShown() then t[#t + 1] = p .. " " .. tostring(r.tex or r.text) .. " " .. table.concat(r.coord or { 0, 1, 0, 1 }, ",") end end return table.concat(t, "; ") end
	local all = { "auto", "xbox", "playstation", "generic" }
	for _, k in ipairs(keys) do for _, from in ipairs(all) do for _, to in ipairs(all) do for _, last in ipairs(all) do
		pick(from); g:SetKey(k); pick(to); pick(last); local fresh = ns.UI.Glyph(win, 24, k); eq(look(g), look(fresh)); assert(look(g) ~= ""); fresh.key = nil; fresh:Hide()
		if last ~= "generic" then assert(look(g):find("^icon atlas:.* 0,1,0,1$"), look(g)) end
	end end end end
	InputIconTextureSetUtility = set; pick("auto"); g:SetKey("A"); eq(g.own:IsShown(), false)
	M.Press("MENU"); while not visible("Button icons") do M.Press("RB") end; while not visible("Automatic follows") do M.Press("DOWN") end
	for _, v in ipairs({ "xbox", "playstation", "generic", "auto" }) do M.Press("RIGHT"); eq(ns.db.buttons, v); eq(g.own:IsShown(), v == "generic") end
	M.Press("B"); g:Hide(); C_Texture.GetAtlasInfo = info; pick("auto")
end)
local solo = function() return ForvenderOptionsFrame end
test("to the game's window and back in the middle of a visit, by pad and mouse, in both UIs; remembered", function()
	local back = ForvenderBackButton
	for _, pad in ipairs({ true, false }) do
		style(pad); open(); eq(back:IsShown(), false); local closed, stock = M.closed or 0, name()
		repeat M.Press("LEFT") until ns.window:IsShown() and not ns:GetFocusedItem(); for _ = 1, 15 do M.Press("DOWN") end; M.Press("UP"); if pad then assert(visible("Switch")) end; M.Press("A")
		eq(win:IsShown(), false); eq(MerchantFrame:IsShown(), true); eq(MerchantFrame:GetScale(), 1); eq(MerchantFrame:GetAlpha(), 1); eq(M.vendor, true, "the visit goes on"); eq(M.closed or 0, closed); eq(ns.db.enabled, false); eq(back:IsVisible(), true); eq(SmartNavigation:GetAlpha(), 1); eq(bags:IsShown(), true); eq(M.bind, nil)
		M.Tick(.1); eq(M.Press("A"), false, "the controller is the game's"); MerchantFrame:Hide(); eq(M.vendor, false); M.Talk(); eq(win:IsShown(), false, "remembered"); eq(MerchantFrame:GetScale(), 1)
		back.scripts.OnClick(back); eq(win:IsShown(), true); eq(MerchantFrame:GetAlpha(), 0); assert(MerchantFrame:GetScale() < .01); eq(back:IsShown(), false); eq(M.vendor, true); eq(name(), stock); M.Tick(.1); eq(M.Press("RIGHT"), true)
		SlashCmdList.FORVENDER("off"); eq(win:IsShown(), false); eq(M.vendor, true); eq(back:IsShown(), true); SlashCmdList.FORVENDER("on"); eq(win:IsShown(), true); win:Hide(); eq(M.vendor, false); eq(MerchantFrame:IsShown(), false); eq(MerchantFrame:GetScale(), 1)
	end
	style(true)
end)
test("options without a vendor: chat, minimap, addon list; settings change without touching vendor or bags", function()
	win:Hide(); M.calls = {}; local n = #M.regions; SlashCmdList.FORVENDER(""); eq(solo():IsShown(), true); eq(win:IsShown(), false); eq(MerchantFrame:IsShown(), false); eq(bags:IsShown(), false); eq(SLASH_FORVENDER2, "/fv")
	assert(visible("Window size")); assert(visible("Close")); eq(M.Press("DOWN"), true); M.Press("DOWN"); M.Press("DOWN"); M.Press("RIGHT"); eq(ns.db.scale, 1.1); assert(math.abs(solo():GetScale() - 1.1) < .001); M.Press("LEFT"); eq(ns.db.scale, 1)
	M.Press("RB"); assert(visible("Show items as")); assert(visible("Sort by")); eq(visible("Only what I can use"), nil, "nothing to filter here"); eq(visible("Clear filters"), nil); M.Press("RIGHT"); eq(ns.db.view, "list"); M.Press("LEFT")
	for _ = 1, 6 do for _ = 1, 9 do M.Press("RIGHT"); M.Press("LEFT"); M.Press("DOWN") end; M.Press("RB") end; eq(win:IsShown(), false); eq(bags:IsShown(), false); eq(#M.calls, 0)
	eq(M.Press("PADX"), false); eq(M.Press("VIEW"), false, "Select stays with the game"); eq(solo():IsShown(), true); M.Press("B"); eq(solo():IsShown(), false); eq(M.Press("RIGHT"), false, "the controller is free again")
	AddonCompartmentFrame.list[1].func(); eq(solo():IsShown(), true); AddonCompartmentFrame.list[1].func(); eq(solo():IsShown(), false)
	local b = ForvenderMinimapButton; b:Run("OnClick", "LeftButton"); eq(solo():IsShown(), true); solo():Hide(); eq(M.Press("RIGHT"), false); b:Run("OnClick", "LeftButton"); eq(solo():IsShown(), true, "after Esc it opens again"); b:Run("OnClick", "LeftButton"); eq(solo():IsShown(), false)
end)
test("options without a vendor: a vendor, bags, a popup and combat", function()
	SlashCmdList.FORVENDER(""); open(); eq(solo():IsShown(), false); eq(win:IsShown(), true); assert(name()); assert(visible("Category")); eq(M.Press("RIGHT"), true); eq(ns.Hints.bar, win.hints)
	SlashCmdList.FORVENDER(""); eq(win.optionsSlot:IsShown(), true); eq(solo():IsShown(), false); assert(visible("Back")); M.Press("RB"); assert(visible("Only what I can use")); SlashCmdList.FORVENDER(""); eq(win.optionsSlot:IsShown(), false); M.Press("A"); SlashCmdList.FORVENDER(""); eq(win.pickerSlot:IsShown(), false); eq(win.optionsSlot:IsShown(), true); win:Hide(); M.Tick(.1)
	SlashCmdList.FORVENDER(""); M.focus(bags); M.Tick(.02); eq(M.Press("A"), false, "bags opened after it"); M.focus(nil); M.Tick(.02); eq(M.Press("DOWN"), true); M.popup = true; M.Tick(.02); eq(M.Press("A"), false); M.popup = false; M.Tick(.02)
	ControllerForever = { Kit = { openOne = function() return { open = true, frame = UIParent } end } }; M.Tick(.02); eq(M.Press("A"), false, "Controller Forever's own window"); ControllerForever = nil; M.Tick(.02); eq(M.Press("DOWN"), true)
	M.Fire("PLAYER_REGEN_DISABLED"); eq(solo():IsShown(), false); M.combat = true; SlashCmdList.FORVENDER(""); eq(solo():IsShown(), false, "not in combat"); eq(M.Press("A"), false); M.combat = false; SlashCmdList.FORVENDER(""); eq(solo():IsShown(), true)
	style(false); assert(visible("Esc")); assert(not glyph("RT")); style(true); M.focus(nil); M.Tick(.02); assert(glyph("RT")); M.Press("B"); eq(solo():IsShown(), false)
end)
test("options without a vendor: everything stays inside, in every section", function()
	SlashCmdList.FORVENDER(""); local wl, wb, ww, wh = solo():Rect()
	for _ = 1, 6 do for _, f in ipairs(M.regions) do local p = f; while p and p ~= solo() do p = p.parent end; if p and f:IsVisible() and (f.kind == "Button" or f.kind == "FontString" and f.text ~= "") then local l, b, w, h = f:Rect(); assert(l >= wl and b >= wb and l + w <= wl + ww + .01 and b + h <= wb + wh + .01, tostring(f.text)) end end; M.Press("RB") end; M.Press("B")
end)
test("minimap button: drag, remember, square map, switch it off", function()
	local b, old = ForvenderMinimapButton, GetCursorPosition; local mx, my = Minimap:GetCenter()
	GetCursorPosition = function() return mx, my + 50 end; b:Run("OnDragStart"); M.Tick(.02); b:Run("OnDragStop"); assert(math.abs(ForvenderDB.minimapAngle - 90) < .01); local x, y = b:GetCenter(); assert(math.abs(x - mx) < .01 and math.abs(y - my - 106) < .01)
	GetMinimapShape = function() return "SQUARE" end; GetCursorPosition = function() return mx + 50, my + 50 end; b:Run("OnDragStart"); M.Tick(.02); b:Run("OnDragStop"); x, y = b:GetCenter(); assert(math.abs(x - mx - 106) < .01 and math.abs(y - my - 106) < .01); GetMinimapShape = nil; GetCursorPosition = old
	SlashCmdList.FORVENDER(""); for _ = 1, 9 do if visible("Button at the minimap").parent.focus:IsShown() then break end; M.Press("DOWN") end; M.Press("RIGHT"); eq(ns.db.minimap, false); eq(b:IsShown(), false); M.Press("RIGHT"); eq(b:IsShown(), true); M.Press("B"); SlashCmdList.FORVENDER("off"); eq(ns.db.enabled, false); SlashCmdList.FORVENDER("on"); eq(ns.db.enabled, true)
end)
-- From here on without the bags: the game's own window does not open at all.
test("bags switched off: takes effect after this vendor", function()
	open(); ns.db.openBags = false; win:Hide(); M.Tick(1.1); M.Tick(.1); open(); eq(win:IsShown(), true); eq(bags:IsShown(), false); eq(MerchantFrame:IsShown(), false); win:Hide()
	ns.db.openBags = true; open(); eq(bags:IsShown(), false, "the gamepad UI would block it"); win:Hide(); style(false); open(); eq(bags:IsShown(), true); assert(clear()); win:Hide(); eq(bags:IsShown(), false)
end)
test("a job another addon does is off here, with a note, unless turned on anyway", function()
	local old = ns.Others; ns.Others = { Handles = function(_, what) return what == "bags" and "Baganator" or nil end }
	win:Hide(); ContainerFrameCombinedBags:Hide(); open(); eq(ContainerFrameCombinedBags:IsShown(), false); ns.Options:Open("auto"); assert(visible("Baganator already does this")); M.Press("RIGHT"); eq(ns.Options:Value("openBags"), true); eq(ContainerFrameCombinedBags:IsShown(), true); M.Press("RIGHT"); eq(ns.Options:Value("openBags"), false); M.Press("B")
	ns.Others = { Handles = function() error("changed") end }; ns.db.openBags = true; eq(ns.Options:Value("openBags"), true); ns.Others = old
end)
test("a size that does not fit the screen is held back", function() ns.db.openBags = false; win:Hide(); ns.db.scale = 1.6; open(); assert(win:GetWidth() * win:GetScale() <= 1600.01 and win:GetScale() > 1.5); ns.db.scale, ns.db.openBags = 1, true end)
test("back and forth with the bags switched off: at once in the standard UI, after a /reload in the gamepad UI", function()
	local back = ForvenderBackButton; style(false); ns.db.openBags = false; open(); eq(win:IsShown(), true); eq(MerchantFrame:IsShown(), false)
	ns:SetEnabled(false); eq(win:IsShown(), false); eq(MerchantFrame:IsVisible(), true); eq(MerchantFrame:GetScale(), 1); eq(M.vendor, true); eq(back:IsVisible(), true)
	back.scripts.OnClick(back); eq(win:IsShown(), true); assert(MerchantFrame:GetScale() < .01); eq(M.vendor, true); win:Hide(); eq(M.vendor, false); eq(MerchantFrame:IsShown(), false); eq(MerchantFrame:GetScale(), 1); eq(MerchantFrame:GetAlpha(), 1)
	ns:SetEnabled(false); open(); eq(win:IsShown(), false); eq(MerchantFrame:IsVisible(), true); MerchantFrame:Hide(); ns:SetEnabled(true)
	style(true); open(); eq(ns:SetEnabled(false), true); eq(win:IsShown(), true, "still ours"); eq(M.vendor, true); open(); eq(win:IsShown(), true); eq(MerchantFrame:IsShown(), false); eq(ns:SetEnabled(true), nil); ns.db.openBags = true; win:Hide()
end)
print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
