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
    if row.get("complexConditions") or row.get("u_sqs") or row.get("offeredDuring"):
        raise Review("complex inherited ATT conditions")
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
    for field in ("sourceQuests", "altQuests", "lc", "minReputation", "maxReputation"):
        if row.get(field):
            gates[field] = seq(row[field])
    for field in ("sqreq", "requireSkill", "profession", "learnedAt", "isBreadcrumb"):
        if row.get(field):
            gates[field] = row[field]
    if row.get("qss") and not row.get("qgs") and not any(slot(p, 1) in ("n", "o") for p in seq(row.get("providers"))):
        gates["itemStart"] = True
    removed = row.get("rwp")
    if row.get("u") or (removed and removed <= build) or row.get("e") or row["category"] in ("Holidays", "Promotions"):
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
        if rows:
            raise Review("unresolved ATT race or class combination")
        return {}
    # Different allowed class sets for different races cannot be multiplied together.
    classes_by_bit = defaultdict(int)
    facts = {}
    side_conditions = defaultdict(dict)
    for races, classes, gates in variants:
        side_facts = side_conditions["alliance" if races & qdb["alliance"] else "horde"]
        for bit in qdb["raceBits"].values():
            if races & bit:
                classes_by_bit[bit] |= classes
        for k, v in gates.items():
            if k in facts and facts[k] != v:
                raise Review("ATT variants disagree: " + k)
            facts[k] = v
            side_facts[k] = v
    if len(side_conditions) == 2 and side_conditions["alliance"] != side_conditions["horde"]:
        raise Review("faction-dependent map or gate")
    if len(set(classes_by_bit.values())) != 1:
        raise Review("race-dependent class gate")
    race = sum(classes_by_bit)
    classes = next(iter(classes_by_bit.values()))
    if race != qdb["alliance"] | qdb["horde"]:
        facts["race"] = race
    if classes != qdb["classes"]["ALL_CLASSES"]:
        facts["class"] = classes
    return facts


def quest_groups(att, quests):
    """Identify sibling prerequisites of a later quest, as recorded by both sources."""
    downstream = defaultdict(list)
    for child, row in quests.items():
        group = set(ids(slot(row, 12)))
        if group and any(group <= set(ids(v.get("sourceQuests"))) for v in seq(att["quests"].get(child))):
            for parent in group:
                downstream[parent].append((int(child), group))
    result = {}
    for k, row in quests.items():
        if slot(row, 15):
            siblings = set(ids(slot(row, 15))) | {int(k)}
            matches = [child for child, group in downstream[int(k)] if siblings <= group]
            if matches:
                result[k] = str(min(matches))
    return result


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


def pickup_points(npc, qdb, regions):
    points = set()
    for area, positions in qdb["starterSpawns"].get(str(npc), {}).items():
        map_id = qdb["maps"].get(area)
        # A parent-map fallback can identify a region without locating a point in its frame.
        if (map_id not in regions or area in qdb["dungeons"]
                or str(qdb["mapAreas"].get(str(map_id))) != area or not isinstance(positions, (dict, list))):
            continue
        for position in seq(positions):
            x, y = slot(position, 1), slot(position, 2)
            if all(type(v) in (int, float) and 0 <= v <= 100 for v in (x, y)):
                points.add((map_id, x, y))
    return [list(point) for point in sorted(points)] or None


def merge_quest(k, att, qdb, regions, pins, groups):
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
    a = att_evidence(att["quests"].get(k), qdb, regions, pins["interface"])
    if a.get("conditionalContent"):
        raise Review("seasonal, retired or limited availability")
    if not variants and not trace and not fixed:
        raise Review("legacy-only record without Forever support")

    row, origins, differences = {}, {}, {}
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
        value, aux = slot(q, index) or None, a.get(key)
        if value and aux and value != aux and str(index) not in fixed:
            # A broad faction or class grouping can contain Q's specific allowed subset.
            if key == "maxLv" or value & aux != value:
                raise Review("conflicting eligibility: " + key)
        primary(key, index, value, aux)
    if row.get("maxLv", row["minLv"]) < row["minLv"]:
        raise Review("invalid level range")

    needed = set(ids(slot(q, 21)))
    if needed and not (variants and all(v.get("qgs") and needed <= {int(i) for i in v["objectiveItems"]}
                                       for v in variants)):
        raise Review("unresolved source-item condition")
    if slot(q, 31) or slot(q, 35):
        raise Review("specialization or alternative profession gate")
    starter = slot(q, 2)
    if a.get("itemStart") or (slot(starter, 3) and not (slot(starter, 1) or slot(starter, 2))):
        raise Review("item-only start")
    req, notes = {}, []
    for key, index, att_key in [
        ("active", 25, None), ("started", 34, None), ("untilDone", 33, None), ("blockActive", 36, None),
        ("skill", 18, None), ("minRep", 19, "minReputation"), ("maxRep", 20, "maxReputation"), ("spell", 30, None),
    ]:
        value = slot(q, index)
        if isinstance(value, dict):
            value = seq(value)
        aux = a.get(att_key)
        if key == "skill":
            skill = a.get("requireSkill") or a.get("profession")
            if skill:
                # Enclosing profession alone provides no minimum rank evidence.
                rank = a.get("learnedAt")
                aux = [skill, value[1] if value and value[0] == skill and rank is None else (rank or 1)]
        if value and aux and value != aux and str(index) not in fixed:
            raise Review("conflicting eligibility: " + key)
        if value or aux:
            if key == "spell" and value < 0:
                raise Review("negative spell gate")
            req[key] = value or aux
            notes.append(key + "=" + (origin(index) if value else "A"))

    all_pre, any_pre, excl = (ids(slot(q, i)) for i in (12, 13, 16))
    if any(i <= 0 for i in all_pre + any_pre + excl):
        raise Review("signed quest relationship")
    if (all_pre and any_pre) or (slot(q, 15) and k not in groups):
        raise Review("complex quest group")
    pre = all_pre or any_pre
    if pre:
        key = "preAll" if all_pre and len(pre) > 1 else "preAny"
        put(key, pre, origin(12 if all_pre else 13))
    count = a.get("sqreq")
    if count and count != (len(pre) if all_pre else 1):
        raise Review("incompatible prerequisite quorum")
    for other in set(a.get("sourceQuests", [])) - set(pre):
        if slot(qdb["quests"].get(str(other)), 27) != int(k) and other not in ids(slot(q, 28)):
            raise Review("untyped ATT prerequisite")
    if set(a.get("altQuests", [])) - set(excl):
        raise Review("untyped ATT alternative")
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
        raise Review("breadcrumb target unverified")
    if excluding:
        put("excl", sorted(excluding), "+".join(sorted(excl_origins)))
    lock = a.get("lc")
    if lock:
        if len(lock) != 3 or lock[:2] != [1, "questID"] or type(lock[2]) is not int or lock[2] <= 0:
            raise Review("unsupported ATT lock criteria")
        if lock[2] not in excluding and req.get("untilDone") != lock[2]:
            if "untilDone" in req:
                raise Review("multiple completion locks")
            req["untilDone"] = lock[2]
            notes.append("untilDone=A")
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
    npc = endpoint_npc(starter)
    if npc is not None and not flags & 1:
        put("pickupPoints", pickup_points(npc, qdb, regions), "Q.npcSpawn")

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
    groups = quest_groups(att, qdb["quests"])
    included, pending, conflicts = {}, defaultdict(list), {}
    counts, origin_counts = Counter(), defaultdict(Counter)
    lines = [write_json(header)]
    for k in sorted(candidates, key=int):
        correction = pins["reviewedRows"].get(k)
        if correction:
            if not correction["evidence"] or not correction["build"] or k in pins["manualReview"]:
                raise ValueError(f"Review manual correction for {k}")
            row = correction["row"]
            origins = dict.fromkeys(row, "reviewedRows/" + k)
        else:
            try:
                row, origins, differences = merge_quest(k, att, qdb, regions, pins, groups)
            except Review as exc:
                pending[str(exc)].append(int(k))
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
        if row.get("flags", 0) & 1:
            reason = "repeatable"
        elif endpoint_npc(slot(qdb["quests"].get(str(qid)), 2)) is None:
            reason = "no single NPC starter"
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
        "fieldProvenance": "QuestDBSource/records.jsonl",
    }
    assert len(included) + sum(map(len, pending.values())) == len(candidates)
    return included, ("\n".join(lines) + "\n").encode(), state, groups


def evidence_bundle(included, att, qdb, regions, groups):
    """Keep the two-source numeric evidence and prerequisite targets used for released IDs."""
    keys = {str(i) for i in included}
    def subset(table):
        return {k: table[k] for k in keys & table.keys()}

    a = {"quests": subset(att["quests"]), "hidden": subset(att["hidden"])}
    q = {k: qdb[k] for k in ("raceBits", "classes", "alliance", "horde")}
    q.update({k: subset(qdb[k]) for k in ("modified", "baseXP", "traceXP")})
    q["quests"] = {}
    q["npcAreas"] = {}
    q["starterSpawns"] = {}
    for k, raw in subset(qdb["quests"]).items():
        row = {col: value for col, value in raw.items() if col not in ("1", "2", "3")}
        for col in ("2", "3"):
            links = raw.get(col)
            if not links:
                continue
            npc = endpoint_npc(links)
            if npc is None:
                # Item-start eligibility still needs the kinds of sources present.
                row[col] = {kind: [True] for kind, group in links.items() if group}
            else:
                row[col] = {"1": [npc]}
                areas = qdb.get("npcAreas", {}).get(str(npc))
                if areas:
                    q["npcAreas"][str(npc)] = areas
                if col == "2" and not included[int(k)].get("flags", 0) & 1:
                    spawns = qdb["starterSpawns"].get(str(npc))
                    if spawns:
                        q["starterSpawns"][str(npc)] = spawns
        q["quests"][k] = row
    for child in {groups[k] for k in keys if k in groups} - keys:
        q["quests"][child] = {"12": qdb["quests"][child]["12"]}
        a["quests"][child] = {i: {"sourceQuests": r.get("sourceQuests", {})}
                              for i, r in att["quests"][child].items()}
    for variants in a["quests"].values():
        for variant in seq(variants):
            for parent in ids(variant.get("sourceQuests")):
                key = str(parent)
                breadcrumb = slot(qdb["quests"].get(key), 27)
                if key not in keys and breadcrumb:
                    q["quests"].setdefault(key, {})["27"] = breadcrumb

    areas = {str(slot(row, 17)) for row in q["quests"].values()}
    areas.update(str(area) for group in q["npcAreas"].values() for area in seq(group))
    areas.update(area for spawns in q["starterSpawns"].values() for area in spawns)
    q["maps"] = {k: qdb["maps"][k] for k in areas & qdb["maps"].keys()}
    q["mapAreas"] = {str(m): qdb["mapAreas"][str(m)] for m in set(q["maps"].values()) if str(m) in qdb["mapAreas"]}
    q["dungeons"] = {k: True for k in areas & qdb["dungeons"].keys()}
    bundle = {"questie": q, "att": a, "regions": sorted(regions), "ids": sorted(included)}
    stream = io.BytesIO()
    with gzip.GzipFile(filename="", fileobj=stream, mode="wb", mtime=0) as archive:
        archive.write(write_json(bundle).encode())
    return stream.getvalue()


def build_release(att, qdb, regions, pins):
    for source, projection in (("QuestieDB", qdb), ("ATT", att)):
        if not projection["quests"]:
            raise ValueError(f"No quests in {source} input; keeping the previous database")
    candidates = set(qdb["quests"]) | set(att["quests"])
    header = record_header(qdb, regions, pins)
    included, records, state, groups = collect(att, qdb, header, pins, candidates)
    if not state["pickupPins"]["locations"]:
        raise ValueError("No regional NPC pickup coordinates; keeping the previous database")
    return {
        HERE / "records.jsonl": records,
        HERE / "evidence.json.gz": evidence_bundle(included, att, qdb, regions, groups),
        ROOT / "Data/Quests.lua": render(included, header),
        ROOT / "docs/quest-db-state.json": (json.dumps(state, ensure_ascii=False, indent=2) + "\n").encode(),
    }


def replay(pins):
    with gzip.open(HERE / "evidence.json.gz", "rt", encoding="utf-8") as source:
        bundle = json.load(source)
    candidates = {str(qid) for qid in bundle["ids"]}
    header = record_header(bundle["questie"], bundle["regions"], pins)
    included, records, _, _ = collect(bundle["att"], bundle["questie"], header, pins, candidates)
    if len(included) != len(candidates) or records != (HERE / "records.jsonl").read_bytes():
        raise ValueError("Published records or origins differ from the two-source replay")
    if render(included, header) != (ROOT / "Data/Quests.lua").read_bytes():
        raise ValueError("Runtime Lua differs from the two-source replay")
    print(f"Verified two-source evidence, field origins and Lua output for {len(included)} quests.")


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
