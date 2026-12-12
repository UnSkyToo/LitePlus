"""Merge upstream projections into the editable release source. Python standard library."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import hashlib
import io
import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from build import HERE, ROOT, index_pickups, render, validate


class Review(Exception):
    """One quest needs evidence that the v1 schema can represent."""


def slot(row, index):
    if isinstance(row, dict):
        return row.get(str(index))
    if isinstance(row, list) and index <= len(row):
        return row[index - 1]
    return None


def seq(table):
    if isinstance(table, dict):
        return [table[k] for k in sorted(table, key=int)]
    return table or []


def ids(table):
    return sorted(set(seq(table)))


def snapshot(path):
    return json.loads(path.read_bytes())


def write_json(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def condition(row, index):
    """Questie optional gates default to unrestricted; questMeta normalizes empty/zero pairs."""
    value = slot(row, index)
    if isinstance(value, dict):
        value = seq(value)
    if not value or (index in (18, 19, 20) and value == [0, 0]):
        return None
    return value


def att_variant(row, qdb, regions, build):
    side = {"aqd": qdb["alliance"], "hqd": qdb["horde"]}[row["side"]]
    race, classes = side, qdb["classes"]["ALL_CLASSES"]
    if row.get("parentClass"):
        classes &= 2 ** (row["parentClass"] - 1)
    for limit in seq(row["limits"]):
        if limit.get("r"):
            race &= {1: qdb["horde"], 2: qdb["alliance"]}[limit["r"]]
        if limit.get("races"):
            race &= sum(qdb["raceBits"][str(v)] for v in ids(limit["races"]))
        if limit.get("c"):
            classes &= sum(2 ** (v - 1) for v in ids(limit["c"]))
    if not race or not classes:
        return None
    gates = {}
    for field in ("complexConditions", "u_sqs", "offeredDuring", "inheritedConditions"):
        if row.get(field):
            gates[field] = row[field]
    if row.get("category") == "Zones":
        for map_id in reversed(seq(row.get("maps"))):
            if map_id in regions:
                gates["mapID"] = map_id
                break
    level = row.get("lvl")
    if isinstance(level, dict):
        level, maximum = slot(level, 1), slot(level, 2)
        if maximum and maximum > 0:
            gates["maxLv"] = maximum
    if level and level > 0:
        gates["minLv"] = level
    if row.get("npcStartMap"):
        npc = slot(row["qgs"], 1)
        if len(qdb["starterSpawns"].get(str(npc), {})) > 1:
            gates["npcStart"] = [npc, row["npcStartMap"]]
    for field in ("sourceQuests", "altQuests", "lc", "minReputation", "maxReputation", "objectStart"):
        if row.get(field):
            gates[field] = seq(row[field])
    for field in ("sqreq", "requireSkill", "profession", "learnedAt", "isBreadcrumb"):
        if row.get(field):
            gates[field] = row[field]
    if row.get("qss") and not row.get("qgs") and not any(slot(p, 1) in ("n", "o") for p in seq(row.get("providers"))):
        gates["itemStart"] = True
    removed = row.get("rwp")
    if (row.get("u") or (removed and removed <= build) or row.get("e") or row.get("offeredDuring")
            or row["category"] in ("Holidays", "Promotions")):
        gates["conditionalContent"] = True
    flags = row.get("instance", 0)
    if row.get("isDaily"):
        flags |= 3
    if any(row.get(k) for k in ("repeatable", "isWeekly", "isMonthly", "isYearly")):
        flags |= 1
    if flags:
        gates["flags"] = flags
    return race, classes, gates


def att_evidence(rows, qdb, regions, build):
    variants = [v for row in seq(rows) if (v := att_variant(row, qdb, regions, build))]
    if not variants:
        return {}, {"eligibility": "no representable race/class combination"} if rows else {}
    # Different allowed class sets for different races cannot be multiplied together.
    classes_by_bit = defaultdict(int)
    facts, differences = {}, {}
    for races, classes, gates in variants:
        for bit in qdb["raceBits"].values():
            if races & bit:
                classes_by_bit[bit] |= classes
    for key in sorted({key for _, _, gates in variants for key in gates}):
        values = [gates.get(key) for _, _, gates in variants]
        if all(value == values[0] for value in values):
            facts[key] = values[0]
        else:
            differences[key] = [{"race": race, "class": classes, "value": gates.get(key)}
                                for race, classes, gates in variants]
    if len(set(classes_by_bit.values())) == 1:
        race = sum(classes_by_bit)
        classes = next(iter(classes_by_bit.values()))
        facts["race"] = race if race != qdb["alliance"] | qdb["horde"] else 0
        facts["class"] = classes if classes != qdb["classes"]["ALL_CLASSES"] else 0
    else:
        differences["raceClass"] = [{"race": race, "class": classes} for race, classes, _ in variants]
    # Content exclusions apply independently of disagreements about eligibility.
    if any(gates.get("conditionalContent") for _, _, gates in variants):
        facts["conditionalContent"] = True
    return facts, differences


def endpoint_npc(links):
    if not links or any(group for kind, group in links.items() if kind != "1"):
        return None
    npcs = ids(slot(links, 1))
    if len(npcs) == 1 and type(npcs[0]) is int and npcs[0] > 0:
        return npcs[0]
    return None


def endpoint_region(links, qdb, regions):
    npc = endpoint_npc(links)
    if npc is None:
        return None
    areas = seq(qdb.get("npcAreas", {}).get(str(npc)))
    maps = {qdb["maps"].get(str(area)) for area in areas}
    if len(maps) == 1:
        region = maps.pop()
        if region in regions:
            return region
    return None


def regional_points(area, positions, qdb, regions):
    map_id = qdb["maps"].get(area)
    # A parent-map fallback can identify a region without locating a point in its frame.
    if (map_id not in regions or area in qdb["dungeons"]
            or str(qdb["mapAreas"].get(str(map_id))) != area or not isinstance(positions, (dict, list))):
        return
    for position in seq(positions):
        x, y = slot(position, 1), slot(position, 2)
        if all(type(v) in (int, float) and 0 <= v <= 100 for v in (x, y)):
            yield map_id, x, y


def pickup_points(starter, qdb, regions, att, race):
    npcs = ids(slot(starter, 1))
    objects = ids(slot(starter, 2))
    eligible = race or (qdb["alliance"] | qdb["horde"])
    factions = {"A": qdb["alliance"], "H": qdb["horde"]}
    points, sources = {}, set()
    # Mixed and partially located sources supply pins but do not establish a unique startMap.
    complete = sum(bool(group) for group in (starter or {}).values()) == 1

    def add_spawns(spawns, source, mask, preferred_map=None):
        nonlocal complete
        if not spawns:
            complete = False
            return
        locations = set()
        all_areas_located = True
        for area, positions in spawns.items():
            located = list(regional_points(area, positions, qdb, regions))
            if not located:
                all_areas_located = False
            locations.update(located)
        if not all_areas_located:
            complete = False
        # ATT can identify which of a shared starter's QuestieDB maps serves this quest.
        maps = {point[0] for point in locations}
        if all_areas_located and len(maps) > 1 and preferred_map in maps:
            locations = {point for point in locations if point[0] == preferred_map}
            sources.add("A")
        if locations:
            sources.add(source)
        for point in locations:
            # Different starters at the same position are alternatives for this quest.
            points[point] = points.get(point, 0) | mask

    npc_start = att.get("npcStart")
    for npc in npcs:
        mask = eligible
        if len(npcs) > 1 or objects:
            friendly = qdb["starterFactions"].get(str(npc))
            mask &= factions.get(friendly, eligible)
        if mask:
            preferred = npc_start[1] if len(npcs) > 1 and npc_start and npc_start[0] == npc else None
            add_spawns(qdb["starterSpawns"].get(str(npc)), "Q.npcSpawn", mask, preferred)
    object_start = att.get("objectStart")
    for object_id in objects:
        obj = qdb["starterObjects"].get(str(object_id), {})
        preferred = None
        if complete and object_start and objects == [object_start[0]] and len(ids(obj.get("questStarts"))) > 1:
            preferred = object_start[1]
        add_spawns(obj.get("spawns"), "Q.objectSpawn", eligible, preferred)

    maps = {point[0] for point in points}
    source = "+".join(sorted(sources - {"A"}))
    if "A" in sources:
        source += "+A"
    start_map = maps.pop() if complete and len(maps) == 1 else None
    result = []
    for point, mask in sorted(points.items()):
        entry = list(point)
        if mask != eligible:
            entry.append(mask)
        result.append(entry)
    return result, source, start_map


def merge_quest(k, att, qdb, regions, pins, a, differences):
    q = qdb["quests"].get(k, {})
    fixed = qdb["modified"].get(k, {})
    trace = qdb["traceXP"].get(k, {})
    variants = seq(att["quests"].get(k))
    if k in pins["manualReview"]:
        raise Review(pins["manualReview"][k])
    if not variants and k in att["hidden"]:
        raise Review("ATT hidden-only record")
    if re.search(r"<(?:TEST|TXT|UNUSED|NYI|PH)>|\b(?:DNT|REUSE\s?ME|test quest)\b", slot(q, 1) or "", re.I):
        raise Review("test or placeholder")
    if a.get("conditionalContent"):
        raise Review("seasonal, retired or limited availability")
    if not variants and not trace and not fixed:
        raise Review("legacy-only record without Forever support")

    row, origins = {}, {}
    def put(key, value, origin):
        if value is not None:
            row[key], origins[key] = value, origin

    def origin(index):
        return "Q.fix" if str(index) in fixed else "Q.base"

    def primary(key, index, qvalue, auxiliary=None):
        if qvalue is not None:
            if auxiliary is not None and auxiliary != qvalue:
                differences[key] = {"QuestieDB": qvalue, "ATT": auxiliary}
            put(key, qvalue, origin(index))
        elif auxiliary is not None:
            put(key, auxiliary, "A")

    def gate(key, index, auxiliary=None):
        # An existing Q record's omitted optional gate means no restriction.
        value = condition(q, index)
        if q and auxiliary is not None and value != (auxiliary or None):
            differences[key] = {"QuestieDB": slot(q, index), "ATT": auxiliary}
        return value if q else auxiliary

    level = slot(trace, 1)
    if level and level > 0:
        put("lv", level, "Q.trace")
    else:
        primary("lv", 5, slot(q, 5))
    primary("minLv", 4, slot(q, 4) or None, a.get("minLv"))
    if min(row.get("minLv", 0), row.get("lv", 0)) <= 0:
        raise Review("unknown or scaling level")

    area = slot(q, 17)
    map_id = qdb["maps"].get(str(area)) if area and area > 0 else None
    primary("mapID", 17, map_id if map_id in regions else None, a.get("mapID"))
    if "mapID" not in row:
        raise Review("no regional map")
    put("startMap", endpoint_region(slot(q, 2), qdb, regions), "Q.npcSpawn")
    put("endMap", endpoint_region(slot(q, 3), qdb, regions), "Q.npcSpawn")

    for key, index in (("race", 6), ("class", 7), ("maxLv", 32)):
        value = gate(key, index, a.get(key))
        if value:
            put(key, value, origin(index) if q else "A")
    if row.get("maxLv", row["minLv"]) < row["minLv"]:
        raise Review("invalid level range")

    # requiredSourceItems and inGroupWith describe quest objectives/grouping, not pickup gates.
    if condition(q, 31):
        raise Review("profession specialization gate")
    if condition(q, 35):
        raise Review("alternative profession rank gate")
    starter = slot(q, 2)
    # Apply a shared pickup restriction to recommendations only when every starter agrees.
    npcs = ids(slot(starter, 1))
    if "race" not in row and len(npcs) > 1 and not any(group for kind, group in starter.items() if kind != "1"):
        sides = {qdb["starterFactions"].get(str(npc)) for npc in npcs}
        if sides == {"A"} or sides == {"H"}:
            put("race", qdb["alliance"] if sides == {"A"} else qdb["horde"], "Q.npcFaction")
    item_start = bool(slot(starter, 3) and not (slot(starter, 1) or slot(starter, 2)))
    if a.get("itemStart") and not item_start:
        differences["itemStart"] = {"QuestieDB": starter, "ATT": True}
    if item_start or (not q and a.get("itemStart")):
        raise Review("item-only start")
    req, notes = {}, []
    for key, index, att_key in [
        ("active", 25, None), ("started", 34, None), ("untilDone", 33, None), ("blockActive", 36, None),
        ("skill", 18, None), ("minRep", 19, "minReputation"), ("maxRep", 20, "maxReputation"), ("spell", 30, None),
    ]:
        value = condition(q, index)
        aux = a.get(att_key)
        if key == "skill":
            skill = a.get("requireSkill") or a.get("profession")
            if skill:
                # A profession category alone supplies no minimum skill rank.
                rank = a.get("learnedAt")
                aux = [skill, value[1] if value and value[0] == skill and rank is None else rank]
        value = gate(key, index, aux)
        if value:
            if key == "skill" and value[1] is None:
                raise Review("unknown skill rank")
            if key == "spell" and value < 0:
                key, value = "notSpell", -value
            req[key] = value
            notes.append(key + "=" + (origin(index) if q else "A"))

    all_pre, any_pre, excl = (ids(slot(q, i)) for i in (12, 13, 16))
    if 0 in all_pre or any(i <= 0 for i in any_pre + excl):
        raise Review("signed quest relationship")
    # A negative preQuestGroup ID requires that exact quest's completion.
    all_pre = sorted({abs(i) for i in all_pre})
    if all_pre and any_pre:
        raise Review("complex quest group")
    pre = all_pre or any_pre
    if pre:
        key = "preAll" if all_pre and len(pre) > 1 else "preAny"
        put(key, pre, origin(12 if all_pre else 13))
    count = a.get("sqreq")
    if (("sourceQuests" in a and set(a["sourceQuests"]) != set(pre))
            or (count and count != (len(pre) if all_pre else 1))):
        differences["prerequisites"] = {
            "QuestieDB": {"preQuestGroup": slot(q, 12), "preQuestSingle": slot(q, 13)},
            "ATT": {key: a[key] for key in ("sourceQuests", "sqreq") if key in a},
        }
    if "altQuests" in a and set(a["altQuests"]) != set(excl):
        differences["exclusiveTo"] = {"QuestieDB": slot(q, 16), "ATT": a["altQuests"]}
    # Q defines these as one-way suppression when the target is active or completed.
    excluding = set(excl)
    excl_origins = {origin(16)} if excl else set()
    for index in (22, 27):
        target = slot(q, index)
        if target:
            if target < 0:
                raise Review("signed chain target")
            excluding.add(target)
            excl_origins.add(origin(index))
    if a.get("isBreadcrumb") and not slot(q, 27):
        differences["breadcrumbForQuestId"] = {"QuestieDB": slot(q, 27), "ATT": a["isBreadcrumb"]}
    if excluding:
        put("excl", sorted(excluding), "+".join(sorted(excl_origins)))
    lock = a.get("lc")
    if lock:
        simple_lock = len(lock) == 3 and lock[:2] == [1, "questID"] and type(lock[2]) is int and lock[2] > 0
        if not simple_lock or (lock[2] not in excluding and req.get("untilDone") != lock[2]):
            differences["lockCriteria"] = {"QuestieDB": {"excl": sorted(excluding),
                                                        "untilDone": slot(q, 33)}, "ATT": lock}
        if not q and simple_lock:
            req["untilDone"] = lock[2]
            notes.append("untilDone=A")
    extra = {key: a[key] for key in ("complexConditions", "u_sqs", "offeredDuring", "inheritedConditions") if key in a}
    if extra:
        differences["ATTConditions"] = extra
    if req:
        put("req", req, ",".join(notes))

    flags = a.get("flags", 0)
    flag_origins = {"A"} if flags else set()
    if str(area) in qdb["dungeons"] and not flags & 8:
        flags |= 4
        flag_origins.add("Q.dungeon")
    for index, mask, bits in [(23, 64, 8), (23, 4096, 3), (23, 32768 | 65536, 1), (24, 1, 1)]:
        if (slot(q, index) or 0) & mask:
            flags |= bits
            flag_origins.add(origin(index))
    if flags:
        put("flags", flags, "+".join(sorted(flag_origins)))
    if not flags & 1:
        points, source, start_map = pickup_points(starter, qdb, regions, a, row.get("race"))
        if points:
            put("pickupPoints", points, source)
            put("startMap", start_map, source)

    base = qdb["baseXP"].get(k)
    if slot(trace, 2) and slot(trace, 2) > 0 and slot(trace, 1) == row["lv"]:
        put("xp", slot(trace, 2), "Q.trace")
    elif slot(base, 2) and slot(base, 2) > 0 and slot(base, 1) == row["lv"]:
        put("xp", slot(base, 2), "Q.baseXP")
    return row, origins, differences


def check_digest(path, expected):
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f"Snapshot checksum mismatch: {path}")


def prepare(assets, temp, pins):
    from zipfile import ZipFile
    import sys

    expected_att = pins["att"]["commit"]
    git = ["git", "-C", str(assets.att)]
    actual_att = subprocess.check_output(git + ["rev-parse", "HEAD"], text=True).strip()
    if actual_att != expected_att:
        raise ValueError(f"ATT commit mismatch: {actual_att}")
    subprocess.run(git + ["diff", "--exit-code", "HEAD", "--", "db/Camelot"], check=True)
    map_blob = subprocess.check_output(git + ["show", "HEAD:" + pins["att"]["uiMapTable"]])
    regions = {int(r["ID"]) for r in csv.DictReader(io.StringIO(map_blob.decode("utf-8-sig"))) if r["Type"] == "3"}
    if not regions:
        raise ValueError("No region maps in the pinned ATT client table")

    check_digest(assets.questie_zip, pins["questie"]["archiveSHA256"])
    with ZipFile(assets.questie_zip) as archive:
        if archive.comment.decode() != pins["questie"]["commit"]:
            raise ValueError("QuestieDB commit mismatch")
        qroot = temp / "questie"
        for entry in archive.infolist():
            relative = Path(*Path(entry.filename).parts[1:])
            if entry.is_dir() or not relative.parts:
                continue
            if not relative.as_posix().startswith(("generator/", "src/", "data/Forever/", "support/",
                                                   "tools/lua-binary/", "tools/export/")):
                continue
            dest = qroot / relative
            if not dest.resolve().is_relative_to(qroot.resolve()):
                raise ValueError("Invalid archive member")
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(archive.read(entry))
    if assets.lua:
        lua = assets.lua
    elif sys.platform == "win32":
        lua = qroot / "tools/lua-binary/lua.exe"
    else:
        lua = qroot / "tools/lua-binary/linux-x64/lua"
        lua.chmod(0o755)
    projections = []
    for mode, cwd in [("att", assets.att), ("questie", qroot)]:
        output = temp / (mode + ".json")
        subprocess.run([lua, HERE / "extract.lua", mode, output], cwd=cwd, check=True)
        projections.append(snapshot(output))
    return projections[0], projections[1], regions


def record_header(qdb, regions, pins):
    return {
        "modified": pins["modified"],
        "regionMapIDs": sorted(regions),
        "factionMasks": {"alliance": qdb["alliance"], "horde": qdb["horde"]},
    }


def collect(att, qdb, header, pins, candidates):
    regions = set(header["regionMapIDs"])
    included, pending, conflicts, variant_conflicts = {}, defaultdict(list), {}, {}
    counts, origin_counts = Counter(), defaultdict(Counter)
    lines = [write_json(header)]
    for k in sorted(candidates, key=int):
        facts, disagreements = att_evidence(att["quests"].get(k), qdb, regions, pins["interface"])
        if disagreements:
            variant_conflicts[k] = disagreements
        differences = {}
        correction = pins["reviewedRows"].get(k)
        if correction:
            if not correction["evidence"] or not correction["build"] or k in pins["manualReview"]:
                raise ValueError(f"Review manual correction for {k}")
            row = correction["row"]
            origins = dict.fromkeys(row, "reviewedRows/" + k)
        else:
            try:
                row, origins, differences = merge_quest(k, att, qdb, regions, pins, facts, differences)
            except Review as exc:
                pending[str(exc)].append(int(k))
                if differences:
                    conflicts[k] = differences
                continue
            if differences:
                conflicts[k] = differences
        included[int(k)] = row
        counts.update(row.keys())
        for field, origin in origins.items():
            origin_counts[field][origin] += 1
        lines.append(write_json([int(k), row, origins]))
    if not included:
        raise ValueError("No eligible quests; keeping the previous database")
    validate(included, regions)
    pickup_maps = index_pickups(included)
    without_points = Counter()
    for qid, row in included.items():
        if "pickupPoints" in row:
            continue
        starter = slot(qdb["quests"].get(str(qid)), 2)
        if row.get("flags", 0) & 1:
            reason = "repeatable"
        elif slot(starter, 2):
            reason = "no verified regional object coordinates"
        elif not slot(starter, 1):
            reason = "no NPC or object starter"
        else:
            reason = "no verified regional coordinates"
        without_points[reason] += 1
    state = {
        "snapshot": pins,
        "sourceCounts": {"QuestieDB": len(qdb["quests"]), "ATT": len(att["quests"])},
        "candidateIDs": len(candidates), "releasedIDs": len(included),
        "mapCount": len({r["mapID"] for r in included.values()}),
        "pickupPins": {"quests": counts["pickupPoints"], "maps": len(pickup_maps),
                       "locations": sum(map(len, pickup_maps.values())), "withoutPoints": dict(without_points)},
        "bothEndpointMaps": sum("startMap" in r and "endMap" in r for r in included.values()),
        "crossMapTurnIns": sum(r["startMap"] != r["endMap"] for r in included.values()
                              if "startMap" in r and "endMap" in r),
        "fieldCounts": dict(counts), "fieldSourceCounts": dict(origin_counts),
        "pendingByFirstReason": dict(sorted(pending.items())), "primaryFieldDifferences": conflicts,
        "attVariantDifferences": variant_conflicts,
        "fieldProvenance": "QuestDBSource/records.jsonl",
    }
    assert len(included) + sum(map(len, pending.values())) == len(candidates)
    return included, ("\n".join(lines) + "\n").encode(), state


def evidence_bundle(included, att, qdb, regions):
    """Keep complete adapter projections so exclusions and disagreements can also be replayed."""
    bundle = {"questie": qdb, "att": att, "regions": sorted(regions), "ids": sorted(included),
              "candidates": sorted(map(int, qdb["quests"].keys() | att["quests"].keys()))}
    stream = io.BytesIO()
    with gzip.GzipFile(filename="", fileobj=stream, mode="wb", mtime=0) as archive:
        archive.write(write_json(bundle).encode())
    return stream.getvalue()


def build_release(att, qdb, regions, pins):
    for source, projection in (("QuestieDB", qdb), ("ATT", att)):
        if not projection["quests"]:
            raise ValueError(f"No quests in {source} input; keeping the previous database")
    if not any(side in ("A", "H") for side in qdb.get("starterFactions", {}).values()):
        raise ValueError("No faction-specific NPC starter data; keeping the previous database")
    candidates = set(qdb["quests"]) | set(att["quests"])
    header = record_header(qdb, regions, pins)
    included, records, state = collect(att, qdb, header, pins, candidates)
    sources = state["fieldSourceCounts"].get("pickupPoints", {})
    for source in ("Q.npcSpawn", "Q.objectSpawn"):
        if not any(source in origin.split("+") for origin in sources):
            raise ValueError(f"No regional pickup coordinates from {source}; keeping the previous database")
    return {
        HERE / "records.jsonl": records,
        HERE / "evidence.json.gz": evidence_bundle(included, att, qdb, regions),
        ROOT / "Data/Quests.lua": render(included, header),
        ROOT / "docs/quest-db-state.json": (json.dumps(state, ensure_ascii=False, indent=2) + "\n").encode(),
    }


def replay(pins):
    with gzip.open(HERE / "evidence.json.gz", "rt", encoding="utf-8") as source:
        bundle = json.load(source)
    candidates = {str(qid) for qid in bundle["candidates"]}
    header = record_header(bundle["questie"], bundle["regions"], pins)
    included, records, state = collect(bundle["att"], bundle["questie"], header, pins, candidates)
    if sorted(included) != bundle["ids"] or records != (HERE / "records.jsonl").read_bytes():
        raise ValueError("Published records or origins differ from the two-source replay")
    if render(included, header) != (ROOT / "Data/Quests.lua").read_bytes():
        raise ValueError("Runtime Lua differs from the two-source replay")
    if state != snapshot(ROOT / "docs/quest-db-state.json"):
        raise ValueError("Update report differs from the two-source replay")
    print(f"Verified {len(included)} quests and the report for {len(candidates)} candidates from two-source evidence.")


def publish_local(artifacts):
    """Stage everything on the same volume; restore old outputs on a failed replace."""
    with tempfile.TemporaryDirectory(dir=ROOT) as directory:
        scratch = Path(directory)
        changed = []
        for i, (path, data) in enumerate(artifacts.items()):
            if path.exists() and path.read_bytes() == data:
                continue
            path.parent.mkdir(parents=True, exist_ok=True)
            stage, backup = scratch / f"{i}.new", scratch / f"{i}.old"
            stage.write_bytes(data)
            if path.exists():
                shutil.copyfile(path, backup)
            changed.append((path, stage, backup))
        installed = []
        try:
            for path, stage, backup in changed:
                stage.replace(path)
                installed.append((path, backup))
        except OSError:
            for path, backup in reversed(installed):
                if backup.exists():
                    backup.replace(path)
                else:
                    path.unlink()
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("att", "questie-zip"):
        parser.add_argument("--" + option, type=lambda p: Path(p).resolve())
    parser.add_argument("--verify-included", action="store_true", help="Replay the shipped evidence offline")
    parser.add_argument("--lua", type=lambda p: Path(p).resolve(), help="Lua 5.1 executable")
    args = parser.parse_args()
    pins = snapshot(HERE / "snapshot.json")
    if args.verify_included:
        replay(pins)
        return
    if not (args.att and args.questie_zip):
        parser.error("Supply --questie-zip and --att for a full refresh")
    with tempfile.TemporaryDirectory() as scratch:
        att, qdb, regions = prepare(args, Path(scratch), pins)
        artifacts = build_release(att, qdb, regions, pins)
        publish_local(artifacts)
    report = snapshot(ROOT / "docs/quest-db-state.json")
    print(f"{report['releasedIDs']} of {report['candidateIDs']} quests, {report['mapCount']} regions.")


if __name__ == "__main__":
    main()
