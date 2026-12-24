# LitePlus regression checks

Run each script from the repository root in a separate Lua 5.1 process. The scripts simulate the game client. They do not read or write your WoW saved variables.

```sh
lua tests/check-load.lua
lua tests/check-load.lua enUS
lua tests/check-spell-activation.lua
lua tests/check-spell-activation.lua enUS
lua tests/check-quest-import.lua
lua tests/check-leveling-zones.lua
lua tests/check-leveling-zones.lua enUS
lua tests/check-inventory-gold.lua
lua tests/check-auction-prices.lua
lua tests/check-auction-workflow.lua
lua tests/check-auction-workflow.lua enUS
lua tests/check-shopping-list.lua
lua tests/check-shopping-list.lua enUS
lua tests/check-shopping-tracker.lua
lua tests/check-shopping-tracker.lua enUS
lua tests/check-bag-valuation.lua
lua tests/check-bag-valuation.lua enUS
lua tests/check-crafting-plan.lua
lua tests/check-crafting-plan.lua enUS
lua tests/check-crafting-costs.lua
lua tests/check-crafting-costs.lua enUS
lua tests/check-gear-finder.lua
lua tests/check-gear-finder.lua enUS
lua GearWeightSource/check-tooltips.lua
```

The quest import replay feeds a small Camelot category to the offline adapter. It compares legacy and packed coordinates, single IDs and lists, and faction overrides without downloading either upstream database.

The load replay executes every Lua file in [LitePlus.toc](../LitePlus.toc) in order, then fires `ADDON_LOADED` for another addon and twice for LitePlus. It verifies that the real initializers register one LitePlus home page, seven child pages, 19 toggles and two sliders exactly once, with the expected search tags, shortcuts and dependencies. It runs with fresh defaults and again with each toggle set to its non-default value, checking that saved zero values, shopping targets, prices and the scan cooldown survive. Old `movableBags` records stay untouched and fresh profiles omit the field. Player login and deferred Blizzard UI callbacks stay pending. See the [module guide](../docs/modules.md) for ownership and dependencies.

### Settings in Forever

The basic load replay also checks the TOC order and runs both backpack shortcuts' XML `OnLoad` scripts on a fresh row. Only the simulated parent method creates the button, so skipping it reproduces the first-open error.

For the full settings replay, pass the **Interface/AddOns** directory from a trusted checkout of [71427](https://github.com/Gethe/wow-ui-source/tree/28a0b3411eda620d36866662e04400b8d27cdd2f), [71542](https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5) or [71567](https://github.com/Gethe/wow-ui-source/tree/3b81db7609867165b32032d9bc852a4ef6add27d). Run both locales for each build when changing Settings.

```sh
lua tests/check-load.lua zhCN "../wow-ui-source/Interface/AddOns"
lua tests/check-load.lua enUS "../wow-ui-source/Interface/AddOns"
```

Each run opens the home page and all seven subpages with fresh defaults, non-default settings and a ten-character inventory. Expect 44, 47 and 44 visible rows respectively. Turning off auction prices exposes three extra notes. The replay also opens search results before browsing the pages, clears the search, reverses the page order and checks that pooled controls get the right labels, values, click handlers and tooltips. It exercises combat transitions, shrinks and repopulates the character list, and checks callback cleanup on release.

The replay uses Blizzard's registration, search, list and control code. The Lua model creates the XML children, simulates frame pooling and displays all rows synchronously. Verify rendering, scrolling, protected actions and taint in Forever.

1. After `/reload`, click the minimap button. Check the four shortcuts and seven child pages in both languages. Search for `/lpshop` from the home page and click the minimap button again. The search should clear. Hide the minimap button and restore it from **Settings → AddOns → LitePlus**.
2. Search for **materials** or **买材料**. Check both the Shopping List checkbox and the separate button. Turn off **Enable auction prices** and visit Shopping and crafting, Gear and scores, Maps and leveling, Bags and bank, then Combat alerts. Only price-dependent controls should be disabled. Restore auction prices and check that choices return.
3. Open each shortcut and toggle the destination with its original command or leveling button. With the bank closed, search in the backpack. Open Settings and click **Open backpack**. Expect the usual cleared search after closing and reopening. Leave a game setting unapplied and verify that switching windows preserves the pending change.
4. Check the auction instructions on both relevant pages. Start a scan, then click the minimap button. The reminder should leave the auction house open and scanning. Repeat during **Refresh list** and **Refresh value**. When idle, opening Settings should close the auction house normally.
5. Enter combat with Settings open. On the home page and under **Bags and bank**, verify that **Open backpack** is greyed out and its tooltip explains how to open bags after closing Settings. Check the same action in `/lpbags` search results. The **Unified backpack** checkbox should remain usable. After combat, both buttons should follow that setting again. Close Settings and verify normal bag keys and `/lpbags` in combat with a prepared layout. Check for blocked actions and taint.

### Feature replays

The leveling replay uses synthetic quests for eligibility, mixed faction masks, weights, chain cutoffs and score limits. It checks low-level steps after local hand-ins, alternating quest levels and shared follow-ups reached through separate branches. It then loads the bundled quests and runs the actual window with a simulated character, including Darkshore's #3524 hand-in, the current-zone badge, next-level preview, delayed names and rewards, and a collapsed log. Run both languages after changing window text.

Played time checks cover the first request, invalid replies, time spent with the window closed, the five-minute threshold, zero or restricted XP, level previews, leveling up and reaching the cap.

The same replay loads a quest level while the pointer stays over a map pin. It checks that pins and zone previews use native tooltip lines while measurements are restricted. Once measurements are readable again, aligned rows return and the scrollable list can reopen with one click or on the next refresh. Check the click hint on both short and long lists, including while a previously hidden list recovers. Closing the panel must stop the playtime ticker and leave the round button available.

Other checks cover inventory snapshots and gold, auction scans and price ordering, Gear Finder recommendations and native search, and gear comparisons and tooltip layout. The auction replay checks seller filtering separately from tooltip prices. With a nonzero suffix, a matching plain name and price must still show **Auction estimate** until the base and variant names are known. The same tooltip must refresh in either loading order, even when the ID minimum stays unchanged. Gear Finder uses synthetic weights to exercise hand placement, bag pairings, localized variants and late item loads. The tooltip check uses the bundled weights and sets.

The auction workflow replay loads the participating modules in TOC order. It adds a recipe through the profession button, prices the combined deficit, switches to buying the output, edits a reserve from Bag Valuation and searches in Buy. It also checks grouped item buyouts, mixed sellers, incomplete search rows, partial, failed and cancelled scans, late pages, purchase invalidation, market changes, combat and disabling several pages in sequence.

The manual refresh cases in the same replay check missing quantities, both crafting alternatives, cold item keys, throttling, late and immediate page completions, self-owned listings and cancellation. With 20 missing items across three pages, the click reads the bags once and the 20 replies should make 20 local pricing calls. Bag cases cover filtered and reserved stacks, matching suffixes, missing listings, partial data, competing queries and splitting 101 keys into two requests. The full scan deadline, Gear Finder snapshot and unrelated price tiers must stay unchanged.

The Shopping List replay covers per-character storage, mixed plans, shared stock, price limits, pending pickups, links, drag and drop, delayed item names and unreadable bags. It checks removal of manual entries and individual plans, stale menus and selection after the last row on a page disappears. The Bag Valuation replay covers eligibility, bound and locked copies, reservation order across interleaved variants, price sources, incomplete snapshots, the reserve editor and timer cleanup.

The auction price replay checks that a complete scan saves 6,890 price keys without parsing them again for exclusions. The Shopping List replay checks that three bag notifications in one frame produce one read and redraw on the next frame. Edits, item names and quotes arriving before that read must leave the final shortages correct. Closing the page cancels the pending read.

The portable list and merchant replay checks a tailoring plan, purchases across pages, Buyback, duplicate offers, pack prices, limited stock, extra costs, unreadable values, combat and cleanup. The **Pending** total includes hidden rows, survives bag changes and disappears on manual clearing. The replay also checks that a missing offer detail suppresses the aggregate estimate and that an open list recovers when the character becomes readable. To run Blizzard's merchant page and tab updates, pass the locale and the Mainline file from a Forever checkout listed under [Backpack and bank](#backpack-and-bank).

```sh
lua tests/check-shopping-tracker.lua zhCN "../wow-ui-source/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua"
```

In Forever, open **View List** before adding a recipe. Verify that the new plan appears without reopening the list. Drag the window, toggle **Missing only** and close it with Escape. Visit a merchant selling one ingredient. Check the green quantity, native purchase controls, page changes, Buyback, a partial purchase and the final purchase. Confirm that an unrelated shop stays clear and no blocked actions or taint appear after a combat transition.

Set **Pending** to cover the last missing items. With **Missing only** checked in `/lpshop`, verify that the total and pickup reminder fit above the plans in both languages. Collect the items, then clear **Pending** in Auction Helper. The reminder should stay until you clear the last quantity.

The crafting replay checks native result and reagent tooltip sources, learned recipes, search filters, profession changes, Shift details, fixed and variable yields, required slots, quantity overrides and fractional prices. It also checks delayed names for competing recipes with older name-keyed quotes, synchronous loads, cancellation and failed callbacks. Bag and chat tooltips keep their normal rows with the crafting window open.

The crafting and valuation replays check fee rounding on single items, batches and separate surplus rows. They cover positive savings with negative sale profit, unknown prices, filtered totals and switching the fee on an open page without requesting new prices.

To run the same cases with Blizzard's slot rules, pass the locale and the path to `ProfessionsUtil.lua` from the [Forever 1.60.1.71427 checkout](https://github.com/Gethe/wow-ui-source/tree/28a0b3411eda620d36866662e04400b8d27cdd2f).

```sh
lua tests/check-crafting-costs.lua zhCN "../wow-ui-source/Interface/AddOns/Blizzard_FrameXMLUtil/ProfessionsUtil.lua"
lua tests/check-crafting-plan.lua zhCN "../wow-ui-source/Interface/AddOns"
lua tests/check-auction-workflow.lua zhCN "../wow-ui-source/Interface/AddOns/Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseUtil.lua"
```

The plan replay takes the AddOns directory so it can run the pinned recipe selection, transaction, slot and quantity controls. The workflow replay can load the two commodity aggregation functions from a trusted checkout and compare quantities and price limits across 100 generated markets. Repeat the commands with `enUS` for English. In Forever, verify placement beside the native profession window and Auctionator, drag and link entry, returning from Buy, actual seller quantities, matching suffixes, mailbox pickup, bag transfers and combat transitions with script errors enabled. Check for blocked actions and taint.

### Auction Helper in Forever

These checks reproduce the first-open and selection issues seen on 1.60.1.71542. They require no purchase, bid, posting or crafting.

1. After `/reload`, open the auction house, then open Tailoring without changing the Shopping List setting. Check that **Add to List** and **View List** appear on the first visit and leave **Track Recipe** and the bag slots accessible.
2. Hover over Bolt of Linen Cloth as both a result and a required reagent. The green Shift hint should follow the inventory rows. Hold Shift and check the gray unit price and multiplier for two pieces of Linen Cloth, the white subtotal and the coin icons. Check a single-unit material and a missing quote, then release Shift to restore the hint.
3. Add a test plan and return to **Shopping List**. With **Missing only** active and no cloth or bolts in your bags, switch between **Craft** and **Buy**. On returning to **Items**, the highlighted row, ID field and tier details should agree on 2589 for cloth or 2996 for bolts. For 12 crafts, expect 24 cloth or 12 bolts.
4. Compare tier quantities with the native listings. Choose a target just above the cheapest tier in the plan editor. Check that only the excess uses the next price. Check that a reload keeps the plan and historical quote but leaves the cost unknown until a fresh scan or complete detail search.
5. In **Bag Valuation**, verify the minimum value label and the surplus header with the sort arrow visible. Check the reserved quantity and confirm that the known total changes by the value of the reserved items. Restore any test targets afterward.
6. Use a test item with both a **Keep** target and a crafting requirement. Click **Remove** beside **Details** and clear the manual settings. Verify that the crafting requirement remains. Remove the test plan and check the item count, selection and reserved quantity again.
7. During the full scan cooldown, open **Shopping List**. Opening the page should send no queries. Click **Refresh list** and compare quantities and costs with **Buy** for a commodity with several price tiers and a non-commodity. Check a met target, pending purchases, your own auctions and shared ingredients. Repeat in **Crafting plans** and check both batch prices. Confirm that a refresh also works with the full scan button hidden.
8. In **Bag Valuation**, reserve a stack, hide unpriced rows and click **Refresh value**. Verify that only surplus is queried, including filtered items. Check two suffixes of the same item, a missing listing, quantity changes and the quote time. Confirm that refreshing prices leaves shopping tiers, the Gear Finder list and the full scan cooldown intact.
9. Stop a long refresh by clicking again, switching to **Buy**, closing the auction house or entering combat. Check for further requests and blocked actions with script errors enabled. Repeat with Auctionator enabled and verify that a new search takes precedence.
10. On page two of **Gear Finder**, switch to **Shopping List** and back, then search in **Buy** and return. With the same gear and scan, the page should return immediately. Switch tabs during scoring and check that the comparison finishes without restarting. Change equipment on another tab and confirm the updated gains on return.
11. In a profession tooltip, compare **Crafting savings** and **Sale profit** with and without Shift. Under **Auctions and valuation**, toggle **Use the neutral auction house fee (15%)**. Verify the rate and profit change while savings stay fixed. In **Bag Valuation**, sort by **Net proceeds** and check a filtered total against the sum of rows. Check header and coin spacing in both languages and restore the original fee setting.
12. At two UI scales, check that **Refresh list** and **Refresh value** sit directly below **Scan prices** and stay in place when it is hidden. Check **Total to buy** and the search hint beside the page controls. On **Bag Valuation**, check all three filters and the sort arrows. Verify that the status text stays clear of the gold balance with **Keep** open, during a long refresh and after an invalid shopping entry. Start a draft, hide its row by paging or filtering and return. Check the warning, draft and gold selection line on items and plans.
13. In Gear Finder, collapse a zero budget and a level range, then hover over **Filters (2)**. Try a reversed range, a minimum without a stat and **Higher levels** with a minimum gain. Check the hint, reset, page position and the same controls in `/lpgear`.
14. Run **Scan prices** in a busy market. Watch the counter and frame rate, then check a random-suffix item and a tracked price tier. After the scan finishes, use `/reload` and inspect `LitePlusDB.auctionPrices.lastScanAttempt.performance` before another scan. Check that `reads` equals `visited` plus `retryReads` and `finalReads`. The batch target should be 6 ms. Expect `listingCalls + reusedListings` to equal `reads` and `sampleReads` to equal `ceil(reads / 97)`. Compare [timings](../docs/modules.md#全量扫描性能), `skipped` and `missingVariants` at similar listing counts. If `extraGraceMs` is positive, distinguish rows recovered at the two-second check from later recoveries in `lateResolved`.

The Gear Finder replay also covers better items in bags, partially readable bags, balance changes and value picks. It checks that browsing higher-level offers skips scoring, stat searches load attributes on demand, leveling unlocks comparisons and a burst of item loads shares one list refresh. Tab switches cover an equipped bag reporting zero capacity, a failed load followed by a single retry, and 1,000 weapon offers with a shield still loading in a bag.

The auction replay switches between native tabs and Auction Helper during a scan, then checks seller exclusions, cached items with delayed links, mid-scan cache changes, partial variants and the handoff to the Buy tab. Shopping List checks include fractional unit prices, paging through price tiers and excluding your own auctions with Gear Finder off. The Gear Finder replay checks both the embedded view and the standalone `/lpgear` window, including returning to a paged list while a stat filter loads item attributes.

The load and auction replays verify that LitePlus leaves the old `vendorFinder` setting untouched. Enabling it in saved data cannot restore the tab, register a setting or trigger vendor price lookups during material scans. The auction replay checks the **Not accepted** warning for Blinding Powder (20 for 16 silver), same-name items with different IDs, explicit no-value bag slots and zero-price items with and without a known refusal.

Weapon cases include fixed and flexible one-handers, dual wielding with identical links, GUID-based comparisons, empty slots, two-handed swaps and Blizzard's bag partners. The simulated clock runs timers in deadline order to check late links, a single success event before metadata is ready, overlapping retries, duplicate notifications and cancellation on close.

To verify the two offline datasets in a Git checkout, run the following checks with Python 3.10 or later.

```sh
python -B QuestDBSource/update.py --verify-included
python -B GearWeightSource/build.py --check
```

## Shared WoW API mocks

Load [common.lua](support/common.lua) first for shared globals, enums and the secret-value marker. Include only the helpers your replay uses.

```lua
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
```

- [frames.lua](support/frames.lua) provides `CreateFrame`, widget methods and `mock.fire(event, ...)`. Inspect `mock.menu.rows` after a call to `MenuUtil.CreateContextMenu`. Extend `mock.methods` or call `mock.create(...)` inside the replay's `CreateFrame` wrapper for template-specific behavior.
- [timers.lua](support/timers.lua) provides `GetTime`, `C_Timer.NewTimer` and `C_Timer.NewTicker`. Use `clock.tick()` for one queued entry, `clock.advance(seconds)` for a time window or `clock.advance()` to drain a finite queue.
- [load.lua](support/load.lua) reads Lua paths from the TOC. After preparing the mocks, call `loadAddon(ns, "Locales", "LevelingZones", "QuestRows")` to load selected files in TOC order, or `loadAddon(ns)` for all Lua files.
- [settings.lua](support/settings.lua) records proxy settings by key, button actions by caption and the registered pages in order. Each page exposes its children and rows, including their predicates and search tags. Load it before calling `ns.RegisterSettings()` or firing LitePlus's `ADDON_LOADED` event.
- [settings-templates.lua](support/settings-templates.lua) reads the FrameXML declarations needed by the load and backpack replays. [forever-settings.lua](support/forever-settings.lua) loads the pinned client code for the full settings replay and lets the native `OnLoad` create controls and callback handles before `Init`.
- [settings-panel.lua](support/settings-panel.lua) models search and panel changes for the auction and backpack replays. With a pinned AddOns directory it runs Blizzard's Settings registration and panel opening and closing logic. The backpack replay also uses the client's `CanOpenPanels` and `ContainerFrame_AllowedToOpenBags` checks while Settings occupies the center panel. The auction workflow derives this directory from the optional AuctionHouseUtil.lua path.

Keep scenario data and checks such as whole-copper prices and bank retry limits in the replay that uses them. `GearWeightSource/check-tooltips.lua` stays self-contained so it also runs from source archives that omit `tests/`.

## Combat alerts

The replay checks that every visible LitePlus highlight uses the same looping 30-frame atlas at one cycle per second. It exercises both arrival and end orders for a public event and a managed aura. Each spell rank should have one border while either source is active. Blizzard can take over one rank independently.

The duplicate page replay keeps Arcane Missiles on a side bar and adds another copy and a spell macro on the main bar. Existing buttons must keep their own highlights. If the main page needs more controls than are ready in combat, the missing copy should appear when restrictions lift.

The Ice Lance cases check both trigger orders, target changes and a shared animation group through overlapping effects. With only button highlights enabled, the managed containers handle aura updates directly.

The pinned replay runs Blizzard's container update, dirty phases, slot assignment and aura button methods with simulated data. It exercises a full `UNIT_AURA` update, `UNIT_FLAGS`, `UNIT_FACTION`, Alt+Z and toggling alerts. A continuing center effect must keep its countdown without repeating its fade-in. The next trigger should fade in normally. The center-only cases also cover returning from preview and native overlays.

The fade replay checks the backdrop's effective opacity at 24, 40, 60 and 144 FPS with the visual countdown on and off. It must never brighten during removal. With all six mage timers publicly empty, 60 simulated frames should run 60 shared callbacks and make no alpha writes.

The replay checks the alpha gradients in both mask files and the pulse of every visible layer. Heating Up and Maelstrom Weapon must keep the dim and bright layers in sync across stack changes. For Missile Barrage, the aura and button glow start half a second apart in either order. The pulse must keep running through a retrigger during fade-out.

If the button stays lit after the native alert ends, the old glow must not bring back the center effect. A new glow or a different spell rank can still trigger it.

Fade checks cover a refreshed aura, expiry, early consumption, an untimed aura, secret alpha values, a retrigger during fade-out and cleanup with both countdowns off. In Forever, check that the center effect takes 0.2 seconds to appear and fades during the last 0.1 seconds of the five-second preview. Watch for a flash on a quick retrigger or after leaving combat. Button highlights should change immediately.

The replay covers all nine classes, native glow events before and during an aura, two causes for Ice Lance, stack thresholds, spell ranks, a spell macro, duplicate buttons, extra bar settings, combat paging, inaccessible values and cleanup. It also starts a preview before the pending post-combat refresh and checks that native effects arriving or ending during a preview preserve its original deadline. For Blizzard's actual action bar settings callback, candidate filtering, slot updates, stack handling, animation checks and visibility logic, pass the AddOns directory from either [71542](https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5) or [71567](https://github.com/Gethe/wow-ui-source/tree/3b81db7609867165b32032d9bc852a4ef6add27d). Engine widgets and combat restrictions remain simulated.

```sh
lua tests/check-spell-activation.lua zhCN "../wow-ui-source/Interface/AddOns"
lua tests/check-spell-activation.lua enUS "../wow-ui-source/Interface/AddOns"
```

For a short mage check in Forever, disable other spell alert addons for the test, enable `/console scriptErrors 1`, then `/reload`.

Check that preview and live highlights start directly with a moving border. On differently scaled bars the border should stay centered. When Blizzard highlights a spell rank, check for a single visible effect on that rank.

1. Place a learned spell such as Arcane Missiles on two bars. Run `/lpproc test` out of combat with each combination of **Visual countdown** and **Numeric countdown**. Over five seconds the bright area should shrink toward the center, leaving faint ends. The artwork should pulse gently in size while the digits stay still. Turn both off and confirm that the full effect stays bright. Toggle **Show spell alerts** during both a buttons-only preview and a full preview. Each should stop immediately. Start another preview and check that it runs for five seconds. Toggle the extra bar in Blizzard Settings during the preview. Only visible buttons should have borders.
2. Check that Missile Barrage keeps its countdown if the game highlights Arcane Missiles. Let the aura expire and then try consuming it early. Neither should flash the full arcs again. Heating Up should show stacks even with digits off and light Pyroblast only at three stacks. Check vertical dimming on the side arcs and horizontal dimming above the character. Check refresh, a spell macro, bar paging and returning from combat.
3. On a frost mage, spend one of two Fingers of Frost charges. Only the left arc should remain. Freeze the target, spend the last charge, then switch to an unfrozen target. Repeat with the freeze ending first. Ice Lance should have one moving border until both effects are gone. Check for a jump in animation, doubled brightness, clipped edges or a lingering glow. The replay checks the shared animation group and the visible sources. The client renders the actual pixels.
4. Toggle reputation tracking on the default layout and check the vertical position of the bottom bar's highlights. Hide the UI with Alt+Z, change action pages, restore the UI and preview again. Drag a spell onto a combat-only bar with the spellbook open. Close the book out of combat and check for stray highlights.
5. With a combat-only bar, switch pages while dragging a spell, then release it. Resize the window while in Quick Keybind mode and exit. Open and close the professions overview. In each case the highlight should follow the temporary bar and disappear with it.
6. Put Arcane Missiles on a side bar and on page two of the main bar. Trigger Missile Barrage on page one. Switch between pages while it lasts. The side bar should stay lit, and the main bar copy should light up only on page two. Check that both clear together.
7. With only center alerts enabled, use `/lpproc` to check visible spell IDs and native events. Duplicate placements of one spell ID should produce one line. Stop tracing and verify that messages stop. Watch for blocked clicks, taint or secret-value errors. The preview only checks drawing and button matching.

## Backpack and bank

Run the replay separately with [Forever 1.60.1.71542](https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5) and [Forever 1.60.2.71567](https://github.com/Gethe/wow-ui-source/tree/3b81db7609867165b32032d9bc852a4ef6add27d). The [1.60.1.71427 checkout](https://github.com/Gethe/wow-ui-source/tree/28a0b3411eda620d36866662e04400b8d27cdd2f) also works. Pass the path to the **Mainline** container implementation inside each complete checkout so the script can load the corresponding Camelot bank templates.

```sh
lua tests/check-backpack.lua "../wow-ui-source/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua"
```

For an optional comparison of backpack and personal bank grouping, section order and bank cooldown tint, pass the path to a trusted Baganator addon directory as the second argument. The comparison was tested with Baganator 875 and 876. The third argument selects the locale (default `enUS`). Use `"" zhCN` after the container path for Simplified Chinese without Baganator. Check the **+** and hover text before and after expanding each section and entering combat.

The backpack replay runs Forever's container events, frame generation and asynchronous item refresh in both combined and individual bag modes. It distinguishes the initial native render on open from later hidden updates. A bank-only batch should leave carried items alone. Checks include partial bag updates, shared item loads, quest markers, repeated opens, closing during a load and restoring native events after combat.

The bank replay runs Forever's bank opening function, page generation, event handlers, item and socket buttons, sort and purchase controls against simulated containers. It checks Blizzard's first free slot, the next visit in the unified window, independent movement, both backpack modes, purchased empty sockets, same-size bag swaps, shared search, transfers, locks, splitting and folded drops. The optional comparison checks every visible slot against Baganator's single-view character bank grouping.

The replay keeps the tab count at zero for two visits. Blizzard must reach the free tab request with its bag cache and pending item load intact. The hidden load is cancelled on the next frame. Merchant refreshes still cancel immediately. After opening bags with B or Shift-B and clicking **X**, the first Escape must reach the game menu when no other window is open.

In Forever, enable both unified windows on a character with no bank tab, reload and visit a banker. Check for a free first tab without an `ADDON_ACTION_FORBIDDEN` for `PurchaseBankTab()`. Close and reopen the bank to verify the unified layout. An already unlocked character only exercises subsequent visits.

With a 208-slot unified bank, opening and changing bags must generate no native page. Bag updates, searches and locks must skip all hidden native slots. Changing the setting during a visit leaves the current window active. The next visit must use the selected window when parenting is allowed. Other checks cover combat, restricted anchors, panel dismissal, cooldown and quest markers, and restoring Blizzard's search field to its original parent.

On 1.60.1 the replay restores three native pages with 88 slots on the first page. On 1.60.2 it runs Blizzard's grid data and button mixins with a simulated native page limited to the built-in container. Check native paging in game, including switching the unified bank off and back on. The separate inventory replay verifies that a purchased empty socket and a bag still loading remain distinguishable with and without the 1.60.1 bank query.

The replay runs the panel manager's doublewide calendar placement at a width of 1280. A forced replacement and a normal dismissal must close the bank only once and preserve manually opened bags, even with a delayed close event. Late price and affordability changes must update the purchase control without redrawing slots. A confirmation showing an outdated price must close.

With only the built-in bank space unlocked, all eight locks open the same native confirmation for the next slot. The replay checks that combat and unreadable prices disable purchases, a changed limit updates the lock count, and a newly purchased socket accepts a bag. A full bank hides the price even if the client still reports an offer.

Both grids hide occupied slots with incomplete container records, including after an asynchronous load. Only incomplete slots are retried. Later slots get their own retry attempts. Closing the window stops the timer and cancels pending item callbacks.

The inventory replay holds the previous bag snapshot when a zero-capacity bag socket is occupied or unreadable. A confirmed empty socket lets the transfer complete. In Forever, drag both unified windows, reload and check their separate positions. Disable each layout and check Blizzard's placement and title controls.

The bank replay fires a layout change just before the final retry and runs the timer before the frame update. The deferred slot must still get its eighth read. Late purchases and unreadable capacities must hide stale controls and recover in the same window. The replay then deposits and withdraws an item from a newly loaded slot.

Two observations still need client verification. In simulation, closing and reopening the bank within one frame can defer a setting change by one visit. With the native bank panel hidden, Blizzard's item context can omit the dimming cue for items ineligible for deposit.

Verify protected actions, combat transitions and taint in Forever itself. Git archives exclude `tests/`. The player package also excludes `GearWeightSource/` through the [release command](../AGENTS.md).
