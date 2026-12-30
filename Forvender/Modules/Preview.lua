-- Shows how an item looks on you, inside our window. The game's own dressing room is not used: in the gamepad UI
-- the game blocks addon code from opening its windows, and that one would come up behind ours.
local ADDON, ns = ...

local UI = ns.UI

local Preview = {}
ns.Preview = Preview

local STEP = math.rad(18) -- one press of the D-pad; holding it keeps turning
local FRONT = 0

local model, title, note
local open -- the item on show
local kind, id -- "worn" for gear, else "mount" or "pet" with the number of its looks
local alone = false -- without the rest of your gear
local facing = FRONT

-- What there is to see of an item: "worn", or "mount" or "pet" and the number of its looks. nil for anything else.
local function LooksOf(item)
	if not item or not item.link then
		return nil
	elseif C_Item.IsDressableItemByID(item.link) then
		return "worn"
	end
	local mount = C_MountJournal and C_MountJournal.GetMountFromItem(item.itemID)
	local display = mount and C_MountJournal.GetMountInfoExtraByID(mount)
	if display then
		return "mount", display
	end
	display = C_PetJournal and select(12, C_PetJournal.GetPetInfoByItemID(item.itemID))
	if display then
		return "pet", display
	end
end

function Preview:Can(item)
	local ok, what = pcall(LooksOf, item)
	return ok and what ~= nil
end

-- The model takes a moment to load and may drop what was tried on before that, so this runs again when it has.
local function PutOn()
	if not open or kind ~= "worn" then
		return
	end
	if alone then
		model:Undress()
	end
	local result = model:TryOn(open.link)
	note:SetText((result == nil or result == Enum.ItemTryOnReason.Success) and "" or "The game can't show this on your character.")
end

local function Load()
	note:SetText("")
	if kind == "worn" then
		local native = PlayerUtil and PlayerUtil.ShouldUseNativeFormInModelScene and PlayerUtil.ShouldUseNativeFormInModelScene()
		model:SetAutoDress(true)
		model:SetUnit("player", false, native)
		model:SetSheathed(false) -- weapons in hand
		PutOn()
	else
		model:ClearModel()
		model:SetDisplayInfo(id)
	end
	model:SetFacing(facing)
end

local function Turn(angle)
	facing = facing + angle
	model:SetFacing(facing)
end

local function SetHints()
	local hints = { { "LEFT", "" }, { "RIGHT", "Turn" } }
	if kind == "worn" then
		hints[3] = { "X", alone and "With my gear" or "Only this item" }
	end
	hints[#hints + 1] = { "B", "Back" }
	ns.Hints:Set(hints)
end

local function Build()
	local slot = ns.window.previewSlot
	local root = UI.Card(slot, "bg", "border")
	root:SetAllPoints(slot)
	root:EnableMouse(true)
	model = CreateFrame("DressUpModel", nil, root)
	model:SetPoint("TOPLEFT", 8, -48)
	model:SetPoint("BOTTOMRIGHT", -8, 34)
	model:SetScript("OnModelLoaded", function()
		PutOn()
		model:SetFacing(facing)
	end)
	title = UI.Text(root, 20, "accent")
	title:SetPoint("TOP", 0, -16)
	title:SetWordWrap(false)
	note = UI.Text(root, 14, "bad")
	note:SetPoint("BOTTOM", 0, 12)

	-- With the mouse: drag to turn.
	local from
	model:EnableMouse(true)
	model:SetScript("OnMouseDown", function() from = GetCursorPosition() end)
	model:SetScript("OnMouseUp", function() from = nil end)
	model:SetScript("OnHide", function() from = nil end)
	model:SetScript("OnUpdate", function()
		if from then
			local x = GetCursorPosition()
			Turn((x - from) / 80)
			from = x
		end
	end)
end

-- Returns false when there is nothing to see.
function Preview:Open(item)
	if not self:Can(item) then
		return false
	end
	if not model then
		Build()
	end
	open, alone, facing = item, false, FRONT
	kind, id = LooksOf(item)
	title:SetWidth(ns.window.previewSlot:GetWidth() - 36)
	title:SetText(item.name)
	ns.window.previewSlot:Show()
	ns.Input:Push(self)
	SetHints()
	Load()
	return true
end

function Preview:OnButton(key, isRepeat)
	if key == "LEFT" or key == "RIGHT" then
		Turn(key == "LEFT" and -STEP or STEP)
	elseif isRepeat then
		return
	elseif key == "X" and kind == "worn" then
		alone = not alone
		Load()
		SetHints()
	elseif key == "B" or key == "Y" then
		self:Close()
	end
end

function Preview:Close()
	if open then
		open = nil
		ns.window.previewSlot:Hide()
		ns.Input:Pop(self)
		ns.Hints:Reset()
	end
end
