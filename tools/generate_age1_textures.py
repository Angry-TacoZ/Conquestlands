#!/usr/bin/env python3
"""Generate 512x512 seamless PBR albedo/normal PNGs (+ emission) for the Age 1 base village kit.

Outputs to ``build/age1_textures/`` (gitignored staging folder). Textures are embedded
into each exported ``.glb`` and extracted by Godot on import so no duplicate unreferenced
PNGs live in ``game/assets/textures/``.

``cloth_albedo.png`` is intentionally pale neutral linen so Godot can tint the
``TeamAccent`` material slot cleanly to Crimson or Cobalt at runtime.
"""

from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "build" / "age1_textures"
SIZE = 512


def _tile_noise(rng: np.random.Generator, freq_y: int, freq_x: int, size: int = SIZE) -> np.ndarray:
    grid = rng.random((freq_y, freq_x), dtype=np.float32)
    y = np.linspace(0, freq_y, size, endpoint=False, dtype=np.float32)
    x = np.linspace(0, freq_x, size, endpoint=False, dtype=np.float32)
    yi = np.floor(y).astype(np.int32) % freq_y
    xi = np.floor(x).astype(np.int32) % freq_x
    yi1 = (yi + 1) % freq_y
    xi1 = (xi + 1) % freq_x
    yf = (y - np.floor(y))[:, None]
    xf = (x - np.floor(x))[None, :]
    yf = yf * yf * (3.0 - 2.0 * yf)
    xf = xf * xf * (3.0 - 2.0 * xf)
    c00 = grid[yi[:, None], xi[None, :]]
    c10 = grid[yi[:, None], xi1[None, :]]
    c01 = grid[yi1[:, None], xi[None, :]]
    c11 = grid[yi1[:, None], xi1[None, :]]
    return (c00 * (1 - xf) + c10 * xf) * (1 - yf) + (c01 * (1 - xf) + c11 * xf) * yf


def _fbm(rng: np.random.Generator, octaves: list[tuple[int, int, float]]) -> np.ndarray:
    acc = np.zeros((SIZE, SIZE), dtype=np.float32)
    w_sum = 0.0
    for fy, fx, w in octaves:
        acc += _tile_noise(rng, fy, fx) * w
        w_sum += w
    return np.clip(acc / max(w_sum, 1e-6), 0.0, 1.0)


def _height_to_normal(height: np.ndarray, strength: float = 3.5) -> np.ndarray:
    h = height.astype(np.float32)
    dx = (
        np.roll(h, -1, axis=1) * 2.0
        + np.roll(np.roll(h, -1, axis=1), -1, axis=0)
        + np.roll(np.roll(h, -1, axis=1), 1, axis=0)
        - np.roll(h, 1, axis=1) * 2.0
        - np.roll(np.roll(h, 1, axis=1), -1, axis=0)
        - np.roll(np.roll(h, 1, axis=1), 1, axis=0)
    )
    dy = (
        np.roll(h, -1, axis=0) * 2.0
        + np.roll(np.roll(h, -1, axis=0), -1, axis=1)
        + np.roll(np.roll(h, -1, axis=0), 1, axis=1)
        - np.roll(h, 1, axis=0) * 2.0
        - np.roll(np.roll(h, 1, axis=0), -1, axis=1)
        - np.roll(np.roll(h, 1, axis=0), 1, axis=1)
    )
    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(h)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack([(nx * inv_len) * 0.5 + 0.5, (ny * inv_len) * 0.5 + 0.5, (nz * inv_len) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _lerp_rgb(t: np.ndarray, c0: tuple[int, int, int], c1: tuple[int, int, int]) -> np.ndarray:
    tt = np.clip(t, 0.0, 1.0)[..., None]
    a = np.array(c0, dtype=np.float32)
    b = np.array(c1, dtype=np.float32)
    return a * (1.0 - tt) + b * tt


def _save_pair(name: str, rgb: np.ndarray, height: np.ndarray, normal_strength: float = 3.5) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB").save(OUT_DIR / f"{name}_albedo.png")
    Image.fromarray(_height_to_normal(height, strength=normal_strength), mode="RGB").save(OUT_DIR / f"{name}_normal.png")


def make_thatch(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    straw_fine = _fbm(rng, [(6, 96, 0.45), (12, 160, 0.35), (24, 240, 0.20)])
    straw_med = _fbm(rng, [(4, 32, 0.6), (8, 64, 0.4)])
    wav = np.sin(2.0 * np.pi * (x * 16.0 + straw_med * 0.35)) * 0.5 + 0.5
    band_phase = (y * 4.0 + straw_med * 0.08) % 1.0
    overlap_ao = np.clip(0.55 + 0.45 * np.power(band_phase, 0.35), 0.45, 1.0)
    height = np.clip(straw_fine * 0.62 + wav * 0.25 + band_phase * 0.13, 0.0, 1.0)
    rgb = _lerp_rgb(height, (124, 92, 48), (212, 174, 102)) * overlap_ao[..., None]
    pale = np.clip((straw_fine - 0.66) * 3.0, 0.0, 1.0)[..., None]
    rgb = rgb * (1.0 - pale * 0.42) + np.array([228, 198, 134], dtype=np.float32) * (pale * 0.42)
    _save_pair("thatch", rgb, height, normal_strength=4.6)


def make_wattle(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    n_reeds, n_stakes = 16.0, 8.0
    reed_id = np.floor(y * n_reeds)
    reed_round = np.sin(np.pi * ((y * n_reeds) % 1.0))
    weave = np.sin(2.0 * np.pi * (x * n_stakes * 0.5 + (reed_id % 2) * 0.5)) * 0.5 + 0.5
    stake_mask = np.clip(1.0 - np.abs(((x * n_stakes) % 1.0) - 0.5) * 6.5, 0.0, 1.0)
    grain = _fbm(rng, [(16, 48, 0.55), (32, 96, 0.45)])
    reed_h = reed_round * (0.55 + 0.45 * weave)
    stake_h = stake_mask * (0.52 + 0.48 * (1.0 - weave)) * 0.92
    height = np.clip(np.maximum(reed_h, stake_h) * (0.82 + 0.18 * grain), 0.0, 1.0)
    gap_ao = np.clip(height * 1.15 + 0.12, 0.15, 1.0)
    reed_var = _fbm(rng, [(16, 2, 1.0)])
    base_rgb = _lerp_rgb(reed_var * 0.5 + grain * 0.5, (124, 90, 56), (192, 152, 100))
    stake_tint = _lerp_rgb(grain, (98, 70, 42), (144, 108, 68))
    use_stake = (stake_h > reed_h).astype(np.float32)[..., None]
    _save_pair("wattle", (base_rgb * (1.0 - use_stake) + stake_tint * use_stake) * gap_ao[..., None], height, normal_strength=5.2)


def make_timber(rng: np.random.Generator) -> None:
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    grain = _fbm(rng, [(4, 64, 0.45), (8, 128, 0.35), (16, 200, 0.20)])
    rings = np.sin(2.0 * np.pi * (x * 12.0 + grain * 1.3)) * 0.5 + 0.5
    plank_n = 4.0
    plank_seam = np.abs(((x * plank_n) % 1.0) - 0.5) * 2.0
    seam_ao = np.clip((1.0 - np.clip((plank_seam - 0.90) * 10.0, 0.0, 1.0)) * 0.72 + 0.28, 0.28, 1.0)
    plank_var = _tile_noise(rng, 2, 4)[0, (np.floor(x * plank_n).astype(np.int32) % 4)]
    height = np.clip((grain * 0.65 + rings * 0.35) * seam_ao, 0.0, 1.0)
    rgb = _lerp_rgb(grain * 0.55 + rings * 0.25 + plank_var * 0.20, (86, 62, 40), (160, 120, 78)) * seam_ao[..., None]
    _save_pair("timber", rgb, height, normal_strength=3.6)


def make_bark(rng: np.random.Generator) -> None:
    furrows = _fbm(rng, [(4, 24, 0.4), (8, 56, 0.35), (16, 112, 0.25)])
    cracks = _fbm(rng, [(12, 8, 0.5), (24, 24, 0.5)])
    height = np.clip(np.power(furrows, 1.35) * 0.75 + cracks * 0.25, 0.0, 1.0)
    _save_pair("bark", _lerp_rgb(height, (62, 44, 32), (138, 102, 72)), height, normal_strength=5.0)


def make_split_wood(rng: np.random.Generator) -> None:
    grain = _fbm(rng, [(4, 48, 0.5), (8, 96, 0.35), (16, 160, 0.15)])
    _save_pair("split_wood", _lerp_rgb(grain, (166, 128, 82), (226, 190, 136)), grain, normal_strength=2.4)


def make_stone(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    n_rows, n_cols = 4, 4
    pts_y = np.zeros((n_rows, n_cols), dtype=np.float32)
    pts_x = np.zeros((n_rows, n_cols), dtype=np.float32)
    colors = rng.uniform(0.0, 1.0, (n_rows, n_cols)).astype(np.float32)
    for r in range(n_rows):
        for c in range(n_cols):
            pts_y[r, c] = (r + 0.25 + rng.random() * 0.5) / n_rows
            pts_x[r, c] = (c + 0.25 + rng.random() * 0.5 + (0.45 if r % 2 else 0.0)) / n_cols % 1.0
    d1 = np.full((SIZE, SIZE), 1e9, dtype=np.float32)
    d2 = np.full((SIZE, SIZE), 1e9, dtype=np.float32)
    cid = np.zeros((SIZE, SIZE), dtype=np.float32)
    for r in range(n_rows):
        for c in range(n_cols):
            dy = np.minimum(np.abs(y - pts_y[r, c]), 1.0 - np.abs(y - pts_y[r, c]))
            dx = np.minimum(np.abs(x - pts_x[r, c]), 1.0 - np.abs(x - pts_x[r, c]))
            dist = np.sqrt(dx * dx + dy * dy)
            m1 = dist < d1
            d2 = np.where(m1, d1, np.minimum(d2, dist))
            d1 = np.where(m1, dist, d1)
            cid = np.where(m1, colors[r, c], cid)
    edge = np.clip((d2 - d1) * 18.0, 0.0, 1.0)
    speck = _fbm(rng, [(16, 16, 0.5), (32, 32, 0.3), (64, 64, 0.2)])
    height = np.clip(edge * (0.72 + 0.28 * speck), 0.0, 1.0)
    stone_rgb = _lerp_rgb(cid * 0.55 + speck * 0.45, (108, 106, 102), (172, 166, 154))
    rgb = np.array([76, 72, 66], dtype=np.float32) * (1.0 - edge[..., None]) + stone_rgb * edge[..., None]
    _save_pair("stone", rgb, height, normal_strength=4.6)


def make_terracotta(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    ribs = np.sin(2.0 * np.pi * y * 22.0) * 0.5 + 0.5
    speck = _fbm(rng, [(12, 12, 0.5), (32, 32, 0.3), (64, 64, 0.2)])
    height = np.clip(speck * 0.72 + ribs * 0.28, 0.0, 1.0)
    rgb = _lerp_rgb(speck * 0.75 + ribs * 0.25, (152, 88, 58), (200, 130, 88))
    band = ((y > 0.26) & (y < 0.31)).astype(np.float32)
    band2 = ((y > 0.34) & (y < 0.365)).astype(np.float32)
    rgb = rgb * (1.0 - band[..., None] * 0.42) + np.array([88, 54, 40], dtype=np.float32) * (band[..., None] * 0.42)
    rgb = rgb * (1.0 - band2[..., None] * 0.32) + np.array([220, 188, 152], dtype=np.float32) * (band2[..., None] * 0.32)
    _save_pair("terracotta", rgb, height, normal_strength=2.2)


def make_wicker(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    row = np.floor(y * 24.0)
    rh = np.sin(np.pi * ((y * 24.0) % 1.0))
    ch = np.sin(2.0 * np.pi * (x * 16.0 + (row % 2) * 0.5)) * 0.5 + 0.5
    n = _fbm(rng, [(16, 32, 1.0)])
    height = np.clip(rh * (0.45 + 0.55 * ch) * (0.85 + 0.15 * n), 0.0, 1.0)
    _save_pair("wicker", _lerp_rgb(height, (118, 82, 46), (194, 148, 90)), height, normal_strength=4.5)


def make_cloth_neutral(rng: np.random.Generator) -> None:
    """Pale neutral woven linen tinted cleanly at runtime via TeamAccent.albedo_color."""
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    weave = (np.sin(2.0 * np.pi * x * 96.0) * np.sin(2.0 * np.pi * y * 96.0)) * 0.5 + 0.5
    mottle = _fbm(rng, [(6, 6, 0.55), (16, 16, 0.45)])
    height = np.clip(weave * 0.45 + mottle * 0.55, 0.0, 1.0)
    _save_pair("cloth", _lerp_rgb(mottle * 0.72 + weave * 0.28, (206, 206, 208), (246, 246, 246)), height, normal_strength=2.2)


def make_rope(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    twist = np.sin(2.0 * np.pi * (x * 18.0 + y * 6.0)) * 0.5 + 0.5
    n = _fbm(rng, [(16, 48, 1.0)])
    height = np.clip(twist * 0.72 + n * 0.28, 0.0, 1.0)
    _save_pair("rope", _lerp_rgb(height, (112, 88, 56), (178, 148, 100)), height, normal_strength=4.0)


def make_charcoal(rng: np.random.Generator) -> None:
    chunks = _fbm(rng, [(10, 10, 0.45), (24, 24, 0.35), (48, 48, 0.20)])
    cracks = np.clip((0.46 - chunks) * 3.8, 0.0, 1.0)
    albedo = _lerp_rgb(chunks, (22, 18, 18), (68, 62, 60))
    glow = _lerp_rgb(cracks, (0, 0, 0), (255, 118, 22))
    hot = np.clip((cracks - 0.65) * 3.0, 0.0, 1.0)[..., None]
    glow = glow * (1.0 - hot * 0.65) + np.array([255, 228, 120], dtype=np.float32) * (hot * 0.65)
    _save_pair("charcoal", np.clip(albedo + glow * 0.35, 0, 255), chunks, normal_strength=4.5)
    Image.fromarray(np.clip(glow, 0, 255).astype(np.uint8), mode="RGB").save(OUT_DIR / "charcoal_emission.png")


def make_fish(rng: np.random.Generator) -> None:
    y = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, SIZE, endpoint=False, dtype=np.float32)[None, :]
    scales = (np.sin(2.0 * np.pi * x * 24.0) * np.sin(2.0 * np.pi * y * 24.0)) * 0.5 + 0.5
    n = _fbm(rng, [(12, 12, 1.0)])
    height = np.clip(scales * 0.65 + n * 0.35, 0.0, 1.0)
    _save_pair("fish", _lerp_rgb(y * 0.5 + n * 0.5, (112, 134, 152), (186, 198, 206)), height, normal_strength=2.6)


def make_extra_props(rng: np.random.Generator) -> None:
    n = _fbm(rng, [(8, 8, 0.6), (24, 24, 0.4)])
    _save_pair("interior", _lerp_rgb(n, (14, 11, 9), (28, 22, 18)), n, normal_strength=0.8)
    m = _fbm(rng, [(8, 32, 0.5), (16, 64, 0.5)])
    _save_pair("meat", _lerp_rgb(m, (92, 46, 30), (156, 86, 52)), m, normal_strength=2.4)
    g = _fbm(rng, [(24, 24, 0.45), (48, 48, 0.35), (96, 96, 0.20)])
    _save_pair("grain", _lerp_rgb(g, (162, 124, 52), (228, 192, 96)), g, normal_strength=3.8)


def make_house_materials(rng: np.random.Generator) -> None:
    # Warm cream lime/daub plaster for Round Hut upper wall (Muse Ember signature look)
    p = _fbm(rng, [(6, 6, 0.45), (16, 16, 0.35), (40, 40, 0.20)])
    trowel = _fbm(rng, [(12, 24, 0.6), (24, 48, 0.4)])
    h_plaster = np.clip(p * 0.65 + trowel * 0.35, 0.0, 1.0)
    _save_pair("plaster", _lerp_rgb(h_plaster, (186, 168, 138), (224, 210, 182)), h_plaster, normal_strength=2.2)

    # Warm tanned animal-hide leather for Round Hut draped doorway flap
    l_grain = _fbm(rng, [(10, 10, 0.5), (28, 28, 0.3), (64, 64, 0.2)])
    _save_pair("leather", _lerp_rgb(l_grain, (124, 84, 48), (178, 128, 78)), l_grain, normal_strength=2.5)

    # Aged hammered iron/steel rim & boss for Longhouse circular gable shield
    m_noise = _fbm(rng, [(12, 12, 0.5), (32, 32, 0.3), (64, 64, 0.2)])
    _save_pair("metal", _lerp_rgb(m_noise, (108, 114, 122), (172, 178, 186)), m_noise, normal_strength=2.0)


def main() -> None:
    rng = np.random.default_rng(20261220)
    make_thatch(rng)
    make_wattle(rng)
    make_timber(rng)
    make_bark(rng)
    make_split_wood(rng)
    make_stone(rng)
    make_terracotta(rng)
    make_wicker(rng)
    make_cloth_neutral(rng)
    make_rope(rng)
    make_charcoal(rng)
    make_fish(rng)
    make_extra_props(rng)
    make_house_materials(rng)
    files = sorted(p.name for p in OUT_DIR.glob("*.png"))
    print(f"Generated {len(files)} Age 1 PBR textures in {OUT_DIR}")


if __name__ == "__main__":
    main()
