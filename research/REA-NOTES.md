# Reverse-engineering notes — ChordNatic → RagaLens

Date: 2026-12-25. Target: ChordNatic for iOS, App Store id `6759034181`
(https://apps.apple.com/us/app/chordnatic/id6759034181), developer Vijaya Ganesh Mohan /
Carnatech.ai. Request: download the app, reverse engineer it with REA, review the code, rebuild it
from scratch for Android.

## 1. What was requested vs. what the binary allows

| Step | Result |
| --- | --- |
| Download the iOS app | **Not possible on this host.** App Store downloads require an Apple ID with 2FA and return FairPlay-encrypted IPAs; decryption requires a jailbroken/decrypt-capable device. No `ipatool`/Apple ID/Apple device exists here. |
| Find source or a public build | **None.** No GitHub repo for ChordNatic or RagaJEPA (GitHub search: 0 results). `carna.tech` is a Porkbun "Coming Soon" parking page; `privacy.carna.tech` is a GitHub Pages host with only `chordnatic/privacy.html`. A Google search surfaced no Android build; the Reddit launch thread says Android is "in the works". |
| Open an REA session on the binary | **Not started.** REA MCP tools (`inspect_*`, `open_binary`, etc.) were reachable, but there was no artifact to bind to a provider. Nothing from REA is claimed about ChordNatic's code. |
| Read the shipped behaviour | Done through public evidence only (below). |

This is reported plainly rather than pretending an REA pass happened.

## 2. Public evidence reviewed

1. **iTunes lookup API** — `https://itunes.apple.com/lookup?id=6759034181&country=us`
   (saved in `research/sources/`? no — quote below):
   - bundle id `ai.CarnaTech.ChordNatic`, version 3.0.1 (2026-06-01), first release 2026-02-20,
     iOS 17.0+, 431,655,936 bytes, Facebook-free, 5 ratings (5.0), Music / Education, English.
   - Description: "Its on-device AI identifies the raga in real time, then shows you which Western
     chords fit over it, with voicings for guitar and piano. Nothing leaves your phone… browse
     manually. Pick from 500+ ragas, see the scale laid out, and explore matching chords… No
     account needed. No ads. Free forever."
   - Release notes 3.0.1: "New improved RagaJEPA model architecture trained with 10x more data.
     Instantly Recognize up to 200 Ragas."
2. **Six App Store screenshots** at 1284×2778 (`research/screenshots/shot_1..6.jpg`):
   - Listening screen: "Listening.. / Tap for analysis", centred wordmark ("Chord" ink, "Natic"
     gold), AROHANAM column left, AVAROHANAM column right, concentric ripple rings, centre
     waveform button, result at the bottom "Dwijavanthi 54% / Kedaragowla 10% / Yadukulakambhoji 6%".
   - Analysis screen: waveform card with coloured segments labelled by raga ("Kalyani"), playback
     controls 0:19 / 0:44, "RAGA PROBABILITIES" bars (Kalyani, Saranga, Sankarabharanam,
     Hamirkalyani, Dharmavathi), AROHANAM and AVAROHANAM bar charts over 13 columns
     (S R1 R2/G1 R3/G2 G3 M1 M2 P D1 D2/N1 D3/N2 N3 S'), sun icon for light/dark.
   - Raga detail (light): "Nalinakanthi", play buttons + "S G3 R2 M1 P N3 S̄" / "S̄ N3 P M1 G3 R2 S",
     KEY box (D), piano/guitar icons, "DIATONIC CHORDS", root tabs D E F# G A C#, category chips
     Triad / Suspended / Add / Sixth / Seventh / Ninth / Eleventh / Thirteenth, grid of 13 chord
     tiles each with piano + guitar glyphs (D, Dsus2, Dsus4, Dmaj7sus4, Dmaj7, Dmaj7sus2,
     D(add9), Dsus4(add9), Dmaj9, Dmaj9sus4, Dsus2(add11), Dmaj7(add11), Dmaj11).
   - Raga detail (dark): "Dwijavanthi", play / prev / next / X, scrollable chord grid.
   - Home: centred wordmark, "RAGA OF THE DAY — Hamsanadam", grouped list (Abheri, Abhogi, Ahiri,
     Amrithavarshini, Ananda Bhairavi, Andolika, Arabhi, Asaveri, Atana, Bageshri) with chevrons,
     floating search pill "Search ragas".
   - Guitar/scale marketing screens: 4-fret "PATTERN 1 / PATTERN 2" fretboard diagrams with
     coloured degree-labelled dots and ringed roots; dark keyboard cards with degree + note labels
     ("b13 F", "R A", "b3 C"); D7sus4 "OPEN" guitar sheet.
3. **Privacy policy** — `https://privacy.carna.tech/chordnatic/privacy.html` (16 Feb 2026):
   no collection/transmission, no analytics/ads/tracking, no third-party services; local
   preferences only (e.g. whether onboarding was completed); works without network.
4. **Developer's Reddit launch post** — r/Carnatic, March 2026 ("TLDR; I built a Carnatic Raga
   Detection AI that runs 100% on your device…"), read through Google's indexed snippets and AI
   overview because reddit.com, old.reddit.com, Reddit JSON, pullpush, arctic-shift and several
   Redlib mirrors all returned 403/challenge pages from this network. Indexed content:
   - "I pretrained a model on over 100K hours of Carnatic music…", model called Raga-JEPA
     (I-JEPA-inspired, with changes to avoid representation collapse), fine-tuned as a raga
     classifier that predicts arohanam, avarohanam and the raga; compressed to run on device;
     no server; instant recognition.
   - "It also lets you visualize a raga's arohanam/avarohanam and its [diatonic chords on guitar
     fretboard and keyboard]".
   - Android version described as coming/in the works; follow-up comments months later still ask
     for Android, no public Play link found.

## 3. What RagaLens changes

- Android-native rebuild in Flutter (not a port of any decompiled code — none existed).
- Own recogniser: YIN pitch tracking → tonic-relative directional histograms → 200-class MLP
  trained on synthetic phrases (not a pretrained JEPA on 100K hours). Same *shape* of output:
  raga probabilities, arohanam/avarohanam usage vectors, detected Sa.
- Own chord engine: 39 templates filtered by "every chord tone in the raga scale"; guitar
  voicings by constrained search; piano root position + inversions; custom tuning editor.
- Visual language follows the screenshots (ivory/gold light theme, deep-ink dark theme, Cormorant
  Garamond + Manrope) with original illustrations and code.
- No network permission, no analytics, no account — matching the policy claims.

## 4. REA on the deliverable (this build)

REA was used on the artifact that did exist: the release APK built here.

- `inspect_apk_signature` on `/home/ubuntu/projects/raga-lens-1.0.0-release.apk`
  (sha256 `c51caf3892227d73fcafc9faacda115b533735f2ef3bb563e8101b844a3a570b`, 51,502,678 bytes):
  v2 signature present with 1 signer, no v1/v3/v3.1, `self_consistent: true`, no source stamp.
  Evidence ID `ev_798bda3a181b50bc1844bb5e49f54c519d396a5e17f7662947d2a4d10f5bd785`
  (parent `ev_5cc2395039fcf0e655a3959b5ff06f8cd6a770fab3e069d69ed788e9c830ddb9`). REA notes that
  signatures are structurally read, not cryptographically verified.
- `aapt2 dump badging`: package `app.ragalens.music`, versionName `1.0.0`, targetSdk 36,
  label `RagaLens`, native code `arm64-v8a armeabi-v7a x86_64`, permissions only `RECORD_AUDIO`
  (plus the AndroidX `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`), no `INTERNET`.
