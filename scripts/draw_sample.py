"""
JENGGALA: DRAW THE SAMPLE VILLAGES

HOW TO CHANGE THE SAMPLE: edit these files in data/sampling, then run quarto render (it runs this script first).
    settings.csv      agency share (0.70), landslide limit (0.80), villages, interviews, most per village
    exclude.csv       areas you leave out by hand. Leave "village" empty for a whole subdistrict:
                          Takalar,Kepulauan Tanakeke,,Hard to reach by boat
    include.csv       areas you keep although the landslide rule would leave them out (same columns)
To see the effect first:            python scripts/draw_sample.py --check
To make the Excel workbook as well: python scripts/make_workbook.py

FILES IT WRITES
    exclude_risk.csv      every village the landslide rule catches, and whether include.csv kept it. Do not edit it.
    selected_villages.csv the sample, without names
    data/jenggala.sqlite  the tables every page queries

HOW THE DRAW WORKS, in each district
    1. Villages in exclude.csv or caught by the landslide rule are removed. So are villages with no population figure.
    2. The rest form two groups: villages with usable names on the agency list, and all others.
    3. Agency group: villages are drawn with a chance in proportion to their usable names (counted up to the most
       per village). They supply the agency share of the interviews, all with people on the list.
    4. Other villages are drawn with a chance in proportion to their young farmers. The team lists everyone
       eligible there and draws from that list. They supply the remaining interviews.
    5. Women and men are kept equal over the district. If the list has too few women, the other villages take more.
    If the list cannot supply its share, the missing interviews move to the other villages and the script says so.

FAIR USE
    - Decide what to leave out before fieldwork starts, for access or safety only.
    - The random numbers are stored and reused. Do not replace them to get a different result.
    No packages are needed, only Python 3.8 or later.
"""

import argparse
import csv
import difflib
import hashlib
import re
import sqlite3
import sys
from bisect import bisect_right
from itertools import accumulate
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIR, DB = ROOT / "data" / "sampling", ROOT / "data" / "jenggala.sqlite"
HEAD = ["district", "subdistrict", "village", "reason"]
RISK_NAME = "Villages with high landslide risk"
TABLES = {
    "sample": "village_id TEXT PRIMARY KEY, no INTEGER, source TEXT, interviews INTEGER, women INTEGER, men INTEGER, selection_chance REAL, "
              "size REAL, group_draws INTEGER, group_size REAL, backup_village_id TEXT",
    "left_out": "line INTEGER, district_id TEXT, subdistrict TEXT, village TEXT, reason TEXT, village_id TEXT PRIMARY KEY",
    "agency_village": "village_id TEXT PRIMARY KEY, women INTEGER, men INTEGER, not_recorded INTEGER"}


def norm(s):
    return re.sub(r"[^a-z0-9]", "", str(s).lower())


def stop(msg):
    sys.exit("\nNothing was changed. " + msg)


def chance(*key):
    """A fixed number between 0 and 1 for each key, so that adding people or villages never reshuffles the others."""
    return int(hashlib.sha256("|".join(map(str, key)).encode()).hexdigest()[:13], 16) / 16 ** 13


def read_csv(name):
    path = DIR / name
    if not path.exists():
        return [], []
    text = path.read_text(encoding="utf-8-sig")
    # Excel in Indonesian settings saves with semicolons
    r = csv.DictReader(text.splitlines(), delimiter=";" if ";" in text.split("\n")[0] else ",")
    return [norm(c) for c in r.fieldnames or []], [{norm(k): (v or "").strip() for k, v in q.items() if isinstance(k, str) and not isinstance(v, list)} for q in r]


def read_settings():
    s = {q["name"]: q["value"].replace(",", ".") for q in read_csv("settings.csv")[1]}
    try:
        out = {"agency_share": float(s["agency_share"]), "risk_limit": float(s["risk_limit"]) if s["risk_limit"] else None,
               "min_rated_km": float(s["min_rated_km"] or 0), **{k: int(s[k]) for k in ("villages_per_district", "interviews_per_district", "most_per_village")}}
    except (KeyError, ValueError) as e:
        stop(f"settings.csv has a missing or unreadable value: {e}")
    if not 0 <= out["agency_share"] <= 1 or (out["risk_limit"] is not None and not 0 < out["risk_limit"] <= 1):
        stop("settings.csv: write shares as numbers between 0 and 1, for example 0.70.")
    if out["villages_per_district"] * out["most_per_village"] < out["interviews_per_district"]:
        stop("settings.csv: that many villages cannot hold the interviews under the most per village.")
    return out


def read_frame(db):
    """All villages with their size: census farmers aged 19-39 in the census subdistrict x the village's share of
    residents there (view v_village). Shares use every village, so leaving one out never inflates its neighbours."""
    db.row_factory = sqlite3.Row
    rows = [dict(r) for r in db.execute("""
        SELECT v.village_id, v.district_id, d.name AS district, d.sort_order, subdistrict, v.name AS village, census_area, population AS pop, area_population AS area_pop,
          farmers_19_39 AS farmers, smallholder_share AS small, farmland_ha AS farm, COALESCE(size, 0) AS size, latitude, longitude,
          low_km + medium_km + high_km AS rated, high_km AS high
        FROM v_village v JOIN district d ON d.district_id = v.district_id JOIN village_access a ON a.village_id = v.village_id ORDER BY d.sort_order, v.village_id""")]
    db.row_factory = None
    names = {q["villageid"]: q for q in read_csv("agency_villages.csv")[1]}
    for r in rows:
        r["short"] = r["district"].replace("Kabupaten ", "")
        q = names.get(r["village_id"], {})
        r["women"], r["men"], r["unknown"] = (int(q.get(k) or 0) for k in ("women", "men", "notrecorded"))
        r["risk"] = r["high"] / r["rated"] if r["rated"] else None
    return rows


def find(rows, col, text, line, what, file):
    hit = [r for r in rows if norm(r[col]) == norm(text)]
    if not hit:
        near = difflib.get_close_matches(text, sorted({r[col] for r in rows}), 3, .5)
        stop(f"{file} line {line}: there is no {what} called '{text}'." + (f" Did you mean {' or '.join(near)}?" if near else ""))
    return hit


def read_areas(rows, file):
    """Matches each line of exclude.csv or include.csv to villages."""
    head, lines = read_csv(file)
    if head and not set(HEAD) <= set(head):
        stop(f"The first line of {file} must be: {','.join(HEAD)}")
    out = []
    for line, q in enumerate(lines, 2):
        if not any(q.values()):
            continue
        if not q["district"] or not q["subdistrict"]:
            stop(f"{file} line {line}: fill in both the district and the subdistrict.")
        if not q["reason"]:
            stop(f"{file} line {line}: give a reason. It is shown on the website.")
        name = re.sub(r"^(kabupaten|kab\.?)\s+", "", q["district"], flags=re.I)
        g = find(rows, "short", name, line, "district", file)
        g = find(g, "subdistrict", q["subdistrict"], line, f"subdistrict in {g[0]['district']}", file)
        if q["village"]:
            g = find(g, "village_id" if q["village"][0].isdigit() else "village", q["village"], line, f"village in {g[0]['subdistrict']}", file)
            if len(g) > 1:
                stop(f"{file} line {line}: several villages are called {q['village']}. Use the code: " + ", ".join(r["village_id"] for r in g))
        out.append((line, q, g))
    return out


def leave_out(rows, limit, min_km):
    """Marks the villages to leave out. Returns one entry for each manual line, and one per district for the landslide rule."""
    out, kept = [], {}
    for line, q, g in read_areas(rows, "include.csv"):
        kept.update((r["village_id"], line) for r in g)
    for line, q, g in read_areas(rows, "exclude.csv"):
        both = [r["village"] for r in g if r["village_id"] in kept and q["village"]]
        if both:
            stop(f"{both[0]} is in both exclude.csv (line {line}) and include.csv. Remove one of them.")
        new = [r for r in g if not r.get("out")]
        for r in new:
            r["out"] = "manual"
        if new:
            out.append({"line": line, "d": g[0]["district_id"], "k": g[0]["subdistrict"], "v": g[0]["village"] if q["village"] else "", "why": q["reason"], "ids": [r["village_id"] for r in new]})
    caught = [r for r in rows if limit is not None and r["risk"] is not None and r["rated"] >= max(min_km, 1e-9) and r["risk"] >= limit - 1e-9]
    for r in caught:
        r["kept"] = r["village_id"] in kept
        if not r["kept"] and not r.get("out"):
            r["out"] = "risk"
    for d in dict.fromkeys(r["district_id"] for r in rows):
        ids = [r["village_id"] for r in caught if r.get("out") == "risk" and r["district_id"] == d]
        if ids:
            out.append({"line": 10000 + len(out), "d": d, "k": RISK_NAME, "v": "", "why": f"At least {limit:.0%} of the rated road is high landslide risk", "ids": ids})
    return out, caught


def arrange(group):
    """Order before drawing: subdistricts by smallholder share, then villages by farmland per resident, up then down."""
    small = {}
    for r in group:
        small.setdefault(r["census_area"], r["small"])
    out = []
    for i, area in enumerate(sorted(sorted(small), key=small.get)):
        out += sorted((r for r in group if r["census_area"] == area),
                      key=lambda r: (r["farm"] / r["pop"], r["village_id"]), reverse=not i % 2)
    return out


def chances(group, m, key):
    """Chance of being drawn: m x size / total. A village whose chance would pass 100% is always drawn."""
    sure = set()
    while True:
        rest = [r for r in group if r["village_id"] not in sure]
        left, total = m - len(sure), sum(r[key] for r in rest)
        big = [r["village_id"] for r in rest if left * r[key] >= total * (1 - 1e-12)]
        if not big or not left:
            break
        sure.update(big)
    for r in group:
        r["draws"], r["measure"], r["group_total"] = m, r[key], sum(x[key] for x in group)
        r["p"] = 1.0 if r["village_id"] in sure else left * r[key] / total if total else 0


def pick(group, m, u):
    """Evenly spaced steps through the ordered list, from one random starting point. Certain villages come first."""
    certain, rest = [r for r in group if r["p"] == 1], [r for r in group if r["p"] < 1]
    cum = list(accumulate(r["p"] for r in rest))
    return certain + [rest[min(bisect_right(cum, u + i), len(rest) - 1)] for i in range(m - len(certain))]


def fewest_places(group, m, most):
    """The fewest agency interviews any possible draw of m villages could hold."""
    chances(group, m, "names")
    order = arrange(group)
    cum = list(accumulate(r["p"] for r in order if r["p"] < 1))
    starts = sorted({0.0, *(c % 1 for c in cum)})
    return min(sum(r["names"] for r in pick(order, m, u + 1e-9)) for u in starts if u + 1e-9 < 1)


def share_names(villages, target, women, most):
    """Spreads the agency interviews evenly over the villages, keeping women and men as equal as the list allows."""
    got = {r["village_id"]: [0, 0] for r in villages}
    left = {r["village_id"]: [r["women"], r["men"]] for r in villages}
    done = [0, 0]
    for _ in range(target):
        for sex in ((0, 1) if done[0] < women and (done[0] <= done[1] or done[1] >= target - women) else (1, 0)):
            can = [i for i in got if left[i][sex] and sum(got[i]) < most]
            if can:
                # fewest interviews first; when a man is added, leave room where women are still available
                i = min(can, key=lambda i: (min(left[i][0], most - sum(got[i])) if sex and min(left[i][0], 1) and most - sum(got[i]) <= left[i][0] else 0, sum(got[i]), i))
                got[i][sex] += 1
                left[i][sex] -= 1
                done[sex] += 1
                break
        else:
            break
    return got, done


def draw(rows, start, s):
    """One district."""
    V, N, most = s["villages_per_district"], s["interviews_per_district"], s["most_per_village"]
    name, d = rows[0]["district"], rows[0]["district_id"]
    ok = [r for r in rows if r["pop"] and not r.get("out")]
    for r in ok:
        r["names"] = min(most, r["women"] + r["men"])
    target = round(s["agency_share"] * N)
    listed = [r for r in ok if r["names"]] if target else []
    other = [r for r in ok if r not in listed]
    least_other = -(-(N - target) // most)
    top = min(len(listed), V - least_other)
    m = min(top, max(round(s["agency_share"] * V), 1)) if target else 0
    while m < top and fewest_places(listed, m, most) < target:
        m += 1
    if len(other) < V - m or V - m < 0:
        stop(f"{name} has only {len(other)} villages without agency names left. It needs {V - m}.")
    chosen = {}
    for group, k, u, key, source in ((listed, m, start["start_listed"], "names", "agency"), (other, V - m, start["start_other"], "size", "listing")):
        if k:
            chances(group, k, key)
            for r in pick(arrange(group), k, u):
                chosen[r["village_id"]] = source
    if len(chosen) != V:
        stop(f"{name}: the draw gave {len(chosen)} different villages instead of {V}.")

    agency = [r for r in listed if r["village_id"] in chosen]
    target = min(target, sum(r["names"] for r in agency))
    women = (N + 1) // 2
    got, done = share_names(agency, target, min(women, round(target / 2)), most)
    target = sum(done)
    rest_w, rest = women - done[0], N - target
    if rest > (V - m) * most:
        stop(f"{name}: the list can supply {target} interviews. The other {V - m} villages cannot hold the remaining {rest}.")
    field = sorted((r for r in other if r["village_id"] in chosen), key=lambda r: chance("extra", r["village_id"]))
    for n, r in enumerate(field):
        got[r["village_id"]] = [rest // len(field) + (n < rest % len(field)), 0]
    # women and men in the listing villages, spread as evenly as possible
    w = {r["village_id"]: 0 for r in field}
    for _ in range(max(0, min(rest_w, rest))):
        i = min((i for i in w if w[i] < got[i][0]), key=lambda i: (w[i] / got[i][0], chance("sex", i)))
        w[i] += 1
    for i in w:
        got[i] = [w[i], got[i][0] - w[i]]

    full = arrange(ok)
    pos = {r["village_id"]: n for n, r in enumerate(full)}
    free = [r for r in full if r["village_id"] not in chosen]
    out = []
    for n, r in enumerate(x for x in full if x["village_id"] in chosen):
        i, source = r["village_id"], chosen[r["village_id"]]
        key = "names" if source == "agency" else "size"
        pool = [x for x in free if (x["names"] > 0 and bool(listed)) == (source == "agency")]
        near = [x for x in pool if x["census_area"] == r["census_area"]] or sorted(pool, key=lambda x: abs(pos[x["village_id"]] - pos[i]))[:5]
        backup = None
        if near:
            cum = list(accumulate(x[key] for x in near))
            backup = near[min(bisect_right(cum, chance("backup", i) * cum[-1]), len(near) - 1)]
            free.remove(backup)
        out.append({"r": r, "o": n + 1, "source": source, "w": got[i][0], "m": got[i][1], "t": sum(got[i]), "b": backup})
    assert sum(q["t"] for q in out) == N and sum(q["w"] for q in out) <= women and max(q["t"] for q in out) <= most
    return out, target


def write_csv(name, rows):
    with open(DIR / name, "w", encoding="utf-8", newline="") as f:
        csv.writer(f).writerows(rows)


def run(check=False):
    if not DB.exists():
        sys.exit(f"File not found: {DB}")
    db = sqlite3.connect(DB)
    s = read_settings()
    rows = read_frame(db)
    left_out, caught = leave_out(rows, s["risk_limit"], s["min_rated_km"])
    before = {r[0] for r in db.execute("SELECT village_id FROM sample")}
    start = {}
    for d, item, value in db.execute("SELECT district_id, item, value FROM random_number WHERE item LIKE 'start%'"):
        start.setdefault(d, {})[item] = value
    flat, supplied = [], {}
    for d in dict.fromkeys(r["district_id"] for r in rows):
        q, supplied[d] = draw([r for r in rows if r["district_id"] == d], start[d], s)
        flat += q
    ids = {q["r"]["village_id"] for q in flat}

    print(f"{sum(bool(r['pop']) and not r.get('out') for r in rows)} of {len(rows)} villages can be drawn.")
    for e in left_out:
        where = next(r["short"] for r in rows if r["district_id"] == e["d"])
        print(f"  Left out in {where}: {e['v'] + ', ' if e['v'] else ''}{e['k']} ({len(e['ids'])}): {e['why']}")
    kept = [r["village"] for r in caught if r["kept"]]
    if kept:
        print(f"  Kept in by include.csv although the landslide rule catches them: {', '.join(kept)}")
    want = round(s["agency_share"] * s["interviews_per_district"])
    for d, n in supplied.items():
        g = [q for q in flat if q["r"]["district_id"] == d]
        room = sum(q["r"]["names"] for q in g if q["source"] == "agency") - n
        print(f"  {g[0]['r']['short']}: {n} interviews with agency names in {sum(q['source'] == 'agency' for q in g)} villages, "
              f"{s['interviews_per_district'] - n} from listings in {sum(q['source'] == 'listing' for q in g)}."
              + (f" THE LIST FALLS SHORT of {want}." if n < want else f" Spare places for agency names: {room}." if want else ""))
    print("  The selected villages stay the same." if ids == before else f"  {len(ids - before)} of the {len(ids)} selected villages are new.")
    if check:
        print("Check only: nothing was saved.")
        return s, rows, flat, left_out, caught

    r6 = lambda x: round(x, 9)
    new = {"sample": [(q["r"]["village_id"], q["o"], q["source"], q["t"], q["w"], q["m"], r6(q["r"]["p"]), r6(q["r"]["measure"]), q["r"]["draws"],
                       r6(q["r"]["group_total"]), q["b"] and q["b"]["village_id"]) for q in flat],
           "left_out": [(e["line"], e["d"], e["k"], e["v"], e["why"], i) for e in left_out for i in e["ids"]],
           "agency_village": [(r["village_id"], r["women"], r["men"], r["unknown"]) for r in rows if r["women"] + r["men"] + r["unknown"]]}
    settings = {k: str(v) if v is not None else "" for k, v in s.items()}
    settings["sample_signature"] = hashlib.sha256(repr((sorted(map(repr, new["sample"])), sorted(map(repr, new["left_out"])))).encode()).hexdigest()[:12]
    listed = {r["village_id"] for r in rows if r["women"] + r["men"]}
    # write only what changed, so that a plain render leaves the file as it is
    with db:
        for t, ddl in TABLES.items():
            cols = [c.split()[0] for c in ddl.split(", ")]
            if [c[1] for c in db.execute(f"PRAGMA table_info({t})")] != cols:
                db.execute(f"DROP TABLE IF EXISTS {t}")
                db.execute(f"CREATE TABLE {t}({ddl})")
            if sorted(map(repr, new[t])) != sorted(map(repr, db.execute(f"SELECT * FROM {t}"))):
                db.execute(f"DELETE FROM {t}")
                db.executemany(f"INSERT INTO {t} VALUES ({','.join('?' * len(cols))})", new[t])
        if {r[0] for r in db.execute("SELECT village_id FROM village WHERE on_agency_list")} != listed:
            db.execute("UPDATE village SET on_agency_list = 0")
            db.executemany("UPDATE village SET on_agency_list = 1 WHERE village_id = ?", [(i,) for i in listed])
        for k, v in settings.items():
            if db.execute("SELECT value FROM setting WHERE name = ?", (k,)).fetchone() != (v,):
                db.execute("INSERT OR REPLACE INTO setting VALUES (?, ?)", (k, v))
    write_csv("exclude_risk.csv", [["district", "subdistrict", "village", "village_id", "rated_road_km", "high_risk_km", "high_risk_share", "result"]] + [
        [r["short"], r["subdistrict"], r["village"], r["village_id"], round(r["rated"], 2), round(r["high"], 2), round(r["risk"], 3),
         "Kept in (include.csv)" if r["kept"] and not r.get("out") else "Left out" if r.get("out") == "risk" else "Left out by hand"] for r in caught])
    write_csv("selected_villages.csv", [["district", "no", "subdistrict", "village", "village_id", "names_come_from", "interviews", "women", "men", "selection_chance",
                                         "latitude", "longitude", "backup_village", "backup_subdistrict", "backup_id"]] + [
        [q["r"]["district"], q["o"], q["r"]["subdistrict"], q["r"]["village"], q["r"]["village_id"], "Agency list" if q["source"] == "agency" else "Village listing",
         q["t"], q["w"], q["m"], f"{q['r']['p']:.6f}", q["r"]["latitude"], q["r"]["longitude"], *([q["b"]["village"], q["b"]["subdistrict"], q["b"]["village_id"]] if q["b"] else ["", "", ""])] for q in flat])
    print("Saved in the database. The website shows this sample when it is next rendered.")
    return s, rows, flat, left_out, caught


if __name__ == "__main__":
    a = argparse.ArgumentParser(description="Draw the sample villages from the files in data/sampling.")
    a.add_argument("--check", action="store_true", help="show the result without saving it")
    run(a.parse_args().check)
