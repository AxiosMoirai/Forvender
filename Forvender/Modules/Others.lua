-- Notices when another addon already opens the bags, sells junk or repairs at vendors, so ours can stay out of
-- its way. Two ways: reading the settings of addons we know, and seeing who does it when a vendor opens.
local ADDON, ns = ...

local Others = {}
ns.Others = Others

ns.defaults.seenDoing = {} -- [what] = folder name of the addon that was seen doing it

local JUST_OPENED = 3 -- a sale or repair this soon after the vendor opened was not you
local LOOK_BACK = 6 -- seconds after which a job left undone means the addon has stopped doing it

---------------------------------------------------------------------------------------------------------------
-- Settings we can read. Each returns true only when that addon has the job switched on right now. They run
-- protected, because any of these addons may change.
---------------------------------------------------------------------------------------------------------------

local READ = {
	sellJunk = {
		{ "ControllerForever", function() return ControllerForever.QuestItem.autoSellJunkOn() end },
		{ "Polestar", function() return Polestar.QoL.On("sellJunk") end },
		{ "ForeverProfiteer", function() return ForeverProfiteer.db.autoSellJunk end },
	},
	repair = {
		{ "ControllerForever", function() return ControllerForever.QuestItem.autoRepairOn() end },
		{ "Polestar", function() return Polestar.QoL.On("autoRepair") end },
		{ "ForeverProfiteer", function() return ForeverProfiteer.db.autoRepair end },
	},
	bags = {
		{ "Baganator", function() return BAGANATOR_CONFIG.Profiles[BAGANATOR_CURRENT_PROFILE].auto_open.merchant end },
	},
}

local function Loaded(name)
	return C_AddOns.IsAddOnLoaded(name) and true or false
end

-- The name the addon goes by in the game's addon list, without its colors.
local function Title(name)
	local title = C_AddOns.GetAddOnMetadata(name, "Title") or name
	return strtrim((title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")))
end

-- what: "bags", "sellJunk" or "repair". The other addon's name, or nil when none does it.
function Others:Handles(what)
	local known = {}
	for _, entry in ipairs(READ[what] or {}) do
		if Loaded(entry[1]) then
			local ok, on = pcall(entry[2])
			if ok and on == true then
				return Title(entry[1])
			end
			known[entry[1]] = ok and on ~= nil -- its setting is readable, and it is off
		end
	end
	local seen = ns.db.seenDoing and ns.db.seenDoing[what]
	if seen and Loaded(seen) and not known[seen] then
		return Title(seen)
	end
	return nil
end

---------------------------------------------------------------------------------------------------------------
-- Watching
---------------------------------------------------------------------------------------------------------------

local opened -- when this vendor opened
local didIt = {} -- [what] = true once another addon did it at this vendor
local todo = {} -- [what] = true when there was something to do as the vendor opened

local function AtVendor()
	return C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Merchant)
end

-- The addon whose code made the call we were told about: the closest one in the list of running functions.
local function Caller()
	for line in (debugstack(3) or ""):gmatch("[^\n]+") do
		local name = line:match("[Aa]dd[Oo]ns[/\\]([^/\\%]]+)[/\\]")
		if name and not name:find("^Blizzard_") and not line:find("Others.lua", 1, true) then
			return name
		end
	end
end

local function Saw(what)
	if not AtVendor() then
		return
	end
	opened = opened or GetTime() -- other addons can hear of the vendor before we do
	if GetTime() - opened > JUST_OPENED then
		return
	end
	local name = Caller()
	if name and name ~= ADDON then
		didIt[what] = true
		ns.db.seenDoing = ns.db.seenDoing or {}
		ns.db.seenDoing[what] = name
	end
end

hooksecurefunc("RepairAllItems", function() Saw("repair") end)
hooksecurefunc(C_MerchantFrame, "SellAllJunkItems", function() Saw("sellJunk") end)
hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
	if opened and GetTime() - opened > JUST_OPENED then
		return
	end
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if info and info.quality == 0 then
		Saw("sellJunk")
	end
end)

local function HasGrey()
	for _, item in ipairs(ns.Items.Sell()) do
		if item.quality == 0 then
			return true
		end
	end
	return false
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("MERCHANT_SHOW")
watcher:RegisterEvent("MERCHANT_CLOSED")
watcher:SetScript("OnEvent", function(_, event)
	if event == "MERCHANT_CLOSED" then
		opened = nil
		wipe(didIt)
		return
	end
	opened = opened or GetTime()
	local visit = opened
	todo.sellJunk, todo.repair = HasGrey(), (ns.Items.Repair() or 0) > 0
	C_Timer.After(LOOK_BACK, function()
		if opened ~= visit then
			return -- left already, so there was no fair chance to see it
		end
		for what, key in pairs({ sellJunk = "junkAutoSell", repair = "autoRepair" }) do
			local ours = ns.db.anyway and ns.db.anyway[key]
			if todo[what] and not didIt[what] and not ours and ns.db.seenDoing then
				ns.db.seenDoing[what] = nil
			end
		end
	end)
end)

---------------------------------------------------------------------------------------------------------------
-- Changing one of our own switches from a tab, by the same rules as the Options page
---------------------------------------------------------------------------------------------------------------

function Others:Set(key, value, what, off)
	ns.db[key] = value
	ns.db.anyway = ns.db.anyway or {}
	ns.db.anyway[key] = self:Handles(what) and value ~= off or nil
end
