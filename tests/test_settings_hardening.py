"""Guards the player settings and controls hardening contracts.

These checks lock the file caps, backup recovery, named diagnostics, safe
limits and adversarial headless coverage so a later change cannot silently
weaken them.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SETTINGS = ROOT / "game" / "controls" / "game_settings.gd"
CONTROLS = ROOT / "game" / "controls" / "controls.gd"
OPTIONS_TEST = ROOT / "game" / "controls" / "options_selftest.gd"
CONTROLS_TEST = ROOT / "game" / "controls" / "controls_selftest.gd"
OPTIONS_DOC = ROOT / "docs" / "OPTIONS.md"
CONTROLS_DOC = ROOT / "docs" / "CONTROLS.md"
AUDIT = ROOT / "docs" / "audits" / "settings-hardening.md"


def test_settings_caps_backup_and_display_limits():
    text = SETTINGS.read_text(encoding="utf-8")
    for needed in (
        "const MAX_SAVE_BYTES := 65536",
        'const BACKUP_SUFFIX := ".bak"',
        'const TEMP_SUFFIX := ".tmp"',
        "const MIN_WINDOW_SIZE := Vector2i(960, 540)",
        "const MAX_WINDOW_SIZE := Vector2i(1920, 1080)",
        "var load_notes: Array = []",
        "var last_error := \"\"",
        "load_status = \"recovered\"",
        "func cli_error(args: Array) -> String",
        "Error: --reset-options takes no value.",
        "path + BACKUP_SUFFIX",
        "clampi(w, MIN_WINDOW_SIZE.x, MAX_WINDOW_SIZE.x)",
    ):
        assert needed in text, needed
    assert '"id": "view_zoom"' in text
    assert '"min": 0.75' in text
    assert '"max": 1.5' in text
    assert '"id": "interface_scale"' in text


def test_controls_caps_backup_and_conflict_cleanup():
    text = CONTROLS.read_text(encoding="utf-8")
    for needed in (
        "const MAX_SAVE_BYTES := 65536",
        "const MAX_BINDINGS_PER_DEVICE := 4",
        "const MAX_LOAD_ENTRIES := 64",
        'const BACKUP_SUFFIX := ".bak"',
        'const TEMP_SUFFIX := ".tmp"',
        "var load_notes: Array = []",
        "var last_error := \"\"",
        "func _apply_loaded_bindings(saved: Dictionary) -> void:",
        "func _resolve_loaded_conflicts() -> void:",
        "load_status = \"recovered\"",
        "path + BACKUP_SUFFIX",
        "return code > 0 and code <= MAX_KEY_CODE",
        "duplicate binding",
        "conflict with ",
    ):
        assert needed in text, needed


def test_adversarial_headless_checks_stay_present():
    options = OPTIONS_TEST.read_text(encoding="utf-8")
    controls = CONTROLS_TEST.read_text(encoding="utf-8")
    assert "_test_settings_hardening(fail)" in options
    assert "_test_controls_hardening(fail)" in controls
    for needed in (
        "MAX_SAVE_BYTES",
        "load_notes",
        "last_error",
        "recovered",
        "backup",
        "atomic",
        "MIN_WINDOW_SIZE",
        "MAX_WINDOW_SIZE",
        "cli_error",
    ):
        assert needed in options, needed
    for needed in (
        "MAX_SAVE_BYTES",
        "MAX_BINDINGS_PER_DEVICE",
        "load_notes",
        "last_error",
        "recovered",
        "backup",
        "atomic",
        "conflict",
        "duplicate",
        "_is_valid_binding",
    ):
        assert needed in controls, needed


def test_audit_and_manuals_record_the_guard_choices():
    audit = AUDIT.read_text(encoding="utf-8")
    for needed in (
        "64 KiB",
        "load_notes",
        "last_error",
        "recovered",
        "duplicate",
        "conflict",
        "960 x 540",
        "1920 x 1080",
        "0.75 to 1.5",
        "Error: --reset-options takes no value.",
        "OPTIONS OK",
        "CONTROLS OK",
    ):
        assert needed in audit, needed
    options_doc = OPTIONS_DOC.read_text(encoding="utf-8")
    for needed in (
        "backup",
        "load notes",
        "64 KiB",
        "load_notes",
        "Error: --reset-options takes no value.",
    ):
        assert needed in options_doc, needed
    controls_doc = CONTROLS_DOC.read_text(encoding="utf-8")
    for needed in (
        "backup",
        "load notes",
        "64 KiB",
        "duplicate",
        "conflict",
    ):
        assert needed in controls_doc, needed
