-- Controller input. A frame with OnGamePadButtonDown is asked before any binding, so while the window is up
-- it takes the buttons it uses and lets the others through (sticks still move you and turn the camera).
local ADDON, ns = ...

local Input = {}
ns.Input = Input

local KEYS = {
	PADDUP = "UP", PADDDOWN = "DOWN", PADDLEFT = "LEFT", PADDRIGHT = "RIGHT",
	PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y",
	PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT",
	PADRSTICK = "RS", PADLSTICK = "LS", -- pressing a stick
	PADFORWARD = "MENU", PADBACK = "VIEW",
}
-- What a button means to us, or nil when it is not ours.
local function KeyOf(button)
	local key = KEYS[button]
	if key == "VIEW" and not ns.Bags:TakesView() then
		return nil -- the game's: it moves between the open windows
	end
	return ns.UI.SwapShoulders(key)
end

local REPEATS = { UP = true, DOWN = true, LEFT = true, RIGHT = true }
local REPEAT_START, REPEAT_EVERY = 0.35, 0.09

local stack = {} -- handlers, the last one gets the presses
local held, wait
local cursorX, cursorY -- where the mouse was at the last controller press
local startFrame -- the Blizzard window that already had the controller when ours opened

function Input:Push(handler)
	self:Pop(handler)
	stack[#stack + 1] = handler
	held = nil -- a held D-pad does not carry over into another screen
end

function Input:Pop(handler)
	for i = #stack, 1, -1 do
		if stack[i] == handler then
			table.remove(stack, i)
		end
	end
	held = nil
end

function Input:Dispatch(key, isRepeat)
	local handler = stack[#stack]
	if handler then
		handler:OnButton(key, isRepeat or false)
	end
end

-- True when the mouse has not moved since the controller was last used.
function Input:MouseIsResting()
	local x, y = GetCursorPosition()
	return x == cursorX and y == cursorY
end

local function FocusedGameWindow()
	local manager = GamepadMode and GamepadMode.FrameControlsManager
	return manager and manager.isUIFocused and manager.focusedFrame or nil
end

---------------------------------------------------------------------------------------------------------------
-- The game has two UIs: Options > Gamepad > "Enable Gamepad UI". It can change at any moment.
---------------------------------------------------------------------------------------------------------------

local padUsed = false -- in the standard UI: the controller was the last thing used

function Input:IsGamepadUI()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

-- Whether to talk about controller buttons, or about the mouse and keyboard.
function Input:UsesPad()
	return padUsed or self:IsGamepadUI()
end

local function SetPadUsed(used)
	if used ~= padUsed then
		padUsed = used
		ns:Fire("INPUT_CHANGED")
	end
end

local style = CreateFrame("Frame")
style:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
style:SetScript("OnEvent", function()
	held, startFrame, padUsed = nil, nil, false
	ns:Fire("INPUT_CHANGED")
end)

-- True while something of the game's needs the controller: a yes/no popup, the radial menu, or a window
-- opened on top of ours. Also while it is the bags' turn.
local function MustYield()
	if StaticPopup_IsAnyDialogShown and StaticPopup_IsAnyDialogShown() then
		return true
	end
	if GamepadRadial and GamepadRadial:IsShown() then
		return true
	end
	if ns.Bags:HasTurn() then
		return true
	end
	local frame = FocusedGameWindow()
	if frame == MerchantFrame or ns.Bags:IsBag(frame) then
		return false
	end
	if frame ~= startFrame then
		startFrame = frame == nil and nil or startFrame
		return frame ~= nil
	end
	return false
end

-- The game draws its hand next to a button of a window we cover. Only its look changes, never its state.
local hidHand
local function HideHand(hide)
	if not SmartNavigation then
		return
	end
	if hide and ns.gameScale then
		if SmartNavigation:GetAlpha() > 0 then
			SmartNavigation:SetAlpha(0)
			hidHand = true
		end
	elseif hidHand then
		SmartNavigation:SetAlpha(1)
		hidHand = nil
	end
end

-- True while the options opened on their own should leave the controller to something else: also to bags or any
-- other window that opened later.
local function OptionsMustYield()
	if StaticPopup_IsAnyDialogShown and StaticPopup_IsAnyDialogShown() or GamepadRadial and GamepadRadial:IsShown() then
		return true
	end
	local frame = FocusedGameWindow()
	return frame ~= nil and frame ~= startFrame or ns.Bags:OtherWindow() ~= nil
end

-- Takes the controller for `window` while it is open. keyOf: what a button means there. mustYield: when to let go.
local function Listen(window, keyOf, mustYield)
	local listener = CreateFrame("Frame", nil, window)
	-- SetPropagateKeyboardInput is not allowed in combat. There, every button stays with the window.
	local function PassOn(pass)
		if not InCombatLockdown() then
			listener:SetPropagateKeyboardInput(pass)
		end
	end
	listener:EnableGamePadButton(true)
	PassOn(false)
	listener:SetScript("OnGamePadButtonDown", function(_, button)
		local key = keyOf(button)
		PassOn(key == nil)
		if key then
			cursorX, cursorY = GetCursorPosition()
			SetPadUsed(true)
			held, wait = REPEATS[key] and key or nil, REPEAT_START
			Input:Dispatch(key, false)
		end
	end)
	listener:SetScript("OnGamePadButtonUp", function(_, button)
		local key = keyOf(button)
		PassOn(key == nil)
		if key == held then
			held = nil
		end
	end)
	listener:SetScript("OnHide", function() held = nil end)
	listener:RegisterEvent("PLAYER_REGEN_DISABLED") -- comes just before the combat lockdown starts
	listener:SetScript("OnEvent", function() PassOn(false) end)

	window:HookScript("OnShow", function()
		startFrame = FocusedGameWindow()
		listener:Show()
	end)
	window:HookScript("OnUpdate", function(_, elapsed)
		listener:SetShown(not mustYield())
		if padUsed and not Input:MouseIsResting() then
			SetPadUsed(false)
		end
		if held then
			wait = wait - elapsed
			if wait <= 0 then
				wait = REPEAT_EVERY
				Input:Dispatch(held, true)
			end
		end
	end)
	return listener
end

-- For the vendor window.
function Input:Attach(window)
	window:HookScript("OnShow", function() ns.Bags:StartTurns() end)
	window:HookScript("OnHide", function()
		ns.Bags:EndTurns()
		HideHand(false)
	end)
	window:HookScript("OnUpdate", function() ns.Bags:UpdateTurn() end)
	local listener = Listen(window, KeyOf, MustYield)
	window:HookScript("OnUpdate", function() HideHand(listener:IsShown()) end)
end

-- For the options when they are open without a vendor. View stays with the game.
function Input:AttachOptions(window)
	Listen(window, function(button)
		return button ~= "PADBACK" and KeyOf(button) or nil
	end, OptionsMustYield)
end
