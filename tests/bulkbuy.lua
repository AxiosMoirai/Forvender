-- A small stand-in for the client: a vendor, bags, timers and frames. Rules follow what was measured on Forever:
-- a purchase over the per-call cap buys nothing and raises "Internal Bag Error".
-- lua5.1 tests/bulkbuy.lua   (from the project folder). bulkbuy_host.lua stands in for the rest of the addon.
local realG = _G
local passed, failed = 0, 0

local function World(spec)
	local W = { time = 0, timers = {}, frames = {}, chat = {}, calls = {}, queue = {}, money = spec.money or 1e6,
		latency = spec.latency or 0.4, bags = {}, shown = true }
	local items = spec.items
	local byID = {}
	for _, it in ipairs(items) do byID[it.id] = it end
	for b = 0, 4 do W.bags[b] = { size = (spec.bags or { [0] = 16 })[b] or 0, family = (spec.families or {})[b] or 0, c = {} } end
	for _, h in ipairs(spec.held or {}) do W.bags[h[1]].c[h[2]] = { id = h[3], n = h[4] } end

	local G = setmetatable({}, { __index = realG })
	G._G = G
	W.G = G
	local M = {}
	local function frame(kind, parent)
		local f = setmetatable({ kind = kind, parent = parent, vis = true, scripts = {}, ev = {}, points = {}, w = 0, h = 0 }, { __index = M })
		W.frames[#W.frames + 1] = f
		return f
	end
	for name in ([[SetFrameStrata SetClampedToScreen EnableGamePadButton SetFont SetWordWrap SetJustifyH SetMaxLetters
		SetNumeric SetAutoFocus EnableMouse EnableMouseWheel SetBackdrop SetPropagateKeyboardInput HighlightText
		SetFrameLevel ClearAllPoints SetAlpha SetAllPoints]]):gmatch("%S+") do
		M[name] = function(s, ...) s["_" .. name] = { ... } end
	end
	function M:SetBackdropColor(...) self.bg = { ... } end
	function M:SetBackdropBorderColor(...) self.edge = { ... } end
	function M:SetTexture(t) self.texture = t end
	function M:SetTextColor(...) self.color = { ... } end
	function M:GetFrameLevel() return 1 end
	function M:SetSize(w, h) self.w, self.h = w, h end
	function M:SetWidth(w) self.w = w end
	function M:GetWidth() return self.w end
	function M:SetPoint(...) self.points = { ... } end
	function M:SetText(t) self.text_ = tostring(t); if self.kind == "Font" then self.text = tostring(t) end end
	function M:GetText() return self.text_ or "" end
	function M:SetScript(n, f) self.scripts[n] = f end
	function M:RegisterEvent(e) self.ev[e] = true end
	function M:UnregisterEvent(e) self.ev[e] = nil end
	function M:GetID() return self.id end
	function M:IsShown() return self.vis end
	function M:Show() self.vis = true end
	function M:Hide() local was = self.vis; self.vis = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
	function M:SetShown(v) if v then self:Show() else self:Hide() end end
	function M:HasFocus() return self.focus == true end
	function M:SetFocus() self.focus = true; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
	function M:ClearFocus() if self.focus then self.focus = false; self.scripts.OnEditFocusLost(self) end end
	function M:CreateFontString() return frame("Font", self) end
	function M:CreateTexture() return frame("Texture", self) end
	G.CreateFrame = function(kind, name, parent) local f = frame(kind, parent); if name then G[name] = f end; return f end
	G.UIParent = frame("Frame"); G.UISpecialFrames = {}
	G.STANDARD_TEXT_FONT = "font"
	G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) W.chat[#W.chat + 1] = t end }
	G.ERR_INV_FULL, G.ERR_INTERNAL_BAG_ERROR, G.ERR_NOT_ENOUGH_MONEY = "Inventory is full.", "Internal Bag Error", "You don't have enough money."
	G.NUM_BAG_SLOTS = 4
	G.bit = { band = function(a, b) local r, p = 0, 1; while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end; a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end; return r end }
	G.GetTime = function() return W.time end
	G.GetMoney = function() return W.money end
	G.IsShiftKeyDown = function() return false end
	G.InCombatLockdown = function() return false end
	G.unpack = unpack
	local function after(s, f, rep) local t = { due = W.time + s, f = f, rep = rep }; function t:Cancel() self.dead = true end; W.timers[#W.timers + 1] = t; return t end
	G.C_Timer = { NewTimer = function(s, f) return after(s, f) end, NewTicker = function(s, f) return after(s, f, s) end }
	G.C_AddOns = { IsAddOnLoaded = function(n) return n == "Forvender" and spec.vendorDeck or false end }
	G.C_CurrencyInfo = {
		GetCoinTextureString = function(c) return ("%dg %ds %dc"):format(c / 10000, c / 100 % 100, c % 100) end,
		GetCurrencyInfo = function() return { quantity = spec.currency or 0 } end,
	}
	local function count(id) local n = 0; for _, b in pairs(W.bags) do for _, c in pairs(b.c) do if c.id == id then n = n + c.n end end end; return n end
	W.count = count
	G.C_Item = {
		GetItemMaxStackSizeByID = function(id) return byID[id].stack end,
		GetItemInfoInstant = function(id) return id, "", "", byID[id].equip or "" end,
		GetItemFamily = function(id) return byID[id].family or 0 end,
		GetItemInfo = function(id) return byID[id].name end,
		GetItemCount = count,
	}
	G.C_Container = {
		GetContainerNumSlots = function(b) return W.bags[b].size end,
		GetContainerNumFreeSlots = function(b) local n = W.bags[b].size; for _ in pairs(W.bags[b].c) do n = n - 1 end; return n, W.bags[b].family end,
		GetContainerItemInfo = function(b, s) local c = W.bags[b].c[s]; return c and { itemID = c.id, stackCount = c.n } end,
	}
	G.GetMerchantItemID = function(i) return items[i] and items[i].id end
	G.GetMerchantItemLink = function(i) return items[i] and "[" .. items[i].name .. "]" end
	G.GetMerchantItemMaxStack = function(i) return items[i].cap or items[i].stack end
	G.GetMerchantItemCostInfo = function(i) return items[i].cost and 1 or 0 end
	G.GetMerchantItemCostItem = function(i) return 1, items[i].cost, "|Hcurrency:9|h[Mark]|h", "Mark" end
	G.C_MerchantFrame = { GetItemInfo = function(i) local it = items[i]; return it and { name = it.name, price = it.price, stackCount = it.batch or 1, numAvailable = it.avail or -1, currencyID = it.currencyID, isPurchasable = true } end }
	function W.fire(e, ...) for _, f in ipairs(W.frames) do if f.ev[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end end end
	local function store(it, n)
		local plan = n
		local room = 0
		for b = 0, 4 do local bag = W.bags[b]; if bag.family == 0 or G.bit.band(it.family or 0, bag.family) ~= 0 then for s = 1, bag.size do local c = bag.c[s]; if not c then room = room + it.stack elseif c.id == it.id then room = room + it.stack - c.n end end end end
		if room < n then return false end
		for pass = 1, 2 do for b = 0, 4 do local bag = W.bags[b]; if bag.family == 0 or G.bit.band(it.family or 0, bag.family) ~= 0 then for s = 1, bag.size do local c = bag.c[s]
			if n > 0 then if pass == 1 and c and c.id == it.id then local a = math.min(n, it.stack - c.n); c.n = c.n + a; n = n - a elseif pass == 2 and not c then local a = math.min(n, it.stack); bag.c[s] = { id = it.id, n = a }; n = n - a end end end end end end
		return true
	end
	G.BuyMerchantItem = function(i, q)
		assert(W.shown, "bought with the vendor closed")
		local it = items[i]; local batch = it.batch or 1
		W.calls[#W.calls + 1] = q or "batch"
		local n = q or batch
		if spec.silent and #W.calls >= spec.silent then return end
		W.queue[#W.queue + 1] = { due = W.time + W.latency, f = function()
			local cost = it.price * n / batch
			if n > (it.cap or it.stack) and n > batch or n % batch ~= 0 then return W.fire("UI_ERROR_MESSAGE", 1, "Internal Bag Error") end
			if it.avail == 0 then return W.fire("UI_ERROR_MESSAGE", 1, "Sold out") end
			if W.money < cost then return W.fire("UI_ERROR_MESSAGE", 1, G.ERR_NOT_ENOUGH_MONEY) end
			if not store(it, n) then return W.fire("UI_ERROR_MESSAGE", 1, G.ERR_INV_FULL) end
			W.money = W.money - cost
			if it.avail then it.avail = it.avail - n / batch; if it.avail == 0 then table.remove(items, i) end end
			W.fire("PLAYER_MONEY"); W.fire("BAG_UPDATE_DELAYED"); W.fire("MERCHANT_UPDATE")
		end }
	end
	function W.tick(s)
		local stop = W.time + s
		while W.time < stop - 1e-9 do
			W.time = W.time + 0.05
			for _, list in ipairs({ W.queue, W.timers }) do
				for k = #list, 1, -1 do if list[k].dead then table.remove(list, k) end end
				local due = {}
				for _, t in ipairs(list) do if t.due <= W.time + 1e-9 then due[#due + 1] = t end end
				for _, t in ipairs(due) do if not t.dead then if t.rep then t.due = t.due + t.rep else t.dead = true end; t.f() end end
			end
		end
	end
	function W.close() W.shown = false; W.fire("MERCHANT_CLOSED") end
	-- the default vendor window
	G.MerchantFrame = frame("Frame"); G.MerchantFrame.selectedTab = 1; G.MERCHANT_ITEMS_PER_PAGE = 10
	for i = 1, 10 do G["MerchantItem" .. i] = frame("Frame"); local b = frame("Button"); b.id = i; b.vis = items[i] ~= nil; G["MerchantItem" .. i .. "ItemButton"] = b end
	G.hooksecurefunc = function(name, f) W.hook = f end
	local ns = {}
	W.done = {}
	if not spec.noFire then function ns:Fire(e, o) assert(e == "ORDER_DONE" and not ns.BulkBuy:IsBuying()); W.done[#W.done + 1] = o end end
	for _, file in ipairs({ "tests/bulkbuy_host.lua", "Forvender/Modules/BulkBuy.lua" }) do
		local chunk = assert(loadfile(file)); setfenv(chunk, G); chunk("BulkBuyForever", ns)
	end
	W.fire("PLAYER_LOGIN")
	W.ns, W.slot = ns, ns.window.pickerSlot
	if W.hook then W.hook() end
	function W.press(...) for _, k in ipairs({ ... }) do W.slot.scripts.OnGamePadButtonDown(W.slot, k); W.slot.scripts.OnGamePadButtonUp(W.slot, k) end end
	function W.open(i) return ns.BulkBuy:Open({ index = i }) end
	function W.find(kind, pat) for _, f in ipairs(W.frames) do if f.kind == kind and (f.text or f.text_ or ""):find(pat) then local p, ok = f, true; while p do ok = ok and p.vis; p = p.parent end; if ok then return f end end end end
	function W.edit() for _, f in ipairs(W.frames) do if f.kind == "EditBox" then return f end end end
	function W.amount() return tonumber(W.edit():GetText()) end
	function W.list() return table.concat(W.calls, ",") end
	return W
end

local only = arg[1]
local function test(name, f)
	if only and not name:find(only, 1, true) then return end
	local ok, err = xpcall(f, debug.traceback)
	if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n" .. err) end
end
local function eq(a, b, what) if a ~= b then error((what or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local U, D, L, R, A, B, X, Y, LB, RB = "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT", "PAD1", "PAD2", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER"
local thread = { id = 1, name = "Thread", price = 10, stack = 20 }
local function T(t) local r = {}; for k, v in pairs(thread) do r[k] = v end; for k, v in pairs(t or {}) do r[k] = v end; return r end

test("200 thread goes as ten full stacks", function()
	local W = World{ items = { T() } }
	W.open(1); eq(W.amount(), 1); W.press(RB, RB); eq(W.amount(), 200)
	W.press(A); eq(W.list(), "20,20,20", "ahead of the bags"); W.tick(5)
	eq(W.list(), "20,20,20,20,20,20,20,20,20,20"); eq(W.count(1), 200); eq(W.money, 1e6 - 2000); eq(W.slot.vis, false)
	assert(W.chat[1]:find("bought 200"), W.chat[1])
end)
test("41 is 20, 20, 1", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(U, U, R, A); W.tick(3); eq(W.list(), "20,20,1"); eq(W.count(1), 41)
end)
test("steps snap to stacks, min, max, floor", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(U); eq(W.amount(), 20); W.press(R); eq(W.amount(), 21); W.press(D); eq(W.amount(), 20)
	W.press(D); eq(W.amount(), 1); W.press(L); eq(W.amount(), 1); W.press(Y); eq(W.amount(), 320); W.press(X); eq(W.amount(), 1)
end)
test("holding the D-pad repeats until released", function()
	local W = World{ items = { T() } }
	W.open(1); W.slot.scripts.OnGamePadButtonDown(W.slot, R); W.tick(1); assert(W.amount() > 5)
	W.slot.scripts.OnGamePadButtonUp(W.slot, R); local n = W.amount(); W.tick(1); eq(W.amount(), n)
end)
test("bundles: arrows sold 200 at a time", function()
	local W = World{ items = { T{ price = 50, stack = 200, batch = 200 } } }
	W.open(1); eq(W.amount(), 200); W.press(R, R); eq(W.amount(), 600); W.press(A); W.tick(4)
	eq(W.list(), "200,200,200"); eq(W.money, 1e6 - 150)
end)
test("bundles: spices five at a time, typed 32 rounds up to 35", function()
	local W = World{ items = { T{ price = 50, batch = 5 } } }
	W.open(1); local e = W.edit(); e:SetFocus(); e:SetText("32"); e.scripts.OnEnterPressed(e); eq(W.amount(), 35)
	W.press(A); W.tick(3); eq(W.list(), "20,15"); eq(W.count(1), 35)
end)
test("bundle that does not divide the cap", function()
	local W = World{ items = { T{ price = 60, batch = 6 } } }
	W.open(1); W.press(R, R, R, R, A); W.tick(3); eq(W.list(), "18,12"); eq(W.count(1), 30)
end)
test("typing then Max is not overwritten by the typed number", function()
	local W = World{ items = { T() } }
	W.open(1); local e = W.edit(); e:SetFocus(); e:SetText("7"); W.press(Y); eq(W.amount(), 320)
end)
test("typing then A buys the typed number; junk and huge numbers clamp", function()
	local W = World{ items = { T() } }
	W.open(1); local e = W.edit(); e:SetFocus(); e:SetText("33"); W.press(A); W.tick(3); eq(W.count(1), 33)
	W.open(1); e:SetFocus(); e:SetText(""); e:ClearFocus(); eq(W.amount(), 1); e:SetFocus(); e:SetText("99999"); e:ClearFocus(); eq(W.amount(), 320 - 33)
end)
test("max held by money, bags, partial stacks, stock", function()
	local W = World{ items = { T() }, money = 555 }; W.open(1); W.press(Y); eq(W.amount(), 55); assert(W.find("Font", "money"))
	W = World{ items = { T() }, bags = { [0] = 2 }, held = { { 0, 1, 1, 5 } } }; W.open(1); W.press(Y); eq(W.amount(), 35); assert(W.find("Font", "bag space"))
	W = World{ items = { T{ avail = 3 } } }; W.open(1); W.press(Y); eq(W.amount(), 3); assert(W.find("Font", "vendor stock"))
end)
test("special bags count only for what they hold", function()
	local sp = { bags = { [0] = 1, [1] = 10 }, families = { [1] = 2 } }
	sp.items = { T() }; local W = World(sp); W.open(1); W.press(Y); eq(W.amount(), 20)
	sp.items = { T{ family = 2 } }; W = World(sp); W.open(1); W.press(Y); eq(W.amount(), 220)
	sp.items = { T{ family = 2, stack = 1, equip = "INVTYPE_BAG" } }; W = World(sp); W.open(1); W.press(Y); eq(W.amount(), 1)
end)
test("nothing affordable: A does nothing and says why", function()
	local W = World{ items = { T() }, money = 5 }
	W.open(1); eq(W.amount(), 0); W.press(U, R, A); eq(W.list(), ""); assert(W.find("Font", "can't buy any: money"))
end)
test("large total asks first, and a double tap cannot confirm", function()
	local W = World{ items = { T{ price = 5000 } } }
	W.open(1); W.press(U, A); eq(W.list(), ""); assert(W.find("Font", "for this price")); W.press(A); eq(W.list(), "")
	W.press(B); eq(W.amount(), 20); W.press(A); W.tick(0.5); W.press(A); W.tick(2); eq(W.count(1), 20)
end)
test("half the purse asks first, pennies do not", function()
	local W = World{ items = { T() }, money = 3000 }; W.open(1); W.press(Y, A); eq(W.list(), "")
	W = World{ items = { T() }, money = 100 }; W.open(1); W.press(Y, A); W.tick(1); eq(W.count(1), 10)
end)
test("other currency always asks, is capped by what is owned, one call at a time", function()
	local W = World{ items = { T{ price = 0, cost = 2 } }, currency = 90 }
	W.open(1); W.press(Y); eq(W.amount(), 45); W.press(A); eq(W.list(), ""); W.tick(0.5); W.press(A); eq(W.list(), "20"); W.tick(3); eq(W.list(), "20,20,5")
end)
test("currency bundles buy one batch per call", function()
	local W = World{ items = { T{ price = 0, cost = 1, batch = 5 } }, currency = 3 }
	W.open(1); W.press(Y); eq(W.amount(), 15); W.press(A); W.tick(0.5); W.press(A); W.tick(3); eq(W.list(), "batch,batch,batch"); eq(W.count(1), 15)
end)
test("vendor closes mid-order: nothing more is sent, what arrived is counted", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(RB, A); W.tick(0.2); W.close(); W.tick(4); eq(W.list(), "20,20,20"); eq(W.count(1), 60); eq(W.slot.vis, false)
	assert(W.chat[1]:find("stopped at 60 of 100"), W.chat[1]); eq(#W.chat, 1)
	W.shown = true; eq(W.open(1), true, "opens again")
end)
test("B stops an order", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(RB, RB, A); W.tick(0.5); W.press(B); local n = #W.calls; W.tick(3); eq(#W.calls, n); eq(W.count(1), n * 20)
	assert(W.find("Font", "Bought " .. n * 20 .. " of 200")); W.press(B); eq(W.slot.vis, false)
end)
test("bags filling mid-order stops with the game's reason", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(RB, RB, A); W.tick(0.5); for s = 1, 16 do W.bags[0].c[s] = W.bags[0].c[s] or { id = 99, n = 1 } end
	W.tick(6); assert(W.chat[1]:find("Inventory is full"), W.chat[1]); assert(#W.calls < 10)
end)
test("silent vendor times out and is not asked again", function()
	local W = World{ items = { T() }, silent = 2 }
	W.open(1); W.press(RB, A); W.tick(8); assert(#W.calls <= 4); assert(W.chat[1]:find("stopped at 20 of 100"), W.chat[1])
end)
test("limited item selling out never buys its neighbour", function()
	local W = World{ items = { T{ avail = 40 }, T{ id = 2, name = "Pricey", price = 9 } } }
	W.open(1); W.press(Y, A); W.tick(4); eq(W.count(1), 40); eq(W.count(2), 0)
end)
test("slot now holds another item mid-order: stops", function()
	local items = { T(), T{ id = 2, name = "Other" } }
	local W = World{ items = items }; W.open(1); W.press(RB, RB, A); W.tick(0.2); table.remove(items, 1); W.queue = {}; W.fire("BAG_UPDATE_DELAYED")
	W.tick(6); eq(#W.calls, 3); eq(W.count(2), 0)
end)
test("money dropping while confirming returns to picking", function()
	local W = World{ items = { T{ price = 5000 } } }
	W.open(1); W.press(U, A); W.money = 20000; W.fire("PLAYER_MONEY"); eq(W.amount(), 4); W.tick(1); eq(W.list(), "")
end)
test("mouse: + on the vendor window, then buttons", function()
	local W = World{ items = { T() } }
	local plus = W.find("Button", "^%+$"); plus.scripts.OnClick(plus); eq(W.slot.vis, true)
	local function click(t) W.find("Font", t).parent.parent.scripts.OnClick() end
	click("^%+20$"); click("^%+$"); eq(W.amount(), 21); click("^Buy$"); W.tick(3); eq(W.count(1), 21)
end)
test("Escape closes, triggers pass through, no listeners left", function()
	local W = World{ items = { T() } }
	W.open(1); W.slot.scripts.OnGamePadButtonDown(W.slot, "PADRTRIGGER"); eq(W.slot._SetPropagateKeyboardInput[1], true)
	W.press(R); eq(W.slot._SetPropagateKeyboardInput[1], false); W.slot:Hide(); eq(W.ns.BulkBuy:IsOpen(), false)
	for _, f in ipairs(W.frames) do eq(f.ev.BAG_UPDATE_DELAYED, nil); eq(f.ev.UI_ERROR_MESSAGE, nil) end
end)
test("an order is announced once, with what arrived and what it cost", function()
	local W = World{ items = { T() } }
	W.open(1); W.press(RB, RB, A); W.tick(5); eq(#W.done, 1); local o = W.done[1]; eq(o.count, 200); eq(o.cost, 2000); eq(o.itemID, 1); eq(o.name, "Thread"); eq(o.otherCosts, nil)
	W = World{ items = { T{ price = 50, batch = 5 } } }; W.open(1); W.press(R, R, A); W.tick(2); eq(W.done[1].count, 15); eq(W.done[1].cost, 150)
	W = World{ items = { T() } }; W.open(1); W.press(RB, A); W.tick(0.2); W.close(); W.tick(4); eq(#W.done, 1); eq(W.done[1].count, 60); eq(W.done[1].cost, 600)
	W = World{ items = { T{ price = 0, cost = 2 } }, currency = 90 }; W.open(1); W.press(R, R, A); W.tick(0.5); W.press(A); W.tick(2); eq(W.done[1].otherCosts[1].value, 6); eq(W.done[1].cost, 0)
end)
test("nothing arrived: nothing announced; no Fire: no error", function()
	local W = World{ items = { T() }, silent = 1 }; W.open(1); W.press(A); W.tick(8); eq(#W.done, 0); eq(#W.chat, 1)
	W = World{ items = { T() }, noFire = true }; W.open(1); W.press(A); W.tick(2); eq(W.count(1), 1)
end)
test("uncountable: announced when no error came, not after any error", function()
	local W = World{ items = { T{ currencyID = 7 } }, silent = 1 }; W.open(1); W.press(A); W.tick(3); eq(#W.done, 1); eq(W.done[1].count, 1); eq(W.done[1].cost, 10)
	W = World{ items = { T{ currencyID = 7 } }, silent = 1 }; W.open(1); W.press(A); W.fire("UI_ERROR_MESSAGE", 1, "Some new error"); W.tick(3); eq(#W.done, 0)
end)
test("stands aside when Forvender is loaded", function()
	local W = World{ items = { T() }, vendorDeck = true }; eq(W.hook, nil)
end)

if arg[2] then -- write what the picker shows, for the preview
	local W = World{ items = { T{ name = "Silken Thread", price = 500, texture = 1 } }, money = 252702, held = { { 0, 1, 1, 18 }, { 0, 2, 1, 20 } } }
	W.open(1); if arg[2] == "confirm" then W.press(RB, RB, A) else W.press(RB, RB) end
	local ids = {}; for i, f in ipairs(W.frames) do ids[f] = i end
	local out = io.open(arg[3], "w")
	for i, f in ipairs(W.frames) do local p, ok = f, false; local vis = true; while p do vis = vis and p.vis; if p == W.slot then ok = true end; p = p.parent end
		if ok and vis then local pt = f._SetAllPoints and { "ALL", f._SetAllPoints[1] } or f.points
			out:write(table.concat({ i, f.kind, f.w, f.h, tostring(pt[1]), ids[pt[2]] or 0, tostring(pt[3]), pt[4] or 0, pt[5] or 0, f._SetFont and f._SetFont[2] or 0,
				table.concat(f.bg or {}, ","), table.concat(f.edge or {}, ","), table.concat(f.color or {}, ","), (f.kind == "Font" and f.text or f.text_ or ""), ids[W.slot] }, "\t") .. "\n") end end
	out:close()
end
print(passed .. " passed, " .. failed .. " failed"); os.exit(failed == 0 and 0 or 1)
