#!/bin/bash
# Records docs/media/macos-pill.gif: the real app window and status pill while a
# WAV file plays in place of the microphone (Debug builds only). Speech-to-text is
# Apple's on-device model; LLM replies come from tools/mock-ai (start it first).
#   tools/demo/record-macos-pill.sh path/to/Yapping-macOS.app speech.wav seconds
# Uses the saved shortcut ⌃⌥Space and only captures Yapping's own windows.
set -euo pipefail
app=$1 wav=$2 seconds=$3
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/windows.swift" <<'S'
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
for w in list where w["kCGWindowOwnerName"] as? String == "Yapping" {
    print(w["kCGWindowNumber"]!, w["kCGWindowLayer"]!, w["kCGWindowIsOnscreen"] ?? 0)
}
S
swiftc "$tmp/windows.swift" -o "$tmp/windows"
press() { osascript -e 'tell application "System Events" to key code 49 using {control down, option down}'; }

open -g --env YAPPING_AUDIO_FILE="$wav" "$app"
sleep 3
main=$("$tmp/windows" | awk '$2 == 0 {print $1; exit}')
pill=$("$tmp/windows" | awk '$2 == 25 {print $1; exit}')
capture() { # name, window id
  local i=0
  while [ ! -e "$tmp/stop" ]; do
    screencapture -x -o -l "$2" "$tmp/$1-$(perl -MTime::HiRes=time -e 'printf "%d", time*1000').png" 2>/dev/null || true
  done
}
capture main "$main" & capture pill "$pill" &
sleep 1; press; sleep "$seconds"; press; sleep 5.5
touch "$tmp/stop"; wait
pkill -f "$app/Contents/MacOS" || true

python3 - "$tmp" "$root/docs/media/macos-pill.gif" <<'P'
import glob, os, subprocess, sys
tmp, out = sys.argv[1:]
def shots(name):
    return sorted((int(f.rsplit("-", 1)[1][:-4]), f) for f in glob.glob(f"{tmp}/{name}-*.png"))
main, pill = shots("main"), shots("pill")
at = lambda frames, t: ([f for f in frames if f[0] <= t] or frames[:1])[-1][1]
start, end, n = max(main[0][0], pill[0][0]), min(main[-1][0], pill[-1][0]), 0
for t in range(start, end, 100):
    subprocess.run(["magick", "-size", "1000x760", "gradient:#dfe1fb-#b9bdf2",
        "(", at(main, t), "-resize", "860x", "-crop", "860x580+0+0", "+repage", ")", "-gravity", "north", "-geometry", "+0+36", "-composite",
        "(", at(pill, t), "-resize", "640x", ")", "-gravity", "south", "-geometry", "+0+6", "-composite",
        f"{tmp}/out-{n:04}.png"], check=True)
    n += 1
subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "10", "-i", f"{tmp}/out-%04d.png", "-vf",
    "scale=800:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle", out], check=True)
print(f"{out}: {n} frames, {len(pill)} pill captures")
P
