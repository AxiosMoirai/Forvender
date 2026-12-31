-- Pure logic, no game calls: which category an item is in, how tiles flow onto pages, and where the
-- D-pad goes next.
local ADDON, ns = ...

local Layout = {}
ns.Layout = Layout

-- In display order. `classes` are item class ids (Enum.ItemClass); "other" takes what is left.
Layout.CATEGORIES = {
	{ key = "refund", name = "Refundable", icon = "Interface\\Icons\\INV_Misc_Note_01", classes = {} }, -- only on the Sell tab
	{ key = "use", name = "Use", icon = "Interface\\Icons\\INV_Potion_54", classes = { 0 } },
	{ key = "weapons", name = "Weapons", icon = "Interface\\Icons\\INV_Sword_04", classes = { 2 } },
	{ key = "armor", name = "Armor", icon = "Interface\\Icons\\INV_Chest_Chain", classes = { 4 } }, -- rings, necks and trinkets too
	{ key = "ammo", name = "Ammo", icon = "Interface\\Icons\\INV_Ammo_Arrow_02", classes = { 6, 11 } },
	{ key = "goods", name = "Trade Goods", icon = "Interface\\Icons\\INV_Fabric_Linen_01", classes = { 3, 7 } },
	{ key = "reagents", name = "Reagents", icon = "Interface\\Icons\\INV_Misc_Candle_01", classes = { 5 } }, -- for spells
	{ key = "recipes", name = "Recipes", icon = "Interface\\Icons\\INV_Scroll_03", classes = { 9 } },
	{ key = "bags", name = "Bags", icon = "Interface\\Icons\\INV_Misc_Bag_08", classes = { 1 } },
	{ key = "other", name = "Other", icon = "Interface\\Icons\\INV_Misc_QuestionMark", classes = {} },
	{ key = "junk", name = "Junk", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", classes = {} },
}

local byClass = {}
for _, category in ipairs(Layout.CATEGORIES) do
	for _, class in ipairs(category.classes) do
		byClass[class] = category.key
	end
end

-- Goods that vendors sell, by item id. The game calls nearly all of them plain "Trade Goods" or "Reagent", and mining
-- picks and the like weapons. Anything not listed here still gets a heading, from the kind the game says it is.
local GOODS = {
	{ "Tools", 2901, 5956, 7005, 6219, 6256, 273636 },
	{ "Thread", 2320, 2321, 4291, 8343, 14341 },
	{ "Dyes", 2324, 2325, 2604, 2605, 4340, 4341, 4342, 6260, 6261, 10290 },
	{ "Vials", 3371, 3372, 8925, 18256 },
	{ "Spices", 2678, 2692, 3713, 4289, 10284 },
	{ "Fishing", 6529, 6530, 6532, 6533 },
	{ "Coal and flux", 2880, 3466, 3857, 18567 },
	{ "Gun parts", 4399, 4400, 4364 },
	{ "Wood and rods", 6217, 4470, 4471, 11291, 272941 },
	{ "Paper and ink", 10647, 10648 },
}
local REAGENTS = {
	DRUID = { "Druid", 17021, 17026, 17034, 17035, 17036, 17037, 17038 },
	MAGE = { "Mage", 17020, 17031, 17032 },
	PALADIN = { "Paladin", 17033, 21177 },
	PRIEST = { "Priest", 17028, 17029 },
	ROGUE = { "Rogue", 5140, 5530, 5060, 2928, 2930, 3777, 5173, 8923, 8924 },
	SHAMAN = { "Shaman", 17030, 5175, 5176, 5177, 5178 },
	WARLOCK = { "Warlock", 5565, 16583 },
}
local goodsOf, reagentOf = {}, {}
for i, shelf in ipairs(GOODS) do
	for j = 2, #shelf do
		goodsOf[shelf[j]] = { name = shelf[1], rank = i }
	end
end
for class, shelf in pairs(REAGENTS) do
	for j = 2, #shelf do
		reagentOf[shelf[j]] = { name = shelf[1], class = class }
	end
end

function Layout.CategoryOf(classID, isJunk, itemID, subclassID)
	if isJunk then
		return "junk"
	elseif goodsOf[itemID] then
		return "goods"
	elseif reagentOf[itemID] or classID == 15 and subclassID == 1 then
		return "reagents"
	end
	return byClass[classID] or "other"
end

-- Categories that have items, in display order: { { key, name, icon, items = {} } }
function Layout.Group(items)
	local lists = {}
	for _, item in ipairs(items) do
		lists[item.category] = lists[item.category] or {}
		table.insert(lists[item.category], item)
	end
	local groups = {}
	for _, category in ipairs(Layout.CATEGORIES) do
		if lists[category.key] then
			groups[#groups + 1] = {
				key = category.key, name = category.name, icon = category.icon, items = lists[category.key],
			}
		end
	end
	return groups
end

-- The order of weapons when sorting by type, with weapon subclass ids (Enum.ItemWeaponSubclass), so this works in
-- every language. Any other weapon, such as a fishing pole, comes last.
local HANDS = {
	{ name = "One-handed", { 0, "Axes" }, { 4, "Maces" }, { 7, "Swords" }, { 15, "Daggers" }, { 13, "Fist weapons" },
		{ 9, "Warglaives" }, { 11, "Claws" }, { 12, "Claws" } },
	{ name = "Two-handed", { 1, "Axes" }, { 5, "Maces" }, { 8, "Swords" }, { 6, "Polearms" }, { 10, "Staves" } },
	{ name = "Ranged", { 2, "Bows" }, { 18, "Crossbows" }, { 3, "Guns" }, { 16, "Thrown" }, { 19, "Wands" } },
}
local handOf, typeOf, weaponRank = {}, {}, {}
for i, hand in ipairs(HANDS) do
	for j, info in ipairs(hand) do
		handOf[info[1]], typeOf[info[1]], weaponRank[info[1]] = hand.name, info[2], i * 100 + j
	end
end

-- The order of armor when sorting by type, by where it is worn (item.equipLoc), as on the character sheet.
local WORN = {
	{ name = "Armor", { "HEAD", "Head" }, { "SHOULDER", "Shoulders" }, { "CHEST", "Chest" }, { "ROBE", "Chest" }, { "WRIST", "Wrists" },
		{ "HAND", "Hands" }, { "WAIST", "Waist" }, { "LEGS", "Legs" }, { "FEET", "Feet" } },
	{ name = "Cloaks and jewelry", { "CLOAK", "Cloaks" }, { "NECK", "Necklaces" }, { "FINGER", "Rings" }, { "TRINKET", "Trinkets" } },
	{ name = "Shields and off-hand", { "SHIELD", "Shields" }, { "HOLDABLE", "Off-hand" }, { "RELIC", "Relics" } },
	{ name = "Shirts and tabards", { "BODY", "Shirts" }, { "TABARD", "Tabards" } },
}
local partOf, placeOf, placeRank = {}, {}, {}
for i, part in ipairs(WORN) do
	for j, info in ipairs(part) do
		local loc = "INVTYPE_" .. info[1]
		partOf[loc], placeOf[loc], placeRank[loc] = part.name, info[2], i * 100 + j
	end
end
placeRank.INVTYPE_ROBE = placeRank.INVTYPE_CHEST

-- The rest, by consumable subclass (Enum.ItemConsumableSubclass) and so on. Food and drink are one and the same to the
-- game, so Items.lua tells them apart by what using them does (item.meal).
local MEALS = { food = { "Food", 1 }, drink = { "Drinks", 2 }, alcohol = { "Alcohol", 3 } }
local USE = { [5] = { "Food and drink", 4 }, [1] = { "Potions", 5 }, [2] = { "Elixirs", 6 }, [3] = { "Flasks", 7 }, [4] = { "Scrolls", 8 },
	[7] = { "Bandages", 9 }, [6] = { "Enhancements", 10 }, [15] = { "Enhancements", 10 } }
local AMMO = { [6] = { [2] = { "Arrows", 1 }, [3] = { "Bullets", 2 } }, [11] = { [2] = { "Quivers", 3 }, [3] = { "Ammo pouches", 4 } } }

-- The heading an item that isn't worn stands under in its category, and where that heading comes.
local function ShelfOf(item)
	local home, sub = Layout.CategoryOf(item.classID, false, item.itemID, item.subclassID), item.subclassID or 0
	local shelf
	if home == "use" then
		shelf = MEALS[item.meal] or USE[sub]
	elseif home == "goods" and goodsOf[item.itemID] then
		return goodsOf[item.itemID].name, goodsOf[item.itemID].rank
	elseif home == "reagents" and reagentOf[item.itemID] then -- your own class first
		local reagent = reagentOf[item.itemID]
		return reagent.name, reagent.class == Layout.class and 0 or 1
	elseif home == "ammo" then
		shelf = AMMO[item.classID] and AMMO[item.classID][sub]
	elseif home == "bags" and item.classID == 1 and sub == 0 then
		shelf = { "Bags", 1 }
	elseif home == "recipes" and sub == 0 then
		shelf = { "Books", 50 }
	elseif home == "other" and item.pet then
		shelf = item.pet == "mount" and { "Mounts", 1 } or { "Pets", 2 }
	end
	if shelf then
		return shelf[1], shelf[2]
	end
	-- What the game calls it. Plain ones, such as "Consumable" or "Junk", say nothing and come last.
	local plain = sub == 0 and home ~= "bags" or home == "use" or home == "reagents" or item.classID == 15 or (item.kind or "") == ""
	return plain and "Other" or item.kind, plain and 1000 or 100 + sub
end

-- Things you wear or wield come first, then the categories in display order.
local CLASS_RANK = { [2] = -2, [4] = -1 }
local homeRank = {}
for i, category in ipairs(Layout.CATEGORIES) do
	homeRank[category.key] = i
end
local KEYS = { -- what each sort order compares, first to last
	type = { "rank", "subrank", "shelf", "material", "due", "-level", "-itemLevel", "name" },
	name = { "name" },
	level = { "-level", "-itemLevel", "name" },
	price = { "price", "name" },
	quality = { "-quality", "name" },
}

-- A sorted copy. "vendor" keeps the order the items came in.
function Layout.Sort(items, order)
	local list = {}
	for i, item in ipairs(items) do
		list[i] = item
		local home = Layout.CategoryOf(item.classID, false, item.itemID, item.subclassID)
		item.place, item.rank = i, CLASS_RANK[item.classID] or homeRank[home]
		item.shelf, item.material, item.due = nil, nil, nil
		if home ~= "weapons" and home ~= "armor" then
			item.rank = homeRank[home]
			item.shelf, item.subrank = ShelfOf(item)
			-- The best you can use comes first, down to the weakest, and then what you are still too low for.
			local need = item.needs or 0
			item.due = need > (Layout.level or math.huge) and 1000 + need or -need
		elseif item.classID == 2 then
			item.subrank = weaponRank[item.subclassID] or 1000 + (item.subclassID or 0)
		elseif item.classID == 4 then -- by place, and there cloth, leather, mail and plate
			item.subrank, item.material = placeRank[item.equipLoc] or 1000, item.subclassID or 0
		end
	end
	local keys = KEYS[order]
	if keys then
		table.sort(list, function(a, b)
			for _, key in ipairs(keys) do
				local down = key:sub(1, 1) == "-"
				local field = down and key:sub(2) or key
				local x, y = a[field] or field == "shelf" and "" or 0, b[field] or field == "shelf" and "" or 0
				if type(x) ~= type(y) then
					x, y = tostring(x), tostring(y)
				end
				if x ~= y then
					if down then
						return x > y
					end
					return x < y
				end
			end
			return a.place < b.place
		end)
	end
	return list
end

-- The items that pass the filters in `set`: kind, rarity, usable, affordable.
function Layout.Filter(items, set)
	local list = {}
	for _, item in ipairs(items) do
		local buying = item.source == "buy"
		if (set.kind == "all" or item.kind == set.kind) and (item.quality or 1) >= set.rarity
			and not (buying and set.usable and item.isUsable == false)
			and not (buying and set.affordable and not item.affordable) then
			list[#list + 1] = item
		end
	end
	return list
end

-- One group cut into smaller ones, in the order their names first come up.
local function Split(group, nameOf)
	local groups, byName = {}, {}
	for _, item in ipairs(group.items) do
		local name = nameOf(item)
		if not byName[name] then
			byName[name] = { key = group.key, name = name, icon = group.icon, items = {} }
			groups[#groups + 1] = byName[name]
		end
		table.insert(byName[name].items, item)
	end
	return groups
end

-- Armor as sections, with a group in them for each place: Armor > Head, Shoulders...
function Layout.ByPlace(group)
	local groups = {}
	for _, part in ipairs(Split(group, function(item) return partOf[item.equipLoc] or "Other armor" end)) do
		for _, place in ipairs(Split(part, function(item) return placeOf[item.equipLoc] or item.kind ~= "" and item.kind or "Other" end)) do
			place.section = part.name
			groups[#groups + 1] = place
		end
	end
	return groups
end

-- Pieces of armor that belong together, each set in the order of the character sheet:
-- { { key = "sets", name, items } }. The game knows real sets (item.setID; setName(id) gives the name). Most of what
-- vendors sell isn't one, but shows it by name: Thick Cloth Vest, Thick Cloth Gloves... So items of one material that
-- start with the same words count as a set, if they are for at least three places and close in level. Where a
-- language puts the kind of item first, or writes without spaces, no names match and only real sets are left.
local FEWEST = 3
local MATERIALS = { [1] = true, [2] = true, [3] = true, [4] = true } -- cloth, leather, mail, plate

-- Every beginning of a name that could be a set's: { "Thick Cloth", "Thick" }, the longest first.
local function Beginnings(name)
	name = name:match("^(%S+%s.+) of .+$") or name -- Bandit Gloves of the Owl
	local words, list = {}, {}
	for word in name:gmatch("%S+") do
		words[#words + 1] = word
	end
	for n = math.min(#words - 1, 4), 1, -1 do
		-- One shared word says little, so then only one more may follow. Otherwise up to two: Shoulder Pads.
		if #words - n <= (n == 1 and 1 or 2) then
			list[#list + 1] = { n = n, text = table.concat(words, " ", 1, n) }
		end
	end
	return list
end

local function Places(items)
	local seen, count = {}, 0
	for _, item in ipairs(items) do
		local place = placeRank[item.equipLoc] or item.equipLoc or 0
		if not seen[place] then
			seen[place], count = true, count + 1
		end
	end
	return count
end

function Layout.Sets(items, setName)
	local sets, taken = {}, {}
	local function Add(name, list)
		local set = { key = "sets", name = name, items = {}, level = 0, place = #sets }
		for i, item in ipairs(list) do
			taken[item], set.items[i] = true, item
			set.level = math.max(set.level, item.level or 0)
		end
		set.material = list[1].subclassID or 0
		set.items = Layout.Sort(set.items, "type")
		sets[#sets + 1] = set
	end

	local real, order = {}, {}
	for _, item in ipairs(items) do
		if item.setID and (item.category == "armor" or item.category == "weapons") then
			if not real[item.setID] then
				real[item.setID] = {}
				order[#order + 1] = item.setID
			end
			table.insert(real[item.setID], item)
		end
	end
	for _, id in ipairs(order) do
		local name = Places(real[id]) > 1 and setName(id)
		if name and name ~= "" then
			Add(name, real[id])
		end
	end

	local named, names = {}, {}
	for _, item in ipairs(items) do
		if not taken[item] and item.category == "armor" and MATERIALS[item.subclassID] and partOf[item.equipLoc] == "Armor" then
			for _, start in ipairs(Beginnings(item.name or "")) do
				local key = item.subclassID .. start.text
				if not named[key] then
					named[key] = { n = start.n, text = start.text, place = #names }
					names[#names + 1] = named[key]
				end
				table.insert(named[key], item)
			end
		end
	end
	table.sort(names, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n -- Heavy Weave before Heavy
		end
		return a.place < b.place
	end)
	for _, entry in ipairs(names) do
		local left = {}
		for _, item in ipairs(entry) do
			if not taken[item] then
				left[#left + 1] = item
			end
		end
		left = Layout.Sort(left, "level") -- the highest first
		local reach = entry.n == 1 and 8 or 10
		local from = 1
		for i = 1, #left do
			local after = left[i + 1]
			if not after or (left[from].level or 0) - (after.level or 0) > reach then
				local list = {}
				for j = from, i do
					list[#list + 1] = left[j]
				end
				if Places(list) >= FEWEST then
					Add(entry.text, list)
				end
				from = i + 1
			end
		end
	end

	table.sort(sets, function(a, b)
		if a.material ~= b.material then
			return a.material < b.material
		elseif a.level ~= b.level then
			return a.level > b.level
		end
		return a.place < b.place
	end)
	return sets
end

-- Weapons in one hand, in two hands, ranged ones and the rest.
local function HandOf(item)
	return handOf[item.subclassID] or "Other weapons"
end

function Layout.ByHand(group)
	return Split(group, HandOf)
end

-- The same as sections, with a group in them for each type: One-handed > Axes, Maces...
function Layout.ByHandAndType(group)
	local groups = {}
	for _, hand in ipairs(Layout.ByHand(group)) do
		local types = Split(hand, function(item) return typeOf[item.subclassID] or item.kind ~= "" and item.kind or "Other" end)
		for _, kind in ipairs(types) do
			kind.section = hand.name
			groups[#groups + 1] = kind
		end
	end
	return groups
end

-- Food, drinks, thread, arrows, recipes by profession... A category that has only plain things stays as it is.
function Layout.ByShelf(group)
	local groups = Split(group, function(item) return item.shelf or "Other" end)
	if #groups == 1 and groups[1].name == "Other" then
		return { group }
	end
	return groups
end

-- The same for "All", where small headings would be too many: only food, drinks and alcohol stand alone.
function Layout.ByMeal(group)
	return Split(group, function(item) return MEALS[item.meal] and item.shelf or group.name end)
end

-- Flows groups into pages of `metrics.height`, with `metrics.gap` between one row of groups and the next heading.
-- Groups that fit on one line stand side by side, each under its own heading, as long as there is room for the
-- items and for the heading. Any other group starts at the left, and goes on below or on the next page.
-- Groups with the same `section` stand together under a heading of their own, which starts a new row.
--   metrics.snap                 groups start at every so many columns, so that rows line up
--   metrics.headingWidth(group)  how wide its heading is
--   metrics.header, .label       room for a heading, and for the heading of a group in a section
--   metrics.reserve              what the page number takes from the top right corner
-- Returns pages = { { headers = { { name, count, x, y, width, label, section } }, lines = { { slot, ... } } } } and a flat
-- list of slots = { item, page, line, col, x, y, n }. A line can have empty columns between two groups.
function Layout.Paginate(groups, metrics)
	local pages, slots = {}, {}
	local columns, cellWidth, snap = metrics.columns, metrics.cellWidth, metrics.snap or 1
	local room = metrics.height + 0.5 -- the client can report a frame a hair smaller than it was made
	local page, y, section
	local row -- the last row, while it still takes groups: { y, col = the next free column }

	local function NewPage()
		page = { headers = {}, lines = {} }
		pages[#pages + 1] = page
		y, row, section = 0, nil, nil
	end
	NewPage()

	local function AddHeader(name, count, col, span, top, label)
		page.headers[#page.headers + 1] = {
			name = name, count = count, x = (col - 1) * cellWidth, y = top,
			width = math.min(span, columns - col + 1) * cellWidth, label = label,
		}
	end

	-- Puts items from `index` on into the line that is number `n` on the page. Returns the first one left over.
	local function FillLine(group, index, n, col, top)
		local line = page.lines[n] or {}
		page.lines[n] = line
		while group.items[index] and col <= columns do
			local slot = {
				item = group.items[index], page = #pages, line = n, col = col,
				x = (col - 1) * cellWidth, y = top, n = #slots + 1, group = group,
			}
			line[#line + 1] = slot
			slots[slot.n] = slot
			index, col = index + 1, col + 1
		end
		return index
	end

	local counts = {}
	for _, group in ipairs(groups) do
		if group.section then
			counts[group.section] = (counts[group.section] or 0) + #group.items
		end
	end

	for _, group in ipairs(groups) do
		local index, count = 1, #group.items
		local total = group.count or count -- what the heading says
		local label = group.section ~= nil
		local header = label and metrics.label or metrics.header
		local heading = metrics.headingWidth and metrics.headingWidth(group) or 0
		while index <= count do
			local left = count - index + 1
			local span = math.max(left, math.ceil(heading / cellWidth)) -- columns it needs on one line
			local wide = math.ceil(span / snap) * snap
			local fits = row and group.section == section and row.col + span - 1 <= columns
				and (row.y > 0 or (row.col - 1) * cellWidth + heading <= columns * cellWidth - (metrics.reserve or 0))
			if fits then
				AddHeader(group.name, total, row.col, wide, row.y, label)
				index = FillLine(group, index, #page.lines, row.col, row.y + header)
				row.col = row.col + wide
			else
				if y > 0 then
					y = y + (metrics.gap or 0)
				end
				-- A heading needs room for at least one line under it.
				local above = header + (label and group.section ~= section and metrics.header or 0)
				if y > 0 and y + above + metrics.cellHeight > room then
					NewPage()
				end
				if label and group.section ~= section then
					AddHeader(group.section, counts[group.section], 1, columns, y)
					page.headers[#page.headers].section = true
					y = y + metrics.header
				end
				section = group.section
				row = left <= columns and { y = y, col = 1 + wide } or nil
				AddHeader(group.name, total, 1, wide, y, label)
				y = y + header
				-- Every page takes at least one line, however low it is, or this would never end.
				while index <= count and (y + metrics.cellHeight <= room or #page.lines == 0) do
					index = FillLine(group, index, #page.lines + 1, 1, y)
					y = y + metrics.cellHeight
				end
				if index <= count then
					NewPage()
				end
			end
		end
	end
	return pages, slots
end

-- The slot of a line that is nearest to a column; the left one of two.
local function Nearest(line, col)
	local best
	for _, slot in ipairs(line or {}) do
		if not best or math.abs(slot.col - col) < math.abs(best.col - col) then
			best = slot
		end
	end
	return best
end

-- The first slot of the next or previous page, for a quick way through many. nil at either end.
function Layout.Turn(pages, page, key)
	local there = pages[page + (key == "NEXTPAGE" and 1 or -1)]
	return there and there.lines[1] and there.lines[1][1]
end

function Layout.HasHeadings(slots)
	return slots[1] ~= nil and slots[#slots].group ~= slots[1].group
end

-- Adds what the right stick does to a list of button hints.
function Layout.AddJumpHints(list, pages, slots)
	if #pages > 1 then
		list[#list + 1] = { "STICKPAGE", "Page" }
	end
	if Layout.HasHeadings(slots) then
		list[#list + 1] = { "STICK", "Heading" }
	end
end

-- True when there is more than one page or heading.
function Layout.HasJumps(pages, slots)
	return #pages > 1 or Layout.HasHeadings(slots)
end

-- Where the right stick goes from `slot`: NEXTPAGE and PREVPAGE turn the page. NEXT goes to the next heading, or where there
-- is none left to the next page. PREV goes back to the start of this one, and from there to the one before.
function Layout.Jump(pages, slots, slot, key)
	if key == "NEXTPAGE" or key == "PREVPAGE" then
		return Layout.Turn(pages, slot.page, key)
	elseif key == "NEXT" then
		for n = slot.n + 1, #slots do
			if slots[n].group ~= slot.group then
				return slots[n]
			end
		end
		return Layout.Turn(pages, slot.page, "NEXTPAGE")
	end
	local n = slot.n
	if n > 1 and slots[n - 1].group ~= slot.group then
		n = n - 1
	end
	while n > 1 and slots[n - 1].group == slots[n].group do
		n = n - 1
	end
	return slots[n]
end

-- Where a D-pad press goes from `slot`: another slot, "side" for the category column, or nil to stay.
-- Up and down roll over to the neighbouring page.
function Layout.Move(pages, slots, slot, key)
	if key == "RIGHT" then
		return slots[slot.n + 1]
	elseif key == "LEFT" then
		return slot.col == 1 and "side" or slots[slot.n - 1]
	end
	local lines = pages[slot.page].lines
	if key == "DOWN" then
		return Nearest(lines[slot.line + 1] or (pages[slot.page + 1] and pages[slot.page + 1].lines[1]), slot.col)
	elseif key == "UP" then
		local before = pages[slot.page - 1]
		return Nearest(lines[slot.line - 1] or (before and before.lines[#before.lines]), slot.col)
	end
end
