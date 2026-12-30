-- Lets BulkBuy.lua run without the Forvender window: the few things it asks a window for, and a "+" button on
-- each item of the game's own vendor window. Does nothing while Forvender is loaded, which has its own copy.
local ADDON, ns = ...

---------------------------------------------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------------------------------------------

local COLORS = {
	bg = { 0.02, 0.05, 0.12, 0.97 },
	panel = { 0.05, 0.10, 0.20, 1 },
	border = { 0.16, 0.38, 0.70, 1 },
	accent = { 1, 0.82, 0, 1 },
	text = { 1, 1, 1, 1 },
	dim = { 0.65, 0.70, 0.78, 1 },
	bad = { 1, 0.3, 0.3, 1 },
}

ns.Theme = {}
function ns.Theme:Get(name)
	return unpack(COLORS[name])
end

ns.UI = {}
function ns.UI.Text(parent, size, color)
	local text = parent:CreateFontString(nil, "OVERLAY")
	text:SetFont(STANDARD_TEXT_FONT, size, "")
	text:SetTextColor(ns.Theme:Get(color))
	return text
end

function ns.UI.Panel(parent, bg, border)
	local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	panel:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	panel:SetBackdropColor(ns.Theme:Get(bg))
	panel:SetBackdropBorderColor(ns.Theme:Get(border))
	return panel
end
ns.UI.Card = ns.UI.Panel

function ns.UI.Money(copper)
	return C_CurrencyInfo.GetCoinTextureString(copper)
end

---------------------------------------------------------------------------------------------------------------
-- The frame the picker is drawn in, beside the vendor window
---------------------------------------------------------------------------------------------------------------

local slot = CreateFrame("Frame", "BulkBuyForeverPicker", UIParent)
slot:SetSize(536, 372)
slot:SetFrameStrata("DIALOG")
slot:SetClampedToScreen(true)
slot:Hide()
ns.window = { pickerSlot = slot }
table.insert(UISpecialFrames, "BulkBuyForeverPicker") -- Escape closes it
slot:SetScript("OnHide", function()
	ns.Input:StopRepeat()
	ns.BulkBuy:Close()
end)

local hints = ns.UI.Text(slot, 14, "dim")
hints:SetPoint("TOP", slot, "BOTTOM", 0, -6)
ns.Hints = {}
function ns.Hints:Set(list)
	local parts = {}
	for i, hint in ipairs(list) do
		parts[i] = ("|cffffd200%s|r %s"):format(hint[1], hint[2])
	end
	hints:SetText(table.concat(parts, "   "))
end
function ns.Hints:Reset()
	hints:SetText("")
end

---------------------------------------------------------------------------------------------------------------
-- Controller
---------------------------------------------------------------------------------------------------------------

local KEYS = {
	PADDUP = "UP", PADDDOWN = "DOWN", PADDLEFT = "LEFT", PADDRIGHT = "RIGHT",
	PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
}
local REPEATS = { UP = true, DOWN = true, LEFT = true, RIGHT = true }

ns.Input = {}
local handler, repeatTimer

function ns.Input:StopRepeat()
	if repeatTimer then
		repeatTimer:Cancel()
		repeatTimer = nil
	end
end

function ns.Input:Push(new)
	handler = new
end

function ns.Input:Pop(old)
	if handler == old then
		handler = nil
		self:StopRepeat()
	end
end

slot:EnableGamePadButton(true)
slot:SetScript("OnGamePadButtonDown", function(self, button)
	local key = KEYS[button]
	-- Buttons the picker has no use for (the triggers click the game's pointer) go on to the game.
	-- The client does not let addons change this in combat.
	if not InCombatLockdown() then
		self:SetPropagateKeyboardInput(key == nil)
	end
	if not key or not handler then
		return
	end
	ns.Input:StopRepeat()
	if REPEATS[key] then
		repeatTimer = C_Timer.NewTimer(0.35, function()
			repeatTimer = C_Timer.NewTicker(0.07, function()
				if handler then
					handler:OnButton(key, true)
				end
			end)
		end)
	end
	handler:OnButton(key, false)
end)
slot:SetScript("OnGamePadButtonUp", function()
	ns.Input:StopRepeat()
end)

---------------------------------------------------------------------------------------------------------------
-- The game's vendor window
---------------------------------------------------------------------------------------------------------------

local plus = {}

local function UpdateButtons()
	local buying = MerchantFrame:IsShown() and MerchantFrame.selectedTab == 1
	for i = 1, MERCHANT_ITEMS_PER_PAGE or 10 do
		local itemButton = _G["MerchantItem" .. i .. "ItemButton"]
		if itemButton and not plus[i] then
			local button = CreateFrame("Button", nil, _G["MerchantItem" .. i], "UIPanelButtonTemplate")
			button:SetSize(22, 20)
			button:SetPoint("BOTTOMRIGHT", _G["MerchantItem" .. i], "BOTTOMRIGHT", 0, 0)
			button:SetFrameLevel(itemButton:GetFrameLevel() + 5)
			button:SetText("+")
			button:SetScript("OnClick", function()
				slot:ClearAllPoints()
				slot:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 12, 0)
				ns.BulkBuy:Open({ index = itemButton:GetID() })
			end)
			plus[i] = button
		end
		if plus[i] then
			plus[i]:SetShown(buying and itemButton:IsShown())
		end
	end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	if C_AddOns.IsAddOnLoaded("Forvender") then
		return
	end
	hooksecurefunc("MerchantFrame_Update", UpdateButtons)
end)
