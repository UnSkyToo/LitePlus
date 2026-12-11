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

## Forever quest database

LitePlus includes an offline leveling quest database built from QuestieDB's Forever data and eligibility rules. All The Things (ATT) fills clear gaps, such as regional maps, and supplies comparison evidence. Each quest has a leveling region and, when the data supports it, pickup and turn-in regions. The database also indexes known NPC pickup coordinates for one-time quests by regional map. Task counts and XP from this data are intended for comparing leveling zones. The data loads into the addon's private namespace and requires no additional addon. The [database maintenance guide](docs/forever-quest-database.md) describes the fields and update process.

The full distribution and combined database are provided under GPLv3. Original LitePlus code is also available under MIT. Each installation ZIP includes the runtime quest table and a link in `NOTICES.txt` to the matching GitHub source archive, where `QuestDBSource/` contains everything needed to rebuild it offline. [GPLv3 license](LICENSE) · [License and attribution notices](NOTICES.txt) · [Source and rebuild instructions](QuestDBSource/README.md)

## Minimap button

Left-click the LitePlus minimap button outside combat to open settings. The button supports the round minimap. Drag it along the rim to save its position across characters. The button is shown by default. You can hide it or show it again under **Settings → AddOns → LitePlus → Show minimap button**.

## Leveling zones

Open a zone in Blizzard's world map to see yellow exclamation marks at known NPC pickup locations for one-time quests available to your character. Quests at the same location share a mark. Hover to see each quest's suggested level and name in the game's difficulty color for your character. When marks overlap, the tooltip lists each distinct level and name under the pointer once. Pins use your actual level and quest history, including when you browse another zone. They hide during combat and return afterward. **Show available quests on zone maps** is enabled by default and works independently of the leveling zone button.

The larger round button starts with its center 2% of the screen width from the left edge and 40% of the screen height from the bottom. Drag it to save its relative screen position across characters and resolutions. The red badge at the top right shows how many suitable quests remain in your current zone. Hover to compare the top two destinations, or click to see up to four recommendations. A star marks your current zone, which also appears at the bottom if it falls outside the top four. The highlighted row controls the summary below the list.

Hover a row for a short quest list. Click it to select the zone and pin the full, scrollable list. Both lists align levels on the right and names on the left. The level and name share the game's quest difficulty color, using the preview level when selected. Click the row again to collapse the details. Pickup notes identify quests that start elsewhere. When the objectives are complete, a quest leaves the work count and appears under its known turn-in zone. Quests with an unknown turn-in location retain that label in their leveling zone's details. The footer shows known XP from work remaining and from quests ready to hand in here. Turn-in XP stays marked unknown while rewards load. The subtotal and level-up hint update as rewards become available. Percentages use the XP needed for one full level at your current level.

The list counts each available or in-progress quest once, from three levels below you to two above. It checks your character's quest history, log, eligibility and prerequisites, and excludes repeatable, daily, dungeon and raid quests. Same-level or lower quests carry full weight. Quests one or two levels higher carry 75% or 50% weight. Known base XP adjusts each weight by up to 10% against the median for that quest level. Missing XP has neutral weight. Travel distance has no effect. **Preview level** repeats the comparison one level ahead with your current quest progress. The button badge continues to count current-zone quests at your actual level. Toggle the feature in **Settings → AddOns → LitePlus → Show leveling zone button**.

## Movable backpack and bank

Enable **Move backpack and bank** under **Settings → AddOns → LitePlus**, then drag either window by its title bar outside combat. A single click on the combined backpack title toggles its bag menu. The default combined backpack and the bank each remember their own account-wide position. Turning the option off restores Blizzard's layout and keeps your saved positions. **Reset positions** clears both. Individual bags keep their default layout.

## Enhanced item tooltips

Hover over an item to see its item level when available. On usable equipment, one blank line separates the item level from three consecutive rows showing your class's talent trees on the left and their estimated stat-score changes on the right. Gains are green, losses are red and equal scores are gray. When Blizzard already displays the item level, LitePlus places the blank line and scores below it.

LitePlus reads static stats and weapon DPS from the game's item API and compares them with the game's primary comparison item, including the paired item for hand combinations. A missing comparison or zero baseline is shown as text. Set bonuses, triggered or on-use effects and attributes without a supported API mapping are outside the estimate. Scores use bundled wow-mcp weights for six leveling brackets through 59 and the PvE profile at 60. **Enhanced item tooltips** controls the whole feature under **Settings → AddOns → LitePlus → Default windows** and is enabled by default. [Weight source and update guide](docs/forever-gear-weights.md)

## Character inventory

Log in to each character on the same WoW account to record their gold and carried items. Hover over an item to see who has it. Character names use their class colors once you have logged in with that character. The **Quantity** column uses the game's link color for the bag and bank labels and white for the numbers. Offline characters and bags that are still loading show their last recorded bag count when available.

Bag counts are saved at the end of each inventory update when all changed bags are readable. LitePlus saves a personal bank snapshot only while the bank is open and all purchased pages are readable. If pages are still loading, LitePlus retries for up to four seconds. A partial read keeps the previous snapshot. The bank field shows **Not recorded** until the first complete read. If you close the bank immediately after a transfer, your bags may update while the bank still shows its earlier count. Reopen the bank to refresh it.

Hover over any coin at the bottom of Blizzard's backpack. The tooltip stays anchored to the money bar as you move between coins. The first row shows your current character, followed by other recorded characters in name order. Characters with the same name show their ruleset or realm when known. The last row shows the total. Balances and the total omit zero denominations. A zero balance displays as 0 copper. This works with both combined and separate bags. **Track gold and item counts** is enabled by default under **Settings → AddOns → LitePlus → Character inventory**. Turning it off pauses collection and hides the LitePlus tooltips while preserving your records.

To remove a deleted character from inventory tooltips and the gold total, open **Settings → AddOns → LitePlus → Character inventory** on another character. In the **Recorded characters** list, click the delete icon to the right of the character's name and confirm. Your current character has no delete icon. This also works while tracking is paused. If you later log in to that character with tracking enabled, LitePlus starts a new record.
