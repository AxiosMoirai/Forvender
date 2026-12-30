-- Shared namespace, a small event bus and saved settings.
local ADDON, ns = ...
Forvender = ns

ns.defaults = {
	enabled = true, -- false gives the game's own vendor window back
	theme = nil, -- a key from Themes.lua, or "mirror"; chosen by Theme.lua on the first start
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

function ns:LoadSettings()
	ForvenderDB = type(ForvenderDB) == "table" and ForvenderDB or {}
	for key, value in pairs(self.defaults) do
		if ForvenderDB[key] == nil then
			ForvenderDB[key] = value
		end
	end
	self.db = ForvenderDB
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
