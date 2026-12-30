-- The item panel on the right: an overview of the focused item, with the text of the game's own tooltip.
local ADDON, ns = ...

local UI, Theme = ns.UI, ns.Theme

local Panel = {}
ns.Panel = Panel
Panel.WIDTH = 264

local PAD = 14
local SCROLL_WAIT, SCROLL_SPEED = 2.5, 14 -- seconds before long text starts to move, and units per second
local LINE = Enum.TooltipDataLineType

local frame, lines, shown
local offset, wait, overflow = 0, 0, 0

local function Build()
	frame = UI.Panel(ns.window, "panel", "border")
	frame:SetWidth(Panel.WIDTH)

	frame.iconBack = CreateFrame("Frame", nil, frame)
	frame.iconBack:SetSize(52, 52)
	frame.iconBack:SetPoint("TOPLEFT", PAD, -PAD)
	frame.iconRim = UI.Outline(frame.iconBack, 2, "border", "OVERLAY")
	frame.icon = frame.iconBack:CreateTexture(nil, "ARTWORK")
	frame.icon:SetPoint("TOPLEFT", 2, -2)
	frame.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	frame.name = UI.Text(frame, 17, "text")
	frame.name:SetPoint("TOPLEFT", PAD + 62, -PAD)
	frame.name:SetWidth(Panel.WIDTH - PAD * 2 - 62)
	frame.name:SetJustifyH("LEFT")
	frame.name:SetMaxLines(2)
	frame.kind = UI.Text(frame, 13, "dim")
	frame.kind:SetPoint("TOPLEFT", frame.name, "BOTTOMLEFT", 0, -4)
	frame.kind:SetWidth(Panel.WIDTH - PAD * 2 - 62)
	frame.kind:SetJustifyH("LEFT")

	frame.status = UI.Text(frame, 14, "good")
	frame.status:SetPoint("TOPLEFT", PAD, -92)

	-- The description. Anything taller than this area scrolls by itself, or with the mouse wheel.
	frame.scroll = CreateFrame("ScrollFrame", nil, frame)
	frame.scroll:SetPoint("TOPLEFT", PAD, -118)
	frame.scroll:SetPoint("BOTTOMRIGHT", -PAD, 92)
	frame.body = CreateFrame("Frame", nil, frame.scroll)
	frame.body:SetSize(Panel.WIDTH - PAD * 2, 10)
	frame.scroll:SetScrollChild(frame.body)
	lines = {}

	frame.rule = frame:CreateTexture(nil, "ARTWORK")
	frame.rule:SetPoint("BOTTOMLEFT", PAD, 84)
	frame.rule:SetPoint("BOTTOMRIGHT", -PAD, 84)
	frame.rule:SetHeight(1)
	Theme:Paint(frame.rule, function(region)
		local r, g, b = Theme:Get("border")
		region:SetColorTexture(r, g, b, 0.5)
	end)
	frame.priceLabel = UI.Text(frame, 13, "dim")
	frame.priceLabel:SetPoint("BOTTOMLEFT", PAD, 62)
	frame.price = UI.Text(frame, 20, "text")
	frame.price:SetPoint("BOTTOMLEFT", PAD, 34)
	frame.owned = UI.Text(frame, 13, "dim")
	frame.owned:SetPoint("BOTTOMLEFT", PAD, 12)

	frame.empty = UI.Text(frame, 15, "dim")
	frame.empty:SetPoint("CENTER")
	frame.empty:SetText("No item selected")

	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		offset, wait = math.max(0, math.min(overflow, offset - delta * 30)), SCROLL_WAIT * 3
		frame.scroll:SetVerticalScroll(offset)
	end)
	-- A controller has no wheel to spare, so long text waits, moves down slowly, waits, and starts again.
	frame:SetScript("OnUpdate", function(_, elapsed)
		if overflow <= 0 then
			return
		end
		if wait > 0 then
			wait = wait - elapsed
		elseif offset >= overflow then
			offset, wait = 0, SCROLL_WAIT
		else
			offset = math.min(overflow, offset + elapsed * SCROLL_SPEED)
			if offset >= overflow then
				wait = SCROLL_WAIT
			end
		end
		frame.scroll:SetVerticalScroll(offset)
	end)
end

local function TooltipData(item)
	local info = C_TooltipInfo
	if item.source == "buy" then
		return info.GetMerchantItem(item.index)
	elseif item.source == "buyback" then
		return info.GetBuybackItem(item.index)
	elseif item.source == "sell" then
		return info.GetBagItem(item.bag, item.slot)
	elseif item.source == "equipped" then
		return info.GetInventoryItem("player", item.slot)
	elseif item.link then
		return info.GetHyperlink(item.link)
	end
end

-- Lines the panel shows elsewhere: the name on top, the price at the bottom.
local SKIP = { [LINE.ItemName] = true, [LINE.SellPrice] = true, [LINE.Separator] = true }

-- { left, right, leftColor, rightColor } for every line worth showing.
local function Description(item)
	local data = TooltipData(item)
	local list = {}
	for i, line in ipairs(data and data.lines or {}) do
		if i > 1 and not SKIP[line.type] then
			list[#list + 1] = { line.leftText, line.rightText, line.leftColor, line.rightColor }
		end
	end
	return list, data and data.dataInstanceID
end

---------------------------------------------------------------------------------------------------------------
-- Comparison with what is worn
---------------------------------------------------------------------------------------------------------------

local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
	INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

-- The slots an item could go in that hold something to compare it with. Empty for things you can't wear.
function Panel:WornSlots(item)
	local list = {}
	if item.link and item.source ~= "equipped" then
		local _, _, _, equipLoc = C_Item.GetItemInfoInstant(item.link)
		for _, slot in ipairs(SLOTS[equipLoc] or {}) do
			local worn = GetInventoryItemLink("player", slot)
			-- A one-handed weapon does not compare with a shield in the other hand.
			local shield = worn and equipLoc == "INVTYPE_WEAPON" and select(6, C_Item.GetItemInfoInstant(worn)) ~= 2
			if worn and not shield then
				list[#list + 1] = slot
			end
		end
	end
	return list
end

local function Round(n)
	return math.floor(n * 10 + 0.5) / 10
end

local function Compare(item, list)
	for _, slot in ipairs(Panel:WornSlots(item)) do
		local worn = GetInventoryItemLink("player", slot)
		if worn then
			local name, _, quality = C_Item.GetItemInfo(worn)
			list[#list + 1] = { "" }
			list[#list + 1] = { "Compared with", nil, "accent" }
			list[#list + 1] = { name or "...", nil, ITEM_QUALITY_COLORS[quality or 1] }
			local changes = {}
			local mine, theirs = C_Item.GetItemStats(item.link) or {}, C_Item.GetItemStats(worn) or {}
			local delta = {}
			for stat, amount in pairs(mine) do
				delta[stat] = amount - (theirs[stat] or 0)
			end
			for stat, amount in pairs(theirs) do
				delta[stat] = delta[stat] or -amount
			end
			for stat, amount in pairs(delta) do
				local label = _G[stat]
				if type(label) == "string" and Round(amount) ~= 0 then
					changes[#changes + 1] = { label, Round(amount) }
				end
			end
			table.sort(changes, function(a, b) return a[1] < b[1] end)
			for _, change in ipairs(changes) do
				list[#list + 1] = { change[1], ("%+g"):format(change[2]), "text", change[2] > 0 and "good" or "bad" }
			end
			if #changes == 0 then
				list[#list + 1] = { "No change in stats", nil, "dim" }
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------------------

local function SetColor(text, color)
	if type(color) == "table" and color.r then
		text:SetTextColor(color.r, color.g, color.b)
	else
		text:SetTextColor(Theme:Get(type(color) == "string" and color or "text"))
	end
end

local function DrawLines(list)
	local width, y = Panel.WIDTH - PAD * 2, 0
	for i, info in ipairs(list) do
		local line = lines[i]
		if not line then
			line = { left = UI.Text(frame.body, 14, "text"), right = UI.Text(frame.body, 14, "text") }
			line.left:SetJustifyH("LEFT")
			lines[i] = line
		end
		local left, right = info[1] or "", info[2] or ""
		line.right:SetText(right)
		line.left:SetWidth(right ~= "" and math.max(60, width - line.right:GetStringWidth() - 8) or width)
		line.left:SetText(left)
		SetColor(line.left, info[3])
		SetColor(line.right, info[4] or info[3])
		line.left:ClearAllPoints()
		line.left:SetPoint("TOPLEFT", 0, -y)
		line.right:ClearAllPoints()
		line.right:SetPoint("TOPRIGHT", 0, -y)
		line.left:Show()
		line.right:Show()
		y = y + (left:match("^%s*$") and 8 or line.left:GetStringHeight() + 3)
	end
	for i = #list + 1, #lines do
		lines[i].left:Hide()
		lines[i].right:Hide()
	end
	frame.body:SetHeight(math.max(y, 1))
	overflow = math.max(0, y - frame.scroll:GetHeight())
end

local PRICE_LABEL = { sell = "The vendor pays", buyback = "To buy it back", buy = "Price" }

local function Status(item)
	if item.source == "buy" then
		if item.numAvailable == 0 then
			return "Sold out", "bad"
		elseif item.isPurchasable == false then
			return "You can't buy this", "bad"
		elseif item.isUsable == false then
			return "You can't use this", "bad"
		elseif not item.affordable then
			return "You can't afford this", "bad"
		elseif item.numAvailable > 0 then
			return ("%d in stock"):format(item.numAvailable), "good"
		end
		return "Available to buy", "good"
	elseif item.source == "sell" then
		if ns.Favorites:Is(item.itemID) then
			return "Favorite, never sold", "good"
		elseif item.refundable then
			return "Can be refunded", "good"
		end
		return "In your bags", "dim"
	elseif item.source == "equipped" then
		return "Equipped", "dim"
	elseif item.source == "buyback" then
		return item.affordable and "Sold to this vendor" or "You can't afford this", item.affordable and "dim" or "bad"
	end
	return "", "dim"
end

function Panel:SetItem(item)
	if not frame then
		return
	end
	local same = item and shown and item.key ~= nil and item.key == shown.key and item.itemID == shown.itemID
	shown = item
	for _, region in ipairs({ frame.iconBack, frame.name, frame.kind, frame.status, frame.scroll, frame.rule, frame.priceLabel, frame.price, frame.owned }) do
		region:SetShown(item ~= nil)
	end
	frame.empty:SetShown(item == nil)
	if not item then
		overflow, self.waitingFor = 0, nil
		return
	end

	local quality = item.quality and ITEM_QUALITY_COLORS[item.quality]
	frame.icon:SetTexture(item.icon or 134400)
	for _, edge in ipairs(frame.iconRim) do
		if quality and item.quality ~= 1 then
			edge:SetColorTexture(quality.r, quality.g, quality.b, 0.9)
		else
			edge:SetColorTexture(Theme:Get("border"))
		end
	end
	local count = item.count or 1
	frame.name:SetText((item.name or "") .. (count > 1 and "  x" .. count or ""))
	SetColor(frame.name, quality or "text")

	local kind, level = ns.Items.Kind(item)
	frame.kind:SetText(level and kind .. "\nItem level " .. level or kind)

	local status, color = Status(item)
	frame.status:SetText(status)
	frame.status:SetThemeColor(color)

	local list, id = Description(item)
	self.waitingFor = id
	if item.hasExtendedCost then
		list[#list + 1] = { "" }
		list[#list + 1] = { "You have", nil, "accent" }
		for _, cost in ipairs(ns.BulkBuy.OtherCosts(item.index)) do
			local owned = cost.owned or 0
			list[#list + 1] = { cost.name, owned .. " of " .. cost.value, "text", owned >= cost.value and "good" or "bad" }
		end
	end
	Compare(item, list)
	DrawLines(list)
	if not same then
		offset, wait = 0, SCROLL_WAIT
	end
	offset = math.min(offset, overflow)
	frame.scroll:SetVerticalScroll(offset)

	local price = (item.price or 0) > 0 and UI.Money(item.price) or ""
	if item.hasExtendedCost then
		price = strtrim(price .. " " .. ns.Items.ExtraCost(item.index))
	end
	frame.priceLabel:SetText(price ~= "" and (item.priceLabel or PRICE_LABEL[item.source] or "Worth") .. (count > 1 and " for " .. count or "") or "")
	frame.price:SetText(price)
	frame.price:SetThemeColor(item.affordable == false and "bad" or "text")
	frame.owned:SetText(item.source == "buy" and item.itemID and "You have " .. (C_Item.GetItemCount(item.itemID) or 0) or "")
end

function Panel:Place(on, x, y, height)
	if not frame then
		if not on then
			return
		end
		Build()
	end
	frame:SetShown(on)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", ns.window, "TOPLEFT", x, -y)
	frame:SetHeight(height)
end

function Panel:Redraw()
	if frame and frame:IsShown() then
		self:SetItem(shown)
	end
end
