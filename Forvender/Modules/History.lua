-- The History tab: what you bought, sold and repaired at vendors. Kept per character between sessions.
--
-- Nothing is written down until the game shows that it happened: an item arrived, a bag slot emptied, or the
-- repair bill went down. The same item at the same visit is one entry, however many purchases it took.
local ADDON, ns = ...

local UI, Items, Kit = ns.UI, ns.Items, ns.TabKit

local History = { key = "history", name = "History", order = 60, usesPanel = true }
ns.History = History

local MOST = 500 -- entries kept; the oldest go first
local PATIENCE = 5 -- seconds to wait for a purchase or sale to show up

---------------------------------------------------------------------------------------------------------------
-- The log. ForvenderLog is saved per character: { entries = { newest last }, session = totals }
---------------------------------------------------------------------------------------------------------------

local function Log()
	if type(ForvenderLog) ~= "table" or type(ForvenderLog.entries) ~= "table" then
		ForvenderLog = { entries = {} }
	end
	ForvenderLog.session = ForvenderLog.session or { spent = 0, earned = 0, repairs = 0 }
	return ForvenderLog
end
History.Log = Log

local visit -- marks entries of this vendor visit, so they can be joined
local dirty

-- entry: type ("buy", "sell", "buyback" or "repair"), name, link, itemID, icon, count, cost (copper), guild,
-- extra (other currencies, as text)
function History:Add(entry)
	local log = Log()
	local totals = log.session
	if entry.type == "sell" then
		totals.earned = totals.earned + entry.cost
	elseif entry.type == "repair" then
		totals.repairs = totals.repairs + (entry.guild and 0 or entry.cost)
	else
		totals.spent = totals.spent + entry.cost
	end
	dirty = true

	for i = #log.entries, 1, -1 do
		local old = log.entries[i]
		if old.visit ~= visit or not visit then
			break
		end
		if old.type == entry.type and old.name == entry.name and old.itemID == entry.itemID
			and old.guild == entry.guild and not old.extra and not entry.extra then
			old.count, old.cost, old.time = old.count + entry.count, old.cost + entry.cost, time()
			table.insert(log.entries, table.remove(log.entries, i)) -- it is the newest again
			return
		end
	end
	entry.time, entry.visit = time(), visit
	entry.vendor, entry.zone = Kit.Plain(UnitName("npc")), GetRealZoneText()
	log.entries[#log.entries + 1] = entry
	while #log.entries > MOST do
		table.remove(log.entries, 1)
	end
end

function History:Clear()
	ForvenderLog = nil
	dirty = true
end

---------------------------------------------------------------------------------------------------------------
-- Watching
---------------------------------------------------------------------------------------------------------------

local bags = {} -- ["bag:slot"] = what was there before a sale
local gains = {} -- [type .. itemID] = a purchase or buy back on its way
local sales = {} -- ["bag:slot"] = a sale on its way
local bill = 0 -- cost of repairing everything
local mending -- { deadline, entry } while a repair is on its way
local watching = false
local pending = false -- a check is already planned

local function Owned(itemID)
	return C_Item.GetItemCount(itemID) or 0
end

local function Snapshot()
	wipe(bags)
	for _, item in ipairs(Items.Sell()) do
		bags[item.bag .. ":" .. item.slot] = item
	end
	bill = Items.Repair() or 0
end

local function Check()
	local now = GetTime()
	for key, gain in pairs(gains) do
		local got = math.min(Owned(gain.itemID) - gain.before, gain.sent) - gain.logged
		if got > 0 then
			gain.logged = gain.logged + got
			local cost = gain.price * got / gain.batch
			History:Add({
				type = gain.type, name = gain.name, link = gain.link, itemID = gain.itemID, icon = gain.icon,
				count = got, cost = math.floor(cost + 0.5), extra = gain.extra,
			})
		end
		if gain.logged >= gain.sent or now > gain.deadline then
			gains[key] = nil
		end
	end
	for key, sold in pairs(sales) do
		local info = C_Container.GetContainerItemInfo(sold.bag, sold.slot)
		if not info or info.hyperlink ~= sold.link or info.stackCount ~= sold.count then
			sales[key] = nil
			-- Dragging can sell a part of a stack.
			local left = info and info.hyperlink == sold.link and info.stackCount < sold.count and info.stackCount or 0
			local count = sold.count - left
			History:Add({
				type = "sell", name = sold.name, link = sold.link, itemID = sold.itemID, icon = sold.icon,
				count = count, cost = sold.price / sold.count * count,
			})
		elseif now > sold.deadline then
			sales[key] = nil
		end
	end
	if mending then
		local left = Items.Repair()
		if left and left < bill then
			mending.entry.cost = bill - left
			History:Add(mending.entry)
			mending = nil
		elseif now > mending.deadline then
			mending = nil
		end
	end
	if watching then
		Snapshot()
	end
	if dirty and History.page and History.page:IsVisible() then
		ns.window:Refresh()
	end
end

-- Events normally bring us back; the timer is for the ones that do not come.
local function CheckSoon()
	if not pending then
		pending = true
		C_Timer.After(0.5, function()
			pending = false
			Check()
			if next(gains) or next(sales) or mending then
				CheckSoon()
			end
		end)
	end
end

local function Expect(kind, item, amount, batch, price, extra)
	local key = kind .. item.itemID
	local gain = gains[key]
	if not gain then
		gain = {
			type = kind, itemID = item.itemID, name = item.name, link = item.link, icon = item.icon,
			before = item.before, sent = 0, logged = 0, batch = batch, price = price, extra = extra,
		}
		gains[key] = gain
	end
	gain.sent, gain.deadline = gain.sent + amount, GetTime() + PATIENCE
	CheckSoon()
end

local WATCH = { "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY", "PLAYER_MONEY", "MERCHANT_UPDATE" }
local watcher = CreateFrame("Frame")

-- Starts with the window, or with the first sale or repair of an addon that was quicker.
local function Watch()
	if not watching and C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Merchant) then
		visit, watching = time(), true
		for _, event in ipairs(WATCH) do
			watcher:RegisterEvent(event)
		end
		Snapshot()
	end
	return watching
end

-- These run right after the game's own function. The server answers later, so what they read is still the
-- state from before the purchase or sale.
hooksecurefunc("BuyMerchantItem", function(index, amount)
	if not Watch() or ns.BulkBuy:IsBuying() then
		return -- a bulk order reports itself when it is done
	end
	local info = C_MerchantFrame.GetItemInfo(index)
	local itemID = GetMerchantItemID(index)
	if info and info.name and itemID and not info.currencyID then
		local batch = math.max(info.stackCount or 1, 1)
		local extra = info.hasExtendedCost and Items.ExtraCost(index) or nil
		Expect("buy", {
			itemID = itemID, name = info.name, link = GetMerchantItemLink(index), icon = info.texture, before = Owned(itemID),
		}, amount or batch, batch, info.price or 0, extra)
	end
end)

hooksecurefunc("BuybackItem", function(index)
	local name, icon, price, count = GetBuybackItemInfo(index)
	local itemID = name and C_MerchantFrame.GetBuybackItemID(index)
	if watching and itemID then
		count = math.max(count or 1, 1)
		Expect("buyback", {
			itemID = itemID, name = name, link = GetBuybackItemLink(index), icon = icon, before = Owned(itemID),
		}, count, count, price or 0)
	end
end)

local function ExpectSale(bag, slot)
	local item = Watch() and bags[bag .. ":" .. slot]
	if item then
		item.deadline = GetTime() + PATIENCE
		sales[bag .. ":" .. slot] = item
		CheckSoon()
	end
end

hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
	if not InRepairMode() then
		ExpectSale(bag, slot)
	end
end)

-- With the mouse: sold by dropping it on our window, or bought by dragging it to the bags.
ns:On("SALE_SENT", ExpectSale)
ns:On("DRAGGED_TO_BAGS", function(item)
	if watching and item.itemID then
		Expect("buy", {
			itemID = item.itemID, name = item.name, link = item.link, icon = item.icon, before = Owned(item.itemID),
		}, item.count, item.count, item.price)
	end
end)

local function ExpectRepair(entry)
	if Watch() and bill > 0 then
		entry.type, entry.count = "repair", 1
		mending = { deadline = GetTime() + PATIENCE, entry = entry }
		CheckSoon()
	end
end

hooksecurefunc("RepairAllItems", function(guild)
	ExpectRepair({ name = "Repaired everything", icon = "Interface\\Icons\\Trade_BlackSmithing", guild = guild and true or nil })
end)

-- Fired by the Service tab for a single item.
ns:On("REPAIR_SENT", function(item)
	ExpectRepair({ name = "Repaired " .. item.name, icon = item.icon, link = item.link, itemID = item.itemID })
end)

-- A whole bulk order, with only what really arrived.
ns:On("ORDER_DONE", function(order)
	local extra
	if order.otherCosts then
		extra = {}
		for i, cost in ipairs(order.otherCosts) do
			extra[i] = ("%d|T%s:14:14|t"):format(cost.value, tostring(cost.texture or Kit.UNKNOWN_ICON))
		end
		extra = #extra > 0 and table.concat(extra, " ") or nil
	end
	History:Add({
		type = "buy", name = order.name, link = order.link, itemID = order.itemID, icon = order.icon,
		count = order.count, cost = order.cost or 0, extra = extra,
	})
	if dirty and History.page and History.page:IsVisible() then
		ns.window:Refresh()
	end
end)

local function StopWatching()
	watching = false
	for _, event in ipairs(WATCH) do
		watcher:UnregisterEvent(event)
	end
	-- What was sent last is still counted by the timer. The bill can't be read away from a vendor.
	mending = nil
end

watcher:RegisterEvent("MERCHANT_CLOSED")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:SetScript("OnEvent", function(_, event, isLogin)
	if event == "PLAYER_ENTERING_WORLD" then
		if isLogin then -- not a /reload or a loading screen
			Log().session = nil
		end
	elseif event == "MERCHANT_CLOSED" then
		StopWatching()
	else
		Check()
	end
end)

ns:On("WINDOW_SHOWN", Watch)
ns:On("WINDOW_HIDDEN", StopWatching)

---------------------------------------------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------------------------------------------

local FILTERS = {
	{ key = "all", name = "All" },
	{ key = "buy", name = "Bought", types = { buy = true, buyback = true } },
	{ key = "sell", name = "Sold", types = { sell = true } },
	{ key = "repair", name = "Repairs", types = { repair = true } },
}
local WORDS = { buy = "Bought", sell = "Sold", buyback = "Bought back", repair = "Repair" }
local TOTALS_HEIGHT, FILTER_Y, CARDS_Y = 54, 62, 104

local ui, cards
local filter = 1 -- place in FILTERS

local function Filtered()
	local list = {}
	local types = FILTERS[filter].types
	local entries = Log().entries
	for i = #entries, 1, -1 do -- newest first
		if not types or types[entries[i].type] then
			list[#list + 1] = entries[i]
		end
	end
	return list
end

local function FeedPanel(entry)
	if entry and entry.link then
		ns:SetFocusedItem({
			source = "link", key = "history:" .. cards.focus, link = entry.link, itemID = entry.itemID, name = entry.name,
			icon = entry.icon, quality = select(3, C_Item.GetItemInfo(entry.link)), count = entry.count, price = entry.cost,
			priceLabel = entry.type == "sell" and "You got" or "You paid",
		}, cards:Owner())
	else
		ns:SetFocusedItem(nil)
	end
end

local function DrawCard(card, entry)
	Kit.Icon(card.icon, entry.icon)
	card.title:SetText(entry.name .. (entry.count > 1 and "  x" .. entry.count or ""))
	if entry.link then
		card.title:SetTextColor(Kit.QualityColor(select(3, C_Item.GetItemInfo(entry.link))))
	end
	local cost = strtrim((entry.cost > 0 and UI.Money(entry.cost) or "") .. " " .. (entry.extra or ""))
	card.value:SetText(cost ~= "" and (entry.type == "sell" and "+" or "-") .. cost or "")
	card.value:SetThemeColor(entry.type == "sell" and "good" or entry.guild and "dim" or "text")
	card.word:SetText(entry.guild and "Guild repair" or WORDS[entry.type])
	card.note:SetText(date("%b %d, %H:%M", entry.time) .. "  " .. (entry.vendor or ""))
end

local function ShowList()
	for i, button in ipairs(ui.filters) do
		button.text:SetThemeColor(i == filter and "accent" or "dim")
		button.line:SetShown(i == filter)
	end
	cards:SetList(Filtered(), filter == 1 and "Nothing yet. What you buy, sell and repair shows up here." or "Nothing of this kind yet.")
	FeedPanel(cards:Item())
end

local function SetFilter(i)
	filter = (i - 1) % #FILTERS + 1
	cards.focus = 1
	ShowList()
	ns.Hints:Refresh()
end

local function AskClear()
	if #Log().entries > 0 then
		ns.Confirm:Ask({
			title = "Clear the history?", text = ("%d entries of this character will be gone for good."):format(#Log().entries),
			{ "A", "Clear", function()
				History:Clear()
				ns.window:Refresh()
			end },
		})
	end
end

function History:Build(page)
	ui = { filters = {}, totals = {} }
	local width, simple = page:GetWidth(), ns.window:IsSimple()
	local pitch, cardsY = simple and 84 or 92, simple and 114 or CARDS_Y

	local box = UI.Card(page, "panel", "border")
	box:SetPoint("TOPLEFT", 0, 0)
	box:SetPoint("TOPRIGHT", 0, 0)
	box:SetHeight(TOTALS_HEIGHT)
	for i, name in ipairs({ simple and "SPENT" or "SPENT THIS SESSION", "EARNED", "REPAIRS", "BALANCE" }) do
		local x = 14 + (i - 1) * (width / 4)
		local heading = UI.Text(box, 12, "accent")
		heading:SetPoint("TOPLEFT", x, -9)
		heading:SetText(name)
		ui.totals[i] = UI.Text(box, 16, "text")
		ui.totals[i]:SetPoint("BOTTOMLEFT", x, 8)
	end

	local left = UI.Glyph(page, 22, "LB")
	left:SetPoint("TOPLEFT", 0, -FILTER_Y - 5)
	for i, info in ipairs(FILTERS) do
		local button = CreateFrame("Button", nil, page)
		button:SetSize(pitch - 4, 32)
		button:SetPoint("TOPLEFT", 28 + (i - 1) * pitch, -FILTER_Y)
		button.text = UI.Text(button, 16, "dim")
		button.text:SetPoint("CENTER")
		button.text:SetText(info.name)
		button.line = button:CreateTexture(nil, "ARTWORK")
		button.line:SetPoint("BOTTOMLEFT", 8, 0)
		button.line:SetPoint("BOTTOMRIGHT", -8, 0)
		button.line:SetHeight(2)
		ns.Theme:Paint(button.line, function(region) region:SetColorTexture(ns.Theme:Get("accent")) end)
		button:SetScript("OnClick", function() SetFilter(i) end)
		ui.filters[i] = button
	end
	local right = UI.Glyph(page, 22, "RB")
	right:SetPoint("TOPLEFT", 28 + #FILTERS * pitch + 4, -FILTER_Y - 5)

	local area = CreateFrame("Frame", nil, page)
	area:SetPoint("TOPLEFT", 0, -cardsY)
	area:SetSize(width, page:GetHeight() - cardsY)
	cards = Kit.Cards(area, simple and 1 or 2, 5, {
		draw = DrawCard,
		focus = function(entry)
			FeedPanel(entry)
			ns.Hints:Refresh()
		end,
	})
	cards.pageText:SetPoint("BOTTOMRIGHT", area, "TOPRIGHT", -2, simple and 2 or 14)
end

function History:Refresh()
	dirty = nil
	local totals = Log().session
	local balance = totals.earned - totals.spent - totals.repairs
	local Money = ns.window:IsSimple() and function(copper) return copper > 0 and UI.ShortMoney(copper) or "0" end or UI.Money
	ui.totals[1]:SetText(Money(totals.spent))
	ui.totals[2]:SetText(Money(totals.earned))
	ui.totals[3]:SetText(Money(totals.repairs))
	ui.totals[4]:SetText((balance < 0 and "-" or balance > 0 and "+" or "") .. Money(math.abs(balance)))
	ui.totals[4]:SetThemeColor(balance < 0 and "bad" or balance > 0 and "good" or "text")
	ShowList()
end

function History:Close()
	cards.focus = 1
end

function History:UsesStick()
	return cards:UsesStick()
end

function History:OnButton(key, isRepeat)
	if ns.Layout.JUMPS[key] then
		cards:Jump(key)
		return true
	end
	if key == "LEFT" or key == "RIGHT" or key == "UP" or key == "DOWN" then
		cards:Move(key)
		return true
	elseif isRepeat then
		return true
	elseif key == "LB" or key == "RB" then
		SetFilter(filter + (key == "LB" and -1 or 1))
		return true
	elseif key == "Y" then
		AskClear()
		return true
	elseif key == "A" or key == "X" then
		return true
	end
end

function History:Hints()
	local hints = { { "LB", "" }, { "RB", "Filter" } }
	if #Log().entries > 0 then
		hints[3] = { "Y", "Clear" }
	end
	cards:AddHint(hints)
	return hints
end

ns:AddTab(History)
