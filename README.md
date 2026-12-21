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

Open **Settings → AddOns → LitePlus** for five groups on one page. These cover **Maps and leveling**, **Combat alerts**, **Bags and bank**, **Item tooltips**, and **Character inventory**. Hover over a setting for details.

## Combat alerts

**Show spell alerts** displays class effects around your character. **Highlight triggered action buttons** highlights matching spells on Blizzard's main and extra action bars. Both settings and **Visual countdown** start enabled. Turn on **Numeric countdown** to see seconds beside an alert. You can hide the center effects if another addon provides them. Blizzard's own alerts keep their game settings.

Outside combat, use **Preview alerts** or type `/lpproc test` to see one sample effect and the matching buttons for your class's supported triggers for five seconds. You can change either countdown during the preview. Toggling **Show spell alerts** ends the preview. Adjust the size and opacity of the center effects under **Combat alerts**. A gold border indicates a trigger. The usual range, resource and cooldown requirements still apply.

| Class | Examples of triggers and highlighted actions |
| --- | --- |
| Mage | Fingers of Frost or a frozen target → Ice Lance. Missile Barrage → Arcane Missiles. Three stacks of Heating Up → Pyroblast. |
| Warlock | Shadow Trance → Shadow Bolt. Decimation → Soul Fire. |
| Druid | Eclipse → Starfire. |
| Paladin | Infusion of Light → Holy Light. Hammer of Wrath lights up when usable against an enemy. |
| Priest | Searing Light → Holy Nova. |
| Shaman | Five stacks of Maelstrom Weapon → Lightning Bolt. |
| Hunter | Rapid Killing → Aimed Shot, Arcane Shot and Multi-Shot. Mongoose Bite and Counterattack light up when usable. |
| Rogue | Ghostly Strike → Ambush and Garrote. Riposte and Shank light up when usable. |
| Warrior | Overpower, Revenge, Execute and Victory Rush light up when usable. |

Fingers of Frost shows both arcs at two charges and only the left arc at one. Ice Lance has the same moving gold border whether you have Fingers of Frost, the target is frozen, or both. The border clears when neither effect remains. The center alerts still show each effect separately. General effects such as Clearcasting have a center alert only.

**Visual countdown** shrinks timed alerts from both ends. The side arcs shrink vertically, and effects above and below your character shrink horizontally. **Numeric countdown** starts off. Use either countdown, both or neither. Turning off the numbers keeps stack counts visible. If you previously disabled **Show time left on spell alerts**, both countdowns start off.

The game supplies the remaining time and stack counts. When Blizzard highlights a button, a faint outline can remain behind the shrinking effect. A highlight based solely on an action becoming usable has no timer.

LitePlus matches ranks by spell ID and localized name. A macro is supported when the game identifies its current action as a spell. Duplicate buttons can light up together. New displays and changes to the center effects wait for combat and aura restrictions to end. If a page change needs more copies than were prepared, the extra copies wait as well. Unreadable button positions are skipped.

For troubleshooting, type `/lpproc` to print each distinct matching spell ID on visible action bars and follow native spell alert events in chat. This works with only **Show spell alerts** enabled. Type it again to stop. The numbers describe Blizzard's own button glow. A zero can appear while LitePlus is adding a highlight. The trace is local and ends on reload.

## Forever quest database

LitePlus includes an offline leveling quest database built from QuestieDB's Forever data and eligibility rules. All The Things (ATT) fills clear gaps, such as regional maps, and supplies comparison evidence. Each quest has a leveling region and, when the data supports it, pickup and turn-in regions. The database indexes known NPC and world object pickup coordinates for one-time quests by regional map. Two rewards that require Legacy Points are omitted for all characters because LitePlus cannot verify their eligibility. Task counts and XP from this data are intended for comparing leveling zones. The data loads into the addon's private namespace and requires no additional addon. The [database maintenance guide](docs/forever-quest-database.md) describes the fields and update process.

The full distribution and combined database are provided under GPLv3. Original LitePlus code is also available under MIT. Each installation ZIP includes the runtime quest table and a link in `NOTICES.txt` to the matching GitHub source archive, where `QuestDBSource/` contains everything needed to rebuild it offline. [GPLv3 license](LICENSE) · [License and attribution notices](NOTICES.txt) · [Source and rebuild instructions](QuestDBSource/README.md)

## Minimap button

Left-click the LitePlus minimap button outside combat to open settings. The button supports the round minimap. Drag it along the rim to save its position across characters. The button is shown by default. You can hide it or show it again under **Settings → AddOns → LitePlus → Show minimap button**.

## Leveling zones

With **Mark quest objectives on nameplates** enabled, a small dot appears to the left of an NPC's health bar when the game lists an unfinished quest objective for that NPC. The dot disappears once all objectives for that NPC are complete. This setting is on by default under **Maps and leveling**.

Open a zone in Blizzard's world map to see yellow exclamation marks where NPCs or objects such as wanted posters offer one-time quests to your character. When several NPCs offer the same quest, the map shows their known locations for your faction. Accepting the quest removes it from every pickup location. Quests at the same location share a mark. Hover to see each quest's suggested level and name in the game's difficulty color for your character. When marks overlap, the tooltip lists each distinct level and name under the pointer once. Pins use your actual level and quest history, including when you browse another zone. They hide during combat and return afterward. **Show available quests on zone maps** is enabled by default and works independently of the leveling zone button.

The larger round button starts with its center 2% of the screen width from the left edge and 40% of the screen height from the bottom. Drag it to save its relative screen position across characters and resolutions. The red badge counts suitable quests you can start here or already have in progress for this zone. Hover to compare the top two destinations, or click to see up to four recommendations. A star marks your current zone. If it is missing from the list, it appears at the bottom. The highlighted row controls the summary below the list.

At level 16 the three level columns show quests at levels **13–14**, **15–16** and **17–18**. The ranges move with your level. **To do** is their sum. **Next** estimates how many more suitable quests you could unlock here. **Preview level** repeats the comparison one level ahead using your actual quest progress. The badge stays at your real level.

Hover a row for a short quest list. Click it to select the zone and pin the full, scrollable list. Levels and names use the game's quest difficulty colors, including in the preview. Click the row again to collapse the details. Unaccepted quests that start elsewhere or lack a confirmed local pickup stay in a separate section outside the count. Once you accept one it counts in its leveling zone. When its objectives are complete, it leaves the work count and appears under its known turn-in zone. An unknown turn-in stays labeled in its leveling zone's details.

The summary separates known base XP for current work and projected quests from the reward XP ready to hand in here. Only known ready rewards count toward the level-up hint. Turn-in XP stays marked unknown while rewards load. Percentages use the XP needed for one full level at your current level.

The bottom two rows show time played at your actual level, estimated time to the next level, average XP per hour at this level and total character playtime. The average and estimate use all time played at this level, including travel and idle time. Both appear after five minutes at this level. The time estimate also requires some XP earned. Selecting another zone or previewing the next level keeps these figures tied to your actual progress.

The first time you open the window after login or `/reload`, LitePlus requests `/played` once if it has not already received the times. Blizzard prints the usual two chat lines for that request. Time continues to accrue while the window is closed. Typing `/played` refreshes both times.

### How the recommendations work

LitePlus checks your history, log, eligibility and prerequisites. It counts each quest once, excludes repeatable, daily, dungeon and raid quests, and keeps mutually exclusive branches separate. Travel distance has no effect.

- **Current work** covers three levels below you to two above. Same-level or lower quests carry full weight. Quests one or two levels higher carry 75% or 50%. Known base XP adjusts each weight by up to 10% against the median for that quest level. Missing XP has neutral weight.
- **Regular follow-ups** assume you turn in local work and ready quests, then look ahead two rounds at the same level. The first round earns half weight and the second earns a quarter. Each predicted step needs a local pickup and hand-in. A missing or cross-zone endpoint stops that path. Objectives may still involve travel.
- **Low-level prerequisites** appear in the details when doing one or two extra quests here could unlock at least two additional suitable quests per prerequisite. **After local turn-ins** marks a step you can pick up once you hand in earlier work here. A low-level step in the middle of a chain uses the remaining forecast rounds. If two paths meet, their shared follow-ups count once. The low-level quests earn no points. Every prerequisite halves the weight of its additional rewards. For example, one prerequisite unlocking two suitable quests in succession adds half the first quest's weight and a quarter of the second's.

Projected points can add at most 50% to a zone's current score. The counts and XP estimates show the full projection. If a zone has no suitable work yet, the window can show one **backup** with potential follow-ups separately. Open its details to see which prerequisites to do or quests to turn in. Toggle the feature in **Settings → AddOns → LitePlus → Show leveling zone button**.

## Movable backpack and bank

Enable **Move default backpack and bank** under **Settings → AddOns → LitePlus → Bags and bank**, then drag either window by its title bar outside combat. A single click on the combined backpack title toggles its bag menu. The default combined backpack and the bank each remember their own account-wide position. Turning the option off restores Blizzard's layout and keeps your saved positions. **Reset positions** clears only the two native window positions. Both unified windows keep their own positions. Individual bags keep their default layout.

## Unified backpack

**Unified backpack**, under **Settings → AddOns → LitePlus → Bags and bank**, is enabled by default for new settings and works with the usual bag keys and bag buttons. Existing preferences, including an explicit off setting from the former preview, are preserved. You can also click **Open backpack** beside the toggle or type `/lpbags`. Enabling it while the bags are already open preserves Blizzard's existing open state and NPC ownership. Bag-bar highlights follow the unified window. Turning it off restores Blizzard's backpack. The bank has its own setting. Enabling or disabling the replacement during combat takes effect after combat ends.

The backpack follows Baganator's single-view grouping. The main backpack and general-purpose bags share the top grid. Profession and ammunition bags are grouped by type below it, even when equipped in an ordinary bag slot. Bags of the same type share one section, ordered by their first equipped slot. A generic reagent bag has its own section with a gold leaf icon. A profession bag in that slot joins its matching section. For example, mining bags share a single pickaxe button. The keyring comes last, marked by a gold keyhole.

Bottom icons expand or collapse each special section outside combat. Sections start expanded except for keys. Each choice is saved, and existing reagent/keyring preferences are retained when upgrading.

Hover over a visible bag button on Blizzard's bag bar to highlight that bag's slots, including empty ones. Hover over a section icon at the bottom of the unified backpack to highlight every bag in that section. Use the gold keyhole there to highlight keys. Hovering keeps collapsed sections closed.

Outside combat, drop an item on the blank space between slots or at the end of a row. You can also click there while holding an item, including a split stack. LitePlus looks for an empty slot in the keyring or a matching specialized bag first, then in a generic reagent bag for crafting materials, then in a regular bag. Spare bags and quivers go only into regular slots. Collapsed sections still accept items. If no suitable slot is free or the item's type is still loading, the item stays on the cursor. Try again once the item has loaded. Dropping directly on a slot keeps its usual behavior.

The Blizzard-style frame uses 12 columns, 37-unit item buttons, 4-unit spacing and 14-unit gaps between sections. Native divider textures separate sections without extra text headings. Hover over a bottom icon to see its section name. Tall inventories scroll without shrinking item buttons. The broom to the right of the search field runs Blizzard's built-in bag sort. The bottom-left currency menu shows readable currency balances and lets you expand or collapse the game's currency headers. The footer shows the current character's money. Hover over it for the recorded character balances when inventory tracking is enabled. Drag the title outside combat to save its position across characters and reloads.

The unified backpack shares a search term and the bank's input length limit with either bank window. Type or clear the search in either window to filter both. If one window stays open, it keeps the current search.

Buttons are prepared for actual bag capacity outside combat, then reused for combat opening. A layout with unreadable bag capacity or type, or a layout changed during combat, is hidden until it can be prepared. Reopen the backpack when it is ready. While an item's data loads, its slot stays hidden and cannot be clicked. Other slots update immediately. Closing the window or disabling the feature cancels outstanding item refreshes.

In Forever, verify the usual bag keys and buttons in both native bag modes, merchant and bank opening/closing, right-click use, dragging between bag types, Shift-click stack splitting, locked slots, search, scrolling, section toggles, position restoration and same-capacity bag replacements. Combat protection and taint still require the client.

## Unified bank

**Unified bank** shows your personal bank in a separate window with the same 12-column grid, scrolling, search and gold display as the unified backpack. Drag the title outside combat to save its position. It works with either backpack and with character inventory tracking turned off.

The setting is on by default under **Settings → AddOns → LitePlus → Bags and bank**. LitePlus preserves an existing off setting. Changes take effect on the next visit outside combat. If LitePlus cannot confirm that your character has the first free bank slot, Blizzard handles that visit and opens the slot. Close and reopen the bank to use the unified window.

The built-in bank space and ordinary bags share the top grid. Profession and ammunition bags of the same type share a section below it. Use the bottom icons to fold or expand sections outside combat. The bank remembers these choices separately from your backpack. Hover over a bank bag to highlight its slots, or over a section icon to highlight the group. Dropping an item between slots outside combat checks matching specialized bags first, including folded ones.

Right-click to transfer items, drag between slots or Shift-click to split a stack. The broom follows Blizzard's bank sorting confirmation preference.

The bottom row shows every bank bag socket. Each lock represents one unpurchased socket. Click any lock outside combat to buy the next socket in order. The price appears on the right in red if you lack the funds. Confirm the purchase in Blizzard's dialog, then drag a bag into the unlocked socket to add space. The price disappears when all sockets are unlocked.

While bank capacity or bag types are loading, the window shows a waiting message. Individual slots with incomplete item data stay hidden until they can be read. If the layout changes in combat, the grid returns after combat. Reopen the bank if the data remains unavailable.

## Enhanced item tooltips

Native item levels keep their original position, text and color. When the native tooltip has no item level, LitePlus adds it below the item name. Below the native description, LitePlus shows vendor and auction prices, equipment scores, then character inventory, with one blank line between nonempty sections. Recipe chat links and auction browse tooltips use the recipe for prices, item level and inventory counts, without scoring its crafted item. Enabling or disabling features preserves the order of the active LitePlus sections.

LitePlus hides the score section when all three talent trees show 0% change. If any score changes, all three rows stay visible with class-colored labels, green gains, red losses and gray ties.

LitePlus reads static stats and weapon DPS from the game's item API and compares them with the game's primary comparison item, including the paired item for hand combinations. A missing comparison or zero baseline is shown as text. Scores use bundled wow-mcp weights for six leveling brackets through 59 and the PvE profile at 60. **Show item levels and gear scores** controls the whole feature under **Settings → AddOns → LitePlus → Item tooltips** and is enabled by default. [Weight and set data guide](docs/forever-gear-weights.md)

For damage and tank specs, leveling scores value Intellect and Stamina based on the health and mana spent fighting a same-level enemy, recovery time between fights and the risk of pulling another enemy. Healing specs use a dungeon healing model.

Leveling hit weights assume same-level enemies and preset talent builds. They stay fixed within each bracket even if you choose different talents. Hit rating adds no points for Frost mages and Affliction warlocks at levels 21–59, Enhancement shamans at 41–59, or Shadow priests at 51–59.

Scores include known static set bonuses gained or lost in the swap. For example, equipping a third distinct Dreadmist piece adds 18 spell power. Going from four pieces to three keeps that bonus, and going from three to two loses it. For Spirit of Eskhandar, LitePlus counts the base 1% critical strike bonus from three pieces during both day and night. Triggered and on-use effects, resistances and unsupported attributes are outside the estimate. LitePlus skips the comparison if it cannot read the equipped pieces needed to count a set.

Profession bonuses count only when LitePlus can confirm the required skill rank. For example, Bloodvine needs 300 Tailoring. Equal physical and spell critical strike bonuses on the same set threshold count once. For Enhancement shamans and Protection or Retribution paladins, the weights combine both types, so the estimate skips set bonuses limited to one type.

## Auction prices

**Show auction prices**, under **Settings → AddOns → LitePlus → Item tooltips**, is enabled by default and works independently of item levels and equipment scores. Item tooltips show **Vendor** and **Auction** rows with yellow labels, white amounts and coin icons. LitePlus replaces a readable native sell price and leaves native price ranges in place. If the native sell line is missing, LitePlus omits the vendor amount. Prices are per item. Hold Shift over an item in your bags, inventory, bank, or received or outgoing mail attachments to see its stack estimate and the auction record time. Item links without a known stack size use one item. Items with no matching auction price show **Unknown**. Bind-on-pickup and account-bound item types have no auction row.

**Not accepted** replaces the vendor amount for items on the [vendor rejection list](Data/VendorRejections.lua) and for bag slots the game flags as having no value. The list covers 464 item IDs marked `NO_VENDOR_VALUE` in Forever build 71427, including Blinding Powder, plus [Crafted Light Shot](https://gitm.gg/guides/wow-forever-engineering-guide/), a reported refusal without that flag. A zero or missing price alone does not trigger the warning. **Merchants can still refuse unlisted items.**

Open **Auction Helper** along the bottom of the auction house. **Scan prices** at the top right updates tooltip prices, Gear Finder, Shopping List and Bag Valuation in one pass. You can still scan with any of the three pages turned off. Switching to another auction house tab hides the button and lets the scan continue. **Keep the auction house open until LitePlus reports that it has finished.** Closing it or turning off **Show auction prices** cancels the scan and keeps existing price records.

LitePlus also reads full scans that other addons start with `C_AuctionHouse.ReplicateItems`, without sending another request. For example, you can scan once with DungeonsForever's profession module. Each addon calculates its own prices and may finish at a different time. **Show auction house scan button** is on by default under **Item tooltips**. Turning it off keeps Gear Finder, shared scans and tooltip updates available. If the button is hidden when a scan arrives and LitePlus needs more time to read it, a chat message reminds you to keep the auction house open.

The button shows progress and the approximately 15-minute account-wide cooldown shared by full scans. LitePlus counts from the request and remembers the deadline across reloads and characters.

During that cooldown, use **Refresh list** or **Refresh value** at the bottom left of the corresponding page. These buttons also work when **Scan prices** is hidden. Both refreshes are manual. They update matching item and crafting tooltip prices without changing the full scan time, cooldown or Gear Finder recommendations.

Keep the page open while the progress count advances. Click the same button again to stop. Switching pages, starting another search, closing the auction house or entering combat stops further queries. Completed prices stay available. A failed or timed-out request does not establish that an item sold out. Check the individual quote or price tier time if the refresh stops early.

If LitePlus sees only the results of a scan, it keeps prices from browsing and searches observed since the previous scan in the current auction house session. It uses the arrival time for new quotes. The server's remaining cooldown is unknown in this case, so receiving the results does not start a new countdown.

If the server has not replied after 60 seconds for a LitePlus scan or 180 seconds for another addon's scan, LitePlus reports the delay. It can still process a late reply while the same auction house stays open. The original request time and the order of newer quotes are preserved. LitePlus sends no retry.

An interrupted or failed attempt shows **Scan incomplete**. A finished scan with incomplete variant data shows **Partly updated**. Both show the remaining cooldown. Base prices require only a readable item ID, quantity and buyout, so missing names cannot prevent their collection. The saved count includes only prices actually written. A newer quote received during a scan keeps its value and timestamp.

For gear, LitePlus compares the localized listing and link names. When one shows the base name and the other includes a random attribute, LitePlus uses the full variant name. This also applies to individual searches when the auction key and the result link differ in detail. An incomplete listing with only a base name waits for item data. A complete listing can supply the name even when the link is unavailable. Conflicting variant names leave the item's previous exact prices intact. Auction browse tooltips prefer the selected variant and use the link's full name if the auction key supplies only the base name.

When gear names are missing, LitePlus groups the affected listings by item ID and skips load requests for cached items. As soon as the client reports a successful load, those listings get priority in the next batch. If the auction link is still loading, LitePlus keeps the listing pending. Each batch reads up to 250 listings in total. Retries for an item ID are spaced at least 0.4 seconds apart. No extra auction search is needed.

The scan finishes as soon as all listings are resolved. Otherwise, LitePlus allows two seconds after the first pass for more item data to arrive, then checks the remaining listings once more. Missing variant names leave older exact variant quotes intact while still updating that item's base price. Only unreadable quantities or buyouts prevent replacing the affected item's price. If no usable prices remain, the scan reports failure. Once the listings arrive, 60 seconds without progress cancels the unfinished scan and preserves existing prices.

The full scan divides each listing's total buyout by its quantity and records the lowest positive unit price. Bid-only listings are excluded. Browsing and searches in Blizzard's interface also update the cache without extra queries. Browsing uses Blizzard's displayed minimum. In detailed search results, the buyout already applies to each item, even when several items share a row. If a missing price or quantity prevents confirming the minimum, LitePlus keeps the previous reference price and its original date.

Tooltip prices are estimates. Multiplying the last observed unit price by a stack size ignores the available quantity at that price, fees and deposits. Items absent from a later scan retain their previous price and original record time.

Base item-ID quotes are saved when their response arrives, including when you close the auction house immediately afterward. Exact equipment-name prices wait until all name mappings for that item ID in the same response are ready, then use the minimum across both the initially readable and delayed entries. Other item IDs do not wait for this group. Pending groups retain their original observation time and order; closing the auction house or disabling tracking drops unfinished groups and keeps previous exact prices. Partial commodity searches are completed when the client reports that their initial response or appended pages are ready. Each pending commodity retains its own identity and observation order, so delayed completion cannot replace a newer quote. Repeated scan requests during a known cooldown do not restart its countdown.

Only the latest price and its timestamp are stored. Markets are separated by region, ruleset (or realm), faction and client language. Ordinary items and equipment whose full name matches its base name use the item-ID price first, with old name-keyed records as a fallback. Equipment with an attribute suffix prefers its matching full-name quote and falls back to the base-item reference price when needed. Both use the **Auction** label. An unavailable base name is not guessed, and old records are not cleared. Turning the feature off stops collection and hides its button and tooltip rows while preserving all prices.

Auction prices and crafting totals below one copper show **<1** with the copper icon. Calculations keep fractional prices until the final amount is displayed.

## Profession crafting costs

Hover over the output icon or a material in your own profession crafting window to compare buying and crafting an item. **Show profession crafting costs** is on by default under **Item tooltips** and requires **Show auction prices**. Bags, chat links and auction listings keep their usual tooltips.

**Crafting cost** uses the last recorded auction prices of the recipe's direct materials, including any you already own. **Crafting savings** shows how much you save by making the item for yourself. **Sale profit** deducts the auction fee and material cost from the estimated selling price. For example, if an item sells for 1 gold and costs 97 silver to craft, making it saves you 3 silver. Selling it at a 5% fee would lose you 2 silver. Green indicates a gain, red a loss and gray a break-even result.

The default fee is **5%**. For neutral sales, enable **Settings → AddOns → LitePlus → Item tooltips → Use the neutral auction house fee (15%)**. This setting applies to both crafting and Bag Valuation. It changes the estimate only. Price sources stay the same. LitePlus rounds the fee down to whole copper for each estimated sale and assumes the deposit is returned on success. See the [Forever fee tables](https://umbralmarket.com/forever/auction-houses) and [sale example](https://maxdps.com/forever/auction-house).

Hold **Shift** to see the materials for one craft. For each material used more than once, the tooltip shows the unit price and multiplier in gray, followed by the subtotal in white. Single units show just the price. Coin icons mark gold, silver and copper. Fractional copper amounts show up to two decimal places. **≈** marks a rounded calculation. The subtotal uses the full unit price.

Prices are per item. For a fixed batch of several items, Shift shows prices, savings and profit for the entire batch sold together. A variable yield shows the cost per craft and output range. Missing material prices make the cost **Unknown**. Savings and profit require a fixed yield, known cost and a price for the finished item. If an older price needs a material's name, the open tooltip updates when the name loads.

All professions use the same rules for learned recipes with an item output and fixed material requirements. The output icon uses the selected recipe. A material uses the cheapest known unit cost among learned recipes that make it. LitePlus remembers recipe matches seen since login or reload. If a material has no match, open the profession that makes it with search and filters cleared. When estimating a robe, LitePlus prices the bolts directly. Hover over a bolt to compare buying it with making it from cloth.

## Shopping List and crafting plans

Open **Auction Helper → Shopping List**. Choose **Add item**, then drop a bag item into the first field or enter an item link or ID. Set a **One-time** quantity, a **Keep** quantity for regular restocking, or both. **Max each** accepts gold with up to four decimal places. Leave it blank for no limit. Entering zero excludes every paid listing. Click **Save**. Use **Details** to change an entry, set a quantity to zero or clear its one-time target.

Click **Remove** beside **Details** to clear an item's one-time target, restock quantity, pending count and price limit. If a crafting plan also needs the item, choose which plan or manual settings to remove. Each plan is listed by recipe, rank and product. Shared materials stay on the list for as long as another target needs them.

The list belongs to the current character. It combines all demand for an item ID, including different equipment suffixes. It deducts current bag contents once, including profession and reagent bags. Bank and other character records never reduce the shopping list. If the bags are still loading, missing quantities and the total wait for a complete count.

**Pending** is a manual count of purchased items still waiting for pickup. **Clear it when you collect them** to avoid counting them twice. LitePlus does not read your mail to update this field. Click an item to search Blizzard's Buy tab, check the actual variant and price, then buy manually. Return to Auction Helper to continue.

### Checking the list away from the auction house

Type `/lpshop` or click **View List** beside **Add to List** in your profession window. Drag the title to move the window. **Missing only** starts checked. Clear it to see items you already have. Your crafting plans appear below the items. Use the mouse wheel or page buttons for longer lists. Press Escape or use the same command to close the window.

At a merchant, **Shopping List · Sold here** appears beside the shop when it sells something you still need. It checks all pages under the current merchant filter. The page number tells you where to find each item. A green number on its shop icon shows how many you still need. Buy through the usual shop controls. The reminder updates as items reach your bags and disappears when you have enough.

For example, if a plan needs three bolts and one thread, a merchant who sells only the thread shows just that one purchase. After you buy it, the bolts stay on your portable list.

The estimate uses the displayed merchant prices and rounds up to whole packs. If the shop cannot confirm availability for a matching item, the reminder still lists confirmed offers and marks the total unknown. Extra costs, insufficient stock or an unreadable price also leave the cost unknown. Sold-out items and the Buyback tab have no reminders. Both views use the same character list, require no auction scan and hide during combat. Edit targets, plans and pending pickups in **Auction Helper**.

### Adding a crafting plan

In your own profession window, select a learned item recipe and click **Add to List** beside **Track Recipe**. LitePlus reads the craft count from the game. If the game disables the quantity field at zero because you lack materials, the plan starts at one craft. Adding the same recipe and rank again replaces the count and keeps your buying or crafting choice. Plans require fixed output and fixed direct materials. Clear optional reagent selections before adding a plan.

Under **Crafting plans**, change the number of crafts or switch between **Craft** and **Buy**. Click **Remove** on a row or **Remove plan** in its details to remove that plan. Craft mode reserves ingredients. Buy mode requests the finished items instead. Both batch comparisons use the full quantities before inventory and price limits. **To buy** shows the additional cost for the selected mode. One-time and Keep targets get the first use of inventory, pending items and cheaper listings, followed by plans in the displayed order.

For example, 12 bolts need 24 pieces of cloth. Keeping four extra and carrying eight leaves 20 to buy. If two pieces cost 1 silver each and the next 18 cost 3 silver each, the estimate is 56 silver. Setting a limit of 2 silver each leaves only two within budget and the full cost unknown.

### How shopping prices work

Click **Refresh list** to check items you still need after deducting bag contents and pending purchases. In **Crafting plans**, the same button also checks ingredients and finished items for both sides of the batch comparison, even when you have enough on hand. Shared items are queried once per refresh. LitePlus waits for all price tiers for each item before recalculating its cost.

You can also save targets before a full scan or open an item's full listings in **Buy**. **Details** shows the recorded price tiers, their time and available quantity. The list uses quantities from this login and market only. It works up from the cheapest tier, excluding identifiable listings from your current character. Full scans can still include unidentified sellers and other characters on your account. A search in **Buy** covers the selected variant. **Refresh list** combines equipment suffixes by item ID. Confirm the listings before buying.

An old tooltip quote or a browse minimum alone cannot establish how many you can buy. An empty result, insufficient supply, a price limit or incomplete data can leave the total unknown. This includes an item listing shared with your account when the game does not identify how many units belong to other sellers. A purchase invalidates the previous quantity. Click **Refresh list** to check the remaining supply. Targets and plans survive reloads, while price tiers are kept only in memory.

## Bag Valuation

**Auction Helper → Bag Valuation** checks which items in your bags can be auctioned. **Reserved** sets aside the shopping list's one-time, regular and crafting requirements. The same item ID shares one requirement across stacks and suffixes, allocated in bag order. Bound, locked or otherwise ineligible items cannot free up reserved auctionable items. For example, keeping five of eight auctionable potions leaves three in **Surplus**.

Click a column header to sort. Filter by item type, minimum surplus value, positive surplus, prices above the vendor offer or known prices. Hover for the vendor comparison and quote time. Left-click to check listings. Right-click to change the quantity to keep when Shopping List is enabled.

Click **Refresh value** to check current minimum prices for all auctionable surplus, including items on other pages or hidden by filters. LitePlus groups stacks, keeps gear variants separate and requests prices in batches. A confirmed empty result removes that item or variant from the current estimate and keeps the last recorded tooltip price and its date. This refresh leaves Shopping List price tiers unchanged.

**Gross value** prices the surplus before fees. **Net proceeds** estimates what you would receive if each row sold in one transaction at the displayed unit price. The tooltip and filtered total show the selected fee. Selling in smaller lots can change the rounding. The minimum value filter and vendor comparisons use pre-fee prices.

Both totals use matching quotes observed in the current market since login or reload. Random equipment variants need a matching name. Totals exclude unpriced surplus and wait if bag or reservation data is incomplete. They exclude deposits lost on failed listings. Actual sale prices may differ and vendors may refuse items. Posting and selling remain manual.

Both pages are enabled by default under **Settings → AddOns → LitePlus → Item tooltips** and require **Show auction prices**. They work with character inventory tracking off. **Enable auction house Shopping List** controls both profession buttons, the portable list and merchant reminders independently of **Show profession crafting costs**. Turning off Shopping List keeps its saved targets and reservations for Bag Valuation.

## Auction house Gear Finder

After a full scan, open **Auction Helper** to see **Gear Finder** and the time of the scan above the list. Outside combat, `/lpgear` toggles that page at the auction house or opens a movable window elsewhere. It uses the latest scan from this login or reload for the current market. **Enable auction house Gear Finder** is on by default under **Item tooltips** and requires **Show auction prices**. The scan button and tooltip scores can be hidden independently.

**Top picks** groups upgrades by slot. For gear, **Best gain** is the largest positive score change for the selected spec. **Best value** is the lowest buyout per point gained among upgrades worth at least 25% of that slot's best gain. **Both** marks an item that wins both comparisons. The initial spec follows the talent tree with the most points when it can be identified, otherwise the first profile. You can switch freely between the three specs. The list uses the same static weights, native comparisons and set bonuses as item tooltips. A confirmed empty slot can show points without a percentage.

**Lowest cost** shows the cheapest positive upgrade for each slot after applying your filters. At the same buyout, the larger gain wins. Set **Min. gain (%)** under **More filters** to skip small upgrades. For example, enter 10 to find the cheapest upgrade of at least 10% per slot. The 25% rule applies only to **Best value**.

**Bags** appear at the end of the same list. Choose **Bags** in the slot filter and **All upgrades** to compare the cheapest matching bag of each larger size. A bag fills an empty bag slot first or replaces your smallest equipped general-purpose bag. The built-in backpack, profession bags and quivers stay in place. The name shows capacity, **Gain** shows extra slots, and hovering shows the cost per extra slot. **Top picks** highlights the largest expansion and the lowest cost per extra slot across all eligible sizes. Specialization has no effect on bags.

Gear Finder checks the current character's backpack and four equipped bags. For each slot and spec, it compares the offer with the better of your worn gear and your best usable bag upgrade. If you wear a 30-point chest and carry a 50-point one, a 45-point offer leaves the upgrade list. A 60-point offer adds 10 points (20%). Hover for the bag item's name. The native item tooltip still compares against what you wear. **All gear** and **Wearable now** keep alternatives visible. Bank counts and other characters are excluded.

Item tooltips and Gear Finder use the same weapon slots. Main-hand and off-hand items use their designated hand even if both equipped weapons have identical links. A weapon that fits either hand follows Blizzard's comparison. If the game cannot identify which hand it replaces, the offer remains searchable without a recommendation.

A two-handed weapon in your bags competes with upgrades for either hand. When either option replaces both hands, the percentage uses the full hand combination. An empty off hand can gain a shield or off-hand item when a one-handed main weapon is confirmed. Comparisons cover one swap at a time, including Blizzard's selected partner for hand changes.

If both equipped weapons have the same link and Blizzard cannot distinguish them, Gear Finder checks a usable one-handed weapon in your bags in each hand separately. A two-handed offer must beat the better of those two swaps. When bag upgrades tie, the finder prefers one that replaces the same slot or pair of slots as the offer.

Gear Finder scores wearable items in batches. It groups missing data by item ID and combines list updates as items load. A potential bag upgrade holds recommendations for its slot while loading, including both hands for a weapon that can go in either hand. Gear Finder updates when your bags, equipment or level change. If you learn or drop a skill while the window is open, reopen it to check the new requirements.

**Higher levels** lists items above your level by slot, required level and price. You can search and inspect them without a predicted score. Gear Finder reads stats for items you cannot wear only when you use a stat filter in **Higher levels** or **All gear**. Unconfirmed variants remain searchable by name.

Choose **All upgrades**, **Wearable now** or **All gear** to broaden the list. The first row also lets you choose a spec, slot and item name. Open **More filters** for level range, minimum quality, maximum gold per item (decimals allowed), a stat and its minimum, armor or weapon type, affordability and minimum gain. Collapsing the filters keeps them active. Scroll with the mouse wheel or use the page buttons. Picks update after filtering.

- **Affordable only** uses the current character's balance and respects any lower per-item price limit.
- **Min. gain (%)** uses the unrounded increase and is inactive in **Higher levels**. For bags it measures the increase over the replaced bag's capacity. A positive gain from an empty or zero-score slot still qualifies.

The list shows the lowest single-item buyout observed per localized gear variant at the displayed scan time. Gear Finder skips listings it can identify as your current character's. Tooltip prices still include those listings. Offers with unknown sellers and listings from other characters on your account can still appear.

Click a row at the auction house to search Blizzard's Buy tab by the item's base name. If the base name is unavailable, Gear Finder uses the full name shown in the list. The search clears the selected category and keeps Blizzard's saved filters. Several variants can appear, so check the suffix, stats and current buyout before buying. Purchases are manual.

Switching tabs keeps the current comparison running until it finishes. During the same auction house visit, returning to the same scan restores your page without starting over. Gear Finder updates changed bag items and checks your budget if **Affordable only** is selected. A new scan, equipment change or level change starts a fresh comparison when you view the page.

While the capacity of an equipped bag is unknown, Gear Finder holds upgrade recommendations because that bag could contain better gear. You can still browse **All gear**.

In the Buy tab, hover over a result or listing to check for the green **Gear Finder target · Scan price** line. It appears only when LitePlus can match both the item ID and the full name you clicked. The line keeps the original scan price even if the **Auction** quote changes. It identifies the variant, so check the actual listing's attributes and buyout. Starting another search or scan, leaving Buy, closing the auction house or disabling Gear Finder clears the target.

Gear Finder uses full scans. Browsing and individual searches leave this list unchanged. A partial snapshot omits items whose minimum could not be established. Interrupting a scan keeps the previous snapshot. Turning off Gear Finder or auction prices clears the in-memory list and keeps the saved price history. Closing the window or entering combat stops scoring.

## Vendor Deals suspended

**Do not buy items based on the Vendor Deals estimates in version 0.5.0.** Merchants can refuse items such as Blinding Powder even when the game reports a sell price. If you still use 0.5.0, turn off **Enable auction house Vendor Deals** under **Settings → AddOns → LitePlus → Item tooltips**.

This revision disables the page, its setting and the collection of offers, even if you had enabled it previously. Saved preferences, regular price scans and Gear Finder are unaffected.

## Character inventory

Log in to each character on the same WoW account to record their gold and carried items. Hover over an item to see who has it. Character names use their class colors once you have logged in with that character. The **Quantity** column uses the game's link color for the bag and bank labels and white for the numbers. Offline characters and bags that are still loading show their last recorded bag count when available.

Bag counts are saved at the end of each inventory update when all changed bags are readable. LitePlus saves a personal bank snapshot only while the bank is open and all purchased pages are readable. If pages are still loading, LitePlus retries for up to four seconds after opening the bank or a new bank change. A partial read keeps the previous snapshot. Open item links refresh when the recorded quantity changes. The tooltip lists only positive recorded quantities, with bags and bank on the same row when both contain the item. An omitted bank entry can mean either no recorded bank snapshot or a recorded count of zero. If you close the bank immediately after a transfer, your bags may update while the bank still shows its earlier count. Reopen the bank to refresh it.

Hover over the money in LitePlus's unified backpack, or any coin at the bottom of Blizzard's backpack. By default, the tooltip lists characters from your current faction and ruleset (such as PvE, PvP or HC), using the realm when regional names are unavailable. Hold Shift to include all recorded characters and show the account total; pressing or releasing Shift updates the open tooltip. The first row shows your current character, followed by other matching characters in name order, then their total and a Shift hint in the default view. Characters with the same name show their ruleset or realm when known. The tooltip stays anchored to the money display as you move between coins. Balances and the total omit zero denominations. A zero balance displays as 0 copper. This works with both combined and separate native bags.

Records without a usable character name stay out of the list until that character logs in with tracking enabled. Characters whose faction or ruleset is still unknown remain available in the Shift view until their next login. **Track gold and item counts** is enabled by default under **Settings → AddOns → LitePlus → Character inventory**. Turning it off pauses collection and hides the LitePlus tooltips while preserving your records.

To remove a deleted character from inventory tooltips and the gold total, open **Settings → AddOns → LitePlus → Character inventory** on another character. The **Recorded characters** list fills the available width and grows from three to six visible rows before scrolling. Click the delete icon to the right of a character's name and confirm. Your current character has no delete icon. This also works while tracking is paused. If you later log in to that character with tracking enabled, LitePlus starts a new record.
