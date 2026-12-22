# Rebuilding the LitePlus quest database

QuestieDB supplies the primary Forever quest records and eligibility rules. All The Things (ATT) fills clear gaps and supplies comparison evidence. This directory is part of the repository and its source archive. The player installation ZIP links to the matching archive in `NOTICES.txt`. The scripts run outside the game using Python 3.10+ and its standard library.

## Offline rebuild and verification

From the root of a Git checkout or extracted source archive, rebuild `Data/Quests.lua` from `records.jsonl`.

```sh
python -B QuestDBSource/build.py
```

The first line of `records.jsonl` holds the modification date, regional map IDs and QuestieDB's faction masks. Each following line is `[questID, fields, fieldOrigins]`, with descriptive field names.

For the full regression check, run the following command from a Git checkout. It also needs `docs/quest-db-state.json`, which Git archives exclude.

```sh
python -B QuestDBSource/update.py --verify-included
```

This command replays all candidates against the full adapter projections in `evidence.json.gz`, compares the records, origins and runtime Lua byte for byte, and verifies the update report. The evidence includes withheld quests and both sources' original condition fields.

At runtime, `mapID` becomes `map`, `minLv` becomes `min`, and `maxLv` becomes `max`. The renderer groups `pickupPoints` into a separate map index in the same Lua file. Other fields keep their source names, including `preAny` (complete at least one listed quest), `preAll` (complete all listed quests) and the keys inside `req`. Each generated quest occupies one line with compact assignments such as `race=A`. Local constants `A` and `H` stand for the exact Alliance and Horde race masks. Use source field names in manual corrections.

## Update from upstream

1. In [QuestieDB](https://github.com/Questie/QuestieDB) select a commit containing the Forever data, its corrections, support tables and static exporter. Download `https://codeload.github.com/Questie/QuestieDB/zip/<commit>`. Record the full SHA, archive reference and SHA-256 in `snapshot.json`.
2. Check out the desired commit of [ATT](https://github.com/ATTWoWAddon/AllTheThings). Record its full SHA, the applicable `interface`, and the tracked `UiMap.<build>.csv` path in the manifest. The importer uses the published `db/Camelot` category tree and the pinned map table. Update the revisions and upstream license sections in [NOTICES.txt](../NOTICES.txt) to match the inputs.
3. With the input directories outside the addon, run:

```sh
python -B QuestDBSource/update.py --questie-zip /path/to/questie.zip --att /path/to/AllTheThings
```

The ATT adapter reads both the older map-indexed coordinates and the newer packed numbers or flat lists. It uses a map only when all points agree. Pickup positions come from QuestieDB. The adapter expands `qg`, `qs` and `sourceQuest` to the list fields `qgs`, `qss` and `sourceQuests` in the evidence. Faction-specific values override shared values in either format.

The importer verifies both snapshots, reads QuestieDB's corrected quest table in memory with `loadForever(true)`, and reads both ATT faction variants. The refresh stops before replacing outputs if either quest catalog is empty, all faction-specific NPC starter data is missing, or either NPCs or objects yield no regional pickup points. The importer uses the pinned upstream Lua executable on Windows or Linux x64. On other systems pass `--lua /path/to/lua5.1`. Review `docs/quest-db-state.json` for counts, competing field values and the first reason each withheld ID was held. Update the license notices for the selected commits.

## Interpreting fields

- `map` groups a quest in its leveling region. Optional `startMap` and `endMap` give its estimated pickup and turn-in regions independently. A single NPC with all spawn areas in one region supplies either endpoint. For one-time quests with several NPCs or objects, set `startMap` when the starters are of one kind, all applicable sources can be located and the quest's points resolve to one map.
- `pickupPoints` contains sorted, distinct `[uiMapID, xPercent, yPercent]` entries for one-time quests. Combine all explicit NPCs in `startedBy[1]` (`Q.npcSpawn`) and world objects in `startedBy[2]` (`Q.objectSpawn`). Keep each valid location in its regional coordinate frame. When an NPC has several spawn maps in a multi-NPC quest, consistent ATT coordinates identifying that NPC and one matching map can disambiguate its points (`Q.npcSpawn+A`).
- For multiple NPCs or mixed NPC and object sources, intersect explicit NPC faction limits with quest eligibility. Combine alternative sources at the same position by union. A narrower race mask becomes an optional fourth entry on the source point. The renderer groups quests into `ns.QuestPickups[uiMapID]` rows of `{xPercent, yPercent, questID, ...}` with an optional `races[questID]` restriction local to that position. See `pickupPins` and `fieldSourceCounts.pickupPoints` in the report for coverage and provenance.
- `Q.npcFaction` marks a quest-wide race mask derived from multiple NPC starters. Apply it only when `requiredRaces` is zero or absent, all starters are NPCs, and every starter explicitly favors the same single faction (`A` or `H`).
- `Q.objectSpawn+A` resolves a single object shared by multiple quests across maps. When all its spawns can be located and ATT consistently identifies that same object on one of those maps for this quest, keep QuestieDB points on that map. Otherwise keep the valid points across maps. The evidence stores object IDs separately from NPC IDs, together with the objects' quest associations and spawn coordinates.
- `Q.base` identifies QuestieDB's static field; `Q.fix` identifies a Forever trace or authored correction that changed or explicitly confirmed it. A valid QuestieDB region is preferred even when ATT groups a quest elsewhere.
- `Q.trace` is direct Forever quest level or base XP evidence. `Q.baseXP` is a leveling estimate from the XP support table and requires a matching quest level. Missing XP stays unknown. A verified manual zero is preserved.
- `A` identifies a field supplied by ATT, including a quest's enclosing regional map or missing minimum level. Explicit QuestieDB values take precedence, including unrestricted or empty conditions represented by zero, empty tables or omitted fields under the upstream schema. Record conflicting ATT conditions and additional relationships as evidence while applying QuestieDB's rules. Use consistent ATT evidence to fill genuinely missing, unambiguous fields.
- `Q.dungeon` identifies a quest classified in a QuestieDB dungeon area. Group membership is distinct from a requirement to finish all siblings before starting the current quest.
- `manualReview` in the manifest holds a quest with a reason. Reassess holds based on ATT disagreements under the primary-source rule. A `reviewedRows` correction needs a complete `row`, client `build` and `evidence`. The same validation applies to manual rows. Keep references to valid prerequisite quests even if those quests fall outside the regional dataset.
- `pendingByFirstReason` counts withheld IDs by the first blocking condition. Describe scope exclusions, missing data, unsupported QuestieDB conditions and manual holds separately when reporting results. Published quests can have source disagreements recorded in the report. Format extensions require coordinated importer and runtime support.
- `primaryFieldDifferences` records competing source values, including omitted QuestieDB gates. `attVariantDifferences` retains ATT branch disagreements per field, while consistent fields can still supply map or level evidence. `reviewNotes` records decisions about former manual holds.

QuestieDB's pinned `src/meta/questMeta.lua` normalizes empty optional tables and `{0, 0}` skill/reputation pairs to no condition. For an existing quest, omitted optional eligibility fields also impose no condition. In the inspected Questie consumer, `requiredSourceItems` supplies special objectives and `inGroupWith` supplies grouping information. Neither adds a pickup gate. Negative `preQuestGroup` entries require the exact quest's completion and are written as positive IDs in `preAll`. Positive `requiredSpell` becomes `req.spell`, and a negative value becomes `req.notSpell` with a positive spell ID. Both retain the original field's provenance. Zero or absence means no spell condition. Profession `requiredSpecialization` uses specialization rules, including profession IDs that require no chosen specialization, and remains withheld while the runtime schema lacks them. [QuestieDB field metadata](https://github.com/Questie/QuestieDB/blob/fd2269f554a8a27947ac252c1de539eca3b07946/src/meta/questMeta.lua) · [Questie consumer inspected for this conversion](https://github.com/Questie/Questie/blob/7c7c3afea4e8b6f174b2b49254927664aef52c03/Database/QuestieDB.lua)

`req.spell` requires a known spell, while `req.notSpell` requires an explicit readable false from the client's spell check. Both may appear for different spell IDs and must hold together. The builder rejects contradictory requirements for the same spell and accepts spell IDs independently of quest IDs. The shared eligibility check updates through the existing `SPELLS_CHANGED` handlers for recommendations and map pins.

The full distribution uses GPLv3. The notices include the MIT terms for original LitePlus code and the upstream statements. [License](../LICENSE) · [Notices](../NOTICES.txt)
