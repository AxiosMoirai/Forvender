-- Pure logic, no game calls: which category an item is in, how tiles flow onto pages, and where the
-- D-pad goes next.
local ADDON, ns = ...

local Layout = {}
ns.Layout = Layout

-- In display order. `classes` are item class ids (Enum.ItemClass); "other" takes what is left.
Layout.CATEGORIES = {
	{ key = "use", name = "Use", icon = "Interface\\Icons\\INV_Potion_54", classes = { 0 } },
	{ key = "weapons", name = "Weapons", icon = "Interface\\Icons\\INV_Sword_04", classes = { 2 } },
	{ key = "armor", name = "Armor", icon = "Interface\\Icons\\INV_Chest_Chain", classes = { 4 } }, -- rings, necks and trinkets too
	{ key = "ammo", name = "Ammo", icon = "Interface\\Icons\\INV_Ammo_Arrow_02", classes = { 6, 11 } },
	{ key = "goods", name = "Trade Goods", icon = "Interface\\Icons\\INV_Fabric_Linen_01", classes = { 3, 5, 7 } },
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

function Layout.CategoryOf(classID, isJunk)
	if isJunk then
		return "junk"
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

-- The order of weapons when sorting by type. `types` are weapon subclass ids (Enum.ItemWeaponSubclass), so this
-- works in every language. Any other weapon, such as a fishing pole, comes last.
local HANDS = {
	{ name = "One-handed weapons", types = { 0, 4, 7, 15, 13, 9, 11, 12 } }, -- axes, maces, swords, daggers, fist weapons
	{ name = "Two-handed weapons", types = { 1, 5, 8, 6, 10 } }, -- axes, maces, swords, polearms, staves
	{ name = "Ranged weapons", types = { 2, 18, 3, 16, 19 } }, -- bows, crossbows, guns, thrown, wands
}
local handOf, weaponRank = {}, {}
for i, hand in ipairs(HANDS) do
	for j, subclass in ipairs(hand.types) do
		handOf[subclass], weaponRank[subclass] = hand.name, i * 100 + j
	end
end

-- Things you wear or wield come first, then the game's own order of classes.
local CLASS_RANK = { [2] = -2, [4] = -1 }
local KEYS = { -- what each sort order compares, first to last
	type = { "rank", "subrank", "bodySlot", "-level", "name" },
	name = { "name" },
	level = { "-level", "name" },
	price = { "price", "name" },
	quality = { "-quality", "name" },
}

-- A sorted copy. "vendor" keeps the order the items came in.
function Layout.Sort(items, order)
	local list = {}
	for i, item in ipairs(items) do
		list[i] = item
		item.place, item.rank = i, CLASS_RANK[item.classID] or item.classID or 99
		-- Rings, necks and trinkets are armor of type 0; they go after cloth, leather and the rest.
		item.subrank = item.classID == 4 and item.subclassID == 0 and 99 or item.subclassID or 0
		item.bodySlot = item.equipLoc
		if item.classID == 2 then
			item.subrank = weaponRank[item.subclassID] or 1000 + (item.subclassID or 0)
			item.bodySlot = nil -- main hand, off hand or either: all one type
		end
	end
	local keys = KEYS[order]
	if keys then
		table.sort(list, function(a, b)
			for _, key in ipairs(keys) do
				local down = key:sub(1, 1) == "-"
				local field = down and key:sub(2) or key
				local x, y = a[field] or 0, b[field] or 0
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

-- A group for each kind: One-Handed Swords, Daggers, Mail...
function Layout.ByKind(group)
	return Split(group, function(item) return item.kind ~= "" and item.kind or group.name end)
end

-- Weapons in one hand, in two hands, ranged ones and the rest.
function Layout.ByHand(group)
	return Split(group, function(item) return handOf[item.subclassID] or "Other weapons" end)
end

-- Flows groups into pages of `metrics.height`, with `metrics.gap` between one group and the next heading. Each group starts on a new line under its heading.
-- Returns pages = { { headers = { { name, count, y } }, lines = { { slot, ... } } } } and a flat list
-- of slots = { item, page, line, col, x, y, n }.
function Layout.Paginate(groups, metrics)
	local pages, slots = {}, {}
	local page, y

	local function NewPage()
		page = { headers = {}, lines = {} }
		pages[#pages + 1] = page
		y = 0
	end
	NewPage()

	for _, group in ipairs(groups) do
		local index = 1
		while index <= #group.items do
			if y > 0 then
				y = y + (metrics.gap or 0)
			end
			-- A heading needs room for at least one line under it.
			if y > 0 and y + metrics.header + metrics.cellHeight > metrics.height then
				NewPage()
			end
			page.headers[#page.headers + 1] = { name = group.name, count = #group.items, y = y }
			y = y + metrics.header
			while index <= #group.items and y + metrics.cellHeight <= metrics.height do
				local line = {}
				page.lines[#page.lines + 1] = line
				for col = 1, metrics.columns do
					local item = group.items[index]
					if not item then
						break
					end
					local slot = {
						item = item, page = #pages, line = #page.lines, col = col,
						x = (col - 1) * metrics.cellWidth, y = y, n = #slots + 1,
					}
					line[col] = slot
					slots[slot.n] = slot
					index = index + 1
				end
				y = y + metrics.cellHeight
			end
			if index <= #group.items then
				NewPage()
			end
		end
	end
	return pages, slots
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
	local line
	if key == "DOWN" then
		line = lines[slot.line + 1] or (pages[slot.page + 1] and pages[slot.page + 1].lines[1])
	elseif key == "UP" then
		local before = pages[slot.page - 1]
		line = lines[slot.line - 1] or (before and before.lines[#before.lines])
	end
	return line and line[math.min(slot.col, #line)]
end
