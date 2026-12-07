"""Summarise touch lab recordings and suggest ghost-touch filter values.

    python tools/touch_lab_report.py [folder]

folder defaults to the game's user folder: %APPDATA%/Godot/app_userdata/sitar/touch_lab
Writes touch_lab_report.csv in that folder (one row per recording) and prints:
  * per scenario: contact durations (5th / 50th / 95th percentile), most contacts at once
  * "doubles": pairs of contacts that start within 30 ms and 40 mm of each other
    (one finger reported twice, or a finger plus a ghost)
  * suggested values for the filter: ghost time, merge radius, resting time
"""
import csv
import json
import os
import sys
from pathlib import Path
from statistics import median

DOUBLE_MS, DOUBLE_MM = 30.0, 40.0


def percentile(values, p):
    if not values:
        return 0.0
    values = sorted(values)
    k = (len(values) - 1) * p / 100.0
    lo, hi = int(k), min(int(k) + 1, len(values) - 1)
    return values[lo] + (values[hi] - values[lo]) * (k - lo)


def read(path):
    header, events, summary = {}, [], {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            row = json.loads(line)
            if row.get("type") == "header":
                header = row
            elif row.get("type") == "summary":
                summary = row
            elif row.get("i") != 0:
                # Index 0 is Godot's copy of Windows' mouse click (emulate_touch_from_mouse),
                # recorded by touch lab versions before 2026-11-30; real frame ids are larger.
                events.append(row)
    return header, events, summary


def contacts(events):
    """Each finished contact: start time, duration, start position."""
    live, done = {}, []
    for e in events:
        if e["e"] == "d":
            live[e["i"]] = (e["t"], e["x"], e["y"])
        elif e["e"] == "u" and e["i"] in live:
            t0, x, y = live.pop(e["i"])
            done.append({"t": t0, "ms": e["t"] - t0, "x": x, "y": y})
    return done


def doubles(found):
    """Distances (mm) between contacts that started almost together, close by."""
    found = sorted(found, key=lambda c: c["t"])
    out = []
    for i, a in enumerate(found):
        for b in found[i + 1:]:
            if b["t"] - a["t"] > DOUBLE_MS:
                break
            d = ((a["x"] - b["x"]) ** 2 + (a["y"] - b["y"]) ** 2) ** 0.5
            if d < DOUBLE_MM:
                out.append(d)
    return out


def main():
    default = Path(os.environ.get("APPDATA", "~")).expanduser() / "Godot/app_userdata/sitar/touch_lab"
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else default
    files = sorted(folder.glob("*.jsonl"))
    if not files:
        raise SystemExit(f"No recordings in {folder}")

    rows, by_scenario = [], {}
    for path in files:
        header, events, summary = read(path)
        scenario = header.get("scenario", "?")
        found = contacts(events)
        rows.append({"file": path.name, "scenario": scenario, "note": header.get("note", ""),
                     "width_mm": header.get("width_mm"), **{k: v for k, v in summary.items() if k != "type"}})
        bucket = by_scenario.setdefault(scenario, {"ms": [], "most": 0, "doubles": [], "jitter": [], "hz": []})
        bucket["ms"] += [c["ms"] for c in found]
        bucket["most"] = max(bucket["most"], summary.get("max_simultaneous", 0))
        bucket["doubles"] += doubles(found)
        if summary.get("still_jitter_mm"):
            bucket["jitter"].append(summary["still_jitter_mm"])
        if summary.get("report_hz"):
            bucket["hz"].append(summary["report_hz"])

    out = folder / "touch_lab_report.csv"
    keys = list(dict.fromkeys(k for r in rows for k in r))
    with open(out, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=keys)
        writer.writeheader()
        writer.writerows(rows)

    print(f"{len(files)} recordings, table saved to {out}\n")
    print(f"{'scenario':<14}{'contacts':>9}{'p5 ms':>9}{'p50 ms':>9}{'p95 ms':>10}{'most':>6}{'doubles':>9}")
    for name, b in sorted(by_scenario.items()):
        print(f"{name:<14}{len(b['ms']):>9}{percentile(b['ms'], 5):>9.0f}{percentile(b['ms'], 50):>9.0f}"
              f"{percentile(b['ms'], 95):>10.0f}{b['most']:>6}{len(b['doubles']):>9}")

    print("\nSuggested filter values (check against the scenario rows above):")
    taps = by_scenario.get("finger_taps")
    if taps and taps["ms"]:
        shortest_real = percentile(taps["ms"], 2)
        print(f"  ghost time   : drop contacts shorter than {max(20.0, shortest_real * 0.6):.0f} ms "
              f"(real finger taps: 2nd percentile {shortest_real:.0f} ms)")
        if taps["doubles"]:
            print(f"  merge radius : {percentile(taps['doubles'], 95) + 3:.0f} mm "
                  f"(one finger seen twice: up to {max(taps['doubles']):.0f} mm apart)")
        else:
            print("  merge radius : no doubles seen in finger taps")
        if taps["hz"]:
            print(f"  report rate  : about {median(taps['hz']):.0f} Hz")
    else:
        print("  record 'Finger taps' first; it is the reference for real touches")
    palm = by_scenario.get("palm_rest")
    if palm and palm["ms"]:
        print(f"  resting hand : a palm shows as up to {palm['most']} contacts at once that flicker on and off "
              f"(median {percentile(palm['ms'], 50):.0f} ms each); detect it as a cluster, not by time alone")
    still = [j for b in by_scenario.values() for j in b["jitter"]]
    if still:
        print(f"  still jitter : {median(still):.1f} mm median; endpoint errors smaller than this are noise")
    for name in ("five_line", "five_arc", "five_edge"):
        b = by_scenario.get(name)
        if b:
            print(f"  {name:<12} : most contacts at once {b['most']} (5 expected; more = palm or ghosts)")


if __name__ == "__main__":
    main()
