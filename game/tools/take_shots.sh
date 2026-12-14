#!/bin/sh
# Re-take the four pictures in game/shots/ that PLAYTEST.md shows.
#
# Needs:
#   godot       Godot 4.4 on PATH, or set GODOT=/path/to/godot-4.4
#   xvfb        a virtual display:     apt-get install -y xvfb
#   Mesa GL     software OpenGL:       apt-get install -y libgl1 libgl1-mesa-dri
#
# It is not part of CI on purpose: it needs a display and a real renderer, and
# the headless job cannot draw. Run it after a change to a chapter scene, then
# look at the four files it writes.

set -eu

here="$(cd "$(dirname "$0")/../.." && pwd)"
game="$here/game"
godot_bin="${GODOT:-godot}"
xvfb_log=""

command -v "$godot_bin" >/dev/null || {
	echo "take_shots: cannot find ${godot_bin}. Install Godot 4.4, or set GODOT=<path>." >&2
	exit 1
}
command -v Xvfb >/dev/null || {
	echo "take_shots: cannot find Xvfb. Install it with: apt-get install -y xvfb" >&2
	exit 1
}

if [ -z "${DISPLAY:-}" ]; then
	xvfb_log="$(mktemp)"
	Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >"$xvfb_log" 2>&1 &
	display_pid=$!
	trap 'kill "$display_pid" 2>/dev/null || true; rm -f "$xvfb_log"' EXIT
	export DISPLAY=:99
	sleep 2
fi

# No GPU here: draw with Mesa's software renderer.
export LIBGL_ALWAYS_SOFTWARE=1

if ! "$godot_bin" --path "$game" --rendering-driver opengl3 --resolution 1280x720 \
	--script res://tools/take_shots.gd; then
	echo "take_shots: Godot could not draw the pictures." >&2
	if [ -n "$xvfb_log" ]; then
		echo "take_shots: the virtual display said:" >&2
		cat "$xvfb_log" >&2
	fi
	exit 1
fi

echo "Pictures written to $game/shots:"
ls -l "$game/shots"
