-- The vendor window: tabs on top, categories on the left, item tiles in the middle, details of the
-- focused item on the right (or a strip under the tiles), and button hints along the bottom.
-- The simple layout is the same window made small: six tiles across, pictures for tabs, the categories in a list that
-- opens over the tiles, and item details only in the tooltip beside it.
local ADDON, ns = ...

local Items, Layout, UI, Theme = ns.Items, ns.Layout, ns.UI, ns.Theme

local WIDTH, WIDE, HEIGHT = 756, 1032, 580 -- without and with the item panel
local MARGIN, SIDE_WIDTH = 16, 172
local AREA_X, AREA_Y, AREA_WIDTH = 204, 98, 536
local BODY = 436 -- height between the tabs and the hints
local COLUMNS = 8 -- tiles in a row
local simple = false -- the small layout, from Options
local areaHeight = BODY -- less when the strip is under the tiles
local TILE = 54
local ROW = 32 -- category rows
local LINE_WIDTH, LINE_HEIGHT = 264, 42 -- one item in the list view, which has two columns

-- Tabs with Build belong to other files, which add them with ns:AddTab.
local TABS = {
	{ key = "buy", order = 10, name = "Buy", empty = "This vendor has nothing to sell." },
	{ key = "sell", order = 20, name = "Sell", empty = "You have nothing this vendor would buy." },
	{ key = "buyback", order = 30, name = "Buy Back", empty = "Nothing to buy back." },
}

local window = CreateFrame("Frame", "ForvenderFrame", UIParent)
ns.window = window
window:Hide()
window:SetSize(WIDTH, HEIGHT)
window:SetFrameStrata("HIGH")
window:SetToplevel(true)
window:EnableMouse(true)
window:SetMovable(true)
window:SetClampedToScreen(true)
table.insert(UISpecialFrames, "ForvenderFrame") -- Esc closes it

local tab = "buy" -- key of the open tab
local custom -- the open tab, when it belongs to another file
local customItem, customOwner -- what that tab has focused, and the frame a tooltip docks to
local category = "all"
local only -- the category that holds everything here: then there is no "All", and that one opens
local wasAll -- it stands in for "All", which comes back when a second kind of item does
local zone = "grid" -- what the D-pad moves in: "grid" or "side"
local items, groups, pages, slots = {}, {}, {}, {}
local touched -- true once something was pressed or pointed at since the tab opened
local held -- the order of the vendor's goods, kept while someone chooses: { [key] = { n, itemID, shelf, meal } }
local visible = {} -- the items the filters let through, sorted
local sets = {} -- armor that belongs together, from Layout.Sets: a category of its own, besides Armor
local best -- on the Sell tab: what Forever Profiteer would sell here, from Modules/Profiteer.lua
local focus -- the focused slot from Layout.Paginate
local page = 1
local sideRow = 1
local rows, tiles, headers = {}, {}, {}
local side = {} -- the rows on show in the category column, from SideRows
local dirty

local Render, Arrange, PlacePage -- defined below

-- The sizes above, for the chosen layout. Returns true if it changed.
local function Measure()
	if simple == (ns.db.layout == "simple") then
		return false
	end
	simple = not simple
	if simple then
		WIDTH, WIDE, HEIGHT, MARGIN, BODY = 430, 430, 528, 14, 390
		AREA_X, AREA_Y, AREA_WIDTH, COLUMNS, LINE_WIDTH = 14, 76, 402, 6, 398
	else
		WIDTH, WIDE, HEIGHT, MARGIN, BODY = 756, 1032, 580, 16, 436
		AREA_X, AREA_Y, AREA_WIDTH, COLUMNS, LINE_WIDTH = 204, 98, 536, 8, 264
	end
	return true
end
local BAR = 32 -- height of the line with the category in the simple layout, above the tiles

---------------------------------------------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------------------------------------------

ns.Skin:Dress(window) -- background, shade and frame

local top = CreateFrame("Frame", nil, window) -- drag handle
top:SetPoint("TOPLEFT")
top:SetPoint("TOPRIGHT")
top:SetHeight(50)
top:EnableMouse(true)
top:RegisterForDrag("LeftButton")
top:SetScript("OnDragStart", function() window:StartMoving() end)
top:SetScript("OnDragStop", function()
	window:StopMovingOrSizing()
	local point, _, relativePoint, x, y = window:GetPoint(1)
	ns.db.point = { point, relativePoint, x, y }
	ns.Bags.dragged = true
	ns:Fire("LAYOUT_CHANGED")
end)

local title = UI.Text(top, 24, "accent")
title:SetPoint("LEFT", MARGIN, -3)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local close = CreateFrame("Button", nil, top)
close:SetSize(26, 26)
close:SetPoint("TOPRIGHT", -8, -8)
close.x = UI.Text(close, 20, "dim")
close.x:SetPoint("CENTER")
close.x:SetText("x")
close:SetScript("OnEnter", function(self) self.x:SetThemeColor("text") end)
close:SetScript("OnLeave", function(self) self.x:SetThemeColor("dim") end)
close:SetScript("OnClick", function() window:Hide() end)

local money = UI.Text(top, 17, "text")
money:SetPoint("RIGHT", -44, -3)

-- What you have of the other currencies this vendor takes, left of your money. Pointing at them shows their names.
local purse = CreateFrame("Frame", nil, top)
purse:SetPoint("RIGHT", money, "LEFT", -20, 0)
purse:SetSize(1, 24)
purse:EnableMouse(true)
purse:SetMouseClickEnabled(false) -- dragging the window still works here
purse.text = UI.Text(purse, 16, "text")
purse.text:SetPoint("RIGHT")
purse:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText("You have")
	for _, currency in ipairs(self.list) do
		GameTooltip:AddLine(currency.owned .. "  " .. currency.name, 1, 1, 1)
	end
	GameTooltip:Show()
end)
purse:SetScript("OnLeave", function() GameTooltip:Hide() end)

local TITLE_ROOM = 240 -- less in the simple layout: the vendor's name always gets at least this much

local function FillTop()
	money:SetText(UI.Money(GetMoney()))
	title:SetText(UnitName("npc") or "Vendor")
	local least = simple and 130 or TITLE_ROOM
	local room = window:GetWidth() - MARGIN - 44 - money:GetStringWidth() - 40
	local list, shown = Items.Currencies(), ""
	for i, currency in ipairs(list) do
		local more = #list > i and "   +" .. #list - i or ""
		local text = shown .. (i > 1 and "   " or "") .. ("%d |T%s:16:16|t"):format(currency.owned, currency.texture or 134400)
		purse.text:SetText(text .. more)
		if purse.text:GetStringWidth() > room - least then
			purse.text:SetText(shown .. "   +" .. #list - i + 1)
			break
		end
		shown = text
	end
	if not list[1] then
		purse.text:SetText("")
	end
	purse.list = list
	purse:SetShown(list[1] ~= nil)
	purse:SetWidth(math.max(purse.text:GetStringWidth(), 1))
	title:SetWidth(math.max(room - purse.text:GetStringWidth(), least))
end

local function Rule(y)
	local line = window:CreateTexture(nil, "BORDER")
	line:SetHeight(1)
	function line:PlaceAt(at)
		self:SetPoint("TOPLEFT", MARGIN, -at)
		self:SetPoint("TOPRIGHT", -MARGIN, -at)
	end
	line:PlaceAt(y)
	Theme:Paint(line, function(region)
		local r, g, b = Theme:Get("border")
		region:SetColorTexture(r, g, b, 0.45)
	end)
	return line
end
local upperRule, lowerRule = Rule(90), Rule(540)

-- Tabs
local leftGlyph = UI.Glyph(window, 24, "LT")
local rightGlyph = UI.Glyph(window, 24, "RT")

local PICTURES = { buy = 0, sell = 1, buyback = 2, service = 3, junk = 4, history = 5, atlas = 6 } -- places in Art\\tabs, four in a row

local function TabButton(info)
	local button = CreateFrame("Button", nil, window)
	button:SetSize(104, 32)
	button.text = UI.Text(button, 17, "dim")
	button.text:SetText(info.name)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetSize(22, 22)
	button.icon:SetTexture("Interface\\AddOns\\Forvender\\Art\\tabs")
	local place = PICTURES[info.key] or 7
	button.icon:SetTexCoord(place % 4 / 4, place % 4 / 4 + 0.25, math.floor(place / 4) / 2, math.floor(place / 4) / 2 + 0.5)
	button.line = button:CreateTexture(nil, "ARTWORK")
	button.line:SetPoint("BOTTOMLEFT", 8, 0)
	button.line:SetPoint("BOTTOMRIGHT", -8, 0)
	button.line:SetHeight(3)
	Theme:Paint(button.line, function(region) region:SetColorTexture(Theme:Get("accent")) end)
	button:SetScript("OnClick", function() window:SetTab(info.key) end)
	return button
end

-- Simple: a picture for each tab, and the name only on the open one.
local function PlaceTabs()
	table.sort(TABS, function(a, b) return a.order < b.order end)
	local pitch = math.min(108, math.floor((WIDTH - MARGIN * 2 - 60) / #TABS)) -- all of them fit the narrow window
	local x, y = MARGIN + 30, simple and -41 or -52
	local rest = simple and 36
	leftGlyph:SetPoint("TOPLEFT", MARGIN, y - 4)
	for _, info in ipairs(TABS) do
		info.button = info.button or TabButton(info)
		local button, open = info.button, info.key == tab
		local width = not simple and pitch or open and WIDTH - MARGIN * 2 - 60 - rest * (#TABS - 1) or rest
		button:ClearAllPoints()
		button:SetWidth(width - 4)
		button:SetPoint("TOPLEFT", x, y)
		button.icon:SetShown(simple)
		button.icon:ClearAllPoints()
		button.text:ClearAllPoints()
		if simple and open then
			local wide = button.text:GetStringWidth()
			button.icon:SetPoint("CENTER", -wide / 2 - 4, 0)
			button.text:SetPoint("CENTER", 13, 0)
		else
			button.icon:SetPoint("CENTER")
			button.text:SetPoint("CENTER")
		end
		button.text:SetShown(not simple or open)
		x = x + width
	end
	rightGlyph:SetPoint("TOPLEFT", x + 6, y - 4)
end
PlaceTabs()

-- Adds a tab that draws itself. CONTRACT.md describes the table.
function ns:AddTab(info)
	TABS[#TABS + 1] = info
	PlaceTabs()
end

function ns:HasTab(key)
	for _, info in ipairs(TABS) do
		if info.key == key then
			return true
		end
	end
	return false
end

-- Tile area
local area = CreateFrame("Frame", nil, window)
area:SetPoint("TOPLEFT", AREA_X, -AREA_Y)
area:SetSize(AREA_WIDTH, areaHeight)
area:EnableMouseWheel(true)

local pageText = UI.PageText(area, 14)
pageText:SetPoint("TOPRIGHT", -6, -4)

local empty = UI.Text(area, 18, "dim")
empty:SetPoint("CENTER")

-- Simple: which category is open, above the tiles, and the list it opens over them.
local bar = CreateFrame("Button", nil, window)
bar:SetHeight(BAR - 6)
bar.left = UI.Glyph(bar, 22, "LB")
bar.left:SetPoint("LEFT")
bar.name = UI.Text(bar, 16, "accent")
bar.name:SetPoint("LEFT", 32, 0)
bar.right = UI.Glyph(bar, 22, "RB")
bar.right:SetPoint("LEFT", bar.name, "RIGHT", 10, 0)
bar.note = UI.PageText(bar, 13)
bar.note:SetPoint("RIGHT", -2, 0)
local drawer = UI.Panel(window, "bg", "border")
drawer:SetFrameLevel(window:GetFrameLevel() + 20)
drawer:EnableMouse(true) -- so the tiles underneath do not react
drawer.back = drawer:CreateTexture(nil, "BACKGROUND", nil, -1) -- nothing shines through
drawer.back:SetPoint("TOPLEFT", 2, -2)
drawer.back:SetPoint("BOTTOMRIGHT", -2, 2)
Theme:Paint(drawer.back, function(region)
	local r, g, b = Theme:Get("bg")
	region:SetColorTexture(r, g, b, 1)
end)
drawer:Hide()

-- The outline of the focused item sticks out a little, so it would show beside whatever covers the items.
local outlines = {}

function window:HideWhenCovered(outline)
	outlines[#outlines + 1] = outline
end

local function CoverChanged()
	local covered = window.pickerSlot:IsShown() or window.optionsSlot:IsShown() or window.previewSlot:IsShown() or window.confirmSlot:IsShown()
	for _, outline in ipairs(outlines) do
		outline:SetAlpha(covered and 0 or 1)
	end
end

-- Where the quantity picker, the options and yes/no questions appear, on top of the tiles.
local function Overlay(cover)
	local frame = CreateFrame("Frame", nil, window)
	frame:SetAllPoints(area)
	frame:SetFrameLevel(window:GetFrameLevel() + 40)
	local back = frame:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	Theme:Paint(back, function(region)
		local r, g, b = Theme:Get("bg")
		region:SetColorTexture(r, g, b, cover)
	end)
	frame:EnableMouse(true) -- so the tiles underneath do not react
	frame:Hide()
	return frame
end
window.pickerSlot = Overlay(1)
window.optionsSlot = Overlay(1)
window.previewSlot = Overlay(1)
window.confirmSlot = Overlay(0.7)
for _, slot in ipairs({ window.pickerSlot, window.optionsSlot, window.previewSlot, window.confirmSlot }) do
	slot:SetScript("OnShow", CoverChanged)
	slot:SetScript("OnHide", CoverChanged)
end
window:HookScript("OnShow", CoverChanged) -- what closes together with the window is not told that it hid
window.optionsSlot:ClearAllPoints() -- the options cover the categories too, and open from every tab
window.optionsSlot:SetPoint("TOPLEFT", MARGIN, -AREA_Y)
window.optionsSlot:SetSize(WIDTH - MARGIN * 2, BODY)

-- True in the small layout. Pages of tabs are built again when it changes, with page:GetWidth() at 402 x 390.
function window:IsSimple()
	return simple
end

-- Strip about the focused item
local strip = UI.Panel(window, "panel", "border")
strip:SetPoint("BOTTOMLEFT", window, "TOPLEFT", MARGIN, -(AREA_Y + BODY))
strip:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -MARGIN, -(AREA_Y + BODY))
strip:SetHeight(42)
strip.name = UI.Text(strip, 17, "text")
strip.name:SetPoint("TOPLEFT", 12, -4)
strip.name:SetWidth(330)
strip.name:SetJustifyH("LEFT")
strip.name:SetWordWrap(false)
strip.kind = UI.Text(strip, 12, "dim")
strip.kind:SetPoint("BOTTOMLEFT", 12, 5)
strip.price = UI.Text(strip, 16, "text")
strip.price:SetPoint("RIGHT", -12, 0)
strip.owned = UI.Text(strip, 14, "dim")
strip.owned:SetPoint("RIGHT", strip.price, "LEFT", -18, 0)

ns.Hints.bar = CreateFrame("Frame", nil, window)
window.hints = ns.Hints.bar

---------------------------------------------------------------------------------------------------------------
-- Focus
---------------------------------------------------------------------------------------------------------------

function ns:GetFocusedItem()
	if custom then
		return customItem
	end
	return zone == "grid" and focus and focus.item or nil
end

local comparing -- true or false once the right stick button was pressed, until the vendor closes; nil: as in Options

local function Shown()
	if comparing == nil then
		return ns.db.compare
	end
	return comparing
end

local function Comparing()
	return Shown() or IsShiftKeyDown()
end

function window:ForgetCompare()
	comparing = nil
end

-- The right stick button shows or hides what you wear, on anything you could wear.
local function CanCompare()
	local item = ns:GetFocusedItem()
	return item and ns.Panel:WornSlots(item)[1] ~= nil
end

local function ShowTooltip()
	local item = ns:GetFocusedItem()
	local tile
	if custom then
		tile = item and customOwner
	else
		tile = item and tiles[focus.tile]
	end
	if not tile then
		VendorTooltipDock:Hide()
	elseif ns.db.details == "panel" and not simple then -- the panel describes the item; beside the window only what you wear
		local slots = Comparing() and ns.Panel:WornSlots(item) or {}
		if not slots[1] or not VendorTooltipDock:ShowWorn(tile, slots[1], slots[2]) then
			VendorTooltipDock:Hide()
		end
	elseif item.source == "buy" then
		VendorTooltipDock:ShowMerchantItem(tile, item.index)
	elseif item.source == "buyback" then
		VendorTooltipDock:ShowBuybackItem(tile, item.index)
	elseif item.source == "sell" then
		VendorTooltipDock:ShowBagItem(tile, item.bag, item.slot)
	elseif item.link then
		VendorTooltipDock:ShowHyperlink(tile, item.link)
	else
		VendorTooltipDock:Hide()
	end
end

-- The level comes first, so that it stays readable where a long kind is cut off.
local function KindLine(item)
	local kind, level = Items.Kind(item)
	return level and "Item level " .. level .. (kind ~= "" and ", " .. kind or "") or kind
end

local function UpdateStrip()
	local item = ns:GetFocusedItem()
	strip.name:SetText("")
	strip.kind:SetText("")
	strip.price:SetText("")
	strip.owned:SetText("")
	if not item then
		strip.name:SetTextColor(Theme:Get("dim"))
		strip.name:SetText(side[sideRow] and side[sideRow].name or "")
		return
	end
	local color = item.quality and ITEM_QUALITY_COLORS[item.quality]
	if color then
		strip.name:SetTextColor(color.r, color.g, color.b)
	else
		strip.name:SetTextColor(Theme:Get("text"))
	end
	strip.kind:SetText(KindLine(item))
	strip.name:SetText(item.name .. (item.count > 1 and "  x" .. item.count or ""))
	local price = item.price > 0 and UI.Money(item.price) or ""
	if item.hasExtendedCost then
		price = strtrim(price .. " " .. Items.ExtraCost(item.index))
	end
	strip.price:SetText(price)
	strip.price:SetThemeColor(item.affordable and "text" or "bad")
	if item.source == "buy" and item.itemID then
		local notes = {}
		if item.numAvailable >= 0 then
			notes[1] = item.numAvailable == 0 and "Sold out" or item.numAvailable .. " in stock"
		end
		notes[#notes + 1] = "You have " .. (C_Item.GetItemCount(item.itemID) or 0)
		strip.owned:SetText(table.concat(notes, "   "))
	end
end

local function FocusChanged()
	Render()
	ShowTooltip()
	UpdateStrip()
	ns.Panel:SetItem(ns:GetFocusedItem())
	ns.Hints:Refresh()
	ns:Fire("FOCUS_CHANGED", ns:GetFocusedItem())
end

-- For tabs from other files: shows an item in the panel, or empties it with nil. source is "equipped" (slot),
-- "sell" (bag, slot) or "link" (link). owner is the focused button, for people who use the docked tooltip.
function ns:SetFocusedItem(item, owner)
	if not custom then
		return
	end
	customItem, customOwner = item, owner
	ShowTooltip()
	ns.Panel:SetItem(item)
	ns.Hints:Refresh()
	ns:Fire("FOCUS_CHANGED", item)
end

local function FocusSlot(slot)
	zone, focus = slot and "grid" or "side", slot
	page = slot and slot.page or 1
	FocusChanged()
end

---------------------------------------------------------------------------------------------------------------
-- Category column
---------------------------------------------------------------------------------------------------------------

-- What everything here is, if it is all one kind. What you can still return is that besides being a kind.
local function OnlyKind()
	local found
	for _, group in ipairs(groups) do
		if group.key ~= "refund" then
			if found then
				return nil
			end
			found = group.key
		end
	end
	return found or groups[1] and groups[1].key
end

-- "All", the categories that have items, then the actions at the bottom.
local function SideRows()
	local list = {}
	if not only then
		list[1] = { key = "all", name = "All", count = #visible, icon = "Interface\\Icons\\INV_Misc_Coin_02" }
	end
	if best then
		list[#list + 1] = { key = "best", name = "Vendor-best", count = best.stacks, icon = "Interface\\Icons\\INV_Misc_Coin_01" }
	end
	for _, group in ipairs(groups) do
		list[#list + 1] = { key = group.key, name = group.name, count = #group.items, icon = group.icon }
		if group.key == "armor" and sets[1] then
			list[#list + 1] = { key = "sets", name = "Sets", count = #sets, icon = "Interface\\Icons\\INV_Chest_Cloth_21" }
		end
	end
	list.categories = #list
	local cost = Items.Repair()
	if cost and not ns:HasTab("service") then
		list[#list + 1] = {
			key = "repair", name = "Repair", action = function() ns:AskRepair() end,
			note = cost > 0 and UI.ShortMoney(cost) or "Done", icon = "Interface\\Icons\\Trade_BlackSmithing",
		}
	end
	for _, row in ipairs(ns.Profiteer:SideRows(tab)) do
		list[#list + 1] = row
	end
	list[#list + 1] = {
		key = "game", name = "WoW window", action = function() ns:SetEnabled(false) end, verb = "Switch",
		icon = "Interface\\Icons\\INV_Misc_Book_09",
	}
	list[#list + 1] = {
		key = "options", name = "Options", action = function() ns.Options:Open() end,
		icon = "Interface\\Icons\\INV_Misc_Gear_01",
	}
	return list
end

local firstGear -- which gear the game showed when the vendor opened: LE_LOOT_FILTER_CLASS, _ALL...

function window:ResetGear()
	if ns.db.allClasses then
		SetMerchantFilter(LE_LOOT_FILTER_ALL)
	else
		ResetSetMerchantFilter()
	end
	firstGear = GetMerchantFilter()
end

local function GearChanged()
	return GetMerchantFilter() ~= firstGear
end

-- What else stands in the top right corner of the items, after the page number.
local function PageNote()
	local notes = {}
	if category == "best" then -- its items are never filtered
		notes[1] = best.now == 0 and "Keeping everything" or "Sells for " .. UI.ShortMoney(best.total)
	elseif #visible < #items then
		notes[1] = #items - #visible .. " filtered out"
	elseif tab == "buy" and GearChanged() then
		notes[1] = "Filtered"
	end
	return notes[1] or ""
end

local function Lines(list)
	local count = 0
	for _, sheet in ipairs(list) do
		count = count + #sheet.lines
	end
	return count
end

local function SelectCategory(key)
	category = key
	local shown = {}
	if key == "best" then
		shown[1] = { key = "best", name = "Vendor-best", count = best.stacks, items = Layout.Sort(best.items, ns.db.sort) }
	end
	if key == "sets" then
		shown = sets
	end
	for _, group in ipairs(groups) do
		if (key == "weapons" or key == "armor") and group.key == key and ns.db.sort == "type" then
			shown = key == "weapons" and Layout.ByHandAndType(group) or Layout.ByPlace(group)
		elseif group.key == key and ns.db.sort == "type" and key ~= "junk" and key ~= "refund" and tab ~= "buyback" then
			shown = Layout.ByShelf(group)
		elseif key == "all" and group.key == "use" and ns.db.sort == "type" then
			for _, meal in ipairs(Layout.ByMeal(group)) do
				shown[#shown + 1] = meal
			end
		elseif key == "all" and group.key == "weapons" and ns.db.sort == "type" then
			for _, hand in ipairs(Layout.ByHand(group)) do
				shown[#shown + 1] = hand
			end
		elseif key == "all" or group.key == key then
			shown[#shown + 1] = group
		end
	end
	local list = ns.db.view == "list"
	local columns = list and (simple and 1 or 2) or COLUMNS
	local function Lay(snap)
		return UI.Paginate(shown, {
			columns = columns, cellWidth = AREA_WIDTH / columns, height = areaHeight, snap = snap,
			cellHeight = list and LINE_HEIGHT + 4 or ns.db.tilePrices and 78 or 62,
		}, function(count)
			local note = PageNote()
			return simple and "" or count > 1 and ("Page %d of %d%s"):format(count, count, note ~= "" and "   " .. note or "") or note
		end)
	end
	pages, slots = Lay(list and 1 or 2)
	if simple and not list then -- two groups of three fill a row of six, which steps of two columns can't do
		local others, otherSlots = Lay(3)
		if Lines(others) < Lines(pages) then
			pages, slots = others, otherSlots
		end
	end
	empty:SetShown(#slots == 0)
end

local function SideRowButton(i)
	local row = rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, window)
	row:SetSize(SIDE_WIDTH, ROW)
	row:SetFrameLevel(drawer:GetFrameLevel() + 1)
	UI.Fill(row, "panel")
	UI.Outline(row, 1, "border")
	row.glow = row:CreateTexture(nil, "ARTWORK")
	row.glow:SetAllPoints()
	Theme:Paint(row.glow, function(region)
		local r, g, b = Theme:Get("accent")
		region:SetColorTexture(r, g, b, 0.22)
	end)
	row.focus = CreateFrame("Frame", nil, row)
	row.focus:SetAllPoints()
	UI.Outline(row.focus, 2, "focus", "OVERLAY")
	row.icon = row:CreateTexture(nil, "OVERLAY")
	row.icon:SetSize(20, 20)
	row.icon:SetPoint("LEFT", 8, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.name = UI.Text(row, 16, "text")
	row.name:SetPoint("LEFT", 36, 0)
	row.count = UI.Text(row, 14, "dim")
	row.count:SetPoint("RIGHT", -10, 0)
	row:SetScript("OnClick", function() window:ActivateSide(i) end)
	rows[i] = row
	return row
end

local function RenderSide()
	-- With every kind of item and every action there, the rows get a little lower so that all of them fit.
	if simple then
		local opened = zone == "side" and (slots[1] ~= nil or drawer.pulled) or false
		drawer:SetShown(opened)
		for _, info in ipairs(side) do
			if info.key == category then
				bar.name:SetText(("%s  %d"):format(info.name, info.count or 0))
			end
		end
		if not opened then
			for _, row in ipairs(rows) do
				row:Hide()
			end
			return
		end
	end
	local ROW = simple and 28 or ROW
	local left, top, bottom = MARGIN + (simple and 6 or 0), AREA_Y + (simple and BAR + 6 or 0), AREA_Y + (simple and BODY - 6 or areaHeight)
	local room = bottom - top - (#side - side.categories) * (ROW + 4) - 4
	local pitch = math.min(ROW + 1, math.floor(room / side.categories))
	for i, info in ipairs(side) do
		local row = SideRowButton(i)
		row:ClearAllPoints()
		if info.action then -- actions sit at the bottom of the column
			row:SetPoint("BOTTOMLEFT", window, "TOPLEFT", left, -bottom + (#side - i) * (ROW + 4))
		else
			row:SetPoint("TOPLEFT", left, -top - (i - 1) * pitch)
		end
		row:SetHeight(info.action and ROW or pitch - 1)
		row.icon:SetTexture(info.icon)
		row.name:SetText(info.name)
		row.count:SetText(info.note or info.count or "")
		row.glow:SetShown(info.key == category)
		row.focus:SetShown(zone == "side" and i == sideRow)
		row.name:SetThemeColor((info.key == category or (zone == "side" and i == sideRow)) and "accent" or "text")
		row:Show()
	end
	for i = #side + 1, #rows do
		rows[i]:Hide()
	end
end

---------------------------------------------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------------------------------------------

local function Tile(i)
	local tile = tiles[i]
	if tile then
		return tile
	end
	tile = CreateFrame("Button", nil, area)
	tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	tile:RegisterForDrag("LeftButton")
	tile:SetScript("OnDragStart", function(self)
		if self.slot.item.source == "buy" then
			ns.Drag:Buy(self.slot.item)
		end
	end)
	tile.back = UI.Fill(tile, "panel")
	tile.icon = tile:CreateTexture(nil, "ARTWORK")
	tile.icon:SetPoint("LEFT", 2, 0)
	tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	tile.rim = {}
	for e, edge in ipairs(UI.Outline(tile, 2, "border", "OVERLAY")) do
		tile.rim[e] = edge
	end
	tile.focus = CreateFrame("Frame", nil, tile)
	tile.focus:SetPoint("TOPLEFT", -3, 3)
	tile.focus:SetPoint("BOTTOMRIGHT", 3, -3)
	UI.Outline(tile.focus, 3, "focus", "OVERLAY")
	window:HideWhenCovered(tile.focus)
	tile.count = tile:CreateFontString(nil, "OVERLAY")
	tile.count:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
	tile.count:SetPoint("BOTTOMRIGHT", tile.icon, -2, 2)
	tile.stock = tile:CreateFontString(nil, "OVERLAY")
	tile.stock:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
	tile.stock:SetPoint("TOPLEFT", 4, -4)
	tile.stock:SetTextColor(1, 0.82, 0)
	tile.best = tile:CreateTexture(nil, "OVERLAY") -- marks what is better sold here than at the auction house
	tile.best:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	tile.best:SetSize(14, 14)
	tile.best:SetPoint("TOPLEFT", tile.icon, 2, -2)
	tile.star = ns.Favorites:Star(tile, tile.icon)
	tile.price = UI.Text(tile, 13, "text")
	tile.name = UI.Text(tile, 15, "text") -- name and kind only show in the list view
	tile.name:SetPoint("TOPLEFT", LINE_HEIGHT + 6, -4)
	tile.kind = UI.Text(tile, 12, "dim")
	tile.kind:SetPoint("BOTTOMLEFT", LINE_HEIGHT + 6, 6)
	for _, text in ipairs({ tile.name, tile.kind }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	tile:SetScript("OnEnter", function(self)
		-- Turning a page with the controller can slide a tile under a resting mouse; that is not a hover.
		if not ns.Input:MouseIsResting() and (self.slot ~= focus or zone ~= "grid") then
			touched = true
			FocusSlot(self.slot)
		end
	end)
	tile:SetScript("OnClick", function(self, button)
		FocusSlot(self.slot)
		if IsModifiedClick("DRESSUP") and ns.Preview:Open(self.slot.item) then
			return
		elseif IsModifiedClick() and self.slot.item.link and HandleModifiedItemClick(self.slot.item.link) then
			return
		end
		window:OnButton(button == "RightButton" and self.slot.item.source == "buy" and "X" or "A", false)
	end)
	tiles[i] = tile
	return tile
end

local function RenderTile(tile, slot)
	local item = slot.item
	tile.slot = slot
	tile:ClearAllPoints()
	local list = ns.db.view == "list"
	local size = list and LINE_HEIGHT or TILE
	tile:SetSize(list and LINE_WIDTH or TILE, size)
	tile:SetPoint("TOPLEFT", slot.x + (list and 2 or (AREA_WIDTH / COLUMNS - TILE) / 2), -slot.y - (list and 2 or 4))
	tile.icon:SetSize(size - 4, size - 4)
	tile.name:SetWidth(LINE_WIDTH - LINE_HEIGHT - 12)
	tile.icon:SetTexture(item.icon or 134400)
	local blocked = item.isPurchasable == false or item.isUsable == false
	local gone = item.numAvailable == 0 or item.locked or (category == "best" and item.best == "keep")
	tile.icon:SetDesaturated(gone or not item.affordable)
	if blocked then
		tile.icon:SetVertexColor(1, 0.3, 0.3)
	elseif gone or not item.affordable then
		tile.icon:SetVertexColor(0.5, 0.5, 0.5)
	else
		tile.icon:SetVertexColor(1, 1, 1)
	end
	local color = item.quality and item.quality ~= 1 and ITEM_QUALITY_COLORS[item.quality]
	for _, edge in ipairs(tile.rim) do
		if color then
			edge:SetColorTexture(color.r, color.g, color.b, 0.9)
		else
			local r, g, b = Theme:Get("border")
			edge:SetColorTexture(r, g, b, 0.6)
		end
	end
	tile.count:SetText(item.count > 1 and item.count or "")
	tile.best:SetShown(item.best == "sell")
	tile.star:SetShown(item.source == "sell" and ns.Favorites:Is(item.itemID) == true)
	tile.stock:SetText(item.source == "buy" and item.numAvailable > 0 and item.numAvailable or "")
	local price = ""
	if ns.db.tilePrices or list then
		price = item.price > 0 and UI.ShortMoney(item.price) or item.hasExtendedCost and Items.ExtraCost(item.index) or ""
	end
	tile.price:SetText(price)
	tile.price:SetThemeColor(item.affordable and "text" or "bad")
	tile.price:ClearAllPoints()
	tile.name:SetShown(list)
	tile.kind:SetShown(list)
	if list then
		tile.price:SetPoint("BOTTOMRIGHT", -8, 6)
		tile.name:SetText(item.name)
		local quality = item.quality and ITEM_QUALITY_COLORS[item.quality]
		if quality then
			tile.name:SetTextColor(quality.r, quality.g, quality.b)
		else
			tile.name:SetThemeColor("text")
		end
		tile.kind:SetText(KindLine(item))
		tile.kind:SetWidth(LINE_WIDTH - LINE_HEIGHT - 20 - tile.price:GetStringWidth())
	else
		tile.price:SetPoint("TOP", tile, "BOTTOM", 0, -4)
	end
	tile.focus:SetShown(zone == "grid" and slot == focus)
	tile:Show()
end

function Render()
	local shown = 0
	for _, slot in ipairs(slots) do
		if slot.page == page then
			shown = shown + 1
			slot.tile = shown
			RenderTile(Tile(shown), slot)
		else
			slot.tile = nil
		end
	end
	for i = shown + 1, #tiles do
		tiles[i]:Hide()
		tiles[i].slot = nil
	end

	local list = pages[page] and pages[page].headers or {}
	UI.DrawHeadings(area, headers, list)

	pageText:SetPages(page, simple and 1 or #pages, not simple and PageNote() or "")
	bar.note:SetPages(page, #pages, PageNote())
	RenderSide()
end

---------------------------------------------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------------------------------------------

-- Sizes the window for the open tab and the "Item details" setting.
function Arrange()
	if Measure() then -- the other tabs draw their pages again, at the new size
		for _, info in ipairs(TABS) do
			if info.page then
				info.page:Hide()
				info.page = nil
			end
		end
	end
	local panel = ns.db.details ~= "tooltip" and not simple
	areaHeight = simple and BODY - BAR or panel and BODY or BODY - 50
	top:SetHeight(simple and 40 or 50)
	title:SetFont(STANDARD_TEXT_FONT, simple and 19 or 24, "")
	upperRule:PlaceAt(simple and 74 or 90)
	lowerRule:PlaceAt(simple and 468 or 540)
	PlaceTabs()
	area:SetPoint("TOPLEFT", AREA_X, -AREA_Y - (simple and BAR or 0))
	area:SetWidth(AREA_WIDTH)
	bar:SetShown(simple and not custom)
	bar:SetPoint("TOPLEFT", MARGIN, -AREA_Y - 2)
	bar:SetPoint("TOPRIGHT", -MARGIN, -AREA_Y - 2)
	drawer:SetPoint("TOPLEFT", MARGIN, -AREA_Y - BAR)
	drawer:SetSize(SIDE_WIDTH + 12, BODY - BAR)
	if not simple or custom then
		drawer:Hide()
	end
	for _, slot in ipairs({ window.pickerSlot, window.previewSlot }) do -- over the category line too
		slot:SetPoint("TOPLEFT", area, 0, simple and BAR or 0)
	end
	window.optionsSlot:SetPoint("TOPLEFT", MARGIN, -AREA_Y)
	window.optionsSlot:SetSize(WIDTH - MARGIN * 2, BODY)
	local edge = simple and 8 or MARGIN
	window.hints:SetPoint("BOTTOMLEFT", edge, 4)
	window.hints:SetPoint("BOTTOMRIGHT", -edge, 4)
	window.hints:SetHeight(simple and 54 or 32)
	window.hints.lines = simple and 2 or 1
	window:SetSize(panel and WIDE or WIDTH, HEIGHT)
	area:SetHeight(areaHeight)
	area:SetShown(not custom)
	strip:SetShown(not custom and not panel and not simple)
	ns.Panel:Place(panel and (not custom or custom.usesPanel or false), WIDTH, AREA_Y, BODY)
	window.confirmSlot:ClearAllPoints()
	if custom then
		for _, row in ipairs(rows) do
			row:Hide()
		end
		PlacePage()
		window.confirmSlot:SetPoint("TOPLEFT", MARGIN, -AREA_Y)
		window.confirmSlot:SetSize(custom.usesPanel and WIDTH - MARGIN * 2 or window:GetWidth() - MARGIN * 2, BODY)
	else
		window.confirmSlot:SetAllPoints(area)
	end
end

function PlacePage()
	if not custom.page then
		custom.page = CreateFrame("Frame", nil, window)
		custom.page:SetPoint("TOPLEFT", MARGIN, -AREA_Y)
		PlacePage()
		custom:Build(custom.page)
		CoverChanged() -- for its focus outlines
	else
		custom.page:SetSize(custom.usesPanel and WIDTH - MARGIN * 2 or window:GetWidth() - MARGIN * 2, BODY)
	end
end

local READERS = { buy = Items.Buy, sell = function() return Items.Sell(true) end, buyback = Items.Buyback }

-- Item data can arrive while someone is already choosing. From the first press or hover on, and once all of it is there,
-- the vendor's goods stay in the order they are in.
local function KeepOrder(list)
	if held and (held.loaded or touched) and held.sort == ns.db.sort and held.count == #list then
		local same = true
		for _, item in ipairs(list) do
			local was = held[item.key]
			same = same and was ~= nil and was.itemID == item.itemID
		end
		if same then
			table.sort(list, function(a, b) return held[a.key].n < held[b.key].n end)
			for _, item in ipairs(list) do
				item.shelf, item.meal = held[item.key].shelf, held[item.key].meal
			end
			return list
		end
	end
	held = { sort = ns.db.sort, count = #list, loaded = true }
	for n, item in ipairs(list) do
		held[item.key] = { n = n, itemID = item.itemID, shelf = item.shelf, meal = item.meal }
		held.loaded = held.loaded and not Items.waiting[item.itemID or 0]
	end
	return list
end

-- Reads everything again and keeps the focus where it was: on the same item, or on the one that took its
-- place in the order when it is gone.
function window:Refresh()
	dirty = nil
	if not self:IsShown() and not self.opening then
		return -- a setting changed without a vendor
	end
	local oldKey, oldPlace = focus and touched and focus.item.key, focus and touched and focus.n or 1
	local oldSide = side[sideRow] and side[sideRow].key

	Arrange()
	for _, info in ipairs(TABS) do
		info.button.line:SetShown(info.key == tab)
		info.button.text:SetThemeColor(info.key == tab and "accent" or "dim")
		info.button.icon:SetVertexColor(Theme:Get(info.key == tab and "accent" or "dim"))
		if info.key == tab then
			empty:SetText(info.empty or "")
		end
	end
	FillTop()
	if custom then
		custom:Refresh()
		ns.Panel:SetItem(customItem)
		ns.Hints:Refresh()
		return
	end

	items = READERS[tab]()
	if tab == "buyback" then
		visible = items
	elseif tab == "buy" then
		visible = Layout.Filter(KeepOrder(Layout.Sort(items, ns.db.sort)), ns.db)
	else
		visible = Layout.Sort(Layout.Filter(items, ns.db), ns.db.sort)
	end
	if #visible < #items or tab == "buy" and GearChanged() then
		empty:SetText("Your filters hide everything here.")
	end
	if tab == "buyback" then -- one list in the order things were sold, so the last mistake comes first
		groups = #items > 0 and { { key = "sold", name = "Sold just now", icon = "Interface\\Icons\\INV_Misc_Bag_10", items = items } } or {}
	else
		groups = Layout.Group(visible)
	end
	sets = {}
	if tab ~= "buyback" then -- a filter hides pieces, but doesn't break up a set
		local seen = {}
		for _, item in ipairs(visible) do
			seen[item] = true
		end
		for _, set in ipairs(Layout.Sets(items, Items.SetName)) do
			local list = {}
			for _, item in ipairs(set.items) do
				if seen[item] then
					list[#list + 1] = item
				end
			end
			if list[1] then
				set.items = list
				sets[#sets + 1] = set
			end
		end
	end
	best = tab == "sell" and ns.Profiteer:Best(items) or nil
	only = OnlyKind()
	if category == "all" and only then
		category, wasAll = only, true
	elseif wasAll and not only then
		category = "all"
	end
	wasAll = wasAll and only ~= nil
	side = SideRows()
	local stillThere
	for i, info in ipairs(side) do
		stillThere = stillThere or info.key == category
		if info.key == oldSide then
			sideRow = i
		end
	end
	sideRow = math.min(sideRow, #side)
	if not stillThere and only then
		category, wasAll, stillThere = only, true, true
	end
	SelectCategory(stillThere and category or "all")
	if side[sideRow].key ~= oldSide and not side[sideRow].action then -- the row it was on is gone
		for i, info in ipairs(side) do
			if info.key == category then
				sideRow = i
			end
		end
	end

	focus = nil
	for _, slot in ipairs(slots) do
		if slot.item.key == oldKey then
			focus = slot
		end
	end
	focus = focus or slots[math.min(oldPlace, #slots)]
	page = focus and focus.page or 1
	if not focus then
		zone = "side"
	end

	FocusChanged()
end

local function CloseOverlays()
	ns.BulkBuy:Close()
	ns.Options:Close()
	ns.Preview:Close()
	ns.Confirm:Close()
end

function window:CloseOverlays()
	CloseOverlays()
end

local function OpenTab(key)
	if custom then
		custom.page:Hide()
		if custom.Close then
			custom:Close()
		end
	end
	tab, custom, customItem, customOwner = key, nil, nil, nil
	category, wasAll, zone, focus, sideRow = "all", nil, "grid", nil, 1
	drawer.pulled, touched, held = nil, nil, nil
	ns.db.kind = "all" -- each tab has its own types
	dirty = nil
	for _, info in ipairs(TABS) do
		if info.key == key and info.Build then
			custom = info
		end
	end
	if custom then
		Arrange()
		custom.page:Show()
	end
end

function window:SetTab(key)
	CloseOverlays()
	OpenTab(key)
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
	self:Refresh()
end

local function StepTab(step)
	for i, info in ipairs(TABS) do
		if info.key == tab then
			window:SetTab(TABS[(i - 1 + step) % #TABS + 1].key)
			return
		end
	end
end

-- The types among the items of the open tab, for the filter.
function window:Kinds()
	local list, seen = {}, {}
	for _, item in ipairs(custom and {} or Layout.Sort(items, "type")) do
		if item.kind ~= "" and not seen[item.kind] then
			seen[item.kind] = true
			list[#list + 1] = item.kind
		end
	end
	return list
end

local function StepCategory(step)
	for i = 1, side.categories do
		if side[i].key == category then
			sideRow = (i - 1 + step) % side.categories + 1
			break
		end
	end
	wasAll = nil -- the player's own choice now
	SelectCategory(side[sideRow].key)
	FocusSlot(slots[1])
end

---------------------------------------------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------------------------------------------

-- Moves in the category column show that category right away; A or right goes into its tiles.
local function FocusSide(i)
	zone, sideRow = "side", i
	if not side[i].action then
		wasAll = nil
		SelectCategory(side[i].key)
		focus, page = slots[1], 1
	end
	FocusChanged()
end

function window:ActivateSide(i)
	CloseOverlays()
	FocusSide(i)
	if side[i].action then
		side[i].action()
	elseif side[i].key == "best" and best.now > 0 then
		ns.Profiteer:AskSell()
	elseif slots[1] then
		FocusSlot(slots[1])
	end
end

-- Anything that costs more than plain money, or a lot of it, goes through the picker, which asks first.
function ns:AsksBeforeBuying(item)
	return item.hasExtendedCost or item.price >= ns.BulkBuy.config.confirmCopper
end

function ns:BuyOne(item)
	if self:AsksBeforeBuying(item) then
		ns.BulkBuy:Open(item)
	elseif not item.affordable then
		UIErrorsFrame:AddMessage(ERR_NOT_ENOUGH_MONEY, 1, 0.1, 0.1)
	else
		Items.BuyOne(item)
	end
end

local function AskRefund(item, warn)
	local back, enchants = Items.RefundText(item)
	local question = {
		title = "Return " .. item.name .. "?",
		text = "You get back " .. (back or "what you paid") .. (enchants and "\nIts enchants and other extras are lost." or "") .. (warn and "\n" .. warn or ""),
		{ "A", "Refund", function() Items.Refund(item) end },
	}
	if item.price > 0 then
		question[2] = { "X", "Sell for " .. UI.ShortMoney(item.price), function() Items.SellItem(item) end }
	end
	ns.Confirm:Ask(question)
end

-- Sells an item from the bags, after a question where one is needed. sell: how, if not with Items.SellItem right away.
-- Returns true if it was sold without asking.
function ns:Sell(item, sell)
	local warn
	local favorite = ns.Favorites:Is(item.itemID)
	if favorite then
		ns.Favorites:Explain(item)
		return false
	elseif favorite == nil then
		warn = "Controller Forever's favorites can't be read right now, so this could be one."
	end
	if Items.IsRefundable(item) then
		AskRefund(item, warn)
		return false
	elseif not warn and item.quality and item.quality >= Items.CONFIRM_QUALITY then
		warn = "This is a valuable item."
	end
	if not warn then
		return (sell or Items.SellItem)(item)
	end
	ns.Confirm:Ask({
		title = "Sell " .. item.name .. (item.count > 1 and " x" .. item.count or "") .. "?",
		text = warn .. "\nThe vendor pays " .. UI.Money(item.price),
		{ "A", "Sell", function() Items.SellItem(item) end },
	})
	return false
end

function ns:AskSellJunk()
	local total, count = Items.JunkTotal(items)
	if count > 0 then
		ns.Confirm:Ask({
			title = "Sell all junk?", text = ("%d items for %s"):format(count, UI.Money(total)),
			{ "A", "Sell junk", Items.SellJunk },
		})
	end
end

function ns:AskRepair()
	local cost, guild = Items.Repair()
	if not cost or cost == 0 then
		return
	end
	local function Pay(fromGuild)
		RepairAllItems(fromGuild)
		PlaySound(SOUNDKIT.ITEM_REPAIR)
	end
	local question = { title = "Repair everything?", text = "This costs " .. UI.Money(cost) }
	if GetMoney() >= cost then
		question[#question + 1] = { "A", "Repair", function() Pay(false) end }
	else
		question.text = question.text .. "\nYou do not have enough money."
	end
	if guild then
		question[#question + 1] = { "X", "Use guild bank", function() Pay(true) end }
	end
	ns.Confirm:Ask(question)
end

local function Activate(item)
	if category == "best" then
		ns.Profiteer:Toggle(item)
	elseif item.source == "sell" then
		ns:Sell(item)
	elseif item.source == "buyback" then
		Items.BuyBack(item)
	elseif not ns.BulkBuy:Open(item) and ns.BulkBuy:IsBuying() then
		ns:Print("Your last order is still finishing.")
	end
end

-- For the right stick, see Input.lua.
local JUMPS = { NEXT = true, PREV = true, NEXTPAGE = true, PREVPAGE = true }
Layout.JUMPS = JUMPS
function window:UsesStick()
	if custom then
		return custom.UsesStick ~= nil and custom:UsesStick()
	end
	return Layout.HasJumps(pages, slots)
end

function window:OnButton(key, isRepeat)
	touched = true
	local item = ns:GetFocusedItem()
	if key == "MENU" then
		if not isRepeat then
			ns.Options:Open()
		end
	elseif key == "VIEW" then
		if not isRepeat then
			ns.Bags:Switch()
		end
	elseif key == "RS" then
		if not isRepeat and CanCompare() then
			comparing = not Shown()
			self:PlaceTooltip() -- carries the new choice to the tooltip
			ShowTooltip()
			ns.Hints:Refresh()
		end
	elseif custom and key ~= "LT" and key ~= "RT" then
		if not custom:OnButton(key, isRepeat) and key == "B" and not isRepeat then
			self:Hide()
		end
	elseif JUMPS[key] then
		local target = focus and Layout.Jump(pages, slots, focus, key)
		if target then
			drawer.pulled = nil
			FocusSlot(target)
		end
	elseif simple and zone == "side" and not slots[1] and not drawer.pulled and (key == "A" or key == "LEFT" or key == "DOWN") then
		drawer.pulled = true -- nothing here, so the list of categories was still closed
		FocusChanged()
	elseif key == "B" and drawer:IsShown() and not isRepeat then
		if focus then
			FocusSlot(focus)
		else
			drawer.pulled = nil
			FocusChanged()
		end
	elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
		if zone == "side" then
			if key == "RIGHT" then
				if focus and not isRepeat then FocusSlot(focus) end
			elseif key ~= "LEFT" then
				local i = sideRow + (key == "UP" and -1 or 1)
				if side[i] then FocusSide(i) end
			end
		elseif focus then
			local target = Layout.Move(pages, slots, focus, key)
			if target == "side" then
				if not isRepeat then
					for i, info in ipairs(side) do
						if info.key == category then sideRow = i end
					end
					zone = "side"
					FocusChanged()
				end
			elseif target then
				FocusSlot(target)
			end
		end
	elseif isRepeat then
		return
	elseif key == "B" then
		self:Hide()
	elseif key == "LB" or key == "RB" then
		StepCategory(key == "LB" and -1 or 1)
	elseif key == "LT" or key == "RT" then
		StepTab(key == "LT" and -1 or 1)
	elseif key == "LS" then
		ns.Options:Open("filter")
	elseif key == "Y" then
		ns.Preview:Open(item)
	elseif key == "X" and category == "best" then
		ns.Profiteer:AskSell()
	elseif key == "X" and tab == "sell" then
		ns:AskSellJunk()
	elseif key == "X" and item and item.source == "buy" then
		ns:BuyOne(item)
	elseif key == "A" then
		if zone == "side" then
			self:ActivateSide(sideRow)
		elseif item then
			Activate(item)
		end
	end
end

local function AddCompareHint(list)
	if CanCompare() then
		list[#list + 1] = { "RS", Shown() and "Hide worn" or "Compare", short = Shown() and "Hide" or nil, shift = not Shown() }
	end
end

local function AddBagsHint(list)
	if ns.Bags:CanSwitch() then
		list[#list + 1] = { "VIEW", "Bags" }
	end
end

ns.Hints.default = function()
	local list = {}
	if ns.Bags:HasTurn() then
		return { { "VIEW", "Back to the vendor" } }
	end
	if custom then
		local closes = true
		for i, hint in ipairs(custom.Hints and custom:Hints() or {}) do
			list[i] = hint
			hint.click = hint[1] == "A" and ns:GetFocusedItem() and "LEFT" or nil
			closes = closes and hint[1] ~= "B"
		end
		AddCompareHint(list)
		AddBagsHint(list)
		list[#list + 1] = { "MENU", "Options" }
		if closes then
			list[#list + 1] = { "B", "Close" }
		end
		return list
	end
	local item = ns:GetFocusedItem()
	if zone == "side" then
		local row = side[sideRow]
		local sells = row and row.key == "best" and best.now > 0
		list[1] = { "A", sells and "Sell all" or row and row.action and (row.verb or "Open") or "Choose" }
	elseif item then
		if category == "best" then
			list[1] = { "A", item.best == "sell" and "Keep this" or "Sell this too", click = "LEFT" }
		elseif tab == "buy" then
			list[1] = { "A", "Buy...", click = "LEFT" }
			list[2] = { "X", item.count > 1 and "Buy " .. item.count or "Buy 1", click = "RIGHT" }
		else
			list[1] = { "A", item.refundable and "Refund..." or tab == "sell" and "Sell" or "Buy back", click = "LEFT" }
		end
	end
	if category == "best" then
		if best.now > 0 and zone == "grid" then
			list[#list + 1] = { "X", "Sell all" }
		end
	elseif tab == "sell" and select(2, Items.JunkTotal(items)) > 0 then
		list[#list + 1] = { "X", "Sell junk" }
	end
	if ns.Preview:Can(item) then
		list[#list + 1] = { "Y", "Preview" }
	end
	if not simple then -- there they stand beside the category
		list[#list + 1] = { "LB", "" }
		list[#list + 1] = { "RB", "Category" }
	end
	list[#list + 1] = { "LS", "View and sort", short = "Sort" }
	Layout.AddJumpHints(list, pages, slots)
	AddCompareHint(list)
	AddBagsHint(list)
	list[#list + 1] = { "MENU", "Options" }
	list[#list + 1] = { "B", drawer:IsShown() and "Back" or "Close" }
	return list
end

---------------------------------------------------------------------------------------------------------------
-- Life cycle
---------------------------------------------------------------------------------------------------------------

-- The chosen size, or the largest that still fits on this screen.
function window:FullScale()
	return math.min(ns.db.scale, UIParent:GetWidth() / self:GetWidth(), UIParent:GetHeight() / self:GetHeight())
end

function window:Place()
	local point = ns.db.point
	Arrange()
	self:SetScale(self:FullScale())
	self:ClearAllPoints()
	if point then
		self:SetPoint(point[1], UIParent, point[2], point[3], point[4])
	else
		self:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
	ns.Bags:MakeRoom()
	self:PlaceTooltip()
end

function window:PlaceTooltip()
	local spot, off, room = ns.Bags:TooltipSpot()
	VendorTooltipDock:Attach(self, {
		side = spot, compare = Comparing(), gap = 6 + ns.Skin:Reach(),
		insets = { left = spot == "LEFT" and off or 0, right = spot == "RIGHT" and off or 0 },
		limits = { left = spot == "LEFT" and room or nil, right = spot == "RIGHT" and room or nil },
	})
	VendorTooltipDock:Refresh()
	ns:Fire("LAYOUT_CHANGED")
end

ns.Input:Attach(window)

local EVENTS = {
	"MERCHANT_UPDATE", "MERCHANT_FILTER_ITEM_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYER_MONEY",
	"CURRENCY_DISPLAY_UPDATE", "GET_ITEM_INFO_RECEIVED", "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED",
	"TOOLTIP_DATA_UPDATE", "MODIFIER_STATE_CHANGED",
}

local redraw
window:SetScript("OnEvent", function(_, event, itemID)
	-- Other addons load item data all the time; only what our own tiles wait for matters here.
	if event == "MODIFIER_STATE_CHANGED" then
		if not Shown() and (itemID == "LSHIFT" or itemID == "RSHIFT") then
			window:PlaceTooltip()
			ShowTooltip()
		end
	elseif event == "TOOLTIP_DATA_UPDATE" then
		redraw = redraw or itemID == ns.Panel.waitingFor
	elseif event ~= "GET_ITEM_INFO_RECEIVED" or Items.waiting[itemID] then
		dirty = true
	end
end)
window:HookScript("OnUpdate", function(self, elapsed)
	ns.Bags:Watch(elapsed)
	if dirty then -- many events can arrive in one frame; read once
		redraw = nil
		self:Refresh()
	elseif redraw then -- text of the item in the panel has finished loading
		redraw = nil
		ns.Panel:Redraw()
	end
end)
window:HookScript("OnShow", function(self)
	for _, event in ipairs(EVENTS) do
		self:RegisterEvent(event)
	end
	ns.Input:Push(self)
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
	ns:Fire("WINDOW_SHOWN")
end)
window:HookScript("OnHide", function(self)
	self:UnregisterAllEvents()
	ns.Bags:Close()
	CloseOverlays()
	OpenTab("buy") -- so an open tab from another file is told that it closes
	ns.Input:Pop(self)
	VendorTooltipDock:Hide()
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
	if not ns.failed and not ns.switching then -- else the game's window takes over this same visit
		CloseMerchant() -- tells the server; harmless when the vendor closed first
	end
	ns:Fire("WINDOW_HIDDEN")
end)

bar:SetScript("OnClick", function()
	drawer.pulled = not drawer:IsShown() or nil
	if drawer.pulled then
		for i, info in ipairs(side) do
			if info.key == category then
				zone, sideRow = "side", i
			end
		end
		FocusChanged()
	else
		FocusSlot(focus or slots[1])
	end
end)

area:SetScript("OnMouseWheel", function(_, delta)
	local target = pages[page - delta] and pages[page - delta].lines[1]
	if target then
		FocusSlot(target[1])
	end
end)

ns:On("THEME_CHANGED", function()
	if window:IsShown() then
		window:Place() -- the frame may be wider now, and the tooltip docks beside it
		window:Refresh()
	end
end)

-- The bags have the controller now, or we have it back. Their tooltips and ours use the same frames.
ns:On("TURN_CHANGED", function()
	if window:IsShown() then
		if ns.Bags:HasTurn() then
			VendorTooltipDock:Hide()
		else
			ShowTooltip()
		end
		ns.Hints:Refresh()
	end
end)

function window:Open()
	ns.Options:Close() -- they may be open on their own
	self.opening = true
	ns.Bags:Forget()
	comparing = nil
	ns.Options:ClearFilters() -- last vendor's filters would only hide things here
	OpenTab("buy")
	self:Place()
	self:Refresh()
	self:Show()
	self.opening = nil
	ShowTooltip() -- the tooltip needs the tile to be visible, so once more now that it is
	ns.Bags:Open()
end
