"""Generate stylized 512x512 seamless textures for Conquestlands.

Writes identical baseline PNGs to both:
- game/assets/textures/ (used directly by Blender & Godot)
- art/textures_src/     (paint-over starting files for Krita)
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


SIZE = 512
ROOT = Path(__file__).resolve().parent.parent
OUT_GAME = ROOT / "game" / "assets" / "textures"
OUT_SRC = ROOT / "art" / "textures_src"


def tileable_fbm(seed: int, octaves=(4, 8, 16, 32), weights=(0.45, 0.3, 0.15, 0.1)) -> np.ndarray:
    """Create a seamless 2D [0, 1] value noise field via periodic bilinear upsampling."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((SIZE, SIZE), dtype=np.float32)
    for freq, weight in zip(octaves, weights):
        grid = rng.random((freq, freq), dtype=np.float32)
        # Tile 3x3 and bilinearly resize then crop center so edges wrap seamlessly
        tiled = np.tile(grid, (3, 3))
        img = Image.fromarray((tiled * 255.0).astype(np.uint8), mode="L")
        up = img.resize((SIZE * 3, SIZE * 3), resample=Image.Resampling.BICUBIC)
        arr = np.asarray(up, dtype=np.float32)[SIZE : SIZE * 2, SIZE : SIZE * 2] / 255.0
        acc += arr * weight
    lo, hi = float(acc.min()), float(acc.max())
    if hi - lo > 1e-6:
        acc = (acc - lo) / (hi - lo)
    return acc


def mix_rgb(n: np.ndarray, c_dark: tuple, c_mid: tuple, c_light: tuple) -> np.ndarray:
    n = np.clip(n, 0.0, 1.0)[..., None]
    d = np.array(c_dark, dtype=np.float32)
    m = np.array(c_mid, dtype=np.float32)
    l = np.array(c_light, dtype=np.float32)
    low = np.clip(n * 2.0, 0.0, 1.0)
    high = np.clip((n - 0.5) * 2.0, 0.0, 1.0)
    rgb = np.where(n < 0.5, d * (1.0 - low) + m * low, m * (1.0 - high) + l * high)
    return np.clip(rgb, 0, 255).astype(np.uint8)


def save_tex(name: str, rgb: np.ndarray) -> None:
    OUT_GAME.mkdir(parents=True, exist_ok=True)
    OUT_SRC.mkdir(parents=True, exist_ok=True)
    img = Image.fromarray(rgb, mode="RGB")
    img.save(OUT_GAME / f"{name}.png")
    img.save(OUT_SRC / f"{name}.png")


def make_grass() -> np.ndarray:
    n1 = tileable_fbm(101, (4, 10, 24, 48), (0.4, 0.3, 0.2, 0.1))
    n2 = tileable_fbm(102, (16, 32, 64), (0.5, 0.3, 0.2))
    blend = 0.7 * n1 + 0.3 * n2
    rgb = mix_rgb(blend, (58, 92, 42), (94, 138, 61), (138, 174, 84))
    # Subtle warm wildflower/dry blade flecks
    fleck = (n2 > 0.84) & (n1 > 0.55)
    rgb[fleck] = np.clip(rgb[fleck].astype(np.int16) + np.array([28, 22, -8]), 0, 255).astype(np.uint8)
    return rgb


def make_stone() -> np.ndarray:
    n = tileable_fbm(201, (4, 8, 20, 40), (0.42, 0.32, 0.16, 0.10))
    cracks = np.abs(tileable_fbm(202, (6, 14, 28), (0.5, 0.3, 0.2)) - 0.5) * 2.0
    val = np.clip(n * 0.75 + cracks * 0.25, 0.0, 1.0)
    rgb = mix_rgb(val, (76, 80, 86), (126, 130, 135), (176, 178, 180))
    return rgb


def make_ore(base_dark, base_mid, base_light, vein_a, vein_b, seed: int) -> np.ndarray:
    stone = mix_rgb(tileable_fbm(seed, (4, 8, 20, 40)), base_dark, base_mid, base_light)
    vein_mask = tileable_fbm(seed + 10, (6, 12, 24), (0.5, 0.3, 0.2))
    spark = tileable_fbm(seed + 20, (12, 24, 48), (0.5, 0.3, 0.2))
    ore_a = vein_mask > 0.68
    ore_b = (vein_mask > 0.60) & (vein_mask <= 0.68) & (spark > 0.52)
    stone[ore_a] = vein_a
    stone[ore_b] = vein_b
    return stone


def make_wood_bark() -> np.ndarray:
    # Stretch vertically for vertical bark ridges
    n = tileable_fbm(301, (8, 16, 32, 64), (0.4, 0.3, 0.2, 0.1))
    x = np.linspace(0, 12 * np.pi, SIZE, endpoint=False)[None, :]
    stripes = (np.sin(x + n * 4.5) * 0.5 + 0.5)
    val = np.clip(stripes * 0.55 + n * 0.45, 0.0, 1.0)
    return mix_rgb(val, (62, 41, 26), (104, 71, 46), (140, 102, 68))


def make_wood_plank() -> np.ndarray:
    n = tileable_fbm(305, (4, 12, 32), (0.5, 0.3, 0.2))
    rgb = mix_rgb(n, (98, 67, 40), (146, 104, 62), (182, 138, 88))
    img = Image.fromarray(rgb, mode="RGB")
    draw = ImageDraw.Draw(img)
    # 4 vertical timber planks with seam grooves and subtle wood knots
    plank_w = SIZE // 4
    for i in range(4):
        x0 = i * plank_w
        draw.rectangle([x0, 0, x0 + 5, SIZE], fill=(56, 37, 22))
        draw.line([x0 + 6, 0, x0 + 6, SIZE], fill=(192, 152, 102), width=2)
    # Horizontal lash band across top/bottom thirds
    for y in (128, 384):
        draw.rectangle([0, y - 4, SIZE, y + 4], fill=(64, 46, 30))
    return np.asarray(img, dtype=np.uint8)


def make_bronze_metal() -> np.ndarray:
    n = tileable_fbm(401, (6, 14, 30, 56), (0.35, 0.3, 0.2, 0.15))
    hammered = np.abs(tileable_fbm(402, (12, 24), (0.6, 0.4)) - 0.5) * 2.0
    val = np.clip(n * 0.65 + hammered * 0.35, 0.0, 1.0)
    return mix_rgb(val, (118, 74, 34), (192, 132, 64), (238, 188, 112))


def make_hide_leather() -> np.ndarray:
    n = tileable_fbm(501, (5, 12, 28, 52), (0.4, 0.3, 0.2, 0.1))
    rgb = mix_rgb(n, (98, 58, 34), (148, 95, 56), (186, 128, 80))
    img = Image.fromarray(rgb, mode="RGB")
    draw = ImageDraw.Draw(img)
    # Decorative stitch border
    for pos in range(16, SIZE - 16, 24):
        draw.line([pos, 18, pos + 12, 18], fill=(224, 198, 156), width=3)
        draw.line([pos, SIZE - 18, pos + 12, SIZE - 18], fill=(224, 198, 156), width=3)
    return np.asarray(img, dtype=np.uint8)


def make_stone_brick() -> np.ndarray:
    n = tileable_fbm(601, (6, 14, 28), (0.5, 0.3, 0.2))
    rgb = mix_rgb(n, (82, 86, 92), (128, 132, 138), (168, 170, 174))
    img = Image.fromarray(rgb, mode="RGB")
    draw = ImageDraw.Draw(img)
    rows = 4
    cols = 4
    rh = SIZE // rows
    cw = SIZE // cols
    for r in range(rows):
        y = r * rh
        draw.rectangle([0, y, SIZE, y + 6], fill=(54, 56, 62))
        offset = (cw // 2) if (r % 2 == 1) else 0
        for c in range(cols + 1):
            x = (c * cw + offset) % SIZE
            draw.rectangle([x, y, x + 6, y + rh], fill=(54, 56, 62))
    # Bronze trim band along top edge
    draw.rectangle([0, 0, SIZE, 28], fill=(184, 124, 56))
    draw.rectangle([0, 28, SIZE, 34], fill=(102, 66, 28))
    return np.asarray(img, dtype=np.uint8)


def make_banner(c_dark, c_mid, c_light, seed: int) -> np.ndarray:
    n = tileable_fbm(seed, (4, 10, 24), (0.5, 0.3, 0.2))
    rgb = mix_rgb(n, c_dark, c_mid, c_light)
    img = Image.fromarray(rgb, mode="RGB").filter(ImageFilter.GaussianBlur(radius=0.8))
    return np.asarray(img, dtype=np.uint8)


def main() -> None:
    textures = {
        "grass": make_grass(),
        "stone": make_stone(),
        "wood_bark": make_wood_bark(),
        "wood_plank": make_wood_plank(),
        "copper_ore": make_ore((66, 68, 72), (110, 112, 118), (150, 152, 156), (214, 108, 46), (76, 168, 138), 701),
        "tin_ore": make_ore((52, 58, 66), (88, 96, 108), (126, 134, 146), (196, 212, 228), (144, 166, 192), 702),
        "bronze_metal": make_bronze_metal(),
        "hide_leather": make_hide_leather(),
        "stone_brick": make_stone_brick(),
        "team_red": make_banner((138, 28, 28), (206, 52, 46), (242, 108, 86), 801),
        "team_blue": make_banner((28, 66, 144), (50, 118, 214), (108, 178, 246), 802),
        "node_neutral": make_banner((118, 122, 130), (186, 190, 198), (234, 236, 240), 803),
    }
    for name, arr in textures.items():
        save_tex(name, arr)
    print(f"Generated {len(textures)} textures in {OUT_GAME} and {OUT_SRC}")


if __name__ == "__main__":
    main()
