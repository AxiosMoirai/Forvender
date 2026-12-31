-- Shared namespace, a small event bus and saved settings.
local ADDON, ns = ...
Forvender = ns

ns.defaults = {
	enabled = true, -- false gives the game's own vendor window back
	follow = true, -- use the look and the buttons that all our addons share, see Shared\Shared.lua
	theme = nil, -- a key from Themes.lua, or "mirror"; nil until one is picked, which means the first theme
	layout = "full", -- or "simple": a small window
	border = "theme", -- of the larger boxes: "theme" (the one that belongs to it), "line", "controller" (Controller Forever's) or a name from Borders.lua
	classLook = "own", -- whose look the class theme has: "own" (this character's class) or a class such as "DRUID"
	classColors = "forvender", -- "forvender" (our picks, see Theme.lua) or "blizzard" (the game's class colours)
	classArt = "soft", -- the talent page's picture behind the class theme: "soft", "strong" or "off"
	scale = 1,
	details = "panel", -- where item details show: "panel" (inside the window), "tooltip" (docked beside it) or "both"
	compare = true, -- show what you wear beside the window; the right stick button or Shift does it too
	view = "grid", -- "grid" (tiles) or "list" (rows with names and item levels)
	openBags = true, -- open the bags together with the vendor window
	bumpers = "tabs", -- what LB and RB change: "tabs" or "categories". The triggers do the other one
	buttons = "auto", -- pictures in the button hints: "auto" (the controller in use), "xbox", "playstation" or "generic"
	sort = "type", -- "type", "vendor", "name", "level", "price" or "quality"
	kind = "all", rarity = 0, usable = false, affordable = false, -- filters; cleared for each new vendor
	tilePrices = true,
	minimap = true, minimapAngle = 215, -- the button at the minimap, and where on its edge
	allClasses = false, -- also list items other classes would want
	point = nil, -- { point, relativePoint, x, y } once the window has been moved
}
ns.db = CopyTable(ns.defaults) -- replaced by the saved table when it has loaded

-- What the addon learned and what you told it to keep is the same for all characters, whatever settings they use.
local ACCOUNT = { junkMarks = true, seenDoing = true, characters = true }

local shared -- the saved table: the settings of every character without its own, and all of the above
local active -- the settings in use: `shared`, or this character's own
local me -- this character's key in shared.characters = { [key] = { on, settings } }

local function Use()
	local mine = shared.characters[me]
	active = shared
	if type(mine) == "table" and mine.on and type(mine.settings) == "table" then
		active = mine.settings
		for key in pairs(ns.defaults) do -- settings that a newer version added
			if active[key] == nil and not ACCOUNT[key] then
				active[key] = shared[key]
			end
		end
	end
end

-- The settings that are shared with our other addons. They live in AxiosMoiraiSharedDB while `follow` is on.
local LOOK = AxiosMoiraiShared.KEYS

-- Reading and writing ns.db goes to the right one.
function ns:LoadSettings()
	AxiosMoiraiShared:Load()
	ForvenderDB = type(ForvenderDB) == "table" and ForvenderDB or {}
	shared = ForvenderDB
	for key, value in pairs(self.defaults) do
		if shared[key] == nil then
			shared[key] = value
		end
	end
	if type(shared.characters) ~= "table" then
		shared.characters = {}
	end
	me = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	Use()
	self.db = setmetatable({}, {
		__index = function(_, key)
			if active.follow and (LOOK[key] or key == "color") then
				return AxiosMoiraiShared:Get(key)
			end
			return (ACCOUNT[key] and shared or active)[key]
		end,
		__newindex = function(_, key, value)
			if active.follow and LOOK[key] then
				AxiosMoiraiShared:Set(key, value)
			else
				(ACCOUNT[key] and shared or active)[key] = value
			end
		end,
	})
end

---------------------------------------------------------------------------------------------------------------
-- Settings of one character
---------------------------------------------------------------------------------------------------------------

local Profile = {}
ns.Profile = Profile

local function CopySettings(from)
	local copy = {}
	for key, value in pairs(from) do
		if not ACCOUNT[key] then
			copy[key] = type(value) == "table" and CopyTable(value) or value
		end
	end
	return copy
end

-- Runs a change of settings and then brings everything on screen in line with them.
local function Swap(change)
	local before = { enabled = ns.db.enabled, openBags = ns.db.openBags, allClasses = ns.db.allClasses }
	change()
	Use()
	ns.window:ForgetCompare()
	ns:PlaceMinimapButton()
	if ns.window:IsShown() and ns.db.allClasses ~= before.allClasses then
		ns.window:ResetGear()
	end
	ns.Theme:Apply()
	if ns.db.openBags ~= before.openBags then
		ns.Bags:Switched()
	end
	if ns.db.enabled ~= before.enabled then
		ns:SetEnabled(ns.db.enabled) -- can close our window
	end
end

function Profile:IsOwn()
	return active ~= shared
end

-- Its own settings start as a copy of the shared ones. Going back to the shared ones keeps them for the next time.
function Profile:SetOwn(own)
	if own ~= self:IsOwn() then
		Swap(function()
			local mine = shared.characters[me]
			if type(mine) ~= "table" or type(mine.settings) ~= "table" then
				mine = { settings = CopySettings(shared) }
				shared.characters[me] = mine
			end
			mine.on = own
			AxiosMoiraiShared:ProfileSet(own)
		end)
	end
end

-- What this character can copy: the shared settings while it doesn't use them, and every other character that has, or
-- had, its own. Returns keys and names.
function Profile:Sources()
	local keys, names = {}, {}
	for key, character in pairs(shared.characters) do
		if key ~= me and type(character) == "table" and type(character.settings) == "table" then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys)
	local realm = "-" .. (GetRealmName() or "?")
	for i, key in ipairs(keys) do
		names[i] = key:sub(-#realm) == realm and key:sub(1, -#realm - 1) or key
	end
	if self:IsOwn() then
		table.insert(keys, 1, "shared")
		table.insert(names, 1, "Shared settings")
	end
	return keys, names
end

-- Gives this character its own settings, copied from `key`. Which vendor window is in use stays as it is.
function Profile:Copy(key)
	local from = key == "shared" and shared or shared.characters[key].settings
	Swap(function()
		local settings = CopySettings(from)
		settings.enabled = ns.db.enabled
		shared.characters[me] = { on = true, settings = settings }
		AxiosMoiraiShared:ProfileCopied(key)
	end)
end

local listeners = {}

function ns:On(event, fn)
	listeners[event] = listeners[event] or {}
	table.insert(listeners[event], fn)
end

function ns:Fire(event, ...)
	for _, fn in ipairs(listeners[event] or {}) do
		securecallfunction(fn, ...) -- one failing listener must not stop the rest
	end
end

function ns:Print(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cffffd200Forvender|r: " .. text)
end
