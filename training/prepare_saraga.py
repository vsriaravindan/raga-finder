#!/usr/bin/env python3
"""Index the Saraga 1.5 Carnatic zip: per track raga (raw + mapped id), tonic, paths, durations.

Usage: python training/prepare_saraga.py --data <saraga1.5_carnatic dir> --work <work dir>
Writes <work>/index.json and prints a short report.
"""
from __future__ import annotations

import argparse
import collections
import json
from pathlib import Path

from saraga_common import RagaMap, find_tracks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="folder containing the concert folders (…/saraga1.5_carnatic)")
    ap.add_argument("--work", default="/content/work")
    a = ap.parse_args()
    work = Path(a.work)
    work.mkdir(parents=True, exist_ok=True)
    rm = RagaMap()
    tracks = find_tracks(a.data)
    for t in tracks:
        t["raga_id"] = rm.map(t["raga_raw"])
        if t["length_ms"]:
            t["duration_s"] = round(t["length_ms"] / 1000.0, 1)
    (work / "index.json").write_text(json.dumps(tracks, indent=1))
    print(f"tracks: {len(tracks)}  concerts: {len({t['concert'] for t in tracks})}")
    print(f"with mp3: {sum(1 for t in tracks if t['mp3_path'])}  with pitch: {sum(1 for t in tracks if t['pitch_path'])}  with tonic: {sum(1 for t in tracks if t['tonic_hz'])}")
    mapped = [t for t in tracks if t["raga_id"]]
    print(f"mapped to RagaLens catalogue: {len(mapped)} tracks, {len({t['raga_id'] for t in mapped})} ragas")
    c = collections.Counter(t["raga_id"] for t in mapped)
    print("top classes:", c.most_common(15))
    unl = collections.Counter(t["raga_raw"] for t in tracks if not t["raga_id"])
    print("unmapped:", unl.most_common(15))


if __name__ == "__main__":
    main()
