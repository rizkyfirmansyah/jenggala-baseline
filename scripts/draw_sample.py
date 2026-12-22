"""
JENGGALA: DRAW THE SAMPLE VILLAGES

HOW TO CHANGE THE SAMPLE: edit these files in data/sampling, then run quarto render (it runs this script first).
    settings.csv      agency share (0.70), landslide limit (0.80), villages, interviews, most per village (12),
                      most women and most men per village (most_per_sex_per_village, 8; 8 if the line is missing)
    exclude.csv       areas you leave out by hand. Leave "village" empty for a whole subdistrict:
                          Takalar,Kepulauan Tanakeke,,Hard to reach by boat
    include.csv       villages to favour, for example the areas of the planned beneficiaries (same columns). Each one
                      stays in although the landslide rule may catch it, and it gets a 50:50 chance in its subdistrict:
                      when the draw lands in that subdistrict, it is as likely to land on a listed village as on any
                      other village there. The draw stays random and every chance is known, so the weights stay right.
To see the effect first:            python scripts/draw_sample.py --check

TEN DRAWS TO CHOOSE FROM
    python scripts/draw_sample.py --draws 10 [--seed 12345]    ten draws from one seed (a random seed if none is given)
    python scripts/draw_sample.py --keep 3 --reason "..."      use draw 3 from now on
    python scripts/draw_sample.py --pick-random                use one of the ten, chosen at random
    The same buttons are on the page "How the sample is drawn" when it is opened through scripts/sampling_server.py.
    The draws are saved in data/sampling/draws.csv and in the database. Every keep is added to data/sampling/kept.csv.
    Keeping a draw copies its random starting points into random_numbers.csv, so every later run gives that draw again.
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
    5. Villages in include.csv: in each group, the listed villages of a subdistrict share half of the subdistrict's
       size, the other villages the other half. Within each half, sizes keep their proportions.
    6. No village gets more than 8 women or more than 8 men (most_per_sex_per_village), and never more than 12 in all.
       Agency villages take at most 8 of each sex from the list; listing villages get women and men split within it.
    7. Women and men are kept equal over the district. If the list has too few women, the other villages take more.
    If the list cannot supply its share, the missing interviews move to the other villages and the script says so.

FAIR USE
    - Decide what to leave out before fieldwork starts, for access or safety only.
    - Each of the ten draws is a proper random sample. Choosing one because of how it looks makes it less random.
      Decide the rule before you look (for example: the fewest villages far from a town), write it as the reason,
      or let the script pick one at random. Keep a draw once, before fieldwork, and do not keep looking for a better one.
    No packages are needed, only Python 3.8 or later.
"""

import argparse
import csv
import difflib
import hashlib
import re
import secrets
import sqlite3
from datetime import date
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
               "min_rated_km": float(s["min_rated_km"] or 0), **{k: int(s[k]) for k in ("villages_per_district", "interviews_per_district", "most_per_village")},
               "most_per_sex_per_village": int(s.get("most_per_sex_per_village") or 8)}
    except (KeyError, ValueError) as e:
        stop(f"settings.csv has a missing or unreadable value: {e}")
    if not 0 <= out["agency_share"] <= 1 or (out["risk_limit"] is not None and not 0 < out["risk_limit"] <= 1):
        stop("settings.csv: write shares as numbers between 0 and 1, for example 0.70.")
    if not 1 <= out["most_per_sex_per_village"] <= out["most_per_village"]:
        stop("settings.csv: most_per_sex_per_village must be between 1 and most_per_village.")
    if out["villages_per_district"] * min(out["most_per_village"], 2 * out["most_per_sex_per_village"]) < out["interviews_per_district"]:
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
        for r in g:
            r["half"] = True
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


def halve(group, key):
    """include.csv: in each subdistrict, the listed villages together get half of the size, the others the other half.
    Returns the name of the size to draw with."""
    for r in group:
        r["drawsize"] = r[key]
    for k in {r["subdistrict"] for r in group if r.get("half")}:
        here = [r for r in group if r["subdistrict"] == k]
        fav, rest = sum(r[key] for r in here if r.get("half")), sum(r[key] for r in here if not r.get("half"))
        if fav and rest:
            for r in here:
                r["drawsize"] = r[key] * (fav + rest) / 2 / (fav if r.get("half") else rest)
    return "drawsize"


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
    chances(group, m, halve(group, "names"))
    order = arrange(group)
    cum = list(accumulate(r["p"] for r in order if r["p"] < 1))
    starts = sorted({0.0, *(c % 1 for c in cum)})
    return min(sum(r["names"] for r in pick(order, m, u + 1e-9)) for u in starts if u + 1e-9 < 1)


def share_names(villages, target, women, most, cap):
    """Spreads the agency interviews evenly over the villages, keeping women and men as equal as the list allows."""
    got = {r["village_id"]: [0, 0] for r in villages}
    left = {r["village_id"]: [r["women"], r["men"]] for r in villages}
    done = [0, 0]
    for _ in range(target):
        for sex in ((0, 1) if done[0] < women and (done[0] <= done[1] or done[1] >= target - women) else (1, 0)):
            can = [i for i in got if left[i][sex] and sum(got[i]) < most and got[i][sex] < cap]
            if can:
                # fewest interviews first; when a man is added, leave room where women are still available
                room_w = lambda i: min(left[i][0], cap - got[i][0])
                i = min(can, key=lambda i: (min(room_w(i), most - sum(got[i])) if sex and room_w(i) > 0 and most - sum(got[i]) <= room_w(i) else 0, sum(got[i]), i))
                got[i][sex] += 1
                left[i][sex] -= 1
                done[sex] += 1
                break
        else:
            break
    return got, done


def draw(rows, start, s):
    """One district."""
    V, N, most, cap = s["villages_per_district"], s["interviews_per_district"], s["most_per_village"], s["most_per_sex_per_village"]
    name, d = rows[0]["district"], rows[0]["district_id"]
    ok = [r for r in rows if r["pop"] and not r.get("out")]
    for r in ok:
        r["names"] = min(most, min(cap, r["women"]) + min(cap, r["men"]))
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
            chances(group, k, halve(group, key))
            for r in pick(arrange(group), k, u):
                chosen[r["village_id"]] = source
    if len(chosen) != V:
        stop(f"{name}: the draw gave {len(chosen)} different villages instead of {V}.")

    agency = [r for r in listed if r["village_id"] in chosen]
    target = min(target, sum(r["names"] for r in agency))
    women = (N + 1) // 2
    got, done = share_names(agency, target, min(women, round(target / 2)), most, cap)
    target = sum(done)
    rest_w, rest = women - done[0], N - target
    if rest > (V - m) * most:
        stop(f"{name}: the list can supply {target} interviews. The other {V - m} villages cannot hold the remaining {rest}.")
    field = sorted((r for r in other if r["village_id"] in chosen), key=lambda r: chance("extra", r["village_id"]))
    for n, r in enumerate(field):
        got[r["village_id"]] = [rest // len(field) + (n < rest % len(field)), 0]
    # women and men in the listing villages, spread as evenly as possible
    # each listing village needs at least (its interviews - cap) women, so that it has no more than cap men
    w = {r["village_id"]: max(0, got[r["village_id"]][0] - cap) for r in field}
    if sum(w.values()) > rest_w or rest_w > sum(min(cap, got[i][0]) for i in w):
        stop(f"{name}: with at most {cap} women and {cap} men per village, the listing villages cannot take {rest_w} women and {rest - rest_w} men. "
             "Raise villages_per_district or most_per_sex_per_village in settings.csv.")
    for _ in range(max(0, min(rest_w, rest) - sum(w.values()))):
        i = min((i for i in w if w[i] < min(cap, got[i][0])), key=lambda i: (w[i] / got[i][0], chance("sex", i)))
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
    assert all(q["w"] <= cap and q["m"] <= cap and q["t"] <= most for q in out), f"{name}: a village has more than {cap} of one sex."
    assert sum(q["t"] for q in out) == N and sum(q["w"] for q in out) <= women and max(q["t"] for q in out) <= most
    return out, target


def write_csv(name, rows):
    with open(DIR / name, "w", encoding="utf-8", newline="") as f:
        csv.writer(f).writerows(rows)


def stored_starts(db):
    start = {}
    for d, item, value in db.execute("SELECT district_id, item, value FROM random_number WHERE item LIKE 'start%' AND position = 0"):
        start.setdefault(d, {})[item] = value
    return start


def draw_all(db, s, start):
    """The whole sample for one set of starting points. Returns rows, left out, caught, the villages and the agency counts."""
    rows = read_frame(db)
    left_out, caught = leave_out(rows, s["risk_limit"], s["min_rated_km"])
    flat, supplied = [], {}
    for d in dict.fromkeys(r["district_id"] for r in rows):
        q, supplied[d] = draw([r for r in rows if r["district_id"] == d], start[d], s)
        flat += q
    return rows, left_out, caught, flat, supplied


def frame_key(rows, s):
    """Changes when anything that decides the draw changes: settings, areas left out, names on the list, villages."""
    return hashlib.sha256(repr((sorted(s.items()), [(r["village_id"], r.get("out"), r["women"], r["men"], r["unknown"], r["pop"], r["size"], r["farm"], r.get("half")) for r in rows])).encode()).hexdigest()[:12]


def set_values(db, values):
    with db:
        for k, v in values.items():
            if db.execute("SELECT value FROM setting WHERE name = ?", (k,)).fetchone() != (str(v),):
                db.execute("INSERT OR REPLACE INTO setting VALUES (?, ?)", (k, str(v)))


def run(check=False):
    if not DB.exists():
        sys.exit(f"File not found: {DB}")
    db = sqlite3.connect(DB)
    s = read_settings()
    before = {r[0] for r in db.execute("SELECT village_id FROM sample")}
    rows, left_out, caught, flat, supplied = draw_all(db, s, stored_starts(db))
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
    set_values(db, {"frame_key": frame_key(rows, s), "favoured_villages": "; ".join(f"{r['village']} ({r['subdistrict']}, {r['short']})" for r in rows if r.get("half"))})
    load_draws(db)
    print("Saved in the database. The website shows this sample when it is next rendered.")
    return s, rows, flat, left_out, caught


# ------------------------------------------------------------------ ten draws to choose from
DRAW_COLS = ["seed", "draw", "made_on", "frame_key", "district_id", "start_listed", "start_other", "village_id", "no", "source", "interviews", "women", "men",
             "selection_chance", "size", "group_draws", "group_size", "backup_village_id"]
KEPT_COLS = ["kept_on", "seed", "draw", "reason", "start_numbers_before"]


def read_rows(name):
    path = DIR / name
    if not path.exists():
        return []
    with open(path, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def load_draws(db):
    """Copies data/sampling/draws.csv into the database, so that the pages can show it. The CSV is the original."""
    rows = read_rows("draws.csv")
    cols = "draw_no INTEGER, village_id TEXT, no INTEGER, source TEXT, interviews INTEGER, women INTEGER, men INTEGER, selection_chance REAL, size REAL, group_draws INTEGER, group_size REAL, backup_village_id TEXT"
    new = sorted((int(r["draw"]), r["village_id"], int(r["no"]), r["source"], int(r["interviews"]), int(r["women"]), int(r["men"]), float(r["selection_chance"]), float(r["size"]),
                  int(r["group_draws"]), float(r["group_size"]), r["backup_village_id"] or None) for r in rows)
    with db:
        if [c[1] for c in db.execute("PRAGMA table_info(draw_village)")] != [c.split()[0] for c in cols.split(", ")]:
            db.execute("DROP TABLE IF EXISTS draw_village")
            db.execute(f"CREATE TABLE draw_village({cols}, PRIMARY KEY(draw_no, village_id))")
        if new != sorted(db.execute("SELECT * FROM draw_village")):
            db.execute("DELETE FROM draw_village")
            db.executemany("INSERT INTO draw_village VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", new)
    first = rows[0] if rows else {}
    set_values(db, {"draws_seed": first.get("seed", ""), "draws_made_on": first.get("made_on", ""), "draws_count": len({r["draw"] for r in rows}), "draws_key": first.get("frame_key", "")})


def make_draws(n=10, seed=None):
    """n draws from one seed. Each district gets its own two starting points in each draw."""
    if not 1 <= n <= 50:
        stop("Make between 1 and 50 draws.")
    if seed is None:
        seed = 100000 + secrets.randbelow(900000)
    if seed < 1:
        stop("The seed must be a whole number above 0.")
    db = sqlite3.connect(DB)
    s = read_settings()
    out, today = [DRAW_COLS], date.today().isoformat()
    for k in range(1, n + 1):
        start = {d: {"start_listed": chance("draw", seed, k, d, "listed"), "start_other": chance("draw", seed, k, d, "other")} for d in stored_starts(db)}
        rows, _, _, flat, _ = draw_all(db, s, start)
        key = frame_key(rows, s)
        for q in flat:
            d = q["r"]["district_id"]
            out.append([seed, k, today, key, d, start[d]["start_listed"], start[d]["start_other"], q["r"]["village_id"], q["o"], q["source"], q["t"], q["w"], q["m"],
                        round(q["r"]["p"], 9), round(q["r"]["measure"], 9), q["r"]["draws"], round(q["r"]["group_total"], 9), q["b"]["village_id"] if q["b"] else ""])
        ids = [x[7] for x in out[1:] if x[1] == k]
        print(f"  Draw {k}: {len(ids)} villages, {sum(x[9] == 'agency' for x in out[1:] if x[1] == k)} with agency names.")
    write_csv("draws.csv", out)
    load_draws(db)
    set_values(db, {"frame_key": key})
    print(f"{n} draws made with seed {seed}. Saved in data/sampling/draws.csv and the database.")
    return seed


def keep(k, reason):
    """Uses draw k from now on: its starting points replace the stored ones, and the sample is saved again."""
    reason = " ".join(str(reason or "").split())
    if not reason:
        stop("Give a reason for keeping this draw. It is saved with it.")
    rows = [r for r in read_rows("draws.csv") if r["draw"] == str(k)]
    if not rows:
        stop(f"There is no draw {k}. Make the draws first: python scripts/draw_sample.py --draws 10")
    db = sqlite3.connect(DB)
    s = read_settings()
    now = frame_key(read_frame_checked(db, s), s)
    if rows[0]["frame_key"] != now:
        stop("The settings, the areas left out or the agency list changed after these draws were made, so draw "
             f"{k} would come out differently now. Make new draws first.")
    old = stored_starts(db)
    new = {r["district_id"]: {"start_listed": float(r["start_listed"]), "start_other": float(r["start_other"])} for r in rows}

    def put(starts):
        with db:
            for d, v in starts.items():
                for item, value in v.items():
                    db.execute("UPDATE random_number SET value = ? WHERE district_id = ? AND item = ? AND position = 0", (value, d, item))
        lines = read_rows("random_numbers.csv")
        for r in lines:
            if r["item"] in ("start_listed", "start_other") and r["position"] == "0" and r["district_id"] in starts:
                r["value"] = repr(starts[r["district_id"]][r["item"]])
        if lines:
            write_csv("random_numbers.csv", [list(lines[0])] + [list(r.values()) for r in lines])

    put(new)
    try:
        flat = run()[2]
    except SystemExit:
        put(old)
        raise
    got = sorted((q["r"]["village_id"], q["t"], q["w"], q["m"]) for q in flat)
    if got != sorted((r["village_id"], int(r["interviews"]), int(r["women"]), int(r["men"])) for r in rows):
        put(old)
        run()
        stop(f"Draw {k} could not be made again, so the earlier sample was put back.")
    log = read_rows("kept.csv")
    write_csv("kept.csv", [KEPT_COLS] + [[r[c] for c in KEPT_COLS] for r in log] + [[date.today().isoformat(), rows[0]["seed"], k, reason,
                                                                                     ";".join(f"{d}:{v['start_listed']}/{v['start_other']}" for d, v in old.items())]])
    set_values(db, {"kept_seed": rows[0]["seed"], "kept_draw": k, "kept_on": date.today().isoformat(), "kept_reason": reason})
    print(f"Draw {k} of seed {rows[0]['seed']} is now the sample. Next: python scripts/make_workbook.py, then quarto render.")
    return k


def read_frame_checked(db, s):
    rows = read_frame(db)
    leave_out(rows, s["risk_limit"], s["min_rated_km"])
    return rows


def pick_random():
    n = len({r["draw"] for r in read_rows("draws.csv")})
    if not n:
        stop("There are no draws yet. Make them first: python scripts/draw_sample.py --draws 10")
    k = 1 + secrets.randbelow(n)
    return keep(k, f"Picked at random by the script: draw {k} of {n}")


if __name__ == "__main__":
    a = argparse.ArgumentParser(description="Draw the sample villages from the files in data/sampling.")
    a.add_argument("--check", action="store_true", help="show the result without saving it")
    a.add_argument("--draws", type=int, help="make this many draws to choose from (10)")
    a.add_argument("--seed", type=int, help="seed for --draws; a random one if not given")
    a.add_argument("--keep", type=int, help="use this draw from now on")
    a.add_argument("--reason", help="why this draw is kept (needed with --keep)")
    a.add_argument("--pick-random", action="store_true", help="keep one of the draws, chosen at random")
    a = a.parse_args()
    if a.draws:
        make_draws(a.draws, a.seed)
    elif a.keep:
        keep(a.keep, a.reason)
    elif a.pick_random:
        pick_random()
    else:
        run(a.check)
