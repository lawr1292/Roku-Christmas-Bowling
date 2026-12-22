#!/usr/bin/env python3
"""Runs the tests off the Roku, with the `brs` BrightScript interpreter
(npm install -g brs, or have it reachable through npx).

  python3 tests/run_tests.py            whole-game simulations (the everyday check)
  python3 tests/run_tests.py --rules    the detailed rule checks instead (tests/rules/),
                                        only when asked for

The simulations play full games with the real game code, so they need the
assets built first (python3 tools/build.py --exe elfbowl.exe).
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GAME = os.path.join(ROOT, "roku", "components", "game")
RULES = os.path.join(HERE, "rules")

RULE_TESTS = [
    ("scoring", ["Scoring.brs"], "scoring_test.brs"),
    ("aim, knock-down, ball", ["Throw.brs"], "throw_test.brs"),
    ("gag roles, scares, falls", ["Throw.brs", "Gags.brs"], "gags_test.brs"),
]


def brs_command():
    if shutil.which("brs"):
        return ["brs"]
    if shutil.which("npx"):
        return ["npx", "--yes", "brs"]
    sys.exit("brs not found: npm install -g brs")


def run(cmd, cwd, timeout):
    out = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    text = out.stdout + out.stderr
    ok = out.returncode == 0 and "ALL TESTS PASSED" in text
    return ok, text


def rule_tests(brs):
    ok_all = True
    for name, sources, test in RULE_TESTS:
        files = [os.path.join(GAME, s) for s in sources] + [test]
        ok, text = run(brs + files, RULES, 300)
        lines = [l for l in text.splitlines() if l.startswith("FAIL") or "passed:" in l]
        print("%-28s %s  %s" % (name, "ok  " if ok else "FAIL", " | ".join(lines)))
        if not ok:
            print(text)
        ok_all = ok_all and ok
    return ok_all


def simulations(brs):
    if not os.path.exists(os.path.join(ROOT, "roku", "assets.json")):
        print("simulations: skipped - build the assets first (tools/build.py --exe elfbowl.exe)")
        return False
    tmp = tempfile.mkdtemp(prefix="elfbowl-sim-")
    try:
        app = os.path.join(tmp, "app")
        shutil.copytree(os.path.join(ROOT, "roku"), app)
        for f in ("TestScene.xml", "TestScene.brs"):
            shutil.copy(os.path.join(HERE, "sim", f), os.path.join(app, "components", "game", f))
        src = os.path.join(app, "source")
        for f in os.listdir(src):
            os.remove(os.path.join(src, f))
        shutil.copy(os.path.join(HERE, "sim", "main.brs"), src)
        print("whole-game simulations (a few minutes)...")
        ok, text = run(brs + ["--root", app, os.path.join(src, "main.brs")], app, 3600)
        for l in text.splitlines():
            if l.startswith("FAIL") or "passed:" in l:
                print("  " + l)
        if not ok and "passed:" not in text:
            print(text[-3000:])
        print("simulations                  %s" % ("ok" if ok else "FAIL"))
        return ok
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rules", action="store_true", help="run the detailed rule checks instead")
    args = ap.parse_args()
    brs = brs_command()
    if args.rules:
        ok = rule_tests(brs)
    else:
        ok = simulations(brs)
    print("ALL TESTS PASSED" if ok else "TESTS FAILED")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
