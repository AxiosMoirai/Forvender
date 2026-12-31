-- Two screens drawn over the window: options, and yes/no questions.
local ADDON, ns = ...

local UI, Theme = ns.UI, ns.Theme

---------------------------------------------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------------------------------------------

local Options = {}
ns.Options = Options

local SECTIONS = {
	{ key = "look", name = "Look" },
	{ key = "filter", name = "View and sort" },
	{ key = "items", name = "Items" },
	{ key = "controls", name = "Controller" },
	{ key = "auto", name = "Automation" },
	{ key = "profile", name = "Profile" },
}

local ON_OFF = { "On", "Off" }

local function FillKinds(row)
	row.values, row.labels = { "all" }, { "Everything" }
	for _, kind in ipairs(ns.window:Kinds()) do
		table.insert(row.values, kind)
		table.insert(row.labels, kind)
	end
end

local function FillGear(row)
	row.values, row.labels = { LE_LOOT_FILTER_CLASS }, { (UnitClass("player")) }
	for i = 1, GetNumSpecializations and GetNumSpecializations() or 0 do
		local _, name = C_SpecializationInfo.GetSpecializationInfo(i, false, false, nil, UnitSex("player"))
		if name then
			table.insert(row.values, LE_LOOT_FILTER_SPEC1 + i - 1)
			table.insert(row.labels, name)
		end
	end
	for _, more in ipairs({ { LE_LOOT_FILTER_BOE, ITEM_BIND_ON_EQUIP }, { LE_LOOT_FILTER_ALL, "Every class" } }) do
		table.insert(row.values, more[1])
		table.insert(row.labels, more[2])
	end
end

local source -- where "Copy settings from" would copy from

local function FillSources(row)
	row.values, row.labels = ns.Profile:Sources()
	for _, key in ipairs(row.values) do
		if key == source then
			return
		end
	end
	source = row.values[1]
end

-- atVendor: only for the vendor you are talking to, so not on show when the options are open on their own.
local ROWS = {
	{ section = "look", key = "layout", name = "Layout", changesRows = true, values = { "full", "simple" }, labels = { "Full", "Simple" },
		help = "Simple is a small window: item details in a tooltip beside it, and the categories in a list that opens with left." },
	{ section = "look", key = "follow", name = "Look and buttons", changesRows = true, values = { true, false }, labels = { "Shared by all addons", "Its own" },
		when = function() return AxiosMoiraiShared:Several() end,
		help = "Shared: a theme, border or button setting you change here changes in all our addons." },
	ns.Skin.optionRow,
	ns.Skin.classRow,
	ns.Skin.colorRow,
	ns.Skin.artRow,
	ns.Borders.optionRow,
	{ section = "look", key = "scale", name = "Window size", values = { 0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.4, 1.5 },
		labels = { "80%", "90%", "100%", "110%", "120%", "130%", "140%", "150%" } },
	{ section = "look", key = "tilePrices", name = "Prices in the grid", values = { true, false }, labels = ON_OFF },
	{ section = "look", key = "minimap", name = "Button at the minimap", values = { true, false }, labels = ON_OFF,
		help = "Opens these options. So do /forvender and the game's own list of addons at the minimap.",
		onChange = function() ns:PlaceMinimapButton() end },

	{ section = "filter", key = "view", name = "Show items as", values = { "grid", "list" }, labels = { "Grid", "List with names" } },
	{ section = "filter", key = "sort", name = "Sort by", values = { "type", "name", "level", "price", "quality", "vendor" },
		labels = { "Type", "Name", "Item level", "Price", "Rarity", "Vendor's own order" },
		help = "Type puts one-handed weapons first, then two-handed, then ranged. Armor goes by where you wear it. Food, drinks, reagents, trade goods and the rest go by what they are for, the best you can use first." },
	{ section = "filter", atVendor = true, key = "kind", name = "Only this type", fill = FillKinds },
	-- The game does this one and remembers it until the next vendor, hence get and set.
	{ section = "filter", atVendor = true, name = "Show gear for", fill = FillGear, help = "For the Buy tab. Every class also lists what the vendor hides from you.",
		when = function() return not C_GameRules.IsGameRuleActive(Enum.GameRule.MerchantFilterDisabled) end,
		get = function() return GetMerchantFilter() end, set = function(filter) SetMerchantFilter(filter) end },
	{ section = "filter", atVendor = true, key = "rarity", name = "Rarity", values = { 0, 2, 3, 4 },
		labels = { "Any", "Uncommon and better", "Rare and better", "Epic and better" } },
	{ section = "filter", atVendor = true, key = "usable", name = "Only what I can use", values = { true, false }, labels = ON_OFF, help = "For the Buy tab." },
	{ section = "filter", atVendor = true, key = "affordable", name = "Only what I can afford", values = { true, false }, labels = ON_OFF, help = "For the Buy tab." },

	{ section = "items", key = "details", name = "Item details", values = { "panel", "tooltip", "both" },
		labels = { "Panel in the window", "Tooltip beside it", "Both" },
		when = function() return ns.db.layout ~= "simple" end },
	{ section = "items", key = "compare", name = "Compare automatically", values = { true, false }, labels = ON_OFF,
		help = "Shows what you wear beside the window when you look at a weapon or armor. Pressing the right stick shows or hides it either way, until you leave the vendor.",
		onChange = function() ns.window:ForgetCompare() end },
	{ section = "items", key = "allClasses", name = "Show items for other classes", values = { true, false }, labels = ON_OFF,
		help = "What each vendor starts with. \"Show gear for\" in View and sort changes it for one visit." },

	{ section = "controls", key = "bumpers", name = "Bumpers change", values = { "tabs", "categories" }, labels = { "Tabs", "Categories" },
		help = "The triggers do the other one." },
	{ section = "controls", key = "buttons", name = "Button icons", values = { "auto", "xbox", "playstation", "generic" },
		labels = { "Automatic", "Xbox", "PlayStation", "Generic" },
		help = "Automatic follows your controller, and uses Controller Forever's pictures while the theme mirrors it. Generic shows where a button is, without a brand's symbols." },

	{ section = "auto", key = "openBags", name = "Open bags with the vendor", values = { true, false }, labels = ON_OFF,
		handled = "bags", off = false,
		onChange = function() ns.Bags:Switched() end },

	{ section = "profile", name = "This character uses", values = { false, true }, labels = { "Shared settings", "Its own settings" }, changesRows = true,
		get = function() return ns.Profile:IsOwn() end, set = function(own) ns.Profile:SetOwn(own) end,
		help = "Its own settings start as they are now, and changes then stay on this character. The Vendor Log and what you marked on the Junk tab are the same for all characters." },
	-- Left and right only choose. A copies, after a second press.
	{ section = "profile", name = "Copy settings from", fill = FillSources, verb = "Copy",
		when = function() return ns.Profile:Sources()[1] ~= nil end,
		get = function() return source end, set = function(key) source = key end,
		press = function() ns.Profile:Copy(source) end,
		ask = "Press again to copy. It replaces the settings this character has now.", done = "Copied. This character has its own settings now.",
		help = "Lists every character that has its own settings. Copying gives this character its own too." },
}

local armed, copied -- "Copy" was pressed once, or twice, on the selected row
local open, section, selected = false, 1, 1 -- selected is a place in `rows`
local slot -- the frame they are open in: a part of the vendor window, or a window of their own
local alone -- that window
local rows = {} -- the open section's rows
local root, lines, buttons, pageText, help
local LINE, TOP, SIDE, FOOT = 44, 54, 176, 66 -- row height, first row, width of the sections, room for the help text
local title, before, after -- heading; before and after: the buttons beside it in the small layout, instead of the column
local small

-- Another file can add its own setting: { section, key, name, values, labels, help, onChange }. Set
-- ns.defaults[key] too. handled and off are for automation: see Options:Value.
function Options:AddRow(row)
	ROWS[#ROWS + 1] = row
end

local function Find(key)
	for _, row in ipairs(ROWS) do
		if row.key == key then
			return row
		end
	end
end

-- The addon that already does what this row is about, or nil.
local function Handler(row)
	if row.handled and ns.Others then
		local ok, name = pcall(ns.Others.Handles, ns.Others, row.handled)
		return ok and name or nil
	end
end

-- What a setting comes down to: its "off" value while another addon does the same job, unless the player
-- turned ours on anyway.
function Options:Value(key)
	local row = Find(key)
	if row and row.handled and not (ns.db.anyway and ns.db.anyway[key]) and Handler(row) then
		return row.off
	end
	return ns.db[key]
end

local function Current(row)
	if row.get then
		return row.get()
	end
	return Options:Value(row.key)
end

local function PageOf(i)
	local fit = math.max(1, math.floor((slot:GetHeight() - TOP - FOOT) / LINE))
	return fit, math.floor((i - 1) / fit) * fit
end

-- at: the row to start on, or nil for the first one.
local function OpenSection(i, at)
	section, rows = i, {}
	for _, row in ipairs(ROWS) do
		if (row.section or "look") == SECTIONS[i].key and not (row.atVendor and slot ~= ns.window.optionsSlot)
			and (not row.when or row.when()) then
			if row.fill then
				row:fill()
			end
			rows[#rows + 1] = row
		end
	end
	selected = math.min(at or 1, #rows)
	if not at then
		armed, copied = nil, nil
	end
end

-- For the shared page of all our addons: the sections, and what is in one of them.
function Options:Sections()
	return SECTIONS
end

function Options:Rows(key)
	local list = {}
	for _, row in ipairs(ROWS) do
		if (row.section or "look") == key and not row.atVendor and (not row.when or row.when()) then
			if row.fill then
				row:fill()
			end
			list[#list + 1] = row
		end
	end
	return list
end

local Draw, Change, Press, SetHints

local function Select(i)
	selected, armed, copied = i, nil, nil
end

local function PlaceLine(line)
	line:SetPoint("TOPLEFT", SIDE + 14, -TOP - (line.n - 1) * LINE)
	line:SetPoint("TOPRIGHT", small and -14 or -16, -TOP - (line.n - 1) * LINE)
	line:SetHeight(LINE - 6)
end

local function Line(n)
	local line = UI.Panel(root, "panel", "border", "Button")
	line.n = n
	PlaceLine(line)
	line.name = UI.Text(line, 17, "text")
	line.name:SetPoint("LEFT", 14, 0)
	line.value = UI.Text(line, 16, "text")
	line.value:SetPoint("RIGHT", -14, 0)
	line.focus = CreateFrame("Frame", nil, line)
	line.focus:SetAllPoints()
	UI.Outline(line.focus, 2, "focus", "OVERLAY")
	line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	line:SetScript("OnEnter", function()
		if not ns.Input:MouseIsResting() then
			if selected ~= line.row then
				Select(line.row)
			end
			Draw()
		end
	end)
	line:SetScript("OnClick", function(_, button)
		if selected ~= line.row then
			Select(line.row)
		end
		if button == "RightButton" then
			Change(selected, -1)
		else
			Press()
		end
	end)
	lines[n] = line
	return line
end

-- In the vendor window's small layout the sections are one line above the rows. Without a vendor there is always room.
local function Arrange()
	small = slot:GetWidth() < 500
	if small then
		LINE, TOP, SIDE, FOOT = 40, 48, 0, 92
	else
		LINE, TOP, SIDE, FOOT = 44, 54, 176, 66
	end
	for _, line in ipairs(lines) do
		PlaceLine(line)
	end
	for _, button in ipairs(buttons) do
		button:SetShown(not small)
	end
	before:SetShown(small)
	after:SetShown(small)
	title:SetPoint("TOPLEFT", small and 46 or 16, small and -15 or -16)
	help:SetPoint("BOTTOMLEFT", SIDE + 18, 14)
	help:SetWidth(slot:GetWidth() - SIDE - (small and 36 or 40))
end

-- What a row says about its setting.
function Options:Show(row)
	local current = Current(row)
	for v, value in ipairs(row.values) do
		if value == current then
			return row.labels[v]
		end
	end
	return tostring(current)
end

-- The text below the rows, and whether it is worth a brighter colour. armed, done: its button was pressed once, or twice.
function Options:Help(row, armed, done)
	local other = Handler(row)
	if other then
		return other .. (self:Value(row.key) == row.off and " already does this, so it is off here. You can still turn it on."
			or " does this too, so it may happen twice."), true
	end
	return armed and row.ask or done and row.done or row.help, armed
end

function Draw()
	if small ~= (slot:GetWidth() < 500) then
		Arrange()
	end
	title:SetText(small and SECTIONS[section].name or "Options")
	for i, button in ipairs(buttons) do
		button.glow:SetShown(i == section)
		button.name:SetThemeColor(i == section and "accent" or "text")
	end
	local fit, before = PageOf(selected)
	pageText:SetPages(before / fit + 1, math.ceil(#rows / fit))
	for n = 1, math.max(fit, #lines) do
		local i = before + n
		local row = n <= fit and rows[i]
		local line = lines[n] or row and Line(n)
		if line then
			line:SetShown(row and true or false)
		end
		if row then
			line.row = i
			line.name:SetText(row.name)
			line.name:SetThemeColor(i == selected and "accent" or "text")
			line.focus:SetShown(i == selected)
			line.value:SetText("<  " .. Options:Show(row) .. "  >")
		end
	end
	local text, important
	if rows[selected] then
		text, important = Options:Help(rows[selected], armed, copied)
	end
	help:SetText(text or "")
	help:SetThemeColor(important and "accent" or "dim")
	SetHints()
end

-- Everything that follows a change, on this page and behind it.
local function Changed(row)
	if not open then
		return -- the change closed our window
	end
	if row.changesRows or row.press then
		OpenSection(section, selected)
	end
	Theme:Apply() -- also redraws the window behind
	if ns.window:IsShown() then
		ns.window:Place()
	else
		alone:Place()
	end
	Draw()
end

-- A: the next value, or what the row does.
function Press()
	local row = rows[selected]
	if not (row and row.press) then
		Change(selected, 1)
	elseif not armed then
		armed, copied = true, nil
		Draw()
	else
		armed, copied = nil, true
		row.press()
		Changed(row)
	end
end

-- Sets a row to its next value, without drawing anything.
function Options:Step(row, step)
	local current, at = Current(row), 1
	for v, value in ipairs(row.values) do
		if value == current then
			at = v
		end
	end
	local new = row.values[(at - 1 + step) % #row.values + 1]
	if row.set then
		row.set(new)
	else
		ns.db[row.key] = new
	end
	if row.handled then
		ns.db.anyway = ns.db.anyway or {}
		ns.db.anyway[row.key] = Handler(row) and new ~= row.off or nil
	end
	if row.key == "allClasses" and ns.window:IsShown() then
		ns.window:ResetGear()
	end
	if row.onChange then
		row.onChange(new)
	end
end

function Change(i, step)
	local row = rows[i]
	if row then
		armed, copied = nil, nil
		Options:Step(row, step)
		Changed(row)
	end
end

function SetHints()
	local hints = { { "UP", "" }, { "DOWN", "Choose" }, { "LEFT", "" }, { "RIGHT", "Change" }, { "LB", "" }, { "RB", "Section" } }
	if SECTIONS[section].key == "filter" and slot == ns.window.optionsSlot then
		hints[#hints + 1] = { "X", "Clear filters" }
	end
	local row = rows[selected]
	if row and row.press then
		hints[#hints + 1] = { "A", row.verb }
	end
	if Options:UsesStick() then
		hints[#hints + 1] = { "STICKPAGE", "Page" }
	end
	hints[#hints + 1] = { "B", slot == ns.window.optionsSlot and "Back" or "Close" }
	ns.Hints:Set(hints)
end

local function ShowSection(i)
	OpenSection(i)
	Draw()
end

local function Build()
	root = UI.Card(slot, "bg", "border")
	root:EnableMouse(true)
	title = UI.Text(root, 22, "accent")
	before, after = UI.Glyph(root, 24, "LB"), UI.Glyph(root, 24, "RB")
	before:SetPoint("TOPLEFT", 14, -14)
	after:SetPoint("LEFT", title, "RIGHT", 12, 0)
	pageText = UI.PageText(root, 14)
	pageText:SetPoint("TOPRIGHT", -20, -22)
	help = UI.Text(root, 15, "dim")
	help:SetJustifyH("LEFT")
	lines, buttons = {}, {}
	for i, info in ipairs(SECTIONS) do
		local button = UI.Panel(root, "panel", "border", "Button")
		button:SetSize(SIDE - 14, LINE - 6)
		button:SetPoint("TOPLEFT", 14, -TOP - (i - 1) * LINE)
		button.glow = button:CreateTexture(nil, "ARTWORK")
		button.glow:SetPoint("TOPLEFT", 2, -2)
		button.glow:SetPoint("BOTTOMRIGHT", -2, 2)
		Theme:Paint(button.glow, function(region)
			local r, g, b = Theme:Get("accent")
			region:SetColorTexture(r, g, b, 0.22)
		end)
		button.name = UI.Text(button, 16, "text")
		button.name:SetPoint("LEFT", 12, 0)
		button.name:SetText(info.name)
		button:SetScript("OnClick", function() ShowSection(i) end)
		buttons[i] = button
	end
end

-- Takes every filter off. The sort order stays.
function Options:ClearFilters()
	for _, key in ipairs({ "kind", "rarity", "usable", "affordable" }) do
		ns.db[key] = ns.defaults[key]
	end
	ns.window:ResetGear()
end

function Options:UsesStick()
	local fit = PageOf(selected)
	return #rows > fit
end

function Options:OnButton(key, isRepeat)
	if ns.Layout.JUMPS[key] then -- no headings here, so every way turns the page
		local fit, before = PageOf(selected)
		local first = before + 1 + ((key == "NEXT" or key == "NEXTPAGE") and fit or -fit)
		if rows[first] then
			Select(first)
			Draw()
		end
		return
	end
	if key == "UP" or key == "DOWN" then
		Select((selected - 1 + (key == "UP" and -1 or 1)) % #rows + 1)
		Draw()
	elseif isRepeat then
		return
	elseif key == "LEFT" then
		Change(selected, -1)
	elseif key == "RIGHT" then
		Change(selected, 1)
	elseif key == "A" then
		Press()
	elseif key == "LB" or key == "LT" then
		ShowSection((section - 2) % #SECTIONS + 1)
	elseif key == "RB" or key == "RT" then
		ShowSection(section % #SECTIONS + 1)
	elseif key == "X" and SECTIONS[section].key == "filter" and slot == ns.window.optionsSlot then
		self:ClearFilters()
		ns.window:Refresh()
		Draw()
	elseif key == "B" or key == "MENU" or key == "LS" then
		self:Close()
	end
end

-- The window for the options without a vendor. The game plays no part in it, so it can't block anything.
local function Alone()
	local window = CreateFrame("Frame", "ForvenderOptionsFrame", UIParent)
	window:Hide()
	window:SetSize(756, 532)
	window:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:SetClampedToScreen(true)
	table.insert(UISpecialFrames, "ForvenderOptionsFrame") -- Esc closes it
	ns.Skin:Dress(window)

	local top = CreateFrame("Frame", nil, window) -- drag handle
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(48)
	top:EnableMouse(true)
	top:RegisterForDrag("LeftButton")
	top:SetScript("OnDragStart", function() window:StartMoving() end)
	top:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
	local title = UI.Text(top, 24, "accent")
	title:SetPoint("LEFT", 16, -3)
	title:SetText("Forvender")
	local close = CreateFrame("Button", nil, top)
	close:SetSize(26, 26)
	close:SetPoint("TOPRIGHT", -8, -8)
	close.x = UI.Text(close, 20, "dim")
	close.x:SetPoint("CENTER")
	close.x:SetText("x")
	close:SetScript("OnEnter", function(self) self.x:SetThemeColor("text") end)
	close:SetScript("OnLeave", function(self) self.x:SetThemeColor("dim") end)
	close:SetScript("OnClick", function() window:Hide() end)

	window.slot = CreateFrame("Frame", nil, window)
	window.slot:SetPoint("TOPLEFT", 16, -52)
	window.slot:SetSize(724, 436)
	window.hints = CreateFrame("Frame", nil, window)
	window.hints:SetPoint("BOTTOMLEFT", 16, 6)
	window.hints:SetPoint("BOTTOMRIGHT", -16, 6)
	window.hints:SetHeight(32)

	function window:Place()
		self:SetScale(math.min(ns.db.scale, UIParent:GetWidth() / self:GetWidth(), UIParent:GetHeight() / self:GetHeight()))
	end
	window:HookScript("OnHide", function() Options:Close() end)
	-- In combat a window can't let single controller buttons through to the game, and you need them there.
	window:RegisterEvent("PLAYER_REGEN_DISABLED")
	window:SetScript("OnEvent", function(self) self:Hide() end)
	ns.Input:AttachOptions(window)
	Theme:Apply() -- colours for all of this
	return window
end

-- From the minimap, the addon list or a chat command: opens them wherever you are, or closes them.
function Options:Toggle()
	if not open and AxiosMoiraiShared:Toggle(ADDON) then
		return -- several of our addons run: they share one page
	elseif open then
		self:Close()
	elseif ns.window:IsShown() then
		ns.window:CloseOverlays()
		self:Open()
	elseif InCombatLockdown() then
		ns:Print("options can open when the fight is over.")
	else
		self:Open()
	end
end

-- key: the section to start in, or nil for the first one.
function Options:Open(key)
	if ns.window:IsShown() then
		slot = ns.window.optionsSlot
	else
		alone = alone or Alone()
		alone:Place()
		slot = alone.slot
		ns.Hints:Use(alone.hints)
	end
	if not root then
		Build()
	end
	root:SetParent(slot)
	root:SetAllPoints(slot)
	open = true
	if slot == ns.window.optionsSlot then
		slot:Show()
	else
		alone:Show()
	end
	ns.Input:Push(self)
	local start = 1
	for i, info in ipairs(SECTIONS) do
		if info.key == key then
			start = i
		end
	end
	ShowSection(start)
end

function Options:Close()
	if open then
		open = false
		ns.window.optionsSlot:Hide()
		if alone then
			alone:Hide()
		end
		ns.Input:Pop(self)
		ns.Hints:Use(ns.window.hints)
		ns.Hints:Reset()
	end
end

---------------------------------------------------------------------------------------------------------------
-- Questions
---------------------------------------------------------------------------------------------------------------

local Confirm = {}
ns.Confirm = Confirm

local question, box

-- question = { title, text, { key, label, onPick }, ..., close = "Cancel" }. B always closes without doing anything.
function Confirm:Ask(new)
	if not box then
		box = UI.Card(ns.window.confirmSlot, "bg", "accent")
		box:SetPoint("CENTER")
		box:EnableMouse(true)
		box.title = UI.Text(box, 20, "accent")
		box.title:SetPoint("TOP", 0, -24)
		box.text = UI.Text(box, 16, "text")
		box.text:SetPoint("TOP", box.title, "BOTTOM", 0, -16)
	end
	question = new
	local width = math.min(440, ns.window.confirmSlot:GetWidth() - 8)
	box:SetSize(width, width < 440 and 190 or 170)
	box.title:SetWidth(width - 30)
	box.text:SetWidth(width - 30)
	box.title:SetText(new.title)
	box.text:SetText(new.text)
	ns.window.confirmSlot:Show()
	ns.Input:Push(self)
	local hints = {}
	for _, choice in ipairs(new) do
		hints[#hints + 1] = { choice[1], choice[2] }
	end
	hints[#hints + 1] = { "B", new.close or "Cancel" }
	ns.Hints:Set(hints)
end

function Confirm:OnButton(key, isRepeat)
	if isRepeat then
		return
	end
	if key == "B" then
		self:Close()
		return
	end
	for _, choice in ipairs(question) do
		if choice[1] == key then
			self:Close()
			choice[3]()
			return
		end
	end
end

function Confirm:Close()
	if question then
		question = nil
		ns.window.confirmSlot:Hide()
		ns.Input:Pop(self)
		ns.Hints:Reset()
	end
end
