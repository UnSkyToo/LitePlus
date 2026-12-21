# LitePlus

**Small tweaks. Extra convenience.**

LitePlus is a lightweight addon built exclusively for **World of Warcraft: Forever**. It helps you find gear upgrades within your budget, turn recipes into shopping lists and choose where to quest next. No other addons are required.

[Player guide](docs/player-guide.md) · [Changelog](CHANGELOG.md)

## Settings

Outside combat, left-click the minimap button or open **Settings → AddOns → LitePlus**. Drag the button along the rim of a round minimap or hide it with **Show minimap button**.

**Quick access** opens the Shopping List, Gear Finder, unified backpack or leveling recommendations. Expand **LitePlus** to change settings, or search for a command or a keyword like **restock** or **upgrades**.

## Features and shortcuts

| Settings page | Try it in game |
| --- | --- |
| [Shopping and crafting](docs/player-guide.md#shopping-and-crafting) | See whether it's cheaper to craft an item or buy it. Click **Add to List** on a recipe, then use `/lpshop` outside combat to check missing materials. LitePlus highlights supplies you need at merchants. |
| [Auctions and valuation](docs/player-guide.md#auctions-and-valuation) | Hold **Shift** over a stack for its estimated value and quote time. Check **Bag Valuation** for proceeds after reserves and fees. |
| [Gear and scores](docs/player-guide.md#gear-and-scores) | Hover over gear to compare scores for all three talent trees. After a full scan, use `/lpgear` outside combat to compare **Best gain** and **Best value** by slot or find larger bags. |
| [Bags and bank](docs/player-guide.md#bags-and-bank) | Open the unified backpack with your usual bag keys or `/lpbags`. In combat, close Settings first. Search your bags and bank together or collapse specialty sections. |
| [Character inventory](docs/player-guide.md#character-inventory) | Hover over an item to see each character's recorded bag and bank counts. Visit each character's bank to refresh its record. Hold **Shift** over your money for all recorded balances. |
| [Maps and leveling](docs/player-guide.md#maps-and-leveling) | Find quest pickups on zone maps and unfinished objectives on nameplates. Click the leveling button to compare quests and XP by zone or preview your next level. |
| [Combat alerts](docs/player-guide.md#combat-alerts) | All nine classes have spell alerts and action button highlights. Type `/lpproc test` outside combat for a five-second preview. |

## Auction Helper

Talk to an auctioneer and open **Auction Helper** at the bottom of the auction house. Shopping List, crafting costs, Gear Finder and Bag Valuation require **Auctions and valuation → Enable auction prices**. This setting starts on. Turning it off preserves saved prices and shopping targets.

- **Shopping List** and merchant reminders work without a scan. Set quantities and price limits in the list. `/lpshop` shows your **Pending** total even with **Missing only** on. Clear **Pending** in Auction Helper after pickup to avoid counting a purchase twice.
- Click **Scan prices** for a full scan. **Keep the auction house open until LitePlus finishes.** During the roughly 15-minute cooldown, **Refresh list** and **Refresh value** update shopping and surplus prices without changing Gear Finder results.

**Gear Finder** checks your equipped gear and usable upgrades in your bags before recommending a purchase. Its results come from the latest full scan since login or `/reload`. Tooltip prices can come from an earlier visit. Check the variant and current buyout before buying.

**If you use version 0.5.0, [disable Vendor Deals](docs/player-guide.md#vendor-prices).** Merchants can refuse items with a listed sell price.

## About LitePlus

I built LitePlus for my own characters and share it for free. There's no fixed roadmap. I add features when I find a way to make an everyday task easier.

**A little bit of everything, a little more convenience.**

## Data and license

LitePlus includes an offline [quest database](docs/forever-quest-database.md) built from QuestieDB and All The Things, plus [gear weights and set bonuses](docs/forever-gear-weights.md) from wow-mcp.

The full distribution and combined quest database are licensed under [GPLv3](LICENSE). Original LitePlus code is also available under MIT. Each installation ZIP includes [NOTICES.txt](NOTICES.txt) with attribution, license terms and a link to the matching source archive.

[Quest database rebuild instructions](QuestDBSource/README.md)
