# Real-data training on Saraga 1.5 Carnatic (Colab T4, Dec 2026)

This is the record of the two training experiments run on Google Colab (Tesla T4) with the
notebook `training/saraga_train_colab.ipynb` and the scripts in `training/`.

## Dataset and licence

- **Saraga 1.5 Carnatic** (CompMusic / MTG-UPF), Zenodo record
  [4301737](https://zenodo.org/records/4301737), licence **CC BY-NC-SA 4.0**.
  Any model derived from it is therefore **non-commercial, attribution, share-alike**.
- The Zenodo zip is 14.4 GB, of which 9.1 GB are multitrack stems (ghatam, mridangam, violin, …)
  that RagaLens does not use. `training/fetch_saraga_partial.py` reads the zip's central directory
  over HTTP Range requests and downloads only the 892 members needed — concert mix mp3, predominant
  pitch tracks (`.pitch.txt`, 225 Hz), tonic (`.ctonic.txt`) and metadata (`.json`) — totalling
  5.14 GB. On Colab it ran at ~4.5 MB/s (≈20 min, 0 failures).
- Local index after `training/prepare_saraga.py`: **249 tracks, 26 concerts**;
  249 have mp3, 197 have pitch + tonic; **174 tracks map to 91 RagaLens catalogue ragas**
  (65 tracks have no raga metadata and are index-only; 10 are ragamalika/unmappable).
  Zenodo metadata spells ragas with IAST diacritics (`Kamās`, `Tōḍi`, `Saurāṣtraṁ`); the mapper
  folds diacritics to ASCII and uses curated aliases, which raised the mapping from 110 to 174 tracks.

## Experiment 1 — real-data 152-feature pitch model (same input as the app)

`training/train_pitch_model.py` builds the app's exact 152-number feature vector (13 ascending
swarasthana direction counts + 13 descending + 12 overall + 114-bin tonic-relative pitch histogram)
from the Saraga predominant pitch tracks, and splits by **concert** so no concert appears in two splits:

| split | concerts | chunks |
|---|---|---|
| train | 12 | 1000 |
| val | 4 | 464 |
| test | 3 | 309 |

Test tracks: 30 (91 ragas, 68 of which have ≥2 tracks; 20 of the 30 test tracks have a raga seen in training).

Results on held-out test concerts (`research/saraga_results/pitch_model/pitch_metrics.json`):

| model | chunk top-1 | chunk top-3 | track top-1 | track top-3 | track top-1 (seen ragas) |
|---|---|---|---|---|---|
| Shipped synthetic 200-class model (zero-shot on Saraga) | 9.4% | 19.7% | 11.8% | 29.4% | 7.7% |
| Shipped 200-class model, fine-tuned on Saraga train | 27.1% | 40.4% | 41.2% | 47.1% | 53.8% |
| New 91-class model trained only on Saraga train | 17.2% | 30.1% | 36.7% | 46.7% | 55.0% |

Track accuracy is the mean softmax over up to 24 windows spread across the track; chunk accuracy is
per 152-feature window. Seen-ragas row counts only test tracks whose raga occurs in training.

The 91-class Saraga-only model scores 17.2% chunk top-1 (27.2% seen ragas) and 36.7% track top-1
(55.0% seen ragas); validation top-1 was 17.2%. Training takes ~1 s of numpy after feature extraction.

**Synthetic regression check:** reproducing the synthetic validation split of
`tools/train_raga_model.py` (same seed, 11,200 validation samples) gives:

| model | synthetic val top-1 | synthetic val top-3 |
|---|---|---|
| Shipped model | 80.34% | 93.50% |
| Saraga fine-tuned shipped model | 65.00% | 88.88% |

So directly swapping in the fine-tuned model would trade ~15 points of synthetic accuracy for the
real-data gain. It is kept in `research/saraga_results/pitch_model/` and **not shipped**; a mixed
training run (synthetic + Saraga, early-stopped on both) is the sensible next step if it is to be
integrated. Note also the licence: any shipped model trained on Saraga must be non-commercial.

## Experiment 2 — I-JEPA-style self-supervised audio encoder

`training/train_audio_jepa.py` (torch 2.14.1, CUDA, Tesla T4):

- **Input:** tonic-aligned log-frequency spectrogram, 144 bins (4 per semitone, 3 octaves around Sa),
  32 frames/s, 8 s windows (256 frames) → 9×16 = 144 patches of 16×16.
- **Encoder:** ViT dim 128, depth 4, 4 heads, GELU, pre-norm; EMA target encoder (m → 0.999).
- **Predictor:** depth 2 Transformer with learned mask tokens + target positional embeddings.
- **Masking:** 3–5 random blocks per sample covering 40–65% of the patch grid.
- **Pretraining:** 1500 steps, batch 48, AdamW lr 1.5e-3, smooth-L1 on layer-normalised target
  embeddings, 95 s on T4, using 113 unlabelled train-concert tracks (197 tracks spec-cached in 232 s).
- **Classifier:** linear probe (350 steps) on frozen features, then full fine-tune (450 steps,
  AdamW lr 1e-4, batch 32), checkpoint chosen on validation; track-level accuracy over up to 24
  windows; split 97 train / 47 val / 30 test tracks by concert.

Results (`research/saraga_results/audio_model/jepa_metrics.json`):

| model | val track top-1 | val track top-1 (seen) | test track top-1 | test track top-3 | test top-1 (seen) |
|---|---|---|---|---|---|
| JEPA-pretrained + fine-tuned | 4.3% | 7.7% | 0.0% | 6.7% | 0.0% |
| Same ViT trained from scratch | 6.4% | 11.5% | 3.3% | 3.3% | 5.0% |

Chance level for 91 classes is ~1.1% top-1 and ~3.3% top-3. Both models are near chance, so at this
data scale (113 pretraining tracks, 97 labelled training tracks, 1500 pretraining steps) the
I-JEPA-style objective did **not** beat training from scratch. Pretraining loss fell from ~0.06 to
~0.01, so the predictor fit its targets; the frozen 128-d mean-pooled features simply did not carry
enough raga-discriminative information for the small classifier. This is a negative result and the
JEPA model is **not** integrated into the app. Anything worth trying next would need much more
unlabelled audio, longer pretraining/stronger augmentations (pitch shift, time stretch), longer
fine-tuning with a convolutional or attention-pooled classifier head, and probably mel/spectral
features rather than the narrow 3-octave log-frequency band.

## Artifacts

Downloaded from Colab (`ragalens_results.zip`, sha256
`f189fb7dce7f716ad55e009caf855ac23e47276794278964bbf2ea0e11cc719a`) and unpacked in
`research/saraga_results/`:

- `index.json` — Saraga track index with mapped raga ids, tonics, paths (Colab paths).
- `pitch_model/pitch_metrics.json` — all numbers above.
- `pitch_model/saraga_pitch_model.json` — 91-class, 152→192→128→91 MLP trained on Saraga train concerts.
- `pitch_model/model_saraga_finetuned.json` — shipped 200-class MLP fine-tuned on Saraga train concerts.
- `audio_model/jepa_metrics.json`, `audio_model/jepa_finetuned.pt` — JEPA ViT encoder + head state dicts.

Reproduce on Colab: open `training/saraga_train_colab.ipynb` from GitHub in Colab (T4 runtime),
run the cells top to bottom. The notebook pulls the repo, installs `librosa soundfile requests`,
fetches the partial Saraga members, runs preparation, both experiments and packages the results.

## Gotchas found on the way

- Zenodo rate-limits aggressive range requests (HTTP 429 / temporary 403 "unusual traffic" from a
  host IP). The fetch script now does one range request per member, sleeps briefly between small
  metadata files, backs off on 429 and retries failed members in rounds. Colab's IP stayed reachable.
- Colab runtimes are ephemeral: closing/idling the browser tab long enough terminates the runtime
  and wipes `/content` (the 5 GB dataset, spectrogram cache and model outputs). Keep the notebook
  tab active (or expect to re-fetch) until `export_results.py` has uploaded the results.
- `training/fetch_saraga_partial.py` re-reads the zip central directory from Zenodo even when all
  members already exist, so re-running it needs Zenodo to be reachable.
