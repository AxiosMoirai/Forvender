-- lua5.1 tests/beside.lua   (from the project folder; SCREEN_W and SCREEN_H set the screen in the game's units)
-- Where the comparison lands with Controller Forever's bags or the game's bags open: seen, and over neither window.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
local ns = M.Load("Forvender"); local win = ns.window
local stub = VendorTooltipDock; VendorTooltipDock = nil; assert(loadfile("Forvender/Modules/VendorTooltipDock.lua"))(); local Plan = VendorTooltipDock.Plan; VendorTooltipDock = stub
local W, H = UIParent:GetWidth(), UIParent:GetHeight()
local f = CreateFrame("Frame", "CFBags", UIParent); f:SetSize(1180, 700); f.shown = false
local moved = 0; local chosen = 1; local kit = { live = {}, get = function() return chosen end, isOn = function() return true end }
local cf = { frame = f, spec = {} }; kit.live.bags = cf
-- Finds its place like the real one: right of ours and of every frame up to two levels in it, scales ignored.
function kit.place(i)
	local scale, x = chosen, 0
	if win:IsVisible() then
		local right = win:GetRight(); local function walk(p, d) for _, k in ipairs(M.regions) do if k.parent == p and k.kind ~= "Texture" and k.kind ~= "FontString" and k.kind ~= "MaskTexture" and k:IsVisible() then right = math.max(right, k:GetRight() or 0); if d < 2 then walk(k, d + 1) end end end end
		walk(win, 1); right = right * win:GetScale()
		if right > W / 2 - 590 * scale then local left = right + 12; local room = W - 8 - left; if room > 590 then scale = math.min(scale, room / 1180); x = left + 590 * scale - W / 2 + moved end end
	end
	f:SetScale(scale); f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "CENTER", x / scale, 0); i.place = { scale = scale }
end
-- "simple" as an argument: our small layout. "mirror": with Controller Forever drawing our window, which adds frames with a scale of their own.
local style
if arg[1] == "mirror" then
	local function child(p) return CreateFrame("Frame", nil, p) end
	style = { rgb = function() return { .5, .8, .4 } end, lookOf = function() return { box = { 0, 0, 0 } } end, get = function(_, k) return ({ Boxes = "dark", BoxOpacity = 60, Bright = 100, Corners = 1 })[k] end,
		make = function(back, rim) local h = { back = back, rim = rim, edge = child(rim), cutOn = child(back) }; for _, k in ipairs({ "base", "shade", "bar", "rule" }) do h[k] = back:CreateTexture() end return h end,
		paint = function(h) h.out = 4; for _, f in ipairs({ h.edge, h.cutOn }) do f:SetScale(.5); f:ClearAllPoints(); f:SetPoint("TOPLEFT", h.back, "TOPLEFT", -8, 8); f:SetPoint("BOTTOMRIGHT", h.back, "BOTTOMRIGHT", 8, -8) end end }
	ControllerForever = { WindowStyle = style }; ns.db.theme = "mirror"; ns.Theme:Apply(); assert(ns.Theme:Current().mirror)
end
if arg[1] == "simple" then ns.db.layout = "simple" end
local fails = 0
local function report(what, bagL, bagR, over, small)
	local k = win:GetScale(); local l, r = win:GetLeft() * k, win:GetRight() * k; local out = {}
	for n = 1, 2 do
		local sizes = {}; for i = 1, n do sizes[i] = { w = 250, h = 180, header = 25 } end
		local o = M.tip; local plan = Plan(W, H, { l = l - o.insets.left * k, r = r + o.insets.right * k, t = win:GetTop() * k, limitL = o.limits.left and o.limits.left * k, limitR = o.limits.right and o.limits.right * k }, sizes, o.side, o.gap)
		for i = 1, plan.count do local a, b; if plan[i].side == "LEFT" then b = l - o.insets.left * k - plan[i].x; a = b - 250 * plan.scale else a = r + o.insets.right * k + plan[i].x; b = a + 250 * plan.scale end
			local ok = a >= 0 and b <= W and (over or b <= bagL + 1 or a >= bagR - 1) and (b <= l or a >= r)
			if not ok then fails = fails + 1 end
			out[#out + 1] = ("%s%s %.0f-%.0f x%.2f"):format(ok and "" or "BAD ", plan[i].side, a, b, plan.scale) end
		out[#out + 1] = "/"
	end
	if small then fails = fails + 1 end
	print(("%-34s ours %.0f-%.0f x%.2f, bags %.0f-%.0f%s, tips %s"):format(what, l, r, k, bagL, bagR, small and " SMALL" or "", table.concat(out, " ")))
end
for _, compare in ipairs({ true, false }) do
	ns.db.compare = compare
	ControllerForever = { WindowStyle = style, Kit = kit, Inv = { WHERE = {}, visit = function(i) i.away = "visit" end, comeBack = function() cf.away = nil end } }
	for _, m in ipairs({ 0, -172, 60 }) do for _, c in ipairs({ 1, .8 }) do
		moved, chosen = m, c; M.Talk(); cf.open = true; f:Show(); kit.place(cf); M.Tick(.02); M.Tick(.3); M.Tick(.3)
		local s = f:GetScale(); report(("CF bags x%.1f dragged %d, auto %s"):format(c, m, tostring(compare)), f:GetLeft() * s, f:GetRight() * s, W < 2200, W >= 2300 and s < c - .001); cf.open, cf.away = false, nil; win:Hide(); f:Hide()
	end end
	ControllerForever = style and { WindowStyle = style }
	M.Talk(); M.Tick(.3); local b = ContainerFrameCombinedBags; report("the game's bags, auto " .. tostring(compare), b:GetLeft(), b:GetRight()); win:Hide()
end
print(fails == 0 and "all good" or fails .. " failed"); os.exit(fails == 0 and 0 or 1)
