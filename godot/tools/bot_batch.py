#!/usr/bin/env python3
"""Parallel headless bot runs -> CSV + summary. Usage:
  python tools/bot_batch.py --map park,graveyard --bot skilled --seeds 1-12 [--players 1] [--jobs 6] [--out out.csv]
Godot path: env GODOT or the winget default. Run from the godot/ folder (or anywhere; it finds it)."""
import argparse, csv, os, re, subprocess, sys, statistics
from concurrent.futures import ThreadPoolExecutor

DEF = r"C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)

def seeds(s):
    out = []
    for part in s.split(","):
        if "-" in part:
            a, b = part.split("-"); out += list(range(int(a), int(b) + 1))
        else:
            out.append(int(part))
    return out

def kv(line):
    return dict(re.findall(r"(\w+)=(\[[^\]]*\]|\S+)", line))

def run(job):
    mp, mode, seed, players, extra = job
    cmd = [os.environ.get("GODOT", DEF), "--headless", "--path", PROJ, "--", "--bot=" + mode, "--seed=%d" % seed,
           "--map=" + mp, "--bot-players=%d" % players] + extra
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=1500).stdout
    except subprocess.TimeoutExpired:
        out = ""
    row = dict(map=mp, mode=mode, seed=seed, players=players, result="ERR", time_s=0, level=0, kills=0, boss_fight_s="",
               killer="", chests_elite="", chests_map="", chests_champ="", hp_low="", lost_by_min="", walked_per_min="", first_hit="", hp60="", hp120="", taken="")
    for line in out.splitlines():
        if line.startswith("BOT "):
            d = kv(line); m = re.match(r"(\d+):(\d+)", d.get("time", "0:0"))
            row.update(result=d.get("result"), time_s=int(m[1]) * 60 + int(m[2]), level=d.get("level"), kills=d.get("kills"),
                       boss_fight_s=d.get("boss_fight_s"), killer=d.get("killer"), hp_low=d.get("hp_low"))
        elif line.startswith("BOTHPM"):
            row["lost_by_min"] = kv(line).get("lost_by_min", "").replace(",", " ")
        elif line.startswith("BOTMOVE"):
            d = kv(line); row.update(walked_per_min=d.get("walked_per_min"), first_hit=d.get("first_hit"), hp60=d.get("hp60"), hp120=d.get("hp120"))
        elif line.startswith("BOTCHEST"):
            d = kv(line); row.update(chests_elite=d.get("elite"), chests_map=d.get("map"), chests_champ=d.get("champion"))
        elif line.startswith("BOTTAKEN"):
            row["taken"] = line.split(" ", 2)[2].replace(" ", ";") if line.count(" ") >= 2 else ""
        elif line.startswith("BOTLOG") and row["result"] == "ERR":
            pass
    # level at 10:00 from BOTLOG
    m = re.search(r"BOTLOG t=(?:600|599|601) level=(\d+)", out)
    row["level10"] = m[1] if m else ""
    if OUT:
        with open(OUT + ".rows", "a") as f:
            f.write(repr(row) + "\n")
    print("%s %s s%d p%d -> %s %d:%02d lvl %s killer %s" % (mp, mode, seed, players, row["result"], row["time_s"] // 60, row["time_s"] % 60, row["level"], row["killer"]), flush=True)
    return row

OUT = ""

def main():
    global OUT
    ap = argparse.ArgumentParser()
    ap.add_argument("--map", default="park"); ap.add_argument("--bot", default="skilled"); ap.add_argument("--seeds", default="1-12")
    ap.add_argument("--players", type=int, default=1); ap.add_argument("--jobs", type=int, default=6)
    ap.add_argument("--out", default=""); ap.add_argument("extra", nargs="*")
    a = ap.parse_args()
    OUT = a.out
    jobs = [(m, b, s, a.players, a.extra) for m in a.map.split(",") for b in a.bot.split(",") for s in seeds(a.seeds)]
    with ThreadPoolExecutor(min(a.jobs, 6)) as ex:
        rows = list(ex.map(run, jobs))
    if a.out:
        with open(a.out, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)
    # summary
    groups = {}
    for r in rows:
        groups.setdefault((r["map"], r["mode"], r["players"]), []).append(r)
    for k, g in groups.items():
        wins = sum(1 for r in g if r["result"] == "WIN")
        dead = sorted(r["time_s"] for r in g if r["result"] == "DEAD")
        print("SUMMARY %s: wins %d/%d  median_death %s  deaths_min %s" % (k, wins, len(g),
              "%d:%02d" % divmod(int(statistics.median(dead)), 60) if dead else "-", [round(t / 60, 1) for t in dead]))
        lost = [[float(x) for x in r["lost_by_min"].split()] for r in g if r["lost_by_min"]]
        if lost:
            n = max(len(l) for l in lost)
            print("  avg HP lost/min:", " ".join("%d:%d" % (i, sum(l[i] if i < len(l) else 0 for l in lost) / len(lost)) for i in range(n)))
        ce = [int(r["chests_elite"]) + int(r["chests_champ"] or 0) for r in g if r["chests_elite"] not in ("", None)]
        cm = [int(r["chests_map"]) for r in g if r["chests_map"] not in ("", None)]
        if ce:
            print("  chests/run (elite+champ, map): %.1f, %.1f   level10: %s" % (sum(ce) / len(ce), sum(cm) / len(cm), [r["level10"] for r in g]))
        kc = {}
        for r in g:
            if r["result"] == "DEAD": kc[r["killer"]] = kc.get(r["killer"], 0) + 1
        print("  killers:", kc)
main()
