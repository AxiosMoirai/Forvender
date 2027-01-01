# Forvender

A vendor window for World of Warcraft: Forever, made for a controller. It feels like a console menu: item tiles instead of
a long scrolling list, details beside the item, and big purchases that go through as full stacks. A mouse and keyboard work
just as well.

> **Built with generative AI.** Forvender's code, art and docs were made with generative AI, directed and tested in the game
> by Axios Moirai. If something doesn't work, please [open an issue](https://github.com/AxiosMoirai/Forvender/issues) and
> say what happened.

**[Download the latest version](https://github.com/AxiosMoirai/Forvender/releases/latest)** · [How to install](#install)

![The Buy tab, with item tiles and the item panel](docs/images/grid.png)

## What it does

- **Tiles or a list.** Items sit in pages, sorted into categories such as Weapons and Armor. The list shows names, kinds
  and item levels.
- **Two layouts.** Full has the categories and the item panel in one wide window. Simple is a small window, with the
  item's tooltip beside it. Options > Look > Layout switches.
- **Item panel.** Details of the item you are on, and how it compares with what you wear. The tooltip of your worn item can
  show beside the window.
- **Bulk buying.** Pick any amount. It is bought in stacks as large as the vendor allows, and never more than you can pay
  for or carry.
- **More tabs.** Sell, Buy Back, Repair, Junk, History (what you bought, sold and repaired) and Vendor Log (the vendors you
  have visited, with their stock and prices).
- **Sorting and filters.** By type (one-handed, two-handed, then ranged weapons), name, item level, price or rarity, gear for one
  specialization, Binds on Equip, and only what you can use or afford.
- **Special currencies.** See how much you have of what the vendor takes, and return recent purchases for a refund while the
  game still allows it.
- **Themes.** One in the game's own style to start with, several more, one for each class with its own border and
  background, and one that follows the look you set in
  Controller Forever if you use that.
- **Settings per character, if you want them.** Share one set between all characters, or give a character its own.
- **Automation, if you want it.** Open your bags, sell junk, repair. Where another addon already does the job, Forvender
  leaves it alone and tells you which addon it is.
- **Forever Profiteer, built in.** If you use that addon, the items it says are better sold to a vendor than
  at the auction house are a category on the Sell tab, sold with one button, instead of a button floating beside the window.

## Pictures

<table>
<tr>
<td width="50%" valign="top"><a href="docs/images/armor.png"><img src="docs/images/armor.png" alt="Armor sorted under headings for chest, wrists, hands, waist, legs and feet"></a><br><b>Headings.</b> Armor is grouped by where you wear it, weapons by kind, and food apart from drinks.</td>
<td width="50%" valign="top"><a href="docs/images/sets.png"><img src="docs/images/sets.png" alt="Three cloth sets, one per row"></a><br><b>Sets.</b> Pieces that belong together, one set after the other.</td>
</tr>
<tr>
<td width="50%" valign="top"><a href="docs/images/list.png"><img src="docs/images/list.png" alt="The list view"></a><br><b>List.</b> The same items with names, kinds and item levels.</td>
<td width="50%" valign="top"><a href="docs/images/compare.png"><img src="docs/images/compare.png" alt="A mace with the tooltip of the worn staff beside the window"></a><br><b>Compare.</b> What you wear shows beside the window, never over it.</td>
</tr>
<tr>
<td width="50%" valign="top"><a href="docs/images/preview.png"><img src="docs/images/preview.png" alt="A vest previewed on a character"></a><br><b>Preview.</b> See gear on your character before you buy it.</td>
<td width="50%" valign="top"><a href="docs/images/amount.png"><img src="docs/images/amount.png" alt="Buying 640 apples at once"></a><br><b>Bulk buying.</b> 640 apples in one go, 20 at a time.</td>
</tr>
<tr>
<td width="50%" valign="top"><a href="docs/images/vendor-log.png"><img src="docs/images/vendor-log.png" alt="The Vendor Log tab"></a><br><b>Vendor Log.</b> The vendors you have visited, and what they sell.</td>
<td width="50%" valign="top"><a href="docs/images/vendor-best.png"><img src="docs/images/vendor-best.png" alt="The Vendor-best category on the Sell tab"></a><br><b>Vendor-best.</b> Items that Forever Profiteer says are better sold to a vendor than auctioned.</td>
</tr>
<tr>
<td colspan="2" valign="top"><a href="docs/images/simple.png"><img src="docs/images/simple.png" alt="The Simple layout at a weapon vendor, with tooltips beside it"></a><br><b>Simple layout.</b> A small window, with the tooltip of the item and of what you wear beside it. Price lines in a tooltip come from other addons.</td>
</tr>
</table>

### Themes

The pictures above show the WoW Forever theme, which you start with. These are some of the others:

<table>
<tr>
<td width="33%" valign="top"><a href="docs/images/theme-plain.webp"><img src="docs/images/theme-plain.webp" alt="The Plain Dark look"></a><br>Plain Dark</td>
<td width="33%" valign="top"><a href="docs/images/theme-night.webp"><img src="docs/images/theme-night.webp" alt="The Night Market look"></a><br>Night Market</td>
<td width="33%" valign="top"><a href="docs/images/theme-goblin.webp"><img src="docs/images/theme-goblin.webp" alt="The Goblin Workshop look"></a><br>Goblin Workshop</td>
</tr>
<tr>
<td width="33%" valign="top"><a href="docs/images/theme-map.webp"><img src="docs/images/theme-map.webp" alt="The Cartographer look"></a><br>Cartographer</td>
<td width="33%" valign="top"><a href="docs/images/theme-druid.webp"><img src="docs/images/theme-druid.webp" alt="The Druid look"></a><br>Druid</td>
<td width="33%" valign="top"><a href="docs/images/theme-hunter.webp"><img src="docs/images/theme-hunter.webp" alt="The Hunter look"></a><br>Hunter</td>
</tr>
<tr>
<td width="33%" valign="top"><a href="docs/images/theme-mage.webp"><img src="docs/images/theme-mage.webp" alt="The Mage look"></a><br>Mage</td>
<td width="33%" valign="top"><a href="docs/images/theme-paladin.webp"><img src="docs/images/theme-paladin.webp" alt="The Paladin look"></a><br>Paladin</td>
<td width="33%" valign="top"><a href="docs/images/theme-paladin-pink.webp"><img src="docs/images/theme-paladin-pink.webp" alt="The Paladin, in Blizzard's color look"></a><br>Paladin, in Blizzard's color</td>
</tr>
<tr>
<td width="33%" valign="top"><a href="docs/images/theme-priest.webp"><img src="docs/images/theme-priest.webp" alt="The Priest look"></a><br>Priest</td>
<td width="33%" valign="top"><a href="docs/images/theme-rogue.webp"><img src="docs/images/theme-rogue.webp" alt="The Rogue look"></a><br>Rogue</td>
<td width="33%" valign="top"><a href="docs/images/theme-shaman.webp"><img src="docs/images/theme-shaman.webp" alt="The Shaman look"></a><br>Shaman</td>
</tr>
</table>

Booty Bay and the looks for warlocks and warriors are there too. Any character can use any class look, and the border is its
own option, so you can mix them.

Click a picture to see it at full size.

## Install

1. Download `Forvender-<version>.zip` from the [latest release](https://github.com/AxiosMoirai/Forvender/releases/latest). You
   don't need the "Source code" files there.
2. Close the game.
3. Unpack the zip into `World of Warcraft\_forever_\Interface\AddOns`. You should end up with `AddOns\Forvender\Forvender.toc`.
4. Start the game and visit a vendor.

To update, delete the old `Forvender` folder in `AddOns` first, then do the same again. Your settings are kept.

## Controls

| Button | Does |
| --- | --- |
| D-pad | Move between items. Left from the first column goes to the categories, Repair and Options |
| A (Cross) | Buy, with a quantity picker; sell; buy back |
| X (Square) | Buy one, or sell all junk on the Sell tab (in Vendor-best, everything it lists) |
| Y (Triangle) | Preview gear, mounts and pets on your character. On the Repair tab, repair everything |
| B (Circle) | Back, close |
| Bumpers | Previous or next tab |
| Triggers | Previous or next category. Options can swap these with the bumpers |
| Left stick, pressed | Grid or list, sorting and filters |
| Right stick, up and down | Jump to the next or previous heading, for example from Food to Drinks |
| Right stick, left and right | Turn the page |
| Right stick, pressed | Show or hide what you wear, when you are on gear |
| Menu (Options) | Options |
| View (Select) | Move between the vendor and your bags |

With the mouse: click to buy, right-click to buy one, drag an item to your bags to buy it, drag one from your bags onto the
window to sell it, turn the wheel for the next page, drag the top to move the window.
Holding Shift shows what you wear, and Ctrl-click previews an item on your character.

The button hints follow your controller. Options > Controller > Button icons can set them to Xbox, PlayStation or Generic.

It works in both of the game's interfaces (Options > Gamepad > Enable Gamepad UI), and follows when you change that while
playing.

## Options

![Options, on the Look page, with the Shaman look and the chain border](docs/images/options.png)

Open them at a vendor, or anywhere with the coin button at the minimap, the game's list of addons there, `/forvender`, or
`/fv` if no other addon uses that. They close when a fight starts, because you need the controller then.

All characters share the same settings. To give one its own, set Options > Profile > "This character uses" to "Its own
settings", and copy them from another character there if you like. That covers everything in Options, how items are shown and
sorted, and where the window and the minimap button are. The Vendor Log and what you marked on the Junk tab stay the same for
all characters.

To use the game's own vendor window, choose "WoW window" above Options. The "Forvender" button on top of that window
switches back. Your choice is remembered for the next vendor.

In the gamepad interface, turning "Open bags with the vendor" back on takes a `/reload`. While that option is off, so does
switching to the game's window.

### The Forfig button

With Forvender alone, its options open from the coin button at the minimap, as above. With two or more of Axios Moirai's
addons turned on, there is one gear button at the minimap instead, called **Forfig**. The others are
[Forpost](https://github.com/AxiosMoirai/Forpost), a mail window, and [Forguard](https://github.com/AxiosMoirai/Forguard),
which helps keep other addons from sticking the controls.

![The Forfig page, with a group for all addons and one for each addon](docs/images/forfig.png)

The button opens one page for all of them: themes, borders and controller buttons set once for every addon, and a group for
each addon's own settings. An addon can also keep its own look. Where the options take more than one page, the right stick
turns it. `/forvender` opens the same page, and at a vendor the button opens Forvender's own options.

There is nothing extra to install.

### Chat commands

| Command | Does |
| --- | --- |
| `/forvender` | Opens or closes the options. With two or more of Axios Moirai's addons turned on, that is the Forfig page, except at a vendor |
| `/forvender off` | Uses the game's own vendor window |
| `/forvender on` | Uses Forvender again |
| `/forvender reset` | Puts the window back in the middle, at its normal size |
| `/fv` | Short for `/forvender`, also with the words above. Only if no other addon uses it |
| `/forfig` | Opens or closes the Forfig page, or Forvender's own options while you are at a vendor. Only with two or more of Axios Moirai's addons turned on |

## Works with other addons

You don't need any of these. They only matter while they are installed and turned on.

| Addon | What happens |
| --- | --- |
| Controller Forever | The "Mirror Controller Forever" theme follows its look, box borders and button pictures (needs its Window Skins part). Items you made a favorite there have a star and are never sold. Its bags and Forvender keep clear of each other. The Select hint shows Create if you made that button Select |
| Forever Profiteer | Its vendor-best list (items better sold to a vendor than at the auction house) is a category on the Sell tab. Its shopping list and sell list are rows beside the items, when there is something to buy or sell |
| Baganator | If it opens your bags at vendors, Forvender leaves that to it |
| Polestar | If it sells junk or repairs for you, Forvender leaves that to it |
| KelaVendor | Replaces the same window, so Forvender steps aside while it is on |

![Forvender with the Mirror Controller Forever theme](docs/images/mirror.png)

*The "Mirror Controller Forever" theme, here with that addon set to class colors.*

Controller Forever and Forever Profiteer can sell junk and repair for you too, and Forvender leaves that to them as well. It
also notices when any other addon does either of those as a vendor opens. Options shows which addon it is, and you can still
turn Forvender's own on.

## For developers

[docs/DEVELOPING.md](docs/DEVELOPING.md) describes how the parts fit together. The tests run outside the game, from this
folder:

```sh
sh tests/all.sh
```

They need Lua 5.1, and Python 3 with `lupa` for one of them. `tools/preview.py` draws the window as a web page, and
`tools/make_art.py` draws every picture in `Forvender/Art`; both also need `numpy` and `Pillow`.

## Credits

These addons are worth a look. The first two inspired Forvender, and the third works together with it:

- [Controller Forever](https://www.curseforge.com/wow/addons/controllerforever) makes the whole game feel at home on a
  controller. Forvender's console look started there, and its "Mirror Controller Forever" theme follows the look you set in
  that addon.
- [KelaVendor](https://www.curseforge.com/wow/addons/kelavendor) showed how much more a vendor window can do, such as repairs,
  junk, a history and a log of the vendors you have visited.
- [Forever Profiteer](https://foreverprofiteer.com) knows what your items are worth. The Vendor-best category is its list, and
  that addon does the selling.

Thank you to the authors of all three. Forvender is a separate fan project: it is not made or endorsed by them or by Blizzard
Entertainment, and the addon contains no code or art from any of them.

## License

[MIT](LICENSE): use, change and share it as you like, as long as the copyright notice stays with it. The screenshots show
Blizzard's art, which this license does not cover.
