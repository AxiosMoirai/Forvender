-- Forever Profiteer's buttons beside the vendor window, as part of ours. Its "Sell vendor-best" becomes a category on
-- the Sell tab, and its two shopping buttons become rows at the bottom of the column. That addon still decides what
-- is on its list and does the selling; we call its running functions and hold none of its code.
-- Without it, or if a later version of it no longer has what we call, nothing here shows and its buttons stay.
local ADDON, ns = ...

local UI, Items = ns.UI, ns.Items

local Profiteer = {}
ns.Profiteer = Profiteer

local SPOT = "merchantButtonsOff" -- the name it saves the place of its vendor buttons under
local holder -- the frame that holds those buttons, once it has made it
local ready -- true when it is running and has everything we call

local function Has(object, ...)
	for i = 1, select("#", ...) do
		if type(object) ~= "table" or type(object[select(i, ...)]) ~= "function" then
			return false
		end
	end
	return true
end

---------------------------------------------------------------------------------------------------------------
-- Its floating buttons
---------------------------------------------------------------------------------------------------------------

local nowhere = CreateFrame("Frame", nil, UIParent)
nowhere:Hide()

-- Its frame stays "shown" in here, so that addon goes on keeping the buttons up to date; they just can't be seen.
-- Its place and size are left alone, because it saves where you dragged it.
local function MoveTo(parent)
	if holder and holder:GetParent() ~= parent then
		local strata, level = holder:GetFrameStrata(), holder:GetFrameLevel()
		holder:SetParent(parent)
		holder:SetFrameStrata(strata)
		holder:SetFrameLevel(level)
	end
end

local function Place()
	MoveTo(ready and ns.window:IsShown() and nowhere or UIParent)
end
ns:On("WINDOW_SHOWN", Place)
ns:On("WINDOW_HIDDEN", Place)

---------------------------------------------------------------------------------------------------------------
-- Vendor-best
---------------------------------------------------------------------------------------------------------------

local function Stacks(kind)
	local list = {}
	for _, stack in ipairs(ForeverProfiteer.Selling:Stacks(kind.id, kind.vkey, true)) do
		if stack.bound or not kind.bound then
			list[#list + 1] = stack
		end
	end
	return list
end

-- Its list of what to sell is its own, but our rules hold too: no favorites, nothing you chose to keep on the Junk
-- tab, and nothing that can still be refunded. Those join the items you took off its list, only while fn runs.
local function WithOurRules(kinds, fn)
	local keep = {}
	for _, kind in ipairs(kinds) do
		keep[kind.id] = ns.db.junkMarks[kind.id] == false or ns.Favorites:Keeps(kind.id) or keep[kind.id]
		for _, stack in ipairs(Stacks(kind)) do
			keep[kind.id] = keep[kind.id] or Items.IsRefundable(stack)
		end
	end
	local selling = ForeverProfiteer.Selling
	local own = selling.vbSkip
	selling.vbSkip = setmetatable({}, { __index = function(_, id) return keep[id] or own[id] end })
	local ok, problem = pcall(fn, keep)
	selling.vbSkip = own
	if not ok then
		error(problem, 0)
	end
end

local function Read(items)
	local addon = ForeverProfiteer
	if addon.db.merchantVendorBest == false then
		return nil -- its button is switched off in its settings
	end
	local rows = addon.Analyzer:Rows("bags")
	local _, _, _, all = addon.Selling:VendorBestList(rows)
	local bySlot = {}
	for _, item in ipairs(items) do
		item.best = nil
		bySlot[item.key] = item
	end
	local best = { items = {}, stacks = 0 }
	WithOurRules(all, function(keep)
		local list, total, names, kinds = addon.Selling:VendorBestList(rows)
		best.now, best.total, best.count = #list, total, names
		for _, kind in ipairs(kinds) do
			for _, stack in ipairs(keep[kind.id] and {} or Stacks(kind)) do
				local item = bySlot[("sell:%d:%d"):format(stack.bag, stack.slot)]
				if item and not item.best then
					item.best = kind.skip and "keep" or "sell"
					best.items[#best.items + 1] = item
					best.stacks = best.stacks + (kind.skip and 0 or 1)
				end
			end
		end
	end)
	return best.items[1] and best or nil
end

-- What it would sell now, or nil: items (among those given; each gets item.best = "sell" or "keep"), count (kinds of
-- item, as on its button), now (stacks one press sells), stacks (all of them) and total (copper for `now`).
function Profiteer:Best(items)
	if not ready then
		return nil
	end
	local ok, best = pcall(Read, items)
	if ok then
		return best
	end
	ready = false -- it changed; its own buttons come back
	Place()
	geterrorhandler()(best)
end

-- Takes an item off its list or puts it back, like the ticks on its button. That addon forgets it when you log out.
function Profiteer:Toggle(item)
	ForeverProfiteer.Selling.vbSkip[item.itemID] = item.best == "sell" or nil
	ns.window:Refresh()
end

-- It sells at most 12 stacks at a time, never twice within two seconds, and says in chat what came of it.
local function Sell()
	local addon = ForeverProfiteer
	local rows = addon.Analyzer:Rows("bags")
	local _, _, _, kinds = addon.Selling:VendorBestList(rows)
	WithOurRules(kinds, function() addon.Selling:SellAllVendorBest(rows, true) end) -- true: we have asked already
end

function Profiteer:AskSell()
	if ns.Favorites:StopsBulk() then
		return
	end
	local best = self:Best(Items.Sell())
	if not best or best.now == 0 then
		return
	elseif ForeverProfiteer.db.vendorBestNoAsk then -- your choice in its settings
		Sell()
		return
	end
	-- On its list: what a vendor pays more for than the auction house after its cut, what has no auction price, and what
	-- you marked there as "Always vendor". The text has to be true for all three.
	local text = ("%d %s for %s"):format(best.now, best.now == 1 and "stack" or "stacks", UI.Money(best.total))
		.. "\nForever Profiteer says these are better sold to a vendor than at the auction house."
	if best.now < best.stacks then
		text = text .. ("\n%d more stay for the next time, so you can still buy these back."):format(best.stacks - best.now)
	end
	ns.Confirm:Ask({ title = "Sell vendor-best?", text = text, { "A", "Sell all", function()
		local fresh = self:Best(Items.Sell())
		if fresh and fresh.now == best.now and fresh.total == best.total then
			Sell()
		else
			self:AskSell() -- the bags or its prices changed while you were reading
		end
	end } })
end

---------------------------------------------------------------------------------------------------------------
-- "Buy list supplies" and "Sell list"
---------------------------------------------------------------------------------------------------------------

local LISTS = {
	{
		key = "supplies", tab = "buy", label = "^Buy list supplies", name = "Shopping list", verb = "Buy",
		icon = "Interface\\Icons\\INV_Misc_Note_01", title = "Buy what your list needs?",
		text = "From your Forever Profiteer shopping list, for ", run = function() ForeverProfiteer.Merchant:BuyListSupplies() end,
	},
	{
		key = "selllist", tab = "sell", label = "^Sell list", name = "Sell list", verb = "Sell",
		icon = "Interface\\Icons\\INV_Misc_Note_02", title = "Sell your sell list?",
		text = "From your Forever Profiteer sell list, for ", run = function() ForeverProfiteer.Merchant:SellList(false) end,
	},
}

-- That addon's button for one of those, while it has something to do, and the amount written on it.
local function Button(info)
	for _, child in ipairs(ready and holder and holder:IsShown() and { holder:GetChildren() } or {}) do
		local label = child:IsShown() and type(child.text) == "table" and child.text.GetText and child.text:GetText()
		if label and label:find(info.label) and child:IsEnabled() then
			return child, label:match("· (.+)$") or ""
		end
	end
end

-- Rows for the bottom of the category column.
function Profiteer:SideRows(tab)
	local list = {}
	for _, info in ipairs(LISTS) do
		local button, amount = Button(info)
		if button and info.tab == tab then
			list[#list + 1] = {
				key = info.key, name = info.name, note = amount, icon = info.icon, verb = info.verb,
				action = function()
					if info.key == "selllist" and ns.Favorites:StopsBulk() then
						return
					end
					ns.Confirm:Ask({ title = info.title, text = info.text .. amount, { "A", info.verb, info.run } })
				end,
			}
		end
	end
	return list
end

---------------------------------------------------------------------------------------------------------------
-- Keeping up with it
---------------------------------------------------------------------------------------------------------------

local function Redraw()
	if ready and ns.window:IsShown() then
		ns.window:Refresh()
	end
end

local since, drawn = 0, ""
ns.window:HookScript("OnUpdate", function(_, elapsed)
	since = since + elapsed
	if ready and since > 0.3 then -- its two lists are worked out a moment after the vendor opens
		since = 0
		local now = ""
		for _, info in ipairs(LISTS) do
			local button, amount = Button(info)
			now = now .. (button and amount or "-") .. "/"
		end
		if now ~= drawn then
			drawn = now
			Redraw()
		end
	end
end)

function Profiteer:Connect()
	local addon = ForeverProfiteer
	ready = C_AddOns.IsAddOnLoaded("ForeverProfiteer") and Has(addon, "On") and type(addon.db) == "table"
		and Has(addon.Analyzer, "Rows") and Has(addon.Widgets, "PlaceBeside")
		and Has(addon.Selling, "SetItems", "Stacks", "VendorBestList", "SellAllVendorBest") and type(addon.Selling.vbSkip) == "table"
		and Has(addon.Merchant, "BuyListSupplies", "SellList") or false
	if not ready then
		return
	end
	-- Its frame has no name. It passes through here each time a vendor opens.
	hooksecurefunc(addon.Widgets, "PlaceBeside", function(frame, _, key)
		if key == SPOT then
			holder = frame
			Place()
		end
	end)
	-- While our window is open, that addon counts favorites among the items it never sells. This covers its sell list and
	-- the selling it can do by itself. Its two lists are read through these; nothing is written to them.
	local function Keeps(_, id)
		return ns.window:IsShown() and ns.Favorites:Keeps(id) or nil
	end
	if not getmetatable(addon.Selling.vbSkip) then
		setmetatable(addon.Selling.vbSkip, { __index = Keeps })
	end
	local setItems = addon.Selling.SetItems
	addon.Selling.SetItems = function(...)
		return setmetatable(setItems(...), { __index = Keeps })
	end
	addon:On("ROWS_READY", Redraw)
	addon:On("MERCHANT_STATE", Redraw)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function() Profiteer:Connect() end)
