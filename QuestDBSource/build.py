"""Render and validate the editable, offline source of LitePlus's quest table."""
import json
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
# Source keys stay descriptive; insertion order is the field order in the generated Lua.
LUA_KEYS = {
    "mapID": "map", "startMap": "startMap", "endMap": "endMap",
    "lv": "lv", "minLv": "min", "maxLv": "max", "xp": "xp",
    "race": "race", "class": "class", "preAll": "preAll", "preAny": "preAny",
    "excl": "excl", "req": "req", "flags": "flags",
}
REQ = ("active", "started", "untilDone", "blockActive", "skill", "minRep", "maxRep", "spell", "notSpell")


def check_row(qid, row):
    def require(condition, reason):
        if not condition:
            raise ValueError(f"Quest {qid}: {reason}")

    require(type(qid) is int and qid > 0, "invalid ID")
    require(set(row) <= LUA_KEYS.keys() | {"pickupPoints"}, "unknown field")
    for key in ("mapID", "lv", "minLv"):
        require(key in row, f"missing {key}")
    for key in ("mapID", "startMap", "endMap", "lv", "minLv", "maxLv", "xp", "race", "class", "flags"):
        if key in row:
            require(type(row[key]) is int and row[key] >= (0 if key == "xp" else 1), key)
    require(row.get("maxLv", row["minLv"]) >= row["minLv"], "invalid level range")
    require(row.get("flags", 0) <= 15 and row.get("flags", 0) & 3 != 2, "invalid flags")
    if "pickupPoints" in row:
        points = row["pickupPoints"]
        require(isinstance(points, list) and points and not row.get("flags", 0) & 1, "invalid pickupPoints")
        for point in points:
            require(isinstance(point, list) and len(point) in (3, 4) and type(point[0]) is int
                    and all(type(v) in (int, float) and 0 <= v <= 100 for v in point[1:3]), "invalid pickup point")
            if len(point) == 4:
                mask = point[3]
                require(type(mask) is int and mask > 0 and mask & row.get("race", mask) == mask, "pickup race mask")
            require("startMap" not in row or point[0] == row["startMap"], "pickup point outside startMap")
        positions = [tuple(point[:3]) for point in points]
        require(positions == sorted(set(positions)), "unsorted or duplicate pickup points")
    for key in ("preAll", "preAny", "excl"):
        if key in row:
            ids = row[key]
            require(isinstance(ids, list) and ids and all(type(n) is int and n > 0 for n in ids)
                    and sorted(set(ids)) == ids and qid not in ids, key)
    require(not ("preAll" in row and "preAny" in row), "ambiguous prerequisite groups")
    if "req" in row:
        req = row["req"]
        require(isinstance(req, dict) and req and set(req) <= set(REQ), "req")
        require(not ("spell" in req and req["spell"] == req.get("notSpell")), "contradictory spell requirements")
        for key, v in req.items():
            if key in ("skill", "minRep", "maxRep"):
                require(isinstance(v, list) and len(v) == 2 and all(type(n) is int for n in v)
                        and v[0] > 0 and (key != "skill" or v[1] >= 0), key)
            else:
                require(type(v) is int and v > 0 and (key in ("spell", "notSpell") or v != qid), key)


def validate(rows, regions):
    for qid, row in rows.items():
        check_row(qid, row)
        for key in ("mapID", "startMap", "endMap"):
            if key in row and row[key] not in regions:
                raise ValueError(f"Quest {qid}: unknown regional map in {key}")
        if any(point[0] not in regions for point in row.get("pickupPoints", [])):
            raise ValueError(f"Quest {qid}: unknown pickup map")
    done, path = set(), set()

    def visit(qid):
        if qid in path:
            raise ValueError(f"Prerequisite cycle at {qid}")
        if qid in done or qid not in rows:
            return
        path.add(qid)
        row = rows[qid]
        links = row.get("preAll", []) + row.get("preAny", [])
        for key in ("active", "started"):
            if key in row.get("req", {}):
                links.append(row["req"][key])
        for other in links:
            visit(other)
        path.remove(qid)
        done.add(qid)

    for qid in rows:
        visit(qid)


def literal(value):
    if isinstance(value, list):
        return "{" + ", ".join(map(str, value)) + "}"
    if isinstance(value, dict):
        return "{" + ", ".join(f"{key}={literal(value[key])}" for key in REQ if key in value) + "}"
    return str(value)


def index_pickups(rows):
    by_map = defaultdict(dict)
    for qid in sorted(rows):
        for point in rows[qid].get("pickupPoints", []):
            map_id, x, y = point[:3]
            by_map[map_id].setdefault((x, y), {})[qid] = point[3] if len(point) == 4 else None
    return by_map


def render(rows, header):
    lines = [
        "-- LitePlus Forever quest database. SPDX-License-Identifier: GPL-3.0-only",
        f"-- Modified {header['modified']}: normalized QuestieDB Forever quest data with ATT regional and eligibility evidence.",
        "-- Attribution and corresponding source: see NOTICES.txt.",
        "local _, ns = ...", "",
    ]
    race_aliases = {}
    if "factionMasks" in header:
        masks = header["factionMasks"]
        alliance, horde = masks["alliance"], masks["horde"]
        if any(type(n) is not int or n <= 0 for n in (alliance, horde)) or alliance & horde:
            raise ValueError("Expected positive, disjoint faction race masks")
        race_aliases = {alliance: "A", horde: "H"}
        lines.extend([f"local A, H = {alliance}, {horde} -- Alliance, Horde", ""])
    lines.append("ns.QuestDB = {")
    for qid in sorted(rows):
        row = rows[qid]
        fields = []
        for source, key in LUA_KEYS.items():
            if source in row:
                value = row[source]
                token = race_aliases.get(value, str(value)) if source == "race" else literal(value)
                fields.append(f"{key}={token}")
        lines.append(f"    [{qid}]={{{', '.join(fields)}}},")
    lines.extend(["}", "", "-- Per regional UiMapID: {xPercent, yPercent, questID, ...}. Optional races[questID] limits this point.",
                  "ns.QuestPickups = {"])
    for map_id, points in sorted(index_pickups(rows).items()):
        lines.append(f"    [{map_id}]={{")
        for (x, y), quests in sorted(points.items()):
            fields = [str(x), str(y), *map(str, quests)]
            masks = [f"[{qid}]={race_aliases.get(mask, mask)}" for qid, mask in quests.items() if mask is not None]
            if masks:
                fields.append("races={" + ", ".join(masks) + "}")
            lines.append("        {" + ", ".join(fields) + "},")
        lines.append("    },")
    return ("\n".join(lines + ["}", ""])).encode("utf-8")


def rebuild():
    with (HERE / "records.jsonl").open(encoding="utf-8") as f:
        header = json.loads(next(f))
        rows = {}
        for line in f:
            qid, row, origins = json.loads(line)
            if qid in rows or set(origins) != set(row):
                raise ValueError(f"Duplicate ID or missing provenance: {qid}")
            rows[qid] = row
    validate(rows, set(header["regionMapIDs"]))
    target = ROOT / "Data" / "Quests.lua"
    target.parent.mkdir(exist_ok=True)
    data = render(rows, header)
    if not target.is_file() or target.read_bytes() != data:
        with TemporaryDirectory(dir=target.parent) as scratch:
            stage = Path(scratch) / target.name
            stage.write_bytes(data)
            stage.replace(target)
    print(f"Rendered {len(rows)} quests.")


if __name__ == "__main__":
    rebuild()
