#!/usr/bin/env bash
#
# install.sh — install the VacuaInterval pre-push audit gate
#
# One gate only: the tracked python gate at .githooks/pre-push, which runs
# scripts/prepush_audit.py (lint + tests + conflict/divergence checks).
#
# Usage:
#   ./install.sh            install the gate in this clone
#   ./install.sh audit      run the gate now (no push required)
#   ./install.sh status     show installation state
#   ./install.sh uninstall  remove the gate (keeps any previous hooksPath)
#
# To install the gate in every new clone, set:
#   git config --global init.templateDir <folder holding this repo's .githooks>
#
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
GATE="$HERE/.githooks/pre-push"

need_repo() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "error: not inside a git repository" >&2; exit 1; }
}

need_tools() {
  command -v python3 >/dev/null 2>&1 || { echo "error: python3 not found" >&2; exit 1; }
  command -v ruff >/dev/null 2>&1 || \
    echo "warning: ruff not installed; the gate will block the push until it is (pip install ruff pytest)" >&2
  command -v pytest >/dev/null 2>&1 || \
    echo "warning: pytest not installed; the gate will block the push until it is (pip install ruff pytest)" >&2
}

case "${1:-install}" in
  install)
    need_repo
    need_tools
    [ -f "$GATE" ] || { echo "error: $GATE not found" >&2; exit 1; }
    chmod +x "$GATE" "$HERE/scripts/prepush_audit.py"
    git config core.hooksPath .githooks
    echo "installed: core.hooksPath=.githooks"
    echo "gate:      .githooks/pre-push -> scripts/prepush_audit.py"
    echo "verify:    ./install.sh audit"
    ;;
  audit)
    need_repo
    [ -f "$GATE" ] || { echo "error: $GATE not found" >&2; exit 1; }
    exec python3 "$HERE/scripts/prepush_audit.py"
    ;;
  status)
    need_repo
    HP="$(git config --get core.hooksPath || true)"
    if [ "$HP" = ".githooks" ]; then
      echo "installed: core.hooksPath=.githooks"
    elif [ -n "$HP" ]; then
      echo "not installed: core.hooksPath=$HP (run ./install.sh to replace it)"
    else
      echo "not installed in this repository"
    fi
    ;;
  uninstall)
    need_repo
    git config --unset core.hooksPath || true
    echo "removed: core.hooksPath"
    echo "note: the shared bash hook in hooks/ is not used by this repo"
    ;;
  *)
    echo "usage: $0 [install|audit|status|uninstall]" >&2
    exit 2
    ;;
esac
