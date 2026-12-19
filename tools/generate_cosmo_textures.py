"""Generate crisp shared textures for Conquestlands' Cosmo Tree Gen forest:
1. bark_birch.png (512x512 RGB, seamlessly tileable organic papery white birch bark)
2. branchlet_autumn.png (190x296 RGBA, preserving exact alpha mask & twig stems from branchlet_01.png
   while smoothly remapping ALL leaf pixels into rich golden-yellow/amber/burnt-orange autumn tones)
"""
from pathlib import Path
import colorsys
import math
import random
from PIL import Image, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_BRANCHLET = REPO_ROOT / "game/addons/cosmo_tree_gen/textures/branchlet_01.png"
OUT_DIR = REPO_ROOT / "game/assets/models/cosmo_trees"


def _hash2(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _tile_noise(u: float, v: float, freq_x: int, freq_y: int, seed: int) -> float:
    x = u * freq_x
    y = v * freq_y
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    fx = x - ix
    fy = y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    x0, x1 = ix % freq_x, (ix + 1) % freq_x
    y0, y1 = iy % freq_y, (iy + 1) % freq_y
    a = _hash2(x0, y0, seed)
    b = _hash2(x1, y0, seed)
    c = _hash2(x0, y1, seed)
    d = _hash2(x1, y1, seed)
    return (a * (1.0 - ux) + b * ux) * (1.0 - uy) + (c * (1.0 - ux) + d * ux) * uy


def generate_bark_birch(out_path: Path, size: int = 512) -> None:
    """Organic seamlessly tileable silver-birch bark using anisotropic multi-octave value noise."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        v = y / size
        for x in range(size):
            u = x / size
            # Pale papery cream base with gentle vertical & horizontal tonal variation
            base_n = (
                _tile_noise(u, v, 4, 4, 11) * 0.55
                + _tile_noise(u, v, 10, 14, 23) * 0.30
                + _tile_noise(u, v, 24, 32, 37) * 0.15
            )
            # Anisotropic horizontal lenticel ridges (wide in X, thin in Y)
            lent_a = _tile_noise(u, v, 10, 72, 51)
            lent_b = _tile_noise(u, v, 22, 128, 67)
            lent_mask = lent_a * 0.65 + lent_b * 0.35
            lent = max(0.0, (lent_mask - 0.69) / 0.20)
            lent = min(1.0, lent * lent)

            # Soft papery peeling bands (warm beige-tan)
            peel_n = _tile_noise(u, v, 6, 36, 83) * 0.7 + _tile_noise(u, v, 16, 64, 97) * 0.3
            peel = max(0.0, min(1.0, (peel_n - 0.60) / 0.22))

            # Organic weathered dark knot patches (irregular noise clusters, NOT geometric polygons)
            knot_region = _tile_noise(u, v, 4, 10, 131) * 0.62 + _tile_noise(u, v, 10, 26, 149) * 0.38
            knot_detail = _tile_noise(u, v, 20, 48, 163)
            knot = max(0.0, min(1.0, (knot_region - 0.73) / 0.14)) * (0.65 + 0.35 * knot_detail)

            dark = min(1.0, max(lent * 0.78, knot * 0.90))
            warm_base = 224.0 + (base_n - 0.5) * 28.0
            r = warm_base - peel * 30.0
            g = (warm_base - 4.0) - peel * 34.0
            b = (warm_base - 14.0) - peel * 38.0

            # Blend toward charcoal-brown bark markings
            r = r * (1.0 - dark) + 52.0 * dark
            g = g * (1.0 - dark) + 46.0 * dark
            b = b * (1.0 - dark) + 40.0 * dark

            px[x, y] = (
                max(0, min(255, int(r))),
                max(0, min(255, int(g))),
                max(0, min(255, int(b))),
            )

    img = img.filter(ImageFilter.GaussianBlur(radius=0.35))
    img.save(out_path, "PNG")
    print(f"Saved {out_path} ({img.size}, {img.mode})")


def generate_branchlet_autumn(src_path: Path, out_path: Path) -> None:
    """Smooth HSV-based autumn remap: preserves woody twig stems & exact alpha mask while turning all foliage gold/amber/orange."""
    src = Image.open(src_path).convert("RGBA")
    w, h = src.size
    out = Image.new("RGBA", (w, h))
    spx = src.load()
    opx = out.load()

    for y in range(h):
        wave = 0.5 + 0.5 * math.sin(y * 0.05 + math.cos(y * 0.021) * 1.3)
        for x in range(w):
            r, g, b, a = spx[x, y]
            if a == 0:
                opx[x, y] = (0, 0, 0, 0)
                continue

            rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
            hue, sat, val = colorsys.rgb_to_hsv(rf, gf, bf)
            hue_deg = hue * 360.0

            # Smooth leaf weight: green-yellow foliage hues (50..165 deg) with noticeable saturation;
            # excludes dark brown/grey woody twigs & thorns cleanly without speckled hard edges.
            if hue_deg < 48.0 or hue_deg > 170.0:
                hue_w = 0.0
            elif hue_deg < 66.0:
                hue_w = (hue_deg - 48.0) / 18.0
            elif hue_deg > 152.0:
                hue_w = (170.0 - hue_deg) / 18.0
            else:
                hue_w = 1.0
            sat_w = min(1.0, max(0.0, (sat - 0.14) / 0.22))
            val_w = min(1.0, max(0.0, (val - 0.10) / 0.18))
            leaf_w = hue_w * sat_w * val_w

            local_mix = 0.5 + 0.5 * math.sin(x * 0.075 + y * 0.042)
            t = min(1.0, max(0.0, 0.45 * wave + 0.55 * local_mix))
            # Remap hue cleanly to rich burnt-orange (20 deg) -> sunlit golden-yellow (45 deg)
            target_hue = (20.0 + 25.0 * t) / 360.0
            target_sat = min(0.92, max(0.72, sat * 1.15))
            # Lift dark leaf shadows slightly so canopies glow warmly in sunlight
            target_val = min(0.98, max(0.32, val * 1.28 + 0.08))
            tr, tg, tb = colorsys.hsv_to_rgb(target_hue, target_sat, target_val)

            nr = rf * (1.0 - leaf_w) + tr * leaf_w
            ng = gf * (1.0 - leaf_w) + tg * leaf_w
            nb = bf * (1.0 - leaf_w) + tb * leaf_w
            opx[x, y] = (
                max(0, min(255, int(nr * 255.0))),
                max(0, min(255, int(ng * 255.0))),
                max(0, min(255, int(nb * 255.0))),
                a,
            )

    out.save(out_path, "PNG")
    print(f"Saved {out_path} ({out.size}, {out.mode})")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generate_bark_birch(OUT_DIR / "bark_birch.png", size=512)
    generate_branchlet_autumn(SRC_BRANCHLET, OUT_DIR / "branchlet_autumn.png")


if __name__ == "__main__":
    main()
