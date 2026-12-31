-- The Repair tab: the condition of your gear, and repairing one item, everything, or with guild money.
local ADDON, ns = ...

local UI, Theme, Kit = ns.UI, ns.Theme, ns.TabKit

local Service = { key = "service", name = "Repair", order = 40, usesPanel = true }
ns.Service = Service -- the key and the code keep the old name; players see "Repair"

ns.defaults.autoRepair = "off" -- "off", "own" or "guild" (guild money first, then your own)

local SLOTS = {
	{ 1, "Head" }, { 3, "Shoulders" }, { 5, "Chest" }, { 9, "Wrists" }, { 10, "Hands" }, { 6, "Waist" },
	{ 7, "Legs" }, { 8, "Feet" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}
local SUMMARY_HEIGHT, ACTIONS_HEIGHT = 92, 54

---------------------------------------------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------------------------------------------

-- What one item would cost to repair, from the data behind its tooltip. nil when the client does not say.
local function RepairCost(read, a, b)
	local data = read and read(a, b)
	return data and data.repairCost or nil
end

local function Gear(source, link, current, most, cost)
	local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(link)
	return {
		source = source, link = link, name = name or link:match("%[(.-)%]") or "...", quality = quality, count = 1,
		icon = icon or select(5, C_Item.GetItemInfoInstant(link)), price = 0,
		current = current, most = most, share = current / most, repairCost = cost,
	}
end

-- Everything you wear and carry that can wear out. Bags come worst first.
function Service.Read()
	local worn, carried = {}, {}
	for _, info in ipairs(SLOTS) do
		local current, most = GetInventoryItemDurability(info[1])
		local link = GetInventoryItemLink("player", info[1])
		if link and most and most > 0 then
			local item = Gear("equipped", link, current, most, RepairCost(C_TooltipInfo.GetInventoryItem, "player", info[1]))
			item.key, item.slot, item.place = "worn:" .. info[1], info[1], info[2]
			worn[#worn + 1] = item
		end
	end
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local current, most = C_Container.GetContainerItemDurability(bag, slot)
			local info = most and most > 0 and C_Container.GetContainerItemInfo(bag, slot)
			if info and info.hyperlink then
				local item = Gear("sell", info.hyperlink, current, most, RepairCost(C_TooltipInfo.GetBagItem, bag, slot))
				item.key, item.bag, item.slot, item.place = ("bag:%d:%d"):format(bag, slot), bag, slot, "In your bags"
				item.itemID, item.icon = info.itemID, info.iconFileID or item.icon
				item.price = select(11, C_Item.GetItemInfo(info.hyperlink)) or 0
				carried[#carried + 1] = item
			end
		end
	end
	table.sort(carried, function(a, b)
		if a.share ~= b.share then
			return a.share < b.share
		end
		return a.key < b.key
	end)
	return worn, carried
end

-- Overall condition of what you wear: { share, damaged, broken, lowest }. Items in bags do not count.
function Service.Summary(worn)
	local sum = { current = 0, most = 0, damaged = 0, broken = 0 }
	for _, item in ipairs(worn) do
		sum.current, sum.most = sum.current + item.current, sum.most + item.most
		sum.damaged = sum.damaged + (item.current < item.most and 1 or 0)
		sum.broken = sum.broken + (item.current == 0 and 1 or 0)
		if not sum.lowest or item.share < sum.lowest.share then
			sum.lowest = item
		end
	end
	sum.share = sum.most > 0 and sum.current / sum.most or 1
	return sum
end

-- Rounds down, so 100% always means nothing to repair.
local function Percent(share)
	return math.floor(share * 100 + 0.0001) .. "%"
end

local function Level(share)
	if share >= 0.7 then
		return "good", "Good"
	elseif share >= 0.3 then
		return "accent", "Worn"
	end
	return "bad", share > 0 and "Poor" or "Broken"
end

---------------------------------------------------------------------------------------------------------------
-- Repairing one item
---------------------------------------------------------------------------------------------------------------

-- The client has no "repair this" call. The game's own window turns the repair cursor on and clicks the
-- item, so this does the same. The click only happens once the client confirms that repair mode is on,
-- because outside of it the same click would pick the item up.
function Service.RepairOne(item)
	if not CanMerchantRepair() then
		ns:Print("This vendor does not repair.")
		return false
	elseif item.current >= item.most then
		return false
	elseif item.repairCost and GetMoney() < item.repairCost then
		UIErrorsFrame:AddMessage(ERR_NOT_ENOUGH_MONEY, 1, 0.1, 0.1)
		return false
	elseif CursorHasItem() then
		ns:Print("Put down the item on your cursor first.")
		return false
	end
	local link
	if item.source == "equipped" then
		link = GetInventoryItemLink("player", item.slot)
	else
		local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
		link = info and not info.isLocked and info.hyperlink
	end
	if link ~= item.link then -- it moved since the tile was drawn
		return false
	end
	ShowRepairCursor()
	local ready = InRepairMode()
	if ready then
		ns:Fire("REPAIR_SENT", { name = item.name, link = item.link, icon = item.icon, itemID = item.itemID })
		if item.source == "equipped" then
			PickupInventoryItem(item.slot)
		else
			C_Container.PickupContainerItem(item.bag, item.slot)
		end
		PlaySound(SOUNDKIT.ITEM_REPAIR)
	else
		ns:Print("The game did not allow repairing a single item. Repair all still works.")
	end
	HideRepairCursor()
	return ready
end

local function AskGuildRepair()
	local cost, guild = ns.Items.Repair()
	if cost and cost > 0 and guild then
		ns.Confirm:Ask({
			title = "Repair with guild money?", text = "The guild bank pays " .. UI.Money(cost),
			{ "A", "Repair", function()
				RepairAllItems(true)
				PlaySound(SOUNDKIT.ITEM_REPAIR)
			end },
		})
	end
end

---------------------------------------------------------------------------------------------------------------
-- Repairing by itself, at every vendor that can. Off until you turn it on.
---------------------------------------------------------------------------------------------------------------

function Service.AutoRepair()
	local mode = ns.Options:Value("autoRepair")
	if mode == "off" or not ns.window:IsShown() then
		return
	end
	local cost, guild = ns.Items.Repair()
	if not cost or cost == 0 then
		return
	end
	if mode == "guild" and guild then
		local allowed = GetGuildBankWithdrawMoney() -- below zero means no limit
		if allowed < 0 or allowed >= cost then
			RepairAllItems(true)
			ns:Print("repaired everything with guild money for " .. UI.Money(cost) .. ".")
			return
		end
	end
	if GetMoney() >= cost then
		RepairAllItems(false)
		ns:Print("repaired everything for " .. UI.Money(cost) .. ".")
	else
		ns:Print("could not repair by itself: you need " .. UI.Money(cost) .. ".")
	end
end

local MODES = { off = "Off", own = "My money", guild = "Guild first" }
local NEXT_MODE = { off = "own", own = "guild", guild = "off" }

ns.Options:AddRow({ section = "auto", key = "autoRepair", name = "Repair at every vendor", values = { "off", "own", "guild" },
	labels = { "Off", "With my money", "Guild money first" }, handled = "repair", off = "off",
	onChange = function()
		if ns.window:IsShown() then
			ns.window:Refresh()
		end
	end })

---------------------------------------------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------------------------------------------

local grid, ui
local actionFocus -- index of the focused action, or nil while the focus is on the tiles
local actions = {}

-- The three buttons along the bottom: { name, value, enabled, run }
local function ReadActions()
	local cost, guild = ns.Items.Repair()
	local mode, other = ns.Options:Value("autoRepair"), ns.Others:Handles("repair")
	return {
		{
			name = "Repair all", enabled = (cost or 0) > 0, run = function() ns:AskRepair() end,
			value = cost and cost > 0 and UI.ShortMoney(cost) or "", note = not cost and "Not at this vendor" or cost == 0 and "Nothing to repair" or "Worn and in bags",
		},
		{
			name = "Guild repair", enabled = (cost or 0) > 0 and guild, run = AskGuildRepair, value = "",
			note = not cost and "Not at this vendor" or not guild and "No guild repairs for you" or cost == 0 and "Nothing to repair" or "The guild bank pays",
		},
		{
			name = "Auto repair", enabled = true, value = MODES[mode], hint = "Change", other = other,
			note = other and other .. " does this" or "At every vendor",
			run = function()
				ns.Others:Set("autoRepair", NEXT_MODE[mode] or "off", "repair", "off")
				ns.window:Refresh()
			end,
		},
	}
end

local function DrawActions()
	for i, action in ipairs(actions) do
		local value, note = action.value, action.note
		if ns.window:IsSimple() then -- one line: the note only where it says why something is off
			value = action.other and value .. ", " .. note or action.enabled and value or note
			note = nil
		end
		ui.actions[i]:Set(action.name, value, note, action.enabled, i == actionFocus)
	end
end

local function FocusAction(i)
	actionFocus = i
	grid:SetActive(i == nil)
	DrawActions()
	ns:SetFocusedItem(grid:Item(), grid:Owner())
	ns.Hints:Refresh()
end

local function RunAction(i)
	if actions[i].enabled then
		actions[i].run()
	end
end

function Service:Build(page)
	ui = { actions = {} }
	local summary = UI.Card(page, "panel", "border")
	summary:SetPoint("TOPLEFT", 0, 0)
	summary:SetPoint("TOPRIGHT", 0, 0)
	summary:SetHeight(SUMMARY_HEIGHT - 8)
	local heading = UI.Text(summary, 13, "accent")
	heading:SetPoint("TOPLEFT", 14, -10)
	heading:SetText("GEAR CONDITION")
	ui.percent = UI.Text(summary, 36, "good")
	ui.percent:SetPoint("LEFT", 14, -10)
	ui.level = UI.Text(summary, 17, "good")
	ui.level:SetPoint("TOPLEFT", 150, -10)
	ui.facts = UI.Text(summary, 14, "dim")
	ui.facts:SetPoint("BOTTOMLEFT", 150, 11)
	ui.track = CreateFrame("Frame", nil, summary)
	ui.track:SetPoint("TOPLEFT", 150, -36)
	ui.track:SetPoint("TOPRIGHT", -14, -36)
	ui.track:SetHeight(10)
	UI.Fill(ui.track, "bg")
	ui.bar = ui.track:CreateTexture(nil, "ARTWORK")
	ui.bar:SetPoint("TOPLEFT")
	ui.bar:SetPoint("BOTTOMLEFT")

	local area = CreateFrame("Frame", nil, page)
	local simple = ns.window:IsSimple()
	local width, height = page:GetWidth(), page:GetHeight() - SUMMARY_HEIGHT - (simple and 102 or ACTIONS_HEIGHT)
	area:SetPoint("TOPLEFT", 0, -SUMMARY_HEIGHT)
	area:SetSize(width, height)
	grid = Kit.Grid(area, width, height, {
		focus = function(item)
			actionFocus = nil
			DrawActions()
			ns:SetFocusedItem(item, grid:Owner())
			ns.Hints:Refresh()
		end,
		activate = function(item) Service.RepairOne(item) end,
		draw = function(tile, item)
			tile.label:SetText(Percent(item.share))
			tile.label:SetThemeColor((Level(item.share)))
			if item.current == 0 then
				tile.icon:SetVertexColor(1, 0.3, 0.3)
			end
		end,
	})

	local each = simple and width or (width - 16) / 3
	for i = 1, 3 do
		local button = Kit.Button(page, each, simple and 30 or ACTIONS_HEIGHT - 6, function() FocusAction(i) end, function()
			FocusAction(i)
			RunAction(i)
		end)
		button:SetPoint("BOTTOMLEFT", simple and 0 or (i - 1) * (each + 8), simple and (3 - i) * 34 or 0)
		ui.actions[i] = button
	end
end

function Service:Refresh()
	local worn, carried = Service.Read()
	local sum = Service.Summary(worn)
	local color, word = Level(sum.share)
	if sum.broken > 0 then
		color, word = "bad", sum.broken == 1 and "1 item is broken" or sum.broken .. " items are broken"
	end
	ui.percent:SetText(#worn > 0 and Percent(sum.share) or "-")
	ui.percent:SetThemeColor(color)
	ui.level:SetText(#worn > 0 and word or "You wear nothing that can wear out")
	ui.level:SetThemeColor(color)
	ui.bar:SetWidth(math.max(ui.track:GetWidth() * sum.share, 1))
	local r, g, b = Theme:Get(color)
	ui.bar:SetColorTexture(r, g, b, 1)
	local facts = { sum.damaged == 0 and "Nothing you wear needs repair" or ("%d of %d worn items need repair"):format(sum.damaged, #worn) }
	if sum.lowest and sum.damaged > 0 then
		facts[2] = ("Lowest: %s, %s"):format(sum.lowest.place, Percent(sum.lowest.share))
	end
	if ns.window:IsSimple() and facts[2] then
		facts = { ("%d of %d worn, %s"):format(sum.damaged, #worn, facts[2]:gsub("^L", "l")) }
	end
	ui.facts:SetText(table.concat(facts, "     "))

	grid:SetGroups({ { name = "Worn", items = worn }, { name = "In bags", items = carried } },
		"You have no gear that can wear out.")
	actions = ReadActions()
	if #grid.slots == 0 and not actionFocus then
		actionFocus = 1
	end
	grid:SetActive(actionFocus == nil)
	DrawActions()
	ns:SetFocusedItem(grid:Item(), grid:Owner())
end

function Service:Close()
	actionFocus, grid.focus = nil, nil -- the next visit starts at the first item
end

function Service:UsesStick()
	return grid:UsesStick()
end

function Service:OnButton(key, isRepeat)
	if ns.Layout.JUMPS[key] then
		if actionFocus then
			FocusAction(nil)
		end
		grid:Jump(key)
		return true
	end
	if actionFocus then
		local simple = ns.window:IsSimple() -- there the three stand under each other
		if simple and (key == "LEFT" or key == "RIGHT") then
			return true
		elseif simple and (key == "DOWN" or key == "UP" and actionFocus > 1) or key == "LEFT" or key == "RIGHT" then
			local i = actionFocus + ((key == "LEFT" or key == "UP") and -1 or 1)
			if actions[i] then
				FocusAction(i)
			end
			return true
		elseif key == "UP" then
			if not isRepeat and grid.focus then
				FocusAction(nil)
			end
			return true
		elseif key == "DOWN" then
			return true
		end
	elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
		if not grid:Move(key) and key == "DOWN" and not isRepeat then
			FocusAction(1)
		end
		return true
	end
	if isRepeat then
		return true
	elseif key == "A" then
		if actionFocus then
			RunAction(actionFocus)
		elseif grid:Item() then
			Service.RepairOne(grid:Item())
		end
		return true
	elseif key == "Y" then
		ns:AskRepair()
		return true
	end
end

function Service:Hints()
	local list = {}
	local item = grid and grid:Item()
	if actionFocus then
		if actions[actionFocus] and actions[actionFocus].enabled then
			list[1] = { "A", actions[actionFocus].hint or actions[actionFocus].name }
		end
	elseif item and item.current < item.most and CanMerchantRepair() then
		list[1] = { "A", item.repairCost and "Repair for " .. UI.ShortMoney(item.repairCost) or "Repair this" }
	end
	if actions[1] and actions[1].enabled then
		list[#list + 1] = { "Y", "Repair all" }
	end
	if grid then
		grid:AddHint(list)
	end
	return list
end

ns:AddTab(Service)
