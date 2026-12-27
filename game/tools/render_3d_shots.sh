#!/bin/sh
# Render the real 3D world of Unacceptable Online to docs/screenshots/3d/.
#
# Needs:
#   godot       Godot 4.4 on PATH, or set GODOT=/path/to/godot-4.4
#   xvfb-run    a virtual display: apt-get install -y xvfb
#   Mesa GL     software OpenGL:  apt-get install -y libgl1-mesa-dri
#
# No editor and no screen are needed. The script removes the old target PNGs
# first, so a broken render cannot pass on stale pictures. It writes the fixed
# views, each under 500 KB, and game/tools/check_3d_screenshots.py checks they
# all exist.

set -eu

here="$(cd "$(dirname "$0")/../.." && pwd)"
game="$here/game"
out="$here/docs/screenshots/3d"
godot_bin="${GODOT:-godot}"
xvfb_log=""

command -v "$godot_bin" >/dev/null || {
	echo "render_3d_shots: cannot find ${godot_bin}. Install Godot 4.4, or set GODOT=<path>." >&2
	exit 1
}

mkdir -p "$out"
rm -f "$out/3d-world-default.png" "$out/3d-world-close.png" "$out/3d-world-far.png" "$out/3d-world-two-players.png"
rm -f "$out/3d-settings-controls.png" "$out/3d-settings-display.png" "$out/3d-manual.png"
rm -f "$out/3d-shore-arrival.png" "$out/3d-shore-stone-close.png" "$out/3d-shore-rest.png"
rm -f "$out/3d-shore-gate-closed.png" "$out/3d-shore-gate-open.png" "$out/3d-shore-stone-found.png"
rm -f "$out/3d-shore-back-to-town.png"
rm -f "$out/3d-forge-in-town.png" "$out/3d-forge-close.png" "$out/3d-forge-view-parts.png"
rm -f "$out/3d-forge-weapon-panel.png" "$out/3d-forge-traits.png" "$out/3d-forge-enhance.png"
rm -f "$out/3d-forge-harden.png" "$out/3d-forge-law-refusal.png"
rm -f "$out/3d-pet-house.png" "$out/3d-pet-panel.png" "$out/3d-pet-tame.png"
rm -f "$out/3d-pet-capture.png" "$out/3d-pet-capture-refusal.png"
rm -f "$out/3d-magic-hidden-mark.png" "$out/3d-magic-teacher.png" "$out/3d-magic-old-text.png"
rm -f "$out/3d-magic-light.png" "$out/3d-magic-panel.png"

# No GPU here: draw with Mesa's software renderer through the normal OpenGL
# renderer inside a virtual display.
export LIBGL_ALWAYS_SOFTWARE=1

if [ -n "${DISPLAY:-}" ]; then
	"$godot_bin" --path "$game" --rendering-driver opengl3 --resolution 1280x720 \
		--script res://tools/render_3d_shots.gd
elif command -v xvfb-run >/dev/null; then
	xvfb-run -a -s "-screen 0 1280x720x24" \
		"$godot_bin" --path "$game" --rendering-driver opengl3 --resolution 1280x720 \
		--script res://tools/render_3d_shots.gd
elif command -v Xvfb >/dev/null; then
	xvfb_log="$(mktemp)"
	Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >"$xvfb_log" 2>&1 &
	display_pid=$!
	trap 'kill "$display_pid" 2>/dev/null || true; rm -f "$xvfb_log"' EXIT
	export DISPLAY=:99
	sleep 2
	"$godot_bin" --path "$game" --rendering-driver opengl3 --resolution 1280x720 \
		--script res://tools/render_3d_shots.gd
else
	echo "render_3d_shots: cannot find xvfb-run or Xvfb. Install it with: apt-get install -y xvfb" >&2
	exit 1
fi

echo "3D screenshots written to $out:"
ls -l "$out"
