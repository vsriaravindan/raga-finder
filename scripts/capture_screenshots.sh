#!/usr/bin/env bash
# Saves one emulator screenshot per RAGALENS_SHOT:<name> marker printed by the
# integration test. Run this in the background before `flutter test`, then
# `touch artifacts/.test-done` when the test ends to stop the loop.
#
#   bash scripts/capture_screenshots.sh [timeout-seconds]
set -u
out="artifacts/screenshots"
mkdir -p "$out"
done_file="artifacts/.test-done"
rm -f "$done_file"
timeout="${1:-1500}"
deadline=$(( $(date +%s) + timeout ))
seen=" "
while [ "$(date +%s)" -lt "$deadline" ]; do
  if [ -f "$done_file" ]; then break; fi
  names=$(adb logcat -d -t 400 -s flutter:I 2>/dev/null | grep -o 'RAGALENS_SHOT:[A-Za-z0-9._-]*' | sed 's/RAGALENS_SHOT://' | awk '!s[$0]++')
  for n in $names; do
    case "$seen" in *" $n "*) continue ;; esac
    seen="$seen$n "
    adb exec-out screencap -p > "$out/$n.png" 2>/dev/null || true
    echo "captured screenshot $n"
  done
  sleep 0.25
done
