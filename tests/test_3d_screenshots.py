"""Checks for the 3D world screenshots and their render workflow.

The render workflow must fail when it writes no screenshots, and the checked-in
pictures must be real PNG files under 500 KB so the repository page and any
feed stay light. The documents must point at the screenshot folder and say how
to drop in new models.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "docs" / "screenshots" / "3d"
CHECK = ROOT / "game" / "tools" / "check_3d_screenshots.py"
WORKFLOW = ROOT / ".github" / "workflows" / "render3d.yml"
WRAPPER = ROOT / "game" / "tools" / "render_3d_shots.sh"
RENDER = ROOT / "game" / "tools" / "render_3d_shots.gd"
PLAY_GUIDE = ROOT / "docs" / "PLAY-GUIDE.md"
ART_README = ROOT / "game" / "art3d" / "README.md"
SHOT_NAMES = [
    "3d-world-default.png",
    "3d-world-close.png",
    "3d-world-far.png",
    "3d-world-two-players.png",
    "3d-town-square-low.png",
    "3d-town-street-side.png",
    "3d-town-rooftops-high.png",
    "3d-town-two-players-street.png",
    "3d-town-night.png",
    "3d-town-wall-corner.png",
    "3d-town-prompt-square.png",
    "3d-town-interior.png",
    "3d-town-training-yard.png",
    "3d-town-training-combat-log.png",
    "3d-town-skills-panel.png",
    "3d-settings-controls.png",
    "3d-settings-display.png",
    "3d-manual.png",
    "3d-shore-arrival.png",
    "3d-shore-stone-close.png",
    "3d-shore-rest.png",
    "3d-shore-gate-closed.png",
    "3d-shore-gate-open.png",
    "3d-shore-stone-found.png",
    "3d-shore-back-to-town.png",
    "3d-forge-in-town.png",
    "3d-forge-close.png",
    "3d-forge-view-parts.png",
    "3d-forge-weapon-panel.png",
    "3d-forge-traits.png",
    "3d-forge-enhance.png",
    "3d-forge-harden.png",
    "3d-forge-law-refusal.png",
    "3d-pet-house.png",
    "3d-pet-panel.png",
    "3d-pet-tame.png",
    "3d-pet-capture.png",
    "3d-pet-capture-refusal.png",
    "3d-magic-hidden-mark.png",
    "3d-magic-teacher.png",
    "3d-magic-old-text.png",
    "3d-magic-light.png",
    "3d-magic-panel.png",
]
PNG = b"\x89PNG\r\n\x1a\n"


class TestShots:
    def test_all_pictures_are_real_and_small(self):
        for name in SHOT_NAMES:
            path = SHOTS / name
            assert path.is_file(), name
            data = path.read_bytes()
            assert data[:8] == PNG, name
            assert data[12:16] == b"IHDR", name
            assert 4096 < len(data) < 500 * 1024, (name, len(data))

    def test_the_checker_passes_on_the_repo_pictures(self):
        result = subprocess.run(
            [sys.executable, str(CHECK), str(SHOTS)],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        assert result.returncode == 0, result.stderr
        assert "SHOTS CHECK OK" in result.stdout

    def test_the_checker_fails_on_an_empty_folder(self, tmp_path):
        result = subprocess.run(
            [sys.executable, str(CHECK), str(tmp_path)],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        assert result.returncode != 0
        assert "screenshot is missing" in result.stderr

    def test_the_checker_fails_on_a_missing_folder(self, tmp_path):
        result = subprocess.run(
            [sys.executable, str(CHECK), str(tmp_path / "absent")],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        assert result.returncode != 0
        assert "folder is missing" in result.stderr

    def test_the_checker_fails_on_an_oversized_picture(self, tmp_path):
        for name in SHOT_NAMES:
            (tmp_path / name).write_bytes(PNG + b"0" * (500 * 1024))
        result = subprocess.run(
            [sys.executable, str(CHECK), str(tmp_path)],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        assert result.returncode != 0
        assert "over 500 KB" in result.stderr


class TestCaptionsAndDocs:
    def test_the_caption_file_names_each_shot_and_its_camera_numbers(self):
        text = (SHOTS / "README.md").read_text(encoding="utf-8")
        for name in SHOT_NAMES:
            assert name in text, name
            assert f"({name})" in text, name
        for phrase in [
            "Camera distance: 12 m",
            "Camera distance: 6 m",
            "Camera distance: 20 m",
            "Camera distance: 11 m",
            "Camera distance: 8 m",
            "Camera distance: 5.5 m",
            "Camera pitch: 25 degrees",
            "Camera pitch: 14 degrees",
            "Camera pitch: 36 degrees",
            "Camera pitch: 22 degrees",
            "Camera pitch: 8 degrees",
            "Camera pitch: 18 degrees",
            "Camera pitch: 55 degrees",
            "Camera pitch: 20 degrees",
            "Camera pitch: 12 degrees",
            "Camera yaw: 75 degrees",
            "Camera yaw: 38 degrees",
            "Camera yaw: -20 degrees",
            "Camera yaw: -30 degrees",
            "Camera yaw: 170 degrees",
            "Camera pitch: 24 degrees",
            "Camera pitch: 16 degrees",
            "Town lighting: Night",
            "Town lighting: Day",
            "Town lighting: Dusk",
            "Camera pitch: 30 degrees",
            "Camera yaw: -28 degrees",
            "Camera yaw: -35 degrees",
            "Camera yaw: -22 degrees",
            "75 degrees",
            "60 by 60 metre",
        ]:
            assert phrase in text, phrase

    def test_the_docs_point_at_the_folder_and_the_drop_in_rule(self):
        for path in [PLAY_GUIDE, ART_README]:
            text = path.read_text(encoding="utf-8")
            assert "## See the 3D world" in text, path
            assert "docs/screenshots/3d/" in text, path
            assert "game/art3d/models/" in text, path
            assert "next render shows them" in text, path
            assert "night option" in text.lower(), path
            for name in SHOT_NAMES:
                assert name in text, (path, name)


class TestRenderWorkflow:
    def test_the_workflow_renders_checks_and_uploads_the_pictures(self):
        text = WORKFLOW.read_text(encoding="utf-8")
        assert "push:" in text
        assert "branches: [main]" in text
        assert "render3d" in text
        assert "render_3d_shots.sh" in text
        assert "check_3d_screenshots.py" in text
        assert "actions/upload-artifact@" in text
        assert "path: docs/screenshots/3d" in text
        assert "if-no-files-found: error" in text
        assert "docs/screenshots/3d/*.png" in text or "ls docs/screenshots/3d" in text

    def test_the_render_uses_a_virtual_display_and_the_normal_renderer(self):
        wrapper = WRAPPER.read_text(encoding="utf-8")
        assert "xvfb-run" in wrapper
        assert "--rendering-driver opengl3" in wrapper
        assert "--script res://tools/render_3d_shots.gd" in wrapper
        assert "--headless" not in wrapper
        render = RENDER.read_text(encoding="utf-8")
        assert "apply_server_view" in render
        assert "save_png" in render
        assert "3D SHOTS OK" in render
        for name in SHOT_NAMES:
            assert name[:-4] in render, name
