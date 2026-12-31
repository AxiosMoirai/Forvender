-- Reads the vendor's stock, your sellable items and the buyback list into one kind of table, and does the
-- single-step actions: buy one, sell, buy back, repair.
local ADDON, ns = ...

local Items = {}
ns.Items = Items
local Layout = ns.Layout

local GetInfo, GetInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant

Items.waiting = {} -- [itemID] = true while the client still loads its data
Items.CONFIRM_QUALITY = 3 -- rare and better ask before they are sold

-- Decides what the Sell tab files under Junk and what "Sell junk" sells. A module may replace it.
local function IsGrey(item)
	return item.quality == 0
end
Items.IsJunk = IsGrey

-- Food, drinks and alcohol are told apart by the name of the spell that using them casts. Comparing it with the name of
-- a spell known to be of that kind works in every language.
local MEAL_SPELLS = { food = { 433 }, drink = { 430 }, alcohol = { 11007, 11008, 11009, 11629 } }
local meals

local function MealOf(itemID)
	local spell, id = C_Item.GetItemSpell(itemID)
	if not spell then
		return nil
	end
	if not meals then
		local names, complete = {}, true
		for meal, spells in pairs(MEAL_SPELLS) do
			for _, known in ipairs(spells) do
				local name = C_Spell.GetSpellName(known)
				names[known], complete = meal, complete and name ~= nil
				if name and name ~= "" then
					names[name] = meal
				end
			end
		end
		if not complete then
			return names[id] or names[spell]
		end
		meals = names
	end
	return meals[id] or meals[spell]
end

local function Try(owner, method, itemID)
	local ok, result = pcall(function() return owner[method](itemID) end)
	return ok and result or nil
end

-- What sorting needs to know about anything that isn't worn: the level it takes, its item level and what it is for.
function Items.Facts(item, classID, subclassID)
	Layout.class, Layout.level = select(2, UnitClass("player")), UnitLevel("player")
	if not item.itemID then
		return
	end
	local _, _, _, level, needs = GetInfo(item.itemID)
	item.itemLevel, item.needs = level, needs
	if classID == 0 then
		item.meal = MealOf(item.itemID)
	elseif classID == 15 then
		item.pet = (subclassID == 5 or Try(C_MountJournal, "GetMountFromItem", item.itemID)) and "mount"
			or (subclassID == 2 or Try(C_PetJournal, "GetPetInfoByItemID", item.itemID)) and "pet" or nil
	end
end

local function Describe(item, selling)
	local classID, subclassID, _
	if item.link or item.itemID then
		_, _, _, item.equipLoc, _, classID, subclassID = GetInstant(item.link or item.itemID)
		if not item.quality then
			item.quality = select(3, GetInfo(item.link or item.itemID))
		end
	end
	if item.itemID then
		Items.waiting[item.itemID] = not GetInfo(item.itemID) or nil
		item.setID = select(16, GetInfo(item.itemID))
	end
	item.classID, item.subclassID = classID or 99, subclassID or 0
	item.kind, item.level = Items.Kind(item)
	-- Only when selling: a vendor's own grey goods belong with their kind.
	item.category = Layout.CategoryOf(classID, selling and Items.IsJunk(item), item.itemID, subclassID)
	Items.Facts(item, classID, subclassID)
	return item
end

function Items.Buy()
	local list = {}
	for index = 1, GetMerchantNumItems() do
		local info = C_MerchantFrame.GetItemInfo(index)
		if info and info.name then
			local name, icon, available, quality = info.name, info.texture, info.numAvailable, nil
			if info.currencyID and CurrencyContainerUtil then
				name, icon, available, quality =
					CurrencyContainerUtil.GetCurrencyContainerInfo(info.currencyID, available, name, icon, nil)
			end
			list[#list + 1] = Describe({
				source = "buy", key = "buy:" .. index, index = index,
				itemID = GetMerchantItemID(index), link = GetMerchantItemLink(index),
				name = name, icon = icon, quality = quality, count = math.max(info.stackCount or 1, 1),
				price = info.price or 0, numAvailable = available or -1,
				maxStack = GetMerchantItemMaxStack(index) or 1, hasExtendedCost = info.hasExtendedCost,
				isUsable = info.isUsable, isPurchasable = info.isPurchasable,
				affordable = CanAffordMerchantItem(index) ~= false,
			})
		end
	end
	return list
end

-- refunds: also what you can still return for a refund, in a category of its own, even if it has no price.
function Items.Sell(refunds)
	local list = {}
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local refundable = refunds and info and Items.IsRefundable({ bag = bag, slot = slot }) or false
			if info and info.hyperlink and (refundable or not info.hasNoValue) then
				local name, _, _, _, _, _, _, _, _, _, unitPrice = GetInfo(info.hyperlink)
				if refundable or unitPrice ~= 0 then -- nil while it loads; GET_ITEM_INFO_RECEIVED brings us back
					local count = info.stackCount or 1
					list[#list + 1] = Describe({
						source = "sell", key = ("sell:%d:%d"):format(bag, slot), bag = bag, slot = slot,
						itemID = info.itemID, link = info.hyperlink, name = name or info.itemName or "...",
						icon = info.iconFileID, quality = info.quality, count = count,
						price = (unitPrice or 0) * count, numAvailable = -1, maxStack = count,
						isUsable = true, isPurchasable = true, affordable = true, locked = info.isLocked,
						refundable = refundable,
					}, true)
					if refundable then
						list[#list].category = "refund"
					end
				end
			end
		end
	end
	return list
end

function Items.Buyback()
	local list = {}
	local money = GetMoney()
	for index = GetNumBuybackItems(), 1, -1 do -- the last thing sold comes first
		local name, icon, price, count, available, usable = GetBuybackItemInfo(index)
		if name then
			list[#list + 1] = Describe({
				source = "buyback", key = "buyback:" .. index, index = index,
				itemID = C_MerchantFrame.GetBuybackItemID(index), link = GetBuybackItemLink(index),
				name = name, icon = icon, count = count or 1, price = price or 0,
				numAvailable = available or -1, maxStack = count or 1, isUsable = usable, isPurchasable = true,
				affordable = money >= (price or 0),
			})
		end
	end
	return list
end

function Items.SetName(id)
	local ok, name = pcall(C_Item.GetItemSetInfo, id)
	return ok and name or nil
end

-- What an item is, as in "Two-Handed Swords", and its item level if it is something you wear.
function Items.Kind(item)
	if not item.link and not item.itemID then
		return ""
	end
	local _, _, _, level, _, itemType, subType, _, equipLoc = GetInfo(item.link or item.itemID)
	local kind = subType ~= "" and subType or itemType or ""
	local worn = equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_NON_EQUIP" and equipLoc ~= "INVTYPE_BAG"
	if worn and level and level > 1 then
		return kind, level
	end
	return kind
end

-- The other currencies one batch costs, as text with icons.
function Items.ExtraCost(index)
	local parts = {}
	for i = 1, GetMerchantItemCostInfo(index) or 0 do
		local texture, value = GetMerchantItemCostItem(index, i)
		if texture and value and value > 0 then
			parts[#parts + 1] = ("%d|T%s:14:14|t"):format(value, texture)
		end
	end
	return table.concat(parts, " ")
end

-- What this vendor takes besides money, and how much of it you have: { { name, texture, owned } }. The game names only
-- the currencies; tokens that are items are found in the prices.
function Items.Currencies()
	local list, seen = {}, {}
	local function Add(name, texture, owned)
		if name and name ~= "" and owned and not seen[name] then
			seen[name] = true
			list[#list + 1] = { name = name, texture = texture, owned = owned }
		end
	end
	for _, id in ipairs(C_MerchantFrame.GetMerchantCurrencies() or {}) do
		local info = C_CurrencyInfo.GetCurrencyInfo(id)
		if info then
			Add(info.name, info.iconFileID, info.quantity)
		end
	end
	for index = 1, GetMerchantNumItems() do
		for _, cost in ipairs(ns.BulkBuy.OtherCosts(index)) do
			Add(cost.name, cost.texture, cost.owned)
		end
	end
	return list
end

local function AtVendor()
	return C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Merchant)
end

-- One vendor batch, no questions. No amount is passed, which is how the game's window buys one batch.
function Items.BuyOne(item)
	if AtVendor() and GetMerchantItemID(item.index) == item.itemID then
		BuyMerchantItem(item.index)
	end
end

-- "Using" a bag item sells it, but only while the game says a vendor is open. The slot is checked again
-- because bags may have changed since the tile was drawn.
function Items.SellItem(item)
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	if not AtVendor() or not info or info.isLocked or info.hyperlink ~= item.link or ns.Favorites:Is(info.itemID) then
		return false
	end
	C_Container.UseContainerItem(item.bag, item.slot)
	return true
end

-- Sells what the mouse holds, which may be a part of a stack. `item` is where it came from.
function Items.SellHeld(item)
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	local place = C_Cursor.GetCursorItem()
	local bag, slot
	if place then
		bag, slot = place:GetBagAndSlot()
	end
	if not AtVendor() or not info or info.hyperlink ~= item.link or bag ~= item.bag or slot ~= item.slot or ns.Favorites:Is(info.itemID) then
		return false
	end
	ns:Fire("SALE_SENT", bag, slot)
	PickupMerchantItem(0) -- the game's way to say: sell what I hold
	return true
end

-- Bought with tokens a short while ago and still refundable: selling it would throw the refund away.
function Items.IsRefundable(item)
	local info = C_Container.GetContainerItemPurchaseInfo(item.bag, item.slot, false)
	return info and (info.refundSeconds or 0) > 0
		and ((info.money or 0) > 0 or (info.itemCount or 0) > 0 or (info.currencyCount or 0) > 0) or false
end

-- What a refund gives back, as text, and whether enchants and the like would be lost.
function Items.RefundText(item)
	local bag, slot = item.bag, item.slot
	local info = C_Container.GetContainerItemPurchaseInfo(bag, slot, false)
	if not info then
		return nil
	end
	local parts = {}
	if (info.money or 0) > 0 then
		parts[1] = ns.UI.Money(info.money)
	end
	local function Add(icon, count, name)
		parts[#parts + 1] = ("%d |T%s:14:14|t %s"):format(count or 0, icon or 134400, name or "?")
	end
	for i = 1, info.itemCount or 0 do
		local cost = C_Container.GetContainerItemPurchaseItem(bag, slot, i, false)
		if cost then
			Add(cost.iconFileID, cost.itemCount, cost.hyperlink and cost.hyperlink:match("%[(.-)%]"))
		end
	end
	for i = 1, info.currencyCount or 0 do
		local cost = C_Container.GetContainerItemPurchaseCurrency(bag, slot, i, false)
		if cost then
			Add(cost.iconFileID, cost.currencyCount, cost.name)
		end
	end
	return table.concat(parts, ", "), info.hasEnchants
end

function Items.Refund(item)
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	if AtVendor() and info and not info.isLocked and info.hyperlink == item.link and not ns.Favorites:Is(info.itemID)
		and Items.IsRefundable(item) then
		C_Container.ContainerRefundItemPurchase(item.bag, item.slot, false)
	end
end

function Items.BuyBack(item)
	if AtVendor() then
		BuybackItem(item.index)
	end
end

function Items.JunkTotal(list)
	local total, count = 0, 0
	for _, item in ipairs(list) do
		if item.category == "junk" then
			total, count = total + item.price, count + 1
		end
	end
	return total, count
end

function Items.SellJunk()
	if not AtVendor() then
		return
	end
	-- The game's own button only knows grey items, so it is no use once a module has its own idea of junk.
	if Items.IsJunk == IsGrey and C_MerchantFrame.IsSellAllJunkEnabled() then
		C_MerchantFrame.SellAllJunkItems()
		return
	end
	for _, item in ipairs(Items.Sell()) do
		if item.category == "junk" then
			Items.SellItem(item)
		end
	end
end

-- cost in copper (0 when nothing needs repair), and whether the guild bank may pay. nil if this vendor can't.
function Items.Repair()
	if not CanMerchantRepair() then
		return nil
	end
	local cost, needed = GetRepairAllCost()
	return needed and cost or 0, CanGuildBankRepair() and true or false
end
