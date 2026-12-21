"""Generate carved-oak, hammered-bronze, and painted 9-slice HUD chrome for Conquestlands.

Outputs deterministic 2x-supersampled downsampled RGBA PNGs to game/assets/ui/:
- hud_banner_top.png      (96x64)  - Top match banner frame
- hud_plate_panel.png     (96x96)  - Modal plaque frame
- hud_slot_frame.png      (80x80)  - Recessed iron-and-oak slot frame
- hud_slot_active.png     (80x80)  - Burnished gold active slot / level medallion frame
- hud_bar_trough.png      (64x28)  - Recessed dark iron-rimmed vital bar trough
- hud_bar_hp_fill.png     (64x24)  - Painted crimson health bar fill
- hud_bar_stam_fill.png   (64x24)  - Painted forest-emerald stamina bar fill
- hud_bar_xp_fill.png     (64x24)  - Painted antique-gold XP bar fill
- hud_node_gem.png        (48x48)  - Neutral diamond-cut territory crest (tinted via self_modulate)
- hud_crosshair.png       (32x32)  - Subtle antique-gold hollow diamond reticle
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "game" / "assets" / "ui"


def _wood_grain(w: int, h: int, base_rgb, grain_rgb, seed: int = 11, alpha: int = 248) -> Image.Image:
    rng = np.random.default_rng(seed)
    y = np.linspace(0.0, 1.0, h)[:, None]
    x = np.linspace(0.0, 1.0, w)[None, :]
    wave = (
        np.sin(y * 34.0 + np.sin(x * 7.5 + seed) * 0.9) * 0.5
        + np.sin(y * 79.0 - x * 4.0) * 0.25
        + rng.normal(0.0, 0.08, (h, w))
    )
    t = np.clip(0.45 + wave * 0.35, 0.0, 1.0)
    # Subtle warm center lift, darker top/bottom plank bevel
    vignette = 1.0 - 0.28 * np.abs(y * 2.0 - 1.0) ** 1.6
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    for c in range(3):
        val = (base_rgb[c] * (1.0 - t) + grain_rgb[c] * t) * vignette
        arr[:, :, c] = np.clip(val, 0, 255).astype(np.uint8)
    arr[:, :, 3] = alpha
    return Image.fromarray(arr, mode="RGBA")


def _draw_rivet(d: ImageDraw.ImageDraw, cx: int, cy: int, r: int, gold: bool = False) -> None:
    d.ellipse([cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1], fill=(18, 13, 10, 255))
    rim = (196, 152, 74, 255) if gold else (142, 108, 66, 255)
    hi = (248, 224, 156, 255) if gold else (210, 174, 118, 255)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rim)
    d.ellipse([cx - max(1, r - 2), cy - max(1, r - 2), cx + max(1, r // 2), cy + max(1, r // 2)], fill=hi)


def _rounded_mask(w: int, h: int, radius: int) -> Image.Image:
    m = Image.new("L", (w, h), 0)
    dm = ImageDraw.Draw(m)
    dm.rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    return m


def _apply_frame(
    size: tuple[int, int],
    radius: int,
    base_rgb,
    grain_rgb,
    outer_border_col,
    inner_trim_col,
    dark_groove_col,
    gold_rivets: bool = False,
    seed: int = 1,
    alpha: int = 248,
    rim_width: int = 6,
    rivet_inset: int = 12,
    rivet_radius: int = 4,
    corner_notches: bool = False,
) -> Image.Image:
    w, h = size[0] * 2, size[1] * 2
    r = radius * 2
    rw = rim_width * 2
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    wood = _wood_grain(w, h, base_rgb, grain_rgb, seed=seed, alpha=alpha)
    mask = _rounded_mask(w, h, r)
    canvas.paste(wood, (0, 0), mask)
    d = ImageDraw.Draw(canvas)

    # Outer dark inked outline
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=r, outline=(18, 13, 10, 255), width=max(2, rw // 3))
    # Hammered bronze / iron main bevel border
    d.rounded_rectangle([2, 2, w - 3, h - 3], radius=max(2, r - 2), outline=outer_border_col, width=max(4, rw - 2))
    # Top-edge specular glint across the metal border
    d.line([(r, 5), (w - r, 5)], fill=(255, 240, 200, 120), width=2)
    # Dark inner groove
    in1 = rw
    d.rounded_rectangle([in1, in1, w - 1 - in1, h - 1 - in1], radius=max(2, r - in1), outline=dark_groove_col, width=3)
    # Fine gilded / iron inner fillet
    in2 = rw + 5
    d.rounded_rectangle([in2, in2, w - 1 - in2, h - 1 - in2], radius=max(2, r - in2), outline=inner_trim_col, width=2)

    if corner_notches:
        nc = 14
        col = inner_trim_col
        for sx, sy, dx, dy in ((in2, in2, 1, 1), (w - 1 - in2, in2, -1, 1), (in2, h - 1 - in2, 1, -1), (w - 1 - in2, h - 1 - in2, -1, -1)):
            d.line([(sx, sy + dy * nc), (sx + dx * nc, sy)], fill=col, width=3)

    ri = rivet_inset * 2
    rr = rivet_radius * 2
    for cx, cy in ((ri, ri), (w - ri, ri), (ri, h - ri), (w - ri, h - ri)):
        _draw_rivet(d, cx, cy, rr, gold=gold_rivets)

    return canvas.resize(size, Image.Resampling.LANCZOS)


def _make_bar_trough(size=(64, 28)) -> Image.Image:
    w, h = size[0] * 2, size[1] * 2
    r = 10
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=(19, 15, 13, 245))
    # Bronze/iron rim
    d.rounded_rectangle([1, 1, w - 2, h - 2], radius=r - 1, outline=(126, 98, 62, 255), width=4)
    d.rounded_rectangle([5, 5, w - 6, h - 6], radius=max(2, r - 4), fill=(26, 20, 17, 245), outline=(10, 8, 7, 255), width=2)
    # Recessed top inner shadow
    d.line([(12, 8), (w - 12, 8)], fill=(8, 6, 5, 180), width=4)
    return img.resize(size, Image.Resampling.LANCZOS)


def _make_bar_fill(top_rgb, mid_rgb, bot_rgb, size=(64, 24)) -> Image.Image:
    w, h = size[0] * 2, size[1] * 2
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    for y in range(h):
        t = y / max(1, h - 1)
        if t < 0.42:
            k = t / 0.42
            rgb = [top_rgb[c] * (1.0 - k) + mid_rgb[c] * k for c in range(3)]
        else:
            k = (t - 0.42) / 0.58
            rgb = [mid_rgb[c] * (1.0 - k) + bot_rgb[c] * k for c in range(3)]
        arr[y, :, 0] = int(np.clip(rgb[0], 0, 255))
        arr[y, :, 1] = int(np.clip(rgb[1], 0, 255))
        arr[y, :, 2] = int(np.clip(rgb[2], 0, 255))
        arr[y, :, 3] = 255
    img = Image.fromarray(arr, mode="RGBA")
    mask = _rounded_mask(w, h, 7)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    d = ImageDraw.Draw(out)
    # Painted highlight streak near upper edge
    d.line([(8, 6), (w - 8, 6)], fill=(255, 248, 224, 115), width=3)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=7, outline=(255, 226, 170, 58), width=2)
    return out.resize(size, Image.Resampling.LANCZOS)


def _make_node_gem(size=(48, 48)) -> Image.Image:
    w, h = size[0] * 2, size[1] * 2
    cx, cy = w // 2, h // 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Dark outer drop-edge diamond
    outer = [(cx, 4), (w - 4, cy), (cx, h - 4), (4, cy)]
    d.polygon(outer, fill=(22, 16, 12, 255))
    # Neutral white/silver bezel diamond so self_modulate cleanly tints team colors
    mid = [(cx, 10), (w - 10, cy), (cx, h - 10), (10, cy)]
    d.polygon(mid, fill=(208, 210, 216, 255))
    # Faceted inner gem (upper-left bright, lower-right deeper for crisp bevel)
    inner_top = [(cx, 17), (w - 17, cy), (cx, cy)]
    inner_left = [(cx, 17), (cx, cy), (17, cy)]
    inner_right = [(w - 17, cy), (cx, h - 17), (cx, cy)]
    inner_bot = [(17, cy), (cx, cy), (cx, h - 17)]
    d.polygon(inner_top, fill=(255, 255, 255, 255))
    d.polygon(inner_left, fill=(238, 240, 244, 255))
    d.polygon(inner_right, fill=(182, 186, 196, 255))
    d.polygon(inner_bot, fill=(156, 160, 172, 255))
    d.line(mid + [mid[0]], fill=(30, 24, 18, 220), width=3)
    d.line([(cx, 17), (w - 17, cy), (cx, h - 17), (17, cy), (cx, 17)], fill=(255, 255, 255, 190), width=2)
    return img.resize(size, Image.Resampling.LANCZOS)


def _make_crosshair(size=(32, 32)) -> Image.Image:
    w, h = size[0] * 2, size[1] * 2
    cx, cy = w // 2, h // 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [(cx, cy - 12), (cx + 12, cy), (cx, cy + 12), (cx - 12, cy)]
    d.line(pts + [pts[0]], fill=(18, 14, 10, 220), width=7, joint="curve")
    d.line(pts + [pts[0]], fill=(246, 214, 126, 235), width=3, joint="curve")
    d.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=(255, 244, 200, 240))
    return img.resize(size, Image.Resampling.LANCZOS)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    assets = {
        "hud_banner_top.png": _apply_frame(
            (96, 64),
            radius=10,
            base_rgb=(42, 30, 21),
            grain_rgb=(68, 49, 34),
            outer_border_col=(168, 126, 64, 255),
            inner_trim_col=(214, 172, 92, 220),
            dark_groove_col=(20, 14, 10, 255),
            gold_rivets=True,
            seed=17,
            alpha=244,
            rim_width=4,
            rivet_inset=9,
            rivet_radius=3,
        ),
        "hud_plate_panel.png": _apply_frame(
            (96, 96),
            radius=10,
            base_rgb=(36, 27, 20),
            grain_rgb=(58, 43, 31),
            outer_border_col=(154, 114, 58, 255),
            inner_trim_col=(196, 152, 82, 205),
            dark_groove_col=(16, 11, 8, 255),
            gold_rivets=True,
            seed=31,
            alpha=252,
            rim_width=5,
            rivet_inset=10,
            rivet_radius=3,
            corner_notches=True,
        ),
        "hud_slot_frame.png": _apply_frame(
            (80, 80),
            radius=8,
            base_rgb=(34, 26, 21),
            grain_rgb=(52, 39, 30),
            outer_border_col=(114, 96, 74, 255),
            inner_trim_col=(82, 68, 52, 220),
            dark_groove_col=(14, 10, 8, 255),
            gold_rivets=False,
            seed=43,
            alpha=240,
            rim_width=4,
            rivet_inset=8,
            rivet_radius=2,
        ),
        "hud_slot_active.png": _apply_frame(
            (80, 80),
            radius=8,
            base_rgb=(56, 38, 22),
            grain_rgb=(88, 61, 35),
            outer_border_col=(224, 174, 72, 255),
            inner_trim_col=(252, 226, 144, 245),
            dark_groove_col=(36, 24, 12, 255),
            gold_rivets=True,
            seed=59,
            alpha=250,
            rim_width=5,
            rivet_inset=9,
            rivet_radius=3,
            corner_notches=True,
        ),
        "hud_bar_trough.png": _make_bar_trough((64, 28)),
        "hud_bar_hp_fill.png": _make_bar_fill((236, 86, 70), (192, 38, 34), (118, 20, 22), (64, 24)),
        "hud_bar_stam_fill.png": _make_bar_fill((124, 212, 104), (62, 152, 68), (34, 88, 42), (64, 24)),
        "hud_bar_xp_fill.png": _make_bar_fill((252, 214, 104), (218, 162, 46), (144, 96, 24), (64, 24)),
        "hud_node_gem.png": _make_node_gem((48, 48)),
        "hud_crosshair.png": _make_crosshair((32, 32)),
    }
    for name, img in assets.items():
        img.save(OUT_DIR / name)
        print(f"Saved {name} ({img.size[0]}x{img.size[1]})")
    print(f"Generated {len(assets)} stylized HUD chrome assets in {OUT_DIR}")


if __name__ == "__main__":
    main()
