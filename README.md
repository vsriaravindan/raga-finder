# RagaLens

On-device Carnatic raga recognition, scales and diatonic chord discovery for Android.
Built from scratch with Flutter 3.50.2 / Dart 3.14.2. Works fully offline: no account, no ads,
no tracking, and no `INTERNET` permission in the Android manifest.

RagaLens is an original rebuild of the product idea behind **ChordNatic** (iOS, Carnatech.ai).
It is not affiliated with ChordNatic and contains none of its code or assets.

| | |
| --- | --- |
| Package | `app.ragalens.music` |
| Version | 1.0.0+1 |
| APK (release, universal) | `/home/ubuntu/projects/raga-lens-1.0.0-release.apk` |
| Unit / engine / widget tests | 61 passing (`flutter test test/`) |
| E2E | GitHub Actions, Android api 34 emulator — green run: [51827291767](https://github.com/vsriaravindan/raga-finder/actions/runs/51827291767) |
| Screenshots | `shots/goldens/` (widget-test renders) and `shots/e2e/` (25 real api 34 emulator captures) |

## What it does

- **Raga Finder AI** — listens through the microphone (16 kHz mono PCM), tracks the melody with a
  YIN pitch tracker, finds Sa, and runs a small on-device neural network that names the raga in
  real time. While listening it shows the current best raga's arohanam/avarohanam, the top three
  candidates with probabilities, and animated ripples. **Try a demo phrase** runs a synthesised
  Kalyani phrase through the exact same pipeline when you have no instrument at hand.
- **Analysis** — after a pass: the winning raga with confidence and detected Sa, a waveform coloured
  by "raga heard so far" with playback (play/pause, ±5 s), the top five raga probabilities, and
  arohanam/avarohanam usage charts over the 13 swarasthana columns (S, R1, R2/G1, R3/G2, G3, M1,
  M2, P, D1, D2/N1, D3/N2, N3, S'). One tap opens the raga with the detected key.
- **951 ragas** — 72 melakartas and 879 janyas/others, fully offline, with search that also matches
  alternate names (e.g. "Jujavanthi" finds Dwijavanthi, "Mechakalyani" finds Kalyani). A daily
  "Raga of the Day" comes from a curated list.
- **Raga detail** — arohana/avarohana lines with playback, key selector (12 keys), root tabs for
  every note of the scale, category filters (Triad, Suspended, Add, Sixth, Seventh, Ninth,
  Eleventh, Thirteenth) and the diatonic chord grid.
- **Diatonic chords** — 39 chord templates; a chord is offered on a root only when **every** chord
  tone belongs to the raga's scale. For Nalinakanthi in D on D that yields exactly 13 chords,
  including D, Dsus2, Dsus4, Dmaj7sus2, Dmaj7sus4, D(add9), Dsus4(add9), Dsus2(add11),
  Dmaj7(add11), Dmaj7, Dmaj9, Dmaj9sus4 and Dmaj11.
- **Voicings** — generated on the device:
  - *Guitar-family*: DFS search for playable shapes (chord tones only, root in the bass, ≤ 4-fret
    hand span, ≤ 4 fretted positions, played strings form one block, root/bass preferences), giving
    an `OPEN` shape when one exists plus distinct `PATTERN n` positions up the neck. Vertical chord
    diagrams with a thick nut, muted ×, open-note circles, coloured note dots and a ringed root.
  - *Piano*: root position plus inversions on a scrollable keyboard with degree + note labels
    (R, 3, 4, 5, b7, 7, 9, 11, 13 …).
  - Every voicing can be played back through the built-in synthesiser.
- **Scale map** — the raga's scale across frets 0–14 of the tuned instrument (low string at the
  bottom, root notes ringed, inlay markers) and across three octaves of keyboard, with a swara ↔
  note legend.
- **Tunings** — Guitar, Drop D, Half-step down, DADGAD, Open G, 7-string, 8-string, Bass (4) and
  Ukulele (4), plus a custom editor (3–8 strings, semitone steps, add bass strings) persisted on
  device.
- **Appearance** — warm ivory light theme and deep-ink dark theme (plus System) with Cormorant
  Garamond display type and Manrope interface type, both bundled (SIL OFL).

## On-device AI: how it works

```
mic / demo PCM16 16 kHz ──► YIN pitch tracker (64 ms frames, 16 ms hop)
                              │  voiced frames: f0 (Hz), confidence, RMS
                              ▼
        12 tonic candidates ──► features per tonic:
                              │  asc[13], desc[13], scale[12]  (confidence-weighted usage,
                              │  rising/falling frames attributed by local pitch slope)
                              ▼
        tonic finder (Sa share, phrase edges, lowest note) picks Sa
                              ▼
        MLP 152 → 192 → 128 → 200 (softmax)  → top-5 raga probabilities
                              ▼
        waveform envelope + "raga heard so far" markers every 1.6 s
```

- The model (`assets/data/model.json`, ~1.5 MB JSON, ~62k weights) is trained by
  `tools/train_raga_model.py` on synthetic phrase statistics derived from the raga scales:
  arohana/avarohana walks with held notes, skips, janta repeats, gamaka smear, anya swaras and
  noise. Features are the L1-normalised histograms, their peak-normalised views and two
  binarised presence views (152 inputs).
- Classes: 200 ragas with distinct arohana/avarohana signatures — all 72 melakartas plus
  well-known janyas (Kalyani, Nalinakanthi, Hamsanadam, Mohanam, Dwijavanthi, Kambhoji, Todi,
  Bhairavi, Abheri, …). The full list is `research/ai_ragas.json` and `classNames` in the model.
- Verified end to end on synthesised phrases (`test/engine_accuracy_test.dart`, 2026-12-25):
  **140/200 top-1, 186/200 top-3, 199/200 correct Sa**. Synthetic validation accuracy of the
  trainer is ~80% top-1 / 93.5% top-3 on its noisier validation split.
- Honest limitations: recognition uses which swaras are sung while ascending, descending and
  overall. Ragas that share a scale (a janya and its melakarta parent, e.g. Dwijavanthi and
  Harikambhoji) can be confused; the app always shows five candidates. Heavy percussion, drones
  or polyphonic mixes are outside what a monophonic pitch tracker can separate. It is an original
  classifier, not ChordNatic's "Raga-JEPA" model, and it has been validated on synthetic audio here,
  not on a labelled corpus of real recordings.

## About the reverse-engineering request

The request was to download ChordNatic, reverse engineer it with REA, review the code and rebuild
it for Android. What was actually possible, and what was not:

- **The iOS binary could not be obtained.** App Store binaries are FairPlay-encrypted; downloading
  one needs the account holder's Apple ID with 2FA (`ipatool`-style) and decrypting it needs a
  jailbroken or otherwise decrypt-capable device. None of that exists on this Linux host, and the
  developer publishes no source repository; `carna.tech` is a parked domain and the public privacy
  page is a single HTML page. **No iOS code was reviewed, and no REA session was opened on it.**
  (REA's MCP server and tools were available; there was simply no target artifact to point them at.)
- **What was reviewed instead** (all public):
  - App Store listing via the iTunes lookup API (`id=6759034181`): version 3.0.1, 431.7 MB,
    iOS 17+, "on-device AI identifies the raga in real time… 500+ ragas… voicings for guitar and
    piano… no account, no ads, free forever"; release notes mention a "RagaJEPA" model and up to
    200 recognised ragas.
  - Six full-resolution App Store screenshots and the app icon (the visual reference for the
    listening screen, analysis screen, raga detail, chord grid, fretboard/keyboard maps and
    light/dark themes).
  - The privacy policy (`privacy.carna.tech/chordnatic/privacy.html`): no collection, no
    analytics, no third-party services, all on device, onboarding flag in local preferences.
  - The developer's Reddit launch post as indexed by Google (Reddit itself returns 403 from this
    host): an I-JEPA-inspired "Raga-JEPA" model pretrained on 100K+ hours of Carnatic music,
    fine-tuned to predict arohanam, avarohanam and raga, compressed to run on device; an Android
    version was described as "in the works".
- **What was rebuilt from scratch**: everything in this repository — data pipeline, music-theory
  engine, voicing search, recogniser, UI, tests.

## Raga data

`assets/data/ragas.json` (951 ragas) is generated by `tools/build_ragas.py` from:

- Wikipedia, **"List of Janya ragas"** (CC BY-SA 4.0) — names, melakarta sections and scales for
  the full catalogue;
- **ragaexplorer-api** fixtures (`undramatized/ragaexplorer-api`, GitHub) — 72 melakarta + 212
  janya scales used to overlay/clean same-name entries and to cross-check;
- two hand-checked scales (Kambhoji, Kanada) where the public tables disagree, following the
  commonly cited forms; a few common-name overrides (Kalyani, Mayamalavagowla, Shankarabharanam,
  Todi, Dwijavanthi, Khamas).

Every scale is normalised to canonical swara tokens and validated (both lines contain Sa, upper Sa
only at the ends, at least one other swara). 23 malformed/duplicate Wikipedia rows are dropped and
listed in `research/ragas_report.txt`. Scales are community-maintained and vary between schools;
the app says so on the raga detail page.

Regenerate:

```bash
bash tools/fetch_sources.sh                                   # re-download Wikipedia + fixture tables
python3 tools/build_ragas.py                                  # writes assets/data/ragas.json + report
tools/.venv/bin/python tools/train_raga_model.py              # retrains 200-class model (~60 s)
tools/.venv/bin/python tools/make_icon.py                     # redraws the launcher icon
```

Python tooling uses `tools/.venv` (numpy, pillow); it is not needed to build the app.

## Real-data training on Saraga (research)

`training/` holds the scripts and Colab notebook used to train on real Carnatic recordings from
Saraga 1.5 Carnatic (CC BY-NC-SA 4.0 — any derived model is non-commercial):

- `training/fetch_saraga_partial.py` — fetches only the 5.14 GB needed from the 14.4 GB Zenodo zip
  (concert mix, pitch tracks, tonics, metadata; skips 9.1 GB of multitrack stems).
- `training/prepare_saraga.py` — indexes 249 tracks and maps raga names (diacritic-folded) to the
  RagaLens catalogue: 174 tracks, 91 ragas.
- `training/train_pitch_model.py` — 152-feature MLP experiments on concert-held-out splits.
- `training/train_audio_jepa.py` — I-JEPA-style self-supervised ViT on tonic-aligned spectrograms.
- `training/ragalens_colab.ipynb` (also `saraga_train_colab.ipynb`) — Colab T4 driver; results are
  packaged by `training/export_results.py`.

Headline numbers (details, caveats and negative result in
[`research/SARAGA-TRAINING.md`](research/SARAGA-TRAINING.md), raw metrics and models in
`research/saraga_results/`):

| model | Saraga test tracks top-1 | notes |
|---|---|---|
| shipped synthetic model | 11.8% | zero-shot |
| shipped model fine-tuned on Saraga | 41.2% | synthetic val drops 80.3% → 65.0%, not shipped |
| Saraga-only 91-class model | 36.7% | 55.0% on seen ragas |
| I-JEPA pretrained ViT vs from scratch | 0.0% vs 3.3% | both ≈ chance (91 classes) |

The shipped `assets/data/model.json` is unchanged.

## Project layout

```
lib/
  main.dart, app.dart            app bootstrap, providers, themes
  core/                          palette & typography, shared widgets, instrument painters
                                 (guitar diagram, fretboard map, piano keyboard)
  domain/                        swara, raga, chord catalogue, guitar & piano voicings, tuning, repository
  engine/                        FFT, YIN pitch tracker, features & tonic finder, model inference,
                                 session (streaming), demo synth, tone synth, WAV
  services/                      microphone + sound player boundaries
  state/                         AppSettings (persisted prefs), RecognitionController
  features/
    onboarding/ home/ raga_detail/ voicings/ scale_map/ tuning/ listen/ analysis/ about/
assets/
  data/ragas.json, model.json    bundled catalogue + 200-class model
  fonts/                         Cormorant Garamond + Manrope (+ OFL licences)
  icon/app_icon_1024.png
tool/golden/                     golden screenshot tests (not part of `test/`)
integration_test/                Android e2e flow (flutter test on the emulator)
test/                            60 unit / engine / controller / widget tests
tools/                           data builder, trainer, icon, fetch script, venv (git-ignored)
research/                        downloaded sources, AI class list, ragas_report.txt,
                                 SARAGA-TRAINING.md, saraga_results/
training/                        Saraga real-data training scripts + Colab notebook
docs/TESTING.md                  what each flow checks, how to add one
shots/goldens/                   rendered screenshots of every screen (light + dark)
shots/e2e/                       25 screenshots from the green api 34 emulator run
```

## Build, test, run

Toolchain on this machine (already installed):

```bash
export PATH="/home/ubuntu/flutter/bin:$PATH"
export ANDROID_HOME=/home/ubuntu/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
```

From `/home/ubuntu/projects/raga-finder`:

```bash
flutter pub get
flutter analyze                         # no issues
flutter test test/                      # 61 tests, ~45 s (includes the 200-raga accuracy guard)
flutter test --update-goldens tool/golden/goldens_test.dart   # re-render shots/goldens/*.png
flutter build apk --debug               # debug APK
flutter build apk --release             # release APK (debug-signed; no keystore is committed)
```

Run:

- **Device/emulator**: `flutter run` with an Android device attached, or install
  `build/app/outputs/flutter-apk/app-release.apk` (also copied to
  `/home/ubuntu/projects/raga-lens-1.0.0-release.apk`).
- **No device is attached to this machine**; the Android emulator flow runs in GitHub Actions
  (`.github/workflows/android-e2e.yml`), which builds the APK, boots api 34, runs
  `integration_test/app_flows_test.dart` with `flutter test`, saves each of the 25 checkpoints
  into `artifacts/screenshots/` (a tiny logcat bridge in `MainActivity` emits `SHOT:<name>`
  markers; `scripts/capture_screenshots.sh` turns them into `adb exec-out screencap` captures),
  pulls logcat and fails on any assertion or native crash.
  Green run on 2026-12-25 (commit `5d742e2`):
  https://github.com/vsriaravindan/raga-finder/actions/runs/51827291767 — the 25 real emulator
  screenshots are kept in `shots/e2e/` and were opened and checked (1080×2400, no crash lines).

The workflow runs on every push/PR and on demand:

```bash
gh workflow run android-e2e.yml
gh run watch
gh run download <run-id> -n e2e-artifacts -D /tmp/raga-e2e
```

## Screens (rendered from the real widgets, 393×852 @2x)

| | |
| --- | --- |
| `shots/goldens/01-onboarding-hear.png` Onboarding | `shots/goldens/04-home-light.png` Home |
| `shots/goldens/07-detail-nalinakanthi-light.png` Raga detail | `shots/goldens/08-detail-dwijavanthi-dark.png` Raga detail (dark) |
| `shots/goldens/10-voicings-d7sus4-guitar.png` Guitar voicings | `shots/goldens/11-voicings-d7sus4-piano.png` Piano voicings |
| `shots/goldens/12-scale-dwijavanthi-guitar.png` Fretboard map | `shots/goldens/13-scale-dwijavanthi-keyboard.png` Keyboard map |
| `shots/goldens/14-tuning.png` Tuning | `shots/goldens/17-listen-idle-light.png` Listen |
| `shots/goldens/21-listen-live-light.png` Listening, live | `shots/goldens/18-analysis-top-light.png` Analysis |
| `shots/goldens/19-analysis-charts-light.png` Usage charts | `shots/goldens/20-analysis-charts-dark.png` Analysis (dark) |
| `shots/goldens/16-about.png` About | `shots/goldens/15-raga-info.png` Raga info |

## Credits & licences

- Raga scales: Wikipedia contributors, *List of Janya ragas*, CC BY-SA 4.0; cross-checked with
  `undramatized/ragaexplorer-api` fixtures.
- Typefaces: **Cormorant Garamond** (Christian Thalmann) and **Manrope** (Mikhail Sharanda),
  SIL Open Font License 1.1 (licence texts bundled in `assets/fonts/`).
- App code, recogniser, model, voicings and UI: original work for this project.
