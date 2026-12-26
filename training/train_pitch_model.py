#!/usr/bin/env python3
"""Experiment 1 — real-data raga model from Saraga's human-checked pitch tracks.

Trains the same 152-number MLP input the RagaLens app already uses, but on real
Carnatic concert recordings (predominant pitch + tonic annotations) instead of
synthetic phrases. Whole concerts are held out (validation + test) so no artist
or concert leaks between splits.

Also evaluates the currently shipped app model on the same test chunks and
fine-tunes a copy of it on the Saraga training chunks.

Usage: python training/train_pitch_model.py --work /content/work --out /content/work/pitch_model
"""
from __future__ import annotations

import argparse
import json
import math
import time
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

from saraga_common import (
    MODEL_JSON,
    RagaMap,
    features_from_pitch,
    load_pitch,
    pick_test_concerts,
)

SEED = 20261226


# --------------------------------------------------------------------------- MLP
def init_layer(rng, n_in, n_out):
    return (
        rng.normal(0, math.sqrt(2.0 / n_in), size=(n_in, n_out)).astype(np.float32),
        np.zeros(n_out, dtype=np.float32),
    )


def forward(layers, x):
    acts = [x]
    h = x
    for i, (w, b) in enumerate(layers):
        z = h @ w + b
        h = np.maximum(z, 0) if i < len(layers) - 1 else z
        acts.append(h)
    return acts


def softmax(z):
    z = z - z.max(axis=1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(axis=1, keepdims=True)


def train_mlp(x_tr, y_tr, x_val, y_val, n_classes, rng, epochs=60, lr=2e-3, batch=256, wd=1e-5, hidden=(192, 128), verbose=True):
    layers = [init_layer(rng, x_tr.shape[1], hidden[0]), init_layer(rng, hidden[0], hidden[1]), init_layer(rng, hidden[1], n_classes)]
    params = [p for layer in layers for p in layer]
    m = [np.zeros_like(p) for p in params]
    v = [np.zeros_like(p) for p in params]
    b1, b2, eps = 0.9, 0.999, 1e-8
    step = 0
    # class-balanced sample weights
    counts = np.bincount(y_tr, minlength=n_classes).astype(np.float32)
    cw = np.where(counts > 0, counts.sum() / (np.maximum(counts, 1) * np.sum(counts > 0)), 0).astype(np.float32)
    sw = cw[y_tr]
    best = (-1.0, -1.0, None)
    for ep in range(epochs):
        idx = rng.permutation(len(x_tr))
        for s in range(0, len(x_tr), batch):
            bi = idx[s : s + batch]
            xb = x_tr[bi] + rng.normal(0, 0.01, size=x_tr[bi].shape).astype(np.float32)
            xb = np.clip(xb, 0, None)
            yb = y_tr[bi]
            wb = sw[bi]
            acts = forward(layers, xb)
            probs = softmax(acts[-1])
            grad = probs.copy()
            grad[np.arange(len(yb)), yb] -= 1.0
            grad *= (wb / wb.sum())[:, None]
            # light label smoothing
            grad += 0.02 * (probs - 1.0 / n_classes) / len(yb)
            step += 1
            for i in range(len(layers) - 1, -1, -1):
                w, b = layers[i]
                gw = acts[i].T @ grad + wd * w
                gb = grad.sum(axis=0)
                if i > 0:
                    grad = (grad @ w.T) * (acts[i] > 0)
                for p_, g_, pi in ((w, gw, i * 2), (b, gb, i * 2 + 1)):
                    m[pi] = b1 * m[pi] + (1 - b1) * g_
                    v[pi] = b2 * v[pi] + (1 - b2) * (g_ * g_)
                    mh = m[pi] / (1 - b1**step)
                    vh = v[pi] / (1 - b2**step)
                    p_ -= lr * mh / (np.sqrt(vh) + eps)
        pv = softmax(forward(layers, x_val)[-1]) if len(x_val) else np.zeros((1, n_classes))
        val_acc = float((pv.argmax(1) == y_val).mean()) if len(x_val) else 0.0
        if val_acc > best[0]:
            best = (val_acc, ep, [(w.copy(), b.copy()) for w, b in layers])
        if verbose and (ep % 10 == 9 or ep == epochs - 1):
            print(f"  epoch {ep + 1:3d} val top-1 {val_acc:.3f} (best {best[0]:.3f} @ {best[1] + 1})")
    return best[2], best[0]


def topk_acc(probs, y, k=3):
    if len(y) == 0:
        return 0.0
    order = np.argsort(-probs, axis=1)[:, :k]
    return float(np.mean([y[i] in order[i] for i in range(len(y))]))


def track_level(probs, y, track_ids, k=1):
    """Average probabilities per track, then top-k accuracy over tracks."""
    if len(y) == 0:
        return 0.0
    by = defaultdict(list)
    yt = {}
    for i, t in enumerate(track_ids):
        by[t].append(probs[i])
        yt[t] = y[i]
    ok = 0
    for t, ps in by.items():
        m = np.mean(ps, axis=0)
        order = np.argsort(-m)[:k]
        ok += int(yt[t] in order)
    return ok / len(by)


# ----------------------------------------------------------------------- dataset
def build_chunks(tracks, chunk_sec=45.0, hop_sec=30.0, max_chunks=14, min_voiced_frac=0.25, verbose=True):
    xs, ys_ids, tids, concerts = [], [], [], []
    for ti, tr in enumerate(tracks):
        t, hz = load_pitch(tr["pitch_path"])
        if t.size == 0:
            continue
        dur = float(t[-1])
        step = 1.0 / 225.0
        starts = []
        if dur <= chunk_sec:
            starts = [0.0]
        else:
            s = 0.0
            while s + chunk_sec <= dur + 1e-6:
                starts.append(s)
                s += hop_sec
            if len(starts) > max_chunks:
                pick = np.linspace(0, len(starts) - 1, max_chunks).round().astype(int)
                starts = [starts[i] for i in sorted(set(pick.tolist()))]
        for s in starts:
            a = int(s / step)
            b = int((s + chunk_sec) / step)
            tt, hh = t[a:b], hz[a:b]
            if tt.size < 1000:
                continue
            f, v = features_from_pitch(tt, hh, tr["tonic_hz"])
            if v < min_voiced_frac * (tt.size / 4.0):
                continue
            xs.append(f)
            ys_ids.append(tr["raga_id"])
            tids.append(tr["id"])
            concerts.append(tr["concert"])
        if verbose and (ti + 1) % 25 == 0:
            print(f"  chunks: processed {ti + 1}/{len(tracks)} tracks -> {len(xs)} chunks")
    return np.stack(xs), ys_ids, tids, concerts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default="/content/work")
    ap.add_argument("--out", default=None)
    ap.add_argument("--chunk-sec", type=float, default=45.0)
    ap.add_argument("--hop-sec", type=float, default=30.0)
    ap.add_argument("--max-chunks", type=int, default=14)
    ap.add_argument("--epochs", type=int, default=60)
    a = ap.parse_args()
    work = Path(a.work)
    out = Path(a.out or work / "pitch_model")
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)

    index = json.loads((work / "index.json").read_text())
    rm = RagaMap()
    tracks_all = [t for t in index if t.get("raga_id") and t.get("pitch_path") and t.get("tonic_hz")]
    # hygiene: valid tonic range
    tracks = [t for t in tracks_all if 60.0 <= float(t["tonic_hz"]) <= 1000.0]
    print(f"tracks usable for pitch features: {len(tracks)} (of {len(index)})")
    classes = sorted({t["raga_id"] for t in tracks})
    cls_idx = {c: i for i, c in enumerate(classes)}
    K = len(classes)
    print(f"classes: {K}")

    t0 = time.time()
    X, y_ids, tids, concerts = build_chunks(tracks, a.chunk_sec, a.hop_sec, a.max_chunks)
    print(f"chunks: {len(X)} in {time.time() - t0:.1f}s; shape {X.shape}")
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
    print(f"concerts train/val/test: {len(cs) - len(val_c) - len(test_c)}/{len(val_c)}/{len(test_c)}")
    print(f"chunks train/val/test: {tr_m.sum()}/{va_m.sum()}/{te_m.sum()}")

    seen = set(y[tr_m].tolist())
    seen_mask = np.isin(y, list(seen))
    seen_te = seen_mask[te_m]

    # ---- 1. real-data MLP (same input as the app) -----------------------------
    print("\n[1] real-data pitch-feature model (152 -> 192 -> 128 -> %d)" % K)
    t0 = time.time()
    best_layers, best_val = train_mlp(X[tr_m], y[tr_m], X[va_m], y[va_m], K, rng, epochs=a.epochs)
    print(f"  trained in {time.time() - t0:.1f}s; val top-1 {best_val:.3f}")
    te_probs = softmax(forward(best_layers, X[te_m])[-1])
    real_metrics = {
        "classes": K,
        "test_chunks": int(te_m.sum()),
        "test_top1": topk_acc(te_probs, y[te_m], 1),
        "test_top3": topk_acc(te_probs, y[te_m], 3),
        "test_top1_seen_classes": topk_acc(te_probs[seen_te], y[te_m][seen_te], 1),
        "test_top3_seen_classes": topk_acc(te_probs[seen_te], y[te_m][seen_te], 3),
        "test_tracks": len(set(np.array(tids)[te_m].tolist())),
        "test_track_top1": track_level(te_probs, y[te_m], list(np.array(tids)[te_m]), 1),
        "test_track_top3": track_level(te_probs, y[te_m], list(np.array(tids)[te_m]), 3),
        "test_track_top1_seen_classes": track_level(te_probs[seen_te], y[te_m][seen_te], list(np.array(tids)[te_m][seen_te]), 1),
        "val_top1": best_val,
        "val_concerts": sorted(val_c),
        "test_concerts": sorted(test_c),
    }
    print("  real-data model on held-out concerts:", json.dumps({k: (round(v, 3) if isinstance(v, float) else v) for k, v in real_metrics.items() if k not in ("val_concerts", "test_concerts")}))

    # ---- 2. shipped app model on the same test chunks --------------------------
    app_model = json.loads(Path(MODEL_JSON).read_text())
    app_layers = [(np.array(l["W"], np.float32), np.array(l["b"], np.float32)) for l in app_model["layers"]]
    app_classes = app_model["classes"]
    app_idx = {c: i for i, c in enumerate(app_classes)}

    def eval_app(layers_, mask):
        probs = softmax(forward(layers_, X[mask])[-1])
        known = np.array([c in app_idx for c in np.array(y_ids)[mask]])
        if known.sum() == 0:
            return {"n": 0}
        yy = np.array([app_idx[c] for c in np.array(y_ids)[mask][known]], dtype=np.int64)
        pp = probs[known]
        tt = list(np.array(tids)[mask][known])
        return {
            "n": int(known.sum()),
            "top1": topk_acc(pp, yy, 1),
            "top3": topk_acc(pp, yy, 3),
            "track_top1": track_level(pp, yy, tt, 1),
            "track_top3": track_level(pp, yy, tt, 3),
        }

    print("\n[2] shipped synthetic-trained model on the same held-out Saraga chunks")
    base_all = eval_app(app_layers, te_m)
    base_seen = eval_app(app_layers, te_m & seen_mask)
    print("  all test chunks (true raga in its 200 classes):", {k: round(v, 3) if isinstance(v, float) else v for k, v in base_all.items()})
    print("  seen-class chunks:", {k: round(v, 3) if isinstance(v, float) else v for k, v in base_seen.items()})

    # ---- 3. fine-tune the shipped model on Saraga train chunks ----------------
    print("\n[3] fine-tuning the shipped 200-class model on Saraga train chunks")
    ft_tr = tr_m & np.array([c in app_idx for c in np.array(y_ids)])
    ft_va = va_m & np.array([c in app_idx for c in np.array(y_ids)])
    x_ft = X[ft_tr]
    y_ft = np.array([app_idx[c] for c in np.array(y_ids)[ft_tr]], dtype=np.int64)
    x_fv = X[ft_va]
    y_fv = np.array([app_idx[c] for c in np.array(y_ids)[ft_va]], dtype=np.int64)
    layers_ft = [(w.copy(), b.copy()) for w, b in app_layers]
    lr, batch, wd = 3e-4, 128, 1e-5
    params = [p for layer in layers_ft for p in layer]
    m = [np.zeros_like(p) for p in params]
    v = [np.zeros_like(p) for p in params]
    b1, b2, eps = 0.9, 0.999, 1e-8
    step = 0
    best_ft = (-1.0, None)
    for ep in range(30):
        idx = rng.permutation(len(x_ft))
        for s in range(0, len(x_ft), batch):
            bi = idx[s : s + batch]
            xb = x_ft[bi] + rng.normal(0, 0.01, size=x_ft[bi].shape).astype(np.float32)
            xb = np.clip(xb, 0, None)
            yb = y_ft[bi]
            acts = forward(layers_ft, xb)
            probs = softmax(acts[-1])
            grad = probs.copy()
            grad[np.arange(len(yb)), yb] -= 1.0
            grad /= len(yb)
            step += 1
            for i in range(len(layers_ft) - 1, -1, -1):
                w, b = layers_ft[i]
                gw = acts[i].T @ grad + wd * w
                gb = grad.sum(axis=0)
                if i > 0:
                    grad = (grad @ w.T) * (acts[i] > 0)
                for p_, g_, pi in ((w, gw, i * 2), (b, gb, i * 2 + 1)):
                    m[pi] = b1 * m[pi] + (1 - b1) * g_
                    v[pi] = b2 * v[pi] + (1 - b2) * (g_ * g_)
                    p_ -= lr * (m[pi] / (1 - b1**step)) / (np.sqrt(v[pi] / (1 - b2**step)) + eps)
        if len(x_fv):
            pv = softmax(forward(layers_ft, x_fv)[-1])
            vacc = float((pv.argmax(1) == y_fv).mean())
            if vacc > best_ft[0] or best_ft[1] is None:
                best_ft = (vacc, [(w.copy(), b.copy()) for w, b in layers_ft])
        else:
            best_ft = (0.0, layers_ft)
    ft_layers = best_ft[1]
    ft_all = eval_app(ft_layers, te_m)
    ft_seen = eval_app(ft_layers, te_m & seen_mask)
    print("  after fine-tune, all test chunks:", {k: round(v, 3) if isinstance(v, float) else v for k, v in ft_all.items()})
    print("  after fine-tune, seen-class chunks:", {k: round(v, 3) if isinstance(v, float) else v for k, v in ft_seen.items()})

    # ---- save ------------------------------------------------------------------
    out.mkdir(parents=True, exist_ok=True)

    def layer_json(layers_):
        return [{"W": np.round(w, 5).tolist(), "b": np.round(b, 5).tolist()} for w, b in layers_]

    real_model = {
        "version": 1,
        "name": "RagaLens Saraga pitch-feature model",
        "trained_on": "Saraga 1.5 Carnatic predominant pitch + tonic annotations (CC BY-NC-SA 4.0)",
        "input": 152,
        "classes": classes,
        "classNames": classes,
        "layers": layer_json(best_layers),
        "metrics": real_metrics,
    }
    (out / "saraga_pitch_model.json").write_text(json.dumps(real_model, separators=(",", ":")))
    ft_model = {
        "version": 1,
        "name": app_model.get("name", "RagaLens on-device raga model") + " (Saraga fine-tuned)",
        "trained_on": "original synthetic training + Saraga 1.5 Carnatic train concerts (CC BY-NC-SA 4.0)",
        "input": 152,
        "classes": app_classes,
        "classNames": app_model.get("classNames", app_classes),
        "layers": layer_json(ft_layers),
        "metrics": {**app_model.get("metrics", {}), "saraga_before": base_all, "saraga_after": ft_all, "saraga_seen_before": base_seen, "saraga_seen_after": ft_seen},
    }
    (out / "model_saraga_finetuned.json").write_text(json.dumps(ft_model, separators=(",", ":")))
    metrics = {
        "chunks": int(len(X)),
        "classes": K,
        "split": {"train": int(tr_m.sum()), "val": int(va_m.sum()), "test": int(te_m.sum()), "val_concerts": sorted(val_c), "test_concerts": sorted(test_c)},
        "real_pitch_model": real_metrics,
        "shipped_before": {"all": base_all, "seen": base_seen},
        "shipped_finetuned": {"all": ft_all, "seen": ft_seen},
    }
    (out / "pitch_metrics.json").write_text(json.dumps(metrics, indent=1))
    print("\nwrote:", out / "saraga_pitch_model.json", out / "model_saraga_finetuned.json", out / "pitch_metrics.json")


if __name__ == "__main__":
    main()
