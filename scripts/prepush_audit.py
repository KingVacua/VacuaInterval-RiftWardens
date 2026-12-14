#!/usr/bin/env python3
"""VacuaInterval pre-push audit. Exit 1 = push blocked.

A check that cannot run is a FAIL, never a pass. Use SKIP_AUDIT=1 only when
you mean to bypass the gate, and say so when you push.
"""
import json
import os
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(
    subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        capture_output=True,
        check=True,
        text=True,
    ).stdout.strip()
)
os.chdir(ROOT)

results = []
CI = os.environ.get("CI") == "true"
PYTHON = sys.executable or shutil.which("python3") or "python3"


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, check=False, **kw)


def record(name, ok, detail="", warn=False):
    results.append((name, "PASS" if ok else ("WARN" if warn else "FAIL"), detail))


def cfg():
    p = ROOT / ".prepush.json"
    return json.loads(p.read_text()) if p.exists() else {}


def detect(kind):
    c = cfg().get(kind)
    if c:
        return c
    if kind == "test" and ((ROOT / "tests").is_dir() or (ROOT / "pytest.ini").exists()):
        return "python -m pytest -q"
    if kind == "lint" and (ROOT / "pyproject.toml").exists():
        return "ruff check ."
    return None


def resolve_command(cmd):
    """Turn a configured command string into an argv list.

    Returns (argv, error). `python` is mapped to the interpreter running this
    script, so a machine with only `python3` still runs the suite.
    """
    parts = shlex.split(cmd)
    if not parts:
        return None, "empty command"
    exe = parts[0]
    if exe in ("python", "python3") or exe.endswith("/python"):
        parts[0] = PYTHON
    found = shutil.which(parts[0])
    if found is None:
        # A venv's bin directory is not on PATH when this script is started
        # with the venv interpreter directly.
        local = Path(PYTHON).parent / Path(parts[0]).name
        found = str(local) if local.is_file() and os.access(local, os.X_OK) else None
    if found is None:
        return None, f"'{exe}' not installed (install it, or set SKIP_AUDIT=1 to bypass)"
    parts[0] = found
    return parts, None


st = run(["git", "status", "--porcelain"]).stdout.splitlines()
record(
    "No unstaged changes",
    not [ln for ln in st if ln[1:2] in "MD"],
    "; ".join(ln for ln in st if ln[1:2] in "MD"),
)
record(
    "No staged-but-uncommitted changes",
    not [ln for ln in st if ln[:1] in "MADRC"],
    "; ".join(ln for ln in st if ln[:1] in "MADRC"),
)
record(
    "No untracked files",
    not [ln for ln in st if ln.startswith("??")],
    "; ".join(ln for ln in st if ln.startswith("??")),
    warn=True,
)

branch = run(["git", "rev-parse", "--abbrev-ref", "HEAD"]).stdout.strip()
up = run(["git", "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"])
upstream = up.stdout.strip() if up.returncode == 0 else None
remote = (upstream or "origin/" + branch).split("/")[0]

# A push must not hang on a slow or missing network. In CI the refs are
# already fresh from checkout, so skip the fetch there.
if not CI:
    try:
        f = run(
            ["git", "fetch", "--quiet", "--no-tags", remote],
            timeout=15,
            env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
        )
        record(
            "Fetched remote",
            f.returncode == 0,
            (f.stderr.strip() or "fetch failed or timed out; compared with local refs"),
            warn=True,
        )
    except subprocess.TimeoutExpired:
        record("Fetched remote", False, "fetch timed out after 15s; compared with local refs", warn=True)

if upstream:
    counts = run(["git", "rev-list", "--left-right", "--count", f"{upstream}...HEAD"]).stdout.split()
    behind, ahead = (int(counts[0]), int(counts[1])) if len(counts) == 2 else (0, 0)
    record("Not behind remote", behind == 0, f"behind {behind}, ahead {ahead}: run git pull --rebase")
else:
    record("Upstream configured", False, f"new branch; push with -u {remote} {branch}", warn=True)

target = upstream or f"{remote}/{cfg().get('base', 'main')}"
if run(["git", "rev-parse", "--verify", target]).returncode == 0:
    mt = run(["git", "merge-tree", "--write-tree", "--name-only", "HEAD", target])
    if mt.returncode == 0:
        record(f"No merge conflicts vs {target}", True)
    elif mt.returncode == 1:
        record(f"No merge conflicts vs {target}", False, " ".join(mt.stdout.splitlines()[1:6]))
    else:
        record("Merge dry-run (needs Git 2.38+)", False, mt.stderr.strip()[:200], warn=True)

gd = Path(run(["git", "rev-parse", "--git-dir"]).stdout.strip())
record(
    "No merge/rebase in progress",
    not any((gd / x).exists() for x in ("MERGE_HEAD", "REBASE_HEAD", "rebase-merge", "rebase-apply")),
)

# git grep: 0 = found, 1 = not found, anything else = the check itself failed.
mk = run(["git", "grep", "-nIE", r"^(<<<<<<<|>>>>>>>)( |$)", "--", "."])
if mk.returncode == 1:
    record("No conflict markers", True)
elif mk.returncode == 0:
    record("No conflict markers", False, mk.stdout[:300])
else:
    record("No conflict markers", False, f"git grep failed: {mk.stderr.strip()[:200]}")

for kind, label in (("lint", "Linter"), ("test", "Test suite")):
    cmd = detect(kind)
    if not cmd:
        record(label, False, "no command configured (skipped, not passed)")
        continue
    argv, err = resolve_command(cmd)
    if err:
        record(f"{label}: {cmd}", False, err)
        continue
    try:
        r = run(argv, timeout=cfg().get("timeout", 600))
    except subprocess.TimeoutExpired:
        record(f"{label}: {cmd}", False, f"timed out after {cfg().get('timeout', 600)}s")
        continue
    record(f"{label}: {cmd}", r.returncode == 0, (r.stdout + r.stderr)[-400:])

icon = {"PASS": "[OK]  ", "WARN": "[WARN]", "FAIL": "[FAIL]"}
print("\n== VacuaInterval Pre-Push Audit ==")
for name, state, detail in results:
    print(f"{icon[state]} {name}" + (f"\n        {detail}" if detail and state != "PASS" else ""))
failed = [r for r in results if r[1] == "FAIL"]
print(f"\n{len(results) - len(failed)} passed, {len(failed)} failed, "
      f"{sum(1 for r in results if r[1] == 'WARN')} warning(s)")
if failed and os.environ.get("SKIP_AUDIT") != "1":
    print(f"\nPush blocked: {len(failed)} failing check(s).")
    sys.exit(1)
if failed:
    print("\nSKIP_AUDIT=1: push allowed with failing checks. This bypasses the gate.")
    sys.exit(0)
print("\nClear to push.")
sys.exit(0)
