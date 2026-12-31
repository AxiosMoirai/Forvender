-- The Vendor Log tab: a logbook of the vendors you have visited, by vendor or by item. AtlasLog.lua fills it.
local ADDON, ns = ...

local UI, Theme, Kit, Log = ns.UI, ns.Theme, ns.TabKit, ns.AtlasLog

local Atlas = { key = "atlas", name = "Vendor Log", order = 70, usesPanel = true }
ns.Atlas = Atlas -- the code and the saved data keep the name Atlas; players see "Vendor Log"

ns.defaults.atlasScope = "character" -- or "account"

---------------------------------------------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------------------------------------------

local function Count(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

-- Vendors in this scope, in this zone (nil for all), whose name or goods contain `text` (nil for all).
function Atlas:Vendors(zone, text)
	local list = {}
	local character = Log:Character()
	for id, vendor in pairs(Log:Data().vendors) do
		if ns.db.atlasScope == "account" or vendor.seenBy[character] then
			local place = vendor.places[#vendor.places] or {}
			local match = not text or vendor.name:lower():find(text, 1, true) ~= nil
			if not match then
				for _, item in pairs(vendor.items) do
					match = match or (item.name or ""):lower():find(text, 1, true) ~= nil
				end
			end
			if match and (not zone or place.zone == zone) then
				list[#list + 1] = { id = id, vendor = vendor, place = place }
			end
		end
	end
	table.sort(list, function(a, b)
		if a.vendor.last ~= b.vendor.last then
			return a.vendor.last > b.vendor.last
		end
		return tostring(a.id) < tostring(b.id)
	end)
	return list
end

-- Every zone with a vendor in this scope. The one you are in comes first.
function Atlas:Zones()
	local seen, list, here = {}, {}, GetRealZoneText()
	for _, entry in ipairs(self:Vendors()) do
		local zone = entry.place.zone
		if zone and not seen[zone] then
			seen[zone] = true
			list[#list + 1] = zone
		end
	end
	table.sort(list, function(a, b)
		if (a == here) ~= (b == here) then
			return a == here
		end
		return a < b
	end)
	return list
end

local function UnitPrice(item)
	return item.price / math.max(item.batch or 1, 1)
end

-- What the panel and the tiles need to know about a remembered item.
local function Describe(itemID, item)
	local classID, subclassID = select(6, C_Item.GetItemInfoInstant(itemID))
	local info = {
		source = "link", key = "atlas:" .. itemID, itemID = itemID, link = item.link, name = item.name, icon = item.icon,
		quality = item.quality or select(3, C_Item.GetItemInfo(itemID)), count = item.batch or 1, price = item.price, extra = item.extra,
		priceLabel = "Last seen price", category = ns.Layout.CategoryOf(classID, false, itemID, subclassID),
		classID = classID, subclassID = subclassID,
	}
	info.kind, info.level = ns.Items.Kind(info)
	ns.Items.Facts(info, classID, subclassID)
	return info
end

local function ByName(a, b)
	if a.name ~= b.name then
		return (a.name or "") < (b.name or "")
	end
	return a.itemID < b.itemID
end

-- What one vendor sold at the last visit.
function Atlas:Goods(vendor, text)
	local list = {}
	for itemID, item in pairs(vendor.items) do
		if not text or (item.name or ""):lower():find(text, 1, true) then
			list[#list + 1] = Describe(itemID, item)
		end
	end
	table.sort(list, ByName)
	return ns.Layout.Sort(list, "type")
end

-- Vendors that had an item, the cheapest first. Those who also want tokens come last.
function Atlas:Sellers(itemID, zone)
	local list = {}
	for _, entry in ipairs(self:Vendors(zone)) do
		entry.item = entry.vendor.items[itemID]
		if entry.item then
			list[#list + 1] = entry
		end
	end
	table.sort(list, function(a, b)
		local extraA, extraB = a.item.extra ~= nil, b.item.extra ~= nil
		if extraA ~= extraB then
			return extraB
		elseif UnitPrice(a.item) ~= UnitPrice(b.item) then
			return UnitPrice(a.item) < UnitPrice(b.item)
		end
		return tostring(a.id) < tostring(b.id)
	end)
	return list
end

-- Every remembered item once, at its best price.
function Atlas:Items(zone, text)
	local best = {}
	for _, entry in ipairs(self:Vendors(zone)) do
		for itemID, item in pairs(entry.vendor.items) do
			local old = best[itemID]
			if (not text or (item.name or ""):lower():find(text, 1, true))
				and (not old or (old.extra and not item.extra) or ((old.extra ~= nil) == (item.extra ~= nil) and UnitPrice(item) < UnitPrice(old))) then
				best[itemID] = item
			end
		end
	end
	local list = {}
	for itemID, item in pairs(best) do
		list[#list + 1] = Describe(itemID, item)
	end
	table.sort(list, ByName)
	return list
end

---------------------------------------------------------------------------------------------------------------
-- The map
---------------------------------------------------------------------------------------------------------------

local function CanMark(place)
	return place and place.map and place.x and place.y and C_Map.CanSetUserWaypointOnMap(place.map) and true or false
end

-- Sets the game's own map pin on the vendor. There is only one, so it takes the place of an earlier pin.
function Atlas:Mark(vendor, place)
	if not CanMark(place) then
		ns:Print("the game does not allow a map pin there.")
		return false
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.map, place.x, place.y))
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	ns:Print(("%s is marked on your map: %s, %.0f, %.0f."):format(vendor.name, place.zone or "", place.x * 100, place.y * 100))
	return true
end

---------------------------------------------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------------------------------------------

-- What is open, the last one on top:
--   { kind = "vendors" } or { kind = "items" }        where you start, X changes between them
--   { kind = "vendor", entry }                        one vendor's goods
--   { kind = "changes", entry }                       what changed there
--   { kind = "sellers", item }                        who sells an item
local stack = { { kind = "vendors" } }
local zone, search
local ui, cards, grid
local HEAD, BAR = 32, 40

local function Top()
	return stack[#stack]
end

local function UsesGrid()
	return Top().kind == "items" or Top().kind == "vendor"
end

local function PlaceText(place, precise)
	local text = place.zone or "Unknown place"
	if place.area and place.area ~= "" and place.area ~= place.zone then
		text = text .. ", " .. place.area
	end
	if precise and place.x and place.y then
		text = ("%s (%.0f, %.0f)"):format(text, place.x * 100, place.y * 100)
	end
	return text
end

local function PriceText(item)
	local text = strtrim((item.price > 0 and UI.Money(item.price) or "") .. " " .. (item.extra or ""))
	return (item.batch or 1) > 1 and text .. " for " .. item.batch or text
end

local CHANGE_WORDS = { new = "New", price = "Price", gone = "Gone" }

local function DrawFace(texture, id, vendor)
	if not Kit.Portrait(texture, id, vendor.display, id == Log:Current()) then
		Kit.Icon(texture, "Interface\\Icons\\INV_Misc_Bag_10")
		Log:FindLooks(id, vendor)
	end
end

local function DrawCard(card, entry)
	if entry.change then
		local change = entry.change
		local item = entry.vendor.items[change.itemID] or change
		Kit.Icon(card.icon, item.icon)
		card.title:SetText(change.name or "...")
		if change.kind == "price" then
			card.value:SetText(UI.ShortMoney(change.old) .. " to " .. UI.ShortMoney(change.new))
			card.value:SetThemeColor(change.new > change.old and "bad" or "good")
		else
			card.value:SetText(UI.ShortMoney(change.new or change.old or 0))
		end
		card.word:SetText(CHANGE_WORDS[change.kind])
		card.note:SetText("Noticed " .. date("%b %d, %H:%M", change.time))
		return
	end
	local vendor = entry.vendor
	DrawFace(card.icon, entry.id, vendor)
	card.title:SetText(vendor.name)
	card.note:SetText(PlaceText(entry.place, entry.item ~= nil))
	if entry.item then
		card.value:SetText(PriceText(entry.item))
	else
		local count = Count(vendor.items)
		card.value:SetText(count == 1 and "1 item" or count .. " items")
	end
	card.word:SetText(entry.id == Log:Current() and "Here now" or date("%b %d", vendor.last))
end

local function FeedPanel()
	if UsesGrid() then
		ns:SetFocusedItem(grid:Item(), grid:Owner())
		return
	end
	local entry = cards:Item()
	local item = entry and entry.item and Describe(Top().item.itemID, entry.item)
	if entry and entry.change and entry.vendor.items[entry.change.itemID] then
		item = Describe(entry.change.itemID, entry.vendor.items[entry.change.itemID])
	end
	ns:SetFocusedItem(item or nil, cards:Owner())
end

local function Show()
	local view = Top()
	local root = #stack == 1
	ui.gridArea:SetShown(UsesGrid())
	ui.cardArea:SetShown(not UsesGrid())
	local owner = view.entry and view.entry.vendor
	local simple = ns.window:IsSimple() -- no room for the face: the name on top, and the buttons on the second line
	ui.face:SetShown(owner ~= nil and not simple)
	if owner then
		DrawFace(ui.face, view.entry.id, owner)
	end
	if simple then
		ui.title:SetPoint("TOPLEFT", 4, 0)
		ui.sub:SetPoint("TOPLEFT", 4, -21)
		ui.sub:SetWidth(390)
	else
		ui.title:SetPoint("TOPLEFT", owner and 68 or 4, owner and -10 or -4)
		ui.sub:SetPoint("TOPLEFT", owner and 68 or 4, owner and -37 or -HEAD - 14)
		ui.sub:SetWidth(owner and 640 or 300)
	end
	ui.title:SetShown(not root)
	ui.sub:SetShown(not root)
	ui.search:SetShown(root)
	for i, button in ipairs(ui.modes) do
		button:SetShown(root)
		local on = (i == 1) == (view.kind == "vendors")
		button.text:SetThemeColor(on and "accent" or "dim")
		button.line:SetShown(on)
	end
	ui.scope:Set(ns.db.atlasScope == "account" and "Whole account" or "This character", "", "", true, false)
	ui.zone:Set(zone or "All zones", "", "", true, false)
	ui.pin:SetShown(view.kind == "vendor")
	ui.changes:SetShown(view.kind == "vendor")
	local filtered = root or view.kind == "sellers"
	ui.scope:SetShown(filtered)
	ui.zone:SetShown(filtered)
	ui.left:SetShown(filtered)
	ui.right:SetShown(filtered)

	if view.kind == "vendors" then
		local list = Atlas:Vendors(zone, search)
		cards:SetList(list, (search or zone) and "No vendor fits." or "No vendors yet. Every vendor you visit is added here.")
	elseif view.kind == "sellers" then
		ui.title:SetText(view.item.name)
		local list = Atlas:Sellers(view.item.itemID, zone)
		ui.sub:SetText(#list == 1 and "1 vendor had this" or #list .. " vendors had this, the cheapest first")
		cards:SetList(list, "No vendor in this selection had it.")
	elseif view.kind == "changes" then
		local list = {}
		for i = #view.entry.vendor.changes, 1, -1 do
			list[#list + 1] = { change = view.entry.vendor.changes[i], vendor = view.entry.vendor }
		end
		ui.title:SetText(view.entry.vendor.name)
		ui.sub:SetText("What changed between your visits")
		cards:SetList(list, "Nothing changed between your visits.")
	elseif view.kind == "vendor" then
		local vendor, place = view.entry.vendor, view.entry.place
		local visits = 0
		for _, n in pairs(vendor.seenBy) do
			visits = visits + n
		end
		ui.title:SetText(vendor.name)
		ui.sub:SetText(("%s   %s   Last seen %s"):format(PlaceText(place, true), visits == 1 and "1 visit" or visits .. " visits", date("%b %d", vendor.last)))
		ui.pin:Set("Mark on map", "", "", CanMark(place), false)
		ui.changes:Set("Changes", #vendor.changes, "", #vendor.changes > 0, false)
		grid:SetGroups(ns.Layout.Group(Atlas:Goods(vendor)), "Nothing was on sale.")
	else
		grid:SetGroups(ns.Layout.Group(Atlas:Items(zone, search)), (search or zone) and "No item fits." or "No items yet. What vendors sell is added when you visit them.")
	end
	grid:SetActive(true)
	FeedPanel()
	ns.Hints:Refresh()
end

-- Where the focus was is kept in the view, so going back returns to the same place.
local function Remember()
	Top().card, Top().slot = cards.focus, grid.focus
end

local function Open(view)
	Remember()
	stack[#stack + 1] = view
	cards.focus, grid.focus = 1, nil
	Show()
end

local function Back()
	stack[#stack] = nil
	cards.focus, grid.focus = Top().card or 1, Top().slot
	Show()
end

local function StartOver(kind)
	stack = { { kind = kind } }
	cards.focus, grid.focus = 1, nil
	Show()
end

local function StepZone(step)
	local zones = Atlas:Zones()
	local at = 0 -- "All zones"
	for i, name in ipairs(zones) do
		if name == zone then
			at = i
		end
	end
	zone = zones[(at + step) % (#zones + 1)]
	cards.focus, grid.focus = 1, nil
	Show()
end

local function ToggleScope()
	ns.db.atlasScope = ns.db.atlasScope == "account" and "character" or "account"
	zone = nil
	cards.focus, grid.focus = 1, nil
	Show()
end

ns:On("ATLAS_LOOKS", function()
	if Atlas.page and Atlas.page:IsVisible() then
		Show()
	end
end)

local function Activate()
	local view = Top()
	if UsesGrid() then
		local item = grid:Item()
		if item then
			Open({ kind = "sellers", item = item })
		end
	elseif view.kind ~= "changes" and cards:Item() then
		Open({ kind = "vendor", entry = cards:Item() })
	end
end

local function MarkFocused()
	local view = Top()
	local entry = view.entry or (not UsesGrid() and cards:Item())
	if entry and entry.vendor then
		Atlas:Mark(entry.vendor, entry.place)
	end
end

local function ShowChanges()
	if #Top().entry.vendor.changes > 0 then
		Open({ kind = "changes", entry = Top().entry })
	end
end

function Atlas:Build(page)
	ui = { modes = {} }
	local width, height, simple = page:GetWidth(), page:GetHeight(), ns.window:IsSimple()
	local nothing = function() end

	-- First line: vendors or items and the search box, or the name of what is open.
	for i, name in ipairs({ "Vendors", "Items" }) do
		local button = CreateFrame("Button", nil, page)
		button:SetSize(88, HEAD)
		button:SetPoint("TOPLEFT", (i - 1) * 92, 0)
		button.text = UI.Text(button, 17, "dim")
		button.text:SetPoint("CENTER")
		button.text:SetText(name)
		button.line = button:CreateTexture(nil, "ARTWORK")
		button.line:SetPoint("BOTTOMLEFT", 8, 0)
		button.line:SetPoint("BOTTOMRIGHT", -8, 0)
		button.line:SetHeight(2)
		Theme:Paint(button.line, function(region) region:SetColorTexture(Theme:Get("accent")) end)
		button:SetScript("OnClick", function() StartOver(i == 1 and "vendors" or "items") end)
		ui.modes[i] = button
	end
	local holder = CreateFrame("Frame", nil, page) -- a frame of its own keeps the face above the theme's background
	holder:SetSize(56, 56)
	holder:SetPoint("TOPLEFT", 2, -4)
	ui.face = holder:CreateTexture(nil, "ARTWORK")
	ui.face:SetAllPoints()
	ui.title = UI.Text(page, 20, "accent")
	ui.title:SetWidth(simple and width - 8 or width - 330)
	ui.title:SetJustifyH("LEFT")
	ui.title:SetWordWrap(false)
	ui.sub = UI.Text(page, 13, "dim")
	ui.sub:SetJustifyH("LEFT")
	ui.sub:SetWordWrap(false)

	-- Typing needs a keyboard, so everything here can also be reached without it.
	ui.search = UI.Panel(page, "panel", "border")
	ui.search:SetPoint("TOPLEFT", 200, -1)
	ui.search:SetSize(width - 200, HEAD - 2)
	local box = CreateFrame("EditBox", nil, ui.search)
	box:SetPoint("TOPLEFT", 10, 0)
	box:SetPoint("BOTTOMRIGHT", -10, 0)
	box:SetAutoFocus(false)
	box:SetMaxLetters(40)
	box:SetFont(STANDARD_TEXT_FONT, 15, "")
	local hint = UI.Text(ui.search, 14, "dim")
	hint:SetPoint("LEFT", 10, 0)
	hint:SetText("Find an item or a vendor")
	box:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText()):lower()
		hint:SetShown(self:GetText() == "")
		text = text ~= "" and text or nil
		if text ~= search then
			search = text
			cards.focus, grid.focus = 1, nil
			Show()
		end
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	ui.box = box

	-- Second line: whose visits, and which zone.
	local y = -HEAD - 6
	ui.scope = Kit.Button(page, 150, 28, nothing, ToggleScope)
	ui.zone = Kit.Button(page, 180, 28, nothing, function() StepZone(1) end)
	ui.zone:SetPoint("TOPRIGHT", -28, y)
	ui.left = UI.Glyph(page, 22, "LB")
	ui.left:SetPoint("RIGHT", ui.zone, "LEFT", -5, 0)
	ui.right = UI.Glyph(page, 22, "RB")
	ui.right:SetPoint("LEFT", ui.zone, "RIGHT", 5, 0)
	ui.scope:SetPoint("TOPRIGHT", -28 - 180 - 40, y)
	ui.pin = Kit.Button(page, simple and 197 or 120, 28, nothing, MarkFocused)
	ui.pin:SetPoint("TOPRIGHT", 0, simple and y - 2 or -2)
	ui.changes = Kit.Button(page, simple and 197 or 120, 28, nothing, ShowChanges)
	ui.changes:SetPoint("TOPRIGHT", simple and -205 or -128, simple and y - 2 or -2)

	local top = HEAD + BAR + (simple and 16 or 2)
	local function Area()
		local area = CreateFrame("Frame", nil, page)
		area:SetPoint("TOPLEFT", 0, -top)
		area:SetSize(width, height - top)
		return area
	end
	ui.cardArea, ui.gridArea = Area(), Area()
	local function Moved()
		FeedPanel()
		ns.Hints:Refresh()
	end
	cards = Kit.Cards(ui.cardArea, simple and 1 or 2, 5, { draw = DrawCard, focus = Moved, activate = Activate })
	cards.pageText:SetPoint("BOTTOMLEFT", ui.cardArea, "TOPLEFT", 4, simple and 2 or 12)
	grid = Kit.Grid(ui.gridArea, width, height - top, {
		focus = Moved, activate = Activate,
		draw = function(tile, item)
			tile.label:SetText(item.price > 0 and UI.ShortMoney(item.price) or item.extra or "")
		end,
	})
end

function Atlas:Refresh()
	Show()
end

function Atlas:Close()
	ui.box:ClearFocus()
	stack = { { kind = "vendors" } }
	cards.focus, grid.focus = 1, nil
end

function Atlas:UsesStick()
	return (UsesGrid() and grid or cards):UsesStick()
end

function Atlas:OnButton(key, isRepeat)
	if ns.Layout.JUMPS[key] then
		(UsesGrid() and grid or cards):Jump(key)
		return true
	end
	if key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
		if UsesGrid() then
			grid:Move(key)
		else
			cards:Move(key)
		end
		return true
	elseif isRepeat then
		return true
	elseif key == "B" then
		if #stack > 1 then
			Back()
			return true
		end
		return false -- closes the window
	elseif key == "A" then
		Activate()
		return true
	end
	local kind = Top().kind
	if key == "LB" or key == "RB" then
		if #stack == 1 or kind == "sellers" then
			StepZone(key == "LB" and -1 or 1)
		end
	elseif key == "X" then
		if #stack == 1 then
			StartOver(kind == "vendors" and "items" or "vendors")
		elseif kind ~= "changes" then
			MarkFocused()
		end
	elseif key == "Y" then
		if #stack == 1 or kind == "sellers" then
			ToggleScope()
		elseif kind == "vendor" then
			ShowChanges()
		end
	end
	return true
end

function Atlas:Hints()
	local kind, list = Top().kind, {}
	local root = #stack == 1
	if UsesGrid() then
		if grid:Item() then
			list[1] = { "A", "Who sells it" }
		end
	elseif kind ~= "changes" and cards:Item() then
		list[1] = { "A", "Open" }
	end
	if root then
		list[#list + 1] = { "X", kind == "vendors" and "By item" or "By vendor" }
	elseif kind == "vendor" and CanMark(Top().entry.place) or kind == "sellers" and cards:Item() and CanMark(cards:Item().place) then
		list[#list + 1] = { "X", "Mark on map" }
	end
	if root or kind == "sellers" then
		list[#list + 1] = { "Y", ns.db.atlasScope == "account" and "This character" or "Whole account" }
		list[#list + 1] = { "LB", "" }
		list[#list + 1] = { "RB", "Zone" }
	elseif kind == "vendor" and #Top().entry.vendor.changes > 0 then
		list[#list + 1] = { "Y", "Changes" }
	end
	if UsesGrid() then
		grid:AddHint(list)
	end
	if not root then
		list[#list + 1] = { "B", "Back" }
	end
	return list
end

ns:AddTab(Atlas)
