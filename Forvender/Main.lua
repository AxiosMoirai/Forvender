-- Takes the place of the game's vendor window, and gives it back when it should not.
local ADDON, ns = ...

local window = ns.window

-- There are two ways in.
--
-- "over": the game opens its own vendor window and the bags, and ours comes up in its place while the game's is
-- made invisible. In the gamepad UI the bags must open like this. Opening them also hands them the controller,
-- and the game blocks that ("Interface action failed because of an AddOn") when an addon's code sets it off.
-- For the same reason nothing here may write to the game's windows or call their Lua: only change how they look.
--
-- "instead": the game's vendor window does not open at all, and so neither do the bags. For players who
-- switched "Open bags with the vendor" off.
local route
local TINY = 0.001

-- On the "instead" route the game's window can't come back in the gamepad UI before a /reload: our code would have
-- to open it, and the bags with it.
local function Stuck()
	return route == "instead" and ns.Input:IsGamepadUI()
end

local function Wanted()
	return (ns.db.enabled or Stuck()) and not ns.failed
end

-- In the gamepad UI a bar of button hints hangs under the game's window. The game sizes it by measuring its texts, which
-- come out far too wide inside a tiny window. So that bar keeps its real size, and is only invisible.
local bar

local function KeepBarSize(on)
	local footer = MerchantFrame.footer
	local legend = on and type(footer) == "table" and footer.inputLegend or bar
	if legend then
		legend:SetIgnoreParentScale(on)
		legend:SetScale(on and MerchantFrame:GetEffectiveScale() or 1)
		bar = on and legend or nil
	end
end

-- A bar that was measured wrong all the same (the game has another one, for when the bags have the controller) stays
-- out of sight until the game measures it again, which it does with the next move.
local wide, watched = {}, 0
local barWatch = CreateFrame("Frame")
barWatch:Hide()
barWatch:SetScript("OnUpdate", function(self, elapsed)
	watched = watched + elapsed
	for _, child in ipairs({ MerchantFrame:GetChildren() }) do
		if type(child.promptContainerFrame) == "table" and child:GetWidth() > UIParent:GetWidth() then
			wide[child] = true
			child:SetAlpha(0)
		end
	end
	for legend in pairs(wide) do
		if legend:GetWidth() <= UIParent:GetWidth() then
			wide[legend] = nil
			legend:SetAlpha(1)
		end
	end
	if watched > 1 and not next(wide) then
		self:Hide()
	end
end)

local function Cover()
	if MerchantFrame:GetScale() > TINY * 2 then
		ns.gameScale = MerchantFrame:GetScale()
		KeepBarSize(true)
		MerchantFrame:SetScale(TINY) -- so small that the mouse can't touch it either
	end
	if MerchantFrame:GetAlpha() > 0 then
		MerchantFrame:SetAlpha(0)
	end
end

local function Uncover()
	if ns.gameScale then
		MerchantFrame:SetScale(ns.gameScale)
		MerchantFrame:SetAlpha(1)
		ns.gameScale = nil
		KeepBarSize(false)
		watched = 0
		barWatch:Show()
		barWatch:GetScript("OnUpdate")(barWatch, 0) -- before this frame is drawn
	end
end

-- True when ours opened. If it can't, the vendor still has to work, so the caller brings back the game's window.
local function Open()
	local ok, problem = pcall(window.Open, window)
	if not ok then
		ns.failed = true -- no more tries until /reload
		window:Hide()
		ns:Print("could not open, so the game's own vendor window is back until you /reload.")
		geterrorhandler()(problem)
	end
	return ok
end

local function GameShown()
	if Wanted() then
		Cover()
		if not Open() then
			Uncover()
		end
	end
end

local function GameHidden()
	window:Hide()
	Uncover()
end

-- The game's cursor picks a button in its hidden window, and with it a tooltip.
local function HideStrayTooltip()
	local owner = ns.gameScale and GameTooltip:IsShown() and GameTooltip:GetOwner()
	for _ = 1, 8 do
		if not owner then
			return
		elseif owner == MerchantFrame then
			GameTooltip:Hide()
			return
		end
		owner = owner.GetParent and owner:GetParent()
	end
end

local function ShowInstead()
	if not Wanted() or not Open() then
		MerchantFrame_MerchantShow()
	end
end

local function HideInstead()
	window:Hide()
	Uncover()
	if MerchantFrame:IsShown() then
		MerchantFrame_MerchantClosed()
	end
end

local function GoInstead()
	route = "instead"
	RegisterPlayerInteraction(Enum.PlayerInteractionType.Merchant, {
		frame = "ForvenderFrame", showFunc = ShowInstead, hideFunc = HideInstead,
	})
end

-- True when the game opens the bags for us.
function ns:GameOpensBags()
	return route == "over"
end

---------------------------------------------------------------------------------------------------------------
-- Going back and forth between the two windows, also in the middle of a visit
---------------------------------------------------------------------------------------------------------------

local back -- the button on the game's window that brings ours back

-- It stands on the top edge of the game's window, above the filter. There the D-pad finds it by itself: up from
-- the filter or the first items. The game does not start on it, because it is not at the left.
local function MakeBackButton()
	back = CreateFrame("Button", "ForvenderBackButton", MerchantFrame, "UIPanelButtonTemplate")
	back:SetSize(120, 24)
	back:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", -11, 0)
	back:SetText("Forvender")
	back:SetScript("OnClick", function() ns:SetEnabled(true) end)
	back:SetShown(not ns.db.enabled)
end

-- Which window vendors use from now on. It is remembered. Returns true if that has to wait for a /reload.
function ns:SetEnabled(on)
	self.db.enabled = on
	if back then
		back:SetShown(not on)
	end
	if on then
		if route and MerchantFrame:IsShown() and not window:IsShown() then
			GameShown()
		end
	elseif Stuck() then
		if window:IsShown() then
			self:Print("opened vendors itself, because \"Open bags with the vendor\" is off. Type /reload to get the game's window.")
		end
		return true
	elseif window:IsShown() then
		self.switching = true -- the visit goes on
		window:Hide()
		self.switching = nil
		if MerchantFrame:IsShown() then
			Uncover()
		else
			MerchantFrame_MerchantShow() -- the "instead" route, and not the gamepad UI
		end
	end
end

local function ChooseRoute()
	MakeBackButton()
	if ns.db.enabled and not ns.Options:Value("openBags") then
		GoInstead()
	else
		route = "over"
		MerchantFrame:HookScript("OnShow", GameShown)
		MerchantFrame:HookScript("OnHide", GameHidden)
		GameTooltip:HookScript("OnShow", HideStrayTooltip)
		window:HookScript("OnUpdate", function()
			if ns.gameScale then
				Cover() -- another addon may bring it back
				HideStrayTooltip()
			end
		end)
	end
end

-- Going from "over" to "instead" can happen between two vendors. The way back needs a /reload.
function ns:CheckRoute()
	if route == "over" and ns.db.enabled and not ns.Options:Value("openBags")
		and not window:IsShown() and not MerchantFrame:IsShown() then
		GoInstead()
	end
end
ns:On("WINDOW_HIDDEN", function()
	C_Timer.After(1, function() ns:CheckRoute() end)
end)

---------------------------------------------------------------------------------------------------------------
-- Ways to the options without a vendor: a button on the edge of the minimap, the game's list of addons there,
-- and chat commands.
---------------------------------------------------------------------------------------------------------------

local ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local button

local function Tooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:SetText("Forvender")
	GameTooltip:AddLine("Click for options", 1, 1, 1)
	if owner == button then
		GameTooltip:AddLine("Drag to move this button", 1, 1, 1)
	end
	GameTooltip:Show()
end

local function OnEdge()
	local angle = math.rad(ns.db.minimapAngle)
	local x, y = math.cos(angle), math.sin(angle)
	local shape = GetMinimapShape and GetMinimapShape() or "ROUND" -- set by addons that make it square
	if shape ~= "ROUND" then
		local most = math.max(math.abs(x), math.abs(y))
		x, y = x / most, y / most
	end
	button:SetPoint("CENTER", Minimap, "CENTER", x * (Minimap:GetWidth() / 2 + 6), y * (Minimap:GetHeight() / 2 + 6))
end

local function Drag()
	local x, y = GetCursorPosition()
	local mapX, mapY = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	ns.db.minimapAngle = math.deg(math.atan2(y / scale - mapY, x / scale - mapX)) % 360
	OnEdge()
end

local function MakeButton()
	button = CreateFrame("Button", "ForvenderMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	back:SetSize(24, 24)
	back:SetPoint("CENTER")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	local edge = button:CreateTexture(nil, "OVERLAY")
	edge:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	edge:SetSize(50, 50)
	edge:SetPoint("TOPLEFT")
	button:SetScript("OnEnter", Tooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnClick", function()
		GameTooltip:Hide()
		ns.Options:Toggle()
	end)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", Drag)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	Minimap:HookScript("OnSizeChanged", OnEdge)
end

-- Shows or hides it, as set in Options.
function ns:PlaceMinimapButton()
	local show = ns.db.minimap and not AxiosMoiraiShared:HidesButtons()
	if show and not button then
		MakeButton()
	end
	if button then
		button:SetShown(show)
		OnEdge()
	end
end

local function JoinAddonList()
	if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
		AddonCompartmentFrame:RegisterAddon({
			text = "Forvender", icon = ICON,
			func = function() ns.Options:Toggle() end,
			funcOnEnter = Tooltip,
			funcOnLeave = function() GameTooltip:Hide() end,
		})
	end
end

-- /fv is short enough that another addon may want it. Then it stays theirs.
local function ShortCommand()
	for name, value in pairs(_G) do
		if type(name) == "string" and name:find("^SLASH_") and type(value) == "string" and value:lower() == "/fv" then
			return
		end
	end
	SLASH_FORVENDER2 = "/fv"
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name == ADDON then
		ns:LoadSettings()
	elseif event == "PLAYER_LOGIN" then
		ns.Theme:Apply()
		ns:PlaceMinimapButton()
		JoinAddonList()
		ShortCommand()
		if C_AddOns.IsAddOnLoaded("KelaVendor") then
			ns:Print("is waiting, because KelaVendor also replaces the vendor window. Turn KelaVendor off in the AddOns list and /reload to use Forvender.")
			return
		end
		ChooseRoute()
	end
end)

SLASH_FORVENDER1 = "/forvender"
SlashCmdList.FORVENDER = function(text)
	text = strtrim(text or ""):lower()
	if text == "off" or text == "on" then
		local wait = ns:SetEnabled(text == "on")
		ns:Print(text == "on" and "is on. Vendors open in Forvender."
			or "is off. Vendors use the game's own window" .. (wait and " after a /reload" or "") .. ". /forvender on, or the button on that window, brings it back.")
	elseif text == "reset" then
		ns.db.point, ns.db.scale = nil, 1
		if window:IsShown() then
			window:Place()
		end
		ns:Print("window position and size are reset.")
	elseif text == "" or text == "options" then
		ns.Options:Toggle()
	else
		ns:Print("/forvender opens the options. Also: /forvender on, /forvender off, /forvender reset.")
	end
end
