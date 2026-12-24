# LitePlus Changelog

## 0.7.2

### Auction Helper

- Full scans now process up to 1,000 new listings per frame while retrying items that are still loading. LitePlus targets 6 ms of work per frame and reuses confirmed listing data to reduce repeated lookups.
- When many gear names are still loading after the initial two-second wait, LitePlus allows up to two extra seconds to confirm prices for specific variants. The scan finishes as soon as all listings are resolved.

### Bags and bank

- Fixed an issue where the unified backpack could block Blizzard from unlocking your first free bank slot. Reopen the bank after the initial unlock to use the unified window.

### Maps and leveling

- Seven repeatable Mount Hyjal quests no longer appear as one-time map pickups or count toward leveling recommendations.
- Removed 24 hidden Tier 0.5 armor set quests and four unavailable Silithyst quests from the leveling database.
- Corrected faction requirements for **Armaments of War**. Having **Chief Engineer Scooty** in your quest log no longer hides **Rig Wars**.

## 0.7.1

### Bags, bank, and settings

- **LitePlus has removed the drag and reset controls for Blizzard's backpack and bank.** To save a window's position, enable **Unified backpack** or **Unified bank** under **Settings → AddOns → LitePlus → Bags and bank**. Drag each title bar outside combat to position the windows independently.
- A **+** now marks collapsed sections in both unified windows. Hover over a section icon for instructions.
- If the game blocks a backpack layout change, your current bags stay usable and LitePlus retries after combat.
- Fixed Lua errors when opening LitePlus settings or searching for **Open backpack**.

### Auction Helper and shopping

- Gear tooltips now show **Auction estimate** when the price comes from the item ID and may belong to a different variant. Keep the pointer over the listing to see the price update as the full name loads.
- Gear Finder waits for unidentified items in your bags before recommending upgrades. You can still browse listings. Once the equipment slot is known, recommendations for other slots resume. Turning gear scores back on also refreshes your equipped set bonuses.
- Collapsed Gear Finder filters show how many are active. Hover over the button to review them or identify an invalid field.
- A gold line marks the Shopping List item or crafting plan you're editing. If a filter or page change hides it, the editor keeps your draft and shows **Editing a hidden entry**.
- `/lpshop` shows the total **Pending** quantity even with **Missing only** checked. Clear collected quantities in Auction Helper after pickup.
- **Refresh list** and **Refresh value** now sit below **Scan prices**, clear of the gold balance. **Total to buy** appears beside the page controls.
- Shopping List combines rapid bag changes into one refresh. When new quotes arrive, it recalculates costs for the affected items. Full scans skip an extra pass when all listings are readable.
- Removed the retired **Vendor Deals** feature. Merchant reminders, vendor prices, and **Not accepted** warnings remain available.

### Combat alerts

- Spell alerts pulse gently and fade in over 0.2 seconds. The visual countdown dims the ends while keeping the outline visible. Timed alerts fade out over the final 0.1 seconds.
- Action buttons now use a moving gold border without the initial burst. Highlights stay in place across page changes, and duplicate spell buttons get their own borders. Ice Lance keeps one continuous border while Fingers of Frost and a frozen target overlap.
- Fixed a brief flash when an aura and Blizzard's highlight end close together. Active alerts resume without repeating the fade-in after a full aura refresh, toggling the UI with Alt+Z, or re-enabling alerts.

### Leveling zones

- Added a close button to the leveling window. Zone tooltips now tell you whether clicking will show or hide quest details.

## 0.7.0

### Combat alerts

- Added spell alerts around your character and gold highlights on Blizzard action buttons for all nine Forever classes. Both start enabled. Control them separately under **Settings → AddOns → LitePlus → Combat alerts**, where you can also adjust alert size and opacity.
- Timed alerts shrink from both ends as they expire. **Visual countdown** is on by default and **Numeric countdown** is off. You can use either, both, or neither. If you previously turned off time displays, both stay off.
- Outside combat, click **Preview alerts** or type `/lpproc test` for a five-second preview. Type `/lpproc` to start or stop showing spell IDs and native highlight events in chat.
- Highlights follow action bar visibility and layout changes. For mages, Ice Lance keeps a single gold border until both Fingers of Frost and the target's freeze have ended.

### Settings and quick access

- Left-click the minimap button outside combat to open the LitePlus home page and clear the settings search. **Quick access** opens the Shopping List, Gear Finder, unified backpack, or leveling recommendations.
- Expand **LitePlus** in Blizzard's AddOns settings to browse seven feature pages. Search by command or keyword, such as `/lpshop`, **materials**, or **restock**. Your saved preferences carry over.
- During an auction scan or manual price refresh, the minimap button shows a reminder and keeps the auction house open.
- Both **Open backpack** shortcuts in Settings are disabled during combat. Close Settings and use your usual bag key or `/lpbags` to open a prepared unified backpack.
- The in-game AddOns list now groups LitePlus under **Lite's AddOns** (**Lite的插件** in Simplified Chinese). The README links to a new player guide organized by settings page.

### Maps and leveling

- Added pickup locations for 11 Mount Hyjal quests, including **Skill Issue**, and corrected class restrictions and quest prerequisites.
- Removed 14 unavailable Abyssal Council quests in Silithus and eight Ruins of Lordaeron dungeon quests from the leveling database.

## 0.6.1

### Shopping List and merchant reminders

- Type `/lpshop` or click **View List** in your profession window to check missing items and crafting plans anywhere outside combat. Clear **Missing only** to see everything on your list.
- When a merchant sells something you need, **Shopping List · Sold here** shows the shop page and estimated cost. Green numbers on item icons show how many you still need and update as purchases reach your bags. Both views work without an auction scan.
- With the portable list closed, visiting a merchant who sells none of your target items now skips the bag scan.

### Crafting and auction fees

- Profession tooltips now separate crafting costs from vendor and auction prices. **Crafting savings** compares making an item for yourself with buying it. **Sale profit** estimates what you would earn after material costs and the auction fee.
- Hold **Shift** to see material prices and subtotals. For materials used more than once, the tooltip shows the unit price and quantity beside the subtotal.
- **Bag Valuation** adds a sortable **Net proceeds** column and a total for the filtered results. Both net proceeds and sale profit use a 5% fee by default. For neutral auctions, enable **Use the neutral auction house fee (15%)** under **Settings → AddOns → LitePlus → Item tooltips**.

### Bank and Gear Finder

- Updated the unified bank and character inventory for Forever 1.60.2, with continued support for the 1.60.1 bank layout.
- **Gear Finder** keeps your page and finishes comparisons while you browse other auction house tabs. It waits for equipped bag sizes before recommending upgrades and rechecks missing item stats when you return.

## 0.6.0

### Unified bank

- Your personal bank now opens in a separate, movable window with search, sorting, and collapsible sections for profession and ammunition bags. **Unified bank** is on by default under **Settings → AddOns → LitePlus → Bags and bank**. Changes take effect on your next bank visit outside combat.
- Outside combat, click any lock in the bottom row to open Blizzard's purchase dialog for the next bank bag slot. The dialog closes if the price or slot changes or you enter combat.
- Fixed delayed slot updates, stale cooldown shading, and cases where the bank stayed open after another panel replaced it. Routine item changes now refresh only the affected bags.

### Shopping List, crafting plans, and Bag Valuation

- In **Auction Helper → Shopping List**, set one-time purchases, restock targets, and price limits per character. LitePlus deducts items in your bags and estimates the cost of shortages using recorded quantities at each price. If you enter purchases under **Pending**, clear that count when you collect them.
- In your profession window, hover over a recipe result or a material you can craft to compare making it with buying it. Hold **Shift** for material quantities, costs, and batch totals.
- Click **Add to List** on a learned recipe with fixed materials and output. Switch between **Craft** and **Buy** to compare batch costs. Plans share ingredients, so the same stock counts only once.
- **Bag Valuation** estimates the value of auctionable surplus after reserving items for your shopping targets and crafting plans. Right-click an item to change how many to keep. Estimates exclude fees and deposits.
- During the full scan cooldown, use **Refresh list** to check shortages and crafting costs or **Refresh value** to update prices for surplus items. Both pages and profession cost tooltips are enabled by default and require **Show auction prices**.

### Prices and quests

- Fixed understated auction prices for grouped buyouts and a rounding error that could lower stack totals by one copper. Prices below one copper now show `<1` beside the copper icon. Incomplete search results preserve the previous quote.
- The **Not accepted** vendor warning now covers 465 item IDs and bag slots flagged as having no value. **Vendor Deals** remains suspended.
- Updated quest prerequisites and pickup and turn-in locations. Map markers and leveling recommendations now check for Neutral or higher reputation with Timbermaw Hold on 16 Azshara quests.
- Fixed a Lua error when quest data arrived while hovering over a map marker. Markers and leveling previews now use standard tooltip lines when the game restricts text measurements.

## 0.5.2

### Leveling zones

- The leveling window now groups quests into three level ranges. **To do** counts suitable quests you can pick up locally or already have in progress for that zone. **Next** estimates how many more you could unlock over two rounds of local turn-ins.
- Expand a zone to see which low-level prerequisites can unlock more quests, including steps that become available after local turn-ins. Shared follow-ups count once. Quests that start outside the zone or lack a known pickup location are listed separately until you accept them.
- A zone with no suitable quests available yet can appear as a **backup** if local turn-ins or prerequisites could unlock more work there.
- The summary shows XP for current quests, projected follow-ups, and ready turn-ins separately. Only known rewards ready to turn in here count toward the level-up hint.

### Auction Helper and Gear Finder

- **Auction Helper** opens directly to **Gear Finder**. **Scan prices** now sits beside the last scan time at the top right of the page.
- Choose **Lowest cost** to find the cheapest upgrade per slot that meets your filters. For example, set **Min. gain (%)** to 10 under **More filters** to find upgrades of at least 10%.
- Select **Bags** and **All upgrades** to compare general-purpose bags by extra slots. Hover over a bag to see the cost per extra slot. Gear Finder assumes you fill an empty bag slot first or replace your smallest general-purpose bag.
- Gear Finder displays the full item name but searches Blizzard's **Buy** tab by base name when available. Hover over a matching variant to see the green **Gear Finder target · Scan price** line. It keeps the original scan price even if the auction quote changes.

## 0.5.1

### Hotfix for Vendor Deals

**If you're still on 0.5.0, avoid buying items based on Vendor Deals estimates.** Merchants can refuse items such as Blinding Powder even when the game reports a sell price. Until you update, go to **Settings → AddOns → LitePlus → Item tooltips** and uncheck **Enable auction house Vendor Deals**.

- LitePlus 0.5.1 suspends **Vendor Deals** automatically, even if you previously enabled it. The tab and its setting are hidden, and LitePlus stops collecting resale offers. Price scans and **Gear Finder** remain available.
- LitePlus now shows a vendor amount only when the game's tooltip includes a readable sell price. Blinding Powder and bag items marked as having no value despite a positive listed price show **Not accepted**.

## 0.5.0

### Auction Helper

- Open the new **Auction Helper** tab at the auction house and click **Scan prices**. One full scan fills both **Gear Finder** and **Vendor Deals**. You can switch tabs while scanning. Keep the auction house open until LitePlus finishes.
- **Gear Finder** ranks upgrades by slot and specialization. **Best gain** highlights the biggest improvement. **Best value** highlights the lowest cost per point among upgrades worth at least 25% of the best gain for that slot.
- Gear Finder compares offers against the better of your equipped gear and usable upgrades in your bags, including weapon combinations. Filter by budget, stats, armor or weapon type, and minimum gain. Use **Higher levels** to browse future gear by required level and price. Outside combat, type `/lpgear` to review the current session's scan away from the auction house.
- **Vendor Deals** finds listings you could buy for less than a vendor would pay. Expand an item to see quantities, costs, and estimated profit at each price. Filter by profit, return, or affordability.
- Both lists exclude auctions LitePlus can identify as yours on the current character. Click a result at the auction house to check live listings in Blizzard's **Buy** tab. Gear Finder remembers your page when you return. Purchases and sales are manual.

### Scans and prices

- LitePlus can use full scans started by other addons. Under **Settings → AddOns → LitePlus → Item tooltips**, you can hide the scan button and still receive price updates. Both lists require **Show auction prices** and start fresh after login or `/reload`.
- Auction scans and searches now distinguish gear variants more reliably when names or links load late. Newer search prices take precedence over older scan results. Vendor Deals updates as missing vendor prices arrive.
- If a full scan times out while waiting for a reply, LitePlus can still process a late response while the auction house stays open.

### Quests and leveling

- A dot beside an NPC's health bar marks unfinished quest objectives. It disappears when you finish them. **Mark quest objectives on nameplates** is on by default under **Maps and leveling**.
- Quest markers and leveling previews now use Blizzard's shared tooltip. Hovering over a marker inside a blue objective area shows the marker's quests. Moving off it restores the area's tooltip.
- Refreshed Forever quest data and pickup locations for build 71427. Added the level 60 Mount Hyjal quest **Skill Issue** and removed nine quests that start only from items.

### Bags and gear scores

- The unified backpack and bank now share one search. Type or clear it in either window to filter both. Closing one window keeps the search active in the other.
- Updated leveling weights for Stamina, Intellect, and hit rating. The three-piece Spirit of Eskhandar bonus now contributes its base 1% critical strike chance both day and night.
- Gear Finder and item tooltips now handle identical equipped weapons consistently. Item tooltips hide the score section when all three talent trees show 0% change.
- Incomplete character records no longer prevent settings from loading. LitePlus ignores invalid saved auction prices.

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
