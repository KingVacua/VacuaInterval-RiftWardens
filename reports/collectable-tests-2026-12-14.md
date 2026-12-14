# Tests that pytest would skip, 2026-12-14

Scan of every local checkout in `work/`. The scan parses each `test_*.py` with
`ast` and counts the test functions it defines: module-level `test_*` functions,
and `test_*` methods in every class. It compares that number with what
`pytest --collect-only -q` collects.

| repo | commit | defined | collected | skipped |
| --- | --- | --- | --- | --- |
| `riftwardens` | `a7fafdf` (before this PR) | 46 | 28 | **18** |
| `riftwardens` | this PR | 48 | 48 | 0 |
| `pre-push-audit` | `571a27b` | 40 | 40 | 0 |
| `vacua-site` | `571a27b` | 34 | 34 | 0 |
| `filters` | `571a27b` | 0 | 0 | no test files |
| `scan` | `571a27b` | 0 | 0 | no test files |
| `scratch` | `571a27b` | 0 | 0 | no test files |
| `shots` | `571a27b` | 0 | 0 | no test files |

## riftwardens — fixed in this PR

`tests/test_progression.py` held two plain classes, `TheRule` (7 tests) and
`TheRealPlan` (11 tests). pytest collects a plain class only when its name
starts with `Test`, so all 18 were skipped on every run. The suite showed
`28 passed`, and the two tests that were actually broken stayed invisible.

## pre-push-audit — nothing skipped, but for a fragile reason

The test files use suffix names: `DriftTest`, `ReaderTest`, `P1Test` … `P9Test`,
`OutputTest`. pytest collects them because each one subclasses
`unittest.TestCase` (directly or through `WorkflowTest(TestCase)`), and pytest
collects a TestCase whatever its name. The 40 defined tests and the 40 collected
tests match.

This is a hidden dependency, not a safe name. If a class there stopped
subclassing `TestCase`, its tests would vanish with no error. No change made
here.

## vacua-site — nothing skipped

34 defined, 34 collected. The names my first scan flagged in
`tests/test_app.py`, `test_canon.py`, `test_opt_in.py` and `test_postgres.py`
(`client`, `page`, `wire`, `database`, `read_rows` …) are fixtures and helpers,
not tests, so pytest is right to ignore them.

## The guard

`tests/test_collectable.py` in `riftwardens` now parses every `tests/test_*.py`
on each run. It fails, naming the file, when

- a class that is not a `unittest.TestCase` does not start with `Test`,
- a class has `__init__` (pytest skips such a class),
- a name starts with `test` but not `test_`, at class or module level.

Module-level helpers such as `open_chapters()` and `sample()` keep their names:
pytest never collects them, and a test file needs them.
