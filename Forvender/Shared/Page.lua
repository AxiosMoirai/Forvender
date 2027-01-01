-- The shared options page: one group for what all our addons share, and one for each addon with everything it has.
-- It is drawn and steered with the code of one of the addons on it (its "kit"), so it looks like their windows.
local VERSION = 2

local Shared = AxiosMoiraiShared
if (Shared.pageVersion or 0) >= VERSION then
	return
end
Shared.pageVersion = VERSION

local WIDTH, HEIGHT = 960, 710
local LINE, SIDE, FOOT, INTRO, ICON = 44, 190, 74, 30, 22 -- a row, the sections' width, room for the help, the line above the rows

---------------------------------------------------------------------------------------------------------------
-- A group has: name, icon, Sections() -> { { key, name } }, Rows(section) -> rows, Show(row) -> text, dimmed, remark,
-- Help(row, armed, done) -> text, important, Step(row, by), Press(row), and maybe Intro(section) -> text.
-- A member brings the same functions in lower case, see HANDOVER.md.
---------------------------------------------------------------------------------------------------------------

local function Label(row, value)
	for i, v in ipairs(row.values) do
		if v == value then
			return row.labels[i]
		end
	end
	return "Differs"
end

local function Next(row, by)
	local at = 1
	for i, value in ipairs(row.values) do
		if value == row.get() then
			at = i
		end
	end
	return row.values[(at - 1 + by) % #row.values + 1]
end

-- One of our own rows: name, values, labels, get, set, help, and press, verb, ask, done for one that does something.
local All = { key = "all", name = "All addons", icon = "Interface\\Icons\\INV_Misc_Gear_01" }

function All:Sections()
	return { { key = "look", name = "Look and buttons" }, { key = "addons", name = "Which addons" }, { key = "profile", name = "Profile" } }
end

-- An addon's row for the theme or the border, turned into one for all.
local function ForAll(row)
	if row.when and not row.when() then
		return nil
	end
	if row.fill then
		row:fill()
	end
	return { name = row.name, values = row.values, labels = row.labels, help = row.help,
		get = function() return row.key == "theme" and row.get and row.get() or Shared:Get(row.key) end,
		set = function(value) Shared:Set(row.key, value) end }
end

local BUTTON = { name = "Button at the minimap", values = { "one", "each", "off" }, labels = { "One for all", "One for each addon", "Off" },
	help = "Opens this page. So does each addon's chat command, and its entry in the game's own list of addons at the minimap.",
	get = function() return Shared:ButtonMode() end, set = function(mode) Shared:SetButtonMode(mode) end }

local CONTROLS = {
	{ name = "Bumpers change", values = { "tabs", "categories" }, labels = { "Tabs", "Categories" },
		help = "The triggers do the other one. Tabs are along the top of a window, categories in the list at its side.",
		get = function() return Shared:Get("bumpers") end, set = function(value) Shared:Set("bumpers", value) end },
	{ name = "Button icons", values = { "auto", "xbox", "playstation", "generic" }, labels = { "Automatic", "Xbox", "PlayStation", "Generic" },
		help = "Automatic follows your controller, and uses Controller Forever's pictures while the theme mirrors it. Generic shows where a button is, without a brand's symbols.",
		get = function() return Shared:Get("buttons") end, set = function(value) Shared:Set("buttons", value) end },
	BUTTON,
}

-- Own settings for every addon at once: true, false, or "mixed" if they differ.
local function OwnAll()
	local own = Shared:IsOwn()
	for _, member in ipairs(Shared.members) do
		if member.profile and member.profile:IsOwn() ~= own then
			return "mixed"
		end
	end
	return own
end

local function Sources()
	local names, keys, labels = {}, {}, {}
	local realm = "-" .. (GetRealmName() or "?")
	local me = (UnitName("player") or "?") .. realm
	local function Add(key)
		if key ~= me and key ~= "shared" and not names[key] then
			names[key] = key:sub(-#realm) == realm and key:sub(1, -#realm - 1) or key
			keys[#keys + 1] = key
		end
	end
	for key, own in pairs(Shared.saved.characters) do
		if type(own) == "table" and type(own.settings) == "table" then
			Add(key)
		end
	end
	for _, member in ipairs(Shared.members) do
		for _, key in ipairs(member.profile and member.profile:Sources() or {}) do
			Add(key)
		end
	end
	table.sort(keys)
	if OwnAll() ~= false then
		table.insert(keys, 1, "shared")
		names.shared = "Shared settings"
	end
	for i, key in ipairs(keys) do
		labels[i] = names[key]
	end
	return keys, labels
end

local source -- where "Copy settings from" would copy from

local function CopyAll()
	local from = source -- copying changes the list of sources
	for _, member in ipairs(Shared.members) do
		for _, key in ipairs(member.profile and member.profile:Sources() or {}) do
			if key == from then
				member.profile:Copy(from)
				break
			end
		end
	end
	Shared:Copy(from)
	Shared:Changed()
end

local function ProfileRows()
	local rows = { { name = "This character uses", values = { false, true }, labels = { "Shared settings", "Its own settings" }, get = OwnAll,
		set = function(own)
			Shared:SetOwn(own)
			for _, member in ipairs(Shared.members) do
				if member.profile then
					member.profile:SetOwn(own)
				end
			end
			Shared:Changed()
		end,
		help = "For the look, the buttons and every addon at once. Its own settings start as they are now, and changes then stay on this character." } }
	local keys, labels = Sources()
	if keys[1] then
		local known
		for _, key in ipairs(keys) do
			known = known or key == source
		end
		source = known and source or keys[1]
		rows[2] = { name = "Copy settings from", values = keys, labels = labels, verb = "Copy", press = CopyAll,
			get = function() return source end, set = function(key) source = key end,
			ask = "Press again to copy. It replaces the settings this character has now, in every addon.",
			done = "Copied. This character has its own settings now.",
			help = "Lists every character that has its own settings. Copying gives this character its own too." }
	end
	return rows
end

function All:Rows(section)
	local rows = {}
	if section == "look" then
		local guide = Shared:Guide()
		for _, row in ipairs(guide and { guide.Skin.optionRow, guide.Skin.classRow, guide.Skin.colorRow, guide.Skin.artRow, guide.Borders.optionRow } or {}) do
			rows[#rows + 1] = ForAll(row)
		end
		for _, row in ipairs(CONTROLS) do
			rows[#rows + 1] = row
		end
	elseif section == "addons" then
		for _, member in ipairs(Shared.members) do
			rows[#rows + 1] = { name = member.name, values = { true, false }, labels = { "Shared look and buttons", "Its own" },
				get = member.follows, set = function(on)
					member.follow(on)
					if member.changed then
						member.changed()
					end
				end,
				help = "Its own brings back the theme, border and button settings this addon had by itself. You find them in its own group then." }
		end
	else
		return ProfileRows()
	end
	return rows
end

function All:Intro(section)
	if section == "look" and not Shared:Guide() then
		return "Every addon has its own look and buttons now. Change that under Which addons."
	end
	return ({ look = "The same in every addon.", addons = "Which addons use the look and the buttons set here." })[section]
end

function All:Show(row)
	return Label(row, row.get())
end

function All:Help(row, armed, done)
	return armed and row.ask or done and row.done or row.help, armed
end

function All:Step(row, by)
	row.set(Next(row, by))
end

function All:Press(row)
	row.press()
end

-- An addon's own rows, without what is set for all of them.
local function GroupOf(member)
	local group = { key = member.key, name = member.name, icon = member.icon, member = member }
	function group:Rows(section)
		local rows = {}
		for _, row in ipairs(member.rows(section)) do
			if not (row.key == "minimap" and Shared:HidesButtons()) and not (Shared.KEYS[row.key] and member.follows()) then
				rows[#rows + 1] = row
			end
		end
		return rows
	end
	function group:Sections()
		local sections = {}
		for _, section in ipairs(member.sections()) do
			if #self:Rows(section.key) > 0 then
				sections[#sections + 1] = section
			end
		end
		return sections
	end
	function group:Intro(section) return member.intro and member.intro(section) end
	function group:Show(row) return member.show(row) end
	function group:Help(row, armed, done) return member.help(row, armed, done) end
	function group:Step(row, by) member.step(row, by) end
	function group:Press(row) row.press() end
	return group
end

---------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------

local kit, UI, Theme -- of the addon that draws
local window, card, intro, help, pageText
local tabs, side, lines = {}, {}, {}
local groups, sections, rows = {}, {}, {}
local group, section, selected = 1, 1, 1 -- places in the three lists above
local armed, done -- "Copy" was pressed once, or twice, on the selected row
local last = {} -- [group key] = the section it was left on

local Draw

local function RowsTop()
	return 14 + (intro:GetText() ~= "" and INTRO or 0)
end

local function PageOf(i)
	local fit = math.max(1, math.floor((card:GetHeight() - RowsTop() - FOOT) / LINE))
	return fit, math.floor((i - 1) / fit) * fit
end

-- Reads the lists again; a change can add or take away rows, sections and with them the place you were at.
local function Fill()
	local here = groups[group]
	sections = here:Sections()
	section = math.min(section, #sections)
	local key = sections[section].key
	rows = here:Rows(key)
	selected = math.max(1, math.min(selected, #rows))
	last[here.key] = key
	intro:SetText(here.Intro and here:Intro(key) or "")
end

local function GoSection(i)
	section, selected, armed, done = i, 1, nil, nil
	Fill()
	Draw()
end

local function GoGroup(i, key)
	group = i
	key = key or last[groups[i].key]
	local at = 1
	for n, info in ipairs(groups[i]:Sections()) do
		if info.key == key then
			at = n
		end
	end
	GoSection(at)
end

local function Select(i)
	selected, armed, done = i, nil, nil
end

local function After()
	if window:IsShown() then
		Fill()
		window:Place()
		Draw()
	end
end

local function Step(by)
	local row = rows[selected]
	if row then
		armed, done = nil, nil
		groups[group]:Step(row, by)
		After()
	end
end

local function Press()
	local row = rows[selected]
	if row and row.press then
		if armed then
			armed, done = nil, true
			groups[group]:Press(row)
			After()
		else
			armed, done = true, nil
			Draw()
		end
	else
		Step(1)
	end
end

-- The first row of the page before or after. Triangle and the wheel go round, the right stick stops at the ends.
local function Turn(by, stops)
	local fit, before = PageOf(selected)
	local pages = math.ceil(#rows / fit)
	local to = before / fit + by
	if pages > 1 and not (stops and (to < 0 or to >= pages)) then
		Select(to % pages * fit + 1)
		Draw()
	end
end

local function Glow(button)
	button.glow = button:CreateTexture(nil, "ARTWORK")
	button.glow:SetPoint("TOPLEFT", 2, -2)
	button.glow:SetPoint("BOTTOMRIGHT", -2, 2)
	Theme:Paint(button.glow, function(region)
		local r, g, b = Theme:Get("accent")
		region:SetColorTexture(r, g, b, 0.22)
	end)
end

local function Tab(i)
	local tab = UI.Panel(window, "panel", "border", "Button")
	tab:SetHeight(40)
	Glow(tab)
	tab.icon = tab:CreateTexture(nil, "OVERLAY")
	tab.icon:SetSize(ICON, ICON)
	tab.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	tab.name = UI.Text(tab, 18, "text")
	tab.icon:SetPoint("RIGHT", tab.name, "LEFT", -8, 0)
	tab.name:SetPoint("CENTER", (ICON + 8) / 2, 0)
	tab:SetScript("OnClick", function() GoGroup(i) end)
	tabs[i] = tab
	return tab
end

local function SideButton(i)
	local button = UI.Panel(card, "panel", "border", "Button")
	button:SetSize(SIDE, LINE - 6)
	button:SetPoint("TOPLEFT", 14, -14 - (i - 1) * LINE)
	Glow(button)
	button.name = UI.Text(button, 16, "text")
	button.name:SetPoint("LEFT", 12, 0)
	button:SetScript("OnClick", function() GoSection(i) end)
	side[i] = button
	return button
end

local function Line(n)
	local line = UI.Panel(card, "panel", "border", "Button")
	line:SetHeight(LINE - 6)
	line.name = UI.Text(line, 17, "text")
	line.name:SetPoint("LEFT", 14, 0)
	line.remark = UI.Text(line, 13, "dim")
	line.remark:SetPoint("LEFT", line.name, "RIGHT", 14, -1)
	line.value = UI.Text(line, 16, "text")
	line.value:SetPoint("RIGHT", -14, 0)
	line.focus = CreateFrame("Frame", nil, line)
	line.focus:SetAllPoints()
	UI.Outline(line.focus, 2, "focus", "OVERLAY")
	line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	line:SetScript("OnEnter", function(self)
		if not kit.Input:MouseIsResting() and selected ~= self.row then
			Select(self.row)
			Draw()
		end
	end)
	line:SetScript("OnClick", function(self, button)
		if selected ~= self.row then
			Select(self.row)
		end
		if button == "RightButton" then
			Step(-1)
		else
			Press()
		end
	end)
	lines[n] = line
	return line
end

local function DrawTabs()
	local left, gap = 48, 8
	local width = (WIDTH - left * 2 - gap * (#groups - 1)) / #groups
	for i = 1, math.max(#groups, #tabs) do
		local info, tab = groups[i], tabs[i] or Tab(i)
		tab:SetShown(info ~= nil)
		if info then
			tab:SetWidth(width)
			tab:SetPoint("TOPLEFT", left + (i - 1) * (width + gap), -54)
			tab.name:SetText(info.name)
			tab.name:SetThemeColor(i == group and "accent" or "text")
			tab.icon:SetTexture(info.icon)
			tab.glow:SetShown(i == group)
		end
	end
end

-- In the order they sit on the controller: whichever of the two pairs is on the bumpers comes first.
local function DrawHints(pages)
	local tab, category = { { "LT", "" }, { "RT", "Addon" } }, { { "LB", "" }, { "RB", "Section" } }
	local first, second = tab, category
	if UI.SwapShoulders("LB") == "LB" then
		first, second = category, tab
	end
	local row = rows[selected]
	local hints = { first[1], first[2], second[1], second[2], { "UP", "" }, { "DOWN", "Choose" }, { "LEFT", "" }, { "RIGHT", "Change" } }
	if row and row.press then
		hints[#hints + 1] = { "A", row.verb }
	end
	if pages > 1 then
		hints[#hints + 1] = { UI.PageText and "STICKPAGE" or "Y", "Page" } -- an older addon that draws has no right stick
	end
	hints[#hints + 1] = { "B", "Close" }
	kit.Hints:Set(hints)
end

function Draw()
	local here = groups[group]
	DrawTabs()
	for i = 1, math.max(#sections, #side) do
		local info, button = sections[i], side[i] or SideButton(i)
		button:SetShown(info ~= nil)
		if info then
			button.name:SetText(info.name)
			button.name:SetThemeColor(i == section and "accent" or "text")
			button.glow:SetShown(i == section)
		end
	end
	local fit, before = PageOf(selected)
	local pages = math.ceil(#rows / fit)
	if UI.PageText then
		pageText:SetPages(before / fit + 1, pages)
	else
		pageText:SetText(pages > 1 and ("Page %d of %d"):format(before / fit + 1, pages) or "")
	end
	for n = 1, math.max(math.min(fit, #rows), #lines) do
		local row = n <= fit and rows[before + n] or nil
		local line = lines[n] or Line(n)
		line:SetShown(row ~= nil)
		if row then
			line.row = before + n
			line:SetPoint("TOPLEFT", SIDE + 30, -RowsTop() - (n - 1) * LINE)
			line:SetPoint("TOPRIGHT", -14, -RowsTop() - (n - 1) * LINE)
			line.name:SetText(row.name)
			line.name:SetThemeColor(line.row == selected and "accent" or "text")
			line.focus:SetShown(line.row == selected)
			local text, dimmed, remark = here:Show(row)
			line.remark:SetText(remark or "")
			line.value:SetText((dimmed or #row.values < 2) and text or "<  " .. text .. "  >")
			line.value:SetThemeColor(dimmed and "dim" or "text")
		end
	end
	local text, important
	if rows[selected] then
		text, important = here:Help(rows[selected], armed, done)
	end
	help:SetText(text or "")
	help:SetThemeColor(important and "accent" or "dim")
	DrawHints(pages)
end

local Page = {} -- what gets the controller's buttons

-- What the right stick sends. There are no headings here, so up and down turn the page too.
local STICK = { NEXT = 1, NEXTPAGE = 1, PREV = -1, PREVPAGE = -1 }

function Page:UsesStick()
	return #rows > PageOf(selected)
end

function Page:OnButton(key, isRepeat)
	if STICK[key] then
		return Turn(STICK[key], true)
	end
	if key == "UP" or key == "DOWN" then
		Select((selected - 1 + (key == "UP" and -1 or 1)) % #rows + 1)
		Draw()
	elseif isRepeat then
		return
	elseif key == "LEFT" then
		Step(-1)
	elseif key == "RIGHT" then
		Step(1)
	elseif key == "A" then
		Press()
	elseif key == "Y" then
		Turn(1)
	elseif key == "LT" then
		GoGroup((group - 2) % #groups + 1)
	elseif key == "RT" then
		GoGroup(group % #groups + 1)
	elseif key == "LB" then
		GoSection((section - 2) % #sections + 1)
	elseif key == "RB" then
		GoSection(section % #sections + 1)
	elseif key == "B" or key == "MENU" or key == "LS" then
		Shared:Close()
	end
end

local function Build()
	UI, Theme = kit.UI, kit.Theme
	window = CreateFrame("Frame", "AxiosMoiraiSharedPage", UIParent)
	window:Hide()
	window:SetSize(WIDTH, HEIGHT)
	window:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:SetClampedToScreen(true)
	table.insert(UISpecialFrames, "AxiosMoiraiSharedPage") -- Esc closes it
	kit.Skin:Dress(window)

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
	title:SetText(Shared.NAME)
	local close = CreateFrame("Button", nil, top)
	close:SetSize(26, 26)
	close:SetPoint("TOPRIGHT", -8, -8)
	close.x = UI.Text(close, 20, "dim")
	close.x:SetPoint("CENTER")
	close.x:SetText("x")
	close:SetScript("OnEnter", function(self) self.x:SetThemeColor("text") end)
	close:SetScript("OnLeave", function(self) self.x:SetThemeColor("dim") end)
	close:SetScript("OnClick", function() Shared:Close() end)

	UI.Glyph(window, 26, "LT"):SetPoint("TOPLEFT", 16, -61)
	UI.Glyph(window, 26, "RT"):SetPoint("TOPRIGHT", -16, -61)

	card = UI.Card(window, "bg", "border")
	card:SetPoint("TOPLEFT", 16, -104)
	card:SetPoint("BOTTOMRIGHT", -16, 46)
	card:EnableMouse(true)
	card:EnableMouseWheel(true)
	card:SetScript("OnMouseWheel", function(_, up) Turn(up > 0 and -1 or 1) end)
	intro = UI.Text(card, 15, "text")
	intro:SetPoint("TOPLEFT", SIDE + 34, -18)
	intro:SetPoint("RIGHT", card, "RIGHT", -120, 0)
	intro:SetWordWrap(false)
	intro:SetJustifyH("LEFT")
	help = UI.Text(card, 15, "dim")
	help:SetPoint("BOTTOMLEFT", SIDE + 34, 14)
	help:SetWidth(WIDTH - 32 - SIDE - 60)
	help:SetJustifyH("LEFT")
	pageText = UI.PageText and UI.PageText(card, 14) or UI.Text(card, 14, "dim")
	pageText:SetPoint("BOTTOMLEFT", UI.PageText and 44 or 16, 16) -- the stick is in front of it

	window.hints = CreateFrame("Frame", nil, window)
	window.hints:SetPoint("BOTTOMLEFT", 16, 6)
	window.hints:SetPoint("BOTTOMRIGHT", -16, 6)
	window.hints:SetHeight(32)

	function window:Place()
		self:SetScale(math.min(kit.db.scale, UIParent:GetWidth() / self:GetWidth(), UIParent:GetHeight() / self:GetHeight()))
	end
	window:HookScript("OnHide", function() -- also after Esc
		kit.Input:Pop(Page)
		kit.Hints:Use(kit.window.hints)
		kit.Hints:Reset()
	end)
	-- In combat a window can't let single controller buttons through to the game, and you need them there.
	window:RegisterEvent("PLAYER_REGEN_DISABLED")
	window:SetScript("OnEvent", function(self) self:Hide() end)
	kit.Input:AttachOptions(window)
	Theme:Apply() -- colours for all of this
end

function Shared:IsOpen()
	return window ~= nil and window:IsShown()
end

-- key: the addon whose group comes up, or nil for the one that was open last. Returns false if no addon can draw it.
function Shared:Open(key, sectionKey)
	kit = kit or self:Guide()
	for _, member in ipairs(self.members) do
		kit = kit or member.kit
	end
	if not kit then
		return false
	end
	groups = { All }
	local at = math.min(group, #self.members + 1)
	for i, member in ipairs(self.members) do
		groups[i + 1] = GroupOf(member)
		if member.key == key then
			at = i + 1
		end
	end
	if not window then
		Build()
	end
	window:Place()
	kit.Hints:Use(window.hints)
	window:Show()
	kit.Input:Push(Page)
	GoGroup(at, sectionKey)
	return true
end

function Shared:Close()
	if self:IsOpen() then
		window:Hide()
	end
end
