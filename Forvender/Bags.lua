-- Opens your bags with the vendor, and keeps our window clear of them.
local ADDON, ns = ...

local Bags = {}
ns.Bags = Bags

local EDGE, GAP = 12, 12 -- space to the sides of the screen, and between the two windows
local SMALLEST = 0.65 -- our window does not shrink below this to make room
local TOOLTIP = 270 -- kept free beside our window when tooltips dock there
local opened

-- Controller Forever's bags keep to the right of a vendor window, if they know it. They look the windows up by
-- name in this list, so ours joins it. Returns true when those bags are switched on.
local known
local function TellControllerForever()
	local cf = ControllerForever
	local bags = type(cf) == "table" and cf.Inv
	if type(bags) ~= "table" or type(bags.WHERE) ~= "table" then
		return false
	end
	if not known then
		known = true
		table.insert(bags.WHERE, 1, { "ForvenderFrame", "vendor" })
	end
	local ok, on = pcall(function() return cf.Kit.isOn("bags") end)
	return ok and on and true or false
end

-- Normally the game opens them (see Main.lua). This is only for when it did not, and never in the gamepad UI,
-- where the game blocks it. The game remembers which window opened the bags, so ones you had open stay open.
function Bags:Open()
	if ns.Options:Value("openBags") and not ns:GameOpensBags() and not InCombatLockdown() and not ns.Input:IsGamepadUI() then
		opened = true
		securecallfunction(OpenAllBags, ns.window)
	end
end

function Bags:Close()
	if opened and not InCombatLockdown() and not ns.Input:IsGamepadUI() then
		securecallfunction(CloseAllBags, ns.window)
	end
	opened = nil
end

-- The switch in Options.
function Bags:Switched()
	if not ns.window:IsShown() then -- changed without a vendor
		ns:CheckRoute()
		if ns.Options:Value("openBags") and not ns:GameOpensBags() and ns.Input:IsGamepadUI() then
			ns:Print("opens your bags with the vendor again after a /reload.")
		end
	elseif not ns.Options:Value("openBags") then
		self:Close()
	elseif not ns:GameOpensBags() then
		if ns.Input:IsGamepadUI() then
			ns:Print("opens your bags with the vendor again after a /reload.")
		else
			self:Open()
		end
	end
end

---------------------------------------------------------------------------------------------------------------
-- Where they are
---------------------------------------------------------------------------------------------------------------

local function IsGameBag(frame)
	if not frame then
		return false
	elseif frame == ContainerFrameCombinedBags then
		return true
	end
	for i = 1, NUM_CONTAINER_FRAMES or 13 do
		if frame == _G["ContainerFrame" .. i] then
			return true
		end
	end
	return false
end

function Bags:IsBag(frame)
	return IsGameBag(frame)
end

local function ControllerForeverBags()
	local ok, bags = pcall(function()
		local live = ControllerForever.Kit.live.bags
		return live.open and live.frame:IsVisible() and live or nil
	end)
	return ok and bags or nil
end

-- The window of Controller Forever's bags while it is on screen, or nil. Not to be changed.
function Bags:ControllerForeverWindow()
	local cf = ControllerForeverBags()
	return cf and cf.frame
end

-- Their Select goes back to the vendor, but only acts while their hints show it, and their small layout leaves that
-- hint out. Then we take the press, where theirs would have gone over too: not while you type, hold an item, roll
-- for loot or are on another screen of theirs.
local function MissesSelect(cf)
	local ok, misses = pcall(function()
		local where = ControllerForever.Inv.selectVisit(cf)
		return where and where ~= "ah" and not ControllerForever.Kit.legendHas(cf, "SELECT")
	end)
	return ok and misses and true or false
end

-- A window of Controller Forever's that has the controller now, or nil.
function Bags:OtherWindow()
	local ok, other = pcall(function()
		local live = ControllerForever.Kit.openOne()
		return live and live.open and not live.away and live.frame:IsVisible() and live or nil
	end)
	return ok and other or nil
end

local function ShownBags()
	local cf = ControllerForeverBags()
	if cf then
		return { cf.frame } -- the game's bags are still open under it, but cannot be seen
	end
	local list = {}
	for _, name in ipairs(UISpecialFrames) do -- windows of bag addons that Esc closes
		if name:find("Backpack") and _G[name] and _G[name]:IsVisible() then
			return { _G[name] }
		end
	end
	list[1] = ContainerFrameCombinedBags
	for i = 1, NUM_CONTAINER_FRAMES or 13 do
		list[#list + 1] = _G["ContainerFrame" .. i]
	end
	return list
end

-- left, right, bottom, top of everything that shows bags, in UIParent's units. nil when none is open.
local function Rect()
	local ui = UIParent:GetEffectiveScale()
	local left, right, bottom, top
	for _, frame in pairs(ShownBags()) do
		if frame:IsVisible() and frame:GetLeft() then
			local k = frame:GetEffectiveScale() / ui
			left = math.min(left or math.huge, frame:GetLeft() * k)
			right = math.max(right or 0, frame:GetRight() * k)
			bottom = math.min(bottom or math.huge, frame:GetBottom() * k)
			top = math.max(top or 0, frame:GetTop() * k)
		end
	end
	return left, right, bottom, top
end

local function Overlaps(window, left, right, bottom, top)
	local k = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return window:GetLeft() * k < right and left < window:GetRight() * k
		and window:GetBottom() * k < top and bottom < window:GetTop() * k
end

-- The small layout shows an item and what you wear in tooltips, so it needs room for two of them on one side. Where
-- the player put the window themselves, it stays unless it covers the bags.
local function Crowded(window, left, right, bottom, top)
	if Overlaps(window, left, right, bottom, top) then
		return true
	elseif not window:IsSimple() or ns.db.point then
		return false
	end
	local k = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local ourLeft, ourRight = window:GetLeft() * k, window:GetRight() * k
	local toRight = (left + right) / 2 > (ourLeft + ourRight) / 2
	local between, free = left - ourRight, ourLeft
	if not toRight then
		between, free = ourLeft - right, UIParent:GetWidth() - ourRight
	end
	return math.max(between, free) < TOOLTIP * 2
end

---------------------------------------------------------------------------------------------------------------
-- Whose turn it is with the controller: the vendor's or the bags'. The View (Select) button changes it.
---------------------------------------------------------------------------------------------------------------

local turn = "vendor"
local seen -- Controller Forever's bags were open the last time we looked
local kept -- the game gave the controller to the bags, and we keep it anyway
local switcher = CreateFrame("Frame") -- presses View for the game, or takes it while the bags have the controller
local bound -- what View clicks now

local function Focused()
	local manager = GamepadMode and GamepadMode.FrameControlsManager
	return manager and manager.isUIFocused and manager.focusedFrame or nil
end

-- The game's own "next window" and "previous window" buttons. Pressing them through a key binding is allowed.
local NEXT, PREVIOUS = "InputFunctionBindingButton_PADRTRIGGER", "InputFunctionBindingButton_PADLTRIGGER"

local function Bind(button)
	if button and not _G[button] then
		button = nil
	end
	if button == bound or InCombatLockdown() then
		return
	end
	bound = button
	ClearOverrideBindings(switcher)
	if button then
		SetOverrideBindingClick(switcher, true, "PADBACK", button, "LeftButton")
	end
end

-- Controller Forever's full window goes to the right of a vendor window and shrinks if it does not fit there.
-- How wide it is at its usual size, in UIParent's units. nil for its small layout, which keeps its own place.
local function UsualWidth(cf)
	local ok, width = pcall(function()
		local kit = ControllerForever.Kit
		local place = cf.place
		if not place or math.abs(place.scale - cf.frame:GetScale()) > 0.01 then
			return nil
		end
		local scale = kit.get("kit", "scale")
		if cf.spec.placeShift then
			local _, _, more = cf.spec.placeShift(cf)
			scale = scale * (tonumber(more) or 1)
		end
		return cf.frame:GetWidth() * scale
	end)
	return ok and width or nil
end

local function Visit(cf) -- Controller Forever's bags step aside for the vendor, the way they do for the game's window
	if not cf.away then
		pcall(ControllerForever.Inv.visit, cf)
	end
end

-- Looks who should have the controller now. Runs every frame while our window is open.
function Bags:UpdateTurn()
	local cf = ControllerForeverBags()
	local focused = Focused()
	local before = turn
	if cf then
		if not seen then -- they opened just now, and took the controller
			turn = "vendor"
			Visit(cf)
			self:MakeRoom()
			ns.window:PlaceTooltip()
			ns:Fire("TURN_CHANGED") -- its tooltip is gone, so ours can show
		elseif cf.away == "visit" then
			turn = "vendor" -- Select or LT there
		end
		Bind(nil)
	elseif IsGameBag(focused) then
		turn = kept and "vendor" or "bags"
		Bind(turn == "bags" and MerchantFrame:IsShown() and PREVIOUS or nil)
	else
		turn, kept = "vendor", nil
		Bind(focused == MerchantFrame and self:CanSwitch() and NEXT or nil)
	end
	seen = cf ~= nil
	switcher:SetShown(turn == "bags" and not bound)
	if turn ~= before then
		ns:Fire("TURN_CHANGED")
	end
end

function Bags:HasTurn()
	return turn == "bags"
end

-- True when there are bags on screen that a controller can use.
function Bags:CanSwitch()
	if ControllerForeverBags() then
		return true
	end
	if not ns.Input:IsGamepadUI() then
		return false
	end
	return ContainerFrameCombinedBags:IsVisible()
end

-- View was pressed and the game has no part in it. Returns false when the game should get the press.
function Bags:Switch()
	local cf = ControllerForeverBags()
	if cf then
		if turn == "vendor" then
			pcall(ControllerForever.Inv.comeBack)
			turn = not cf.away and "bags" or "vendor"
		else
			Visit(cf)
			turn = cf.away and "vendor" or "bags"
		end
	elseif IsGameBag(Focused()) and not bound then
		kept = turn == "bags"
		turn = kept and "vendor" or "bags"
	else
		return false
	end
	switcher:SetShown(turn == "bags" and not bound)
	ns:Fire("TURN_CHANGED")
	return true
end

-- True when a press of View is ours to handle.
function Bags:TakesView()
	return ControllerForeverBags() ~= nil or (IsGameBag(Focused()) and not bound)
end

function Bags:StartTurns()
	turn, seen = "vendor", false
	kept = IsGameBag(Focused()) -- open before we were
end

function Bags:EndTurns()
	turn, seen, kept = "vendor", false, nil
	switcher:Hide()
	Bind(nil)
end

switcher:Hide()
switcher:SetFrameStrata("DIALOG")
switcher:EnableGamePadButton(true)
if not InCombatLockdown() then
	switcher:SetPropagateKeyboardInput(true)
end
switcher:SetScript("OnGamePadButtonDown", function(self, button)
	local cf = ControllerForeverBags()
	local ours = button == "PADBACK" and (not cf or MissesSelect(cf))
	if not InCombatLockdown() then
		self:SetPropagateKeyboardInput(not ours)
	end
	if ours then
		Bags:Switch()
	end
end)
-- Combat starts with this event: from then on the bags get every button.
switcher:RegisterEvent("PLAYER_REGEN_DISABLED")
switcher:RegisterEvent("PLAYER_REGEN_ENABLED")
switcher:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_DISABLED" then
		self:SetPropagateKeyboardInput(true)
		ClearOverrideBindings(self)
		bound = nil
	end
end)

---------------------------------------------------------------------------------------------------------------
-- Making room
---------------------------------------------------------------------------------------------------------------

local lastRect

local spacer -- see PlaceBeside

-- Called after the window took its own place. Moves it aside, and makes it smaller if it must, when it would
-- cover the bags. Dragging the window by hand switches this off until the next vendor.
function Bags:MakeRoom()
	local window = ns.window
	if self.dragged then
		return
	end
	local screen = UIParent:GetWidth()
	local left, right, bottom, top = Rect()
	local from, room = EDGE
	local cf = ControllerForeverBags()
	local usual = cf and TellControllerForever() and UsualWidth(cf)
	if spacer then
		spacer:Hide()
	end
	if usual then
		room = screen - usual - EDGE * 2 - GAP * 2 -- they come right after us, at their usual size
	elseif left then
		if not Crowded(window, left, right, bottom, top) then
			return
		end
		room = left - GAP - EDGE
		if screen - right > left then -- the bags are on the left side of the screen
			from, room = right + GAP, screen - right - GAP - EDGE
		end
	elseif TellControllerForever() and ns.Options:Value("openBags") and not InCombatLockdown() then
		room = screen - EDGE - 620 -- its bags are about to open; the exact place follows once they have
	else
		return
	end
	local width, chosen = window:GetWidth(), window:FullScale()
	-- Leave room for the tooltip too, between the two windows, but do not go below three quarters for it: it can
	-- shrink as well. Two worn weapons or rings get room for two, where the screen has it to spare.
	local scale = math.max(math.min(chosen, (room - TOOLTIP) / width), math.min(chosen, room / width, 0.75))
	scale = math.max(scale, math.min(SMALLEST, chosen))
	local spare = math.max(0, math.min(TOOLTIP * 2, room - width * scale))
	if from == EDGE and left and not usual then
		from = math.max(EDGE, left - GAP - spare - width * scale)
	elseif from ~= EDGE then
		from = from + spare
	end
	window:SetScale(scale)
	window:ClearAllPoints()
	window:SetPoint("LEFT", UIParent, "LEFT", from / scale, 20 / scale)
	if usual then
		self:PlaceBeside(cf, spare, usual)
	end
end

-- Controller Forever puts its bags right after our window and everything in it. An empty frame in ours keeps the
-- room for the tooltip free. The player may have dragged the bags from that spot, so look where they ended up.
function Bags:PlaceBeside(cf, spare, usual)
	local window = ns.window
	local ourRight = window:GetRight() * window:GetScale()
	local most = UIParent:GetWidth() - usual - ourRight - EDGE - GAP * 2 -- with more, the bags would shrink
	spacer = spacer or CreateFrame("Frame", nil, window)
	spacer:SetPoint("TOPLEFT", window, "TOPRIGHT")
	spacer:Show()
	local room = spare
	for _ = 1, 2 do
		spacer:SetSize(math.max(1, room / window:GetScale()), 1)
		if not pcall(ControllerForever.Kit.place, cf) then
			break
		end
		local left = Rect()
		local missing = left and spare - (left - ourRight) or 0
		if missing < 1 or room >= most then
			break
		end
		room = math.min(room + missing, most)
	end
end

-- Where a tooltip can go beside our window without covering the bags: side, how far off our edge it starts, and
-- how much room it has there (nil: up to the edge of the screen). In our window's units.
function Bags:TooltipSpot()
	local window = ns.window
	local left, right = Rect()
	if not left or not window:GetLeft() then
		return "AUTO", 0, nil
	end
	local screen = UIParent:GetWidth()
	local k = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local ourLeft, ourRight = window:GetLeft() * k, window:GetRight() * k
	local toRight = (left + right) / 2 > (ourLeft + ourRight) / 2 -- the bags are to our right
	local between = toRight and left - ourRight or not toRight and ourLeft - right
	local free = toRight and ourLeft or not toRight and screen - ourRight -- on our other side
	local past = toRight and screen - right or not toRight and left -- behind the bags
	local near, far = toRight and "RIGHT" or "LEFT", toRight and "LEFT" or "RIGHT"
	local enough = TOOLTIP * 0.62
	if between >= TOOLTIP or between >= enough and between >= free then
		return near, 0, between / k
	elseif free >= enough then
		return far, 0, nil
	elseif past >= enough then
		return near, math.max(0, toRight and right - ourRight or ourLeft - left) / k, nil
	end
	return near, 0, nil -- nowhere: better over the bags than out of sight
end

-- Bag windows can open a moment later, or change size, so look again now and then.
local wait = 0
function Bags:Watch(elapsed)
	wait = wait - elapsed
	if wait > 0 then
		return
	end
	wait = 0.2
	local left, right, bottom, top = Rect()
	local rect = left and ("%.0f %.0f %.0f %.0f"):format(left, right, bottom, top)
	if rect ~= lastRect then
		lastRect = rect
		if rect and not self.dragged and Crowded(ns.window, left, right, bottom, top) then
			self:MakeRoom()
		end
		ns.window:PlaceTooltip()
	end
end

function Bags:Forget()
	lastRect, wait, self.dragged = nil, 0, nil
end
