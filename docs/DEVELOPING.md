# How Forvender fits together

For anyone changing the code. `Forvender/Forvender.toc` gives the load order. Everything shares one table, `ns`.

- Core, Main: settings, events, taking the place of the game's vendor window, minimap button, chat commands
- Window, Layout, Items, Panel: the vendor window, its tiles and list, the items in it, the item panel
- UI, Theme, Themes, Skin, Mirror: building blocks, colours, frames and backgrounds
- Input, Bags: who has the controller, and keeping clear of the bags
- Options: the options and yes/no questions
- Modules: docked tooltips, bulk buying, and the Repair, Junk, History and Vendor Log tabs (keys service, junk, history,
  atlas). VendorTooltipDock.lua uses nothing from the rest

## Client facts (checked in Blizzard's Forever UI source, github.com/Gethe/wow-ui-source, branches forever and forever_ptr)
- Interface 16001 (live 1.60.1) and 16002 (1.60.2 test). Mainline-style API. MerchantFrame is Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua.
- C_MerchantFrame.GetItemInfo(i) returns a table (price, stackCount, numAvailable, hasExtendedCost, ...). `price` is per vendor batch of `stackCount`.
- BuyMerchantItem(i, quantity): quantity is a count of ITEMS. GetMerchantItemMaxStack(i) is the cap per call.
- Frames with OnGamePadButtonDown get input before override bindings. Do not make a second gamepad listener; use ns.Input.

## Shared namespace
`local ADDON, ns = ...` (also global `Forvender`). Window frame: `ns.window` = global `ForvenderFrame`
(exists once files have loaded, shown only at a vendor). Blizzard's MerchantFrame is open but invisible and tiny under ours: never anchor to it, write to it or call its Lua.

## Events: ns:On(event, function(...) end)
- WINDOW_SHOWN, WINDOW_HIDDEN
- FOCUS_CHANGED(item or nil)   D-pad or mouse moved to another tile, or that tile's data changed
- THEME_CHANGED                 colours changed
- LAYOUT_CHANGED                window moved or rescaled

## item (also ns:GetFocusedItem())
source "buy" | "sell" | "buyback"; index (merchant or buyback index); bag, slot (sell only);
itemID, link, name, icon, quality, count (batch size when buying, stack size otherwise),
price (copper, per batch or for the whole stack), numAvailable (-1 = unlimited), maxStack,
hasExtendedCost, isUsable, isPurchasable, affordable

## Tooltip module
The window calls Attach, ShowMerchantItem, ShowBuybackItem, ShowBagItem, Hide and Refresh.
Item details show in the panel; docked tooltips beside the window are an option (ns.db.details). ShowWorn puts what the
player wears beside the window. Bags:TooltipSpot says which side has room and how much.

## Frames
Controller Forever measures how far our window and the two levels of frames in it reach, ignoring their scale. So no frame
with a scale of its own may sit in those two levels. `tests/beside.lua` checks it.

## BulkBuy module
- ns.BulkBuy:Open(item)   called when A is pressed on a "buy" item. Must also cover extended cost and
  high price confirmation. X on a tile calls ns:BuyOne(item), a single vendor batch, handled by the window.
- Draw inside `ns.window.pickerSlot` (a frame over the tile area, 536 x 386 or 436; hidden by default: Show/Hide it).
- ns.BulkBuy:Close() is called when the window hides, the vendor closes, or the tab changes.

## Input: ns.Input:Push(handler) / ns.Input:Pop(handler)
handler:OnButton(key, isRepeat) -> while on top of the stack it gets every press.
Keys: UP DOWN LEFT RIGHT A B X Y LB RB LT RT RS LS (sticks pressed) MENU.
LT and RT mean "change tab", LB and RB "change category"; Input and the glyphs translate to the real buttons
(ns.db.bumpers). MENU opens Options from every tab, LS opens sort and filter on Buy and Sell. D-pad repeats while held (isRepeat = true).

## Preview (Modules/Preview.lua)
- A DressUpModel of our own in `ns.window.previewSlot`. Don't call DressUpLink or HandleModifiedItemClick for this: they open the game's
  dressing room, which addon code may not do in the gamepad UI.
- Y opens and closes it on every tab with items, so Y must not do anything else there. Only the Repair tab repairs with Y.

## Refunds, currencies, dragging
- Items.Sell(true) adds refundable items, also ones without a price, with item.refundable and category "refund". Everything that sells
  in bulk calls Items.Sell() and skips Items.IsRefundable.
- ns:Sell(item) is the one way to sell a single item: favorites, refund and valuable items are handled there.
- Modules/Drag.lua: a frame covers the window while the mouse holds an item. The bags buy what is dropped on them at once, and the game
  asks its questions only for its own window, so items that need a question open the picker instead of being picked up.
- An Options row can have `get` and `set` instead of `key`, and `when`, which hides it. "Show gear for" uses the game's own filter
  (SetMerchantFilter). window:ResetGear puts it back; the Vendor Log compares visits only when it shows everything.

## Favorites (Modules/Favorites.lua)
- Controller Forever's `ItemFavorites.isOn(itemID)`, asked each time. `ns.Favorites:Is(id)` is true, false, or nil when that addon runs
  but can't be read. Bulk selling must use `Keeps(id)`, which also keeps items when in doubt. Items.SellItem refuses favorites.
- Forever Profiteer sells by itself, so while our window is open it finds favorites in `Selling.vbSkip` and `Selling.SetItems()`, the two
  lists of what it leaves alone.

## The game's bar of button hints
- The gamepad UI measures its texts when the bar refreshes. Under our window MerchantFrame is tiny, and texts measured there
  come out far too wide. Main.lua lets the bar ignore that scale, and hides any bar still wider than the screen.

## Forever Profiteer (Modules/Profiteer.lua)
- We call its running functions through its global table `ForeverProfiteer`: Selling:VendorBestList, SellAllVendorBest,
  Stacks and vbSkip (its ticks for this session), Analyzer:Rows, Merchant:BuyListSupplies and SellList. Nothing of it is copied, and its
  settings and folder are never written to. If one of these is missing, or fails, its own buttons come back.
- Its button frame has no name; we learn it from a hook on Widgets.PlaceBeside. While our window is open it sits in a
  hidden parent, so the addon still counts it as shown and keeps its texts up to date. Never move or scale it: its place is saved.
- item.best is "sell" or "keep" for items on its list, else nil. `tests/profiteer.lua` runs against a stand-in.

## Look
- ns.Theme:Get(name) -> r, g, b, a. Names: bg, panel, border, accent, text, dim, good, bad, focus
- ns.UI.Text(parent, size, colorName) -> FontString that follows the theme
- ns.UI.Panel(parent, bgName, borderName) -> Frame with flat fill and thin border that follows the theme
- ns.UI.Card(parent, bgName, borderName) -> a Panel for the larger boxes; gets Controller Forever's box border while mirroring.
  Keep text 9 units clear of its corners
- A glyph with Controller Forever's wide bumper picture sticks out of its square by glyph.over on both sides
- ns.UI.Money(copper) -> string with coin icons
- ns.Hints:Set({ {"A","Buy"}, {"B","Back"} }) / ns.Hints:Reset()   footer button hints with controller glyphs

## Tabs: ns:AddTab(tab)   call at file load, from your own file in Modules/
tab = {
  key = "history", name = "History",
  order = 40,                      Buy 10, Sell 20, Buy Back 30, Repair 40, Junk 50, History 60, Vendor Log 70
  Build = function(self, page) end first time the tab opens; page is an empty Frame, draw in it
  Refresh = function(self) end     each time it opens, and when bags, money or durability change
  OnButton = function(self, key, isRepeat) return true if used end
  Hints = function(self) return { {"A","Repair"}, ... } end   the window adds LT/RT and B
  Close = function(self) end       optional; the tab is left or the window hides
}
- page is the whole area between the tab bar and the hints. It is 1000 x 436 with the side panel on and
  724 x 436 with it off (402 x 390 in the simple layout), so anchor to page's edges. The categories, tiles, side panel and strip are hidden.
- usesPanel = true keeps the item panel beside your page, which is then always 724 wide. Feed it with
  ns:SetFocusedItem(item, owner), nil to empty it. item.source is "equipped" (slot), "sell" (bag, slot) or "link"
  (link); priceLabel replaces the word above the price. owner is the focused button, for the docked tooltip.
- LT, RT are always the window's. B reaches OnButton first; if you do not return true it closes the window.
- Call ns.Hints:Refresh() when your focus changes. ns.Confirm:Ask{ title, text, {"A","Yes",fn} } asks a question.
- Tabs change with ns.window:SetTab(key).

## Settings
- ns.defaults.myKey = value at file load, then read ns.db.myKey. ns.db is a stand-in: it reads and writes ForvenderDB (shared by
  all characters) or this character's own settings in ForvenderDB.characters, see Core.lua. So don't go through it with pairs or keep a
  reference to a value. What belongs to the whole account whatever the settings (like junkMarks) goes in ACCOUNT there.
- A row with `press` does something on A, after a second press. `changesRows` builds the page again after a change.
- ns.Options:AddRow{ section, key, name, values, labels, help, onChange } adds a row. Sections: look, filter, items,
  controls, auto, profile. help is a line shown under the rows. ns.Options:Open("auto") opens a section.
- Automation another addon may already do: add handled = "bags" | "sellJunk" | "repair" and off = <its off value>, and
  read the setting with ns.Options:Value(key), not ns.db[key]. ns.Others:Handles(what) names the other addon, or nil.

## Junk
ns.Items.IsJunk(item) decides what the Sell tab files under Junk and what Sell Junk sells.
It returns quality == 0 now; the junk module may replace it. item has itemID, link, quality, bag, slot.

## Bags: the game opens the bags with its own vendor window (see Main.lua) and Bags.lua moves ours clear of them.
Never open or close bags, show game panels or change focus from our code in the gamepad UI: the game blocks it.
## Input: PADBACK (View, Select) belongs to the game and only moves between vendor and bags; never use it for a feature.
- Controller Forever's bags act on Select only while their hint bar shows it, and their simple layout leaves it out. Bags.lua takes the
  press just then (MissesSelect); otherwise theirs goes over by itself. Their tiles ignore a "merchant" cursor, so Drag.lua lays its own
  frame over their window. Nothing of theirs is changed.
ns.Input:IsGamepadUI() is the game's setting, ns.Input:UsesPad() says which hints to show; INPUT_CHANGED fires when it changes.
## List view: ns.db.view is "grid" or "list". Set at the top of the LS menu (Options, "View and sort"). RS only shows or hides the comparison.

## Groups under headings: UI.Paginate(groups, metrics, note) puts small groups side by side (Layout.Paginate does the work and is
pure). Groups with the same `section` stand under a heading of their own (weapons by type). A header has x and y, and a line can have empty columns, so use Layout.Move for the D-pad instead of counting.

## Two windows: ns:SetEnabled(true or false) switches between ours and the game's, also during a visit (Main.lua). Don't write
ns.db.enabled yourself. The game's window gets our button as a child; the D-pad finds it by its place, so mind that when moving it.

## Sorting and filters: Layout.Sort and Layout.Filter (pure). item.kind, item.level, item.classID, item.subclassID are set on
every item from Items.lua. ns.db.sort is remembered; the filters are cleared for each vendor.
By type, weapons follow HANDS in Layout.lua (weapon subclass ids, not names). Buy Back always shows what was sold last first.

## The simple layout: ns.db.layout == "simple", in use when ns.window:IsSimple(). Sizes are in Measure (Window.lua). A tab's page is
402 x 390 there, without the item panel; when the layout changes, the page is thrown away and Build runs again. The category
column becomes a list over the tiles (`drawer`), and the hints take two lines. The pictures come from tools/make_tabs.py; a new tab
needs a place in PICTURES. tests/simple.lua checks that nothing sticks out or overlaps. Preview it with LAYOUT=simple.

## Armor and sets: WORN in Layout.lua gives the order and headings of armor by equipLoc. Layout.Sets finds the sets: by item.setID, or by
the first words of the names, with limits that keep unrelated items apart (material, three places, level). A set's items are also in
their own category, so "sets" is not part of All. tests/sets.lua.
Where everything is one kind (`only` in Window.lua) there is no All row; `wasAll` brings it back when a second kind turns up. Headings by
place and weapon type are left out of All on purpose: they fill it with near-empty rows.

## Options can be open without a vendor (ns.Options:Toggle). Then ns.window is hidden: ns.window:Refresh does nothing, and
an option's onChange must not need a vendor. Mark rows that only make sense at a vendor with atVendor = true.

## Sorting what isn't worn

`Items.Facts` reads what the game knows (level needed, item level, food or drink by the spell it casts, mount or pet). `ShelfOf` in Layout.lua turns that into a heading (`item.shelf`) and its rank; the ids in `GOODS` and `REAGENTS` cover what the game only calls "Trade Goods" or "Reagent". `Layout.ByShelf` splits a category by heading, `Layout.ByMeal` does it for All. `KeepOrder` in Window.lua holds the order of the Buy tab once it is loaded or someone has pressed something. Tests: tests/shops.lua.

## The right stick

Input.lua listens to the stick named "Camera" only while `Input:UsesStick()` says that what has the controller has somewhere to jump to, and returns true for every other stick, which passes it on. It sends NEXT and PREV (headings), NEXTPAGE and PREVPAGE to `OnButton`. `Layout.Jump` finds the slot. Anything with pages gives `UsesStick`; lists without headings turn the page with all four. Tests: tests/stick.lua.

## One settings page for all our addons

`Shared/` is the same in every addon of ours and is changed in one place only; `Together.lua` tells it what Forvender has.
