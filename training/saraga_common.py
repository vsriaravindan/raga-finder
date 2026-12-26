"""Shared helpers for the Saraga real-data training scripts (training/).

Dataset: Saraga 1.5 Carnatic (CompMusic, Zenodo record 4301737, CC BY-NC-SA 4.0).
Per track it ships:
  <T>.json            metadata (raaga list, title, length in ms, artists)
  <T>.ctonic.txt      tonic (Sa) in Hz
  <T>.pitch.txt       two columns: time (s) at 225 Hz, predominant pitch in Hz (0 = unvoiced)
  <T>.mp3 (or <T>.mp3.mp3, plus multitrack-*.mp3 when available)
"""
from __future__ import annotations

import difflib
import json
import os
import re
import unicodedata
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
RAGAS_JSON = ROOT / "assets" / "data" / "ragas.json"
MODEL_JSON = ROOT / "assets" / "data" / "model.json"

# Spelling differences between Saraga's common_name and our catalogue ids.
MANUAL_ALIASES = {
    "thodi": "todi",
    "kamas": "khamas",
    "kamboji": "kambhoji",
    "dvijavanti": "dwijavanthi",
    "sankarabharanam": "shankarabharanam",
    "karnataka devagandhari": "devagandhari",
    "ananda bhairavi": "anandabhairavi",
    "gaula": "gowla",
    "lalitha": "lalita",
    "kadanakutuhulam": "kathanakuthuhalam",
    "kalavathi": "kalavati",
    "navroj": "navaroj",
    "kedaragaula": "kedaragowla",
    "kalgada": "kalkada",
    "gambhira nata": "nattai",
    "nilambari": "neelambari",
    "nata": "nattai",
    "madhyamavathi": "madhyamavathi",
    "saurashtram": "sowrashtram",
    "thilang": "tilang",
    "natakuranji": "nattaikurinji",
    "yadhukulakamboji": "yadukulakambhoji",
    "riti gaula": "reethigowla",
    "kamavardani": "panthuvarali",
    "dhanashri": "dhanashree",
    "vagadeeswari": "vageeshwari",
    "senchurutti": "chenjurutti",
    "surati": "surutti",
    "saurastram": "sowrashtram",
    "jonpuri": "jaunpuri",
    "sriranjani": "shreeranjani",
    "purnacandrika": "poornachandrika",
    "bhusavali": "bhooshavali",
    "des": "desh",
    "dhanasri": "dhanashree",
    "sencurutti": "chenjurutti",
    "kamavardanipantuvarali": "panthuvarali",
}

# Rows in our 13-column directional representation (S..N3, S').
POSITION_LABELS = ["S", "R1", "R2/G1", "R3/G2", "G3", "M1", "M2", "P", "D1", "D2/N1", "D3/N2", "N3", "S'"]


def _fold(s: str) -> str:
    """Fold IAST diacritics (Kamās -> kamas, Tōḍi -> todi, ṁ -> m) to ASCII."""
    return unicodedata.normalize("NFKD", s or "").encode("ascii", "ignore").decode().lower()


def _norm(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", _fold(s))


class RagaMap:
    """Maps a Saraga raga name onto one of RagaLens' 951 catalogue ids (or None)."""

    def __init__(self, ragas_path: Path | str = RAGAS_JSON):
        self.ragas = json.loads(Path(ragas_path).read_text())
        self.valid_ids = {r["id"] for r in self.ragas}
        self.by_norm: dict[str, str] = {}
        for r in self.ragas:
            for n in [r["id"], r["name"]] + list(r.get("aliases") or []):
                self.by_norm.setdefault(_norm(n), r["id"])
        self.alias_norm = {_norm(k): v for k, v in MANUAL_ALIASES.items() if v in self.valid_ids}

    def map(self, raw: str | None) -> str | None:
        raw = (raw or "").strip()
        if not raw:
            return None
        low = raw.lower()
        if low in MANUAL_ALIASES and MANUAL_ALIASES[low] in self.valid_ids:
            return MANUAL_ALIASES[low]
        k = _norm(raw)
        if k in self.alias_norm:
            return self.alias_norm[k]
        if k in self.by_norm:
            return self.by_norm[k]
        # Only fuzzy-match longer names, to avoid mapping short names (sama, sri) wrongly.
        if len(k) < 5:
            return None
        hit = difflib.get_close_matches(k, list(self.by_norm.keys()), n=1, cutoff=0.88)
        return self.by_norm[hit[0]] if hit else None


def find_tracks(root: Path | str) -> list[dict]:
    """One record per Saraga track directory (ignores __MACOSX resource forks)."""
    root = Path(root)
    tracks = []
    for d in sorted({p.parent for p in root.rglob("*.json")}):
        if "__MACOSX" in d.parts:
            continue
        js = [p for p in d.glob("*.json") if not p.name.startswith("._")]
        if len(js) != 1:
            continue
        try:
            meta = json.loads(js[0].read_text())
        except Exception:
            continue
        mp3s = [p for p in d.glob("*.mp3") if not p.name.startswith("._") and "multitrack" not in p.name]
        ctonic = [p for p in d.glob("*.ctonic.txt") if not p.name.startswith("._")]
        pitch = [p for p in d.glob("*.pitch.txt") if not p.name.startswith("._")]
        tonic = None
        if ctonic:
            try:
                tonic = float(ctonic[0].read_text().strip().split()[0])
            except Exception:
                tonic = None
        rs = meta.get("raaga") or []
        raw = ""
        if rs:
            raw = str(rs[0].get("common_name") or rs[0].get("name") or "")
        rel = str(d.relative_to(root))
        tracks.append(
            {
                "id": rel.replace(os.sep, "/"),
                "concert": rel.split(os.sep)[0],
                "title": meta.get("title") or d.name,
                "raga_raw": raw,
                "length_ms": meta.get("length"),
                "tonic_hz": tonic,
                "pitch_path": str(pitch[0]) if pitch else None,
                "mp3_path": str(mp3s[0]) if mp3s else None,
            }
        )
    return tracks


def pick_test_concerts(concerts: list[str], every: int = 5) -> list[str]:
    """Deterministic ~20% concert-level holdout (whole concerts, never split)."""
    cs = sorted(set(concerts))
    test = [c for i, c in enumerate(cs) if i % every == (every - 1)]
    if not test and cs:
        test = [cs[-1]]
    return test


def load_pitch(path: str) -> tuple[np.ndarray, np.ndarray]:
    """Return (time_seconds, hz) arrays from a Saraga .pitch.txt file."""
    txt = Path(path).read_text()
    arr = np.fromstring(txt, sep=" ", dtype=np.float64)
    if arr.size % 2 != 0:
        arr = arr[:-1]
    arr = arr.reshape(-1, 2)
    return arr[:, 0], arr[:, 1]


def features_from_pitch(
    time_s: np.ndarray,
    hz: np.ndarray,
    tonic_hz: float,
    *,
    step: int = 4,
    max_frames: int | None = None,
) -> tuple[np.ndarray, int]:
    """Build the same 152-number input RagaLens' on-device model reads.

    Pitch files are 225 Hz; every `step`-th sample (~56 Hz) is kept so the slope
    window (+/-2 frames, ~70 ms) matches the app's 16 kHz / 256-hop tracker.
    Layout: L1-normalised asc[13], desc[13], scale[12]; peak-normalised views;
    then the same three sets binarised at 0.30 and 0.60  -> 38 * 4 = 152.
    """
    if tonic_hz is None or tonic_hz <= 0:
        return np.zeros(152, dtype=np.float32), 0
    t = time_s[::step]
    f = hz[::step]
    if max_frames is not None:
        t = t[:max_frames]
        f = f[:max_frames]
    n = f.size
    voiced = f > 0
    cents = np.zeros(n, dtype=np.float64)
    cents[voiced] = 6900.0 + 1200.0 * np.log2(f[voiced] / 440.0)
    tonic_cents = 6900.0 + 1200.0 * np.log2(tonic_hz / 440.0)

    asc = np.zeros(13, dtype=np.float64)
    desc = np.zeros(13, dtype=np.float64)
    scale = np.zeros(12, dtype=np.float64)
    last_dir = 1
    last_voiced_t = -10.0
    voiced_count = 0
    idx = np.nonzero(voiced)[0]
    for i in idx:
        ti = t[i]
        if ti - last_voiced_t > 0.35:
            last_dir = 1
        last_voiced_t = ti
        d = 0.0
        if 2 <= i < n - 2 and voiced[i - 2] and voiced[i + 2]:
            if (ti - t[i - 2]) <= 0.09 and (t[i + 2] - ti) <= 0.09:
                d = cents[i + 2] - cents[i - 2]
        if d > 15.0:
            direction = 1
        elif d < -15.0:
            direction = -1
        else:
            direction = last_dir
        last_dir = direction
        rel = (cents[i] - tonic_cents) % 1200.0
        p = rel / 100.0
        pos = 12 if p >= 11.5 else int(round(p)) % 12
        pc = int(round(p)) % 12
        if direction > 0:
            asc[pos] += 1.0
        else:
            desc[pos] += 1.0
        scale[pc] += 1.0
        voiced_count += 1

    def l1(v):
        s = v.sum()
        return v / s if s > 0 else np.full_like(v, 1.0 / len(v))

    def peak(v):
        m = v.max()
        return v / m if m > 0 else np.zeros_like(v)

    pa, pd, ps = peak(asc).astype(np.float32), peak(desc).astype(np.float32), peak(scale).astype(np.float32)
    out = [
        l1(asc).astype(np.float32),
        l1(desc).astype(np.float32),
        l1(scale).astype(np.float32),
        pa,
        pd,
        ps,
        (pa >= 0.30).astype(np.float32),
        (pd >= 0.30).astype(np.float32),
        (ps >= 0.30).astype(np.float32),
        (pa >= 0.60).astype(np.float32),
        (pd >= 0.60).astype(np.float32),
        (ps >= 0.60).astype(np.float32),
    ]
    return np.concatenate(out).astype(np.float32), voiced_count


def model_input_from_hists(asc, desc, scale) -> np.ndarray:
    """Same 152-number transform as features_from_pitch, from raw histograms."""
    asc = np.asarray(asc, dtype=np.float64)
    desc = np.asarray(desc, dtype=np.float64)
    scale = np.asarray(scale, dtype=np.float64)

    def l1(v):
        s = v.sum()
        return v / s if s > 0 else np.full_like(v, 1.0 / len(v))

    def peak(v):
        m = v.max()
        return v / m if m > 0 else np.zeros_like(v)

    pa, pd, ps = peak(asc).astype(np.float32), peak(desc).astype(np.float32), peak(scale).astype(np.float32)
    return np.concatenate(
        [
            l1(asc).astype(np.float32),
            l1(desc).astype(np.float32),
            l1(scale).astype(np.float32),
            pa,
            pd,
            ps,
            (pa >= 0.30).astype(np.float32),
            (pd >= 0.30).astype(np.float32),
            (ps >= 0.30).astype(np.float32),
            (pa >= 0.60).astype(np.float32),
            (pd >= 0.60).astype(np.float32),
            (ps >= 0.60).astype(np.float32),
        ]
    ).astype(np.float32)
