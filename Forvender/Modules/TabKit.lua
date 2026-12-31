-- Pieces shared by the Service, Junk and History tabs: a button that can hold the controller focus, and a
-- grid of item tiles that comes in pages.
local ADDON, ns = ...

local UI, Theme = ns.UI, ns.Theme

local Kit = {}
ns.TabKit = Kit

Kit.UNKNOWN_ICON = 134400 -- the question mark

-- A focus ring around `frame`. Show and hide it with SetShown.
function Kit.Ring(frame, thickness)
	local ring = CreateFrame("Frame", nil, frame)
	ring:SetPoint("TOPLEFT", -2, 2)
	ring:SetPoint("BOTTOMRIGHT", 2, -2)
	UI.Outline(ring, thickness or 2, "focus", "OVERLAY")
	ring:Hide()
	ns.window:HideWhenCovered(ring)
	return ring
end

function Kit.QualityColor(quality)
	local color = quality and ITEM_QUALITY_COLORS[quality]
	if color then
		return color.r, color.g, color.b
	end
	return Theme:Get("text")
end

-- A wide button: name on the left, value on the right, a note under the name when it is tall enough.
function Kit.Button(parent, width, height, onEnter, onClick)
	local button = UI.Panel(parent, "panel", "border", "Button")
	button:SetSize(width, height)
	button.name = UI.Text(button, 16, "text")
	button.value = UI.Text(button, 15, "text")
	button.value:SetPoint("RIGHT", -10, 0)
	button.note = UI.Text(button, 12, "dim")
	button.note:SetPoint("BOTTOMLEFT", 10, 7)
	button.note:SetJustifyH("LEFT")
	button.note:SetWordWrap(false)
	button.ring = Kit.Ring(button)
	button:SetScript("OnEnter", function()
		if not ns.Input:MouseIsResting() then
			onEnter()
		end
	end)
	button:SetScript("OnClick", onClick)
	function button:Set(name, value, note, enabled, focused)
		self.name:ClearAllPoints()
		if note and note ~= "" then
			self.name:SetPoint("TOPLEFT", 10, -7)
		else
			self.name:SetPoint("LEFT", 10, 0)
		end
		self.name:SetText(name)
		self.name:SetThemeColor(not enabled and "dim" or focused and "accent" or "text")
		self.value:SetText(value or "")
		self.value:SetThemeColor(enabled and "text" or "dim")
		self.note:SetWidth(width - 26 - self.value:GetStringWidth())
		self.note:SetText(note or "")
		self.ring:SetShown(focused)
	end
	return button
end

---------------------------------------------------------------------------------------------------------------
-- Grid
---------------------------------------------------------------------------------------------------------------

local TILE, CELL_HEIGHT = 54, 78

local function PageNote(at, count)
	return count > 1 and ("Page %d of %d"):format(at, count) or ""
end

-- parent: the frame to fill, width and height given. on.focus(item) when the focus moves, on.activate(item)
-- on a click, on.draw(tile, item) for what is special about a tile (its label under the picture, mostly).
function Kit.Grid(parent, width, height, on)
	local grid = { pages = {}, slots = {}, page = 1, active = true }
	local columns = math.floor(width / 66)
	local cellWidth = width / columns
	local tiles, headers = {}, {}
	grid.columns = columns

	grid.pageText = UI.PageText(parent, 13)
	grid.pageText:SetPoint("TOPRIGHT", -4, -4)
	grid.empty = UI.Text(parent, 17, "dim")
	grid.empty:SetPoint("CENTER")
	grid.empty:SetWidth(width - 40)

	local function Tile(i)
		local tile = tiles[i]
		if tile then
			return tile
		end
		tile = UI.Panel(parent, "panel", "border", "Button")
		tile:SetSize(TILE, TILE)
		tile:RegisterForClicks("LeftButtonUp")
		tile.icon = tile:CreateTexture(nil, "ARTWORK")
		tile.icon:SetPoint("TOPLEFT", 2, -2)
		tile.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		tile.rarity = tile:CreateTexture(nil, "OVERLAY")
		tile.rarity:SetPoint("BOTTOMLEFT", 2, 2)
		tile.rarity:SetPoint("BOTTOMRIGHT", -2, 2)
		tile.rarity:SetHeight(3)
		tile.count = tile:CreateFontString(nil, "OVERLAY")
		tile.count:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
		tile.count:SetPoint("BOTTOMRIGHT", -4, 6)
		tile.star = ns.Favorites:Star(tile, tile.icon)
		tile.label = UI.Text(tile, 13, "text")
		tile.label:SetPoint("TOP", tile, "BOTTOM", 0, -4)
		tile.ring = Kit.Ring(tile, 3)
		tile:SetScript("OnEnter", function(self)
			if self.slot and not ns.Input:MouseIsResting() then
				grid:Focus(self.slot)
			end
		end)
		tile:SetScript("OnClick", function(self)
			if self.slot then
				grid:Focus(self.slot)
				on.activate(self.slot.item)
			end
		end)
		tiles[i] = tile
		return tile
	end

	function grid:Draw()
		local shown = 0
		for _, slot in ipairs(self.slots) do
			if slot.page == self.page then
				shown = shown + 1
				local tile, item = Tile(shown), slot.item
				tile.slot = slot
				tile:ClearAllPoints()
				tile:SetPoint("TOPLEFT", slot.x + (cellWidth - TILE) / 2, -slot.y - 4)
				tile.icon:SetTexture(item.icon or Kit.UNKNOWN_ICON)
				tile.icon:SetDesaturated(false)
				tile.icon:SetVertexColor(1, 1, 1)
				local r, g, b = Kit.QualityColor(item.quality)
				tile.rarity:SetColorTexture(r, g, b, 0.9)
				tile.count:SetText(item.count and item.count > 1 and item.count or "")
				tile.star:SetShown(item.source == "sell" and ns.Favorites:Is(item.itemID) == true)
				tile.label:SetText("")
				tile.label:SetThemeColor("text")
				on.draw(tile, item)
				tile.ring:SetShown(self.active and slot == self.focus)
				tile:Show()
			end
		end
		for i = shown + 1, #tiles do
			tiles[i]:Hide()
			tiles[i].slot = nil
		end
		local list = self.pages[self.page] and #self.slots > 0 and self.pages[self.page].headers or {}
		UI.DrawHeadings(parent, headers, list)
		self.pageText:SetPages(self.page, #self.pages)
	end

	-- groups: { { name, items } }. Items need a `key` that stays the same between calls, so the focus can
	-- stay on its item, or go to the one that took its place.
	function grid:SetGroups(groups, emptyText)
		local old, place = self.focus and self.focus.item.key, self.focus and self.focus.n or 1
		local filled = {}
		for _, group in ipairs(groups) do
			if #group.items > 0 then
				filled[#filled + 1] = group
			end
		end
		self.pages, self.slots = UI.Paginate(filled, {
			columns = columns, cellWidth = cellWidth, height = height, snap = 2, cellHeight = CELL_HEIGHT,
		}, function(count) return PageNote(count, count) end)
		self.focus = nil
		for _, slot in ipairs(self.slots) do
			if slot.item.key == old then
				self.focus = slot
			end
		end
		self.focus = self.focus or self.slots[math.min(place, #self.slots)]
		self.page = self.focus and self.focus.page or 1
		self.empty:SetText(#self.slots == 0 and emptyText or "")
		self:Draw()
	end

	function grid:Focus(slot)
		self.focus, self.page, self.active = slot, slot.page, true
		self:Draw()
		on.focus(slot.item)
	end

	function grid:SetActive(active)
		self.active = active and self.focus ~= nil
		self:Draw()
	end

	function grid:Item()
		return self.active and self.focus and self.focus.item or nil
	end

	-- The focused tile, for the docked tooltip.
	function grid:Owner()
		for _, tile in ipairs(tiles) do
			if self.focus and tile.slot == self.focus then
				return tile
			end
		end
	end

	-- Moves the focus. Returns false when there is nothing further that way inside the grid.
	function grid:Move(key)
		local target = self.focus and ns.Layout.Move(self.pages, self.slots, self.focus, key)
		if not target or target == "side" then
			return false
		end
		self:Focus(target)
		return true
	end

	function grid:UsesStick()
		return ns.Layout.HasJumps(self.pages, self.slots)
	end

	function grid:AddHint(list)
		ns.Layout.AddJumpHints(list, self.pages, self.slots)
	end

	function grid:Jump(key)
		local slot = self.focus and ns.Layout.Jump(self.pages, self.slots, self.focus, key)
		if slot then
			self:Focus(slot)
		end
	end

	parent:EnableMouseWheel(true)
	parent:SetScript("OnMouseWheel", function(_, delta)
		local page = grid.pages[grid.page - delta]
		if page and page.lines[1] then
			grid:Focus(page.lines[1][1])
		end
	end)

	return grid
end

---------------------------------------------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------------------------------------------

local GAP = 8

-- Pages of cards for things that need more words than a tile: a picture, a title with a value on the right,
-- and a note with a small word on the right. on.draw(card, entry) fills one, on.focus(entry) and
-- on.activate(entry) as for the grid.
function Kit.Cards(parent, columns, rows, on)
	local cards = { list = {}, focus = 1 }
	local perPage = columns * rows
	local frames = {}

	cards.pageText = UI.PageText(parent, 13)
	cards.empty = UI.Text(parent, 17, "dim")
	cards.empty:SetPoint("CENTER")
	cards.empty:SetWidth(parent:GetWidth() - 40)

	local function PageOf(i)
		return math.floor((i - 1) / perPage) + 1
	end

	local width = (parent:GetWidth() - GAP * (columns - 1)) / columns
	local height = (parent:GetHeight() - GAP * (rows - 1)) / rows
	for i = 1, perPage do
		local card = UI.Panel(parent, "panel", "border", "Button")
		card:SetSize(width, height)
		card:SetPoint("TOPLEFT", ((i - 1) % columns) * (width + GAP), -math.floor((i - 1) / columns) * (height + GAP))
		card.icon = card:CreateTexture(nil, "ARTWORK")
		card.icon:SetSize(40, 40)
		card.icon:SetPoint("LEFT", 9, 0)
		card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		card.value = UI.Text(card, 15, "text")
		card.value:SetPoint("TOPRIGHT", -10, -9)
		card.word = UI.Text(card, 13, "dim")
		card.word:SetPoint("BOTTOMRIGHT", -10, 9)
		card.title = UI.Text(card, 16, "text")
		card.title:SetPoint("TOPLEFT", 58, -9)
		card.note = UI.Text(card, 13, "dim")
		card.note:SetPoint("BOTTOMLEFT", 58, 9)
		for _, text in ipairs({ card.title, card.note }) do
			text:SetJustifyH("LEFT")
			text:SetWordWrap(false)
		end
		card.ring = Kit.Ring(card)
		card:SetScript("OnEnter", function(self)
			if not ns.Input:MouseIsResting() then
				cards:Focus(self.place)
			end
		end)
		card:SetScript("OnClick", function(self)
			cards:Focus(self.place)
			if on.activate then
				on.activate(self.entry)
			end
		end)
		frames[i] = card
	end

	function cards:Draw()
		local page = PageOf(self.focus)
		for i, card in ipairs(frames) do
			card.place = (page - 1) * perPage + i
			card.entry = self.list[card.place]
			if card.entry then
				card.title:SetThemeColor("text")
				card.value:SetThemeColor("text")
				on.draw(card, card.entry)
				-- The left texts end where the right ones begin.
				card.title:SetWidth(math.max(width - 78 - card.value:GetStringWidth(), 40))
				card.note:SetWidth(math.max(width - 78 - card.word:GetStringWidth(), 40))
				card.ring:SetShown(card.place == self.focus)
				card:Show()
			else
				card:Hide()
			end
		end
		self.pageText:SetPages(page, math.max(PageOf(#self.list), 1))
	end

	function cards:SetList(list, emptyText)
		self.list = list
		self.focus = math.max(math.min(self.focus, #list), 1)
		self.empty:SetText(#list == 0 and emptyText or "")
		self:Draw()
	end

	function cards:Focus(i)
		self.focus = i
		self:Draw()
		on.focus(self.list[i])
	end

	function cards:Item()
		return self.list[self.focus]
	end

	function cards:Owner()
		return frames[(self.focus - 1) % perPage + 1]
	end

	function cards:Move(key)
		local step = key == "LEFT" and -1 or key == "RIGHT" and 1 or key == "UP" and -columns or columns
		local target = self.focus + step
		if key == "DOWN" and target > #self.list and PageOf(#self.list) > PageOf(self.focus) then
			target = #self.list -- the last page may be short
		end
		if self.list[target] then
			self:Focus(target)
			return true
		end
		return false
	end

	function cards:AddHint(list)
		if self:UsesStick() then
			list[#list + 1] = { "STICKPAGE", "Page" }
		end
	end

	function cards:UsesStick()
		return #self.list > perPage
	end

	-- No headings here, so every way turns the page.
	function cards:Jump(key)
		local first = (PageOf(self.focus) - ((key == "NEXT" or key == "NEXTPAGE") and 0 or 2)) * perPage + 1
		if self.list[first] then
			self:Focus(first)
		end
	end

	parent:EnableMouseWheel(true)
	parent:SetScript("OnMouseWheel", function(_, delta)
		local first = (PageOf(cards.focus) - 1 - delta) * perPage + 1
		if cards.list[first] then
			cards:Focus(first)
		end
	end)

	return cards
end

-- A face where the client knows one: the vendor in front of you, or anyone whose looks were written down.
-- A portrait is drawn anew each time it is set, so it is only set when it changes. false when there is none.
function Kit.Portrait(texture, key, display, isHere)
	if texture.faceOf == key then
		return true
	end
	if isHere then
		SetPortraitTexture(texture, "npc")
	elseif display then
		SetPortraitTextureFromCreatureDisplayID(texture, display)
	else
		return false
	end
	texture:SetTexCoord(0, 1, 0, 1)
	texture.faceOf = key
	return true
end

-- An ordinary icon, also on a texture that held a portrait.
function Kit.Icon(texture, icon)
	texture.faceOf = nil
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	texture:SetTexture(icon or Kit.UNKNOWN_ICON)
end

-- The client can hand addons a value they may show but not compare or save. nil for those.
function Kit.Plain(value)
	if issecretvalue and issecretvalue(value) then
		return nil
	end
	return value
end
