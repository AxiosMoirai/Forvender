-- With the mouse: drag an item from the vendor to your bags to buy it, or from your bags onto our window to sell it.
-- A drop follows the same rules as the buttons, and never sells what you chose to keep on the Junk tab.
local ADDON, ns = ...

local UI, Items, Theme = ns.UI, ns.Items, ns.Theme

local Drag = {}
ns.Drag = Drag

local catcher -- covers the window while the mouse holds something, so a drop counts anywhere on it
local basket -- covers Controller Forever's bags while something of the vendor's is held
local buying -- the item being dragged to the bags

-- "merchant" (something of the vendor's), "item" (something from the bags) or nil, then its bag and slot.
local function Held()
	local kind = GetCursorInfo()
	if kind == "merchant" then
		return kind
	elseif kind == "item" then
		local place = C_Cursor.GetCursorItem()
		local bag, slot
		if place then
			bag, slot = place:GetBagAndSlot()
		end
		if bag and slot then -- nil for what you wear
			return kind, bag, slot
		end
	end
end

local function Refuse(title, text)
	ClearCursor()
	ns.Confirm:Ask({ title = title, text = text, close = "Close" })
end

local function Drop()
	local kind, bag, slot = Held()
	if kind ~= "item" or ns.BulkBuy:IsBuying() then
		buying = nil
		ClearCursor() -- the vendor's own item, put back
		return
	end
	local item
	for _, other in ipairs(Items.Sell(true)) do
		if other.bag == bag and other.slot == slot then
			item = other
		end
	end
	if not item then
		ClearCursor()
		UIErrorsFrame:AddMessage("The vendor won't buy that.", 1, 0.1, 0.1)
		return
	end
	ns.window:CloseOverlays()
	if ns.db.junkMarks[item.itemID] == false then
		Refuse("You are keeping " .. item.name, "You chose \"Keep this\" for it on the Junk tab.\nYou can still sell it with the button on the Sell tab.")
	elseif not ns:Sell(item, Items.SellHeld) then
		ClearCursor() -- a question is up, or it can't be sold; it goes back to its place in the bags
	end
end

local function Build()
	catcher = CreateFrame("Button", nil, ns.window)
	catcher:Hide()
	catcher:SetAllPoints(ns.window)
	catcher:SetFrameLevel(ns.window:GetFrameLevel() + 90) -- above the questions too
	local back = catcher:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	Theme:Paint(back, function(region)
		local r, g, b = Theme:Get("bg")
		region:SetColorTexture(r, g, b, 0.85)
	end)
	catcher.text = UI.Text(catcher, 24, "accent")
	catcher.text:SetPoint("CENTER")
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:SetScript("OnReceiveDrag", Drop)
	catcher:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			buying = nil
			ClearCursor()
		else
			Drop()
		end
	end)
end

-- The game's bags buy what is dropped on them. Controller Forever's ignore the vendor's items, so while you hold one a
-- frame of ours lies over all of their window, says what a drop does, and buys like the button on the Buy tab: the
-- item goes where there is room, and nothing in the bags is moved.
local function DropInBasket()
	local item = buying
	buying = nil
	ClearCursor()
	if item and not ns.BulkBuy:IsBuying() and GetMerchantItemID(item.index) == item.itemID then
		ns:BuyOne(item)
	end
end

local function BuildBasket()
	basket = CreateFrame("Button", nil, UIParent) -- not in our window: those bags make room for everything in it
	basket:Hide()
	basket:SetFrameStrata("DIALOG")
	basket:SetFrameLevel(200)
	local back = basket:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	Theme:Paint(back, function(region)
		local r, g, b = Theme:Get("bg")
		region:SetColorTexture(r, g, b, 0.85)
	end)
	basket.text = UI.Text(basket, 24, "accent")
	basket.text:SetPoint("LEFT", 16, 0)
	basket.text:SetPoint("RIGHT", -16, 0)
	basket.text:SetJustifyH("CENTER")
	basket.text:SetWordWrap(true)
	basket:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	basket:SetScript("OnReceiveDrag", DropInBasket)
	basket:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			buying = nil
			ClearCursor()
		else
			DropInBasket()
		end
	end)
	basket:SetScript("OnUpdate", function(self)
		if ns.Bags:ControllerForeverWindow() ~= self.over then -- closed in the meantime
			self:Hide()
		end
	end)
end

local function UpdateBasket(kind)
	local bags = kind == "merchant" and buying and ns.Bags:ControllerForeverWindow()
	if bags then
		if not basket then
			BuildBasket()
		end
		basket.over = bags
		basket:ClearAllPoints()
		basket:SetAllPoints(bags)
		basket.text:SetText("Drop it here to buy it for " .. UI.ShortMoney(buying.price))
	end
	if basket then
		basket:SetShown(bags and true or false)
	end
end

local function Update()
	local kind = ns.window:IsShown() and Held() or nil
	if buying and kind ~= "merchant" then
		ns:Fire("DRAGGED_TO_BAGS", buying) -- it may have been dropped elsewhere; whoever listens waits for it to arrive
		buying = nil
	end
	if kind and not catcher then
		Build()
	end
	if catcher then
		catcher.text:SetText(kind == "merchant" and "Drop it in your bags to buy it" or "Drop it here to sell it")
		catcher:SetShown(kind ~= nil)
	end
	UpdateBasket(kind)
end

-- From a tile on the Buy tab. What needs a question or a choice first opens the picker instead, because the bags would
-- buy it at once.
function Drag:Buy(item)
	if ns:AsksBeforeBuying(item) or not item.affordable then
		ns:BuyOne(item)
	elseif not ns.BulkBuy:IsBuying() and GetMerchantItemID(item.index) == item.itemID then
		buying = item
		PickupMerchantItem(item.index)
		Update()
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CURSOR_CHANGED")
frame:SetScript("OnEvent", Update)
ns:On("WINDOW_SHOWN", Update)
ns:On("WINDOW_HIDDEN", function()
	if buying then
		buying = nil
		ClearCursor()
	end
	Update()
end)
