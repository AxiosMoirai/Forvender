-- lua5.1 tests/dressing.lua   (from the project folder): trying an item on, inside our window.
package.path = "tests/?.lua;" .. package.path
local M = require("mock"); M.World(); require("tabsmock")(M)
local did, modified, result = {}, nil, nil
local function log(...) did[#did + 1] = table.concat({ ... }, ":") end
Enum.ItemTryOnReason = { Success = 0, WrongRace = 1 }
local make = CreateFrame
function CreateFrame(kind, ...)
	local f = make(kind, ...)
	if kind == "DressUpModel" then
		M.model = f
		rawset(f, "SetUnit", function(_, u) log("unit", u) end); rawset(f, "SetAutoDress", function() end); rawset(f, "SetSheathed", function(_, on) log("sheathed", tostring(on)) end)
		rawset(f, "TryOn", function(_, l) log("try", l:match("item:(%d+)")); return result end); rawset(f, "Undress", function() log("undress") end)
		rawset(f, "SetFacing", function(_, a) f.facing = a end); rawset(f, "ClearModel", function() end); rawset(f, "SetDisplayInfo", function(_, d) log("display", d) end)
	end
	return f
end
function IsModifiedClick(what) return modified ~= nil and (what == nil or what == modified) end
C_MountJournal = { GetMountFromItem = function(id) return id == 20 and 77 or nil end, GetMountInfoExtraByID = function(id) return 9000 + id end }
C_PetJournal = { GetPetInfoByItemID = function(id) if id == 21 then return "Cat", 1, 2, 3, "", "", false, false, false, false, nil, 555, 12 end end }
-- None of the game's own windows may be opened by our code.
function DressUpLink() error("opened the game's dressing room") end
ShowUIPanel, DressUpItemLink = DressUpLink, DressUpLink
local ns = M.Load("Forvender")
local win = ns.window
local passed, failed = 0, 0
local function test(name, fn) local ok, e = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2):sub(1, 900) end); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n  " .. e) end end
local function eq(a, b, w) if a ~= b then error(("%s: expected %s, got %s"):format(w or "value", tostring(b), tostring(a)), 2) end end
local bags = CopyTable(M.bags)
local function open(tab) if win:IsShown() then win:Hide() end; M.Wait(2); M.bags, M.buyback = CopyTable(bags), {}; modified, result, did = nil, 0, {}; M.calls = {}; M.Talk(); win:SetTab(tab or "buy") end
local function item() local i = ns:GetFocusedItem(); return i and i.name end
local function to(n) for _ = 1, 60 do if item() == n then return end M.Press("RIGHT") end error("no " .. n) end
local function text(t) for _, f in ipairs(M.regions) do if f.kind == "FontString" and f:IsVisible() and f.text:find(t, 1, true) then return f end end end
local function shown() return win.previewSlot:IsShown() end
local function key(t) for _, h in ipairs(ns.Hints.default()) do if h[2] == t then return h[1] end end end

test("gear: left stick, then A; B comes back to the same item", function()
	for _, tab in ipairs({ "buy", "sell" }) do
		open(tab); to("Gleaming Claymore"); eq(key("Preview, sort"), "LS"); M.Press("LS"); assert(text("Preview on my character")); M.Press("A"); eq(shown(), true); eq(win.optionsSlot:IsShown(), false)
		eq(table.concat(did, " "), "unit:player sheathed:false try:13"); M.Press("B"); eq(shown(), false); eq(win:IsShown(), true); eq(item(), "Gleaming Claymore"); eq(#M.calls, 0)
	end
end)
test("Buy Back too", function() open("sell"); to("Gleaming Claymore"); M.Press("A"); M.Wait(1); win:SetTab("buyback"); eq(item(), "Gleaming Claymore"); M.Press("LS"); M.Press("A"); eq(shown(), true) end)
test("not offered for food, and the menu starts at grid or list as before", function() open(); to("Ice Cold Milk"); eq(key("View and sort"), "LS"); M.Press("LS"); eq(text("Preview on my character"), nil); local v = ns.db.view; M.Press("A"); assert(ns.db.view ~= v); ns.db.view = v end)
test("the D-pad on that row does nothing", function() open(); to("Gleaming Claymore"); M.Press("LS"); M.Press("RIGHT"); M.Press("LEFT"); eq(shown(), false); assert(text("Preview on my character")) end)
test("turn, and only this item", function()
	open(); to("Gleaming Claymore"); M.Press("LS"); M.Press("A"); M.Press("RIGHT"); assert(M.model.facing > 0); M.Press("LEFT"); M.Press("LEFT"); assert(M.model.facing < 0); did = {}; M.Press("X"); eq(table.concat(did, " "), "unit:player sheathed:false undress try:13"); did = {}; M.Press("X"); eq(table.concat(did, " "), "unit:player sheathed:false try:13"); eq(#M.calls, 0)
end)
test("tried on again once the model has loaded; not after closing", function() open(); to("Gleaming Claymore"); M.Press("LS"); M.Press("A"); did = {}; M.model.scripts.OnModelLoaded(M.model); eq(did[1], "try:13"); M.Press("B"); did = {}; M.model.scripts.OnModelLoaded(M.model); eq(#did, 0) end)
test("says when it can't be shown", function() open(); result = 1; to("Gleaming Claymore"); M.Press("LS"); M.Press("A"); assert(text("can't show this")); M.Press("B"); result = 0; M.Press("LS"); M.Press("A"); eq(text("can't show this"), nil) end)
test("mounts and pets", function() open(); to("Small Brown Pouch"); M.Press("LS"); M.Press("A"); eq(did[#did], "display:555"); open(); to("Brown Leather Satchel"); M.Press("LS"); M.Press("A"); eq(did[#did], "display:9077") end)
test("Ctrl+click previews, a plain click still buys", function()
	open(); to("Gleaming Claymore"); local tile; for _, f in ipairs(M.regions) do if f.slot and f.slot.item and f.slot.item.name == "Gleaming Claymore" and f:IsVisible() then tile = f end end
	modified = "DRESSUP"; tile.scripts.OnClick(tile, "LeftButton"); eq(shown(), true); eq(#M.calls, 0); M.Press("B"); modified = nil; tile.scripts.OnClick(tile, "LeftButton"); eq(shown(), false); eq(win.pickerSlot:IsShown(), true)
end)
test("changing tab or leaving closes it", function() open(); to("Gleaming Claymore"); ns.Preview:Open(ns:GetFocusedItem()); win:SetTab("sell"); eq(shown(), false); to("Gleaming Claymore"); ns.Preview:Open(ns:GetFocusedItem()); win:Hide(); eq(shown(), false); open(); M.Press("RIGHT"); assert(item()) end)
test("a client without these functions: just not offered", function() open(); to("Gleaming Claymore"); local real = C_Item.IsDressableItemByID; C_Item.IsDressableItemByID = nil; eq(ns.Preview:Can(ns:GetFocusedItem()), false); eq(ns.Preview:Open(ns:GetFocusedItem()), false); C_Item.IsDressableItemByID = real end)
print(("%d passed, %d failed"):format(passed, failed)); os.exit(failed == 0 and 0 or 1)
