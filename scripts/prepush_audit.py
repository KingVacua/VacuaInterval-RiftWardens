#!/usr/bin/env python3
"""VacuaInterval pre-push audit. Exit 1 = push blocked."""
import json, os, subprocess, sys, shutil
from pathlib import Path

ROOT = Path(subprocess.check_output(["git","rev-parse","--show-toplevel"], text=True).strip())
os.chdir(ROOT)
results = []
CI = os.environ.get("CI") == "true"

def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)

def record(name, ok, detail="", warn=False):
    results.append((name, "PASS" if ok else ("WARN" if warn else "FAIL"), detail))

def cfg():
    p = ROOT / ".prepush.json"
    return json.loads(p.read_text()) if p.exists() else {}

def detect(kind):
    c = cfg().get(kind)
    if c: return c
    if kind == "test" and ((ROOT/"tests").is_dir() or (ROOT/"pytest.ini").exists()):
        return "python -m pytest -q"
    if kind == "lint" and (ROOT/"pyproject.toml").exists():
        return "ruff check ."
    return None

st = run(["git","status","--porcelain"]).stdout.splitlines()
record("No unstaged changes", not [l for l in st if l[1] in "MD"], "; ".join(l for l in st if l[1] in "MD"))
record("No staged-but-uncommitted changes", not [l for l in st if l[0] in "MADRC"], "; ".join(l for l in st if l[0] in "MADRC"))
record("No untracked files", not [l for l in st if l.startswith("??")], "; ".join(l for l in st if l.startswith("??")), warn=True)

branch = run(["git","rev-parse","--abbrev-ref","HEAD"]).stdout.strip()
up = run(["git","rev-parse","--abbrev-ref","--symbolic-full-name","@{u}"])
upstream = up.stdout.strip() if up.returncode == 0 else None
remote = (upstream or "origin/"+branch).split("/")[0]
f = run(["git","fetch","--quiet",remote], timeout=60)
record("Fetched remote", f.returncode == 0, f.stderr.strip(), warn=True)

if upstream:
    behind, ahead = map(int, run(["git","rev-list","--left-right","--count",f"{upstream}...HEAD"]).stdout.split())
    record("Not behind remote", behind == 0, f"behind {behind}, ahead {ahead}: run git pull --rebase")
else:
    record("Upstream configured", False, f"new branch; push with -u {remote} {branch}", warn=True)

target = upstream or f"{remote}/{cfg().get('base','main')}"
if run(["git","rev-parse","--verify",target]).returncode == 0:
    mt = run(["git","merge-tree","--write-tree","--name-only","HEAD",target])
    if mt.returncode == 0: record(f"No merge conflicts vs {target}", True)
    elif mt.returncode == 1: record(f"No merge conflicts vs {target}", False, " ".join(mt.stdout.splitlines()[1:6]))
    else: record("Merge dry-run (needs Git 2.38+)", False, mt.stderr.strip()[:200], warn=True)

gd = Path(run(["git","rev-parse","--git-dir"]).stdout.strip())
record("No merge/rebase in progress", not any((gd/x).exists() for x in ("MERGE_HEAD","REBASE_HEAD","rebase-merge","rebase-apply")))
mk = run(["git","grep","-nIE",r"^(<<<<<<< |>>>>>>> )","--","."])
record("No conflict markers", mk.returncode != 0, mk.stdout[:300])

for kind, label in (("lint","Linter"),("test","Test suite")):
    cmd = detect(kind)
    if not cmd:
        record(label, False, "no command configured (skipped, not passed)", warn=not CI); continue
    if shutil.which(cmd.split()[0]) is None:
        record(label, False, f"{cmd.split()[0]} not installed (skipped, not passed)", warn=not CI); continue
    r = run(cmd, shell=True, timeout=cfg().get("timeout",600))
    record(f"{label}: {cmd}", r.returncode == 0, (r.stdout+r.stderr)[-400:])

icon = {"PASS":"[OK]  ","WARN":"[WARN]","FAIL":"[FAIL]"}
print("\n== VacuaInterval Pre-Push Audit ==")
for n,s,d in results:
    print(f"{icon[s]} {n}" + (f"\n        {d}" if d and s!="PASS" else ""))
failed = [r for r in results if r[1]=="FAIL"]
if failed and os.environ.get("SKIP_AUDIT") != "1":
    print(f"\nPush blocked: {len(failed)} failing check(s)."); sys.exit(1)
print("\nClear to push."); sys.exit(0)
