#!/usr/bin/env python3
"""Train RagaLens' on-device raga classifier and export assets/data/model.json.

The model is a small MLP (38 -> 96 -> 64 -> K softmax, K = 200) that maps a
tonic-relative description of what was played — which swarasthanas were sung
while ascending (13), while descending (13), and overall (12) — to a raga.

Training data is synthesised from the 200 raga scales: phrase walks that follow
each raga's arohana/avarohana, with held notes, skips, repeated notes, gamaka
smearing, borrowed (anya) swaras, random phrase lengths and noise. Run with the
project venv:  tools/.venv/bin/python tools/train_raga_model.py
"""
from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "assets" / "data" / "ragas.json"
MODEL = ROOT / "assets" / "data" / "model.json"
AI_LIST = ROOT / "research" / "ai_ragas.json"
SEED = 20261225
N_CLASSES = 200
SAMPLES_PER_CLASS = 560

SEMI = {"S": 0, "R1": 1, "R2": 2, "G1": 2, "R3": 3, "G2": 3, "G3": 4, "M1": 5,
        "M2": 6, "P": 7, "D1": 8, "D2": 9, "N1": 9, "D3": 10, "N2": 10, "N3": 11, "S'": 12}


def key(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def positions_aro(seq):
    out = {SEMI[t] for t in seq}
    if seq and seq[-1] in ("S", "S'"):
        out.add(12)
    out.add(0)
    return sorted(out)


def positions_ava(seq):
    out = {SEMI[t] for t in seq}
    if seq and seq[0] in ("S", "S'"):
        out.add(12)
    out.add(0)
    return sorted(out)


FAMOUS = [
    "kalyani", "shankarabharanam", "kharaharapriya", "mayamalavagowla", "todi", "bhairavi",
    "kambhoji", "mohanam", "hamsanadam", "dwijavanthi", "nalinakanthi", "abheri", "abhogi",
    "ahiri", "amritavarshini", "andolika", "arabhi", "asaveri", "atana", "bageshri", "hindolam",
    "sahana", "kanada", "kamas", "revati", "sri", "srichakra", "brindavana saranga", "valaji",
    "shivaranjani", "khamaj", "desh", "kapi", "malahari", "madhuvanti", "vasanta", "purvikalyani",
    "gambhiranata", "kadanakuthuhala", "suddha dhanyasi", "dhanyasi", "begada", "kuntalavarali",
    "nattai", "gowla", "saurashtram", "hamsadhwani", "vasanthabhairavi", "saramati", "nadanamakriya",
    "kedaragowla", "yadukulakambhoji", "devagandhari", "sri ranjani", "sudha saveri", "janaranjani",
    "kalyana vasantham", "kiranavali", "hamsavinodini", "chittaranjani", "khamas", "shuddha saveri",
]


def choose_classes(ragas):
    by_id = {r["id"]: r for r in ragas}
    sig = {}
    for r in ragas:
        sig.setdefault((tuple(positions_aro(r["arohana"])), tuple(positions_ava(r["avarohana"]))), []).append(r)
    chosen, seen = [], set()
    # 1. every melakarta (if two share a signature, keep the melakarta over a janya)
    for r in sorted([r for r in ragas if r["isMelakarta"]], key=lambda r: r["melakarta"] or 0):
        s = (tuple(positions_aro(r["arohana"])), tuple(positions_ava(r["avarohana"])) )
        if s in seen:
            continue
        seen.add(s)
        chosen.append(r)
    # 2. famous ragas with a distinct signature
    for name in FAMOUS + [r["name"] for r in ragas]:
        r = by_id.get(key(name))
        if r is None:
            r = next((x for x in ragas if key(x["name"]) == key(name)), None)
        if r is None or r in chosen:
            continue
        s = (tuple(positions_aro(r["arohana"])), tuple(positions_ava(r["avarohana"])) )
        if s in seen:
            continue
        seen.add(s)
        chosen.append(r)
        if len(chosen) >= N_CLASSES:
            break
    # 3. fill with distinct-signature ragas in alphabetical order
    for r in ragas:
        if len(chosen) >= N_CLASSES:
            break
        s = (tuple(positions_aro(r["arohana"])), tuple(positions_ava(r["avarohana"])) )
        if s in seen:
            continue
        seen.add(s)
        chosen.append(r)
    return chosen[:N_CLASSES]


def synth_sample(rng, aro, ava, scale_pcs, hard=False):
    """One synthetic phrase set -> feature vector (38,)."""
    asc = np.zeros(13)
    desc = np.zeros(13)
    scale = np.zeros(12)
    aro_set, ava_set = set(aro), set(ava)

    def add_held(pos, direction, w):
        if direction >= 0:
            asc[pos] += w
        else:
            desc[pos] += w
        scale[pos % 12] += w

    def leak(hist, pos, amount):
        # gamaka smear / bin jitter to neighbours
        hist[(pos - 1) % 13] += amount * 0.5
        hist[(pos + 1) % 13] += amount * 0.5

    n_phrases = rng.integers(1, 5) if not hard else 2
    # random walk over scale positions; phrases mostly respect arohana/avarohana
    cur = 0
    for ph in range(n_phrases):
        going_up = (ph % 2 == 0) if rng.random() < 0.8 else (rng.random() < 0.5)
        line = aro if going_up else ava
        if hard:
            line = sorted(set(line)) if not going_up else sorted(set(line))
        # choose a contiguous-ish run of the line between a random start and end
        if going_up:
            cand = [p for p in line if p >= (0 if rng.random() < 0.7 else rng.integers(0, 7))]
            cand = sorted(set(cand))
            if not cand:
                cand = [0]
            if rng.random() < 0.75 and cand[-1] != 12:
                cand.append(12) if going_up else None
        else:
            cand = [p for p in line if p <= (12 if rng.random() < 0.7 else rng.integers(6, 13))]
            cand = sorted(set(cand), reverse=True)
            if not cand:
                cand = [0]
        # skip some notes (janta / dhatu / missing in this phrase)
        kept = [p for p in cand if rng.random() > (0.07 if not hard else 0.03)]
        if len(kept) < 2:
            kept = cand[: max(2, min(len(cand), 3))]
        for i, p in enumerate(kept):
            w = float(np.exp(rng.normal(0, 0.45))) * (0.6 + 0.8 * rng.random())
            if hard:
                w = 1.0
            # direction can flip on a zig-zag (vakra) note
            d = 1 if going_up else -1
            if i > 0 and ((going_up and p < kept[i - 1]) or ((not going_up) and p > kept[i - 1])):
                d = -d
            add_held(p, d, w)
            if rng.random() < (0.35 if not hard else 0.2):
                asc[p] += w * 0.25 if d >= 0 else 0
                desc[p] += w * 0.25 if d < 0 else 0
            # repeated / janta note
            if rng.random() < (0.25 if not hard else 0.1):
                add_held(p, d, w * 0.6)
            # smear
            if rng.random() < (0.38 if not hard else 0.10):
                leak(asc if d >= 0 else desc, p, w * (0.07 if not hard else 0.02))
            # kan / swoop to a neighbour note (gamaka) — mostly in-scale
            if rng.random() < (0.25 if not hard else 0.08):
                nb = (p + int(rng.choice([-2, -1, 1, 2]))) % 13
                add_held(nb, -d, w * 0.15)
        cur = kept[-1] if kept else 0

    # anya swaras (borrowed notes) & wrong notes
    if rng.random() < (0.26 if not hard else 0.0):
        for _ in range(int(rng.integers(1, 3))):
            p = int(rng.integers(0, 13))
            if p % 12 in scale_pcs and rng.random() < 0.7:
                continue
            w = float(np.exp(rng.normal(0, 0.4))) * 0.20
            add_held(p, 1 if rng.random() < 0.5 else -1, w)
    # tonic estimation noise: small usage at S even if absent
    if rng.random() < (0.25 if not hard else 0.0):
        asc[0] += 0.3
        desc[0] += 0.3
        scale[0] += 0.3
    # background noise
    if not hard:
        asc += rng.random(13) * 0.012
        desc += rng.random(13) * 0.012
        scale += rng.random(12) * 0.012

    def norm(v):
        s = v.sum()
        return v / s if s > 0 else np.full_like(v, 1.0 / len(v))

    def peak(v):
        m = v.max()
        return v / m if m > 0 else np.zeros_like(v)

    # L1-normalised distributions + peak-normalised "how clearly present" views
    # + two binarised presence views so the network can read scale membership directly
    pa, pd, ps = peak(asc), peak(desc), peak(scale)
    def binz(v, th):
        return (v >= th).astype(np.float32)
    return np.concatenate([
        norm(asc), norm(desc), norm(scale),
        pa, pd, ps,
        binz(pa, 0.30), binz(pd, 0.30), binz(ps, 0.30),
        binz(pa, 0.60), binz(pd, 0.60), binz(ps, 0.60),
    ]).astype(np.float32)


def init_layer(rng, n_in, n_out):
    # He initialization
    return (rng.normal(0, math.sqrt(2.0 / n_in), size=(n_in, n_out))).astype(np.float32), np.zeros(n_out, dtype=np.float32)


def main():
    ragas = json.loads(DATA.read_text())
    classes = choose_classes(ragas)
    assert len(classes) == N_CLASSES, len(classes)
    AI_LIST.write_text(json.dumps([r["id"] for r in classes], indent=1))
    print(f"classes: {len(classes)}  (melakartas: {sum(r['isMelakarta'] for r in classes)})")
    print("first 12:", [r["name"] for r in classes[:12]])
    print("last 8:", [r["name"] for r in classes[-8:]])

    rng = np.random.default_rng(SEED)
    aro_pos = [positions_aro(r["arohana"]) for r in classes]
    ava_pos = [positions_ava(r["avarohana"]) for r in classes]
    scale_pcs = [sorted(set(p % 12 for p in r["swaras"])) for r in classes]

    X, y = [], []
    for c in range(N_CLASSES):
        for i in range(SAMPLES_PER_CLASS):
            hard = (i % 5 == 0)
            X.append(synth_sample(rng, aro_pos[c], ava_pos[c], set(scale_pcs[c]), hard=hard))
            y.append(c)
    X = np.stack(X)
    y = np.array(y, dtype=np.int64)
    perm = rng.permutation(len(X))
    X, y = X[perm], y[perm]
    n_val = len(X) // 10
    X_val, y_val = X[:n_val], y[:n_val]
    X_tr, y_tr = X[n_val:], y[n_val:]
    print("train:", X_tr.shape, "val:", X_val.shape)

    # tiny feature noise augmentation at train time
    layers = [init_layer(rng, 152, 192), init_layer(rng, 192, 128), init_layer(rng, 128, N_CLASSES)]
    params = []
    for W, b in layers:
        params += [W, b]
    m = [np.zeros_like(p) for p in params]
    v = [np.zeros_like(p) for p in params]
    lr = 1.6e-3
    beta1, beta2, eps = 0.9, 0.999, 1e-8
    step = 0
    batch = 256
    epochs = 42
    t = 0

    def forward(x):
        acts = [x]
        h = x
        for i, (W, b) in enumerate(layers):
            z = h @ W + b
            if i < len(layers) - 1:
                h = np.maximum(z, 0)
                acts.append(h)
            else:
                h = z
                acts.append(h)
        return acts

    def softmax(z):
        z = z - z.max(axis=1, keepdims=True)
        e = np.exp(z)
        return e / e.sum(axis=1, keepdims=True)

    for ep in range(epochs):
        idx = rng.permutation(len(X_tr))
        for start in range(0, len(X_tr), batch):
            bi = idx[start:start + batch]
            xb = X_tr[bi]
            xb = xb.copy()
            if rng.random() < 0.8:
                xb[:, :38] = np.clip(xb[:, :38] + rng.normal(0, 0.008, size=(len(xb), 38)).astype(np.float32), 0, None)
                xb[:, 38:76] = np.clip(xb[:, 38:76] + rng.normal(0, 0.03, size=(len(xb), 38)).astype(np.float32), 0, 1.0)
            yb = y_tr[bi]
            acts = forward(xb)
            probs = softmax(acts[-1])
            grad = probs
            grad[np.arange(len(yb)), yb] -= 1.0
            grad /= len(yb)
            step += 1
            # backprop
            for i in range(len(layers) - 1, -1, -1):
                W, b = layers[i]
                gW = acts[i].T @ grad
                gb = grad.sum(axis=0)
                # weight decay
                gW += 1e-5 * W
                if i > 0:
                    grad = (grad @ W.T) * (acts[i] > 0)
                gi = i * 2
                for p, g, pi in ((W, gW, gi), (b, gb, gi + 1)):
                    m[pi] = beta1 * m[pi] + (1 - beta1) * g
                    v[pi] = beta2 * v[pi] + (1 - beta2) * (g * g)
                    mh = m[pi] / (1 - beta1 ** step)
                    vh = v[pi] / (1 - beta2 ** step)
                    p -= lr * mh / (np.sqrt(vh) + eps)
        if ep % 6 == 5 or ep == epochs - 1:
            lr *= 0.65
            p_tr = softmax(forward(X_tr[:8000])[-1]).argmax(axis=1)
            p_va = softmax(forward(X_val)[-1]).argmax(axis=1)
            print(f"epoch {ep+1:2d}: train acc {(p_tr == y_tr[:8000]).mean():.4f}  val acc {(p_va == y_val).mean():.4f}")

    p_va = softmax(forward(X_val)[-1])
    acc = float((p_va.argmax(axis=1) == y_val).mean())
    top3 = float(np.mean([y_val[i] in np.argsort(p_va[i])[-3:] for i in range(len(y_val))]))
    # hard-synthetic val (first sample of every 5 per class): build separately
    Xh, yh = [], []
    for c in range(N_CLASSES):
        Xh.append(synth_sample(rng, aro_pos[c], ava_pos[c], set(scale_pcs[c]), hard=True))
        yh.append(c)
    Xh = np.stack(Xh)
    acc_hard = float((softmax(forward(Xh)[-1]).argmax(axis=1) == np.array(yh)).mean())
    print(f"val top-1 {acc:.4f}  top-3 {top3:.4f}  clean-signal accuracy {acc_hard:.4f}")

    out = {
        "version": 1,
        "name": "RagaLens on-device raga model",
        "input": 152,
        "classes": [r["id"] for r in classes],
        "classNames": [r["name"] for r in classes],
        "layers": [
            {"W": np.round(W, 5).tolist(), "b": np.round(b, 5).tolist()} for W, b in layers
        ],
        "metrics": {
            "synthetic_val_top1": round(acc, 4),
            "synthetic_val_top3": round(top3, 4),
            "clean_signal_accuracy": round(acc_hard, 4),
            "samples_per_class": SAMPLES_PER_CLASS,
        },
    }
    MODEL.write_text(json.dumps(out, separators=(",", ":")))
    print("wrote", MODEL, f"({MODEL.stat().st_size / 1024:.0f} KB)")


if __name__ == "__main__":
    main()
