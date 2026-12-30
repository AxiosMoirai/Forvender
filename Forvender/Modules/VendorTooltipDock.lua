-- Docked vendor tooltips for World of Warcraft: Forever (interface 16001 / 16002).
--
-- Keeps GameTooltip, and the "Equipped" comparison tooltips beside it, attached
-- to the side of a window and never on top of it.
--
-- One self-contained file. It does nothing until Attach is called, so any addon
-- can include it. The standalone addon attaches it to Blizzard's MerchantFrame.
--
--   VendorTooltipDock:Attach(frame, { side = "AUTO"|"LEFT"|"RIGHT", gap = n,
--                                     insets = { left = n, right = n },
--                                     limits = { left = n, right = n },
--                                     compare = true|false })   call again to change
--                                     insets and limits are in the frame's units: how far to stay
--                                     off its edge, and how much room there is from there on
--   VendorTooltipDock:Detach(frame)
--   VendorTooltipDock:ShowMerchantItem(owner, merchantIndex)
--   VendorTooltipDock:ShowBuybackItem(owner, buybackIndex)
--   VendorTooltipDock:ShowBagItem(owner, bag, slot)
--   VendorTooltipDock:ShowHyperlink(owner, link)
--   VendorTooltipDock:ShowWorn(owner, slot1, slot2)   only what the player wears in
--                                      those inventory slots, marked "Equipped"
--   VendorTooltipDock:Hide(owner)      ignored unless owner's tooltip is the current one
--   VendorTooltipDock:Refresh()        after moving or resizing the window
--   VendorTooltipDock:SetSide(side), VendorTooltipDock:SetGap(gap)   defaults
--
-- owner is any frame inside an attached frame (or that frame itself). The Show
-- calls add equipped-item comparisons (unless compare = false) and return false if there was no item.
-- Any plain GameTooltip:SetOwner(child, ...) inside an attached frame docks too.

if VendorTooltipDock then return end -- another addon already brought it along

local Dock = {}
VendorTooltipDock = Dock

local SCREEN_MARGIN = 4      -- UI units kept free at the screen edges
local MIN_SCALE = 0.65       -- below this, drop a comparison instead of shrinking more
local FLOOR_SCALE = 0.4      -- never smaller than this
local HEADER = 25            -- "Equipped" tab above comparisons; matches Blizzard's top clamp inset

local docks = {}             -- [frame] = options
local defaults = { side = "AUTO", gap = 6, compare = true }
local active                 -- frame the visible tooltip is docked to
local current                -- { owner, getter, ... } we were last asked to show
local worn                   -- { owner, frame, slot1, slot2 } while worn items are asked for
                             -- .taken = Blizzard's comparison is using those tooltips
local interrupted            -- someone else used GameTooltip while `current` was set
local ownCall                -- true while we call SetOwner ourselves
local hooked
local factors = {}           -- [tooltip] = shrink factor currently applied
local baseScale = {}         -- [tooltip] = its scale before we shrank it

---------------------------------------------------------------------------
-- Placement maths. Pure function, no game calls. All values in UIParent units.
--   dock  = { l, r, t }        window edges, insets already added
--           limitL, limitR     most room to use on that side, optional
--   sizes = { {w,h,header}, }  main tooltip first, then comparisons
-- Returns { scale, count, fits, [i] = { side, x, top } }
--   x = distance from the window edge to the near edge of tooltip i.
---------------------------------------------------------------------------
function Dock.Plan(screenW, screenH, dock, sizes, side, gap)
	local room = {
		LEFT = math.min(dock.l - SCREEN_MARGIN, dock.limitL or math.huge) - gap,
		RIGHT = math.min(screenW - dock.r - SCREEN_MARGIN, dock.limitR or math.huge) - gap,
	}
	if side ~= "LEFT" and side ~= "RIGHT" then
		side = room.LEFT > room.RIGHT and "LEFT" or "RIGHT"
	end
	local other = side == "LEFT" and "RIGHT" or "LEFT"

	-- Best first: everything on the wanted side, then comparisons across the
	-- window, then the same two flipped.
	local arrangements = {
		{ main = side, compare = side }, { main = side, compare = other },
		{ main = other, compare = other }, { main = other, compare = side },
	}

	local best, bestScale, count
	for n = #sizes, 1, -1 do
		best, bestScale, count = nil, -math.huge, n
		for _, arr in ipairs(arrangements) do
			local used = { LEFT = 0, RIGHT = 0 }
			local scale = 1
			for i = 1, n do
				local s = i == 1 and arr.main or arr.compare
				used[s] = used[s] + sizes[i].w
				scale = math.min(scale, (screenH - 2 * SCREEN_MARGIN) / (sizes[i].h + sizes[i].header))
			end
			for s, w in pairs(used) do
				if w > 0 then scale = math.min(scale, room[s] / w) end
			end
			if scale > bestScale then best, bestScale = arr, scale end
			if scale >= 1 then break end
		end
		if bestScale >= MIN_SCALE then break end
	end

	local scale = math.max(bestScale, FLOOR_SCALE)
	local plan = { scale = scale, count = count, fits = bestScale >= FLOOR_SCALE }
	local offset = { LEFT = gap, RIGHT = gap }
	for i = 1, count do
		local s = i == 1 and best.main or best.compare
		local size = sizes[i]
		-- Line up with the top of the window; slide up when the bottom would
		-- leave the screen.
		local top = math.min(dock.t, screenH - SCREEN_MARGIN - size.header * scale)
		top = math.max(top, SCREEN_MARGIN + size.h * scale)
		plan[i] = { side = s, x = offset[s], top = top }
		offset[s] = offset[s] + size.w * scale
	end
	return plan
end

---------------------------------------------------------------------------
-- Reading and placing frames
---------------------------------------------------------------------------
-- The client can hand addons "secret" numbers that error on any arithmetic.
local function Num(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return type(value) == "number" and value or nil
end

local function ScaleToUI(frame)
	local a, b = Num(frame:GetEffectiveScale()), Num(UIParent:GetEffectiveScale())
	return a and b and b > 0 and a / b or nil
end

local function SetFactor(tip, factor)
	if (factors[tip] or 1) == factor then return end
	if not factors[tip] then baseScale[tip] = tip:GetScale() end
	tip:SetScale(baseScale[tip] * factor)
	factors[tip] = factor ~= 1 and factor or nil
end

local function ShoppingTips()
	return GameTooltip.shoppingTooltips or { ShoppingTooltip1, ShoppingTooltip2 }
end

-- True while the comparison tooltips are showing the worn items for us.
local function WornLive()
	return worn and not worn.taken
end

local function RestoreScales()
	for tip in pairs(factors) do
		if tip == GameTooltip or not WornLive() then
			tip:SetScale(baseScale[tip])
			factors[tip] = nil
		end
	end
end

-- True while Blizzard's comparison code holds the comparison tooltips.
local function ComparisonBusy()
	local tip = TooltipComparisonManager and TooltipComparisonManager.tooltip
	return tip and tip.shoppingTooltips and tip.shoppingTooltips[1] == ShoppingTips()[1]
end

local function Option(frame, key)
	local value = docks[frame][key]
	if value == nil then return defaults[key] end
	return value
end

local function Measure(tip, header)
	local s = ScaleToUI(tip)
	local w, h = Num(tip:GetWidth()), Num(tip:GetHeight())
	if not (s and w and h) then return nil end
	s = s / (factors[tip] or 1)
	return { w = w * s, h = h * s, header = header * s }
end

-- Used only if the client refuses to tell us sizes: keep the tooltip off the
-- window by anchoring alone.
local function PlaceBlind(frame, tips)
	local left = Option(frame, "side") == "LEFT"
	local insets = docks[frame].insets or {}
	local previous, gap = frame, Option(frame, "gap") + ((left and insets.left or insets.right) or 0)
	for _, tip in ipairs(tips) do
		tip:ClearAllPoints()
		if left then
			tip:SetPoint("TOPRIGHT", previous, "TOPLEFT", -gap, 0)
		else
			tip:SetPoint("TOPLEFT", previous, "TOPRIGHT", gap, 0)
		end
		previous, gap = tip, 0
	end
end

local inLayout
local function Layout()
	local frame = active or WornLive() and worn.frame
	if inLayout or not frame or not frame:IsVisible() then return end
	inLayout = true

	local tips, sizes = {}, {}
	if active then
		tips[1], sizes[1] = GameTooltip, Measure(GameTooltip, HEADER)
	end
	for _, tip in ipairs(ShoppingTips()) do
		if tip:IsShown() then
			tips[#tips + 1] = tip
			sizes[#tips] = Measure(tip, HEADER)
		end
	end

	if #tips == 0 then
		inLayout = false
		return
	end

	local s = ScaleToUI(frame)
	local l, r, t = Num(frame:GetLeft()), Num(frame:GetRight()), Num(frame:GetTop())
	local screenW, screenH = Num(UIParent:GetWidth()), Num(UIParent:GetHeight())
	local measured = s and l and r and t and screenW and screenH
	for i = 1, #tips do measured = measured and sizes[i] end

	if not measured then
		PlaceBlind(frame, tips)
		Dock.lastPlan = nil
		inLayout = false
		return
	end

	local insets = docks[frame].insets or {}
	local insetL, insetR = (insets.left or 0) * s, (insets.right or 0) * s
	local windowTop = t * s
	local limits = docks[frame].limits or {}
	local plan = Dock.Plan(screenW, screenH,
		{ l = l * s - insetL, r = r * s + insetR, t = windowTop,
			limitL = limits.left and limits.left * s, limitR = limits.right and limits.right * s },
		sizes, Option(frame, "side"), Option(frame, "gap"))
	Dock.lastPlan = plan

	for i, tip in ipairs(tips) do
		local spot = plan[i]
		if spot then
			SetFactor(tip, plan.scale)
			local tipScale = ScaleToUI(tip) or 1
			local y = (spot.top - windowTop) / tipScale
			tip:ClearAllPoints()
			if spot.side == "LEFT" then
				tip:SetPoint("TOPRIGHT", frame, "TOPLEFT", -(spot.x + insetL) / tipScale, y)
			else
				tip:SetPoint("TOPLEFT", frame, "TOPRIGHT", (spot.x + insetR) / tipScale, y)
			end
		else
			tip:Hide() -- no room even when shrunk
		end
	end
	inLayout = false
end

---------------------------------------------------------------------------
-- Following GameTooltip
---------------------------------------------------------------------------
local function FindDock(owner)
	local depth = 0
	while owner and depth < 30 do
		if issecretvalue and issecretvalue(owner) then return nil end
		if docks[owner] then return owner end
		if owner.IsForbidden and owner:IsForbidden() then return nil end
		owner = owner.GetParent and owner:GetParent()
		depth = depth + 1
	end
end

local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function(self)
	self:Hide()
	if worn and (worn.taken or worn.stale) and not ComparisonBusy() then
		-- Blizzard's comparison is gone, or the item text arrived late.
		if worn.owner:IsVisible() then
			Dock:ShowWorn(worn.owner, worn.slot1, worn.slot2)
		else
			Dock:Hide()
		end
	elseif interrupted and current and not GameTooltip:IsShown() then
		-- The other tooltip is gone, bring back the focused item's.
		interrupted = nil
		if current.owner:IsVisible() then
			Dock:Show(current.owner, current.getter, unpack(current, 1, current.n))
		else
			current = nil
		end
	else
		Layout() -- sizes are final one frame after the text was set
	end
end)

local function TakeOver(owner, frame)
	ownCall = true
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	ownCall = nil
	active = frame
	Layout()
	ticker:Show()
end

local function InstallHooks()
	if hooked then return end
	hooked = true

	hooksecurefunc(GameTooltip, "SetOwner", function(_, owner)
		if ownCall then return end
		interrupted = current and true or nil
		active = nil
		RestoreScales()
		local frame = FindDock(owner)
		if frame then
			TakeOver(owner, frame)
		elseif worn then
			ticker:Show()
		end
	end)

	GameTooltip:HookScript("OnHide", function()
		if ownCall then return end
		active = nil
		RestoreScales()
		if interrupted or worn then ticker:Show() end
	end)

	local function Changed()
		if (active or WornLive()) and not inLayout and not ownCall then
			Layout()
			ticker:Show()
		end
	end
	GameTooltip:HookScript("OnShow", Changed)
	GameTooltip:HookScript("OnSizeChanged", Changed)
	for _, tip in ipairs(ShoppingTips()) do
		tip:HookScript("OnSizeChanged", Changed)
		tip:HookScript("OnHide", function()
			if not worn or ownCall or inLayout then return end
			worn.taken = true
			RestoreScales()
			ticker:Show()
		end)
	end

	-- An item the client had not loaded yet gets its full text a moment later.
	local events = CreateFrame("Frame")
	events:RegisterEvent("TOOLTIP_DATA_UPDATE")
	events:SetScript("OnEvent", function(_, _, id)
		if not WornLive() then return end
		for _, tip in ipairs(ShoppingTips()) do
			if tip:IsShown() and (not id or tip:HasDataInstanceID(id)) then
				worn.stale = true
				ticker:Show()
			end
		end
	end)

	-- Blizzard positions the comparison tooltips here; ours goes last.
	if TooltipComparisonManager and TooltipComparisonManager.AnchorShoppingTooltips then
		hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", function(manager)
			if worn and not worn.taken and ComparisonBusy() then
				worn.taken = true
				RestoreScales()
			end
			if manager.tooltip == GameTooltip then Changed() end
		end)
	end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function Dock:Attach(frame, options)
	docks[frame] = options or {}
	InstallHooks()
end

function Dock:Detach(frame)
	if active == frame or worn and worn.frame == frame then self:Hide() end
	docks[frame] = nil
end

function Dock:Refresh()
	Layout()
end

function Dock:SetSide(side)
	defaults.side = side
	Layout()
end

function Dock:SetGap(gap)
	defaults.gap = gap
	Layout()
end

local function ClearWorn()
	if not worn then return end
	local live = WornLive()
	worn = nil
	if live then
		for _, tip in ipairs(ShoppingTips()) do tip:Hide() end
	end
	RestoreScales()
end

function Dock:Hide(owner)
	local isWorn = worn and (not owner or worn.owner == owner)
	local isCurrent = current and (not owner or current.owner == owner)
	if owner and not isWorn and not isCurrent then return end
	if isWorn then ClearWorn() end
	if isCurrent or not owner then
		current, interrupted = nil, nil
		if active then GameTooltip:Hide() end
	end
end

-- Returns false if neither slot could be shown. While Blizzard's own comparison
-- is up (for a bag item under the mouse, say) it waits and appears afterwards.
function Dock:ShowWorn(owner, slot1, slot2)
	local frame = FindDock(owner)
	if not frame then return false end
	if current then
		current, interrupted = nil, nil
		if active then GameTooltip:Hide() end
	end
	worn = { owner = owner, frame = frame, slot1 = slot1, slot2 = slot2 }
	if ComparisonBusy() then
		worn.taken = true
		return true
	end

	ownCall = true
	local tips, used = ShoppingTips(), 0
	for i = 1, 2 do
		local slot = i == 1 and slot1 or i == 2 and slot2
		local tip = tips[used + 1]
		if slot then
			tip:SetOwner(owner, "ANCHOR_NONE")
			tip:ClearLines()
			-- The same "Equipped" tab Blizzard's comparison puts on top.
			local header = tip.CompareHeader
			header:Show()
			header.Label:SetText(EQUIPPED)
			header:SetWidth(header.Label:GetWidth() + 30)
			local info = CreateBaseTooltipInfo("GetInventoryItem", "player", slot)
			info.append = true -- otherwise the tab is cleared again
			if tip:ProcessInfo(info) then used = used + 1 end
		end
	end
	for i = used + 1, #tips do tips[i]:Hide() end
	ownCall = nil

	if used == 0 then
		worn = nil
		RestoreScales()
		return false
	end
	Layout()
	ticker:Show()
	return true
end

function Dock:Show(owner, getter, ...)
	local frame = FindDock(owner)
	if not frame then return false end
	ClearWorn()
	current, interrupted = { owner = owner, getter = getter, n = select("#", ...), ... }, nil
	TakeOver(owner, frame)

	-- compareItem makes Blizzard's own tooltip code add, and keep refreshing,
	-- the equipped-item comparison.
	local info = CreateBaseTooltipInfo(getter, ...)
	info.compareItem = Option(frame, "compare")
	if not info.compareItem and GameTooltip_SuppressAutomaticCompareItem then
		-- Also overrides the game's own "always compare" setting, until it hides.
		GameTooltip_SuppressAutomaticCompareItem(GameTooltip)
	end
	if GameTooltip:ProcessInfo(info) then return true end
	self:Hide(owner)
	return false
end

function Dock:ShowMerchantItem(owner, index) return self:Show(owner, "GetMerchantItem", index) end
function Dock:ShowBuybackItem(owner, index) return self:Show(owner, "GetBuybackItem", index) end
function Dock:ShowBagItem(owner, bag, slot) return self:Show(owner, "GetBagItem", bag, slot) end
function Dock:ShowHyperlink(owner, link) return self:Show(owner, "GetHyperlink", link) end
