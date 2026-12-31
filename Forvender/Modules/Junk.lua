-- The Junk tab: what counts as junk, selling it, and doing that by itself at every vendor.
-- Grey items are junk, unless you say otherwise. Anything else is junk only when you mark it.
local ADDON, ns = ...

local UI, Items, Kit = ns.UI, ns.Items, ns.TabKit

local Junk = { key = "junk", name = "Junk", order = 50, usesPanel = true }
ns.Junk = Junk

ns.defaults.junkMarks = {} -- [itemID] = true for "junk", false for "keep"
ns.defaults.junkSafe = true -- one sale never holds more than the vendor's buy back list
ns.defaults.junkAutoSell = false
ns.db.junkMarks = ns.db.junkMarks or {} -- the settings table used until the saved one has loaded

local SAFE_LIMIT = BUYBACK_ITEMS_PER_PAGE or 12
local PER_STEP, STEP = 4, 0.2 -- sales sent at once, and seconds between them
local SETTLE = 1 -- seconds for the last sales to arrive before they are counted

---------------------------------------------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------------------------------------------

function Junk:IsJunk(item)
	if ns.Favorites:Is(item.itemID) then
		return false
	end
	local mark = item.itemID and ns.db.junkMarks[item.itemID]
	if mark ~= nil then
		return mark
	end
	return item.quality == 0
end

-- The Sell tab files items with this too.
function Items.IsJunk(item)
	return Junk:IsJunk(item)
end

-- Marks an item as junk or not. A mark that says what the item's color already says is not kept.
function Junk:Mark(item, isJunk)
	if not item.itemID then
		return
	end
	if isJunk == (item.quality == 0) then
		ns.db.junkMarks[item.itemID] = nil
	else
		ns.db.junkMarks[item.itemID] = isJunk
	end
	ns.window:Refresh()
end

local function MarkCount()
	local n = 0
	for _ in pairs(ns.db.junkMarks) do
		n = n + 1
	end
	return n
end

-- Junk that can be sold now: the list, how many, and what all of it is worth. An item that can still be
-- refunded is left out, because selling it would throw the refund away. So are favorites.
function Junk:Ready()
	local list, total = {}, 0
	for _, item in ipairs(Items.Sell()) do
		if self:IsJunk(item) and not ns.Favorites:Keeps(item.itemID) and not item.locked and not Items.IsRefundable(item) then
			list[#list + 1] = item
			total = total + item.price
		end
	end
	return list, #list, total
end

---------------------------------------------------------------------------------------------------------------
-- Selling
---------------------------------------------------------------------------------------------------------------

local sale -- the sale going on

function Junk:IsSelling()
	return sale ~= nil
end

local function StillThere(item)
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	return info ~= nil and info.hyperlink == item.link and info.stackCount == item.count
end

local function FinishSale(run)
	if sale ~= run then
		return
	end
	sale = nil
	local count, total = 0, 0
	for _, item in ipairs(run.sent) do
		if not StillThere(item) then
			count, total = count + 1, total + item.price
		end
	end
	if count > 0 then
		ns:Print(("sold %d junk %s for %s."):format(count, count == 1 and "item" or "items", UI.Money(total)))
	end
	if count < #run.sent then
		ns:Print(("%d did not sell."):format(#run.sent - count))
	end
	if run.left > 0 then
		ns:Print(("%d more junk %s left. Safe mode sells %d at a time, so you can still buy them back."):format(
			run.left, run.left == 1 and "item is" or "items are", SAFE_LIMIT))
	end
	if ns.window:IsShown() then
		ns.window:Refresh()
	end
	if run.done then
		run.done()
	end
end

local function Step(run)
	if sale ~= run then
		return
	end
	for _ = 1, PER_STEP do
		local item = ns.window:IsShown() and run.queue[run.next]
		if not item then
			C_Timer.After(SETTLE, function() FinishSale(run) end)
			return
		end
		run.next = run.next + 1
		-- SellItem checks that the vendor is still there and the slot still holds this very item.
		if Items.SellItem(item) then
			run.sent[#run.sent + 1] = item
		end
	end
	C_Timer.After(STEP, function() Step(run) end)
end

-- Sells without asking. `done` runs when it is over.
function Junk:Sell(done)
	if sale then
		return false
	end
	local list = self:Ready()
	local queue = {}
	for i, item in ipairs(list) do
		if ns.db.junkSafe and i > SAFE_LIMIT then
			break
		end
		queue[i] = item
	end
	if #queue == 0 then
		return false
	end
	sale = { queue = queue, next = 1, sent = {}, left = #list - #queue, done = done }
	Step(sale)
	return true
end

function ns:AskSellJunk()
	if ns.Favorites:StopsBulk() then
		return
	end
	local list, count = Junk:Ready()
	if count == 0 or sale then
		return
	end
	local now = ns.db.junkSafe and math.min(count, SAFE_LIMIT) or count
	local worth, marked = 0, 0
	for i = 1, now do
		worth = worth + list[i].price
		marked = marked + (list[i].quality ~= 0 and 1 or 0)
	end
	local text = ("%d %s for %s"):format(now, now == 1 and "item" or "items", UI.Money(worth))
	if marked > 0 then
		text = text .. ("\n%d of them you marked yourself."):format(marked)
	end
	if now < count then
		text = text .. ("\nSafe mode: %d more stay for the next time."):format(count - now)
	end
	ns.Confirm:Ask({ title = "Sell junk?", text = text, { "A", "Sell junk", function() Junk:Sell() end } })
end

---------------------------------------------------------------------------------------------------------------
-- By itself, at every vendor. Off until you turn it on.
---------------------------------------------------------------------------------------------------------------

ns:On("WINDOW_SHOWN", function()
	-- Junk first, so its money can pay for the repair.
	if not (ns.Options:Value("junkAutoSell") and Junk:Sell(ns.Service.AutoRepair)) then
		ns.Service.AutoRepair()
	end
end)

-- The same settings, on the Options page.
local function Redraw()
	if ns.window:IsShown() then
		ns.window:Refresh()
	end
end
ns.Options:AddRow({ section = "auto", key = "junkAutoSell", name = "Sell junk at every vendor", values = { true, false },
	labels = { "On", "Off" }, handled = "sellJunk", off = false, onChange = Redraw })
ns.Options:AddRow({ section = "auto", key = "junkSafe", name = "Junk safe mode", values = { true, false },
	labels = { ("On, %d at a time"):format(SAFE_LIMIT), "Off" }, onChange = Redraw,
	help = "Never sells more at once than the vendor lets you buy back." })

---------------------------------------------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------------------------------------------

local SIDE, GAP = 204, 12
local grid, ui
local sideFocus -- the focused row in the left column, or nil while the focus is on the tiles

local function OnOff(value)
	return value and "On" or "Off"
end

-- { name, value, note, enabled, hint, run }
local function SideRows()
	local _, count = Junk:Ready()
	local marks = MarkCount()
	local auto, other = ns.Options:Value("junkAutoSell"), ns.Others:Handles("sellJunk")
	return {
		{
			name = sale and "Selling..." or "Sell junk", enabled = count > 0 and not sale, hint = "Sell junk",
			run = function() ns:AskSellJunk() end,
		},
		{
			name = "Safe mode", value = OnOff(ns.db.junkSafe), note = ("Sells %d at a time"):format(SAFE_LIMIT),
			enabled = true, hint = "Change", run = function() ns.db.junkSafe = not ns.db.junkSafe end,
		},
		{
			name = "Auto sell", value = OnOff(auto), note = other and other .. " does this" or "Junk goes at every vendor",
			enabled = true, hint = "Change", run = function() ns.Others:Set("junkAutoSell", not auto, "sellJunk", false) end,
		},
		{
			name = "Forget my marks", value = marks > 0 and marks or "", enabled = marks > 0, hint = "Forget",
			run = function()
				ns.Confirm:Ask({
					title = "Forget your marks?", text = "Only grey items will count as junk again.",
					{ "A", "Forget", function()
						ns.db.junkMarks = {}
						ns.window:Refresh()
					end },
				})
			end,
		},
	}
end
local ROW_HEIGHTS = { 40, 50, 50, 40 }
local side = {}

local function DrawSide()
	for i, row in ipairs(side) do
		ui.side[i]:Set(row.name, row.value, not ns.window:IsSimple() and row.note or nil, row.enabled, i == sideFocus)
	end
end

local function FocusSide(i)
	sideFocus = i
	grid:SetActive(i == nil)
	DrawSide()
	ns:SetFocusedItem(grid:Item(), grid:Owner())
	ns.Hints:Refresh()
end

local function RunSide(i)
	if side[i].enabled then
		side[i].run()
		ns.window:Refresh()
	end
end

local function Toggle(item)
	if sale then
		return
	elseif ns.Favorites:Is(item.itemID) then
		ns.Favorites:Explain(item)
		return
	end
	local isJunk = not Junk:IsJunk(item)
	if isJunk and item.quality and item.quality >= Items.CONFIRM_QUALITY then
		ns.Confirm:Ask({
			title = "Mark as junk?", text = item.name .. " is a valuable item.\nIt will be sold with your junk from now on.",
			{ "A", "Mark as junk", function() Junk:Mark(item, true) end },
		})
	else
		Junk:Mark(item, isJunk)
	end
end

function Junk:Build(page)
	ui = { side = {} }
	local simple = ns.window:IsSimple() -- the numbers in one line, then the tiles, and the column below them, two and two
	local half = (page:GetWidth() - 6) / 2
	local box = (simple and UI.Panel or UI.Card)(page, "panel", "border") -- too low for the larger border
	box:SetPoint("TOPLEFT", 0, 0)
	box:SetSize(simple and page:GetWidth() or SIDE, simple and 36 or 104)
	local heading = UI.Text(box, 13, "accent")
	heading:SetPoint("TOPLEFT", 12, -10)
	heading:SetText("READY TO SELL")
	ui.count = UI.Text(box, 30, "text")
	ui.count:SetPoint("TOPLEFT", 12, -30)
	ui.worth = UI.Text(box, 16, "text")
	ui.worth:SetPoint("BOTTOMLEFT", 12, 12)
	if simple then
		ui.count:SetFont(STANDARD_TEXT_FONT, 16, "")
		heading:ClearAllPoints()
		heading:SetPoint("LEFT", 14, 0)
		ui.count:ClearAllPoints()
		ui.count:SetPoint("LEFT", heading, "RIGHT", 16, 0)
		ui.worth:ClearAllPoints()
		ui.worth:SetPoint("RIGHT", -14, 0)
	end

	local y = 112
	for i, height in ipairs(ROW_HEIGHTS) do
		local button = Kit.Button(page, simple and half or SIDE, simple and 32 or height, function() FocusSide(i) end, function()
			FocusSide(i)
			RunSide(i)
		end)
		if simple then
			button:SetPoint("BOTTOMLEFT", (i - 1) % 2 * (half + 6), i < 3 and 38 or 0)
		else
			button:SetPoint("TOPLEFT", 0, -y)
		end
		ui.side[i] = button
		y = y + height + 6
	end

	local width, height = page:GetWidth() - SIDE - GAP, page:GetHeight()
	if simple then
		width, height = page:GetWidth(), page:GetHeight() - 44 - 74
	end
	local area = CreateFrame("Frame", nil, page)
	area:SetPoint("TOPLEFT", simple and 0 or SIDE + GAP, simple and -44 or 0)
	area:SetSize(width, height)
	grid = Kit.Grid(area, width, height, {
		focus = function(item)
			sideFocus = nil
			DrawSide()
			ns:SetFocusedItem(item, grid:Owner())
			ns.Hints:Refresh()
		end,
		activate = Toggle,
		draw = function(tile, item)
			tile.label:SetText(UI.ShortMoney(item.price))
			if item.locked then
				tile.icon:SetDesaturated(true)
			end
		end,
	})
end

function Junk:Refresh()
	local _, count, total = self:Ready()
	ui.count:SetText(count == 1 and "1 item" or count .. " items")
	ui.count:SetThemeColor(count > 0 and "text" or "dim")
	local known = ns.Favorites:CanRead()
	ui.worth:SetText(known and UI.Money(total) or "Favorites unreadable")
	ui.worth:SetThemeColor(known and "text" or "bad")

	local junk, kept, rest = {}, {}, {}
	for _, item in ipairs(Items.Sell()) do
		local group = self:IsJunk(item) and junk or item.quality == 0 and kept or rest
		group[#group + 1] = item
	end
	grid:SetGroups({
		{ name = "Junk", items = junk },
		{ name = "Grey, but kept", items = kept },
		{ name = "Not junk", items = rest },
	}, "You have nothing this vendor would buy.")
	side = SideRows()
	if #grid.slots == 0 and not sideFocus then
		sideFocus = 1
	end
	grid:SetActive(sideFocus == nil)
	DrawSide()
	ns:SetFocusedItem(grid:Item(), grid:Owner())
end

function Junk:Close()
	sideFocus, grid.focus = nil, nil -- the next visit starts at the first item
end

function Junk:UsesStick()
	return grid:UsesStick()
end

function Junk:OnButton(key, isRepeat)
	if ns.Layout.JUMPS[key] then
		if sideFocus then
			FocusSide(nil)
		end
		grid:Jump(key)
		return true
	end
	local simple = ns.window:IsSimple()
	if simple and sideFocus and (key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT") then
		if key == "LEFT" or key == "RIGHT" then
			local i = sideFocus + (key == "LEFT" and -1 or 1)
			if math.ceil(i / 2) == math.ceil(sideFocus / 2) then
				FocusSide(i)
			end
		elseif side[sideFocus + (key == "UP" and -2 or 2)] then
			FocusSide(sideFocus + (key == "UP" and -2 or 2))
		elseif key == "UP" and not isRepeat and grid.focus then
			FocusSide(nil)
		end
		return true
	elseif sideFocus then
		if key == "UP" or key == "DOWN" then
			local i = sideFocus + (key == "UP" and -1 or 1)
			if side[i] then
				FocusSide(i)
			end
			return true
		elseif key == "RIGHT" then
			if not isRepeat and grid.focus then
				FocusSide(nil)
			end
			return true
		elseif key == "LEFT" then
			return true
		end
	elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
		if key == "LEFT" and (not grid.focus or grid.focus.col == 1) then
			if not isRepeat then
				FocusSide(1)
			end
		elseif not grid:Move(key) and simple and key == "DOWN" and not isRepeat then
			FocusSide(1)
		end
		return true
	end
	if isRepeat then
		return true
	elseif key == "A" then
		if sideFocus then
			RunSide(sideFocus)
		elseif grid:Item() then
			Toggle(grid:Item())
		end
		return true
	elseif key == "X" then
		ns:AskSellJunk()
		return true
	elseif key == "Y" then
		ns.Preview:Open(not sideFocus and grid:Item() or nil)
		return true
	end
end

function Junk:Hints()
	local list = {}
	local item = grid and grid:Item()
	if sideFocus then
		if side[sideFocus] and side[sideFocus].enabled then
			list[1] = { "A", side[sideFocus].hint }
		end
	elseif item then
		list[1] = { "A", ns.Favorites:Is(item.itemID) and "Favorite" or self:IsJunk(item) and "Keep this" or "Mark as junk" }
	end
	if side[1] and side[1].enabled and sideFocus ~= 1 then
		list[#list + 1] = { "X", "Sell junk" }
	end
	if not sideFocus and ns.Preview:Can(item) then
		list[#list + 1] = { "Y", "Preview" }
	end
	if grid then
		grid:AddHint(list)
	end
	return list
end

ns:AddTab(Junk)
