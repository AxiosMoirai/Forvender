-- Remembers every vendor you visit: who and where they are, what they sell and for how much. The Atlas tab
-- shows it (players see it as "Vendor Log"). Saved for the whole account in ForvenderAtlas, with a note of which characters were there.
local ADDON, ns = ...

local Items, Kit = ns.Items, ns.TabKit

local Atlas = {}
ns.AtlasLog = Atlas

local SAME_PLACE = 0.03 -- share of the map within which it is still the same spot
local MOST_PLACES, MOST_CHANGES = 6, 40

-- { version, vendors = { [id] = vendor } }
-- vendor: name, display (its looks, for the portrait), first, last (times), seenBy = { [character] = visits }, places = { newest last }, items =
-- { [itemID] = item }, changes = { newest last: { time, kind = "new" | "price" | "gone", itemID, old, new } }
-- item: name, link, icon, quality, price, batch, extra, limited, last
function Atlas:Data()
	if type(ForvenderAtlas) ~= "table" or type(ForvenderAtlas.vendors) ~= "table" then
		ForvenderAtlas = { version = 1, vendors = {} }
	end
	return ForvenderAtlas
end

function Atlas:Character()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Where you stand, which is next to the vendor. nil where the game has no map, such as in some dungeons.
function Atlas:Here()
	local map = C_Map.GetBestMapForUnit("player")
	local spot = map and C_Map.GetPlayerMapPosition(map, "player")
	local x, y
	if spot then
		x, y = spot:GetXY()
	end
	local region
	local info = map and C_Map.GetMapInfo(map)
	while info do
		if info.mapType == Enum.UIMapType.Continent then
			region = info.name
		end
		info = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID) or nil
	end
	return { map = map, x = Kit.Plain(x), y = Kit.Plain(y), zone = GetRealZoneText(), area = GetSubZoneText(), region = region }
end

-- The number of the creature, the same for everyone. The name stands in when the game hides it.
local function VendorID()
	local guid = Kit.Plain(UnitGUID("npc"))
	local id = guid and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
	return id or Kit.Plain(UnitName("npc"))
end

local function AddPlace(vendor, place)
	for i, old in ipairs(vendor.places) do
		local near = old.map == place.map and (not old.x or not place.x
			or (math.abs(old.x - place.x) < SAME_PLACE and math.abs(old.y - place.y) < SAME_PLACE))
		if near and old.zone == place.zone then
			table.remove(vendor.places, i)
			break
		end
	end
	table.insert(vendor.places, place)
	if #vendor.places > MOST_PLACES then
		table.remove(vendor.places, 1)
	end
end

local function AddChange(vendor, change)
	change.time = time()
	table.insert(vendor.changes, change)
	if #vendor.changes > MOST_CHANGES then
		table.remove(vendor.changes, 1)
	end
end

local current -- { vendor, isNew, sameBuyer, full, wasFull } for the visit going on

-- Reads the shelf. Runs again while the client still loads names, and when the shelf changes.
local function ReadShelf()
	local vendor = current.vendor
	local shelf, seen = Items.Buy(), {}
	local complete = #shelf == GetMerchantNumItems() -- false while names are still loading
	for _, item in ipairs(shelf) do
		-- The same item can be there twice, in different batch sizes. The first one counts.
		if item.itemID and not seen[item.itemID] then
			seen[item.itemID] = true
			local old = vendor.items[item.itemID]
			local extra = item.hasExtendedCost and Items.ExtraCost(item.index) or nil
			if not current.isNew and not old and GetMerchantFilter() == current.filter then
				AddChange(vendor, { kind = "new", itemID = item.itemID, name = item.name, new = item.price })
			elseif old and old.price ~= item.price and current.sameBuyer then
				-- Reputation gives each character its own price, so only the same one can notice a change.
				AddChange(vendor, { kind = "price", itemID = item.itemID, name = item.name, old = old.price, new = item.price })
			end
			vendor.items[item.itemID] = {
				name = item.name, link = item.link, icon = item.icon, quality = item.quality, price = item.price,
				batch = item.count, extra = extra, limited = item.numAvailable >= 0 or nil, last = time(),
			}
		end
	end
	-- Something can only be missed when both visits showed everything, not just what your class can use.
	-- Limited goods come and go, so they do not count.
	if complete and next(seen) and current.full and current.wasFull then
		for itemID, item in pairs(vendor.items) do
			if not seen[itemID] and not item.limited then
				AddChange(vendor, { kind = "gone", itemID = itemID, name = item.name, link = item.link, icon = item.icon, old = item.price })
				vendor.items[itemID] = nil
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------------
-- Looks. A portrait can be drawn anywhere from the number of someone's looks, but only a model knows that
-- number: one of the vendor in front of you, or one made from the creature's number, which works for
-- creatures the client still remembers.
---------------------------------------------------------------------------------------------------------------

local model
local asked = {} -- [id] = true once a creature was tried this session
local queue = {}
local trying -- the id the model is showing

local function ReadLooks()
	local display = trying and Kit.Plain(model:GetDisplayInfo())
	local vendor = trying and Atlas:Data().vendors[trying]
	if vendor and display and display > 0 then
		vendor.display = display
		return true
	end
	return false
end

local function NextLooks()
	trying = nil
	if #queue == 0 then
		return
	end
	local id = table.remove(queue, 1)
	trying = id
	model:ClearModel()
	model:SetCreature(id)
	local tries = 0
	local function Look()
		if trying ~= id then
			return
		end
		tries = tries + 1
		if ReadLooks() then
			ns:Fire("ATLAS_LOOKS")
			NextLooks()
		elseif tries >= 4 then
			NextLooks()
		else
			C_Timer.After(0.25, Look)
		end
	end
	Look()
end

local function MakeModel()
	if not model then
		model = CreateFrame("PlayerModel", nil, ns.window) -- too small and clear to see
		model:SetSize(1, 1)
		model:SetPoint("BOTTOMLEFT")
		model:SetAlpha(0)
	end
end

-- For vendors written down before portraits were. Each is tried once a session.
function Atlas:FindLooks(id, vendor)
	if vendor.display or asked[id] or type(id) ~= "number" then
		return
	end
	asked[id] = true
	MakeModel()
	queue[#queue + 1] = id
	if not trying then
		NextLooks()
	end
end

-- The vendor in front of you. The model can take a moment to load.
local function LearnLooks(visit, tries)
	if current ~= visit or tries == 0 then
		return
	end
	if not trying then
		MakeModel()
		trying = visit.id
		model:SetUnit("npc")
		local ok = ReadLooks()
		trying = nil
		if ok then
			return
		end
	end
	C_Timer.After(0.5, function() LearnLooks(visit, tries - 1) end)
end

local function StartVisit()
	local id = VendorID()
	if not id or GetMerchantNumItems() == 0 then
		current = nil
		return
	end
	local vendors = Atlas:Data().vendors
	local vendor = vendors[id]
	-- Another filter shows more or fewer goods; that is no news about the vendor.
	current = { isNew = vendor == nil, filter = GetMerchantFilter(), full = GetMerchantFilter() == LE_LOOT_FILTER_ALL }
	if not vendor then
		vendor = { first = time(), seenBy = {}, places = {}, items = {}, changes = {} }
		vendors[id] = vendor
	end
	local character = Atlas:Character()
	current.id, current.vendor = id, vendor
	current.sameBuyer, current.wasFull = vendor.lastBy == character, vendor.full
	vendor.name = Kit.Plain(UnitName("npc")) or vendor.name or "Vendor"
	vendor.last, vendor.lastBy, vendor.full = time(), character, current.full
	vendor.seenBy[character] = (vendor.seenBy[character] or 0) + 1
	AddPlace(vendor, Atlas:Here())
	ReadShelf()
	LearnLooks(current, 6)
end

-- The vendor you are talking to: id and record.
function Atlas:Current()
	return current and current.id, current and current.vendor
end

local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function()
	if current then
		current.full = current.full and GetMerchantFilter() == LE_LOOT_FILTER_ALL
		current.isNew = current.isNew and time() - current.vendor.first < 3 -- names still arriving, not new goods
		ReadShelf()
	end
end)

ns:On("WINDOW_SHOWN", function()
	StartVisit()
	watcher:RegisterEvent("MERCHANT_UPDATE")
	watcher:RegisterEvent("MERCHANT_FILTER_ITEM_UPDATE")
end)

ns:On("WINDOW_HIDDEN", function()
	watcher:UnregisterAllEvents()
	current = nil
end)
