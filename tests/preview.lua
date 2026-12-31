-- Draws the real layout as HTML: lua5.1 tests/preview.lua <mode> > out.html. Modes: buy, class, picker, sell, list,
-- gear, armor, sets, shop-inn, shop-reagents, shop-trade, shop-hunter, drawer, vendor, sellers, ask, tooltip, types, options, auto, service, junk, history, atlas, alone. tools/preview.py draws the theme too.
-- Item pictures are stand-ins, because the game's icons are not available outside the game.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M); local mode = arg[1]
if mode == "class" then M.class = "DRUID"; ForvenderDB = { color = "class" } end
local ns = M.Load("Forvender"); if mode == "alone" then ns.Options:Toggle() else if mode:find("^shop%-") then M.Shop(mode:sub(6)); ForvenderDB = ForvenderDB or {}; ns.db.sort = "type" end if mode:find("^armor") or mode == "sets" or mode == "mixed" then local old = M.stock; M.Tailor(); if mode == "mixed" then for i = 1, 21 do old[#old + 1] = i % 2 == 0 and M.stock[i] or nil end; M.items[12].subclass, M.items[13].subclass, M.items[22].subclass, M.items[23].subclass = 0, 8, 15, 20; M.items[14].loc, M.items[15].loc = "INVTYPE_WAIST", "INVTYPE_CLOAK"; M.stock = old end; ForvenderDB.view = os.getenv("VIEW"); ns.db.sort = "type" end M.Talk() end
local function to(n) while ns:GetFocusedItem().name ~= n do M.Press("RIGHT") end end
if mode == "buy" or mode == "class" then to("Silken Thread") elseif mode == "picker" then to("Silken Thread"); M.Press("A"); for _ = 1, 4 do M.Press("UP") end
elseif mode == "sell" then M.Press("RT"); to("Gleaming Claymore") elseif mode == "list" then ns.db.view = "list"; ns.window:Refresh(); to("Gleaming Claymore") elseif mode == "gear" then to("Gleaming Claymore") elseif mode == "vendor" then ns.window:SetTab("atlas"); M.Press("A") elseif mode == "sellers" then ns.window:SetTab("atlas"); M.Press("A"); M.Press("A") elseif mode == "ask" then ns:Sell({ name = "Gleaming Claymore", quality = 3, count = 1, price = 2400, itemID = 12, bag = 0, slot = 4 }) elseif mode == "armor" then elseif mode == "sets" then M.Press("RB"); to("Thick Cloth Gloves") elseif mode == "drawer" then M.Press("LEFT"); M.Press("DOWN"); M.Press("DOWN") elseif mode == "atlas" or mode == "junk" or mode == "service" or mode == "history" then ns.window:SetTab(mode); M.Tick(.2) elseif mode == "tooltip" then ns.db.details = "tooltip"; ns.window:Place(); ns.window:Refresh() elseif mode == "options" then ns.Options:Open("filter") elseif mode == "auto" then ns.Others = { Handles = function(_, w) return w == "bags" and "Baganator" end }; ns.Options:Open("auto") elseif mode == "types" then M.items[12].subclass, M.items[13].subclass, M.items[22].subclass, M.items[23].subclass = 0, 8, 15, 20; ns.db.sort = "type"; ns.window:SetTab("buy"); M.Press("RB"); M.Press("RB") end
local out = {}
local function css(c) return ("rgba(%d,%d,%d,%.2f)"):format(c[1] * 255, c[2] * 255, c[3] * 255, c[4] or 1) end
local coin = { gold = "#ffd100", silver = "#c7c7cf", copper = "#d0803f" }
local function rich(t)
	t = t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("|T(%w+):.-|t", function(n) return ("<i style='display:inline-block;width:.75em;height:.75em;border-radius:50%%;margin:0 .15em;background:%s'></i>"):format(coin[n] or "#888") end)
	return (t:gsub("|cff(%x%x%x%x%x%x)", "<span style='color:#%1'>"):gsub("|r", "</span>"):gsub("\n", "<br>"))
end
local rank = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local hues = { [0] = 200, 15, 210, 280, 30, 130, 45, 300, 180, 330, 60 }
for _, r in ipairs(M.regions) do
	if (r.kind == "Texture" or r.kind == "FontString" or r.kind == "EditBox") and r:IsVisible() then
		local l, b, w, h = r:Rect()
		local up = r.parent
		while l and up do -- a scroll frame hides what sticks out of it
			if up.kind == "ScrollFrame" then local _, sb, _, sh = up:Rect(); if b < sb - 1 or b + h > sb + sh + 1 then l = nil end end
			up = up.parent
		end
		if l then
			local z = (r.level or 0) * 10 + (rank[r.layer] or 3); local pos = ("position:absolute;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;z-index:%d;opacity:%s;"):format(l, 900 - b - h, w, h, z, r.parent.alpha)
			if r.kind == "Texture" and r.fill4 then out[#out + 1] = ("<div style='%sbackground:%s'></div>"):format(pos, css(r.fill4))
			elseif r.kind == "Texture" and r.tex then
				local label, hue = "", 210
				if type(r.tex) == "number" and M.items[r.tex] then label = M.items[r.tex].name:gsub("%l+", ""):gsub("[%s:]", ""):sub(1, 3); hue = hues[M.items[r.tex].class] or (r.tex * 47 % 360) end
				local v = r.vertex or { 1, 1, 1 }
				out[#out + 1] = ("<div style='%sbackground:linear-gradient(145deg,hsl(%d,38%%,42%%),hsl(%d,45%%,20%%));filter:brightness(%.2f) saturate(%s);color:#ffffffb0;display:flex;align-items:center;justify-content:center;font:600 %dpx sans-serif;%s'>%s</div>"):format(pos, hue, hue, (v[1] + v[2] + v[3]) / 3, r.desat and "0" or "1", h * .28, v[2] < v[1] and "box-shadow:inset 0 0 0 99px #ff202060;" or "", label)
			elseif r.kind ~= "Texture" and r.text ~= "" then
				local j = r.justify or (r.w > 0 and "CENTER" or "LEFT"); local s = r:GetEffectiveScale()
				out[#out + 1] = ("<div style='%swhite-space:%s;color:%s;font:%.1fpx/1.2 \"Trebuchet MS\",\"DejaVu Sans Condensed\",sans-serif;display:flex;align-items:center;justify-content:%s;text-align:center;text-shadow:1px 1px 1px #000'><span>%s</span></div>"):format(pos, r.w > 0 and not r.noWrap and "normal" or "nowrap", css(r.color4), r.size * s, j == "LEFT" and "flex-start" or j == "RIGHT" and "flex-end" or "center", rich(r.text))
			end
		end
	end
end
local l, b, w, h = (mode == "alone" and ForvenderOptionsFrame or ns.window):Rect()
print(("<!doctype html><meta charset=utf8><body style='margin:0;background:#2a221b;overflow:hidden'><div style='position:absolute;left:%.1fpx;top:%.1fpx'>"):format(20 - l, 20 - (900 - b - h)) .. table.concat(out, "\n") .. "</div>")
