#!/usr/bin/env python3
"""Fetch only the parts of the Saraga 1.5 Carnatic zip we need.

The Zenodo zip is 14.4 GB because it also contains 9.1 GB of multitrack stems
(ghatam, mridangam, violin, ...). RagaLens training only needs the concert mix
(the mp3s), the pitch tracks, tonics and metadata, which together are ~5.2 GB.
This script reads the zip's central directory over HTTP Range requests and
downloads just those members in parallel, skipping __MACOSX forks and stems.

Usage: python training/fetch_saraga_partial.py --dest /content/data/saraga_partial
"""
from __future__ import annotations

import argparse
import os
import struct
import subprocess
import time
import zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

URL = "https://zenodo.org/api/records/4301737/files/saraga1.5_carnatic.zip/content"


def curl_range(start: int, end: int, tries: int = 4, timeout: int = 900) -> bytes:
    last = None
    for attempt in range(tries):
        try:
            r = subprocess.run(
                ["curl", "-sS", "-L", "--fail", "-m", str(timeout), "-r", f"{start}-{end}", URL],
                capture_output=True,
                timeout=timeout + 60,
            )
            if r.returncode == 0 and len(r.stdout) == end - start + 1:
                return r.stdout
            last = (r.returncode, len(r.stdout), r.stderr[-120:])
            if b"429" in r.stderr:
                time.sleep(12 * (attempt + 1))
                continue
        except Exception as e:  # noqa: BLE001
            last = repr(e)
        time.sleep(2.0 * (attempt + 1))
    raise RuntimeError(f"range {start}-{end} failed: {last}")


def read_central_directory():
    # EOCD is in the last 70 KB; fetch a 70 KB tail window.
    # curl cannot ask for "last N bytes" directly with -r -N here, so get the total size first.
    head = subprocess.run(["curl", "-sS", "-I", "-L", URL], capture_output=True, text=True, timeout=60).stdout
    total = None
    for line in head.splitlines():
        if line.lower().startswith("content-length:"):
            total = int(line.split(":", 1)[1].strip())
    if not total:
        raise RuntimeError("could not determine zip size")
    start = max(0, total - 70000)
    tail = curl_range(start, total - 1, timeout=120)
    i = tail.rfind(b"PK\x05\x06")
    if i < 0:
        raise RuntimeError("EOCD not found")
    (_sig, _d, _cd, _nd, _nt, _cd_size, _cd_off, _cl) = struct.unpack("<IHHHHIIH", tail[i : i + 22])
    j = tail.rfind(b"PK\x06\x07")
    if j >= 0:
        e64_off = struct.unpack("<Q", tail[j + 8 : j + 16])[0]
        e64 = curl_range(e64_off, e64_off + 55, timeout=120)
        vals = struct.unpack("<IQHHIIQQQQ", e64[:56])
        cd_size, cd_off = vals[8], vals[9]
    else:
        raise RuntimeError("zip64 locator not found")
    cd = curl_range(cd_off, cd_off + cd_size - 1, timeout=300)
    entries = []
    p = 0
    while p + 46 <= len(cd) and cd[p : p + 4] == b"PK\x01\x02":
        (sig, vmade, vneed, flags, comp, mtime, mdate, crc, csize, usize, nlen, elen, clen2, diskstart, iattr, eattr, lho) = struct.unpack(
            "<IHHHHHHIIIHHHHHII", cd[p : p + 46]
        )
        name = cd[p + 46 : p + 46 + nlen].decode("utf-8", "replace")
        extra = cd[p + 46 + nlen : p + 46 + nlen + elen]
        if usize == 0xFFFFFFFF or csize == 0xFFFFFFFF or lho == 0xFFFFFFFF:
            q = 0
            while q + 4 <= len(extra):
                hid, hsz = struct.unpack("<HH", extra[q : q + 4])
                body = extra[q + 4 : q + 4 + hsz]
                if hid == 1:
                    v = list(struct.unpack("<" + "Q" * (hsz // 8), body[: hsz // 8 * 8]))
                    k = 0
                    if usize == 0xFFFFFFFF:
                        usize = v[k]
                        k += 1
                    if csize == 0xFFFFFFFF:
                        csize = v[k]
                        k += 1
                    if lho == 0xFFFFFFFF:
                        lho = v[k]
                        k += 1
                q += 4 + hsz
        entries.append({"name": name, "comp": comp, "csize": csize, "usize": usize, "lho": lho})
        p += 46 + nlen + elen + clen2
    return entries


def wanted(name: str) -> bool:
    if name.startswith("__MACOSX") or os.path.basename(name).startswith("._") or name.endswith("/"):
        return False
    low = name.lower()
    if "multitrack" in low:  # stems: 9.1 GB we do not need
        return False
    return low.endswith(".mp3") or low.endswith(".pitch.txt") or low.endswith(".ctonic.txt") or low.endswith(".json")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dest", default="/content/data/saraga_partial")
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--kinds", choices=["all", "pitch"], default="all",
                    help="all = mix mp3 + pitch + tonic + metadata (5.14 GB); pitch = pitch + tonic + metadata only (0.17 GB, enough for Experiment 1)")
    a = ap.parse_args()
    dest = Path(a.dest)
    dest.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    entries = read_central_directory()
    todo = [e for e in entries if wanted(e["name"])]
    if a.kinds == "pitch":
        todo = [e for e in todo if e["name"].lower().endswith((".pitch.txt", ".ctonic.txt", ".json"))]
    total_c = sum(e["csize"] for e in todo)
    print(f"zip members: {len(entries)}; needed: {len(todo)} ({total_c / 1e9:.2f} GB compressed) -> {dest}", flush=True)

    def fetch_one(e):
        out = dest / e["name"]
        if out.exists() and out.stat().st_size == e["usize"]:
            return e["csize"], True, None
        try:
            # Single range request: local header + name + extra (<=256 bytes here) + data.
            name_len = len(e["name"].encode("utf-8"))
            buf = curl_range(e["lho"], e["lho"] + 30 + name_len + 256 + e["csize"] - 1)
            nlen, elen = struct.unpack("<HH", buf[26:30])
            extra_len = 30 + nlen + elen
            if extra_len + e["csize"] > len(buf):
                buf = curl_range(e["lho"], e["lho"] + extra_len + e["csize"] - 1)
            raw = buf[extra_len : extra_len + e["csize"]]
            if e["comp"] == 8:
                data = zlib.decompress(raw, -15)
            elif e["comp"] == 0:
                data = raw
            else:
                return e["csize"], False, f"compression {e['comp']}"
            if len(data) != e["usize"]:
                return e["csize"], False, f"size mismatch {len(data)} != {e['usize']}"
            out.parent.mkdir(parents=True, exist_ok=True)
            tmp = out.with_suffix(out.suffix + ".part")
            tmp.write_bytes(data)
            tmp.replace(out)
            if e["usize"] < 200_000:
                time.sleep(0.15)  # be gentle on Zenodo for the many small metadata files
            return e["csize"], True, None
        except Exception as ex:  # noqa: BLE001
            return e["csize"], False, f"{type(ex).__name__}: {ex}"

    done_bytes = 0
    ok = 0
    bad = []
    with ThreadPoolExecutor(max_workers=a.workers) as pool:
        for i, (cs, success, err) in enumerate(pool.map(fetch_one, todo), 1):
            done_bytes += cs
            if success:
                ok += 1
            else:
                bad.append((todo[i - 1]["name"], err))
            if i % 10 == 0 or i == len(todo):
                el = max(0.1, time.time() - t0)
                print(
                    f"[partial] {i}/{len(todo)} files ok={ok} bad={len(bad)} {done_bytes / 1e9:.2f}/{total_c / 1e9:.2f} GB "
                    f"{done_bytes / 1e6 / el:.1f} MB/s elapsed {el:.0f}s",
                    flush=True,
                )
                if bad:
                    print("   last failure:", bad[-1], flush=True)
    bad_names = [name for name, _ in bad]
    for round_no in range(1, 4):
        if not bad_names:
            break
        print(f"retry round {round_no}: {len(bad_names)} failed members, waiting 15s first...", flush=True)
        time.sleep(15)
        still = []
        for name in bad_names:
            e = next(x for x in todo if x["name"] == name)
            _, success, err = fetch_one(e)
            if success:
                ok += 1
            else:
                still.append(name)
                print("   still failed:", name, err, flush=True)
        bad_names = still
    print(f"[partial] done: {ok}/{len(todo)} files in {time.time() - t0:.0f}s", flush=True)


if __name__ == "__main__":
    main()
