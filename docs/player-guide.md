# LitePlus player guide

[Back to LitePlus](../README.md) · [Changelog](../CHANGELOG.md)

Open **Settings → AddOns → LitePlus** and expand **LitePlus**. The sections below follow the seven settings pages in order. Hover over any setting for details, or search for a command or a keyword such as **materials**, **restock**, **upgrades** or **alts**.

Outside combat, left-click the minimap button to return to the LitePlus home page and clear the settings search. Drag it along the rim of a round minimap to save its position across characters. You can hide or restore it with **Show minimap button**.

Use **Quick access** on the home page to open a window outside combat. The slash commands toggle their windows.

| Window | Shortcut | When to use it |
| --- | --- | --- |
| [Shopping List](#shopping-and-crafting) | `/lpshop` | Check shortages and crafting plans outside combat, even before a scan. |
| [Gear Finder](#find-an-upgrade) | `/lpgear` | Review the latest full scan outside combat, at the auction house or elsewhere. |
| [Unified backpack](#bags-and-bank) | `/lpbags` | Search your bags and collapse sections by bag type. |
| [Leveling zones](#pick-a-zone) | Click the leveling button | Compare quests and XP across zones. |

Apply or discard pending game settings before switching windows. Opening Blizzard's Settings closes the auction house, bags and some other windows. During a scan or manual refresh, the minimap button warns you and leaves the auction house open. Opening Settings from the game menu can still interrupt the scan.

During combat, **Open backpack** is disabled on the home page and under **Bags and bank**. Hover over either button for a reminder. Close Settings, then use your usual bag key or type `/lpbags` to open a prepared unified backpack.

## Shopping and crafting

Keep **Enable auction prices** on under **Auctions and valuation**. **Enable Shopping List** controls the profession buttons, portable list and merchant reminders. **Show profession crafting costs** works independently of the list.

### Set a shopping target

1. At the auction house, open **Auction Helper → Shopping List → Add item**.
2. Drop in a bag item or enter an item link or ID. Set **One-time** for a single purchase, **Keep** for regular stock, or both.
3. Optionally set **Max each** in gold, with up to four decimal places. A blank field allows any price. Zero excludes all paid listings.
4. Click **Save**. Use **Details** to edit quantities, clear a one-time target or check price tiers. **Remove** lets you clear the manual settings or choose a plan to remove when several targets share an item.

**Pending** is for purchases you have yet to collect. Enter the quantity yourself and **clear it when you pick up the items**. Otherwise LitePlus counts them twice. It does not read your mail.

A gold line marks the item or plan you're editing. If paging, **Missing only** or a bag change hides that row, **Editing a hidden entry** appears below the editor. Your draft stays with the original entry. Check the name before saving.

Each character has a separate list. LitePlus combines demand by item ID across stacks and equipment suffixes. It deducts your carried items once, including profession and reagent bags, and leaves bank and alt inventories out of the calculation. If bags are still loading, the missing quantities and total wait for a complete count.

### Add a crafting plan

Outside combat, open your profession window, select a learned recipe, set the craft count and click **Add to List** beside **Track Recipe**. Plans require fixed materials and output. Clear optional reagents first. If the game locks the quantity at zero because you lack materials, the plan starts at one craft.

In **Auction Helper → Shopping List → Crafting plans**, choose **Craft** to reserve ingredients or **Buy** to request the finished items. Adding the same recipe and rank again updates the count and keeps your choice. Removing a plan leaves any materials that other targets still need.

The batch comparison prices both options in full. **To buy** shows the extra cost for your chosen option after stock, pending purchases and price limits. **One-time** and **Keep** targets get first use of inventory, pending items and cheaper listings, followed by plans in the order shown.

For example, 12 bolts require 24 pieces of cloth. If you want four extra pieces and carry eight, you need 20 more. Two at 1 silver and 18 at 3 silver cost 56 silver. With a limit of 2 silver each, only two qualify and the full cost is unknown.

### Shop away from the auction house

Type `/lpshop` or click **View List** in your profession window. Clear **Missing only** to include items you already have. Plans appear below the items. Drag the title to move the window and press Escape to close it.

If you entered a **Pending** quantity, the reminder shows the total across all items, including rows hidden by **Missing only**. After pickup, open **Auction Helper → Shopping List**, clear **Missing only** if needed and click **Details** on each collected item. Set **Pending** to zero and click **Save**. The reminder disappears when the total reaches zero.

At a merchant, **Shopping List · Sold here** lists needed items across all pages under the current filter. Check the page number and the green quantity on the shop icon. Buy through the usual shop controls. The reminder updates as items reach your bags.

The estimate rounds up to whole packs. Extra costs, insufficient stock or incomplete price or availability data can leave the total unknown. Sold-out items and the Buyback tab have no reminders. The portable list and merchant reminders work without an auction scan and hide during combat.

### Check auction supply

Click **Refresh list** to check shortages. On **Crafting plans**, it also checks the ingredients and products for both sides of the comparison, even when you have enough on hand. You can also save targets before a full scan or open an item's full listings in **Buy**.

**Details** shows the price, quantity and time for each tier. The list starts with the cheapest eligible units. An old tooltip price or a browse minimum alone cannot establish supply. Insufficient stock, a price limit or uncertain seller quantities can leave the total unknown. After purchasing, refresh to check the remaining supply.

Click an item to search **Buy**. That search covers the selected variant, while **Refresh list** groups suffixes by item ID. Check the exact variant and buyout before buying. Targets and plans survive a reload. Price tiers apply only to the current login and market.

### Compare crafting costs

Hover over a recipe's output or a material in your profession window. Hold **Shift** for material prices, quantities, subtotals and fixed batch totals.

| Tooltip | How to read it |
| --- | --- |
| **Crafting cost** | The cost of all direct materials at their last recorded auction prices, including materials you own. A missing price makes the cost **Unknown**. |
| **Crafting savings** | How much you save by making the item for yourself instead of buying it. |
| **Sale profit** | The estimated selling price less materials and the [auction fee](#auction-fees). |

An item worth 1 gold that costs 97 silver to make saves you 3 silver for personal use. Selling it at a 5% fee loses 2 silver. Green indicates a gain, red a loss and gray a break-even result.

Savings and profit require a fixed yield, known material costs and a price for the product. A variable yield shows the cost per craft and the output range.

The output icon uses the selected recipe. A material uses the cheapest known unit cost among learned recipes that make it. If a match is missing, open the relevant profession with filters and search cleared. For a robe, LitePlus prices the bolts directly. Hover over a bolt to compare buying it with making it from cloth.

## Auctions and valuation

Talk to an auctioneer and open **Auction Helper** at the bottom of the auction house. Opening a page never starts a scan. **Enable auction prices** is on by default. Turning it off pauses price collection, Shopping List, crafting costs, Gear Finder and Bag Valuation while keeping saved prices, targets and preferences.

### Choose a price update

| Action | What it updates |
| --- | --- |
| **Scan prices** | Tooltip prices, Gear Finder, Shopping List and Bag Valuation in one pass. |
| **Refresh list** | Quantities and prices for shopping shortages and, on the plans page, both crafting options. |
| **Refresh value** | Minimum prices for all auctionable surplus, even on other pages or behind filters. Shopping List price tiers stay unchanged. |
| Browse or search in **Buy** | Reference prices for the results you see. Full listings can also supply shopping quantities. |

Click **Scan prices** at the top right of Auction Helper. **Keep the auction house open until LitePlus finishes.** You can switch tabs during the scan. Closing the auction house cancels the scan and keeps previous prices.

Full scans share an account-wide cooldown of about 15 minutes across characters and reloads. LitePlus can also read full scans started by other addons. Turning off **Show auction house scan button** leaves shared scans and tooltip updates available.

Look for **Refresh list** or **Refresh value** at the right end of the row below **Scan prices**. Hiding **Scan prices** leaves both refresh buttons in place. Both work during the cooldown and update matching tooltip prices. They leave Gear Finder and the full scan time unchanged.

Stay on the page until the refresh finishes. Click the button again to stop. Switching pages, starting another search, closing the auction house or entering combat also stops further queries. Completed quotes remain available.

**Scan incomplete** means the scan failed or stopped early. **Partly updated** means some item details could not be confirmed. A delayed response can still arrive while the same auction house stays open. If a request times out, check the quote time before relying on the price.

### Read a price

Item tooltips show **Vendor** and **Auction** prices per item when available. Hold **Shift** for a stack estimate and the quote time. Links without a known stack size use one item. Bind-on-pickup and account-bound item types have no auction row.

The full scan records the lowest positive buyout per unit and skips bid-only listings. A stack estimate multiplies that price by the stack size. It ignores available quantity, fees and deposits. An item missing from a later scan keeps its last price and date. **Unknown** means no matching quote is available.

For gear with a random suffix, LitePlus prefers a quote for the full name. **Auction estimate** means the price comes from the item ID and no quote for the exact name confirms that amount. You may see this label while the game loads the base name or suffix. Keep the pointer over the listing to see the updated price when the names arrive. A different variant may have set the price, even if your item has no suffix.

Prices are separate by region, ruleset or realm, faction and client language. Shopping List and Gear Finder skip listings they can identify as yours. Tooltip prices can include your listings. Unknown sellers and other characters on your account can still appear.

### Bag Valuation

Open **Auction Helper → Bag Valuation**. **Reserved** covers one-time targets, regular stock and crafting plans in bag order across stacks and suffixes. Bound, locked and other ineligible items do not count toward that reserve. Keeping five of eight auctionable potions leaves three in **Surplus**.

Sort by a column header or filter by type, value, surplus, vendor comparison or known prices. Hover for the quote time and vendor comparison. Left-click to search listings. Right-click to edit **Keep** when Shopping List is enabled. Turning off Shopping List preserves its reservations. Both features work with character inventory tracking off.

**Gross value** uses pre-fee prices. **Net proceeds** assumes one sale per row. Both totals use matching quotes from this market since login or reload, exclude unpriced surplus and wait for complete bag and reservation data. A confirmed empty result removes that variant from the estimate while preserving the old tooltip quote. You post and sell items manually.

### Auction fees

Crafting profit and net proceeds use **5%** by default. For neutral sales, select **Use the neutral auction house fee (15%)**. The setting changes only the estimate. The fee rounds down to whole copper per sale, so splitting a sale can change the total. Estimates assume a returned deposit and exclude deposits lost on failed listings. See the [Forever fee tables](https://umbralmarket.com/forever/auction-houses) and [sale example](https://maxdps.com/forever/auction-house).

### Vendor prices

**Not accepted** flags items on the [vendor rejection list](../Data/VendorRejections.lua) and bag slots the game marks as having no value. Examples include Blinding Powder and [Crafted Light Shot](https://gitm.gg/guides/wow-forever-engineering-guide/). Merchants can still refuse unlisted items even when the game reports a sell price.

**Do not buy items based on Vendor Deals estimates in version 0.5.0.** In that version, turn off **Enable auction house Vendor Deals** under **Settings → AddOns → LitePlus → Item tooltips**. LitePlus disabled Vendor Deals in 0.5.1 and has since removed it. Regular scans and Gear Finder still work.

## Gear and scores

### Compare an item

**Show item levels and gear scores** adds a missing item level below the name and compares gear against what you wear. Hover over equipment to see the change for all three talent trees. Green means a gain, red a loss and gray a tie. The section disappears when all three changes are zero. Recipe links show the recipe's own information and skip the crafted item's score.

Scores use static stats, weapon DPS and known set bonuses gained or lost in the swap. The bundled [wow-mcp weights](forever-gear-weights.md) cover six leveling brackets through level 59 and PvE at 60. They assume preset builds. For example, hit rating adds no leveling points for Frost mages and Affliction warlocks at levels 21–59, Enhancement shamans at 41–59 or Shadow priests at 51–59.

Equipping a third distinct Dreadmist piece adds 18 spell power. Dropping from four pieces to three keeps the bonus, while dropping to two loses it. Profession bonuses require a confirmed skill rank, such as 300 Tailoring for Bloodvine. Triggered effects, on-use effects and resistances are outside the estimate. A missing comparison or a zero baseline can leave the percentage unavailable.

### Find an upgrade

1. With **Enable auction prices** and **Enable Gear Finder** on, run **Auction Helper → Scan prices**. Tooltip scores and the scan button can be hidden independently.
2. Open **Gear Finder** in Auction Helper or type `/lpgear` outside combat. Away from the auction house, the same list opens in a movable window.
3. Choose a spec and slot. Use **More filters** to set a budget, level range, quality, item type, stat minimum or minimum gain. Choose a stat to apply its minimum.

When collapsed, **Filters (2)** means two hidden filters are active. Hover over the button to see which ones. Hover over **Check filters** to find an invalid field. **Higher levels** ignores the minimum gain until you switch back.

| View | What it shows |
| --- | --- |
| **Top picks** | **Best gain** is the largest increase for the slot. **Best value** is the lowest cost per point among upgrades worth at least 25% of that gain. **Both** marks an item that wins both comparisons. |
| **Lowest cost** | The cheapest upgrade per slot after filtering. At the same price, the larger gain wins. Set **Min. gain (%)** to 10 to require at least a 10% improvement. |
| **All upgrades** | Every matching upgrade. Choose **Bags** to compare the cheapest bag of each larger size. |
| **Wearable now** and **All gear** | Broader lists that include alternatives with no confirmed gain. |
| **Higher levels** | Future options by slot, required level and price. These have no predicted gain. |

**Affordable only** uses this character's money and any lower price limit. Minimum gain uses the unrounded change. A positive gain from an empty or zero-score slot still qualifies.

### Why Gear Finder and tooltips can disagree

Gear Finder checks your backpack and four equipped bags for a better option before recommending a purchase. If you wear a 30-point chest and carry a usable 50-point one, a 45-point offer drops out. A 60-point offer gains 10 points (20%). Hover to see the bag item. The tooltip still compares against the 30-point chest. The finder ignores bank records and other characters.

Weapon comparisons cover one swap at a time. Main-hand and off-hand items use their designated slots. Weapons that fit either hand follow Blizzard's comparison. A two-handed weapon competes with both hands together. If the game cannot identify the replacement slot, you can still find the item in **All gear**.

For bags, **Gain** counts extra slots. A new bag fills an empty slot first or replaces your smallest general-purpose bag. Profession bags, quivers and the built-in backpack stay in place. **Top picks** shows the largest expansion and the lowest cost per extra slot.

### Check a listing

Gear Finder uses the latest full scan for this market since login or reload. Each price is the lowest single-item buyout seen for that variant. Click a row at the auction house to search **Buy** by base name. Blizzard's saved filters stay active. A green **Gear Finder target · Scan price** line confirms the item ID and full name and shows the original price. **Check the suffix, stats and live buyout before buying.**

Browsing, searches and manual refreshes leave the list unchanged. An interrupted scan keeps the previous list. A partial scan omits uncertain prices. Turning off Gear Finder or auction prices clears the list and keeps saved tooltip prices.

Comparisons update when your bags, equipment or level change. If you learn or drop a skill, reopen the window. While bag capacity or potential upgrades are loading, some recommendations may be unavailable. You can still browse **All gear**. Switching auction tabs keeps comparisons running and preserves your page for the same scan during that visit. Closing the window or entering combat stops scoring.

## Bags and bank

**Unified backpack** and **Unified bank** start enabled and can be switched independently. Existing choices carry over. Use the usual bag keys, bag buttons or `/lpbags` for the backpack. Visit a banker to open the bank. Drag either title bar outside combat to save its position across characters.

### Search, sort and move items

- Type in either search box to filter the unified backpack and either bank window together. The search stays until both windows close or you clear it.
- General bags share the top grid. Profession and ammunition bags group by type below it. The backpack also has sections for a generic reagent bag and keys. Click the bottom icons outside combat to expand or collapse sections. A **+** marks a collapsed section. Keys start collapsed. Each window remembers its own choices.
- Hover over a bag button to highlight its slots, including empty ones. Hover over a section icon to highlight the whole group. Collapsed groups stay closed.
- Outside combat, drop an item between slots or at a row's end to try a matching specialty bag first, even if collapsed. In the backpack, keys go to the keyring and crafting materials can use a generic reagent bag before ordinary bags. Spare bags and quivers need regular slots. If no suitable space is available or item data is loading, the item stays on the cursor.
- Right-click to transfer at the bank, drag directly onto a slot to place an item or Shift-click to split a stack. The broom runs Blizzard's sort. The backpack's bottom-left menu shows currencies.

### Add bank space

Click any lock in the bottom row outside combat to buy the next bank bag socket. Check the price, confirm in Blizzard's dialog and drag a bag into the new socket. Blizzard handles first-time bank setup. If its window opens on your first visit, close and reopen the bank to use the unified window.

### Switch layouts

Changing **Unified backpack** during combat takes effect afterward. A prepared backpack can still open in combat with the usual keys or `/lpbags` once Settings is closed. Changes to **Unified bank** apply on the next visit outside combat. Slots stay hidden while item data loads. Reopen the window if the layout remains unavailable.

Turn off either unified window to use Blizzard's layout for that window. LitePlus saves positions only for its own backpack and bank.

## Character inventory

Log in to each character with **Track gold and item counts** enabled. Hover over an item to see which characters have it, with separate bag and personal bank quantities. Offline characters and bags still loading can show their last recorded counts.

**Visit the bank on each character to refresh its record.** LitePlus saves a snapshot only when the bank is open and all purchased pages are readable. A missing bank entry can mean zero items or no snapshot. Closing immediately after a transfer can leave a new bag count beside an older bank count. Reopen the bank to refresh it.

Hover over the money in the unified backpack or any coin in Blizzard's backpack. The default view groups characters by faction and ruleset, using realm when regional names are unavailable. Hold **Shift** for all recorded characters and their total.

Turning off tracking pauses collection and hides the tooltips while keeping records. To remove a character's record, log in to a different character, open **Character inventory → Recorded characters**, click the delete icon and confirm. This works while tracking is paused. Logging back in with tracking enabled starts a new record for that character.

## Maps and leveling

### Find quests

- **Show available quests on zone maps** marks NPCs and objects offering one-time quests with yellow exclamation marks. Hover to see suggested levels and quest names in difficulty colors. Overlapping pins list each quest once. Accepting a quest removes it from all pickup locations. Pins use your actual level and quest history, even in other zones, and hide during combat.
- **Mark quest objectives on nameplates** puts a dot beside an NPC's health bar while the game lists unfinished objectives for that NPC. It disappears when all those objectives are complete.

Both options work independently of **Show leveling zone button**. The offline [quest database](forever-quest-database.md) uses QuestieDB's Forever records and eligibility rules, with All The Things filling gaps such as regional maps. Two rewards that require Legacy Points are excluded because eligibility cannot be verified.

### Pick a zone

Look for the round leveling button near the left edge of the screen. Drag to move it. The red badge counts suitable local quests you can start or already have in progress. Hover for two destinations or click for up to four recommendations. A star marks your current zone, which appears at the bottom if it misses the shortlist.

Hover over a row for a short quest list. Click to select that zone and pin the scrollable details. Click again to collapse them. Close the window with the **×** at the top right or click the round leveling button again.

| Column or control | Meaning |
| --- | --- |
| Three level ranges | At level 16, the columns cover levels 13–14, 15–16 and 17–18. They move with your level. |
| **To do** | The sum of those columns. Quests that start elsewhere or lack a confirmed local pickup appear separately until you accept them. |
| **Next** | An estimate of additional suitable quests you could unlock here. |
| **Preview level** | Repeat the comparison one level ahead with your actual quest progress. The badge and playtime figures stay at your real level. |

Once a quest is ready to hand in, it leaves **To do** and appears in its known turn-in zone. If the location is unknown, the quest stays labeled in its leveling zone's details. The summary separates base XP for current and projected work from ready rewards. Only known rewards ready to turn in here count toward the level-up hint. Percentages use one full level's XP.

### How zones are ranked

LitePlus checks your history, log, eligibility and prerequisites. It counts shared follow-ups once, separates mutually exclusive branches and excludes repeatable, daily, dungeon and raid quests. Travel distance does not affect the ranking.

- **Current quests** range from three levels below you to two above. Quests up to your level get full weight. One or two levels above earn 75% or 50%. Known base XP can adjust the weight by up to 10% against the median for that quest level.
- **Follow-ups** assume local turn-ins and look ahead two rounds at the same level. The first round earns half weight and the second a quarter. Each step needs a local pickup and turn-in. Objectives may still involve travel.
- **Low-level prerequisites** appear when one or two extra quests could unlock at least two suitable quests per prerequisite. The prerequisites earn no points and each halves the weight of the additional quests. **After local turn-ins** marks a step available once you turn in earlier work here.

Projected points add at most 50% to the current score. Counts and XP estimates show the full projection. A zone with no current work can appear as a **backup**. Open its details to see which turn-ins or prerequisites would unlock quests.

### Track leveling time

On first opening after login or `/reload`, LitePlus requests `/played` once if it still needs the times. Blizzard prints the usual two chat lines. Time keeps advancing with the window closed. Type `/played` to refresh it.

The bottom rows show time at your level and total playtime. Average XP per hour appears after five minutes and includes travel and idle time from the start of the level. The time estimate for the next level also requires some XP earned.

## Combat alerts

**Show spell alerts** displays class effects around your character. **Highlight triggered action buttons** adds gold borders to matching spells on Blizzard's action bars. Both start enabled. You can turn either off independently and adjust the size and opacity of the center effects. Blizzard's own alert settings stay unchanged. A gold border signals a trigger. Range, resource costs and cooldowns still apply.

LitePlus shows a moving gold border as soon as a spell triggers. If Blizzard is already highlighting that spell rank, LitePlus leaves the game's own effect visible. Restoring the UI with **Alt+Z** or turning alerts back on during a proc also restores the current center effect without repeating its fade-in.

### Preview and countdowns

Outside combat, click **Preview alerts** or type `/lpproc test` for a five-second sample of enabled effects and matching buttons. You can change either countdown during the preview. Toggling **Show spell alerts** ends it.

Center alerts fade in over 0.2 seconds. Timed effects fade out during the last 0.1 seconds, even with both countdowns off. Consuming the aura early clears its effect immediately. The preview includes both fades within its five seconds. The gold border on your action bar changes immediately.

- **Visual countdown** starts on. The bright part of the alert shrinks toward the center as time runs out. The ends stay faintly visible until the effect expires.
- **Numeric countdown** starts off. Turn it on to see seconds beside an alert. Stack counts stay visible either way.

Use either countdown, both or neither. If you previously disabled **Show time left on spell alerts**, both start off. A highlight based only on an action becoming usable has no timer.

### Examples by class

| Class | Trigger and highlighted action |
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

Fingers of Frost shows both arcs at two charges and only the left arc at one. Ice Lance keeps one moving gold border until both Fingers of Frost and the target's freeze are gone. The center alerts show the two effects separately. General effects such as Clearcasting have a center alert only.

### Check a missing highlight

LitePlus matches spell ranks by ID and localized name. Macros work when the game identifies their current action as a spell. If a spell appears only on a side bar, LitePlus reserves one highlight for a copy on another main bar page. If a page needs more highlights than are ready during combat, existing buttons keep theirs. Extra copies and changes to center effects can wait until combat and aura restrictions end.

Type `/lpproc` to print matching spell IDs on visible bars and follow native events in chat. The numbers describe Blizzard's glow, so a zero can appear while LitePlus highlights a button. This also works with only **Show spell alerts** enabled. Type the command again to stop. The trace stays local and ends on reload.
