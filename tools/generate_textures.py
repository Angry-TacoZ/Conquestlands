"""Generate crisp 512x512 seamless PBR albedo + tangent-space normal maps for Conquestlands.

Outputs:
- game/assets/textures/<name>.png and <name>_normal.png
- art/textures_src/<name>.png (for Krita paint-over workflows)
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


SIZE = 512
ROOT = Path(__file__).resolve().parent.parent
OUT_GAME = ROOT / "game" / "assets" / "textures"
OUT_SRC = ROOT / "art" / "textures_src"


def tileable_fbm(seed: int, octaves=(4, 8, 16, 32, 64), weights=(0.35, 0.25, 0.20, 0.12, 0.08)) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((SIZE, SIZE), dtype=np.float32)
    for freq, weight in zip(octaves, weights):
        grid = rng.random((freq, freq), dtype=np.float32)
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


def height_to_normal(height: np.ndarray, strength: float = 3.2) -> np.ndarray:
    """Periodic Sobel-like height-to-tangent-normal conversion (seamless at edges)."""
    h = height.astype(np.float32)
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(h)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    r = ((nx / norm) * 0.5 + 0.5) * 255.0
    g = ((ny / norm) * 0.5 + 0.5) * 255.0
    b = ((nz / norm) * 0.5 + 0.5) * 255.0
    return np.clip(np.stack([r, g, b], axis=-1), 0, 255).astype(np.uint8)


def save_tex(name: str, rgb: np.ndarray, height: np.ndarray | None = None, normal_strength: float = 3.2) -> None:
    OUT_GAME.mkdir(parents=True, exist_ok=True)
    OUT_SRC.mkdir(parents=True, exist_ok=True)
    img = Image.fromarray(rgb, mode="RGB")
    img.save(OUT_GAME / f"{name}.png")
    img.save(OUT_SRC / f"{name}.png")
    if height is not None:
        nrm = height_to_normal(height, normal_strength)
        Image.fromarray(nrm, mode="RGB").save(OUT_GAME / f"{name}_normal.png")


def make_grass() -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(101)
    n_macro = tileable_fbm(101, (4, 8, 16), (0.5, 0.3, 0.2))
    n_micro = tileable_fbm(102, (32, 64, 128), (0.4, 0.35, 0.25))
    height = 0.45 * n_macro + 0.55 * n_micro
    rgb = mix_rgb(0.65 * n_macro + 0.35 * n_micro, (46, 68, 30), (74, 102, 44), (104, 128, 56))

    # Draw ~2800 crisp tileable grass blade strokes on both albedo and height
    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((height * 255).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)
    for _ in range(2800):
        x = int(rng.integers(0, SIZE))
        y = int(rng.integers(0, SIZE))
        length = int(rng.integers(6, 15))
        tilt = int(rng.integers(-4, 5))
        shade = rng.random()
        if shade < 0.35:
            col = (52, 78, 33)
        elif shade < 0.78:
            col = (88, 118, 50)
        elif shade < 0.94:
            col = (116, 140, 64)
        else:
            col = (138, 134, 72) # warm dry grass blade
        h_val = int(145 + shade * 100)
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if -20 <= x + ox <= SIZE + 20 and -20 <= y + oy <= SIZE + 20:
                    draw_c.line([x + ox, y + oy, x + ox + tilt, y + oy - length], fill=col, width=1)
                    draw_h.line([x + ox, y + oy, x + ox + tilt, y + oy - length], fill=h_val, width=1)

    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_dirt_path() -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(155)
    n1 = tileable_fbm(151, (6, 14, 32, 64), (0.35, 0.30, 0.20, 0.15))
    n2 = tileable_fbm(152, (24, 64, 128), (0.4, 0.35, 0.25))
    height = 0.55 * n1 + 0.45 * n2
    rgb = mix_rgb(height, (78, 58, 40), (114, 88, 62), (144, 116, 84))

    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((height * 255).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)
    for _ in range(450):
        x = int(rng.integers(0, SIZE))
        y = int(rng.integers(0, SIZE))
        r = int(rng.integers(2, 6))
        tone = int(rng.integers(95, 165))
        col = (tone, int(tone * 0.88), int(tone * 0.74))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if -10 <= x + ox <= SIZE + 10 and -10 <= y + oy <= SIZE + 10:
                    draw_c.ellipse([x + ox - r, y + oy - r, x + ox + r, y + oy + r], fill=col)
                    draw_h.ellipse([x + ox - r, y + oy - r, x + ox + r, y + oy + r], fill=215)
    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_foliage() -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(180)
    n = tileable_fbm(181, (8, 20, 48), (0.45, 0.35, 0.20))
    rgb = mix_rgb(n, (28, 52, 24), (48, 84, 36), (76, 116, 48))
    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((n * 255).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)
    for _ in range(2200):
        x = int(rng.integers(0, SIZE))
        y = int(rng.integers(0, SIZE))
        dx = int(rng.integers(-6, 7))
        dy = int(rng.integers(5, 13))
        shade = rng.random()
        col = (34, 64, 26) if shade < 0.4 else ((62, 102, 42) if shade < 0.85 else (86, 128, 54))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if -16 <= x + ox <= SIZE + 16 and -16 <= y + oy <= SIZE + 16:
                    draw_c.line([x + ox, y + oy, x + ox + dx, y + oy + dy], fill=col, width=2)
                    draw_h.line([x + ox, y + oy, x + ox + dx, y + oy + dy], fill=int(130 + shade * 110), width=2)
    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_stone() -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(201, (6, 14, 32, 64), (0.40, 0.30, 0.18, 0.12))
    strata = np.abs(tileable_fbm(202, (8, 20, 48), (0.5, 0.3, 0.2)) - 0.5) * 2.0
    height = np.clip(n * 0.65 + strata * 0.35, 0.0, 1.0)
    rgb = mix_rgb(height, (68, 72, 78), (118, 122, 126), (166, 168, 170))
    # Subtle warm mineral / moss variation
    moss = tileable_fbm(203, (6, 16), (0.6, 0.4)) > 0.78
    rgb[moss] = np.clip(rgb[moss].astype(np.int16) + np.array([-8, 8, -10]), 0, 255).astype(np.uint8)
    return rgb, height


def make_ore(base_dark, base_mid, base_light, vein_a, vein_b, seed: int) -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(seed, (6, 14, 32, 64))
    strata = np.abs(tileable_fbm(seed + 5, (8, 20, 48), (0.5, 0.3, 0.2)) - 0.5) * 2.0
    base_h = np.clip(n * 0.68 + strata * 0.32, 0.0, 1.0)
    stone = mix_rgb(base_h, base_dark, base_mid, base_light)
    vein_mask = tileable_fbm(seed + 10, (6, 12, 24), (0.5, 0.3, 0.2))
    spark = tileable_fbm(seed + 20, (16, 32, 64), (0.5, 0.3, 0.2))
    ore_a = vein_mask > 0.67
    ore_b = (vein_mask > 0.59) & (vein_mask <= 0.67) & (spark > 0.50)
    stone[ore_a] = vein_a
    stone[ore_b] = vein_b
    height = np.where(ore_a, np.clip(base_h + 0.28, 0.0, 1.0), base_h)
    return stone, height


def make_wood_bark() -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(301, (8, 20, 48, 96), (0.35, 0.30, 0.20, 0.15))
    x = np.linspace(0, 16 * np.pi, SIZE, endpoint=False)[None, :]
    ridges = np.sin(x + n * 5.0) * 0.5 + 0.5
    height = np.clip(ridges * 0.62 + n * 0.38, 0.0, 1.0)
    return mix_rgb(height, (52, 34, 21), (92, 62, 39), (132, 92, 58)), height


def make_wood_plank() -> tuple[np.ndarray, np.ndarray]:
    # Stretch noise vertically along planks so grain runs along Y
    rng = np.random.default_rng(305)
    n_base = tileable_fbm(305, (6, 16, 40), (0.5, 0.3, 0.2))
    x = np.linspace(0, 28 * np.pi, SIZE, endpoint=False)[None, :]
    grain = (np.sin(x + n_base * 6.0) * 0.5 + 0.5) * 0.45 + n_base * 0.55
    rgb = mix_rgb(grain, (92, 62, 36), (138, 96, 56), (176, 132, 82))

    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((grain * 210 + 30).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)

    plank_w = SIZE // 4
    for i in range(4):
        x0 = i * plank_w
        draw_c.rectangle([x0, 0, x0 + 4, SIZE], fill=(56, 38, 22))
        draw_c.line([x0 + 5, 0, x0 + 5, SIZE], fill=(180, 140, 88), width=1)
        draw_h.rectangle([x0, 0, x0 + 4, SIZE], fill=40)

    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_bronze_metal() -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(401, (8, 20, 48, 96), (0.35, 0.30, 0.20, 0.15))
    hammered = np.abs(tileable_fbm(402, (16, 32), (0.6, 0.4)) - 0.5) * 2.0
    height = np.clip(n * 0.55 + hammered * 0.45, 0.0, 1.0)
    rgb = mix_rgb(height, (112, 68, 28), (188, 128, 58), (242, 192, 114))
    return rgb, height


def make_hide_leather() -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(501, (8, 24, 64), (0.35, 0.35, 0.30))
    pebble = tileable_fbm(502, (32, 64), (0.55, 0.45))
    height = np.clip(0.55 * n + 0.45 * pebble, 0.0, 1.0)
    rgb = mix_rgb(height, (88, 50, 28), (138, 86, 48), (178, 118, 70))
    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((height * 220).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)
    for pos in range(16, SIZE - 16, 22):
        for y in (18, SIZE - 18):
            draw_c.line([pos, y, pos + 11, y], fill=(228, 202, 158), width=3)
            draw_h.line([pos, y, pos + 11, y], fill=245, width=3)
    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_stone_brick() -> tuple[np.ndarray, np.ndarray]:
    n = tileable_fbm(601, (8, 20, 48), (0.45, 0.35, 0.20))
    rgb = mix_rgb(n, (76, 80, 86), (122, 126, 132), (164, 166, 170))
    img = Image.fromarray(rgb, mode="RGB")
    h_img = Image.fromarray((n * 160 + 80).astype(np.uint8), mode="L")
    draw_c = ImageDraw.Draw(img)
    draw_h = ImageDraw.Draw(h_img)
    rows, cols = 4, 4
    rh, cw = SIZE // rows, SIZE // cols
    for r in range(rows):
        y = r * rh
        draw_c.rectangle([0, y, SIZE, y + 7], fill=(44, 46, 52))
        draw_c.line([0, y + 8, SIZE, y + 8], fill=(172, 174, 178), width=2)
        draw_h.rectangle([0, y, SIZE, y + 7], fill=20)
        offset = (cw // 2) if (r % 2 == 1) else 0
        for c in range(cols + 1):
            x = (c * cw + offset) % SIZE
            draw_c.rectangle([x, y, x + 7, y + rh], fill=(44, 46, 52))
            draw_h.rectangle([x, y, x + 7, y + rh], fill=20)
    # Riveted bronze trim band
    draw_c.rectangle([0, 0, SIZE, 28], fill=(184, 124, 56))
    draw_c.rectangle([0, 28, SIZE, 34], fill=(96, 60, 24))
    draw_h.rectangle([0, 0, SIZE, 28], fill=235)
    for rx in range(20, SIZE, 48):
        draw_c.ellipse([rx - 4, 10, rx + 4, 18], fill=(238, 188, 114))
        draw_h.ellipse([rx - 4, 10, rx + 4, 18], fill=255)
    return np.asarray(img, dtype=np.uint8), np.asarray(h_img, dtype=np.float32) / 255.0


def make_banner(c_dark, c_mid, c_light, seed: int) -> np.ndarray:
    n = tileable_fbm(seed, (4, 12, 28), (0.5, 0.3, 0.2))
    rgb = mix_rgb(n, c_dark, c_mid, c_light)
    img = Image.fromarray(rgb, mode="RGB").filter(ImageFilter.GaussianBlur(radius=0.6))
    return np.asarray(img, dtype=np.uint8)


def main() -> None:
    pbr_textures = {
        "grass": (make_grass(), 2.8),
        "dirt_path": (make_dirt_path(), 3.2),
        "foliage": (make_foliage(), 2.6),
        "stone": (make_stone(), 3.8),
        "wood_bark": (make_wood_bark(), 3.8),
        "wood_plank": (make_wood_plank(), 3.4),
        "copper_ore": (make_ore((62, 64, 70), (104, 108, 114), (146, 148, 152), (218, 108, 44), (72, 172, 142), 701), 4.0),
        "tin_ore": (make_ore((48, 54, 62), (82, 90, 102), (122, 130, 142), (202, 218, 234), (146, 170, 198), 702), 4.0),
        "bronze_metal": (make_bronze_metal(), 2.6),
        "hide_leather": (make_hide_leather(), 3.0),
        "stone_brick": (make_stone_brick(), 4.2),
    }
    for name, ((rgb, height), strength) in pbr_textures.items():
        save_tex(name, rgb, height, strength)

    banners = {
        "team_red": make_banner((138, 28, 28), (206, 52, 46), (242, 108, 86), 801),
        "team_blue": make_banner((28, 66, 144), (50, 118, 214), (108, 178, 246), 802),
        "node_neutral": make_banner((118, 122, 130), (186, 190, 198), (234, 236, 240), 803),
    }
    for name, rgb in banners.items():
        save_tex(name, rgb, None)

    print(f"Generated {len(pbr_textures)} PBR albedo+normal pairs and {len(banners)} banner textures")


if __name__ == "__main__":
    main()
