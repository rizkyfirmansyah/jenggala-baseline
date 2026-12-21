"""
JENGGALA: LOAD THE TRAVEL TIMES INTO THE DATABASE

Reads village_accessibility.csv, travel_time_od.csv and the routes in village_accessibility.gpkg, all in
data/output and written by travel_time_offline.py, into data/jenggala.sqlite. quarto render runs this first, so new results appear on the website by themselves.
Without those files, the travel times already in the database are kept. No packages are needed.
"""
import csv
import math
import sqlite3
import struct
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DB, OUT = ROOT / "data" / "jenggala.sqlite", ROOT / "data" / "output"
COLS = ["village_id", "status", "nearest_town", "minutes", "road_km", "high_km", "medium_km", "low_km", "unrated_km", "off_road_m"]


def rows(path, cols):
    with open(path, encoding="utf-8-sig", newline="") as f:
        r = csv.DictReader(f)
        gone = [c for c in cols if c not in (r.fieldnames or [])]
        if gone:
            sys.exit(f"{path.name} has no column {', '.join(gone)}. Run travel_time_offline.py again.")
        text = ("village_id", "status", "nearest_town", "town")
        data = list(r)
    return data, [tuple((q[c] or None) if c in text else float(q[c]) if q[c] else None for c in cols) for q in data]


def read_lines(blob):
    """The lines in a GeoPackage geometry: a short header, then standard WKB."""
    at = 8 + {0: 0, 1: 32, 2: 48, 3: 48, 4: 64}[blob[3] >> 1 & 7]

    def one(at):
        e = "<" if blob[at] else ">"
        kind, n = struct.unpack_from(e + "II", blob, at + 1)
        at += 9
        if kind == 2:
            return [list(struct.iter_unpack(e + "dd", blob[at:at + 16 * n]))], at + 16 * n
        if kind != 5:
            raise ValueError("not a line")
        out = []
        for _ in range(n):
            part, at = one(at)
            out += part
        return out, at
    return one(at)[0]


def join(parts):
    """The route is stored as short pieces from the village back to the town. This puts them end to end."""
    if len(parts) == 1:
        return parts[0]
    line = list(parts[0]) if parts[0][-1] in (parts[1][0], parts[1][-1]) else parts[0][::-1]
    for p in parts[1:]:
        line += p[1:] if p[0] == line[-1] else p[::-1][1:]
    return line


def thin(line, tolerance=8):
    """Drops points that move the line by less than 8 metres."""
    kx, ky = 111320 * math.cos(math.radians(line[0][1])), 110600
    q = [(x * kx, y * ky) for x, y in line]
    keep, todo = {0, len(q) - 1}, [(0, len(q) - 1)]
    while todo:
        a, b = todo.pop()
        (x0, y0), (x1, y1) = q[a], q[b]
        dx, dy = x1 - x0, y1 - y0
        size, far, at = dx * dx + dy * dy, tolerance, None
        for i in range(a + 1, b):
            t = max(0, min(1, ((q[i][0] - x0) * dx + (q[i][1] - y0) * dy) / size)) if size else 0
            d = math.hypot(q[i][0] - x0 - t * dx, q[i][1] - y0 - t * dy)
            if d > far:
                far, at = d, i
        if at:
            keep.add(at)
            todo += [(a, at), (at, b)]
    return [line[i] for i in sorted(keep)]


def encode(line):
    """Google's encoded polyline format."""
    out, last = [], (0, 0)
    for x, y in line:
        now = (round(y * 1e5), round(x * 1e5))
        for v in (now[0] - last[0], now[1] - last[1]):
            v = ~(v << 1) if v < 0 else v << 1
            while v >= 32:
                out.append(chr((32 | v & 31) + 63))
                v >>= 5
            out.append(chr(v + 63))
        last = now
    return "".join(out)


def routes(path):
    g = sqlite3.connect(f"file:{path.as_posix()}?mode=ro", uri=True)
    col = g.execute("SELECT column_name FROM gpkg_geometry_columns WHERE table_name = 'routes'").fetchone()
    if not col:
        return []
    return [(v, t, encode(thin(join(read_lines(b))))) for v, t, b in g.execute(f'SELECT village_id, town, "{col[0]}" FROM routes')]


def main():
    if not DB.exists():
        sys.exit(f"File not found: {DB}")
    main_csv, od_csv, gpkg = OUT / "village_accessibility.csv", OUT / "travel_time_od.csv", OUT / "village_accessibility.gpkg"
    if not main_csv.exists():
        print("Travel times: no new results, keeping what the database has.")
        return
    db = sqlite3.connect(DB)
    raw, new = rows(main_csv, COLS)
    known = {r[0] for r in db.execute("SELECT village_id FROM village")}
    if len({r[0] for r in new}) != len(new) or not {r[0] for r in new} <= known:
        sys.exit("village_accessibility.csv has repeated or unknown village codes. Nothing was loaded.")
    want = {(r[0], r[2]) for r in new if (r[4] or 0) > 0} if gpkg.exists() else set()
    same_routes = want <= set(db.execute("SELECT village_id, town FROM travel_route"))
    if sorted(new) == sorted(db.execute(f"SELECT {','.join(COLS)} FROM travel_time")) and same_routes:
        print("Travel times: already up to date.")
        return
    with db:
        db.execute("DELETE FROM travel_time")
        db.executemany(f"INSERT INTO travel_time VALUES ({','.join('?' * len(COLS))})", new)
        if od_csv.exists():
            db.execute("DELETE FROM travel_time_town")
            db.executemany("INSERT INTO travel_time_town VALUES (?, ?, ?)", rows(od_csv, ["village_id", "town", "minutes"])[1])
        if gpkg.exists():
            db.execute("DELETE FROM travel_route")
            db.executemany("INSERT INTO travel_route VALUES (?, ?, ?)", routes(gpkg))
        day = raw[0].get("calculated_on") or date.fromtimestamp(main_csv.stat().st_mtime).isoformat()
        for k, v in (("travel_date", day), ("travel_speed_factor", raw[0].get("speed_factor") or None)):
            db.execute("INSERT OR REPLACE INTO setting VALUES (?, ?)", (k, v))
    n = sum(r[1] == "Connected" for r in new)
    drawn = db.execute("SELECT COUNT(*) FROM travel_route").fetchone()[0]
    print(f"Travel times: loaded {len(new)} villages, {n} with a road link, {drawn} routes for the map.")


if __name__ == "__main__":
    main()
