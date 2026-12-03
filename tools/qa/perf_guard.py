#!/usr/bin/env python3
"""QA step Q6 (docs/QA_PLAN.md): the performance guard, the perf twin of the tests.

Plays the late-game benchmark fight (`tools/sim/bench_cost.gd --late classic`,
CrazyGames build, 1280x720, fixed 60 fps: the identical fight every run) with
the ACCEPTED commit (tools/qa/perf_baseline.json, checked out in a git worktree)
and with the current code, on the same machine, alternating, and fails if
  - work counts (draw calls, canvas items, sprites, effects, fill) rise > 10%;
  - our code's ms (sim + view + HUD per frame) rises > 10% (and > 0.1 ms).
ms only means something next to the accepted commit measured on the same machine
in the same minute, which is why both are run here (CI runners differ ±20%).
Counts are machine-independent, so they are also checked against the file.

  python3 tools/qa/perf_guard.py              # compare (needs xvfb-run + Godot)
  python3 tools/qa/perf_guard.py --accept     # make the current commit the baseline
                                              # (+ a row in tools/qa/perf_history.csv)
  python3 tools/qa/perf_guard.py --web        # also the web builds in a 4x-throttled
                                              # Chromium (needs the web export templates)
Options: --rounds N (each side, default 4, ABBA order), --frames N (default 600), --base SHA.
Exit 1 on a regression. Writes a table to $GITHUB_STEP_SUMMARY when set.
"""
import argparse
import datetime
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASELINE = os.path.join(ROOT, "tools", "qa", "perf_baseline.json")
HISTORY = os.path.join(ROOT, "tools", "qa", "perf_history.csv")
WORK = os.path.join(ROOT, "build", "qa", "perf")
TOL = 0.10
MS_SLACK = 0.1  # ms: smaller rises are noise
COUNTS = ["draw_calls", "canvas_items", "sprites", "fx", "fill"]  # guarded counts
MS = ["sim", "view", "hud"]


def sh(cmd, cwd=ROOT, **kw):
    return subprocess.run(cmd, cwd=cwd, check=True, text=True, **kw)


def git(*a):
    return subprocess.run(["git", *a], cwd=ROOT, check=True, text=True, capture_output=True).stdout.strip()


def bench(path, out, frames):
    """One measured fight of the project at `path`; returns its JSON numbers."""
    cmd = ["xvfb-run", "-a", "godot", "--path", path, "--rendering-driver", "opengl3", "--resolution", "1280x720",
           "--fixed-fps", "60", "-s", "res://tools/sim/bench_cost.gd", "--",
           "--crazygames", "--late", "classic", "--frames", str(frames), "--json", out]
    if os.path.exists(out):
        os.remove(out)
    r = subprocess.run(cmd, cwd=path, text=True, capture_output=True, timeout=900)
    if not os.path.exists(out):
        sys.stdout.write(r.stdout[-3000:] + r.stderr[-3000:])
        sys.exit("bench failed in %s" % path)
    return json.load(open(out))


def worktree(sha):
    """The accepted commit, checked out and imported once (kept in build/qa/perf/base)."""
    d = os.path.join(WORK, "base")
    stamp = os.path.join(d, ".perf_sha")
    if os.path.exists(stamp) and open(stamp).read().strip() == sha:
        return d
    if os.path.exists(d):
        subprocess.run(["git", "worktree", "remove", "--force", d], cwd=ROOT)
        shutil.rmtree(d, ignore_errors=True)
    subprocess.run(["git", "worktree", "prune"], cwd=ROOT)
    try:
        git("cat-file", "-e", sha + "^{commit}")
    except subprocess.CalledProcessError:
        sh(["git", "fetch", "--quiet", "origin", sha])
    sh(["git", "worktree", "add", "--detach", "--quiet", d, sha])
    # Imported assets: start from this checkout's cache, then import what differs.
    if os.path.isdir(os.path.join(ROOT, ".godot")):
        shutil.copytree(os.path.join(ROOT, ".godot"), os.path.join(d, ".godot"), dirs_exist_ok=True)
    for _ in range(2):
        subprocess.run(["godot", "--headless", "--path", d, "--import"], cwd=d, capture_output=True, timeout=900)
    open(stamp, "w").write(sha)
    return d


def merge(runs):
    """Best (lowest) ms of the rounds: noise only ever adds time. Mean counts."""
    m = {"ms": {}, "count": {}}
    for k in MS:
        m["ms"][k] = min(r["ms"][k] for r in runs)
    m["ms"]["total"] = min(sum(r["ms"][k] for k in MS) for r in runs)
    for k in runs[0]["count"]:
        m["count"][k] = sum(r["count"][k] for r in runs) / len(runs)
    return m


def rise(new, old):
    return (new - old) / old if old > 0 else 0.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--accept", action="store_true")
    ap.add_argument("--web", action="store_true")
    ap.add_argument("--rounds", type=int, default=4)
    ap.add_argument("--frames", type=int, default=600)
    ap.add_argument("--base", default="")
    a = ap.parse_args()
    os.makedirs(WORK, exist_ok=True)
    open(os.path.join(WORK, ".gdignore"), "a").close()  # the base checkout must not join this project's scan
    sha = git("rev-parse", "--short=7", "HEAD")
    dirty = git("status", "--porcelain", "--untracked-files=no") != ""
    base_file = json.load(open(BASELINE)) if os.path.exists(BASELINE) else None

    if a.accept:
        runs = [bench(ROOT, os.path.join(WORK, "cur_%d.json" % i), a.frames) for i in range(a.rounds)]
        cur = merge(runs)
        if dirty:
            sys.exit("commit first: the baseline names a commit, and uncommitted changes are not in it")
        out = {"sha": sha, "accepted": datetime.date.today().isoformat(),
               "fight": "bench_cost --crazygames --late classic, 1280x720, fixed 60 fps, %d frames" % a.frames,
               "count": {k: round(v, 3) for k, v in cur["count"].items()},
               "ms_here": {k: round(v, 3) for k, v in cur["ms"].items()},
               "note": "ms_here is this machine's; the guard compares ms only against the base commit run on the same machine."}
        json.dump(out, open(BASELINE, "w"), indent=1)
        new = not os.path.exists(HISTORY)
        with open(HISTORY, "a") as f:
            if new:
                f.write("date,sha,sim_ms,view_ms,hud_ms,total_ms,draw_calls,canvas_items,sprites,fx,fill,sounds_per_s\n")
            c, m = cur["count"], cur["ms"]
            f.write("%s,%s,%.3f,%.3f,%.3f,%.3f,%.1f,%.0f,%.0f,%.1f,%.3f,%.1f\n" % (
                out["accepted"], sha, m["sim"], m["view"], m["hud"], m["total"], c["draw_calls"],
                c["canvas_items"], c["sprites"], c["fx"], c["fill"], c["sounds_per_s"]))
        print("PERF accepted %s: total %.2f ms, %.0f draw calls (tools/qa/perf_baseline.json, perf_history.csv)" % (
            sha, cur["ms"]["total"], cur["count"]["draw_calls"]))
        return 0

    base_sha = a.base or (base_file or {}).get("sha", "")
    if not base_sha:
        sys.exit("no baseline yet: run with --accept")
    print("PERF guard: %s%s vs accepted %s (%d round(s) each, %d frames)" % (sha, "+" if dirty else "", base_sha, a.rounds, a.frames))
    bdir = worktree(base_sha)
    bruns, cruns = [], []
    for i in range(a.rounds):  # ABBA: the first run of a pair tends to be slower, so swap who goes first
        order = [("base", bdir, bruns), ("cur", ROOT, cruns)]
        for name, path, runs in (order if i % 2 == 0 else order[::-1]):
            runs.append(bench(path, os.path.join(WORK, "%s_%d.json" % (name, i)), a.frames))
    base, cur = merge(bruns), merge(cruns)
    rows, fails = [], []
    for k in MS + ["total"]:
        b, c = base["ms"][k], cur["ms"][k]
        bad = k == "total" and rise(c, b) > TOL and c - b > MS_SLACK
        rows.append(("ms " + k, b, c, rise(c, b), bad))
        if bad:
            fails.append("our code's ms per frame rose %.0f%% (%.2f -> %.2f)" % (rise(c, b) * 100, b, c))
    for k in COUNTS:
        b, c = base["count"][k], cur["count"][k]
        bad = rise(c, b) > TOL
        f = base_file["count"].get(k) if base_file and base_file.get("sha") == base_sha else None
        if f is not None and rise(c, f) > TOL:
            bad = True
        rows.append((k, b, c, rise(c, b), bad))
        if bad:
            fails.append("%s rose %.0f%% (%.1f -> %.1f)" % (k, rise(c, b) * 100, b, c))
    for k in ["enemies", "bullets", "sounds_per_s"]:  # context, not guarded
        rows.append((k, base["count"][k], cur["count"][k], rise(cur["count"][k], base["count"][k]), False))

    web_rows = []
    if a.web:
        web_rows, wf = web(base_sha, bdir)
        fails += wf

    print("%-14s %10s %10s %8s" % ("", base_sha, sha + ("+" if dirty else ""), "change"))
    for name, b, c, r, bad in rows + web_rows:
        print("%-14s %10.2f %10.2f %+7.1f%%%s" % (name, b, c, r * 100, "  <-- FAIL" if bad else ""))
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write("### Performance guard (late-game fight, vs accepted %s)\n\n| | %s | %s | change |\n|---|---|---|---|\n" % (base_sha, base_sha, sha))
            for name, b, c, r, bad in rows + web_rows:
                f.write("| %s | %.2f | %.2f | %+.1f%%%s |\n" % (name, b, c, r * 100, " **FAIL**" if bad else ""))
            f.write("\n")
    if fails:
        print("PERF FAIL: " + "; ".join(fails))
        print("(if the cost is wanted, e.g. a new effect he asked for: run --accept after committing)")
        return 1
    print("PERF ok")
    return 0


def web(base_sha, bdir):
    """Both commits exported as the CrazyGames web build, measured alternately
    in a 4x CPU-throttled Chromium (tools/qa/web_perf.js)."""
    out = []
    for name, path in [("base", bdir), ("cur", ROOT)]:
        d = os.path.join(WORK, "web_" + name)
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
        subprocess.run(["godot", "--headless", "--path", path, "--export-release", "CrazyGames", os.path.join(d, "index.html")],
                       cwd=path, capture_output=True, timeout=900)
        if not os.path.exists(os.path.join(d, "index.wasm")):
            sys.exit("web export failed for %s (export templates installed?)" % name)
        out.append(d)
    env = dict(os.environ)
    env.setdefault("NODE_PATH", "/opt/node-tools/node_modules")
    r = subprocess.run(["node", os.path.join(ROOT, "tools", "qa", "web_perf.js"), out[0], out[1], "--json", os.path.join(WORK, "web.json")],
                       cwd=ROOT, env=env, text=True, capture_output=True, timeout=1800)
    sys.stdout.write(r.stdout)
    if r.returncode != 0 and not os.path.exists(os.path.join(WORK, "web.json")):
        sys.stdout.write(r.stderr[-2000:])
        return [], ["the web measurement failed"]
    res = json.load(open(os.path.join(WORK, "web.json")))
    rows, fails = [], []
    for k in ["sim", "view", "hud", "total", "dc"]:
        b, c = res["base"][k], res["cur"][k]
        bad = (k == "total" and rise(c, b) > TOL and c - b > MS_SLACK * 4) or (k == "dc" and rise(c, b) > TOL)
        rows.append(("web " + k, b, c, rise(c, b), bad))
        if bad:
            fails.append("web %s rose %.0f%% (%.2f -> %.2f)" % (k, rise(c, b) * 100, b, c))
    return rows, fails


if __name__ == "__main__":
    sys.exit(main())
