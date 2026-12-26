#!/usr/bin/env python3
"""Build the Experiment-1 Saraga feature chunks and upload them as a small .npz.

The pitch files are ~1.3 GB uncompressed; the extracted 152-feature chunks are
~1 MB, so this script (run in Colab after fetching with
`fetch_saraga_partial.py --kinds pitch`) lets the local machine train and
evaluate mixed synthetic + Saraga models without re-downloading the dataset.

Usage:
  python training/export_pitch_chunks.py --data /content/data/saraga_partial/saraga1.5_carnatic --out /content/pitch_chunks.npz --upload
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import time
from pathlib import Path

import numpy as np

from saraga_common import RagaMap, find_tracks
from train_pitch_model import build_chunks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", default="/content/pitch_chunks.npz")
    ap.add_argument("--upload", action="store_true")
    a = ap.parse_args()

    rm = RagaMap()
    tracks = []
    for t in find_tracks(a.data):
        t["raga_id"] = rm.map(t["raga_raw"])
        if t.get("raga_id") and t.get("pitch_path") and t.get("tonic_hz") and 60.0 <= float(t["tonic_hz"]) <= 1000.0:
            tracks.append(t)
    classes = sorted({t["raga_id"] for t in tracks})
    cls_idx = {c: i for i, c in enumerate(classes)}
    print(f"tracks usable for pitch features: {len(tracks)}; classes: {len(classes)}", flush=True)
    t0 = time.time()
    X, y_ids, tids, concerts = build_chunks(tracks)
    print(f"chunks: {len(X)} in {time.time() - t0:.1f}s; shape {X.shape}", flush=True)
    y = np.array([cls_idx[c] for c in y_ids], dtype=np.int64)
    concerts = np.array(concerts)
    cs = sorted(set(concerts.tolist()))
    val_c = set(c for i, c in enumerate(cs) if i % 5 == 3)
    test_c = set(c for i, c in enumerate(cs) if i % 5 == 4)
    if not test_c:
        test_c = {cs[-1]}
    if val_c & test_c:
        val_c -= test_c
    tr_m = ~np.isin(concerts, list(val_c | test_c))
    va_m = np.isin(concerts, list(val_c))
    te_m = np.isin(concerts, list(test_c))
    out = Path(a.out)
    np.savez_compressed(
        out,
        X=X.astype(np.float32),
        y=y,
        classes=np.array(classes),
        y_ids=np.array(y_ids),
        tids=np.array(tids),
        concerts=concerts,
        tr_m=tr_m,
        va_m=va_m,
        te_m=te_m,
        val_concerts=np.array(sorted(val_c)),
        test_concerts=np.array(sorted(test_c)),
    )
    data = out.read_bytes()
    print(f"CHUNKS_NPZ size={len(data)} sha256={hashlib.sha256(data).hexdigest()}", flush=True)
    print(f"split: train/val/test chunks {int(tr_m.sum())}/{int(va_m.sum())}/{int(te_m.sum())}; concerts {len(val_c)}/{len(test_c)}", flush=True)
    if a.upload:
        try:
            import requests

            r = requests.post("https://tmpfiles.org/api/v1/upload", files={"file": (out.name, data)}, timeout=120)
            url = r.json()["data"]["url"]
            page = requests.get(url, timeout=60).text
            m = re.search(r'https://tmpfiles\.org/dl/[^"\']+', page)
            direct = m.group(0) if m else url.replace("tmpfiles.org/", "tmpfiles.org/dl/")
            print("CHUNKS_URL=" + direct, flush=True)
        except Exception as e:  # noqa: BLE001
            print("upload failed:", type(e).__name__, str(e)[:200], flush=True)


if __name__ == "__main__":
    main()
