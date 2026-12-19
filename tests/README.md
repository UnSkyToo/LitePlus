# LitePlus regression checks

Run each script from the repository root in a separate Lua 5.1 process. The scripts simulate the game client. They do not read or write your WoW saved variables.

```sh
lua tests/check-leveling-zones.lua
lua tests/check-leveling-zones.lua enUS
lua tests/check-inventory-gold.lua
lua tests/check-auction-prices.lua
lua tests/check-crafting-costs.lua
lua tests/check-crafting-costs.lua enUS
lua tests/check-gear-finder.lua
lua tests/check-vendor-finder.lua
lua GearWeightSource/check-tooltips.lua
```

The leveling replay uses synthetic quests for eligibility, mixed faction masks, weights, chain cutoffs and score limits. It checks low-level steps after local hand-ins, alternating quest levels and shared follow-ups reached through separate branches. It then loads the bundled quests and runs the actual window with a simulated character, including Darkshore's #3524 hand-in, the current-zone badge, next-level preview, delayed names and rewards, and a collapsed log. Run both languages after changing window text.

The same replay loads a quest level while the pointer stays over a map pin. It checks that pins and zone previews use native tooltip lines while measurements are restricted. Once measurements are readable again, aligned rows return and the scrollable list can reopen with one click or on the next refresh.

Other checks cover inventory snapshots and gold, auction scans and price ordering, Gear Finder recommendations and native search, and gear comparisons and tooltip layout. The auction replay checks seller filtering separately from tooltip prices. Gear Finder uses synthetic weights to exercise hand placement, bag pairings, localized variants and late item loads. The tooltip check uses the bundled weights and sets.

The crafting replay checks native result and reagent tooltip sources, learned recipes, search filters, profession changes, Shift details, fixed and variable yields, required slots, quantity overrides and fractional prices. It also checks delayed names for competing recipes with older name-keyed quotes, synchronous loads, cancellation and failed callbacks. Bag and chat tooltips keep their normal rows with the crafting window open.

To run the same cases with Blizzard's slot rules, pass the locale and the path to `ProfessionsUtil.lua` from the [Forever 1.60.1.71427 checkout](https://github.com/Gethe/wow-ui-source/tree/28a0b3411eda620d36866662e04400b8d27cdd2f).

```sh
lua tests/check-crafting-costs.lua zhCN "../wow-ui-source/Interface/AddOns/Blizzard_FrameXMLUtil/ProfessionsUtil.lua"
```

The Gear Finder replay also covers better items in bags, partially readable bags, balance changes and value picks. It checks that browsing higher-level offers skips scoring, stat searches load attributes on demand, leveling unlocks comparisons and a burst of item loads shares one list refresh.

The auction replay switches between native tabs and Auction Helper during a scan, then checks seller exclusions, cached items with delayed links, mid-scan cache changes, partial variants and the handoff to the Buy tab. The Vendor Deals replay covers fractional unit prices, expanded price tiers across pages, totals, filters and late prices that update only the status text. The Gear Finder replay checks both the embedded view and the standalone `/lpgear` window, including returning to a paged list while a stat filter loads item attributes.

The auction replay verifies that the TOC omits Vendor Deals and an old enabled setting cannot resume offer collection. It checks the **Not accepted** warning for Blinding Powder (20 for 16 silver), same-name items with different IDs, explicit no-value bag slots and zero-price items with and without a known refusal. Vendor-specific tests load the suspended modules explicitly to retain regression coverage without enabling them in game.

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
```

- [frames.lua](support/frames.lua) provides `CreateFrame`, widget methods and `mock.fire(event, ...)`. Extend `mock.methods` or call `mock.create(...)` inside the replay's `CreateFrame` wrapper for template-specific behavior.
- [timers.lua](support/timers.lua) provides `GetTime`, `C_Timer.NewTimer` and `C_Timer.NewTicker`. Use `clock.tick()` for one queued entry, `clock.advance(seconds)` for a time window or `clock.advance()` to drain a finite queue.

Keep scenario data and checks such as whole-copper prices and bank retry limits in the replay that uses them. `GearWeightSource/check-tooltips.lua` stays self-contained so it also runs from source archives that omit `tests/`.

## Backpack and bank

This replay executes parts of Blizzard's UI code. Use a local checkout of [Forever 1.60.1.71427](https://github.com/Gethe/wow-ui-source/tree/28a0b3411eda620d36866662e04400b8d27cdd2f). Pass the path to the **Mainline** container implementation inside the complete checkout so the script can also read its supporting templates.

```sh
lua tests/check-backpack.lua "../wow-ui-source/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua"
```

For an optional comparison of backpack and personal bank grouping, section order and bank cooldown tint, pass the path to a trusted Baganator addon directory as the second argument. The comparison was tested with Baganator 875.

The backpack replay runs Forever's container events, frame generation and asynchronous item refresh in both combined and individual bag modes. It distinguishes the initial native render on open from later hidden updates. A bank-only batch should leave carried items alone. Checks include partial bag updates, shared item loads, quest markers, repeated opens, closing during a load and restoring native events after combat.

The bank replay runs Forever's bank opening function, page generation, event handlers, item and socket buttons, sort and purchase controls against simulated containers. It checks Blizzard's first free slot, the next visit in the unified window, independent movement, both backpack modes, purchased empty sockets, same-size bag swaps, shared search, transfers, locks, splitting and folded drops. The optional comparison checks every visible slot against Baganator's single-view character bank grouping.

With a 208-slot unified bank, opening and changing bags must generate no native page. Bag updates, searches and locks must skip all 88 native slots. Changing the setting during a visit leaves the current window active. The next visit must use the selected window when parenting is allowed. Other checks cover combat, restricted anchors, panel dismissal, cooldown and quest markers, and restoring Blizzard's search field and three pages.

The replay runs the panel manager's doublewide calendar placement at a width of 1280. A forced replacement and a normal dismissal must close the bank only once and preserve manually opened bags, even with a delayed close event. Late price and affordability changes must update the purchase control without redrawing slots. A confirmation showing an outdated price must close.

With only the built-in bank space unlocked, all eight locks open the same native confirmation for the next slot. The replay checks that combat and unreadable prices disable purchases, a changed limit updates the lock count, and a newly purchased socket accepts a bag. A full bank hides the price even if the client still reports an offer.

Both grids hide occupied slots with incomplete container records, including after an asynchronous load. Only incomplete slots are retried. Later slots get their own retry attempts. Closing the window stops the timer and cancels pending item callbacks.

The bank replay fires a layout change just before the final retry and runs the timer before the frame update. The deferred slot must still get its eighth read. Late purchases and unreadable capacities must hide stale controls and recover in the same window. The replay then deposits and withdraws an item from a newly loaded slot.

Two observations still need client verification. In simulation, closing and reopening the bank within one frame can defer a setting change by one visit. With the native bank panel hidden, Blizzard's item context can omit the dimming cue for items ineligible for deposit.

Verify protected actions, combat transitions and taint in Forever itself. Git archives exclude `tests/`. The player package also excludes `GearWeightSource/` through the [release command](../AGENTS.md).
