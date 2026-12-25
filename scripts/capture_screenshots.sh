#!/usr/bin/env bash
# Saves one emulator screenshot per 'SHOT:<name>' logcat line written by the
# integration test (tag RAGALENS, see MainActivity's ragalens/e2e channel). Run this in the background before `flutter test`, then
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
  # No -t here: it would cut the last N lines of the whole busy emulator log
  # before tag filtering, and markers can scroll out between polls. The
  # RAGALENS tag filter keeps this output to our own ~25 lines.
  names=$(adb logcat -d -s RAGALENS:I 2>/dev/null | grep -o 'SHOT:[A-Za-z0-9._-]*' | sed 's/SHOT://' | awk '!s[$0]++')
  for n in $names; do
    case "$seen" in *" $n "*) continue ;; esac
    seen="$seen$n "
    adb exec-out screencap -p > "$out/$n.png" 2>/dev/null || true
    echo "$(date -u +%H:%M:%S) captured screenshot $n"
  done
  sleep 0.25
done
