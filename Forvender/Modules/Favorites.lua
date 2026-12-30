-- Items you made a favorite in Controller Forever are never sold from our window, one by one or in bulk.
-- That addon is asked anew each time, so a favorite made with the bags open counts right away.
local ADDON, ns = ...

local Favorites = {}
ns.Favorites = Favorites

-- true: a favorite. false: not one. nil: Controller Forever is running, but its favorites can't be read now.
function Favorites:Is(itemID)
	if not C_AddOns.IsAddOnLoaded("ControllerForever") then
		return false
	end
	local ok, on = pcall(function()
		assert(type(ControllerForeverDB) == "table") -- its saved settings; without them it would say no to everything
		return ControllerForever.ItemFavorites.isOn(itemID)
	end)
	if not ok or type(on) ~= "boolean" then
		return nil
	end
	return on
end

function Favorites:CanRead()
	return self:Is(0) ~= nil
end

-- For anything that sells more than the one item you picked: when in doubt, it stays.
function Favorites:Keeps(itemID)
	return self:Is(itemID) ~= false
end

function Favorites:Explain(item)
	ns.Confirm:Ask({
		title = item.name .. " is a favorite", close = "Close",
		text = "Controller Forever's favorites are never sold.\nTake it off the favorites in your bags to sell it.",
	})
end

-- Says why a bulk sale won't happen. Returns true if so.
function Favorites:StopsBulk()
	if self:CanRead() then
		return false
	end
	ns.Confirm:Ask({
		title = "Nothing was sold", close = "Close",
		text = "Controller Forever's favorites can't be read right now, and one of them could be among these.",
	})
	return true
end

-- The star on a favorite's tile.
function Favorites:Star(tile, icon)
	local star = tile:CreateTexture(nil, "OVERLAY")
	star:SetAtlas("PetJournal-FavoritesIcon")
	star:SetSize(20, 20)
	star:SetPoint("TOPLEFT", icon, -2, 2)
	star:Hide()
	return star
end

ns:On("WINDOW_SHOWN", function()
	if not Favorites:CanRead() then
		ns:Print("can't read Controller Forever's favorites, so it won't sell junk or anything else in bulk at this vendor.")
	end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
	local list = C_AddOns.IsAddOnLoaded("ControllerForever") and type(ControllerForever) == "table" and ControllerForever.ItemFavorites
	if type(list) == "table" and type(list.toggle) == "function" then
		hooksecurefunc(list, "toggle", function()
			if ns.window:IsShown() then
				ns.window:Refresh()
			end
		end)
	end
end)
