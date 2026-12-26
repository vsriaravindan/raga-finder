#!/usr/bin/env python3
"""Zip the training outputs and upload them to a temporary file host so the
local machine can fetch them (printed as ARTIFACT_URL=<direct link>)."""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import zipfile
from pathlib import Path

WANT_NAMES = {
    "pitch_metrics.json",
    "saraga_pitch_model.json",
    "model_saraga_finetuned.json",
    "jepa_metrics.json",
    "jepa_finetuned.pt",
    "index.json",
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default="/content/work")
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    work = Path(a.work)
    out = Path(a.out or work / "ragalens_results.zip")
    files = [p for p in work.rglob("*") if p.is_file() and p.name in WANT_NAMES and "spec" not in p.parts]
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for p in files:
            z.write(p, str(p.relative_to(work)))
    data = out.read_bytes()
    sha = hashlib.sha256(data).hexdigest()
    print(f"ARTIFACTS_ZIP size={len(data)} sha256={sha} files={[str(p.relative_to(work)) for p in files]}")
    direct = None
    try:
        import requests

        r = requests.post("https://tmpfiles.org/api/v1/upload", files={"file": ("ragalens_results.zip", data)}, timeout=120)
        url = r.json()["data"]["url"]
        page = requests.get(url, timeout=60).text
        m = re.search(r'https://tmpfiles\.org/dl/[^"\']+', page)
        direct = m.group(0) if m else url.replace("tmpfiles.org/", "tmpfiles.org/dl/")
        print("ARTIFACT_URL=" + direct)
    except Exception as e:  # noqa: BLE001
        print("upload failed:", type(e).__name__, str(e)[:200])
    (work / "artifact_url.txt").write_text(direct or "")


if __name__ == "__main__":
    main()
