-- Stand-in for the game client: frames with real anchor maths, a vendor, bags and money.
-- It proves the addon's logic and layout, not that the real client behaves this way.
local M = { time = 0, calls = {}, sounds = {}, chat = {}, errors = {} }
local W, H = tonumber(os.getenv("SCREEN_W")) or 1600, tonumber(os.getenv("SCREEN_H")) or 900
M.regions = {}

local R = {}
local noop = function() end
local function method(self, k)
	if R[k] then return R[k] end
	error("mock: no method " .. tostring(k) .. " on " .. tostring(rawget(self, "kind")), 2)
end
local meta = { __index = function(self, k)
	local v = R[k]; if v then return v end
	if type(k) == "string" and k:match("^[A-Z]") and not k:match("^SmartNav") then return method(self, k) end
end }
local order = 0
local function New(kind, name, parent)
	order = order + 1
	local r = setmetatable({ kind = kind, name = name, parent = parent, points = {}, shown = true, scale = 1, alpha = 1,
		scripts = {}, hooks = {}, events = {}, order = order, w = 0, h = 0, level = parent and (parent.level or 0) + 1 or 0 }, meta)
	M.regions[#M.regions + 1] = r
	if name then _G[name] = r end
	return r
end
function R:CreateTexture(_, layer) local t = New("Texture", nil, self); t.layer = layer or "ARTWORK"; t.level = self.level; return t end
function R:CreateFontString(_, layer) local t = New("FontString", nil, self); t.layer = layer; t.level = self.level; t.color4 = {1,1,1,1}; t.size = 12; t.text = ""; return t end
function R:SetSize(w, h) self.w, self.h = w, h end
function R:SetWidth(w) self.w = w end
function R:SetHeight(h) self.h = h end
function R:SetScale(s) self.scale = s end
function R:GetScale() return self.scale end
function R:SetIgnoreParentScale(on) self.ownScale = on end
function R:GetChildren() local list = {}; for _, r in ipairs(M.regions) do if r.parent == self and r.kind ~= "Texture" and r.kind ~= "FontString" and r.kind ~= "MaskTexture" then list[#list + 1] = r end end return unpack(list) end
function R:GetEffectiveScale() local s, f = 1, self; while f do s = s * (f.scale or 1); f = not f.ownScale and f.parent or nil end return s end
function R:SetPoint(p, a, b, c, d)
	local rel, rp, x, y
	if type(a) == "number" then rel, rp, x, y = self.parent, p, a, b
	elseif a == nil then rel, rp, x, y = self.parent, p, 0, 0
	elseif type(b) == "string" then rel, rp, x, y = a, b, c or 0, d or 0
	else rel, rp, x, y = a, p, b or 0, c or 0 end
	for i, q in ipairs(self.points) do if q[1] == p then self.points[i] = { p, rel, rp, x, y } return end end
	self.points[#self.points + 1] = { p, rel, rp, x, y }
end
function R:SetAllPoints(o) o = o or self.parent; self.points = { { "TOPLEFT", o, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, 0 } } end
function R:ClearAllPoints() self.points = {} end
function R:GetPoint(i) local q = self.points[i or 1]; if q then return q[1], q[2], q[3], q[4], q[5] end end
local function at(p, l, b, w, h)
	local x = p:find("LEFT") and l or p:find("RIGHT") and l + w or l + w / 2
	local y = p:find("TOP") and b + h or p:find("BOTTOM") and b or b + h / 2
	return x, y
end
-- rect in screen pixels: left, bottom, width, height
function R:Rect()
	if self == UIParent then return 0, 0, W, H end
	local s = self:GetEffectiveScale()
	local w, h = self.w * s, self.h * s
	if self.kind == "FontString" then
		if self.w == 0 then w = self:GetStringWidth() * s end
		if self.h == 0 then h = self.size * 1.2 * s * self:Lines() end
	end
	local L, Rr, T, B, CX, CY
	for _, q in ipairs(self.points) do
		local rl, rb, rw, rh = q[2]:Rect()
		if not rl then return end
		local x, y = at(q[3], rl, rb, rw, rh)
		x, y = x + q[4] * s, y + q[5] * s
		if q[1]:find("LEFT") then L = x elseif q[1]:find("RIGHT") then Rr = x else CX = x end
		if q[1]:find("TOP") then T = y elseif q[1]:find("BOTTOM") then B = y else CY = y end
	end
	if #self.points == 0 then return end
	if L and Rr then w = Rr - L elseif Rr then L = Rr - w elseif not L then L = CX - w / 2 end
	if T and B then h = T - B elseif T then B = T - h elseif not B then B = CY - h / 2 end
	return L, B, w, h
end
function R:GetRect() local l, b, w, h = self:Rect(); local s = self:GetEffectiveScale(); if l then return l / s, b / s, w / s, h / s end end
function R:GetLeft() return (self:GetRect()) end
function R:GetBottom() return select(2, self:GetRect()) end
function R:GetRight() local l, _, w = self:GetRect(); return l and l + w end
function R:GetTop() local _, b, _, h = self:GetRect(); return b and b + h end
function R:GetWidth() local l, _, w = self:GetRect(); return l and w or self.w end
function R:GetHeight() local l, _, _, h = self:GetRect(); return l and h or self.h end
function R:GetSize() return self:GetWidth(), self:GetHeight() end
local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW")) end
function R:GetStringWidth() local m = 0; for line in (plain(self.text) .. "\n"):gmatch("(.-)\n") do m = math.max(m, #line * self.size * (M.letter or 0.52)) end return m end
function R:Lines()
	local n = 0
	for line in (plain(self.text) .. "\n"):gmatch("(.-)\n") do
		local fit = self.w > 0 and not self.noWrap and self.w / (self.size * 0.52) or 1e9
		local used = 0; n = n + 1
		for word in line:gmatch("%S+") do if used > 0 and used + 1 + #word > fit then n = n + 1; used = #word else used = used + (used > 0 and 1 or 0) + #word end end
	end
	return math.min(n, self.maxLines or 1e9)
end
function R:GetStringHeight() return self.text == "" and 0 or self.size * 1.2 * self:Lines() end
function R:SetWordWrap(w) self.noWrap = not w end
function R:SetMaxLines(n) self.maxLines = n end
function R:SetScrollChild(c) self.child = c; c.parent = self; c.points = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end
function R:SetVerticalScroll(y) self.scroll = y; self.child.points[1][5] = y end
function R:SetText(t) self.text = t == nil and "" or tostring(t); if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end end
function R:GetText() return self.text or "" end
function R:SetFormattedText(f, ...) self.text = f:format(...) end
function R:SetFont(_, size, flags) self.size, self.flags = size, flags end
function R:SetTextColor(r, g, b, a) assert(type(r) == "number"); self.color4 = { r, g, b, a or 1 } end
function R:SetJustifyH(j) self.justify = j end
function R:SetColorTexture(r, g, b, a) assert(type(r) == "number"); self.fill4 = { r, g, b, a or 1 }; self.tex = nil; self.vertex = nil end
function R:SetTexture(t) self.tex = t; self.fill4 = nil end
function R:SetAtlas(t) self.tex = "atlas:" .. t end
function R:SetVertexColor(r, g, b, a) assert(type(r) == "number"); self.vertex = { r, g, b, a or 1 } end
function R:CreateMaskTexture() local t = self:CreateTexture(); t.kind = "MaskTexture"; return t end
function R:AddMaskTexture(m) assert(m.kind == "MaskTexture"); self.mask = m end
function R:SetTextureSliceMargins(l, t, r, b) assert(l and t and r and b); self.slice = l end
function R:SetTextureSliceMode(m) assert(m) end
function R:SetHorizTile(on) self.tiled = on end
function R:SetVertTile(on) self.tiled = on end
function R:SetTexCoord(...) assert(select("#", ...) == 4 or select("#", ...) == 8); self.coord = { ... } end
function R:SetGradient(way, from, to) assert(way == "VERTICAL" and from and to); self.gradient = { from, to } end
function R:SetParent(p) self.parent = p; self.level = p.level + 1 end
function CreateColor(r, g, b, a) return { r, g, b, a } end
function hooksecurefunc(t, k, f) if type(t) == "string" then t, k, f = _G, t, k end; local was = t[k]; t[k] = function(...) local r = { was(...) }; f(...); return unpack(r) end end
function R:SetDesaturated(d) self.desat = d end
function R:SetAlpha(a) self.alpha = a end
function R:SetHighlightTexture() end
function R:GetCenter() local l, b, w, h = self:Rect(); local s = self:GetEffectiveScale(); return (l + w / 2) / s, (b + h / 2) / s end
function R:AddLine() end
function R:GetAlpha() return self.alpha or 1 end
function R:SetFrameLevel(l) self.level = l end
function R:GetFrameLevel() return self.level end
function R:SetFrameStrata(s) self.strata = s end
function R:GetFrameStrata() return self.strata or "MEDIUM" end
function R:GetParent() return self.parent end
function R:GetName() return self.name end
function R:GetObjectType() return self.kind end
function R:HasFocus() return self.focused or false end
function R:SetScript(n, f) self.scripts[n] = f end
function R:GetScript(n) return self.scripts[n] end
function R:HookScript(n, f) self.hooks[n] = self.hooks[n] or {}; table.insert(self.hooks[n], f) end
function R:Run(n, ...) if self.scripts[n] then self.scripts[n](self, ...) end for _, f in ipairs(self.hooks[n] or {}) do f(self, ...) end end
function R:RegisterEvent(e) self.events[e] = true end
function R:UnregisterEvent(e) self.events[e] = nil end
function R:UnregisterAllEvents() self.events = {} end
function R:IsShown() return self.shown end
function R:IsVisible() local f = self; while f do if not f.shown then return false end f = f.parent end return true end
function R:Show() if not self.shown then self.shown = true; if self:IsVisible() then self:Run("OnShow") end end end
function R:Hide() if self.shown then local v = self:IsVisible(); self.shown = false; if v then self:Run("OnHide") end end end
function R:SetShown(s) if s then self:Show() else self:Hide() end end
function R:SetPropagateKeyboardInput(p) assert(not M.combat, "SetPropagateKeyboardInput in combat"); self.propagate = p end
for _, k in ipairs({ "SetShadowOffset", "SetShadowColor", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetToplevel",
	"EnableMouse", "SetMovable", "SetClampedToScreen", "RegisterForDrag", "RegisterForClicks", "EnableMouseWheel",
	"SetAutoFocus", "SetNumeric", "SetMaxLetters", "HighlightText", "ClearFocus", "EnableGamePadButton", "StartMoving", "SetMouseClickEnabled", "StopMovingOrSizing", "SetJustifyV" }) do R[k] = noop end
function CreateFrame(kind, name, parent) local f = New(kind, name, parent); if kind == "EditBox" then f.text = ""; f.size = 12; f.color4 = {1,1,1,1} end return f end
UIParent = New("Frame", "UIParent"); UIParent.w, UIParent.h = W, H
function R:EnableGamePadStick(on) self.sticks = on end
GAMEPAD_STICK_RIGHT_VERTICAL, GAMEPAD_STICK_RIGHT_HORIZONTAL = "<right-stick-vertical>", "<right-stick-horizontal>"
MerchantFrame = CreateFrame("Frame", "MerchantFrame", UIParent); MerchantFrame.shown = false
MerchantFrame:SetSize(336, 444); MerchantFrame:SetPoint("TOPLEFT", 16, -116)
-- As in Blizzard's MerchantFrame.lua: it opens the bags, and is focused after them. M.route is the code our addon replaces.
MerchantFrame:SetScript("OnShow", function(f) OpenAllBags(f) end)
MerchantFrame:SetScript("OnHide", function(f) CloseMerchant(); CloseAllBags(f) end)
function MerchantFrame_MerchantShow() MerchantFrame:Show(); if MerchantFrame:IsShown() then M.focus(MerchantFrame) end end
function MerchantFrame_MerchantClosed() MerchantFrame:Hide(); M.focus(nil) end

-- Globals
UISpecialFrames = {}
STANDARD_TEXT_FONT = "font"; NUM_BAG_SLOTS = 4; NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
LE_LOOT_FILTER_ALL, LE_LOOT_FILTER_CLASS, LE_LOOT_FILTER_BOE, LE_LOOT_FILTER_SPEC1 = 1, 2, 3, 5; ITEM_BIND_ON_EQUIP = "Binds when equipped"; ERR_NOT_ENOUGH_MONEY = "You don't have enough money."
SOUNDKIT = setmetatable({}, { __index = function(_, k) return k end })
Enum = { UITextureSliceMode = { Stretched = 0, Tiled = 1 }, PlayerInteractionType = { Merchant = 5 }, TooltipDataLineType = { None = 0, SellPrice = 11, ItemName = 22, Separator = 23 } }
ITEM_MOD_STRENGTH_SHORT, ITEM_MOD_STAMINA_SHORT, ITEM_MOD_AGILITY_SHORT = "Strength", "Stamina", "Agility"
ITEM_QUALITY_COLORS = { [0] = { r = .62, g = .62, b = .62 }, { r = 1, g = 1, b = 1 }, { r = .12, g = 1, b = 0 }, { r = 0, g = .44, b = .87 }, { r = .64, g = .21, b = .93 } }
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) table.insert(M.chat, t) end }
UIErrorsFrame = { AddMessage = function(_, t) table.insert(M.errors, t) end }
function CopyTable(t) local c = {}; for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert = table.insert
function securecallfunction(f, ...) return f(...) end
function geterrorhandler() return function(e) M.lastError = e end end
function PlaySound(s) table.insert(M.sounds, s) end
function InCombatLockdown() return M.combat or false end
function IsModifiedClick() return false end
function IsShiftKeyDown() return false end
function HandleModifiedItemClick() return false end
function GetCursorPosition() return M.cx or 0, M.cy or 0 end
function GetTime() return M.time end
function StaticPopup_IsAnyDialogShown() return M.popup or false end
C_Spell = C_Spell or {}; C_Spell.GetSpellName = function(id) return ({ [433] = "Food", [430] = "Drink", [11007] = "Weak Alcohol", [11008] = "Standard Alcohol", [11009] = "Strong Alcohol", [11629] = "Potent Alcohol" })[id] end
function UnitLevel() return M.level or 60 end
function UnitClass() return "Druid", M.class or "DRUID" end
function UnitName() return "Zarena Cromwind" end
function GetRealmName() return "Forever" end
C_ClassColor = { GetClassColor = function(c) local t = { WARRIOR = { r = .78, g = .61, b = .43 }, PALADIN = { r = .96, g = .55, b = .73 }, HUNTER = { r = .67, g = .83, b = .45 }, ROGUE = { r = 1, g = .96, b = .41 }, WARLOCK = { r = .53, g = .53, b = .93 }, DRUID = { r = 1, g = .49, b = .04 }, SHAMAN = { r = 0, g = .44, b = .87 }, MAGE = { r = .25, g = .78, b = .92 }, PRIEST = { r = 1, g = 1, b = 1 } }; return t[c] end }
C_Texture = { GetAtlasInfo = function() return nil end }
C_Timer = { After = function(t, f) M.timers = M.timers or {}; table.insert(M.timers, { M.time + t, f }) end,
	NewTimer = function(t, f) local e = { M.time + t, f }; e.Cancel = function() e.dead = true end; M.timers = M.timers or {}; table.insert(M.timers, e); return e end }
C_AddOns = { IsAddOnLoaded = function(n) return M.loaded and M.loaded[n] or false end }
C_CurrencyInfo = { GetCoinTextureString = function(c) local g, s, r = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local o = {}; if g > 0 then o[#o + 1] = g .. "|Tgold:0|t" end; if s > 0 then o[#o + 1] = s .. "|Tsilver:0|t" end; if r > 0 or #o == 0 then o[#o + 1] = r .. "|Tcopper:0|t" end
	return table.concat(o, " ") end, GetCurrencyInfo = function() return { quantity = 0 } end }
bit = bit or { band = function(a, b) local r, p = 0, 1; while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end }

-- World
M.items, M.stock, M.bags, M.buyback, M.money = {}, {}, {}, {}, 0
function M.Item(id, name, class, quality, sell, stack) M.items[id] = { id = id, name = name, class = class, quality = quality, sell = sell or 0, stack = stack or 1 } end
local function idOf(x) return type(x) == "number" and x or tonumber(tostring(x):match("item:(%d+)")) end
local function link(id) return ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(id, M.items[id].name) end
C_Item = {
	IsDressableItemByID = function(x) local i = M.items[idOf(x)]; return i ~= nil and (i.class == 2 or i.class == 4) end,
	GetItemInfo = function(x) local i = M.items[idOf(x)]; if i and not i.unloaded then return i.name, link(i.id), i.quality, i.level or 1, i.needs or 0, "", i.sub or "Item", i.stack, i.loc or "", i.id, i.sell, i.class, i.subclass or 0, 0, 0, i.set, false end end,
	GetItemSpell = function(x) local i = M.items[idOf(x)]; if i and i.spell and not i.unloaded then return i.spell, i.spellID or 1 end end,
	GetItemSetInfo = function(id) return M.sets and M.sets[id] or "" end,
	GetItemStats = function(l) return M.items[idOf(l)].stats end,
	GetItemInfoInstant = function(x) local i = M.items[idOf(x)]; if i then return i.id, "", "", i.loc or "", i.id, i.class, i.subclass or 0 end end,
	GetItemMaxStackSizeByID = function(id) return M.items[id].stack end, GetItemFamily = function() return 0 end,
	GetItemCount = function(x) local n = 0; for _, b in pairs(M.bags) do for _, s in pairs(b) do if type(s) == "table" and s.id == idOf(x) then n = n + s.n end end end return n end,
}
function M.SetBag(bag, size) M.bags[bag] = { size = size } end
C_Container = {
	GetContainerNumSlots = function(b) return M.bags[b] and M.bags[b].size or 0 end,
	GetContainerNumFreeSlots = function(b) local n = 0; for s = 1, M.bags[b] and M.bags[b].size or 0 do if not M.bags[b][s] then n = n + 1 end end return n, 0 end,
	GetContainerItemInfo = function(b, s) local x = M.bags[b] and M.bags[b][s]; if x then local i = M.items[x.id]
		return { iconFileID = i.id, stackCount = x.n, isLocked = false, quality = i.quality, hyperlink = link(i.id), hasNoValue = i.sell == 0, itemID = i.id, itemName = i.name } end end,
	GetContainerItemPurchaseInfo = function() return nil end,
	UseContainerItem = function(b, s) assert(M.vendor, "used an item away from a vendor"); local x = M.bags[b][s]; table.insert(M.calls, "sell:" .. x.id)
		M.money = M.money + M.items[x.id].sell * x.n; M.bags[b][s] = nil; table.insert(M.buyback, x); M.Fire("BAG_UPDATE_DELAYED"); M.Fire("MERCHANT_UPDATE"); M.Fire("PLAYER_MONEY") end,
}
-- What the client's tooltips say, as data.
M.nextTip = 0
local function Tip(id)
	if not id then return end
	local i = M.items[id]; M.nextTip = M.nextTip + 1
	local white, green = { r = 1, g = 1, b = 1 }, { r = 0, g = 1, b = 0 }
	local lines = { { type = 22, leftText = i.name, leftColor = white } }
	for _, t in ipairs(i.text or { "Item text" }) do lines[#lines + 1] = { type = 0, leftText = t[1] or t, rightText = t[2], leftColor = t.green and green or white, rightColor = white } end
	lines[#lines + 1] = { type = 11, leftText = "Sell Price" }
	return { lines = lines, dataInstanceID = M.nextTip }
end
M.worn = {}
function GetInventoryItemLink(_, slot) return M.worn[slot] and link(M.worn[slot]) end
C_TooltipInfo = { GetMerchantItem = function(i) return Tip(M.stock[i].id) end, GetBuybackItem = function(i) return Tip(M.buyback[i].id) end,
	GetBagItem = function(b, s) return Tip(M.bags[b][s] and M.bags[b][s].id) end, GetInventoryItem = function(_, s) return Tip(M.worn[s]) end,
	GetHyperlink = function(l) return Tip(idOf(l)) end }
function GetMoney() return M.money end
function GetMerchantNumItems() return #M.stock end
function GetMerchantItemID(i) return M.stock[i] and M.stock[i].id end
function GetMerchantItemLink(i) return M.stock[i] and link(M.stock[i].id) end
function GetMerchantItemMaxStack(i) return M.items[M.stock[i].id].stack end
function CanAffordMerchantItem(i) return M.money >= M.stock[i].price end
function GetMerchantItemCostInfo() return 0 end
function GetMerchantItemCostItem() end
M.filter = 2
function ResetSetMerchantFilter() M.filter = 2 end
function SetMerchantFilter(f) assert(f); M.filter = f end
function GetMerchantFilter() return M.filter end
function UnitSex() return 2 end
function GetNumSpecializations() return #(M.specs or {}) end
C_SpecializationInfo = { GetSpecializationInfo = function(i) return i, M.specs[i] end }
C_GameRules = { IsGameRuleActive = function(rule) assert(rule == 77); return M.noFilter or false end }
Enum.GameRule = { MerchantFilterDisabled = 77 }
-- What the mouse holds: { "item", bag, slot } or { "merchant", index }.
function M.Hold(what) M.held = what; M.Fire("CURSOR_CHANGED") end
function GetCursorInfo() return M.held and M.held[1] end
function ClearCursor() if M.held then M.Hold(nil) end end
C_Cursor = { GetCursorItem = function() local h = M.held; if h and h[1] == "item" then return { GetBagAndSlot = function() return h[2], h[3] end } end end }
function PickupMerchantItem(i)
	if i == 0 then local h = assert(M.held); table.insert(M.calls, "drop:" .. M.bags[h[2]][h[3]].id); M.held = nil; M.dropped = h; M.Fire("CURSOR_CHANGED") else M.Hold({ "merchant", i }) end
end
C_MerchantFrame = {
	GetMerchantCurrencies = function() return M.currencies or {} end,
	GetItemInfo = function(i) local s = M.stock[i]; local x = M.items[s.id]; return { name = x.name, texture = x.id, price = s.price, stackCount = s.batch or 1, numAvailable = s.avail or -1, isPurchasable = true, isUsable = s.usable ~= false, hasExtendedCost = false } end,
	GetBuybackItemID = function(i) return M.buyback[i].id end, IsSellAllJunkEnabled = function() return false end, SellAllJunkItems = function() end,
}
function BuyMerchantItem(i, n)
	assert(M.vendor); local s = M.stock[i]; local x = M.items[s.id]; n = n or s.batch or 1
	table.insert(M.calls, ("buy:%d:%d"):format(s.id, n)); assert(n <= math.max(x.stack, s.batch or 1), "over the per-call limit")
	local cost = s.price * n / (s.batch or 1); if cost > M.money then return end; M.money = M.money - cost
	for b = 0, 5 do for slot = 1, M.bags[b] and M.bags[b].size or 0 do if n > 0 then local c = M.bags[b][slot]
		if not c then local put = math.min(n, x.stack); M.bags[b][slot] = { id = s.id, n = put }; n = n - put elseif c.id == s.id and c.n < x.stack then local put = math.min(n, x.stack - c.n); c.n = c.n + put; n = n - put end end end end
	M.pending = true
end
function GetNumBuybackItems() return #M.buyback end
function GetBuybackItemInfo(i) local x = M.buyback[i]; if x then local t = M.items[x.id]; return t.name, t.id, t.sell * x.n, x.n, -1, true, true end end
function GetBuybackItemLink(i) return M.buyback[i] and link(M.buyback[i].id) end
function BuybackItem(i) table.insert(M.calls, "buyback:" .. M.buyback[i].id); local x = table.remove(M.buyback, i); M.money = M.money - M.items[x.id].sell * x.n; M.bags[0][M.bags[0].size] = x; M.Fire("MERCHANT_UPDATE") end
function CanMerchantRepair() return M.repair ~= nil end
function GetRepairAllCost() return M.repair or 0, (M.repair or 0) > 0 end
function CanGuildBankRepair() return false end
function RepairAllItems(g) table.insert(M.calls, "repair:" .. tostring(g)); M.money = M.money - M.repair; M.repair = 0; M.Fire("UPDATE_INVENTORY_DURABILITY") end
C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function() return M.vendor or false end }
function RegisterPlayerInteraction(t, info) assert(type(info.frame) == "string" and _G[info.frame]); M.interaction = info end
M.interaction = { showFunc = MerchantFrame_MerchantShow, hideFunc = MerchantFrame_MerchantClosed }
function CloseMerchant() if M.vendor then M.vendor = false; M.closed = (M.closed or 0) + 1; M.Fire("MERCHANT_CLOSED"); M.interaction.hideFunc() end end

-- The game's bags: one window at the bottom right, as wide as M.bagWide.
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent); ContainerFrameCombinedBags.shown = false
ContainerFrameCombinedBags:SetPoint("BOTTOMRIGHT", -4, 85); ContainerFrameCombinedBags:SetSize(400, 500)
function OpenAllBags(f) if not ContainerFrameCombinedBags:IsShown() then M.bagOwner = f; ContainerFrameCombinedBags:Show(); M.focusBags() end; assert(M.gamepadUI == false or not f or f ~= M.ns.window, "blocked: addon code opened the bags in the gamepad UI") end
function CloseAllBags(f) if f and f ~= M.bagOwner then return end; M.bagOwner = nil; ContainerFrameCombinedBags:Hide(); if GamepadMode and GamepadMode.FrameControlsManager.focusedFrame == ContainerFrameCombinedBags then M.focus(nil) end end
function M.focus(f) GamepadMode = { FrameControlsManager = { isUIFocused = f ~= nil and M.gamepadUI ~= false, focusedFrame = M.gamepadUI ~= false and f or nil } } end
function M.focusBags() M.focus(ContainerFrameCombinedBags) end
C_InputInterfaceStyle = { GetCurrentStyle = function() return M.gamepadUI == false and 0 or 1 end }
Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
InputFunctionBindingButton_PADRTRIGGER = { press = function() M.focus(ContainerFrameCombinedBags) end }
InputFunctionBindingButton_PADLTRIGGER = { press = function() M.focus(MerchantFrame) end }
function SetOverrideBindingClick(_, _, key, button) assert(not M.combat); M.bind = _G[button]; assert(key == "PADBACK") end
function ClearOverrideBindings() assert(not M.combat); M.bind = nil end
GameTooltip = GameTooltip or CreateFrame("Frame", "GameTooltip", UIParent); GameTooltip.shown = false; GameTooltip.GetOwner = function(t) return t.owner end
SmartNavigation = CreateFrame("Frame", "SmartNavigation", UIParent)
GameTooltip.SetOwner = function(t, o) t.owner = o end; GameTooltip.SetText = noop
Minimap = CreateFrame("Frame", "Minimap", UIParent); Minimap:SetSize(200, 200); Minimap:SetPoint("TOPRIGHT", -20, -20)
AddonCompartmentFrame = { list = {}, RegisterAddon = function(t, a) table.insert(t.list, a) end }

function M.Fire(e, ...) for _, f in ipairs(M.regions) do if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end end end
function M.Tick(t)
	M.time = M.time + t
	if M.pending then M.pending = nil; M.Fire("BAG_UPDATE_DELAYED"); M.Fire("PLAYER_MONEY") end
	local due = M.timers or {}; M.timers = {}
	for _, e in ipairs(due) do if not e.dead then if e[1] <= M.time then e[2]() else table.insert(M.timers, e) end end end
	for _, f in ipairs(M.regions) do if (f.scripts.OnUpdate or f.hooks.OnUpdate) and f:IsVisible() then f:Run("OnUpdate", t) end end
end
local PADS = { A = "PAD1", B = "PAD2", X = "PAD3", Y = "PAD4", LB = "PADLSHOULDER", RB = "PADRSHOULDER", LT = "PADLTRIGGER", RT = "PADRTRIGGER", UP = "PADDUP", DOWN = "PADDDOWN", RS = "PADRSTICK", LS = "PADLSTICK", MENU = "PADFORWARD", VIEW = "PADBACK", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT" }
-- One press on the pad. Returns true when the window took it.
function M.Press(key, hold)
	key = M.ns.UI.SwapShoulders(key) -- tests name buttons by what they do: RT is the next tab
	local took = false
	local there = {} -- a frame that this press brings up doesn't get it too
	for _, f in ipairs(M.regions) do if f.scripts.OnGamePadButtonDown and f:IsVisible() then there[#there + 1] = f end end
	for _, f in ipairs(there) do local s = f.scripts.OnGamePadButtonDown
		if not took and f:IsVisible() then s(f, PADS[key] or key); took = not f.propagate; if hold then for _ = 1, hold do M.Tick(0.1) end end; if f.scripts.OnGamePadButtonUp then f.scripts.OnGamePadButtonUp(f, PADS[key] or key) end end end
	if key == "VIEW" and not took and M.bind then M.bind.press() end
	M.Tick(0.02)
	return took
end
-- The right stick, up or down, left or right (y, x from -1 to 1). Returns true if the window took it, so that the camera stands still.
function M.Stick(y, name, x)
	for _, f in ipairs(M.regions) do if f.scripts.OnGamePadStick and f.sticks and f:IsVisible() then
		local pass = f.scripts.OnGamePadStick(f, name or "Camera", x or 0, y, 1); M.Tick(0.02); return not pass
	end end
	return false
end
function M.Talk() M.vendor = true; M.interaction.showFunc(); M.Tick(0.02) end

-- The docked tooltip module uses the client's tooltip code; tests/tooltip.py checks it. Here it only records calls.
M.tip = {}
VendorTooltipDock = { Attach = function(_, f, o) M.tip.side = o.side; M.tip.insets = o.insets; M.tip.limits, M.tip.gap = o.limits or {}, o.gap end, Refresh = noop, Hide = function() M.tip.now = nil end,
	ShowWorn = function(_, o, a, b) M.tip.now = "worn:" .. a .. (b and "," .. b or ""); return true end,
	ShowMerchantItem = function(_, o, i) assert(o:IsVisible() or true); M.tip.now = "buy:" .. i end, ShowBuybackItem = function(_, o, i) M.tip.now = "buyback:" .. i end, ShowHyperlink = function(_, o, l) M.tip.now = "link:" .. idOf(l) end, ShowBagItem = function(_, o, b, s) M.tip.now = "bag:" .. b .. ":" .. s end }

function M.Load(root, extra)
	local ns = {}
	for line in io.lines(root .. "/Forvender.toc") do
		line = line:gsub("\r", "")
		if line:match("%.lua$") then assert(loadfile(root .. "/" .. line:gsub("\\", "/")))("Forvender", ns) end
	end
	if extra then extra(ns) end
	ns.defaults.sort = M.sort or "vendor"
	M.ns = ns
	M.Fire("ADDON_LOADED", "Forvender"); M.Fire("PLAYER_LOGIN")
	return ns
end
-- A vendor with nothing but cloth: three matching sets, and pieces that belong to none.
function M.Tailor()
	M.stock = {}
	local id = 100
	local function Add(name, loc, level, price, set)
		id = id + 1; M.Item(id, name, 4, 1, math.floor(price / 5)); local i = M.items[id]; i.subclass, i.sub, i.loc, i.level, i.set = 1, "Cloth", "INVTYPE_" .. loc, level, set
		M.stock[#M.stock + 1] = { id = id, price = price }
	end
	for _, s in ipairs({ { "Woven", 9, "Boots" }, { "Heavy Weave", 17, "Shoes" }, { "Thick Cloth", 22, "Shoes" } }) do
		local n, l = s[1], s[2]
		Add(n .. " Belt", "WAIST", l - 5, l * 30); Add(n .. " Vest", "CHEST", l, l * 103); Add(n .. " Gloves", "HAND", l - 3, l * 41); Add(n .. " " .. s[3], "FEET", l - 4, l * 55); Add(n .. " Bracers", "WRIST", l - 4, l * 33); Add(n .. " Pants", "LEGS", l - 1, l * 97)
	end
	Add("Embroidered Hat", "HEAD", 23, 2417); Add("Linen Cloak", "CLOAK", 9, 180); Add("Brown Linen Shirt", "BODY", 1, 50)
end

-- Whole shops, with the real item ids. { id, name, class, subclass, item level, level it takes, spell, price }
local function Food(id, name, need, price) return { id, name, 0, 5, need < 5 and 5 or need + 10, need, "Food", price or need * 20 + 25 } end
local function Drink(id, name, need) return { id, name, 0, 5, need < 5 and 5 or need + 10, need, "Drink", need * 20 + 25 } end
M.shops = {
	inn = { { 2723, "Bottle of Dalaran Noir", 0, 5, 1, 0, "Weak Alcohol", 50 }, Food(4601, "Soft Banana Bread", 35), Drink(1179, "Ice Cold Milk", 5), Food(4540, "Tough Hunk of Bread", 1), Drink(1645, "Moonberry Juice", 35),
		Food(4541, "Freshly Baked Bread", 5), Drink(159, "Refreshing Spring Water", 1), Food(4542, "Moist Cornbread", 15), Drink(1205, "Melon Juice", 15), Food(4544, "Mulgore Spice Bread", 25), Drink(1708, "Sweet Nectar", 25),
		{ 2593, "Flask of Stormwind Tawny", 0, 5, 15, 0, "Standard Alcohol", 150 }, Food(8950, "Homemade Cherry Pie", 45), Drink(8766, "Morning Glory Dew", 45) },
	reagents = { { 17030, "Ankh", 15, 1, 30, 0, nil, 2000 }, { 17028, "Holy Candle", 15, 1, 48, 0, nil, 700 }, { 17029, "Sacred Candle", 15, 1, 56, 0, nil, 1000 }, { 17034, "Maple Seed", 15, 1, 20, 0, nil, 200 }, { 17021, "Wild Berries", 15, 1, 50, 0, nil, 700 },
		{ 17026, "Wild Thornroot", 15, 1, 60, 0, nil, 1000 }, { 17031, "Rune of Teleportation", 15, 1, 20, 0, nil, 1000 }, { 17032, "Rune of Portals", 15, 1, 40, 0, nil, 2000 }, { 17020, "Arcane Powder", 15, 1, 56, 0, nil, 1000 }, { 17033, "Symbol of Divinity", 15, 1, 30, 0, nil, 2000 },
		{ 21177, "Symbol of Kings", 15, 1, 52, 0, nil, 3000 }, { 5565, "Infernal Stone", 15, 1, 50, 0, nil, 5000 }, { 16583, "Demonic Figurine", 15, 1, 60, 0, nil, 10000 }, { 5140, "Flash Powder", 15, 1, 20, 0, nil, 25 } },
	trade = { { 2901, "Mining Pick", 2, 14, 4, 0, nil, 81 }, { 5956, "Blacksmith Hammer", 2, 14, 5, 0, nil, 16 }, { 7005, "Skinning Knife", 2, 15, 4, 0, nil, 82 }, { 6256, "Fishing Pole", 2, 20, 1, 0, nil, 23 }, { 2320, "Coarse Thread", 7, 0, 5, 0, nil, 10 }, { 8343, "Heavy Silken Thread", 7, 0, 40, 0, nil, 2000 },
		{ 2321, "Fine Thread", 7, 0, 10, 0, nil, 100 }, { 4291, "Silken Thread", 7, 0, 20, 0, nil, 500 }, { 2604, "Red Dye", 7, 0, 10, 0, nil, 50 }, { 2324, "Bleach", 7, 0, 5, 0, nil, 25 }, { 2325, "Black Dye", 7, 0, 25, 0, nil, 1000 }, { 3371, "Empty Vial", 7, 0, 1, 0, nil, 20 }, { 3372, "Leaded Vial", 7, 0, 20, 0, nil, 200 },
		{ 8925, "Crystal Vial", 7, 0, 40, 0, nil, 2500 }, { 2678, "Mild Spices", 7, 0, 1, 0, nil, 10 }, { 2692, "Hot Spices", 7, 0, 15, 0, nil, 40 }, { 4289, "Salt", 7, 0, 15, 0, nil, 50 }, { 6530, "Nightcrawlers", 7, 0, 10, 0, nil, 100 }, { 6529, "Shiny Bauble", 7, 0, 5, 0, nil, 50 },
		{ 2880, "Weak Flux", 7, 0, 10, 0, nil, 100 }, { 3857, "Coal", 7, 0, 30, 0, nil, 500 }, { 3466, "Strong Flux", 7, 0, 30, 0, nil, 2000 }, { 4399, "Wooden Stock", 7, 0, 20, 0, nil, 200 }, { 990001, "Odd Bobbin", 7, 0, 5, 0, nil, 200 } },
	hunter = { { 2512, "Rough Arrow", 6, 2, 5, 1, nil, 10 }, { 2515, "Sharp Arrow", 6, 2, 15, 10, nil, 50 }, { 3030, "Razor Arrow", 6, 2, 30, 25, nil, 300 }, { 11285, "Jagged Arrow", 6, 2, 45, 40, nil, 1000 }, { 2516, "Light Shot", 6, 3, 5, 1, nil, 10 }, { 2519, "Heavy Shot", 6, 3, 15, 10, nil, 50 }, { 3033, "Solid Shot", 6, 3, 30, 25, nil, 300 },
		{ 5439, "Small Quiver", 11, 2, 1, 1, nil, 100 }, { 7278, "Light Leather Quiver", 11, 2, 1, 1, nil, 100 }, { 5441, "Small Shot Pouch", 11, 3, 1, 1, nil, 100 }, { 4496, "Small Brown Pouch", 1, 0, 5, 0, nil, 500 }, { 4498, "Brown Leather Satchel", 1, 0, 15, 0, nil, 2500 }, { 4497, "Heavy Brown Bag", 1, 0, 25, 0, nil, 20000 } },
}
function M.Shop(name)
	M.stock = {}
	for _, x in ipairs(M.shops[name]) do
		local id = x[1]; M.Item(id, x[2], x[3], 1, math.floor(x[8] / 4), 20); local i = M.items[id]; i.subclass, i.level, i.needs, i.spell = x[4], x[5], x[6], x[7]
		M.stock[#M.stock + 1] = { id = id, price = x[8] }
	end
end

function M.World()
	local I = M.Item
	I(1, "Refreshing Spring Water", 0, 1, 1, 20); I(2, "Ice Cold Milk", 0, 1, 6, 20); I(3, "Haunch of Meat", 0, 1, 6, 20); I(4, "Mutton Chop", 0, 1, 25, 20)
	I(5, "Minor Healing Potion", 0, 1, 5, 5); I(6, "Scroll of Stamina", 0, 1, 25, 5); I(7, "Silken Thread", 7, 1, 125, 20); I(8, "Coarse Thread", 7, 1, 2, 20); I(9, "Fine Thread", 7, 1, 25, 20)
	I(10, "Red Dye", 7, 1, 12, 20); I(11, "Bleach", 7, 1, 6, 20); I(12, "Mining Pick", 2, 1, 16); I(13, "Gleaming Claymore", 2, 2, 2400); I(14, "Heavy Leather Belt", 4, 2, 310); I(15, "Cloak of Dusk", 4, 3, 9000)
	I(16, "Rough Arrow", 6, 1, 0, 200); I(17, "Sharp Arrow", 6, 1, 0, 200); I(18, "Pattern: Blue Overalls", 9, 2, 125); I(19, "Recipe: Coyote Steak", 9, 1, 25); I(20, "Brown Leather Satchel", 1, 1, 250); I(21, "Small Brown Pouch", 1, 1, 125)
	I(22, "Skinning Knife", 2, 1, 16); I(23, "Fishing Pole", 2, 1, 4); I(24, "Broken Fang", 15, 0, 6, 5); I(25, "Cracked Bill", 15, 0, 15, 5); I(26, "Quest Letter", 12, 1, 0)
	local function S(id, price, o) o = o or {}; o.id, o.price = id, price; M.stock[#M.stock + 1] = o end
	S(1, 25, { batch = 5 }); S(2, 125, { batch = 5 }); S(3, 125, { batch = 5 }); S(4, 500, { batch = 5 }); S(5, 25); S(6, 100, { avail = 3 })
	S(7, 500); S(8, 10); S(9, 100); S(10, 50); S(11, 25); S(12, 81); S(22, 82); S(23, 23); S(13, 12050); S(14, 1550, { usable = false }); S(15, 445000, { avail = 1 })
	S(16, 10, { batch = 200 }); S(17, 50, { batch = 200 }); S(18, 500, { avail = 1 }); S(19, 100); S(21, 500); S(20, 2500)
	M.money = 252702
	M.SetBag(0, 16); M.SetBag(1, 12)
	M.bags[0][1] = { id = 24, n = 5 }; M.bags[0][2] = { id = 25, n = 3 }; M.bags[0][3] = { id = 26, n = 1 }; M.bags[0][4] = { id = 15, n = 1 }; M.bags[0][5] = { id = 7, n = 18 }; M.bags[1][1] = { id = 13, n = 1 }; M.bags[1][2] = { id = 4, n = 7 }
	M.repair = 1234
	local function More(id, t) for k, v in pairs(t) do M.items[id][k] = v end end
	More(13, { sub = "Two-Handed Swords", loc = "INVTYPE_2HWEAPON", level = 22, stats = { ITEM_MOD_STRENGTH_SHORT = 9, ITEM_MOD_STAMINA_SHORT = 4 },
		text = { "Binds when equipped", { "Two-Hand", "Sword" }, { "38 - 58 Damage", "Speed 3.20" }, "(15.0 damage per second)", "+9 Strength", "+4 Stamina", "Durability 80 / 80", "Requires Level 17" } })
	More(12, { sub = "Miscellaneous", loc = "INVTYPE_WEAPONMAINHAND", level = 4, stats = { ITEM_MOD_STRENGTH_SHORT = 2, ITEM_MOD_AGILITY_SHORT = 3 } })
	More(7, { sub = "Trade Goods", text = { { "Used in tailoring and other crafts.", green = true }, "A fine thread of spun silk." } })
	M.worn[16] = 12
end
return M
