#!/usr/bin/env python3
"""Experiment 2 — I-JEPA-style self-supervised audio encoder on real Carnatic audio.

Self-supervised pretraining on Saraga 1.5 Carnatic audio (no labels): a ViT
context encoder sees ~half of the patches of a tonic-aligned log-frequency
spectrogram (144 bins = 4 per semitone x 3 octaves around Sa, 8 s windows) and
predicts the representations that an EMA target encoder computes for the masked
patches. A classifier is then fine-tuned on the raga labels, and compared with
the identical classifier trained from scratch (no pretraining).

Also extracts the same tonic-aligned spectrogram cache used by the JEPA and the
scratch baseline. Requires: torch, librosa, soundfile.
"""
from __future__ import annotations

import argparse
import copy
import json
import math
import os
import time
from collections import Counter, defaultdict
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

from saraga_common import RagaMap, find_tracks, pick_test_concerts

SEED = 20261226
SR = 16000
HOP = 500  # 32 frames/s
N_FFT = 1024
N_BINS = 144  # 4 bins/semitone, -12..+24 semitones around Sa
BINS_PER_SEMI = 4
ST_MIN = -12
WIN = 256  # 8 s
PATCH = 16
GH, GW = N_BINS // PATCH, WIN // PATCH  # 9 x 16 = 144 patches


# ---------------------------------------------------------------- spectrogram cache
def _spec_worker(args):
    mp3, tonic, out_path, minutes_cap = args
    if Path(out_path).exists():
        try:
            a = np.load(out_path, mmap_mode="r")
            if a.ndim == 2 and a.shape[1] == N_BINS and a.shape[0] > 0:
                return out_path, int(a.shape[0]), None
        except Exception:
            pass
    try:
        import librosa

        y, _ = librosa.load(mp3, sr=SR, mono=True, duration=minutes_cap * 60.0 if minutes_cap else None)
        if y.size < SR * 2:
            return out_path, 0, "too short"
        S = np.abs(librosa.stft(y, n_fft=N_FFT, hop_length=HOP, center=True)) ** 2  # (freq, time)
        freqs = librosa.fft_frequencies(sr=SR, n_fft=N_FFT)
        # triangular interpolation onto the 144 tonic-aligned log-frequency bins
        cols = []
        rows = []
        vals = []
        for j, f in enumerate(freqs):
            if f <= 0:
                continue
            u = (math.log2(f / tonic) - ST_MIN) * BINS_PER_SEMI
            if u < 0 or u > N_BINS - 1:
                continue
            i0 = int(math.floor(u))
            fr = u - i0
            cols.append(i0)
            rows.append(j)
            vals.append(1.0 - fr)
            if i0 + 1 < N_BINS and fr > 0:
                cols.append(i0 + 1)
                rows.append(j)
                vals.append(fr)
        M = np.zeros((len(freqs), N_BINS), dtype=np.float32)
        np.add.at(M, (np.array(rows), np.array(cols)), np.array(vals, dtype=np.float32))
        spec = (S.T.astype(np.float32) @ M)  # (T, 144)
        spec = np.log1p(spec * 1000.0).astype(np.float16)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        np.save(out_path, spec)
        return out_path, int(spec.shape[0]), None
    except Exception as e:  # noqa: BLE001
        return out_path, 0, f"{type(e).__name__}: {e}"


def build_spec_cache(tracks, spec_dir: Path, minutes_cap=8.0, workers=2):
    spec_dir.mkdir(parents=True, exist_ok=True)
    jobs = []
    for tr in tracks:
        if not tr.get("mp3_path") or not tr.get("tonic_hz"):
            continue
        safe = "".join(c if c.isalnum() else "_" for c in tr["id"])[:150]
        jobs.append((tr["mp3_path"], float(tr["tonic_hz"]), str(spec_dir / f"{safe}.npy"), minutes_cap))
    print(f"[spec] {len(jobs)} tracks to cache (a few already cached will be skipped)", flush=True)
    t0 = time.time()
    done = 0
    errors = []
    if workers <= 1:
        it = map(_spec_worker, jobs)
        pool = None
    else:
        pool = ProcessPoolExecutor(max_workers=workers)
        it = pool.map(_spec_worker, jobs)
    for path, frames, err in it:
        done += 1
        if err:
            errors.append((path, err))
        if done % 10 == 0 or done == len(jobs):
            print(f"[spec] {done}/{len(jobs)} tracks, {time.time() - t0:.0f}s, errors {len(errors)}", flush=True)
            if errors:
                print("   last error:", errors[-1], flush=True)
    if pool is not None:
        pool.shutdown()
    return errors


# ----------------------------------------------------------------------- torch model
def build_torch(device):
    import torch
    import torch.nn as nn

    class ViTEncoder(nn.Module):
        def __init__(self, dim=128, depth=4, heads=4, mlp=4):
            super().__init__()
            self.patch = nn.Conv2d(1, dim, kernel_size=PATCH, stride=PATCH)
            self.pos = nn.Parameter(torch.randn(1, GH * GW, dim) * 0.02)
            layer = nn.TransformerEncoderLayer(
                d_model=dim, nhead=heads, dim_feedforward=dim * mlp, dropout=0.0, activation="gelu", batch_first=True, norm_first=True
            )
            self.enc = nn.TransformerEncoder(layer, num_layers=depth, enable_nested_tensor=False)
            self.norm = nn.LayerNorm(dim)

        def forward(self, x, idx=None):
            # x: (B, 1, 144, 256) -> tokens (B, 144, dim)
            t = self.patch(x).flatten(2).transpose(1, 2)
            t = t + self.pos
            if idx is not None:
                # gather per-sample subset: idx (B, n)
                b = torch.arange(t.shape[0], device=t.device)[:, None]
                t = t[b, idx]
            return self.norm(self.enc(t))

    class Predictor(nn.Module):
        def __init__(self, dim=128, depth=2):
            super().__init__()
            self.mask = nn.Parameter(torch.zeros(1, GH * GW, dim))
            layer = nn.TransformerEncoderLayer(
                d_model=dim, nhead=4, dim_feedforward=dim * 4, dropout=0.0, activation="gelu", batch_first=True, norm_first=True
            )
            self.enc = nn.TransformerEncoder(layer, num_layers=depth, enable_nested_tensor=False)
            self.norm = nn.LayerNorm(dim)
            self.out = nn.Linear(dim, dim)

        def forward(self, ctx, tgt_idx, pos):
            # ctx already carries its positional embedding from the context encoder;
            # mask tokens get learned vectors plus the positional embedding of the patch they predict.
            B = ctx.shape[0]
            b = torch.arange(B, device=ctx.device)[:, None]
            pos_full = pos.expand(B, -1, -1)
            m = self.mask.expand(B, -1, -1)[b, tgt_idx] + pos_full[b, tgt_idx]
            z = self.norm(self.enc(torch.cat([ctx, m], dim=1)))
            return self.out(z[:, ctx.shape[1] :])

    def sample_mask(gen, B, device):
        """Block-wise masks: 3-5 random blocks covering roughly half of the 9x16 patch grid.

        Returns per-sample index tensors: context (visible) positions first, then target
        (masked) positions, truncated to the smallest count in the batch so they stack.
        """
        mask = np.zeros((B, GH, GW), dtype=bool)
        for b in range(B):
            # Retry until the blocks cover 40-65% of the grid, so every sample in the
            # batch contributes a similar number of context and target tokens.
            for _attempt in range(6):
                mask[b] = False
                n_blocks = int(torch.randint(3, 6, (1,), generator=gen).item())
                for _ in range(n_blocks):
                    h = int(torch.randint(1, 4, (1,), generator=gen).item())
                    w = int(torch.randint(2, 7, (1,), generator=gen).item())
                    y0 = int(torch.randint(0, GH - h + 1, (1,), generator=gen).item())
                    x0 = int(torch.randint(0, GW - w + 1, (1,), generator=gen).item())
                    mask[b, y0 : y0 + h, x0 : x0 + w] = True
                frac = float(mask[b].mean())
                if 0.40 <= frac <= 0.65:
                    break
                if frac > 0.65 or frac < 0.40:
                    mask[b] = False
                    cols = torch.randperm(GW, generator=gen)[: 7].numpy()  # 7/16 cols ~ 44%
                    mask[b][:, cols] = True
                    break
        m = torch.from_numpy(mask.reshape(B, -1)).to(device)  # True = masked (target)
        ctx_order = torch.argsort(m.int(), dim=1, stable=True)        # False (context) first
        tgt_order = torch.argsort((~m).int(), dim=1, stable=True)      # True (target) first
        nc = int((~m).sum(1).min().item())
        nt = int(m.sum(1).min().item())
        return ctx_order[:, :nc], tgt_order[:, :nt], nc, nt

    return ViTEncoder, Predictor, sample_mask


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default="/content/data/saraga1.5_carnatic/saraga1.5_carnatic")
    ap.add_argument("--work", default="/content/work")
    ap.add_argument("--out", default=None)
    ap.add_argument("--minutes-cap", type=float, default=8.0)
    ap.add_argument("--spec-workers", type=int, default=2)
    ap.add_argument("--pretrain-steps", type=int, default=1500)
    ap.add_argument("--batch", type=int, default=48)
    ap.add_argument("--probe-steps", type=int, default=350)
    ap.add_argument("--finetune-steps", type=int, default=450)
    ap.add_argument("--eval-windows", type=int, default=24)
    ap.add_argument("--skip-spec", action="store_true")
    a = ap.parse_args()
    work = Path(a.work)
    out = Path(a.out or work / "audio_model")
    out.mkdir(parents=True, exist_ok=True)
    spec_dir = work / "spec"

    import torch
    import torch.nn.functional as F

    torch.manual_seed(SEED)
    np.random.seed(SEED)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print(f"torch {torch.__version__} device={device}", flush=True)
    if torch.cuda.is_available():
        print("gpu:", torch.cuda.get_device_name(0), flush=True)

    # ---- index & cache ---------------------------------------------------------
    index_path = work / "index.json"
    if index_path.exists():
        tracks = json.loads(index_path.read_text())
    else:
        rm = RagaMap()
        tracks = find_tracks(a.data)
        for t in tracks:
            t["raga_id"] = rm.map(t["raga_raw"])
        index_path.write_text(json.dumps(tracks, indent=1))
    if not a.skip_spec:
        errs = build_spec_cache(tracks, spec_dir, a.minutes_cap, a.spec_workers)
        print("spec cache errors:", len(errs), flush=True)

    # map cached spectrograms back to tracks
    def safe_name(tid):
        return "".join(c if c.isalnum() else "_" for c in tid)[:150]

    usable = []
    for t in tracks:
        if not t.get("mp3_path") or not t.get("tonic_hz"):
            continue
        p = spec_dir / f"{safe_name(t['id'])}.npy"
        if p.exists():
            try:
                n = np.load(p, mmap_mode="r").shape[0]
            except Exception:
                continue
            if n > WIN * 2:
                t["_spec"] = str(p)
                t["_frames"] = int(n)
                usable.append(t)
    print(f"tracks with cached spectrogram: {len(usable)}", flush=True)
    labelled = [t for t in usable if t.get("raga_id")]
    classes = sorted({t["raga_id"] for t in labelled})
    cls_idx = {c: i for i, c in enumerate(classes)}
    K = len(classes)
    concerts = sorted({t["concert"] for t in usable})
    test_c = set(pick_test_concerts(concerts, every=5))
    rest = [c for c in concerts if c not in test_c]
    val_c = set(c for i, c in enumerate(rest) if i % 4 == 3)
    train_tracks = [t for t in usable if t["concert"] not in test_c and t["concert"] not in val_c]
    val_tracks = [t for t in labelled if t["concert"] in val_c]
    test_tracks = [t for t in labelled if t["concert"] in test_c]
    train_lab = [t for t in labelled if t["concert"] not in test_c and t["concert"] not in val_c]
    print(f"concerts: train {len(concert_set(train_tracks))} val {len(val_c)} test {len(test_c)}; pretrain tracks {len(train_tracks)}; labelled train/val/test {len(train_lab)}/{len(val_tracks)}/{len(test_tracks)}; classes {K}", flush=True)
    seen = {t["raga_id"] for t in train_lab}

    cache = {}

    def spec_of(t):
        p = t["_spec"]
        if p not in cache:
            cache[p] = np.load(p, mmap_mode="r")
            if len(cache) > 80:
                for k in list(cache.keys())[:20]:
                    cache.pop(k, None)
        return cache[p]

    def random_windows(track_list, n, rng, labelled_only=False):
        xb = np.zeros((n, 1, N_BINS, WIN), dtype=np.float32)
        yb = np.zeros(n, dtype=np.int64)
        tb = []
        for i in range(n):
            for _ in range(20):
                t = track_list[rng.integers(0, len(track_list))]
                if labelled_only and not t.get("raga_id"):
                    continue
                s = spec_of(t)
                start = int(rng.integers(0, max(1, s.shape[0] - WIN)))
                w = np.asarray(s[start : start + WIN], dtype=np.float32)
                if w.shape[0] < WIN:
                    w = np.pad(w, ((0, WIN - w.shape[0]), (0, 0)))
                break
            w = (w - w.mean()) / (w.std() + 1e-5)
            xb[i, 0] = w.T
            yb[i] = cls_idx[t["raga_id"]] if t.get("raga_id") else -1
            tb.append(t["id"])
        return torch.from_numpy(xb).to(device), torch.from_numpy(yb).to(device), tb

    def make_eval_set(track_list, n_windows):
        """Deterministic windows evenly spread over each track, for track-level eval."""
        items = []
        rng = np.random.default_rng(SEED + 7)
        for t in track_list:
            s = spec_of(t)
            n = s.shape[0]
            starts = np.linspace(0, max(0, n - WIN), min(n_windows, max(1, (n // WIN)))).astype(int)
            for st in starts[:n_windows]:
                w = np.asarray(s[st : st + WIN], dtype=np.float32)
                if w.shape[0] < WIN:
                    w = np.pad(w, ((0, WIN - w.shape[0]), (0, 0)))
                w = (w - w.mean()) / (w.std() + 1e-5)
                items.append((w.T[None], t["id"], t["raga_id"]))
        return items

    def eval_tracks(encoder, head, track_list, n_windows=None):
        encoder.eval()
        head.eval()
        items = make_eval_set(track_list, n_windows or a.eval_windows)
        per_track = defaultdict(list)
        with torch.no_grad():
            for i in range(0, len(items), 64):
                chunk = items[i : i + 64]
                x = torch.from_numpy(np.stack([c[0] for c in chunk])).to(device)
                feat = encoder(x).mean(dim=1)
                probs = F.softmax(head(feat), dim=-1).cpu().numpy()
                for (_, tid, _), p in zip(chunk, probs):
                    per_track[tid].append(p)
        by_label = {t["id"]: t["raga_id"] for t in track_list}
        top1 = top3 = top1s = n_seen = 0
        for tid, ps in per_track.items():
            m = np.mean(ps, axis=0)
            order = np.argsort(-m)
            yi = cls_idx.get(by_label[tid], -1)
            if yi < 0:
                continue
            ok1 = int(order[0] == yi)
            ok3 = int(yi in order[:3])
            top1 += ok1
            top3 += ok3
            if by_label[tid] in seen:
                n_seen += 1
                top1s += ok1
        n = len(per_track)
        return {
            "tracks": n,
            "track_top1": top1 / max(1, n),
            "track_top3": top3 / max(1, n),
            "tracks_seen_in_train": n_seen,
            "track_top1_seen": top1s / max(1, n_seen),
        }

    ViTEncoder, Predictor, sample_mask = build_torch(device)

    # ---- 1. JEPA-style self-supervised pretraining -----------------------------
    print(f"\n[1] JEPA-style pretraining: {a.pretrain_steps} steps, batch {a.batch}", flush=True)
    ctx_enc = ViTEncoder().to(device)
    tgt_enc = copy.deepcopy(ctx_enc).to(device)
    for p in tgt_enc.parameters():
        p.requires_grad_(False)
    pred = Predictor().to(device)
    opt = torch.optim.AdamW(list(ctx_enc.parameters()) + list(pred.parameters()), lr=1.5e-3, weight_decay=0.05)
    gen = torch.Generator().manual_seed(SEED)
    rng = np.random.default_rng(SEED)
    t0 = time.time()
    running = 0.0
    for step in range(1, a.pretrain_steps + 1):
        xb, _, _ = random_windows(train_tracks, a.batch, rng)
        ctx_idx, tgt_idx, nc, nt = sample_mask(gen, xb.shape[0], device)
        with torch.no_grad():
            full = tgt_enc(xb)  # (B, 144, dim)
            b = torch.arange(xb.shape[0], device=device)[:, None]
            target = full[b, tgt_idx]  # (B, nt, dim)
            target = (target - target.mean(-1, keepdim=True)) / (target.std(-1, keepdim=True) + 1e-4)
        ctx_tokens = ctx_enc(xb, ctx_idx)  # (B, nc, dim) with pos added
        pred_tokens = pred(ctx_tokens, tgt_idx, ctx_enc.pos)
        loss = F.smooth_l1_loss(pred_tokens, target)
        opt.zero_grad(set_to_none=True)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(list(ctx_enc.parameters()) + list(pred.parameters()), 1.0)
        opt.step()
        # EMA target encoder
        m = 0.996 + (0.999 - 0.996) * min(1.0, step / max(1, a.pretrain_steps))
        with torch.no_grad():
            for pc, pt in zip(ctx_enc.parameters(), tgt_enc.parameters()):
                pt.data.mul_(m).add_(pc.data, alpha=1 - m)
        running += float(loss.item())
        if step % 100 == 0 or step == a.pretrain_steps:
            print(f"  step {step}/{a.pretrain_steps} loss {running / (100 if step % 100 == 0 else step % 100 or 100):.4f} elapsed {time.time() - t0:.0f}s", flush=True)
            running = 0.0
    pretrain_seconds = time.time() - t0

    # ---- 2. classifiers: JEPA-pretrained vs from scratch ------------------------
    import torch.nn as nn

    class Head(nn.Module):
        def __init__(self, dim=128, k=K):
            super().__init__()
            self.norm = nn.LayerNorm(dim)
            self.fc = nn.Linear(dim, k)

        def forward(self, feat):
            return self.fc(self.norm(feat))

    def run_classifier(encoder_init, name):
        enc, head = encoder_init, Head().to(device)
        # (a) linear probe
        for p in enc.parameters():
            p.requires_grad_(False)
        optp = torch.optim.AdamW(head.parameters(), lr=3e-3, weight_decay=1e-4)
        rng2 = np.random.default_rng(SEED + 1)
        for step in range(1, a.probe_steps + 1):
            xb, yb, _ = random_windows(train_lab, min(64, a.batch), rng2)
            with torch.no_grad():
                feat = enc(xb).mean(dim=1)
            loss = F.cross_entropy(head(feat), yb, label_smoothing=0.05)
            optp.zero_grad(set_to_none=True)
            loss.backward()
            optp.step()
        # (b) full fine-tune
        for p in enc.parameters():
            p.requires_grad_(True)
        optf = torch.optim.AdamW(list(enc.parameters()) + list(head.parameters()), lr=1e-4, weight_decay=0.02)
        best = (-1.0, None, None)
        rng3 = np.random.default_rng(SEED + 2)
        for step in range(1, a.finetune_steps + 1):
            xb, yb, _ = random_windows(train_lab, min(32, a.batch), rng3)
            feat = enc(xb).mean(dim=1)
            loss = F.cross_entropy(head(feat), yb, label_smoothing=0.05)
            optf.zero_grad(set_to_none=True)
            loss.backward()
            optf.step()
            if step % 150 == 0 or step == a.finetune_steps:
                va = eval_tracks(enc, head, val_tracks)
                if va["track_top1"] >= best[0]:
                    best = (va["track_top1"], copy.deepcopy(enc.state_dict()), copy.deepcopy(head.state_dict()))
                print(f"  [{name}] step {step} loss {float(loss.item()):.3f} val {json.dumps({k: round(v, 3) for k, v in va.items()})}", flush=True)
        enc.load_state_dict(best[1])
        head.load_state_dict(best[2])
        val = eval_tracks(enc, head, val_tracks)
        test = eval_tracks(enc, head, test_tracks)
        test_seen = [t for t in test_tracks if t["raga_id"] in seen]
        test_seen_eval = eval_tracks(enc, head, test_seen) if test_seen else {}
        print(f"  [{name}] VAL {json.dumps({k: round(v, 3) for k, v in val.items()})}", flush=True)
        print(f"  [{name}] TEST {json.dumps({k: round(v, 3) for k, v in test.items()})}", flush=True)
        if test_seen_eval:
            print(f"  [{name}] TEST(seen classes only) {json.dumps({k: round(v, 3) for k, v in test_seen_eval.items()})}", flush=True)
        return {"val": val, "test": test, "test_seen": test_seen_eval}, enc, head

    print("\n[2] supervised fine-tuning on raga labels (concert-held-out)", flush=True)
    jepa_metrics, jepa_enc, jepa_head = run_classifier(copy.deepcopy(tgt_enc), "JEPA-pretrained")
    scratch_enc = ViTEncoder().to(device)
    scratch_metrics, _, _ = run_classifier(scratch_enc, "from-scratch")

    # ---- 3. save ---------------------------------------------------------------
    metrics = {
        "tracks_pretrain": len(train_tracks),
        "classes": K,
        "split": {"train_tracks": len(train_lab), "val_tracks": len(val_tracks), "test_tracks": len(test_tracks), "val_concerts": sorted(val_c), "test_concerts": sorted(test_c)},
        "pretrain_steps": a.pretrain_steps,
        "pretrain_seconds": round(pretrain_seconds, 1),
        "jepa_pretrained": jepa_metrics,
        "from_scratch": scratch_metrics,
        "note": "Track-level accuracy: mean softmax over up to %d windows per track; test concerts never seen in pretraining or fine-tuning." % a.eval_windows,
    }
    (out / "jepa_metrics.json").write_text(json.dumps(metrics, indent=1))
    try:
        torch.save({"classes": classes, "encoder": jepa_enc.state_dict(), "head": jepa_head.state_dict(), "config": {"dim": 128, "depth": 4, "heads": 4, "bins": N_BINS, "win": WIN}}, out / "jepa_finetuned.pt")
    except Exception as e:  # noqa: BLE001
        print("save checkpoint failed:", e)
    print("\nJEPA SUMMARY:", json.dumps(metrics, indent=1)[:1800], flush=True)
    print("wrote", out / "jepa_metrics.json", flush=True)


def concert_set(tracks):
    return {t["concert"] for t in tracks}


if __name__ == "__main__":
    main()
