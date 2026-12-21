# LitePlus

**Small tweaks. Extra convenience.**

LitePlus is a personal, lightweight World of Warcraft addon that brings together various utilities, quality-of-life improvements, and miscellaneous enhancements in one place.

LitePlus currently supports **World of Warcraft: Forever** only.

Originally created for my own gameplay, LitePlus has no fixed feature roadmap. New features are added whenever I find something worth improving, simplifying, or customizing.

The philosophy behind LitePlus is simple:

- Keep things lightweight and straightforward.
- Improve everyday gameplay.
- Add useful features without unnecessary complexity.
- Make World of Warcraft a little more enjoyable.

This is an ongoing personal project, shared with anyone who might find it useful. Features may be added, changed, or removed as the project evolves.

**A little bit of everything, a little more convenience.**

## Settings

Outside combat, left-click the minimap button or open **Settings → AddOns → LitePlus**. Drag the button along the rim of a round minimap or hide it with **Show minimap button**.

**Quick access** opens the Shopping List, Gear Finder, unified backpack or leveling recommendations. Expand **LitePlus** to change settings, or search for a command or a keyword like **restock** or **upgrades**.

## Features and shortcuts

The links below open the matching sections of the [player guide](docs/player-guide.md).

| Settings page | Try it in game |
| --- | --- |
| [Shopping and crafting](docs/player-guide.md#shopping-and-crafting) | Compare crafting and buying costs. Click **Add to List** on a recipe, then use `/lpshop` to check missing materials. |
| [Auctions and valuation](docs/player-guide.md#auctions-and-valuation) | Hold **Shift** over a stack for its estimated value and quote time. Check **Bag Valuation** for proceeds after reserves and fees. |
| [Gear and scores](docs/player-guide.md#gear-and-scores) | Hover over gear to compare scores for all three talent trees. After a full scan, use `/lpgear` to find upgrades and larger bags. |
| [Bags and bank](docs/player-guide.md#bags-and-bank) | Open the unified backpack with your usual bag keys or `/lpbags`. In combat, close Settings first. Search your bags and bank together or collapse specialty sections. |
| [Character inventory](docs/player-guide.md#character-inventory) | Hover over an item to see who has it. Visit each character's bank to update its record. Hold **Shift** over your money for all recorded balances. |
| [Maps and leveling](docs/player-guide.md#maps-and-leveling) | Find quest pickups on zone maps and unfinished objectives on nameplates. Click the leveling button to compare zones and preview the next level. |
| [Combat alerts](docs/player-guide.md#combat-alerts) | Type `/lpproc test` outside combat to preview spell effects, countdowns and action button highlights for five seconds. |

## Auction Helper

Talk to an auctioneer and open **Auction Helper** at the bottom of the auction house. Shopping List, crafting costs, Gear Finder and Bag Valuation require **Auctions and valuation → Enable auction prices**. This setting starts on. Turning it off preserves saved prices and shopping targets.

- **Shopping List** and merchant reminders work without a scan. Set quantities and price limits in the list. Clear **Pending** when you collect a purchase to avoid counting it twice.
- Click **Scan prices** for a full scan. **Keep the auction house open until LitePlus finishes.** During the roughly 15-minute cooldown, **Refresh list** and **Refresh value** update shopping and surplus prices without changing Gear Finder results.

Tooltip prices can come from an earlier visit. Check the variant and current buyout before buying.

**Vendor Deals is suspended.** Merchants can refuse items with a listed sell price. If you use version 0.5.0, [disable Vendor Deals](docs/player-guide.md#vendor-deals).

## Data and license

LitePlus includes an offline [quest database](docs/forever-quest-database.md) built from QuestieDB and All The Things, plus [gear weights and set bonuses](docs/forever-gear-weights.md) from wow-mcp. No additional addon is required.

The full distribution and combined quest database are licensed under [GPLv3](LICENSE). Original LitePlus code is also available under MIT. Each installation ZIP includes [NOTICES.txt](NOTICES.txt) with attribution, license terms and a link to the matching source archive.

[Changelog](CHANGELOG.md) · [Quest database rebuild instructions](QuestDBSource/README.md)
