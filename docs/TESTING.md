# Testing RagaLens

Everything below runs on the studio's GitHub Actions rig
(`.github/workflows/android-e2e.yml`); nothing stays running after a job.

## Jobs

| Job | What it runs | Time |
| --- | --- | --- |
| `unit` | `flutter analyze` + `flutter test test/` (61 tests) | ~2 min |
| `e2e` | debug APK build, KVM emulator (api 34, pixel_6, x86_64), `flutter test integration_test/… -d emulator-5554`, host-side `adb screencap` watcher for screenshots, logcat | ~10–15 min |

## Local commands

```bash
export PATH="/home/ubuntu/flutter/bin:$PATH"
export ANDROID_HOME=/home/ubuntu/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64

flutter pub get
flutter analyze
flutter test test/                      # 61 unit / engine / controller / widget tests
flutter build apk --debug
flutter build apk --release
```

Golden screenshots (real fonts, 393×852 logical @2x) are regenerated with:

```bash
flutter test --update-goldens tool/golden/goldens_test.dart   # writes shots/goldens/*.png
```

They live outside `test/` on purpose: the `unit` job must not depend on
pixel-exact rendering, and the goldens are reviewed by opening the images.

## Unit tests (`test/`)

| File | Covers |
| --- | --- |
| `domain_test.dart` | swaras, both Sa positions, 951-raga data integrity + spot-checked scales, search & aliases, Raga of the Day, chord catalogue rules (only raga-scale tones), Nalinakanthi/Kalyani chord sets, guitar voicings (root in bass, ≤ 4 frets span, ≤ 4 fretted positions, contiguous played strings, every tuning incl. 7/8-string, bass, ukulele), piano voicings/inversions, tunings, pitch colours |
| `engine_test.dart` | FFT round trip, autocorrelation lag, YIN pitch tracking 82–880 Hz, silence rejection, demo synth, model shape (152→…→200) & softmax, Kalyani recognition in five keys, clean recognition of Nalinakanthi/Hamsanadam/Mohanam/Todi/Bhairavi, silence/short blip rejection, 30 s cap, 13-column directional features, chunked input, WAV header, ToneSynth |
| `engine_accuracy_test.dart` | synthesises all 200 model ragas in varying keys and pushes them through the real pipeline; guards top-1 ≥ 132/200, top-3 ≥ 178/200, tonic ≥ 190/200 (currently 140 / 186 / 199) |
| `recognition_controller_test.dart` | demo & microphone paths with a fake mic, live snapshots, auto-stop at 30 s, denied permission, stream error, silent audio error, reset/cancel |
| `widget_test.dart` | onboarding (next/skip/persist), home + search + aliases + empty state, detail (key picker, root tabs, category filters, empty category, info sheet), voicings (guitar → piano, 7-string preset, custom tuning add/edit/apply/reset), scale map (fretboard/keyboard/tuning), full listen → demo → analysis → open raga → listen again flow, theme persistence, about sheet + replay intro, Raga of the Day card, Listen-screen overflow regression on small/short viewports (360×560 and 360×380 with live results) |

## End-to-end flow (`integration_test/app_flows_test.dart`)

Run by `e2e` via `flutter test integration_test/app_flows_test.dart -d emulator-5554` (up to three attempts
on a tool timeout, see above). Each checkpoint
calls the tiny log bridge in `MainActivity` (`ragalens/e2e` → `Log.i("RAGALENS", "SHOT:<name>")`)
and holds the frame for ~1.7 s; the background script `scripts/capture_screenshots.sh` polls
`adb logcat -d -s RAGALENS:I` (tag-filtered, no line limit, so markers cannot scroll out) and
saves `adb exec-out screencap -p` to
`artifacts/screenshots/<name>.png`. (Plain `print()` from a test is buffered by integration_test
until the test ends, so it cannot drive live screenshots.)
The job fails on a test assertion, a non-zero `flutter test` exit, or a native crash line in logcat.

> `flutter drive` is not used: on the api 34 image its VM-service handshake dies with
> `[Sentinel kind: Collected] from resume()` before the first test runs. The flow is run with
> `flutter test … -d emulator-5554` instead (the same way the studio's other Flutter apps do it).
>
> **Robustness on hosted runners:** the Flutter tool occasionally stalls while connecting to the
> test isolate on the emulator (nothing is printed and the test never starts). The step therefore
> tries up to **3 attempts**; each attempt clears logcat, restarts the screenshot watcher and runs
> `timeout -k 10 330 flutter test …` with output appended to `artifacts/integration-test.txt`.
> Only a timeout (exit 124/137) is retried — an assertion failure or a crash exits immediately.
> After the loop the job always dumps `artifacts/activity.txt`, `artifacts/final-screen.png`,
> `artifacts/logcat.txt` and the last 50 log lines, then fails if the last exit code was non-zero
> or logcat contains a native crash line. A green run shows `=== attempt 1 exit=0 ... ===`.

**Green run (2026-12-25):** https://github.com/vsriaravindan/raga-finder/actions/runs/51827291767 —
all 25 screenshots were saved and reviewed; 1080×2400, no crash lines in logcat. A copy of the
25 emulator screenshots is in `shots/e2e/`.

Checkpoints (25 screenshots, numbered 01–25):

1. `01`–`03` onboarding slides → Home
2. `04`–`05` Home (Raga of the Day, 951-raga list) and search
3. `06`–`10` Nalinakanthi detail: 13 chords, Suspended filter, empty Sixth state, key picker, key C
4. `11`–`12` Dwijavanthi → D7sus4 voicings: guitar (OPEN + patterns), piano (root position + inversions)
5. `13`–`15` scale map on fretboard and 3-octave keyboard, tuning screen with 7-string selection
6. `16` raga info sheet (Mohanam)
7. `17`–`22` Listen idle → real on-device demo recognition → analysis (top, probabilities + charts, dark), open recognised raga → back → listen again
8. `23`–`25` About sheet (light/dark), persisted preferences, Home

Artifacts uploaded always: `artifacts/screenshots/*.png`, `artifacts/integration-test.txt`,
`artifacts/final-screen.png`, `artifacts/logcat.txt`.

## Adding a flow

1. Add a `testWidgets` block to `integration_test/app_flows_test.dart` (boot the app with
   `MemorySettingsStore`, `_IdleMic`, `SilentSoundPlayer` and the fixed clock, as in the existing one).
2. Take a screenshot at each checkpoint with `await shot('<nn-name>')` (a `SHOT:` logcat marker plus a
   1.7 s hold) and remember the Android view is 412×915 logical on a Pixel 6.
3. `await tester.ensureVisible(...)` / `scrollUntilVisible` before tapping anything below the fold.
4. Never `pumpAndSettle()` while the Listen screen is the current route: its ripple repeats forever.
   Pump fixed durations instead.
