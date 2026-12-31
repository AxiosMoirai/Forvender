-- What this addon passes to Shared.lua, so that all our addons can have one page for their settings.
local ADDON, ns = ...

local Shared = AxiosMoiraiShared

Shared:Register({
	key = ADDON, name = "Forvender", order = 1, icon = "Interface\\Icons\\INV_Misc_Coin_02",
	kit = ns, -- UI, Theme, Skin, Borders, Input, Hints, window and db: the shared page is drawn with these
	profile = ns.Profile,

	-- For the first time: where its settings were until now.
	settings = function() return ForvenderDB end,
	follows = function() return ns.db.follow end,
	follow = function(on) ns.db.follow = on end,
	changed = function() ns.Theme:Apply() end,

	inUse = function() return ns.window:IsShown() end,
	open = function() ns.Options:Toggle() end,
	wantsButton = function() return ns.db.minimap end,
	angle = function() return ns.db.minimapAngle end,
	placeButton = function() ns:PlaceMinimapButton() end,

	sections = function() return ns.Options:Sections() end,
	rows = function(section) return ns.Options:Rows(section) end,
	show = function(row) return ns.Options:Show(row) end,
	help = function(row, armed, done) return ns.Options:Help(row, armed, done) end,
	step = function(row, by) ns.Options:Step(row, by) ns.Theme:Apply() end,
})

ns.window:HookScript("OnShow", function() Shared:Close() end)
