#!/usr/bin/env python3
"""Build assets/data/ragas.json for RagaLens.

Sources (research/sources/, fetched by tools/fetch_sources.sh):
  * wiki_janya.txt        - wikitext of Wikipedia "List of Janya ragas" (CC BY-SA 4.0)
  * melakarta_ragas.json  - ragaexplorer-api fixtures (the 72 melakartas)
  * janya_ragas.json      - ragaexplorer-api fixtures (212 common janyas)

The 284 ragas in the curated fixtures are used as-is (they are clean and consistent);
the Wikipedia table fills the rest of the catalogue. Every scale is normalised to
canonical swara tokens (S, R1..N3, S') and validated before it is written.
"""
from __future__ import annotations

import json
import re
import unicodedata
from collections import Counter, OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "research" / "sources"
OUT = ROOT / "assets" / "data" / "ragas.json"
REPORT = ROOT / "research" / "ragas_report.txt"

VALID = {"S", "R1", "R2", "R3", "G1", "G2", "G3", "M1", "M2", "P",
         "D1", "D2", "D3", "N1", "N2", "N3"}
SEMITONE = {"S": 0, "R1": 1, "R2": 2, "G1": 2, "R3": 3, "G2": 3, "G3": 4,
            "M1": 5, "M2": 6, "P": 7, "D1": 8, "D2": 9, "N1": 9, "D3": 10,
            "N2": 10, "N3": 11, "S'": 12}

# A few scales where the public tables disagree or are malformed; these follow the
# forms given by Raga Surabhi / standard references.
SCALE_FIXES = {
    "kambhoji": (["S", "R2", "G3", "M1", "P", "D2", "S'"], ["S'", "N2", "D2", "P", "M1", "G3", "R2", "S"]),
    "kanada": (["S", "R2", "G2", "M1", "D2", "N2", "S'"], ["S'", "N2", "D2", "P", "M1", "G2", "M1", "R2", "S"]),
}

# Common names musicians look for, when a source uses another name.
NAME_OVERRIDES = {
    "mechakalyani": ("Kalyani", ["Mechakalyani"]),
    "mayamalavagoulai": ("Mayamalavagowla", ["Mayamalavagoulai"]),
    "dheerasankarabharanam": ("Shankarabharanam", ["Dheerasankarabharanam", "Sankarabharanam"]),
    "dhirasankarabharanam": ("Shankarabharanam", ["Dhirasankarabharanam", "Dheerasankarabharanam", "Sankarabharanam"]),
    "hanumatodi": ("Todi", ["Hanumatodi"]),
    "kamas": ("Khamas", ["Kamas"]),
    "dwijavanthijujavanthi": ("Dwijavanthi", ["Jujavanthi"]),
    "dwijavanthi": ("Dwijavanthi", ["Jujavanthi"]),
    "dwijavanti": ("Dwijavanthi", ["Jujavanthi", "Dwijavanti"]),
}


def to_ascii(text: str) -> str:
    text = unicodedata.normalize("NFKD", text)
    text = "".join(c for c in text if not unicodedata.combining(c))
    return text.replace("đ", "d").replace("Đ", "D").replace("ø", "o")


def clean_name(raw: str) -> str:
    s = raw.replace("&nbsp;", " ").replace("\u00a0", " ")
    s = re.sub(r"<ref[^>]*>.*?</ref>", "", s, flags=re.S)
    s = re.sub(r"<ref[^>]*/>", "", s)
    s = re.sub(r"\[\[[^\]|]+\|([^\]]+)\]\]", r"\1", s)
    s = re.sub(r"\[\[([^\]]+)\]\]", r"\1", s)
    s = re.sub(r"''+", "", s)
    s = re.sub(r"\{\{[^}]*\}\}", "", s)
    s = re.sub(r"<[^>]+>", "", s)
    s = to_ascii(s)
    s = re.sub(r"\([^)]*\)", "", s)          # (Janaka raga), (Raga created by ...)
    s = re.sub(r"\{[^}]*\}", "", s)           # {Hindustani}
    s = s.replace("|", " ")
    s = re.sub(r"\s+", " ", s).strip(" ,;:-")
    return s


def key_of(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", to_ascii(name).lower())


def display_and_aliases(name: str):
    extra = []
    for sep in (" / ", " or "):
        if sep in name:
            parts = [x.strip() for x in name.split(sep) if x.strip()]
            name, extra = parts[0], parts[1:]
            break
    name = re.split(r"\s+cf\.\s+", name)[0].strip()
    k = key_of(name)
    if k in NAME_OVERRIDES:
        disp, aliases = NAME_OVERRIDES[k]
        return disp, aliases + extra
    return name, extra


def parse_svaras(inner: str):
    toks = []
    for part in inner.split("|"):
        part = part.strip()
        if not part or "=" in part:
            continue
        part = part.replace("&prime;", "'").replace("\u2019", "'").upper()
        for t in part.split():
            if t in ("S'", "S."):
                toks.append("S'")
            elif t in VALID:
                toks.append(t)
            else:
                return None
    return toks


def validate(aro, ava):
    if not aro or not ava:
        return False
    if len(aro) < 2 or len(ava) < 2 or len(aro) > 16 or len(ava) > 16:
        return False
    if "S'" in aro[1:-1] or "S'" in ava[1:-1]:
        return False
    if "S" not in aro and "S'" not in aro:
        return False
    if "S" not in ava and "S'" not in ava:
        return False
    if not any(t not in ("S", "S'") for t in aro) or not any(t not in ("S", "S'") for t in ava):
        return False
    return True


def from_fixture_scale(text: str):
    """Fixture scales look like 'S R2 G3 M1 P D2 N2 S' or 'S N2 D2 P M1 G3 R2 S N3. P. D2. S'."""
    text = re.sub(r"([RGMPDN])\s+(\d)", r"\1\2", text)
    text = re.sub(r"[.,]", " ", text.upper())
    toks = []
    for t in text.split():
        if t in VALID or t == "S":
            toks.append(t)
        elif t == "S'":
            toks.append("S'")
        else:
            return None
    return toks


def parse_wiki_rows(text: str, other: bool):
    out = []
    for m in re.finditer(r"\|-([^\n]*)\n(.*?)(?=\n\|-|\n\|\}\Z|\Z)", text, flags=re.S):
        attrs, body = m.group(1), m.group(2)
        if "{{svaraC" not in body:
            continue
        sv = re.findall(r"\{\{svaraC\|([^}]+)\}\}", body)
        if len(sv) < 2:
            continue
        aro = parse_svaras(sv[0])
        ava = parse_svaras(sv[1])
        name_cell = re.sub(r"^\s*\|", "", body.split("||")[0])
        idm = re.search(r'id="([^"]+)"', attrs)
        txt = clean_name(name_cell)
        num = re.match(r"^(\d{1,2})\s+(.*)$", txt)
        is_mela = (not other) and ("(Janaka raga)" in name_cell or bool(num))
        mel = None
        if is_mela and num:
            mel = int(num.group(1))
            txt = num.group(2).strip()
        out.append({"name": txt, "aro": aro, "ava": ava, "is_mela": is_mela,
                    "mela": mel, "other": other})
    return out


def parse_wiki():
    w = (SRC / "wiki_janya.txt").read_text(encoding="utf-8")
    w = w.replace("|-\n|-style=", "|-style=")   # stray empty row lines before some melakarta rows
    marker = w.find("== Other janyas ==")
    if marker < 0:
        return parse_wiki_rows(w, False)
    return parse_wiki_rows(w[:marker], False) + parse_wiki_rows(w[marker:], True)


def swara_set(seq):
    # Sa and upper Sa are the same pitch class for scale comparison
    return {(0 if SEMITONE[t] == 12 else SEMITONE[t]) for t in seq}


def fixture_key(rec):
    return key_of(clean_name(rec["fields"]["format_name"]))


def main():
    report = []
    rows = parse_wiki()
    report.append(f"Wikipedia rows parsed: {len(rows)}")
    report.append(f"melakarta rows in Wikipedia table: {sum(1 for r in rows if r['is_mela'])}")

    # ---- 1. curated fixture scales (for overlay + cross-check) -------------------
    fx_scales = {}
    fx_mela = {}
    for f, is_mela in (("melakarta_ragas.json", True), ("janya_ragas.json", False)):
        for item in json.loads((SRC / f).read_text()):
            fields = item["fields"]
            raw_name = clean_name(fields["format_name"])
            for nm in {raw_name, *(display_and_aliases(raw_name)[0], *display_and_aliases(raw_name)[1])}:
                k = key_of(nm)
                if not k:
                    continue
                aro = from_fixture_scale(fields["arohanam"])
                ava = from_fixture_scale(fields["avarohanam"])
                if not aro or not ava or not validate(aro, ava):
                    continue
                if is_mela:
                    fx_mela[item["pk"]] = (aro, ava)
                else:
                    fx_scales[k] = (aro, ava, item["pk"])

    # ---- 2. Wikipedia catalogue (primary names and melakarta sections) ---------
    ragas: "OrderedDict[str, dict]" = OrderedDict()
    dropped = []
    cur = None
    num_by_key = {}
    for r in rows:
        if r["is_mela"] and r["mela"]:
            num_by_key[key_of(r["name"])] = r["mela"]

    def make_rec(r, melakarta, source):
        name, aliases = display_and_aliases(r["name"])
        return {
            "key": key_of(name),
            "name": name,
            "aliases": sorted(set(aliases)),
            "arohana": list(r["aro"]),
            "avarohana": list(r["ava"]),
            "melakarta": melakarta,
            "isMelakarta": bool(r["is_mela"]),
            "source": source,
        }

    for r in rows:
        if r["is_mela"]:
            cur = r["mela"] if r["mela"] else num_by_key.get(key_of(r["name"]))
        name, aliases = display_and_aliases(r["name"])
        k = key_of(name)
        if not k or not r["aro"] or not r["ava"] or not validate(r["aro"], r["ava"]):
            dropped.append((name, r["aro"], r["ava"], "invalid"))
            continue
        rec = make_rec(r, None if r.get("other") else cur, "wikipedia")
        if k in ragas:
            prev = ragas[k]
            prev["aliases"] = sorted(set(prev["aliases"]) | set(aliases) | {name} - {prev["name"]})
            if prev["arohana"] != rec["arohana"] or prev["avarohana"] != rec["avarohana"]:
                # a curated fixture with the same name decides between conflicting rows
                fx = fx_scales.get(k)
                if fx and (swara_set(rec["arohana"]) | swara_set(rec["avarohana"])) == (swara_set(fx[0]) | swara_set(fx[1])) \
                        and (swara_set(prev["arohana"]) | swara_set(prev["avarohana"])) != (swara_set(fx[0]) | swara_set(fx[1])):
                    rec["aliases"] = prev["aliases"]
                    ragas[k] = rec
                    dropped.append((prev["name"], prev["arohana"], prev["avarohana"], "superseded by fixture-matching duplicate"))
                else:
                    dropped.append((name, r["aro"], r["ava"], f"duplicate name differs from first '{prev['name']}' entry"))
            continue
        ragas[k] = rec
    report.append(f"Wikipedia ragas kept: {len(ragas)}")

    # ---- 3. overlay curated janya scales where the names agree -------------------
    overlaid = 0
    for k, rec in ragas.items():
        if k in fx_scales:
            aro, ava, _ = fx_scales[k]
            if rec["arohana"] != aro or rec["avarohana"] != ava:
                rec["arohana"], rec["avarohana"] = list(aro), list(ava)
                overlaid += 1
                rec["source"] = "fixture"
    report.append(f"scales taken from curated fixture (same-name janyas): {overlaid}")
    for k, (aro, ava) in SCALE_FIXES.items():
        if k in ragas:
            ragas[k]["arohana"], ragas[k]["avarohana"] = list(aro), list(ava)
            ragas[k]["source"] = "hand-checked"
        else:
            report.append(f"WARNING: SCALE_FIXES key '{k}' not found")

    # ---- 4. melakarta parent for ragas that were outside the sectioned table ----
    melas = sorted([r for r in ragas.values() if r["isMelakarta"] and r["melakarta"]], key=lambda r: r["melakarta"])
    if len(melas) != 72:
        report.append(f"WARNING: expected 72 melakartas, found {len(melas)}")
    before = sum(1 for r in ragas.values() if r["melakarta"] is None)
    for rec in ragas.values():
        if rec["melakarta"] is None:
            s = swara_set(rec["arohana"]) | swara_set(rec["avarohana"])
            for m in melas:
                ms = swara_set(m["arohana"]) | swara_set(m["avarohana"])
                if s <= ms:
                    rec["melakarta"] = m["melakarta"]
                    break
    report.append(f"ragas with no melakarta before fill: {before}; after fill: {sum(1 for r in ragas.values() if r['melakarta'] is None)}")

    # ---- 5. cross-check Wikipedia vs curated fixtures ----------------------------
    agree = total = 0
    disagree = []
    for k, rec in ragas.items():
        fx = fx_scales.get(k)
        if not fx:
            continue
        total += 1
        a = (swara_set(rec["arohana"]), swara_set(rec["avarohana"]))
        b = (swara_set(fx[0]), swara_set(fx[1]))
        if a == b:
            agree += 1
        else:
            disagree.append(rec["name"])
    report.append(f"same-name janyas compared with fixture: {total}; identical scales: {agree}; differing: {len(disagree)} {disagree[:12]}")

    # ---- 6. output ----------------------------------------------------------------
    out = list(ragas.values())
    out.sort(key=lambda r: r["name"].lower())
    data = []
    for rec in out:
        sw = swara_set(rec["arohana"]) | swara_set(rec["avarohana"])
        data.append({
            "id": rec["key"],
            "name": rec["name"],
            "aliases": rec.get("aliases", []),
            "arohana": rec["arohana"],
            "avarohana": rec["avarohana"],
            "melakarta": rec["melakarta"],
            "isMelakarta": rec["isMelakarta"],
            "swaras": sorted(sw),
        })
    report.append(f"FINAL ragas: {len(data)} (melakarta {sum(1 for r in data if r['isMelakarta'])}, janya/other {sum(1 for r in data if not r['isMelakarta'])})")
    report.append(f"dropped rows: {len(dropped)}")
    for d in dropped[:25]:
        report.append(f"  DROP {d[0]}: {d[3]}")
    dup = [k for k, v in Counter(r["name"].lower() for r in data).items() if v > 1]
    report.append(f"duplicate display names: {dup[:10]}")
    report.append("spot checks:")
    for want in ["kalyani", "dwijavanthi", "nalinakanthi", "hamsanadam", "mohanam", "shankarabharanam",
                 "kharaharapriya", "mayamalavagowla", "todi", "bhairavi", "kambhoji", "abheri", "abhogi",
                 "ahiri", "amritavarshini", "andolika", "arabhi", "asaveri", "atana", "bageshri", "sahana",
                 "kanada", "hindolam", "khamas"]:
        hits = [r for r in data if r["id"] == want]
        report.append(f"  {want}: {(' '.join(hits[0]['arohana']) + ' | ' + ' '.join(hits[0]['avarohana']) + ' | mela ' + str(hits[0]['melakarta'])) if hits else 'MISSING'}")
    odd = [r["name"] for r in data if not re.fullmatch(r"[A-Za-z][A-Za-z .'\-/]*", r["name"]) or len(r["name"]) > 34]
    report.append(f"odd names: {odd}")
    nums = sorted({r["melakarta"] for r in data if r["melakarta"]})
    report.append(f"distinct melakarta parents: {len(nums)}; missing numbers: {[n for n in range(1, 73) if n not in nums]}")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    REPORT.write_text("\n".join(report) + "\n", encoding="utf-8")
    print("\n".join(report))


if __name__ == "__main__":
    main()
