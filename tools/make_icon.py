#!/usr/bin/env python3
"""Draw the RagaLens launcher icon (gold ripples + waveform on deep ink)."""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
ASSETS = ROOT / "assets" / "icon"
S = 1024


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def draw_icon(size=S, with_background=True, adaptive_safe=False):
    big = size * 2
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    if with_background:
        # vertical warm-ink gradient with a soft gold glow in the middle
        for y in range(big):
            t = y / big
            col = lerp((30, 25, 18), (13, 11, 9), t)
            d.line([(0, y), (big, y)], fill=col + (255,))
        glow = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        r = int(big * 0.46)
        gd.ellipse([big // 2 - r, big // 2 - r, big // 2 + r, big // 2 + r], fill=(196, 148, 62, 95))
        glow = glow.filter(ImageFilter.GaussianBlur(big * 0.10))
        img.alpha_composite(glow)
        d = ImageDraw.Draw(img)

    cx = cy = big / 2
    scale = 0.72 if adaptive_safe else 1.0

    # concentric gold ripples
    for i, (rad, alpha, width) in enumerate([(0.41, 70, 0.012), (0.335, 115, 0.014), (0.265, 165, 0.016)]):
        rr = big * rad * scale
        d.ellipse(
            [cx - rr, cy - rr, cx + rr, cy + rr],
            outline=(217, 164, 65, alpha),
            width=max(2, int(big * width * scale)),
        )

    # centre medallion
    r = big * 0.185 * scale
    med = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    md = ImageDraw.Draw(med)
    md.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(217, 164, 65, 255))
    # subtle top-left highlight
    hl = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hd.ellipse([cx - r * 1.05, cy - r * 1.1, cx + r * 0.55, cy + r * 0.35], fill=(255, 225, 160, 70))
    hl = hl.filter(ImageFilter.GaussianBlur(big * 0.02))
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    med.alpha_composite(Image.composite(hl, Image.new("RGBA", (big, big), (0, 0, 0, 0)), mask))
    img.alpha_composite(med)

    # waveform bars in deep ink
    bars = [0.30, 0.58, 0.92, 0.66, 0.40]
    bw = big * 0.030 * scale
    gap = big * 0.032 * scale
    total = len(bars) * bw + (len(bars) - 1) * gap
    x = cx - total / 2
    for h in bars:
        bh = big * 0.215 * scale * h
        d.rounded_rectangle([x, cy - bh / 2, x + bw, cy + bh / 2], radius=bw / 2, fill=(24, 19, 12, 255))
        x += bw + gap

    out = img.resize((size, size), Image.LANCZOS)
    if not with_background:
        # adaptive foreground: transparent margins keep the motif inside the safe zone
        return out
    return out


def main():
    ASSETS.mkdir(parents=True, exist_ok=True)
    full = draw_icon(S, with_background=True)
    full.save(ASSETS / "app_icon_1024.png")

    # legacy square launcher icons
    for name, px in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]:
        folder = RES / f"mipmap-{name}"
        folder.mkdir(parents=True, exist_ok=True)
        full.resize((px, px), Image.LANCZOS).convert("RGB").save(folder / "ic_launcher.png")

    # adaptive icon layers: solid ink background + motif in the safe zone
    fg_size = 432
    fg = Image.new("RGBA", (fg_size, fg_size), (0, 0, 0, 0))
    motif = draw_icon(fg_size, with_background=False, adaptive_safe=True)
    # enlarge the motif a little (draw_icon scaled to 0.72) and composite
    fg.alpha_composite(motif.resize((int(fg_size * 1.28), int(fg_size * 1.28)), Image.LANCZOS), dest=(-int(fg_size * 0.14), -int(fg_size * 0.14)))
    nodpi = RES / "drawable-nodpi"
    nodpi.mkdir(parents=True, exist_ok=True)
    fg.save(nodpi / "ic_launcher_foreground.png")

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_bg"/>\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
        '</adaptive-icon>\n'
    )
    colors = RES / "values" / "colors.xml"
    text = colors.read_text()
    if "ic_launcher_bg" not in text:
        text = text.replace("</resources>", '    <color name="ic_launcher_bg">#15110C</color>\n</resources>')
        colors.write_text(text)
    print("icons written")


if __name__ == "__main__":
    main()
