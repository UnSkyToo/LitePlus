# LitePlus Changelog

## Unreleased

- Updated leveling weights and set pieces for Forever build 71427. Spirit of Eskhandar now counts its base 1% critical strike bonus at three pieces, including at night.
- Added the level 60 Mount Hyjal quest **Skill Issue** to the leveling database. Its pickup location and XP reward are still unknown.
- **Auction Helper** now groups **Gear Finder** and **Vendor Deals** in one auction house tab. **Scan prices** appears only on that tab. Switching tabs keeps the scan running.
- **Vendor Deals** shows buyouts below vendor price, with quantities by price, total cost and estimated profit. Filter by profit, return or affordability, then click an item to check current listings.
- Vendor Deals rechecks cached prices at the end of a scan and skips sorting and redrawing the list when a late price adds no deals.
- Vendor Deals keeps quantities, costs, profits and returns visible when Shift or new item data refreshes a tooltip.
- Individual auction searches now update gear variant prices when only the result link shows the full name.
- Gear Finder restores your page after a search even when a stat filter needs to load item attributes.
- Gear Finder keeps the most-used filters above the list. Expand **More filters** for the remaining options. The `/lpgear` command still works away from the auction house.
- Updated quest pickup locations and removed nine quests that start only from items. Leveling recommendations now skip one more repeatable quest and three more dungeon quests.
- Item tooltips and Gear Finder now use revised leveling weights for Stamina across 22 specs and Intellect in 16 of them. Healing profiles and level 60 PvE weights are unchanged.
- Gear Finder scores wearable gear against your equipment and bag upgrades. Filter by affordability, minimum gain or armor and weapon type. Browse higher-level gear by required level and price.
- Item tooltips and Gear Finder now give hit rating less weight while leveling as a Frost mage, Affliction warlock, Enhancement shaman or Shadow priest. Level 60 PvE scores are unchanged.
- Open **Gear Finder** at the auction house or type `/lpgear` after a full scan. Compare upgrades and value by slot, filter gear for current or future levels, and click a result to search Blizzard's Buy tab.
- Gear Finder excludes identified listings from your current character and refreshes affected offers together as item data and bag pairings become available.
- Item tooltips and Gear Finder share weapon slot comparisons, including identical equipped weapons. Gear Finder leaves ambiguous swaps unrated.
- Full auction scans now recheck missing gear names as each item loads. An incomplete listing with only a base name can still contribute to the correct variant's lowest price once it loads. Listings for the same item share a data request.
- Auction scans now distinguish gear variants when only the listing or the item link shows the full name. Browse tooltips use the selected variant's price even when the sample link lacks its suffix.
- An incomplete character record no longer prevents LitePlus settings from loading. Invalid auction quotes are ignored.
- Inventory and auction updates now save the whole batch before requesting an item tooltip refresh.
- LitePlus now reads full auction house scans started by other addons, including DungeonsForever's profession module. Turn off **Show auction house scan button** under **Item tooltips** to hide the button while keeping price updates and tooltip prices active.
- Enabling price tracking mid-scan preserves newer search prices and avoids restarting the cooldown when results arrive. LitePlus can also use a late reply after the initial wait times out if you keep the auction house open.
- The unified backpack checks each bag once when opening and reuses its layout during routine item updates.
- Leveling zone previews now use Blizzard's shared tooltip, just like quest markers on the map.
- The unified backpack and bank now keep their search text and results in sync, whichever window you open first.
- Auction price updates refresh only tooltips for the affected items. Closing the auction house releases temporary price tracking data and keeps saved quotes.
- The leveling window sorts quest details when you first view a zone's list.
- A small dot beside an NPC's health bar marks unfinished quest objectives. Toggle it under **Maps and leveling**.
- Hovering over a quest marker inside a blue objective area now shows only the marker's quests. Moving back onto the area restores Blizzard's objective tooltip.
- Item tooltips hide the gear scores and their blank line when all three talent trees show 0% change.

## 0.4.3

### Leveling and quest maps

- The leveling window shows time played at your current level and total character playtime. After five minutes at this level, you can see your average XP per hour. Once you've earned XP, LitePlus also estimates the time to your next level. Both calculations include travel and idle time.
- When you first open the window after login or `/reload`, LitePlus may request your playtime. This prints the usual two `/played` lines in chat. Reopening the window uses the local timer.
- Updated the Forever quest database. Zone maps now mark quests offered by objects such as wanted posters and show known pickup locations for your faction when several NPCs offer the same quest. Accepting a quest clears it from all its pickup locations.
- Centered the quest count on the leveling button.

### Unified backpack

- Outside combat, drop an item or a split stack on blank space between slots to place it in a compatible empty slot. LitePlus checks the keyring and matching specialty bags first, even in collapsed sections. Spare bags and quivers go into regular slots. If the item is still loading or no suitable slot is free, it stays on the cursor.
- Hover over a bag button on Blizzard's bag bar or a section icon in the unified backpack to highlight its slots, including empty ones. Collapsed sections stay closed.
- Centered the backpack title and updated the sort and keyring icons to a broom and a gold keyhole.

### Gear comparisons

- Gear scores now include known static set bonuses gained or lost when swapping equipment, including paired weapons. For example, equipping a third distinct Dreadmist piece adds 18 spell power to the comparison.
- Profession bonuses count only when you meet the required skill rank. Matching physical and spell critical strike bonuses at the same set threshold count once.

## 0.4.2

- Fixed a startup error that could prevent the unified backpack from loading and keep LitePlus from appearing under **Settings → AddOns**.

## 0.4.1

### Backpack and settings

- **Unified backpack** is now on by default for new installations. If you already turned it off, LitePlus keeps that choice.
- **Settings → AddOns → LitePlus** now groups options under **Maps and leveling**, **Bags and bank**, **Item tooltips**, and **Character inventory**. **Open backpack** and **Reset positions** sit beside their respective toggles. Resetting positions affects only Blizzard's backpack and bank.
- The recorded character list now uses the full width of the settings page and grows from three to six rows before scrolling.
- While an item loads, its slot stays hidden and cannot be clicked. Other slots, locks, cooldowns, search results, and quest markers continue to update.
- Fixed title-bar dragging when switching back to Blizzard's combined backpack after combat.

### Inventory and item tooltips

- Bank counts now refresh when delayed item data arrives while the bank is open, even after an earlier retry timed out. Moving items between bags no longer triggers a full bank scan.
- Open item links refresh when recorded quantities change. Recipe links and auction tooltips show how many copies of the recipe you own. Failed item loads no longer trigger repeated tooltip requests.

### Auction prices and leveling

- Full scans with no usable prices now show **Scan incomplete** and keep the previous successful scan time. The saved count includes only quotes actually written, so newer prices received during a scan take precedence.
- Removed two Legacy rewards from map markers and leveling recommendations because LitePlus cannot verify their Legacy Point requirements.

## 0.4.0

### Unified backpack

- Enable **Unified backpack** under **Settings → AddOns → LitePlus → Default windows** to use the new window with your usual bag keys and buttons, or open it with `/lpbags`. It is off by default. Drag the title to save its position across characters and reloads.
- General-purpose bags share one grid, with profession and ammunition bags grouped by type below it. Bottom icons expand or collapse special sections, and tall inventories scroll. Search, sorting, currencies, item use, drag-and-drop and stack splitting are available in the same window.
- Bag-button highlights follow the unified window. Enabling it respects bags already opened manually or by an NPC. Turning it off restores Blizzard's backpack, and changes to the toggle during combat take effect afterward.

### Item tooltips and equipment scores

- **Enhanced item tooltips**, enabled by default, adds missing item levels and a stat-score comparison for each of your class's three talent trees. Scores use bundled wow-mcp leveling weights through level 59 and PvE weights at level 60. Gains are green, losses red and equal scores gray.
- Scores estimate static attributes and weapon DPS. Set bonuses and triggered or on-use effects are outside the estimate.
- Tooltip additions appear in a consistent order, with vendor and auction prices followed by equipment scores and character inventory. Recipe links use the recipe's own prices and item level.

### Auction prices

- **Show auction prices** is enabled by default. Tooltips show the last recorded reference price per item. Hold Shift over a known stack, including received and outgoing mail attachments, to see its estimated value and the quote time. Items without a recorded quote show **Unknown**.
- Click **Scan prices** in the default auction house's title bar to start a manual full scan. Keep the auction house open until it finishes. The button displays progress, partial or failed results, and the approximately 15-minute account-wide cooldown. Normal browsing and searches also update observed prices.
- Attribute-suffix equipment prefers its exact variant quote and can fall back to a base-item reference price. Ordinary equipment uses its current base-item quote first. Delayed names still allow base prices to update, while interrupted scans and unresolved variant groups preserve their previous records.

### Character inventory

- Backpack money tooltips now show characters from your current faction and ruleset by default. Hold Shift to include all recorded characters and the account total. Log in to each character to fill in faction information. Older records with unknown faction or ruleset remain visible in the Shift view.
- Item tooltips show positive recorded bag and bank quantities together on each character's row. Bank counts continue to use the last complete snapshot from a bank visit.

### Leveling zones and quest maps

- Updated the Forever quest database, giving priority to QuestieDB's explicit values and using All The Things to fill missing information. Recommendations and map markers now handle quests that require a spell to remain unlearned, including the Camping 101 series.
- Reduced repeated quest queries when browsing maps with collapsed quest-log headers, and reduced leveling-window refreshes when gaining XP.

## 0.3.0

### Leveling zones and quest maps

- The new movable leveling button shows how many suitable quests remain in your current zone. Hover for the top two destinations, or click to compare up to four based on your level, quest history, and prerequisites. **Preview level** shows how the ranking changes one level ahead.
- Select a zone to see its quests, known pickup and turn-in regions, and how much known XP comes from unfinished quests and ready turn-ins. Quest levels and names use the game's difficulty colors. The button and list stay behind the world map while it is open and return to their normal layers when it closes.
- Yellow exclamation marks on Blizzard's zone maps show known NPC pickup locations for one-time quests your character can accept. Hover over overlapping markers to see each quest once, with its suggested level. Map markers can be toggled independently of the leveling button and hide during combat.
- LitePlus includes an offline Forever quest database based on QuestieDB, with zone and eligibility data from All The Things. Both features work with LitePlus alone.

### Character inventory

- Open **Settings → AddOns → LitePlus → Character inventory** to remove an offline character's saved bag, bank, and gold records. Deletion requires confirmation and works while tracking is paused. When every character fits in the list, the mouse wheel scrolls the settings page.
- Backpack coin tooltips now align balances and the total in one column. Zero denominations are omitted, and an empty purse displays as 0 copper.

The complete addon and its combined quest database are distributed under GPLv3. Original LitePlus code is also available under MIT. See `LICENSE` and `NOTICES.txt` in the installation ZIP.

## 0.2.1

### Character inventory

- Hover over any coin in Blizzard's backpack to see each character's gold, silver, and copper. Your current character appears first, followed by the other recorded characters and the total. The tooltip stays anchored to the money bar in both combined and separate bag layouts. It replaces the settings button that printed balances in chat.
- Item tooltips now show class-colored character names and a **Quantity** column with separate bag and personal bank counts. The bag and bank labels use the game's link color, and the counts appear in white. Characters with the same full name show their ruleset or realm when available.
- Fixed missing gold and bag records when Forever returns an empty realm name at login. Switching characters immediately after a completed bag update now preserves the updated counts and the last recorded balance.

### Interface fixes

- The combined backpack reopens at its saved position without briefly appearing in Blizzard's default position.
- The in-game AddOns list now shows the LitePlus icon.

## 0.2.0

For World of Warcraft: Forever.

### Character inventory

- Hover over an item to see which characters on your account have it and how many are in each character's bags and personal bank. Log in to each character to start tracking. Offline characters and bags that are still loading show their last recorded counts.
- Moving a stack between bags preserves the recorded total, even if you log out during the transfer.
- Visit each character's bank to update its counts. LitePlus waits for all purchased bank tabs to load before saving. If you close the bank immediately after a transfer, reopen it to refresh the count.
- Choose **Show character gold** under **Settings → AddOns → LitePlus** to print each recorded balance and the total in chat. Tracking is on by default. Turning it off pauses collection and hides the tooltip counts while keeping your records.

### Minimap button

- Left-click the new button on the round minimap outside combat to open LitePlus settings. Drag it along the rim to save its position across characters. The button is visible by default and can be hidden in settings. Minimap button collectors can also position it.

### Backpack and bank fixes

- Click the combined backpack's title to toggle its bag menu, or drag the title to move the window.
- Resetting window positions or turning off dragging now restores Blizzard's bag scale after the bank returns to its default position.

## 0.1.0

Initial release for World of Warcraft: Forever.

- Drag the title bar of Blizzard's combined backpack or bank window outside combat. Each window remembers its own position across characters.
- **Move backpack and bank** is enabled on first use. Change it under **Settings → AddOns → LitePlus**. Existing preferences are preserved.
- Turn the option off to restore Blizzard's layout while keeping your saved positions. Choose **Reset positions** to clear both saved positions.
