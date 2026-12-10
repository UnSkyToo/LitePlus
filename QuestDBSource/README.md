# Rebuilding the LitePlus quest database

QuestieDB supplies the primary Forever quest records. All The Things (ATT) provides independent zone and eligibility evidence. This directory is part of the repository and its source archive. The player installation ZIP links to the matching archive in `NOTICES.txt`. The scripts run outside the game using Python 3.10+ and its standard library.

## Offline verification

From the root of the source checkout or extracted source archive:

```sh
python -B QuestDBSource/build.py
python -B QuestDBSource/update.py --verify-included
```

The first command renders `Data/Quests.lua` from the editable `records.jsonl`. Its first line holds the modification date, regional map IDs and QuestieDB's faction masks. Each following line is `[questID, fields, fieldOrigins]`, with descriptive field names. The second command replays the rules against `evidence.json.gz` and compares the records, origins and runtime Lua byte for byte.

At runtime, `mapID` becomes `map`, `minLv` becomes `min`, and `maxLv` becomes `max`. The renderer groups `pickupPoints` into a separate map index in the same Lua file. Other fields keep their source names, including `preAny` (complete at least one listed quest), `preAll` (complete all listed quests) and the keys inside `req`. Each generated quest occupies one line with compact assignments such as `race=A`. Local constants `A` and `H` stand for the exact Alliance and Horde race masks. Use source field names in manual corrections.

## Update from upstream

1. In [QuestieDB](https://github.com/Questie/QuestieDB) select a commit containing the Forever data, its corrections, support tables and static exporter. Download `https://codeload.github.com/Questie/QuestieDB/zip/<commit>`. Record the full SHA, archive reference and SHA-256 in `snapshot.json`.
2. Check out the desired commit of [ATT](https://github.com/ATTWoWAddon/AllTheThings). Record its full SHA, the applicable `interface`, and the tracked `UiMap.<build>.csv` path in the manifest. The importer uses the published `db/Camelot` category tree and the pinned map table. Update the revisions and upstream license sections in [NOTICES.txt](../NOTICES.txt) to match the inputs.
3. With the input directories outside the addon, run:

```sh
python -B QuestDBSource/update.py --questie-zip /path/to/questie.zip --att /path/to/AllTheThings
```

The importer verifies both snapshots, reads QuestieDB's corrected quest table in memory with `loadForever(true)`, and reads both ATT faction variants. An empty quest catalog from either source stops the refresh before any output is replaced. The importer uses the pinned upstream Lua executable on Windows or Linux x64. On other systems pass `--lua /path/to/lua5.1`. Review `docs/quest-db-state.json` for counts, competing field values and the first reason each withheld ID was held. Update the license notices for the selected commits.

## Interpreting fields

- `map` groups a quest in its leveling region. Optional `startMap` and `endMap` give its estimated pickup and turn-in regions independently. These fields require a single NPC whose located spawn areas all map to one region.
- `pickupPoints` contains sorted, distinct `[uiMapID, xPercent, yPercent]` triples from the sole NPC starter of a one-time quest. Keep valid spawns in the canonical region coordinate frame, including points on separate maps. `Q.npcSpawn` identifies the corrected QuestieDB NPC data used for these fields and the endpoint regions. The renderer emits `ns.QuestPickups[uiMapID]` rows of `{xPercent, yPercent, questID, ...}`, combining identical positions across quests. The update report's `pickupPins` section counts distinct locations, covered quests and coverage gaps.
- `Q.base` identifies QuestieDB's static field; `Q.fix` identifies a Forever trace or authored correction that changed or explicitly confirmed it. A valid QuestieDB region is preferred even when ATT groups a quest elsewhere.
- `Q.trace` is direct Forever quest level or base XP evidence. `Q.baseXP` is a leveling estimate from the XP support table and requires a matching quest level. Missing XP stays unknown. A verified manual zero is preserved.
- `A` identifies a field or restriction supplied by ATT, including a quest's enclosing regional map. Profession, reputation, faction-specific variants and optional chain links are checked before publishing. Unresolved access conditions stay in the review list.
- `Q.dungeon` identifies a quest classified in a QuestieDB dungeon area. Group membership is distinct from a requirement to finish all siblings before starting the current quest.
- `manualReview` in the manifest holds a quest with a reason. A `reviewedRows` correction needs a complete `row`, client `build` and `evidence`. The same validation applies to manual rows. Keep references to valid prerequisite quests even if those quests fall outside the regional dataset.

The full distribution uses GPLv3. The notices include the MIT terms for original LitePlus code and the upstream statements. [License](../LICENSE) · [Notices](../NOTICES.txt)
