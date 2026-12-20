"""Generate 5 detailed, stylized 2048x2048 seamless RGBA8 PBR texture pairs for Terrain3D v1.1.0:
- Albedo PNGs pack normalized surface height in the Alpha channel (for height-blending & displacement).
- Normal PNGs pack tangent-space RGB normals + true per-pixel roughness in the Alpha channel.

Slots:
  0: t3d_grass    (MeadowGrass — layered turf, moss mounds, curved blades & clover flecks)
  1: t3d_dirt     (DirtTrail — packed earth striations, fine grit & 3D-domed trail pebbles)
  2: t3d_riverbed (RiverPebble — wet silt/sand & dense glossy 3D-domed river cobbles)
  3: t3d_rock     (AlpineRock — stratified shale/granite, Voronoi fracture seams & lichen/moss)
  4: t3d_forest   (ForestFloor — damp humus, moss, twigs/needles & layered curled oak/maple leaves)
"""
from __future__ import annotations

import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "game/assets/terrain/textures"
SIZE = 2048


def tileable_fbm(
    seed: int,
    octaves: tuple[int, ...],
    weights: tuple[float, ...],
    size: int = SIZE,
) -> np.ndarray:
    """Fast periodic FBM noise using 3x3 tiled bicubic upsampling."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    w_sum = float(sum(weights))
    for freq, weight in zip(octaves, weights):
        grid = rng.random((freq, freq), dtype=np.float32)
        tiled = np.tile(grid, (3, 3))
        img = Image.fromarray((tiled * 255.0).astype(np.uint8), mode="L")
        up = img.resize((size * 3, size * 3), resample=Image.Resampling.BICUBIC)
        arr = np.asarray(up, dtype=np.float32)[size : size * 2, size : size * 2] / 255.0
        acc += arr * (weight / w_sum)
    lo, hi = float(acc.min()), float(acc.max())
    if hi - lo > 1e-6:
        acc = (acc - lo) / (hi - lo)
    return acc


def tileable_voronoi(
    seed: int,
    cells: int,
    size: int = SIZE,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Return periodic (f1, f2 - f1 edge distance, cell_id) on a cells x cells jittered grid."""
    rng = np.random.default_rng(seed)
    # Jittered feature points inside each cell
    jx = rng.uniform(0.12, 0.88, size=(cells, cells)).astype(np.float32)
    jy = rng.uniform(0.12, 0.88, size=(cells, cells)).astype(np.float32)
    ids = rng.random((cells, cells), dtype=np.float32)

    coords = np.linspace(0.0, float(cells), size, endpoint=False, dtype=np.float32)
    gy, gx = np.meshgrid(coords, coords, indexing="ij")
    ci = np.floor(gx).astype(np.int32) % cells
    cj = np.floor(gy).astype(np.int32) % cells

    f1 = np.full((size, size), 10.0, dtype=np.float32)
    f2 = np.full((size, size), 10.0, dtype=np.float32)
    cid = np.zeros((size, size), dtype=np.float32)

    for dj in (-1, 0, 1):
        nj = (cj + dj) % cells
        for di in (-1, 0, 1):
            ni = (ci + di) % cells
            px = (np.floor(gx) + di) + jx[nj, ni]
            py = (np.floor(gy) + dj) + jy[nj, ni]
            d = np.sqrt((gx - px) ** 2 + (gy - py) ** 2)
            mask1 = d < f1
            f2 = np.where(mask1, f1, np.minimum(f2, d))
            cid = np.where(mask1, ids[nj, ni], cid)
            f1 = np.where(mask1, d, f1)

    return f1, (f2 - f1), cid


def mix_rgb(
    t: np.ndarray,
    c_dark: tuple[float, float, float],
    c_mid: tuple[float, float, float],
    c_light: tuple[float, float, float],
) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)[..., None]
    d = np.array(c_dark, dtype=np.float32)
    m = np.array(c_mid, dtype=np.float32)
    l = np.array(c_light, dtype=np.float32)
    lo = np.clip(t * 2.0, 0.0, 1.0)
    hi = np.clip((t - 0.5) * 2.0, 0.0, 1.0)
    return np.where(t < 0.5, d * (1.0 - lo) + m * lo, m * (1.0 - hi) + l * hi)


def height_to_normal_rgba(
    height: np.ndarray,
    roughness: np.ndarray,
    strength: float,
) -> np.ndarray:
    """Periodic Sobel height-to-tangent-normal conversion with roughness packed in Alpha."""
    h = np.clip(height, 0.0, 1.0).astype(np.float32)
    # 3x3 periodic Sobel kernels for smooth anti-aliased bevels
    tl = np.roll(np.roll(h, 1, axis=0), 1, axis=1)
    tc = np.roll(h, 1, axis=0)
    tr = np.roll(np.roll(h, 1, axis=0), -1, axis=1)
    ml = np.roll(h, 1, axis=1)
    mr = np.roll(h, -1, axis=1)
    bl = np.roll(np.roll(h, -1, axis=0), 1, axis=1)
    bc = np.roll(h, -1, axis=0)
    br = np.roll(np.roll(h, -1, axis=0), -1, axis=1)

    dx = ((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)) * (0.25 * strength)
    dy = ((bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)) * (0.25 * strength)

    nx = -dx
    ny = -dy
    nz = np.ones_like(h)
    inv = 1.0 / (np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6)
    r = ((nx * inv) * 0.5 + 0.5) * 255.0
    g = ((ny * inv) * 0.5 + 0.5) * 255.0
    b = ((nz * inv) * 0.5 + 0.5) * 255.0
    a = np.clip(roughness, 0.0, 1.0) * 255.0
    return np.clip(np.stack([r, g, b, a], axis=-1), 0, 255).astype(np.uint8)


def save_rgba_pair(
    prefix: str,
    rgb: np.ndarray,
    height: np.ndarray,
    roughness: np.ndarray,
    normal_strength: float,
) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    h_byte = np.clip(height * 255.0, 0, 255).astype(np.uint8)
    alb_rgba = np.concatenate([np.clip(rgb, 0, 255).astype(np.uint8), h_byte[..., None]], axis=-1)
    alb_path = OUT_DIR / f"{prefix}_albedo.png"
    Image.fromarray(alb_rgba, mode="RGBA").save(alb_path, "PNG", compress_level=4)

    nrm_rgba = height_to_normal_rgba(height, roughness, strength=normal_strength)
    nrm_path = OUT_DIR / f"{prefix}_normal.png"
    Image.fromarray(nrm_rgba, mode="RGBA").save(nrm_path, "PNG", compress_level=4)
    print(f"Saved {alb_path.name} & {nrm_path.name} ({SIZE}x{SIZE} RGBA8, rough={roughness.min():.2f}..{roughness.max():.2f})")


def stamp_3d_pebbles(
    rgb: np.ndarray,
    height: np.ndarray,
    roughness: np.ndarray,
    seed: int,
    count: int,
    rx_range: tuple[int, int],
    palette_fn,
    rough_range: tuple[float, float],
    dome_amp: float = 0.42,
    collar_depth: float = 0.09,
    min_h_ratio: float = 0.0,
) -> None:
    """Stamp rounded 3D-domed stones with embedded dark soil collars seamlessly across tile borders."""
    rng = np.random.default_rng(seed)
    h_sz = SIZE
    for _ in range(count):
        cx = int(rng.integers(0, h_sz))
        cy = int(rng.integers(0, h_sz))
        rx = float(rng.uniform(rx_range[0], rx_range[1]))
        ry = rx * float(rng.uniform(0.62, 1.0))
        ang = float(rng.uniform(0.0, math.tau))
        ca, sa = math.cos(ang), math.sin(ang)
        pad = int(math.ceil(max(rx, ry) * 1.48)) + 2

        yy, xx = np.mgrid[-pad : pad + 1, -pad : pad + 1].astype(np.float32)
        u = (xx * ca + yy * sa) / rx
        v = (-xx * sa + yy * ca) / ry
        # Subtle organic angular facet modulation so stones aren't sterile spheres
        theta = np.arctan2(v, u)
        p1 = float(rng.uniform(0.0, math.tau))
        p2 = float(rng.uniform(0.0, math.tau))
        warp = 1.0 + 0.08 * np.sin(theta * 3.0 + p1) + 0.05 * np.cos(theta * 5.0 + p2)
        rr = np.sqrt(u * u + v * v) / warp

        stone_mask = rr < 1.0
        if not np.any(stone_mask):
            continue

        # Recessed soil rim collar around stone edge (1.0..1.38)
        collar_mask = (rr >= 0.94) & (rr < 1.38)
        collar_w = np.clip(1.0 - np.abs(rr - 1.05) / 0.33, 0.0, 1.0) * collar_mask

        # True spherical-dome 3D height profile (zero flat pancake top!)
        dome = np.sqrt(np.clip(1.0 - rr * rr, 0.0, 1.0))
        bevel = np.power(dome, 0.78)
        facet = 0.88 + 0.12 * np.sin(u * 2.6 + p2) * np.cos(v * 2.4 + p1)
        stone_h_delta = bevel * dome_amp * facet

        base_col = np.array(palette_fn(rng), dtype=np.float32)
        # Micro mineral shading across stone dome
        top_lit = 0.84 + 0.24 * bevel + 0.06 * np.sin(u * 5.0 + v * 4.0 + p1)
        stone_rgb = np.clip(base_col[None, None, :] * top_lit[..., None], 0.0, 255.0)
        stone_rough = float(rng.uniform(rough_range[0], rough_range[1]))

        idx_y = (cy + np.arange(-pad, pad + 1)) % h_sz
        idx_x = (cx + np.arange(-pad, pad + 1)) % h_sz
        iy_grid, ix_grid = np.meshgrid(idx_y, idx_x, indexing="ij")

        cur_h = height[iy_grid, ix_grid]
        cur_rgb = rgb[iy_grid, ix_grid]
        cur_r = roughness[iy_grid, ix_grid]

        # Carve soft soil depression rim around stone
        cur_h = np.where(collar_mask, cur_h - collar_w * collar_depth, cur_h)
        cur_rgb = np.where(collar_mask[..., None], cur_rgb * (1.0 - collar_w[..., None] * 0.24), cur_rgb)

        # Blend 3D dome cleanly on top using smooth edge AA
        aa = np.clip((1.0 - rr) / 0.10, 0.0, 1.0) * stone_mask
        base_lift = np.maximum(cur_h * (1.0 - min_h_ratio) + min_h_ratio * 0.45, cur_h)
        target_h = np.clip(base_lift * 0.42 + 0.26 + stone_h_delta, 0.0, 1.0)
        keep_top = np.where(target_h >= cur_h - 0.04, aa, 0.0)

        height[iy_grid, ix_grid] = cur_h * (1.0 - keep_top) + np.maximum(cur_h, target_h) * keep_top
        rgb[iy_grid, ix_grid] = cur_rgb * (1.0 - keep_top[..., None]) + stone_rgb * keep_top[..., None]
        roughness[iy_grid, ix_grid] = cur_r * (1.0 - keep_top) + stone_rough * keep_top


def generate_grass() -> None:
    rng = np.random.default_rng(10101)
    n_macro = tileable_fbm(101, (4, 8, 16, 32), (0.38, 0.30, 0.20, 0.12))
    n_moss = tileable_fbm(102, (8, 20, 48), (0.45, 0.35, 0.20))
    n_micro = tileable_fbm(103, (64, 128, 256), (0.40, 0.35, 0.25))

    # Rich meadow thatch & moss soil underlayer
    rgb = mix_rgb(0.55 * n_macro + 0.25 * n_moss + 0.20 * n_micro, (42, 68, 25), (68, 102, 34), (96, 130, 46))
    # Subtle clover/dry-thatch soil mottling
    dry_m = np.clip((n_moss - 0.62) / 0.30, 0.0, 1.0)
    rgb = rgb * (1.0 - dry_m[..., None] * 0.26) + np.array([104.0, 96.0, 48.0]) * (dry_m[..., None] * 0.26)
    height = np.clip(0.24 + 0.26 * n_macro + 0.22 * n_micro, 0.0, 1.0)
    rough = np.clip(0.92 - 0.14 * n_micro - 0.08 * n_macro, 0.72, 0.96)

    # Layer ~26,000 crisp curved grass blades & micro-tufts across 2048x2048
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB")
    h_img = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8), mode="L")
    r_img = Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L")
    dc, dh, dr = ImageDraw.Draw(img), ImageDraw.Draw(h_img), ImageDraw.Draw(r_img)

    palette = [
        ((40, 68, 22), 132, 214),
        ((58, 92, 29), 156, 196),
        ((76, 114, 38), 182, 180),
        ((94, 132, 46), 204, 170),
        ((112, 144, 52), 220, 166),
        ((122, 122, 56), 192, 210), # warm dry straw accent
    ]
    for _ in range(26000):
        x0 = int(rng.integers(0, SIZE))
        y0 = int(rng.integers(0, SIZE))
        ang = float(rng.uniform(0.0, math.tau))
        ln = float(rng.uniform(10.0, 28.0))
        bend = float(rng.uniform(-5.5, 5.5))
        xm = x0 + math.cos(ang) * (ln * 0.55) - math.sin(ang) * bend * 0.5
        ym = y0 + math.sin(ang) * (ln * 0.55) + math.cos(ang) * bend * 0.5
        x1 = x0 + math.cos(ang) * ln - math.sin(ang) * bend
        y1 = y0 + math.sin(ang) * ln + math.cos(ang) * bend
        w = int(rng.choice([2, 2, 3]))
        pi = int(rng.choice([0, 1, 1, 2, 2, 3, 3, 4, 5]))
        col, hv, rv = palette[pi]
        # Jitter color slightly for painterly richness
        jit = int(rng.integers(-8, 9))
        c_j = (max(10, min(255, col[0] + jit)), max(10, min(255, col[1] + jit)), max(10, min(255, col[2] + jit // 2)))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if -40 <= x0 + ox <= SIZE + 40 and -40 <= y0 + oy <= SIZE + 40:
                    pts = [(x0 + ox, y0 + oy), (xm + ox, ym + oy), (x1 + ox, y1 + oy)]
                    dc.line(pts, fill=c_j, width=w)
                    dh.line(pts, fill=hv, width=w)
                    dr.line(pts, fill=rv, width=w)

    # Subtle clover & sunlit turf flecks
    for _ in range(1800):
        cx = int(rng.integers(0, SIZE))
        cy = int(rng.integers(0, SIZE))
        rad = int(rng.integers(3, 6))
        is_clover = rng.random() < 0.72
        col = (64, 108, 36) if is_clover else (164, 168, 132)
        for k in range(3):
            ka = k * (math.tau / 3.0) + float(rng.uniform(0.0, 0.5))
            lx = cx + int(math.cos(ka) * rad)
            ly = cy + int(math.sin(ka) * rad)
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    if -16 <= lx + ox <= SIZE + 16 and -16 <= ly + oy <= SIZE + 16:
                        dc.ellipse([lx + ox - 3, ly + oy - 3, lx + ox + 3, ly + oy + 3], fill=col)
                        dh.ellipse([lx + ox - 3, ly + oy - 3, lx + ox + 3, ly + oy + 3], fill=215)
                        dr.ellipse([lx + ox - 3, ly + oy - 3, lx + ox + 3, ly + oy + 3], fill=168)

    rgb_out = np.asarray(img.filter(ImageFilter.GaussianBlur(radius=0.35)), dtype=np.float32)
    h_out = np.asarray(h_img.filter(ImageFilter.GaussianBlur(radius=0.85)), dtype=np.float32) / 255.0
    r_out = np.asarray(r_img.filter(ImageFilter.GaussianBlur(radius=0.6)), dtype=np.float32) / 255.0
    save_rgba_pair("t3d_grass", rgb_out, h_out, r_out, normal_strength=4.2)


def generate_dirt() -> None:
    n_macro = tileable_fbm(151, (4, 10, 24, 48), (0.36, 0.28, 0.22, 0.14))
    n_mid = tileable_fbm(152, (16, 40, 96), (0.38, 0.34, 0.28))
    n_grit = tileable_fbm(153, (128, 256, 384), (0.45, 0.35, 0.20))

    # Subtle compacted dirt striations (footpath ruts / organic wash)
    y_coords = np.linspace(0.0, math.tau * 3.0, SIZE, endpoint=False, dtype=np.float32)[:, None]
    striations = 0.5 + 0.5 * np.sin(y_coords + n_macro * 4.2)
    base_t = 0.44 * n_macro + 0.26 * n_mid + 0.20 * n_grit + 0.10 * striations

    # Rich warm packed Appalachian trail clay & loam
    rgb = mix_rgb(base_t, (78, 56, 36), (118, 86, 56), (150, 114, 78))
    # Subtle cooler dusty-sand micro-patches
    dust_m = np.clip((n_mid - 0.58) / 0.32, 0.0, 1.0)
    rgb = rgb * (1.0 - dust_m[..., None] * 0.25) + np.array([154.0, 132.0, 102.0]) * (dust_m[..., None] * 0.25)

    # Multi-scale soil height (no flat expanse!)
    height = np.clip(0.24 + 0.22 * n_macro + 0.16 * n_mid + 0.14 * n_grit + 0.04 * striations, 0.0, 1.0)
    rough = np.clip(0.94 - 0.10 * n_grit - 0.06 * dust_m, 0.78, 0.97)

    # Fine gravel grit (many tiny 3D stones) + medium rounded footpath pebbles (ZERO flat pancakes!)
    def stone_col(rng: np.random.Generator) -> tuple[float, float, float]:
        sh = float(rng.uniform(96.0, 174.0))
        warm = float(rng.uniform(-10.0, 16.0))
        return (sh + warm, sh + warm * 0.45, sh - warm * 0.35)

    stamp_3d_pebbles(rgb, height, rough, seed=15501, count=1400, rx_range=(4, 10), palette_fn=stone_col, rough_range=(0.56, 0.72), dome_amp=0.22, collar_depth=0.05)
    stamp_3d_pebbles(rgb, height, rough, seed=15502, count=340, rx_range=(10, 22), palette_fn=stone_col, rough_range=(0.50, 0.66), dome_amp=0.38, collar_depth=0.09)

    rgb_img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB").filter(ImageFilter.GaussianBlur(radius=0.3))
    h_img = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=0.7))
    r_img = Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=0.5))
    save_rgba_pair(
        "t3d_dirt",
        np.asarray(rgb_img, dtype=np.float32),
        np.asarray(h_img, dtype=np.float32) / 255.0,
        np.asarray(r_img, dtype=np.float32) / 255.0,
        normal_strength=4.5,
    )


def generate_riverbed() -> None:
    n_sand = tileable_fbm(221, (8, 24, 64, 192), (0.30, 0.28, 0.24, 0.18))
    n_ripple = tileable_fbm(222, (6, 18, 48), (0.50, 0.30, 0.20))

    rgb = mix_rgb(0.65 * n_sand + 0.35 * n_ripple, (84, 76, 62), (118, 108, 88), (146, 134, 110))
    height = np.clip(0.18 + 0.18 * n_sand + 0.08 * n_ripple, 0.0, 1.0)
    rough = np.clip(0.56 - 0.10 * n_sand, 0.42, 0.64)

    def cobble_col(rng: np.random.Generator) -> tuple[float, float, float]:
        sh = float(rng.uniform(76.0, 184.0))
        warm = float(rng.uniform(-16.0, 20.0))
        return (sh + warm, sh + warm * 0.35, sh - warm * 0.45)

    stamp_3d_pebbles(rgb, height, rough, seed=42077, count=1500, rx_range=(8, 20), palette_fn=cobble_col, rough_range=(0.28, 0.44), dome_amp=0.34, collar_depth=0.06)
    stamp_3d_pebbles(rgb, height, rough, seed=42078, count=620, rx_range=(20, 48), palette_fn=cobble_col, rough_range=(0.24, 0.38), dome_amp=0.46, collar_depth=0.10)

    rgb_img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB").filter(ImageFilter.GaussianBlur(radius=0.35))
    h_img = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=0.9))
    r_img = Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=0.6))
    save_rgba_pair(
        "t3d_riverbed",
        np.asarray(rgb_img, dtype=np.float32),
        np.asarray(h_img, dtype=np.float32) / 255.0,
        np.asarray(r_img, dtype=np.float32) / 255.0,
        normal_strength=4.6,
    )


def generate_rock() -> None:
    f1_a, edge_a, cid_a = tileable_voronoi(301, 10)
    f1_b, edge_b, _ = tileable_voronoi(302, 24)
    n_macro = tileable_fbm(303, (6, 16, 40, 96), (0.35, 0.30, 0.20, 0.15))
    n_fine = tileable_fbm(304, (96, 192, 320), (0.45, 0.35, 0.20))

    # Sedimentary strata warped by macro FBM
    y_coords = np.linspace(0.0, math.tau * 6.0, SIZE, endpoint=False, dtype=np.float32)[:, None]
    strata = 0.5 + 0.5 * np.sin(y_coords + n_macro * 5.2)

    crack_a = np.clip(edge_a / 0.08, 0.0, 1.0)
    crack_b = np.clip(edge_b / 0.06, 0.0, 1.0)
    crack = np.minimum(crack_a, 0.45 + 0.55 * crack_b)

    height = np.clip((0.36 + 0.22 * n_macro + 0.18 * strata + 0.14 * n_fine + 0.10 * (cid_a - 0.5)) * (0.28 + 0.72 * crack), 0.0, 1.0)
    rgb = mix_rgb(0.45 * n_macro + 0.25 * strata + 0.18 * n_fine + 0.12 * cid_a, (62, 66, 72), (108, 112, 118), (158, 160, 164))
    # Darken crevices strongly for tactile fracture depth
    rgb *= (0.38 + 0.62 * crack[..., None])

    # Crevice moss & subtle warm lichen flecks
    n_moss = tileable_fbm(305, (6, 16, 40), (0.50, 0.30, 0.20))
    moss_mask = np.clip((n_moss - 0.60) / 0.24, 0.0, 1.0) * (1.0 - crack_a * 0.55)
    rgb = rgb * (1.0 - moss_mask[..., None] * 0.62) + np.array([58.0, 82.0, 42.0]) * (moss_mask[..., None] * 0.62)

    rough = np.clip(0.58 + 0.18 * (1.0 - strata) + 0.26 * (1.0 - crack) + 0.22 * moss_mask, 0.48, 0.96)
    save_rgba_pair("t3d_rock", rgb, height, rough, normal_strength=4.8)


def generate_forest_floor() -> None:
    rng = np.random.default_rng(88319)
    n_moss = tileable_fbm(401, (5, 14, 36), (0.45, 0.35, 0.20))
    n_patch = tileable_fbm(402, (12, 32, 80), (0.40, 0.35, 0.25))
    n_fine = tileable_fbm(403, (96, 192, 320), (0.45, 0.35, 0.20))

    moss_w = np.clip((n_moss - 0.52) / 0.26, 0.0, 1.0)
    soil = mix_rgb(0.55 * n_patch + 0.45 * n_fine, (56, 40, 26), (82, 58, 36), (104, 76, 46))
    moss = mix_rgb(0.50 * n_patch + 0.50 * n_fine, (38, 60, 24), (56, 86, 32), (76, 108, 40))
    rgb = soil * (1.0 - moss_w[..., None]) + moss * moss_w[..., None]
    height = np.clip(0.18 + 0.18 * moss_w + 0.14 * n_fine + 0.10 * n_patch, 0.0, 1.0)
    rough = np.clip(0.95 - 0.12 * moss_w - 0.06 * n_fine, 0.78, 0.97)

    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB")
    h_img = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8), mode="L")
    r_img = Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L")
    dc, dh, dr = ImageDraw.Draw(img), ImageDraw.Draw(h_img), ImageDraw.Draw(r_img)

    # Seamless decomposing twigs & hemlock needles
    twig_cols = [(72, 50, 30), (88, 62, 36), (62, 44, 26), (98, 70, 40), (54, 60, 30)]
    for _ in range(6200):
        cx = int(rng.integers(0, SIZE))
        cy = int(rng.integers(0, SIZE))
        ang = float(rng.uniform(0.0, math.tau))
        ln = float(rng.uniform(14.0, 56.0))
        dx = math.cos(ang) * ln
        dy = math.sin(ang) * ln
        col = twig_cols[int(rng.integers(0, len(twig_cols)))]
        w = int(rng.choice([2, 2, 3, 4]))
        hv = 115 + w * 10
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                x0, y0 = cx + ox, cy + oy
                x1, y1 = x0 + dx, y0 + dy
                if max(x0, x1) < -8 or min(x0, x1) > SIZE + 8 or max(y0, y1) < -8 or min(y0, y1) > SIZE + 8:
                    continue
                dc.line([x0, y0, x1, y1], fill=col, width=w)
                dh.line([x0, y0, x1, y1], fill=hv, width=w)
                dr.line([x0, y0, x1, y1], fill=224, width=w)

    # Crisp layered oak/maple/beech leaf litter (with midrib vein + warm russet/amber readable shades)
    leaf_cols = [
        (118, 72, 34),
        (136, 86, 38),
        (98, 60, 30),
        (148, 96, 42),
        (86, 54, 28),
        (124, 68, 32),
        (106, 78, 38),
        (78, 64, 30),
    ]
    for _ in range(4400):
        cx = int(rng.integers(0, SIZE))
        cy = int(rng.integers(0, SIZE))
        ang = float(rng.uniform(0.0, math.tau))
        ln = float(rng.uniform(22.0, 52.0))
        wd = ln * float(rng.uniform(0.46, 0.72))
        col = leaf_cols[int(rng.integers(0, len(leaf_cols)))]
        edge_col = (max(12, col[0] - 28), max(10, col[1] - 22), max(8, col[2] - 14))
        vein_col = (min(255, col[0] + 18), min(255, col[1] + 12), min(255, col[2] + 8))
        lh = int(rng.integers(142, 232))
        l_rough = int(rng.integers(156, 186))
        ca, sa = math.cos(ang), math.sin(ang)
        local_pts = [
            (-ln * 0.52, 0.0),
            (-ln * 0.24, -wd * 0.44),
            (0.0, -wd * 0.54),
            (ln * 0.22, -wd * 0.42),
            (ln * 0.36, -wd * 0.22),
            (ln * 0.54, 0.0),
            (ln * 0.36, wd * 0.22),
            (ln * 0.22, wd * 0.42),
            (0.0, wd * 0.54),
            (-ln * 0.24, wd * 0.44),
        ]
        pad = int(ln) + 6
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if cx + ox + pad < 0 or cx + ox - pad > SIZE or cy + oy + pad < 0 or cy + oy - pad > SIZE:
                    continue
                pts = [(cx + ox + px * ca - py * sa, cy + oy + px * sa + py * ca) for (px, py) in local_pts]
                dc.polygon(pts, fill=col, outline=edge_col)
                # Subtle center vein
                v0 = (cx + ox - ln * 0.45 * ca, cy + oy - ln * 0.45 * sa)
                v1 = (cx + ox + ln * 0.45 * ca, cy + oy + ln * 0.45 * sa)
                dc.line([v0, v1], fill=vein_col, width=1)
                dh.polygon(pts, fill=lh)
                dh.line([v0, v1], fill=min(255, lh + 16), width=2)
                dr.polygon(pts, fill=l_rough)

    rgb_arr = np.asarray(img.filter(ImageFilter.GaussianBlur(radius=0.35)), dtype=np.float32)
    h_arr = np.asarray(h_img.filter(ImageFilter.GaussianBlur(radius=1.0)), dtype=np.float32) / 255.0
    r_arr = np.asarray(r_img.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0

    # Sprinkle small 3D-domed woodland pebbles
    stamp_3d_pebbles(
        rgb_arr,
        h_arr,
        r_arr,
        seed=88320,
        count=240,
        rx_range=(5, 14),
        palette_fn=lambda r: (float(r.uniform(76, 118)), float(r.uniform(74, 114)), float(r.uniform(68, 104))),
        rough_range=(0.56, 0.72),
        dome_amp=0.28,
        collar_depth=0.06,
    )
    save_rgba_pair("t3d_forest", rgb_arr, h_arr, r_arr, normal_strength=4.2)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generate_grass()
    generate_dirt()
    generate_riverbed()
    generate_rock()
    generate_forest_floor()


if __name__ == "__main__":
    main()
