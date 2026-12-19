# LitePlus regression checks

Run each script from the repository root in a separate Lua 5.1 process. The scripts simulate the game client. They do not read or write your WoW saved variables.

```sh
lua tests/check-leveling-zones.lua
lua tests/check-leveling-zones.lua enUS
lua tests/check-inventory-gold.lua
lua tests/check-auction-prices.lua
lua tests/check-gear-finder.lua
lua tests/check-vendor-finder.lua
lua GearWeightSource/check-tooltips.lua
```

The leveling replay uses synthetic quests for eligibility, mixed faction masks, weights, chain cutoffs and score limits. It checks low-level steps after local hand-ins, alternating quest levels and shared follow-ups reached through separate branches. It then loads the bundled quests and runs the actual window with a simulated character, including Darkshore's #3524 hand-in, the current-zone badge, next-level preview, delayed names and rewards, and a collapsed log. Run both languages after changing window text.

The same replay loads a quest level while the pointer stays over a map pin. It checks that pins and zone previews use native tooltip lines while measurements are restricted. Once measurements are readable again, aligned rows return and the scrollable list can reopen with one click or on the next refresh.

Other checks cover inventory snapshots and gold, auction scans and price ordering, Gear Finder recommendations and native search, and gear comparisons and tooltip layout. The auction replay checks seller filtering separately from tooltip prices. Gear Finder uses synthetic weights to exercise hand placement, bag pairings, localized variants and late item loads. The tooltip check uses the bundled weights and sets.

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

The bank replay runs the Forever bank's native page generation, item button methods, sort and purchase controls, and banker open/close methods against simulated containers. It checks the first free slot, purchased empty sockets, same-size bag swaps, two and three pages, search, lock updates, stack splitting, folded drops, delayed loads, combat changes and restoration. The optional comparison checks every visible slot against Baganator's single-view character bank grouping.

The replay also runs Blizzard's item callback system and the bank panel's event registration and refresh methods. With a 208-slot unified bank, bag updates, searches and lock changes should skip the 88 hidden native slots. It checks native event restoration on fallback and disable, restricted event access, and closing the bank during a pending load. Other checks cover cooldown and quest markers, late bag capacity and hidden items with incomplete slot data.

An occupied backpack slot must remain hidden when the item is cached but its container record is missing, including after an asynchronous load. The replay checks that only incomplete slots are retried, that later slots get their own retry attempts, and that closing the window stops the timer. Delayed bank purchases must refresh the socket locks and native page even when the unified view is disabled during fallback.

Verify protected actions, combat transitions and taint in Forever itself. Git archives exclude `tests/`. The player package also excludes `GearWeightSource/` through the [release command](../AGENTS.md).
