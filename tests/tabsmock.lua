-- Adds what the Service, Junk, History and Atlas tabs need to the stand-in client in mock.lua, and makes buying, selling
-- and repairing answer a moment later, as a server would.
return function(M)
	M.gear = { [1] = { 13, 12, 40 }, [5] = { 14, 45, 45 }, [7] = { 22, 0, 40 }, [16] = { 12, 58, 60 } } -- slot = item, now, most
	M.bagGear = { ["0:4"] = { 30, 60 }, ["1:1"] = { 80, 80 } }
	M.clock, M.queue = 1798646000, {}
	function wipe(t) for k in pairs(t) do t[k] = nil end return t end
	time = function() return M.clock + math.floor(M.time) end
	GetServerTime = time
	date = os.date
	function GetRealZoneText() return M.zone or "Orgrimmar" end
	function GetInventoryItemDurability(s) local g = M.gear[s]; if g then return g[2], g[3] end end
	local link = GetInventoryItemLink
	function GetInventoryItemLink(u, s) local g = M.gear[s]; if g then return ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(g[1], M.items[g[1]].name) end end
	function C_Container.GetContainerItemDurability(b, s) local g = M.bags[b] and M.bags[b][s] and M.bagGear[b .. ":" .. s]; if g then return g[1], g[2] end end
	local function costOf(g, i) return (g[i + 1] - g[i]) * 10 end
	local equipped, bag = C_TooltipInfo.GetInventoryItem, C_TooltipInfo.GetBagItem
	C_TooltipInfo.GetInventoryItem = function(u, s) local d = equipped(u, s) or { lines = {} }; if M.gear[s] then d.repairCost = costOf(M.gear[s], 2) end return d end
	C_TooltipInfo.GetBagItem = function(b, s) local d = bag(b, s) or { lines = {} }; local g = M.bagGear[b .. ":" .. s]; if g then d.repairCost = costOf(g, 1) end return d end
	local function bill() local n = 0; for _, g in pairs(M.gear) do n = n + costOf(g, 2) end for _, g in pairs(M.bagGear) do n = n + costOf(g, 1) end return n end
	Enum.UIMapType = { Continent = 2 }
	local maps = { [85] = { name = "Orgrimmar", mapType = 3, parentMapID = 12 }, [10] = { name = "The Barrens", mapType = 3, parentMapID = 12 }, [12] = { name = "Kalimdor", mapType = 2, parentMapID = 947 }, [947] = { name = "Azeroth", mapType = 1, parentMapID = 0 } }
	M.map, M.x, M.y, M.npc = 85, .48, .80, 3364
	C_Map = { GetBestMapForUnit = function() return M.map end, GetPlayerMapPosition = function() return M.map and { GetXY = function() return M.x, M.y end } end, GetMapInfo = function(m) return maps[m] end,
		CanSetUserWaypointOnMap = function(m) return m ~= 947 end, SetUserWaypoint = function(p) M.waypoint = p; return true end }
	C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) M.tracked = v end }
	UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
	function GetSubZoneText() return M.area or "Valley of Strength" end
	function GetRealmName() return "Forever" end
	function UnitGUID() return "Creature-0-4170-1-41-" .. M.npc .. "-00006B8D1C" end
	M.names = {}
	function UnitName(u) return u == "player" and (M.player or "Tester") or M.names[M.npc] or "Zarena Cromwind" end
	M.canRepair = true
	function CanMerchantRepair() return M.canRepair end
	function GetRepairAllCost() return bill(), bill() > 0 end
	function CanGuildBankRepair() return M.guild or false end
	function GetGuildBankWithdrawMoney() return M.guildMoney or 0 end
	local mode, cursor = false, nil
	function ShowRepairCursor() mode = not M.noRepairMode end
	function HideRepairCursor() mode = false end
	function InRepairMode() return mode end
	function CursorHasItem() return cursor ~= nil end
	local function Later(fn) M.queue[#M.queue + 1] = { M.time + 0.1, fn } end
	function RepairAllItems(g) table.insert(M.calls, "repair:" .. tostring(g or false)); Later(function()
		if not g then M.money = M.money - bill() end
		for _, x in pairs(M.gear) do x[2] = x[3] end for _, x in pairs(M.bagGear) do x[1] = x[2] end
		M.Fire("UPDATE_INVENTORY_DURABILITY"); M.Fire("PLAYER_MONEY") end) end
	local function one(name, g, i) assert(mode, "picked an item up instead of repairing it"); table.insert(M.calls, name); Later(function()
		M.money = M.money - costOf(g, i); g[i] = g[i + 1]; M.Fire("UPDATE_INVENTORY_DURABILITY"); M.Fire("PLAYER_MONEY") end) end
	function PickupInventoryItem(s) one("fix:" .. s, M.gear[s], 2) end
	C_Container.PickupContainerItem = function(b, s) one("fix:" .. b .. ":" .. s, M.bagGear[b .. ":" .. s], 1) end
	for _, info in ipairs({ { _G, "BuybackItem" }, { C_Container, "UseContainerItem" }, { _G, "BuyMerchantItem" } }) do
		local real = info[1][info[2]]
		info[1][info[2]] = function(...) local a = { ... }; Later(function() if M.vendor and not M.refuse then real(unpack(a)) end end) end
	end
	-- Portraits: which creatures the client can show without them being there.
	M.looks, M.cached = { [3364] = 501 }, {}
	function SetPortraitTexture(t, unit) t.tex = "unit:" .. unit end
	function SetPortraitTextureFromCreatureDisplayID(t, id) assert(type(id) == "number"); t.tex = "face:" .. id end
	local make = CreateFrame
	function CreateFrame(kind, ...) local f = make(kind, ...); if kind == "PlayerModel" then
		rawset(f, "ClearModel", function() f.display = 0 end); rawset(f, "SetUnit", function() f.display = M.looks[M.npc] or 0 end); rawset(f, "SetCreature", function(_, id) f.display = M.cached[id] or 0 end); rawset(f, "GetDisplayInfo", function() return f.display or 0 end) end return f end
	-- Other addons
	M.loaded, M.stack = M.loaded or {}, ""
	C_AddOns.GetAddOnMetadata = function(n) return M.titles and M.titles[n] or n end
	function debugstack() return "[Interface/AddOns/Forvender/Modules/Others.lua]:80: in function\n" .. (M.stack ~= "" and M.stack or "[Interface/AddOns/Forvender/Items.lua]:1: in function") end
	-- What another addon does as a vendor opens, before we hear of it.
	function M.As(name, fn) M.stack = "[Interface/AddOns/" .. name .. "/Vendor.lua]:94: in function"; fn(); M.stack = "" end
	function hooksecurefunc(a, b, c)
		if type(a) == "string" then a, b, c = _G, a, b end
		local real = a[b]; a[b] = function(...) local r = { real(...) }; c(...); return unpack(r) end
	end
	local tick = M.Tick
	function M.Tick(t)
		tick(t)
		local due = M.queue; M.queue = {}
		for _, e in ipairs(due) do if e[1] <= M.time then e[2]() else M.queue[#M.queue + 1] = e end end
	end
	function M.Wait(s) for _ = 1, math.ceil(s / 0.1) do M.Tick(0.1) end end
end
