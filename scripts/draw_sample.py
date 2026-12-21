"""
JENGGALA: DRAW THE SAMPLE VILLAGES, LEAVING OUT AREAS YOU CANNOT VISIT

HOW TO USE
    1. Open data/sampling/exclude.csv and add one line for each area to leave out:
           district,subdistrict,village,reason
           Takalar,Kepulauan Tanakeke,,Hard to reach by boat      <- whole subdistrict (village left empty)
           Nagekeo,Boawae,Rega,Road closed                        <- one village
       The reason is shown on the website. Delete a line to put the area back.
    2. Run   quarto render       (it runs this script first, so the pages follow)
       or    python scripts/draw_sample.py           to update the figures only
             python scripts/draw_sample.py --check   to see the effect without saving anything

    No packages are needed, only Python 3.8 or later.

WHAT IT DOES
    - Removes the listed areas, then draws 14 villages per district again. Larger farming areas are more
      likely to be drawn. Only a district whose list has changed gets a different sample.
    - Shares out 106 interviews per district (7 or 8 per village, 53 women and 53 men) and picks backups.
    - Updates the tables sample, left_out and setting in data/jenggala.sqlite, which every page queries, and
      writes data/sampling/selected_villages.csv for the field team.

THREE RULES THAT KEEP THE SAMPLE FAIR
    - Leave areas out for access or safety, and decide before fieldwork starts. Never leave out a village
      because of who lives there or because you would rather visit another.
    - The random numbers are stored in the database (from data/sampling/random_numbers.csv) and reused every time.
      Do not replace them to get a different result.
    - A district's score does not cover the areas left out. The website says so and shows how many
      young farmers they hold.

RESPONDENTS are not drawn here. The team lists the eligible people in each village, then draws from that list.
"""

import argparse
import csv
import difflib
import re
import sqlite3
import sys
from bisect import bisect_right
from itertools import accumulate
from pathlib import Path

VILLAGES, INTERVIEWS, LIMIT = 14, 106, 12          # per district, and the most interviews in one village
ROOT = Path(__file__).resolve().parent.parent
DIR, DB = ROOT / "data" / "sampling", ROOT / "data" / "jenggala.sqlite"


def norm(s):
    return re.sub(r"[^a-z0-9]", "", str(s).lower())


def stop(msg):
    sys.exit("\nNothing was changed. " + msg)


def read_frame(db):
    """All villages with their size. The size is worked out in the view v_village:
    census farmers aged 19-39 in the census subdistrict x the village's share of residents there.
    Shares use every village, so leaving one out never inflates its neighbours."""
    db.row_factory = sqlite3.Row
    rows = [dict(r) for r in db.execute("""
        SELECT village_id, v.district_id, d.name AS district, d.sort_order, subdistrict, v.name AS village, census_area, population AS pop, area_population AS area_pop,
          farmers_19_39 AS farmers, smallholder_share AS small, farmland_ha AS farm, COALESCE(size, 0) AS size, on_agency_list AS listed, latitude, longitude
        FROM v_village v JOIN district d ON d.district_id = v.district_id ORDER BY d.sort_order, village_id""")]
    db.row_factory = None
    return rows


def read_random(db, district):
    out = {}
    for item, value in db.execute("SELECT item, value FROM random_number WHERE district_id = ? ORDER BY item, position", (district,)):
        out.setdefault(item, []).append(value)
    return {"start_listed": out["start_listed"][0], "start_other": out["start_other"][0], "backup": out["backup"],
            "eight_interviews": out["eight_interviews"], "four_women": out["four_women"]}


def find(rows, col, text, line, what):
    hit = [r for r in rows if norm(r[col]) == norm(text)]
    if not hit:
        near = difflib.get_close_matches(text, sorted({r[col] for r in rows}), 3, .5)
        stop(f"exclude.csv line {line}: there is no {what} called '{text}'." + (f" Did you mean {' or '.join(near)}?" if near else ""))
    return hit


def read_exclusions(rows):
    """Marks villages to leave out and returns one entry per line of exclude.csv."""
    out = []
    with open(DIR / "exclude.csv", encoding="utf-8-sig", newline="") as f:
        text = f.read()
    # Excel in Indonesian settings saves with semicolons
    reader = csv.DictReader(text.splitlines(), delimiter=";" if ";" in text.split("\n")[0] else ",")
    if not {"district", "subdistrict", "village", "reason"} <= {norm(c) for c in reader.fieldnames or []}:
        stop("The first line of exclude.csv must be: district,subdistrict,village,reason")
    for line, raw in enumerate(reader, 2):
        q = {norm(k): (v or "").strip() for k, v in raw.items() if isinstance(k, str) and not isinstance(v, list)}
        if not any(q.values()):
            continue
        if not q["district"] or not q["subdistrict"]:
            stop(f"exclude.csv line {line}: fill in both the district and the subdistrict.")
        if not q["reason"]:
            stop(f"exclude.csv line {line}: give a reason. It is shown on the website.")
        for r in rows:
            r["short"] = r["district"].replace("Kabupaten ", "")
        name = re.sub(r"^(kabupaten|kab\.?)\s+", "", q["district"], flags=re.I)
        g = find(rows, "short", name, line, "district")
        g = find(g, "subdistrict", q["subdistrict"], line, f"subdistrict in {g[0]['district']}")
        if q["village"]:
            col = "village_id" if q["village"][0].isdigit() else "village"
            g = find(g, col, q["village"], line, f"village in {g[0]['subdistrict']}")
            if len(g) > 1:
                stop(f"exclude.csv line {line}: several villages are called {q['village']}. Use the code: "
                     + ", ".join(r["village_id"] for r in g))
        new = [r for r in g if not r.get("out")]
        for r in new:
            r["out"] = True
        if new:
            out.append({"line": line, "d": g[0]["district_id"], "k": g[0]["subdistrict"], "v": g[0]["village"] if q["village"] else "",
                        "why": q["reason"], "ids": [r["village_id"] for r in new]})
    return out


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


def chances(group, m):
    """Chance of being drawn: m x size / total. A village whose chance would pass 100% is always drawn."""
    sure = set()
    while True:
        rest = [r for r in group if r["village_id"] not in sure]
        left, total = m - len(sure), sum(r["size"] for r in rest)
        big = [r["village_id"] for r in rest if left * r["size"] > total * (1 + 1e-12)]
        if not big:
            break
        sure.update(big)
    for r in group:
        r["draws"] = m
        r["p"] = 1.0 if r["village_id"] in sure else left * r["size"] / total


def pick(group, m, u):
    """Evenly spaced steps through the ordered list, from one random starting point."""
    cum = list(accumulate(r["p"] for r in group))
    return [group[min(bisect_right(cum, u + i), len(group) - 1)] for i in range(m)]


def draw(rows, rnd):
    """One district."""
    ok = [r for r in rows if r["pop"] and not r.get("out")]
    if len(ok) < 2 * VILLAGES:
        stop(f"{rows[0]['district']} would have only {len(ok)} villages left. It needs at least {2 * VILLAGES}, "
             f"for {VILLAGES} visits and {VILLAGES} backups.")
    listed, other = [r for r in ok if r["listed"]], [r for r in ok if not r["listed"]]
    total = sum(r["size"] for r in ok)
    share = round(VILLAGES * sum(r["size"] for r in listed) / total)
    n_listed = min(max(share, 1), len(listed)) if listed else 0
    n_listed = max(n_listed, VILLAGES - len(other))
    chosen = []
    for group, m, u in ((listed, n_listed, rnd["start_listed"]), (other, VILLAGES - n_listed, rnd["start_other"])):
        if m:
            chances(group, m)
            chosen += pick(arrange(group), m, u)
    ids = {r["village_id"] for r in chosen}
    if len(ids) != VILLAGES:
        stop(f"{rows[0]['district']}: the draw gave {len(ids)} different villages instead of {VILLAGES}.")
    full = arrange(ok)
    pos = {r["village_id"]: i for i, r in enumerate(full)}
    free, sample = [r for r in full if r["village_id"] not in ids], []
    for j, r in enumerate(x for x in full if x["village_id"] in ids):
        near = [x for x in free if x["census_area"] == r["census_area"]] or \
            sorted(free, key=lambda x: abs(pos[x["village_id"]] - pos[r["village_id"]]))[:5]
        cum = list(accumulate(x["size"] for x in near))
        backup = near[min(bisect_right(cum, rnd["backup"][j] * cum[-1]), len(near) - 1)]
        free.remove(backup)
        take = 8 if j in rnd["eight_interviews"] else 7
        women = 4 if take == 8 or j in rnd["four_women"] else 3
        sample.append({"r": r, "o": j + 1, "t": take, "w": women, "m": take - women, "b": backup})
    assert sum(s["t"] for s in sample) == INTERVIEWS
    return sample


def main():
    a = argparse.ArgumentParser(description="Draw the sample villages again after editing data/sampling/exclude.csv.")
    a.add_argument("--check", action="store_true", help="show the result without saving it")
    check = a.parse_args().check
    if not DB.exists():
        sys.exit(f"File not found: {DB}")

    db = sqlite3.connect(DB)
    rows = read_frame(db)
    left_out = read_exclusions(rows)
    before = {r[0] for r in db.execute("SELECT village_id FROM sample")}
    flat = []
    for d in dict.fromkeys(r["district_id"] for r in rows):
        flat += draw([r for r in rows if r["district_id"] == d], read_random(db, d))
    total = {}
    for r in rows:
        if "p" in r:
            total[r["district_id"], r["listed"]] = total.get((r["district_id"], r["listed"]), 0) + r["size"]
    ids = {s["r"]["village_id"] for s in flat}

    print(f"{sum(bool(r['pop']) and not r.get('out') for r in rows)} of {len(rows)} villages can be drawn.")
    for e in left_out:
        print(f"  Left out: {e['v'] + ', ' if e['v'] else ''}{e['k']} ({len(e['ids'])} village{'s' if len(e['ids']) > 1 else ''}): {e['why']}")
    name = {r["village_id"]: f"{r['village']}, {r['subdistrict']}, {r['district']}" for r in rows}
    for word, group in (("Removed from the sample", before - ids), ("Added to the sample", ids - before)):
        for i in sorted(group):
            print(f"  {word}: {name[i]}")
    if ids == before:
        print("  The selected villages stay the same.")
    if check:
        print("Check only: nothing was saved.")
        return

    sample = [(s["r"]["village_id"], s["o"], s["t"], s["w"], s["m"], round(s["r"]["p"], 9), round(s["r"]["size"], 6), s["r"]["draws"],
               round(total[s["r"]["district_id"], s["r"]["listed"]], 6), s["b"]["village_id"]) for s in flat]
    out = [(e["line"], e["d"], e["k"], e["v"], e["why"], i) for e in left_out for i in e["ids"]]
    setting = [("villages_per_district", str(VILLAGES)), ("interviews_per_district", str(INTERVIEWS)), ("most_per_village", str(LIMIT))]
    # write only what changed, so that a plain render leaves the file as it is
    with db:
        for table, new in (("sample", sample), ("left_out", out)):
            if sorted(new) != sorted(db.execute(f"SELECT * FROM {table}")):
                db.execute(f"DELETE FROM {table}")
                db.executemany(f"INSERT INTO {table} VALUES ({','.join('?' * len(new[0]))})" if new else "SELECT 1", new)
        for k, v in setting:
            if db.execute("SELECT value FROM setting WHERE name = ?", (k,)).fetchone() != (v,):
                db.execute("INSERT OR REPLACE INTO setting VALUES (?, ?)", (k, v))
    with open(DIR / "selected_villages.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["district", "no", "subdistrict", "village", "village_id", "interviews", "women", "men", "selection_chance",
                    "on_agency_list", "latitude", "longitude", "backup_village", "backup_subdistrict", "backup_id"])
        for s in flat:
            r, b = s["r"], s["b"]
            w.writerow([r["district"], s["o"], r["subdistrict"], r["village"], r["village_id"], s["t"], s["w"], s["m"], f"{r['p']:.6f}",
                        "Yes" if r["listed"] else "No", r["latitude"], r["longitude"], b["village"], b["subdistrict"], b["village_id"]])
    print("Saved in the database. The website shows this sample when it is next rendered.")


if __name__ == "__main__":
    main()
