# PawnUpgrade

One answer on your gear for **WoW Forever** (interface 16001), part of Grey's Addons. Pick your spec once, and everything is judged with that spec's weights from your installed [Pawn](https://www.curseforge.com/wow/addons/pawn).

- **Asks your spec, once.** Each talent set gets its own answer, and your own Pawn scales are offered too.
- **Weights come from Pawn, live.** When Pawn updates, or you edit a scale, the new numbers are used.
- **Item tooltips** say how much better or worse an item is, and what it was compared with.
- **Arrows** on upgrades in the default bags and Baganator, on quest rewards, and on loot rolls.
- **Auto-equip** puts on upgrades from your bags, out of combat. It never equips something that would bind to you, leaves items alone that you took off yourself, and skips trinkets unless you turn them on.
- **Pop-up** in the middle of the screen with the percent gain when an upgrade is equipped or lands in your bags. Can be turned off.
- **Smallest gain that counts:** 0.1%, 1% (default) or 3%, for everything above.
- **Auction house tab:** scans every auction and lists the gear that is better than yours, with its gain and lowest buyout. Filter by slot and price, click an item for its current price, and buy it there. With Auctionator installed it uses that addon's scan and prices, so you can scan as often as you like. Without it, the game allows one full scan every 15 minutes, shared by all addons.
- **Vendors:** sells grey items and repairs, if you turn that on.
- **Other gear hints go quiet:** Pawn's own tooltip lines, RestedXP's upgrade tooltip and quest reward picks, and OneForAll's gear value. Their settings are put back at logout.

## Installation

Install and enable Pawn. Copy the `PawnUpgrade` folder into `World of Warcraft\_forever_\Interface\AddOns\` and restart the game.

## Commands

| Command | What it does |
| --- | --- |
| `/pu` | Pick your spec |
| `/pu options` | Settings (also under Options > AddOns) |
| `/pu status` | Show which spec is in use |
| `/pu equip` | Put on upgrades now, including items you took off |
| `/pu forget` | Let auto-equip use the items you took off again |
| `/pu quiet` | Hide or show the other addons' hints |
| `/pu minimap` | Hide or show the minimap button |

Minimap button: left-click for settings, right-click to pick your spec, drag to move it.

## Good to know

- Pawn only values stats. "Use" and special "Equip" effects and set bonuses have no score; the tooltip says so when an effect is involved, and auto-equip won't replace an item that has one.
- For melee specs a two-hander isn't compared with a pair of weapons or a weapon and shield. Pawn's points can't settle that. For casters and hunters both hands are added up.
- Pawn's rogue scales rate weapons marked "Off Hand" as unusable. PawnUpgrade gives them their normal value.

## Tests

```
pip install lupa
python tests/run.py
python tests/run.py --live "<path to Interface/AddOns>"
```

`--live` also reads the installed Pawn's weights.
