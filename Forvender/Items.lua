-- Reads the vendor's stock, your sellable items and the buyback list into one kind of table, and does the
-- single-step actions: buy one, sell, buy back, repair.
local ADDON, ns = ...

local Items = {}
ns.Items = Items

local GetInfo, GetInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant

Items.waiting = {} -- [itemID] = true while the client still loads its data
Items.CONFIRM_QUALITY = 3 -- rare and better ask before they are sold

-- Decides what the Sell tab files under Junk and what "Sell junk" sells. A module may replace it.
local function IsGrey(item)
	return item.quality == 0
end
Items.IsJunk = IsGrey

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
	end
	item.classID, item.subclassID = classID or 99, subclassID or 0
	item.kind, item.level = Items.Kind(item)
	-- Only when selling: a vendor's own grey goods belong with their kind.
	item.category = ns.Layout.CategoryOf(classID, selling and Items.IsJunk(item))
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

function Items.Sell()
	local list = {}
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.hyperlink and not info.hasNoValue then
				local name, _, _, _, _, _, _, _, _, _, unitPrice = GetInfo(info.hyperlink)
				if unitPrice ~= 0 then -- nil while it loads; GET_ITEM_INFO_RECEIVED brings us back
					local count = info.stackCount or 1
					list[#list + 1] = Describe({
						source = "sell", key = ("sell:%d:%d"):format(bag, slot), bag = bag, slot = slot,
						itemID = info.itemID, link = info.hyperlink, name = name or info.itemName or "...",
						icon = info.iconFileID, quality = info.quality, count = count,
						price = (unitPrice or 0) * count, numAvailable = -1, maxStack = count,
						isUsable = true, isPurchasable = true, affordable = true, locked = info.isLocked,
					}, true)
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

-- Bought with tokens a short while ago and still refundable: selling it would throw the refund away.
function Items.IsRefundable(item)
	local info = C_Container.GetContainerItemPurchaseInfo(item.bag, item.slot, false)
	return info and (info.refundSeconds or 0) > 0 or false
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
