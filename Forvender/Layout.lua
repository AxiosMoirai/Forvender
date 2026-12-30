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
				x = (col - 1) * cellWidth, y = top, n = #slots + 1,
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
				if y > 0 and y + above + metrics.cellHeight > metrics.height then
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
				while index <= count and y + metrics.cellHeight <= metrics.height do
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
