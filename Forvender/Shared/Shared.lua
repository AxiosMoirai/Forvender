-- What our addons have in common: the look, what the buttons do, and one button at the minimap.
--
-- The same two files, Shared.lua and Page.lua, lie in every one of our addons. Whoever loads first makes the table, and
-- the newest version of the functions wins. So each addon still works alone, and there is nothing extra to install.
--
-- The settings are saved by every addon under the same name, AxiosMoiraiSharedDB in its .toc. All copies are written with
-- the same content; if an addon was off for a while its copy is older, and the stamp tells.
--
-- An addon joins with Shared:Register, see HANDOVER.md for what it passes along.
local VERSION = 3

local Shared = AxiosMoiraiShared or { members = {} }
AxiosMoiraiShared = Shared
if (Shared.version or 0) >= VERSION then
	return
end
Shared.version = VERSION

-- The settings that are the same for all, and what they are until somebody picks something. The names are Forvender's.
local KEYS = { theme = "forever", border = "theme", classLook = "own", classColors = "forvender", classArt = "soft", bumpers = "tabs", buttons = "auto" }
Shared.KEYS = KEYS

local ICON = "Interface\\Icons\\INV_Misc_Gear_01"
Shared.NAME = "MoiraiPad" -- the name of the suite, after Axios Moirai

---------------------------------------------------------------------------------------------------------------
-- What is saved: { stamp, settings, characters = { [name-realm] = { on, settings } }, joined = { [addon] = true },
-- button = "one" | "each" | "off", angle }
---------------------------------------------------------------------------------------------------------------

local function Me()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Each addon calls this in its ADDON_LOADED: only then has its copy been read, over what was there before.
function Shared:Load()
	local found = AxiosMoiraiSharedDB
	if type(found) == "table" and found ~= self.saved and (not self.saved or (tonumber(found.stamp) or 0) > (tonumber(self.saved.stamp) or 0)) then
		self.saved = found
	end
	self.saved = self.saved or {}
	for _, part in ipairs({ "settings", "characters", "joined" }) do
		if type(self.saved[part]) ~= "table" then
			self.saved[part] = {}
		end
	end
	AxiosMoiraiSharedDB = self.saved
end

-- The settings a character uses, by default the one you play.
local function InUse(saved, who)
	local own = saved.characters[who or Me()]
	if type(own) == "table" and own.on and type(own.settings) == "table" then
		return own.settings, true
	end
	return saved.settings, false
end

function Shared:Get(key)
	if not self.saved then
		return key ~= "theme" and KEYS[key] or nil
	end
	local value = InUse(self.saved)[key]
	if value == nil and key ~= "theme" then -- without a theme the addon takes its first one
		value = KEYS[key]
	end
	return value
end

function Shared:Set(key, value)
	InUse(self.saved)[key] = value
	self:Changed()
end

-- Lets every addon that uses the shared settings draw itself again.
function Shared:Changed()
	for _, member in ipairs(self.members) do
		if member.changed and member.follows() then
			securecallfunction(member.changed)
		end
	end
end

local function LookOf(settings)
	local look = {}
	for key in pairs(KEYS) do
		look[key] = settings[key]
	end
	if not look.theme and settings.color == "class" then -- Forvender 0.1.0 called it that
		look.theme = "class"
	end
	return look
end

local function Same(one, other)
	for key, default in pairs(KEYS) do
		local a, b = one[key], other[key]
		if (a == nil and default or a) ~= (b == nil and default or b) then
			return false
		end
	end
	return true
end

-- The first time an addon takes part nothing may change on the screen that somebody chose. The first addon's settings
-- become the shared ones, for every character. A later one follows them if it looks the same, or if nobody ever
-- picked anything in it. Otherwise it keeps its own, until the player says otherwise.
local function Join(saved, member)
	if saved.joined[member.key] then
		return
	end
	saved.joined[member.key] = true
	local root = member.settings and member.settings()
	if type(root) ~= "table" then
		return
	end
	if not saved.from then
		saved.from = member.key
		saved.settings = LookOf(root)
		for who, own in pairs(type(root.characters) == "table" and root.characters or {}) do
			if type(own) == "table" and type(own.settings) == "table" then
				saved.characters[who] = { on = own.on and true or false, settings = LookOf(own.settings) }
			end
		end
		return
	end
	local function Decide(settings, shared)
		if not (member.decided and member.decided(settings)) then
			local look = LookOf(settings)
			settings.follow = Same(look, {}) or Same(look, shared)
		end
	end
	Decide(root, saved.settings)
	for who, own in pairs(type(root.characters) == "table" and root.characters or {}) do
		if type(own) == "table" and type(own.settings) == "table" then
			Decide(own.settings, (InUse(saved, who)))
		end
	end
end

---------------------------------------------------------------------------------------------------------------
-- The addons
---------------------------------------------------------------------------------------------------------------

function Shared:Register(member)
	for i, other in ipairs(self.members) do
		if other.key == member.key then
			table.remove(self.members, i)
			break
		end
	end
	table.insert(self.members, member)
	table.sort(self.members, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.key < b.key
	end)
end

-- True when more than one of our addons runs. Alone, an addon keeps to its own options and its own button.
function Shared:Several()
	return #self.members > 1
end

function Shared:Member(key)
	for _, member in ipairs(self.members) do
		if member.key == key then
			return member
		end
	end
end

-- An addon whose drawing code (ns.UI, ns.Theme and so on) shows the shared look, or nil.
function Shared:Guide()
	for _, member in ipairs(self.members) do
		if member.kit and member.follows() then
			return member.kit
		end
	end
end

-- A colour of the shared look, for an addon without themes of its own: "bg", "panel", "border", "accent", "text", "dim".
function Shared:Color(name)
	local guide = self:Several() and self:Guide()
	if guide then
		return guide.Theme:Get(name)
	end
end

-- The addon whose window is up, at a vendor or a mailbox. Its options open inside that window.
local function Busy()
	for _, member in ipairs(Shared.members) do
		if member.inUse and member.inUse() then
			return member
		end
	end
end

-- For an addon's own minimap entry and chat command. Returns true when the shared page took it: then the addon
-- does nothing. Otherwise it opens its own options, as it does alone.
function Shared:Toggle(key)
	if self:IsOpen() then
		self:Close()
		return true
	end
	if not self:Several() or Busy() or InCombatLockdown() then
		return false
	end
	return self:Open(key)
end

function Shared:Click()
	local busy = Busy()
	if busy and not self:IsOpen() then
		busy.open()
	elseif InCombatLockdown() then
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd200" .. self.NAME .. "|r can open when the fight is over.")
	else
		self:Toggle()
	end
end

---------------------------------------------------------------------------------------------------------------
-- Settings of one character
---------------------------------------------------------------------------------------------------------------

function Shared:IsOwn()
	return (select(2, InUse(self.saved)))
end

function Shared:SetOwn(on)
	local own = self.saved.characters[Me()]
	if type(own) ~= "table" or type(own.settings) ~= "table" then
		own = { settings = CopyTable(self.saved.settings) }
		self.saved.characters[Me()] = own
	end
	own.on = on
end

-- from: "shared" or a character. One without a look of its own had the shared one.
function Shared:Copy(from)
	local other = self.saved.characters[from]
	local settings = type(other) == "table" and other.settings or self.saved.settings
	self.saved.characters[Me()] = { on = true, settings = CopyTable(settings) }
end

-- An addon calls these when its own profile changes. While it is alone the look goes along, as it always did. With
-- several addons the look has a switch of its own on the shared page.
function Shared:ProfileSet(own)
	if not self:Several() then
		self:SetOwn(own)
	end
end

function Shared:ProfileCopied(from)
	if not self:Several() then
		self:Copy(from)
	end
end

---------------------------------------------------------------------------------------------------------------
-- The button at the minimap
---------------------------------------------------------------------------------------------------------------

local function Wanting()
	for _, member in ipairs(Shared.members) do
		if member.wantsButton() then
			return member
		end
	end
end

-- Until somebody picks: one for all, unless every addon's button was switched off.
function Shared:ButtonMode()
	return self.saved.button or (Wanting() and "one" or "off")
end

function Shared:SetButtonMode(mode)
	self.saved.button = mode
	self:PlaceButtons()
end

-- Whether an addon keeps its own button away.
function Shared:HidesButtons()
	return self.saved ~= nil and self:Several() and self:ButtonMode() ~= "each"
end

local function OnEdge(button)
	local first = Wanting()
	local angle = math.rad(Shared.saved.angle or first and first.angle and first.angle() or 215)
	local x, y = math.cos(angle), math.sin(angle)
	if (GetMinimapShape and GetMinimapShape() or "ROUND") ~= "ROUND" then -- set by addons that make it square
		local most = math.max(math.abs(x), math.abs(y))
		x, y = x / most, y / most
	end
	button:SetPoint("CENTER", Minimap, "CENTER", x * (Minimap:GetWidth() / 2 + 6), y * (Minimap:GetHeight() / 2 + 6))
end

local function Drag(button)
	local x, y = GetCursorPosition()
	local mapX, mapY = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	Shared.saved.angle = math.deg(math.atan2(y / scale - mapY, x / scale - mapX)) % 360
	OnEdge(button)
end

local function MakeButton()
	local button = CreateFrame("Button", "AxiosMoiraiSharedMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	back:SetSize(24, 24)
	back:SetPoint("CENTER")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	local edge = button:CreateTexture(nil, "OVERLAY")
	edge:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	edge:SetSize(50, 50)
	edge:SetPoint("TOPLEFT")
	button:SetScript("OnEnter", function(self)
		local names = {}
		for i, member in ipairs(Shared.members) do
			names[i] = member.name
		end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(Shared.NAME)
		GameTooltip:AddLine(table.concat(names, ", "), 1, 1, 1)
		GameTooltip:AddLine("Drag to move this button", 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnClick", function()
		GameTooltip:Hide()
		Shared:Click()
	end)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", Drag)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	Minimap:HookScript("OnSizeChanged", function() OnEdge(button) end)
	return button
end

-- Brings the shared button and everybody's own in line with the setting.
function Shared:PlaceButtons()
	local show = self:Several() and self:ButtonMode() == "one"
	if show and not self.button then
		self.button = MakeButton()
	end
	if self.button then
		self.button:SetShown(show)
		OnEdge(self.button)
	end
	for _, member in ipairs(self.members) do
		member.placeButton()
	end
end

---------------------------------------------------------------------------------------------------------------
-- Chat commands
---------------------------------------------------------------------------------------------------------------

-- Whether the game or another addon already has this command.
local function Taken(command)
	for name, value in pairs(_G) do
		if type(name) == "string" and name:find("^SLASH_") and type(value) == "string" and value:lower() == command then
			return true
		end
	end
	return false
end

-- /moiraipad, and /mp if it is free. Only with several of our addons: alone, each has its own command.
function Shared:AddCommands()
	if self:Several() and not SlashCmdList.MOIRAIPAD then
		local short = not Taken("/mp") -- looked up before ours are there
		SLASH_MOIRAIPAD1 = "/moiraipad"
		if short then
			SLASH_MOIRAIPAD2 = "/mp"
		end
		SlashCmdList.MOIRAIPAD = function() Shared:Click() end
	end
end

---------------------------------------------------------------------------------------------------------------

-- This frame is made before the addons make theirs, so at PLAYER_LOGIN it comes first and they find everything decided.
Shared.frame = Shared.frame or CreateFrame("Frame")
Shared.frame:RegisterEvent("PLAYER_LOGIN")
Shared.frame:RegisterEvent("PLAYER_LOGOUT")
Shared.frame:SetScript("OnEvent", function(_, event)
	if not Shared.saved then
		return
	elseif event == "PLAYER_LOGIN" then
		for _, member in ipairs(Shared.members) do
			Join(Shared.saved, member)
		end
		Shared:PlaceButtons()
		Shared:AddCommands()
	else -- just before the game writes the files
		Shared.saved.stamp = time()
		AxiosMoiraiSharedDB = Shared.saved
	end
end)
