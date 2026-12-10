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

LitePlus includes an offline leveling quest database built from QuestieDB's Forever data. All The Things (ATT) supplies regional and eligibility checks. Each quest has a leveling region and, when the data supports it, pickup and turn-in regions. Task counts and XP from this data are intended for comparing leveling zones. The table loads into the addon's private namespace and requires no additional addon. The [database maintenance guide](docs/forever-quest-database.md) describes the fields and update process.

The full distribution and combined database are provided under GPLv3. Original LitePlus code is also available under MIT. Each installation ZIP includes the runtime quest table and a link in `NOTICES.txt` to the matching GitHub source archive, where `QuestDBSource/` contains everything needed to rebuild it offline. [GPLv3 license](LICENSE) · [License and attribution notices](NOTICES.txt) · [Source and rebuild instructions](QuestDBSource/README.md)

## Minimap button

Left-click the LitePlus minimap button outside combat to open settings. The button supports the round minimap. Drag it along the rim to save its position across characters. The button is shown by default. You can hide it or show it again under **Settings → AddOns → LitePlus → Show minimap button**.

## Movable backpack and bank

Enable **Move backpack and bank** under **Settings → AddOns → LitePlus**, then drag either window by its title bar outside combat. A single click on the combined backpack title toggles its bag menu. The default combined backpack and the bank each remember their own account-wide position. Turning the option off restores Blizzard's layout and keeps your saved positions. **Reset positions** clears both. Individual bags keep their default layout.

## Character inventory

Log in to each character on the same WoW account to record their gold and carried items. Hover over an item to see who has it. Character names use their class colors once you have logged in with that character. The **Quantity** column uses the game's link color for the bag and bank labels and white for the numbers. Offline characters and bags that are still loading show their last recorded bag count when available.

Bag counts are saved at the end of each inventory update when all changed bags are readable. LitePlus saves a personal bank snapshot only while the bank is open and all purchased pages are readable. If pages are still loading, LitePlus retries for up to four seconds. A partial read keeps the previous snapshot. The bank field shows **Not recorded** until the first complete read. If you close the bank immediately after a transfer, your bags may update while the bank still shows its earlier count. Reopen the bank to refresh it.

Hover over any coin at the bottom of Blizzard's backpack. The tooltip stays anchored to the money bar as you move between coins. The first row shows your current character, followed by other recorded characters in name order. Characters with the same name show their ruleset or realm when known. The last row shows the total. Each amount includes gold, silver, and copper, even when a denomination is zero. This works with both combined and separate bags. **Track gold and item counts** is enabled by default under **Settings → AddOns → LitePlus → Character inventory**. Turning it off pauses collection and hides the LitePlus tooltips while preserving your records.
