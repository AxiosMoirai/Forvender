-- Bulk buying: a quantity picker, and an engine that splits a big order into the largest purchases the
-- vendor accepts. Needs ns.window.pickerSlot, ns.Input, ns.UI, ns.Theme and ns.Hints, which the Forvender
-- window provides, or Host.lua when this runs as an addon of its own.
--
-- What the client does (measured by other addon authors on Forever, not by us):
--   * BuyMerchantItem(index, n): n counts items, not batches.
--   * n may not pass GetMerchantItemMaxStack(index). 21 of a 20-stack item buys nothing ("Internal Bag Error").
--   * Purchases of 20, 20 and 1 sent in the same frame all arrive.
local ADDON, ns = ...

local BulkBuy = {}
ns.BulkBuy = BulkBuy

BulkBuy.config = {
	confirmCopper = 5 * 10000, -- ask first when the total is at least this much (5 gold)
	confirmShare = 0.5, -- or at least this share of the player's money...
	confirmShareFloor = 1000, -- ...once the total is at least this much (10 silver)
	inFlight = 3, -- purchases sent ahead of the bags catching up
	timeout = 5, -- seconds without progress before giving up
	settle = 1.5, -- seconds to let purchases already sent arrive after a stop
	confirmGuard = 0.4, -- seconds the confirm step ignores A, so a double tap cannot buy
}
local config = BulkBuy.config

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local function Say(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cffffd200Bulk Buy|r: " .. text)
end

---------------------------------------------------------------------------------------------------------------
-- What can be bought
---------------------------------------------------------------------------------------------------------------

local function StackSize(itemID, fallback)
	local size = C_Item.GetItemMaxStackSizeByID(itemID)
	return size and size > 0 and size or fallback
end

-- How many more of the item fit in the bags: empty slots in bags that take it, plus gaps on partial stacks.
local function BagRoom(itemID, stack)
	local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
	-- For a bag, the family is what it holds, not where it fits.
	local family = equipLoc ~= "INVTYPE_BAG" and C_Item.GetItemFamily(itemID) or 0
	local lastNormal = NUM_BAG_SLOTS or 4
	local room = 0
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or lastNormal do
		local free, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
		local fits = not bagFamily or bagFamily == 0 or bit.band(family, bagFamily) ~= 0
		if bag > lastNormal then -- a reagent bag, if this client has one
			fits = select(17, C_Item.GetItemInfo(itemID)) == true
		end
		if fits then
			room = room + (free or 0) * stack
		end
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local held = C_Container.GetContainerItemInfo(bag, slot)
			if held and held.itemID == itemID and held.stackCount < stack then
				room = room + stack - held.stackCount
			end
		end
	end
	return room
end

-- Items or currencies the vendor wants for one batch: { { value, texture, name, owned } }.
local function OtherCosts(index)
	local costs = {}
	for i = 1, GetMerchantItemCostInfo(index) or 0 do
		local texture, value, link, currencyName = GetMerchantItemCostItem(index, i)
		if value and value > 0 then
			local owned
			local currencyID = link and link:match("currency:(%d+)")
			local costItemID = link and link:match("item:(%d+)")
			if currencyID then
				local info = C_CurrencyInfo.GetCurrencyInfo(tonumber(currencyID))
				owned = info and info.quantity
			elseif costItemID then
				owned = C_Item.GetItemCount(tonumber(costItemID))
			end
			costs[#costs + 1] = {
				value = value,
				texture = texture,
				name = currencyName or (link and link:match("%[(.-)%]")) or "?",
				owned = owned,
			}
		end
	end
	return costs
end
BulkBuy.OtherCosts = OtherCosts

-- Everything about one vendor item, read fresh. nil when the slot is empty.
--   batch    items per sale (arrows come 200 at a time); amounts are always whole batches
--   perCall  most items one BuyMerchantItem may ask for
--   most     most items the player can buy now, and `limit` says what holds it there
function BulkBuy:GetOffer(index)
	local info = C_MerchantFrame.GetItemInfo(index)
	if not info or not info.name then
		return nil
	end
	local offer = {
		index = index,
		itemID = GetMerchantItemID(index),
		link = GetMerchantItemLink(index),
		name = info.name,
		texture = info.texture,
		price = info.price or 0,
		batch = max(info.stackCount or 1, 1),
		costs = OtherCosts(index),
		stock = info.numAvailable and info.numAvailable >= 0 and info.numAvailable or nil,
	}
	local batch = offer.batch
	-- Something that is not an item (a currency, say) cannot be counted in the bags, so it sells one batch at a time.
	offer.countable = offer.itemID ~= nil and not info.currencyID
	local cap = max(GetMerchantItemMaxStack(index) or 1, 1)
	offer.perCall = max(cap - cap % batch, batch)
	-- Batches paid for with other items: one batch per purchase, as the default window does.
	offer.singleBatch = not offer.countable or (batch > 1 and #offer.costs > 0)
	if offer.singleBatch then
		offer.perCall = batch
	end
	offer.stack = offer.countable and StackSize(offer.itemID, cap) or batch
	offer.step = offer.stack > batch and max(offer.stack - offer.stack % batch, batch) or batch * 5

	local batches, limit = math.huge, nil
	local function Cap(n, why)
		if n < batches then
			batches, limit = max(n, 0), why
		end
	end
	if not offer.countable then
		Cap(1, "one at a time")
	else
		Cap(floor(BagRoom(offer.itemID, offer.stack) / batch), "bag space")
	end
	if offer.price > 0 then
		Cap(floor(GetMoney() / offer.price), "money")
	end
	for _, cost in ipairs(offer.costs) do
		if cost.owned then
			Cap(floor(cost.owned / cost.value), cost.name)
		end
	end
	if offer.stock then
		Cap(offer.stock, "vendor stock")
	end
	if info.isPurchasable == false then
		Cap(0, "you can't buy this")
	end
	offer.most, offer.limit = batches * batch, limit
	return offer
end

-- The purchases that make up `total`: full ones first, then the rest. Every one is whole batches.
function BulkBuy.Split(total, perCall)
	local calls = {}
	while total > 0 do
		local n = min(total, perCall)
		calls[#calls + 1] = n
		total = total - n
	end
	return calls
end

local function CostText(offer, amount)
	local batches = amount / offer.batch
	local parts = {}
	if offer.price > 0 then
		parts[1] = ns.UI.Money(offer.price * batches)
	end
	for _, cost in ipairs(offer.costs) do
		parts[#parts + 1] = ("%d |T%s:0|t %s"):format(cost.value * batches, tostring(cost.texture or 134400), cost.name)
	end
	return #parts > 0 and table.concat(parts, "  ") or "Free"
end

local function NeedsConfirm(offer, amount)
	if #offer.costs > 0 then
		return true
	end
	local total = offer.price * amount / offer.batch
	return total >= config.confirmCopper
		or (total >= config.confirmShareFloor and total >= GetMoney() * config.confirmShare)
end

---------------------------------------------------------------------------------------------------------------
-- Buying
---------------------------------------------------------------------------------------------------------------

-- The order being bought. No purchase is ever sent twice, so it can fall short but never buy too much.
local run
local events = CreateFrame("Frame")
local Refresh, OnRunEnded, Listen, StopListening

local STOP = {}
for _, key in ipairs({
	"ERR_INV_FULL", "ERR_BAG_FULL", "ERR_INTERNAL_BAG_ERROR", "ERR_NOT_ENOUGH_MONEY", "ERR_ITEM_MAX_COUNT",
	"ERR_VENDOR_SOLD_OUT", "ERR_VENDOR_TOO_FAR", "ERR_VENDOR_NOT_INTERESTED", "ERR_VENDOR_HATES_YOU",
}) do
	if type(_G[key]) == "string" then
		STOP[_G[key]] = true
	end
end

function BulkBuy:IsBuying()
	return run ~= nil
end

local function Received(r)
	if not r.offer.countable then
		return 0
	end
	return min(max(C_Item.GetItemCount(r.offer.itemID) - r.startCount, 0), r.sent)
end

-- Tells the rest of the addon what an order brought in, as one ORDER_DONE event.
local function Announce(r, got)
	local o = r.offer
	if not o.countable then
		-- Its arrival cannot be seen, so it counts as bought when it was sent and no error came back.
		got = not r.lastError and r.sent or 0
	end
	if got <= 0 or not ns.Fire then
		return
	end
	local batches = got / o.batch
	local otherCosts
	for i, cost in ipairs(o.costs) do
		otherCosts = otherCosts or {}
		otherCosts[i] = { value = cost.value * batches, texture = cost.texture, name = cost.name }
	end
	ns:Fire("ORDER_DONE", {
		itemID = o.itemID,
		link = o.link,
		name = o.name,
		icon = o.texture,
		count = got,
		cost = o.price * batches,
		otherCosts = otherCosts,
	})
end

local function Finish()
	local r = run
	run = nil
	if r.timer then
		r.timer:Cancel()
	end
	events:UnregisterEvent("UI_ERROR_MESSAGE")
	StopListening()
	local name = r.offer.link or r.offer.name
	local got = Received(r)
	Announce(r, got)
	if not r.offer.countable then
		Say(("asked the vendor for %s.%s"):format(name, r.reason and " " .. r.reason or ""))
	elseif got >= r.total then
		Say(("bought %d %s for %s."):format(got, name, CostText(r.offer, got)))
	else
		Say(("stopped at %d of %d %s. %s"):format(got, r.total, name, r.reason or ""))
	end
	OnRunEnded(got, r)
end

local function Arm(r, seconds, reason)
	if r.timer then
		r.timer:Cancel()
	end
	r.timer = C_Timer.NewTimer(seconds, function()
		if run == r then
			r.reason = r.reason or reason or r.lastError or "The vendor stopped answering."
			Finish()
		end
	end)
end

-- Sends nothing more. Purchases already sent may still arrive, so the count is taken a moment later.
local function Halt(reason)
	local r = run
	if not r or r.reason then
		return
	end
	r.reason = reason
	if r.offer.countable and Received(r) >= r.sent then
		Finish()
	else
		Arm(r, config.settle)
		Refresh()
	end
end

local function Pump()
	local r = run
	if not r then
		return
	end
	local got = Received(r)
	if got > r.got then
		r.got = got
		if not r.reason then
			Arm(r, config.timeout)
		end
	end
	if got >= r.total or (r.reason and got >= r.sent) then
		return Finish()
	end
	while run == r and not r.reason and r.nextCall <= #r.calls do
		local waiting, landed = 0, 0
		for i = 1, r.nextCall - 1 do
			landed = landed + r.calls[i]
			if landed > got then
				waiting = waiting + 1
			end
		end
		if waiting >= r.inFlight then
			break
		end
		-- A limited item selling out moves the list up, so never trust the slot number alone.
		local info = C_MerchantFrame.GetItemInfo(r.offer.index)
		if not info or GetMerchantItemID(r.offer.index) ~= r.offer.itemID then
			return Halt("The vendor's list changed.")
		elseif info.price ~= r.offer.price then
			return Halt("The price changed.")
		elseif info.numAvailable == 0 then
			return Halt("Sold out.")
		end
		local amount = r.calls[r.nextCall]
		r.nextCall = r.nextCall + 1
		r.sent = r.sent + amount
		if r.offer.singleBatch then
			BuyMerchantItem(r.offer.index) -- no amount means one batch
		else
			BuyMerchantItem(r.offer.index, amount)
		end
	end
	Refresh()
end

-- Buys `amount` of the vendor's item, no questions asked: the picker asks them. Returns false and why not.
function BulkBuy:Buy(index, amount)
	if run then
		return false, "Already buying."
	end
	local offer = self:GetOffer(index)
	if not offer then
		return false, "That item is gone."
	end
	amount = ceil(amount / offer.batch) * offer.batch
	if amount < offer.batch or amount > offer.most then
		return false, "Limited by " .. (offer.limit or "the vendor") .. "."
	end
	run = {
		offer = offer,
		total = amount,
		calls = BulkBuy.Split(amount, offer.perCall),
		nextCall = 1,
		sent = 0,
		got = 0,
		startCount = offer.countable and C_Item.GetItemCount(offer.itemID) or 0,
		-- Only plain gold purchases go ahead of the bags; the rest one at a time.
		inFlight = (offer.stock or #offer.costs > 0) and 1 or config.inFlight,
	}
	Listen()
	events:RegisterEvent("UI_ERROR_MESSAGE")
	-- What cannot be counted has no arrival to wait for: give an error a moment to show, then finish.
	Arm(run, offer.countable and config.timeout or config.settle, not offer.countable and "" or nil)
	Pump()
	return true
end

function BulkBuy:Stop()
	Halt("You stopped it.")
end

---------------------------------------------------------------------------------------------------------------
-- The picker
---------------------------------------------------------------------------------------------------------------

local ui -- built on first use
-- "pick", "confirm", "buying", "stopped", or nil while closed
local state
local offer, amount, confirmAt

local function Clamp(n)
	return min(max(n, min(offer.batch, offer.most)), offer.most)
end

local function SetAmount(n)
	if state ~= "pick" then
		return
	end
	amount = Clamp(ceil(n / offer.batch) * offer.batch)
	Refresh()
end

-- An amount from a button. A number still being typed is taken in first, so it cannot overwrite this later.
local function Jump(n)
	ui.edit:ClearFocus()
	SetAmount(n)
end

-- One batch either way.
local function Step(direction)
	ui.edit:ClearFocus()
	if state == "pick" then
		SetAmount(amount + direction * offer.batch)
	end
end

-- To the next whole stack either way, so 1 goes to 20, then 40.
local function StepStack(direction, count)
	ui.edit:ClearFocus()
	if state ~= "pick" then
		return
	end
	local size = offer.step
	local stacks = direction > 0 and floor(amount / size) + count or ceil(amount / size) - count
	SetAmount(stacks * size)
end

local function SetState(new)
	state = new
	if ui then
		ui.edit:ClearFocus()
	end
	Refresh()
end

local function Commit()
	local ok, why = BulkBuy:Buy(offer.index, amount)
	if not ok then
		Say(why)
		offer = BulkBuy:GetOffer(offer.index) or offer
		amount = Clamp(amount)
		SetState("pick")
	elseif run then
		SetState("buying")
	end
end

local function Accept()
	if state == "pick" then
		ui.edit:ClearFocus() -- takes in a number still being typed
		if amount <= 0 then
			return
		elseif NeedsConfirm(offer, amount) then
			confirmAt = GetTime() + config.confirmGuard
			SetState("confirm")
		else
			Commit()
		end
	elseif state == "confirm" then
		if GetTime() >= confirmAt then
			Commit()
		end
	elseif state == "stopped" then
		BulkBuy:Close()
	end
end

local function Back()
	if state == "confirm" then
		SetState("pick")
	elseif state == "buying" then
		BulkBuy:Stop()
	else
		BulkBuy:Close()
	end
end

local handler = {}
function handler:OnButton(key, isRepeat)
	if key == "LEFT" then
		Step(-1)
	elseif key == "RIGHT" then
		Step(1)
	elseif key == "UP" then
		StepStack(1, 1)
	elseif key == "DOWN" then
		StepStack(-1, 1)
	elseif key == "LB" then
		StepStack(-1, 5)
	elseif key == "RB" then
		StepStack(1, 5)
	elseif isRepeat then
		return
	elseif key == "Y" then
		Jump(offer.most)
	elseif key == "X" then
		Jump(offer.batch)
	elseif key == "A" then
		Accept()
	elseif key == "B" then
		Back()
	end
end

local function MakeButton(parent, width, height, label, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height)
	local face = ns.UI.Panel(button, "panel", "border")
	face:SetAllPoints(button)
	face:EnableMouse(false)
	button.text = ns.UI.Text(face, 15, "text")
	button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
	button.text:SetText(label)
	button:SetScript("OnClick", onClick)
	button:SetScript("OnEnter", function() face:SetAlpha(0.7) end)
	button:SetScript("OnLeave", function() face:SetAlpha(1) end)
	return button
end

local function Build()
	local slot = ns.window.pickerSlot
	ui = {}
	local root = ns.UI.Card(slot, "bg", "border")
	root:SetAllPoints(slot)
	root:EnableMouse(true) -- so clicks do not reach the tiles underneath
	root:EnableMouseWheel(true)
	root:SetScript("OnMouseWheel", function(_, delta)
		if IsShiftKeyDown() then
			StepStack(delta, 1)
		else
			Step(delta)
		end
	end)
	ui.root = root

	ui.icon = root:CreateTexture(nil, "ARTWORK")
	ui.icon:SetSize(48, 48)
	ui.icon:SetPoint("TOPLEFT", root, "TOPLEFT", 20, -18)
	ui.name = ns.UI.Text(root, 22, "accent")
	ui.name:SetPoint("TOPLEFT", root, "TOPLEFT", 80, -20)
	ui.name:SetJustifyH("LEFT")
	ui.name:SetWordWrap(false)
	ui.detail = ns.UI.Text(root, 14, "dim")
	ui.detail:SetPoint("TOPLEFT", root, "TOPLEFT", 80, -48)

	-- The amount is a box you can type in.
	ui.edit = CreateFrame("EditBox", nil, root)
	ui.edit:SetSize(150, 60)
	ui.edit:SetPoint("TOP", root, "TOP", 0, -92)
	ui.edit:SetAutoFocus(false)
	ui.edit:SetNumeric(true)
	ui.edit:SetMaxLetters(5)
	ui.edit:SetJustifyH("CENTER")
	ui.edit:SetFont(STANDARD_TEXT_FONT, 44, "")
	ui.edit:SetScript("OnEditFocusGained", function(box)
		if state == "pick" then
			box:HighlightText()
		else
			box:ClearFocus()
		end
	end)
	ui.edit:SetScript("OnEditFocusLost", function(box)
		box:HighlightText(0, 0)
		if state == "pick" then
			SetAmount(tonumber(box:GetText()) or amount)
		end
	end)
	ui.edit:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
	ui.edit:SetScript("OnEscapePressed", function(box)
		box:SetText(tostring(amount))
		box:ClearFocus()
	end)

	ui.steps = {}
	local function StepButton(x, width, label, onClick)
		local button = MakeButton(root, width, 44, label, onClick)
		button.x, button.y = x, -100
		ui.steps[#ui.steps + 1] = button
		return button
	end
	ui.lessStack = StepButton(-196, 72, "", function() StepStack(-1, 1) end)
	StepButton(-116, 56, "-", function() Step(-1) end)
	StepButton(116, 56, "+", function() Step(1) end)
	ui.moreStack = StepButton(196, 72, "", function() StepStack(1, 1) end)

	ui.min = MakeButton(root, 72, 28, "Min", function() Jump(offer.batch) end)
	ui.min.x, ui.min.y = -196, -152
	ui.max = MakeButton(root, 72, 28, "Max", function() Jump(offer.most) end)
	ui.max.x, ui.max.y = 196, -152
	ui.limit = ns.UI.Text(root, 14, "dim")
	ui.limit:SetPoint("TOP", root, "TOP", 0, -158)

	ui.total = ns.UI.Text(root, 24, "text")
	ui.total:SetPoint("TOP", root, "TOP", 0, -204)
	ui.split = ns.UI.Text(root, 14, "dim")
	ui.split:SetPoint("TOP", root, "TOP", 0, -238)
	ui.status = ns.UI.Text(root, 16, "accent")
	ui.status:SetPoint("TOP", root, "TOP", 0, -268)

	ui.accept = MakeButton(root, 180, 40, "Buy", Accept)
	ui.back = MakeButton(root, 180, 40, "Cancel", Back)
end

-- Closer together in the simple layout.
local function Place()
	local width = ns.window.pickerSlot:GetWidth()
	local near = min(1, width / 520)
	for _, button in ipairs({ ui.steps[1], ui.steps[2], ui.steps[3], ui.steps[4], ui.min, ui.max }) do
		button:SetPoint("TOP", ui.root, "TOP", button.x * near, button.y)
	end
	for i, button in ipairs(ui.steps) do
		button:SetWidth((i == 1 or i == 4) and 72 * near or 56 * near)
	end
	ui.min:SetWidth(72 * near)
	ui.max:SetWidth(72 * near)
	ui.name:SetWidth(width - 100)
	ui.status:SetWidth(width - 40)
	for side, button in pairs({ [-1] = ui.accept, [1] = ui.back }) do
		button:SetWidth(180 * near)
		button:SetPoint("BOTTOM", ui.root, "BOTTOM", side * 98 * near, 18)
	end
end

local HINTS = {
	pick = { { "LEFT", "-1" }, { "RIGHT", "+1" }, { "UP", "+Stack" }, { "DOWN", "-Stack" }, { "Y", "Max" }, { "A", "Buy" }, { "B", "Back" } },
	confirm = { { "A", "Yes, buy" }, { "B", "Back" } },
	buying = { { "B", "Stop" } },
	stopped = { { "B", "Close" } },
}
local hintsFor

function Refresh()
	if not ui or not state or not offer then
		return
	end
	if hintsFor ~= state then
		hintsFor = state
		ns.Hints:Set(HINTS[state])
	end
	local batch, canPick = offer.batch, state == "pick"
	ui.icon:SetTexture(offer.texture or 134400)
	ui.name:SetText(offer.name)
	local owned = offer.countable and C_Item.GetItemCount(offer.itemID) or 0
	ui.detail:SetText(
		(batch > 1 and ("Sold %d at a time, "):format(batch) or "")
			.. CostText(offer, batch)
			.. (batch > 1 and "" or " each")
			.. "   You have " .. owned
	)
	for _, button in ipairs(ui.steps) do
		button:SetShown(canPick)
	end
	ui.min:SetShown(canPick)
	ui.max:SetShown(canPick)
	ui.lessStack.text:SetText("-" .. offer.step)
	ui.moreStack.text:SetText("+" .. offer.step)
	ui.edit:SetTextColor(ns.Theme:Get(offer.most > 0 and "text" or "bad"))
	if not ui.edit:HasFocus() then
		ui.edit:SetText(tostring(amount))
	end
	ui.edit:EnableMouse(canPick)
	ui.limit:SetText(offer.most > 0 and ("Most: %d (%s)"):format(offer.most, offer.limit or "") or "")
	ui.limit:SetShown(canPick)
	ui.total:SetText("Total  " .. CostText(offer, amount))
	local calls = ceil(amount / offer.perCall)
	ui.split:SetText(
		calls > 1 and ("%d purchases, up to %d in each"):format(calls, offer.perCall) or ""
	)
	ui.accept:SetShown(state == "confirm" or (canPick and amount > 0))
	ui.accept.text:SetText(state == "confirm" and "Yes, buy" or "Buy")
	ui.back.text:SetText(state == "buying" and "Stop" or state == "stopped" and "Close" or state == "confirm" and "Back" or "Cancel")

	local status = ""
	if canPick and offer.most <= 0 then
		status = "You can't buy any: " .. (offer.limit or "not for sale") .. "."
	elseif state == "confirm" then
		status = ("Buy %d for this price?"):format(amount)
	elseif state == "buying" and run then
		status = run.reason and "Stopping..." or ("Buying: %d of %d"):format(run.got, run.total)
	elseif state == "stopped" then
		status = ui.result or ""
	end
	ui.status:SetText(status)
end

function OnRunEnded(got, r)
	if state ~= "buying" then
		return
	end
	if got >= r.total or not r.offer.countable then
		BulkBuy:Close()
	else
		ui.result = ("Bought %d of %d. %s"):format(got, r.total, r.reason or "")
		SetState("stopped")
	end
end

local LISTEN = { "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "MERCHANT_UPDATE", "MERCHANT_CLOSED" }

function Listen()
	for _, event in ipairs(LISTEN) do
		events:RegisterEvent(event)
	end
end

-- Listens to nothing once the picker is closed and no order is going.
function StopListening()
	if not state and not run then
		for _, event in ipairs(LISTEN) do
			events:UnregisterEvent(event)
		end
	end
end

-- item needs only `index`, its place in the vendor's list.
function BulkBuy:Open(item)
	if state or run or not item or not item.index then
		return false
	end
	offer = self:GetOffer(item.index)
	if not offer or (item.itemID and offer.itemID and item.itemID ~= offer.itemID) then
		offer = nil
		return false
	end
	if not ui then
		Build()
	end
	amount = min(offer.batch, offer.most)
	Place()
	ns.window.pickerSlot:Show()
	ns.Input:Push(handler)
	Listen()
	hintsFor = nil
	SetState("pick")
	return true
end

-- Closes the picker. An order still going stops, and says in chat how far it got.
function BulkBuy:Close()
	Halt("The window closed.")
	if not state then
		return
	end
	state = nil
	ui.edit:ClearFocus()
	ns.Input:Pop(handler)
	ns.Hints:Reset()
	ns.window.pickerSlot:Hide()
	StopListening()
end

function BulkBuy:IsOpen()
	return state ~= nil
end

events:SetScript("OnEvent", function(_, event, _, message)
	if event == "MERCHANT_CLOSED" then
		BulkBuy:Close()
	elseif event == "UI_ERROR_MESSAGE" then
		if run and message then
			run.lastError = message
			if STOP[message] then
				Halt(message)
			end
		end
	elseif run then
		Pump()
	elseif state == "pick" or state == "confirm" then
		-- Money, bags or stock changed under an open picker.
		local fresh = BulkBuy:GetOffer(offer.index)
		if not fresh or fresh.itemID ~= offer.itemID then
			return BulkBuy:Close()
		end
		local before, price = amount, offer.price
		offer = fresh
		amount = Clamp(amount)
		if state == "confirm" and (amount ~= before or price ~= offer.price) then
			SetState("pick") -- what was being confirmed is no longer what would be bought
		else
			Refresh()
		end
	end
end)
