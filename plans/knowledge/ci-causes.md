# CI causes and prevention rules

This file records causes found in CI/tooling work and the rule that prevents
them from returning.

## Python helper hardening

| ID | Cause | Prevention rule | Check |
| --- | --- | --- | --- |
| PY-1 | Helper scripts trusted CLI and file input and let `argparse` or manual usage text, tracebacks, OS errors and raw subprocess output escape. Bad flags, missing files and corrupt data could print many lines, local paths or secrets. | Every helper CLI must print one plain `Error: ` line with a nonzero exit and never a traceback, usage dump, raw exception, local path or token. Use an overriding argument parser, controlled error messages and fixed failure details. | `tests/test_rbac.py`, `tests/test_play_breaks.py` adversarial error and secret-leak tests |
| PY-2 | Helper file readers and tree copiers accepted missing, empty, corrupt, wrong-type, oversized, symlinked or `..` paths without caps or schema checks. Malformed role data could also silently deny instead of reporting a fault. | Validate paths before reading (no `..`, no symlink components), refuse symlinks and special files in copied trees, cap bytes and file counts, validate JSON/UTF-8 and required schema, and fail loudly on malformed input. | Input-error, large-input, symlink/traversal and malformed-schema tests in both helper test files |
| PY-3 | Helper side files (such as a lock beside the input) or failed atomic writes could leave extra files in the input folder or hide a write failure. | Read-only commands must not write. Put locks in the system temp folder, keep atomic temp files beside the output only while replacing, clean them in `finally`, and verify the input folder contains only the expected output after both success and failure. | Write-confinement and failed-write tests in `tests/test_rbac.py` and `tests/test_play_breaks.py` |
| PY-4 | Helper output order and JSON key order were not checked, so dict or set ordering changes could alter saved files or logs, and repeated runs could differ. | Keep deterministic iteration order, preserve existing JSON key order, avoid echoing random temp paths in errors and assert byte-identical repeated output and key order in tests. | Determinism and key-order tests in both helper test files |
