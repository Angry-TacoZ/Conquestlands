"""Generate 1024x1024 stylized PBR albedo + normal textures matching the
3000-4000 BCE villager reference sheet palette under game/assets/textures/survivor/.

Palette (neutral base, strict Red vs Blue accent separation applied in Godot):
  Unbleached linen : #DCC7A4
  Raw wool         : #B0926A
  Dark hide        : #5A402D
  Dark leather     : #2E1F16
  Accent trim map  : neutral woven geometric border (tinted Red or Blue in Godot)

Usage:
  python tools/generate_survivor_textures.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "game", "assets", "textures", "survivor")
SIZE = 1024


def hex_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0], dtype=np.float32)


def fbm_periodic(size: int, octaves: int = 5, base_freq: int = 4, seed: int = 1) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    total_amp = 0.0
    for o in range(octaves):
        freq = base_freq * (2 ** o)
        grid = rng.random((freq, freq), dtype=np.float32)
        img = Image.fromarray((grid * 255.0).astype(np.uint8), mode="L").resize((size, size), Image.BICUBIC)
        acc += (np.asarray(img, dtype=np.float32) / 255.0) * amp
        total_amp += amp
        amp *= 0.5
    return np.clip(acc / total_amp, 0.0, 1.0)


def height_to_normal(height: np.ndarray, strength: float = 2.5) -> np.ndarray:
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    nz = np.ones_like(height)
    length = np.sqrt(dx * dx + dy * dy + nz * nz) + 1e-8
    rgb = np.stack([(-dx / length) * 0.5 + 0.5, (-dy / length) * 0.5 + 0.5, (nz / length) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def save_pair(prefix: str, albedo: np.ndarray, height: np.ndarray, normal_strength: float = 2.6) -> None:
    albedo_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(albedo_u8, mode="RGB").save(os.path.join(OUT_DIR, f"{prefix}_albedo.png"))
    normal_u8 = height_to_normal(height, strength=normal_strength)
    Image.fromarray(normal_u8, mode="RGB").save(os.path.join(OUT_DIR, f"{prefix}_normal.png"))
    print(f"[TEX] Saved {prefix}_albedo.png & _normal.png")


def make_skin() -> None:
    n1 = fbm_periodic(SIZE, octaves=5, base_freq=6, seed=11)
    n2 = fbm_periodic(SIZE, octaves=4, base_freq=24, seed=12)
    pores = fbm_periodic(SIZE, octaves=2, base_freq=128, seed=13)
    base = np.array([0.74, 0.55, 0.42], dtype=np.float32)
    cool = np.array([0.65, 0.46, 0.35], dtype=np.float32)
    warm = np.array([0.81, 0.62, 0.49], dtype=np.float32)
    col = base * 0.55 + (cool * (1.0 - n1[..., None]) + warm * n1[..., None]) * 0.45
    col += (n2[..., None] - 0.5) * 0.04 + (pores[..., None] - 0.5) * 0.02
    save_pair("survivor_skin", col, n2 * 0.35 + pores * 0.65, normal_strength=0.85)


def make_face(male: bool) -> None:
    """Front-projected UV face map: u=0.5 center, v=1.0 forehead, v=0.0 chin."""
    n1 = fbm_periodic(SIZE, octaves=4, base_freq=8, seed=21 if male else 25)
    pores = fbm_periodic(SIZE, octaves=2, base_freq=96, seed=22 if male else 26)
    base = np.array([0.74, 0.55, 0.42] if male else [0.78, 0.59, 0.47], dtype=np.float32)
    col = base + (n1[..., None] - 0.5) * 0.05 + (pores[..., None] - 0.5) * 0.02
    img = Image.fromarray(np.clip(col * 255.0, 0, 255).astype(np.uint8), mode="RGB").convert("RGBA")

    overlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    # Cheek warmth & bridge contour
    d.ellipse([215, 485, 415, 625], fill=(182, 102, 82, 46 if male else 58))
    d.ellipse([609, 485, 809, 625], fill=(182, 102, 82, 46 if male else 58))
    d.ellipse([220, 385, 445, 515], fill=(92, 56, 40, 56 if male else 40))
    d.ellipse([579, 385, 804, 515], fill=(92, 56, 40, 56 if male else 40))
    d.rectangle([476, 370, 548, 565], fill=(224, 178, 146, 34))
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius=28))
    img = Image.alpha_composite(img, overlay)

    if male:
        # Rugged short dark-brown beard & mustache matching reference sheet
        beard_tex = fbm_periodic(SIZE, octaves=4, base_freq=28, seed=29)
        b_layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        bd = ImageDraw.Draw(b_layer)
        # Jaw & chin full short beard
        bd.polygon([
            (150, 520), (245, 595), (345, 648), (445, 650), (512, 668),
            (579, 650), (679, 648), (779, 595), (874, 520),
            (860, 740), (770, 885), (650, 968), (512, 988),
            (374, 968), (254, 885), (164, 740),
        ], fill=(58, 40, 26, 232))
        # Mustache arch over upper lip
        bd.polygon([
            (375, 668), (455, 624), (512, 636), (569, 624), (649, 668),
            (635, 694), (558, 664), (512, 668), (466, 664), (389, 694),
        ], fill=(54, 36, 24, 238))
        # Clear lip slit inside beard
        bd.ellipse([434, 678, 590, 728], fill=(0, 0, 0, 0))
        b_layer = b_layer.filter(ImageFilter.GaussianBlur(radius=10))
        # Add subtle hair strand texture variation to beard RGB
        b_arr = np.asarray(b_layer, dtype=np.float32) / 255.0
        b_arr[..., :3] *= (0.72 + beard_tex[..., None] * 0.56)
        b_layer = Image.fromarray(np.clip(b_arr * 255.0, 0, 255).astype(np.uint8), mode="RGBA")
        img = Image.alpha_composite(img, b_layer)

    # Eyebrows
    brow_layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bwd = ImageDraw.Draw(brow_layer)
    brow_h = 22 if male else 15
    for sign in (-1, 1):
        cx = 512 + sign * 185
        pts = [
            (cx - 105, 406),
            (cx - 42, 378),
            (cx + 42, 376),
            (cx + 105, 400),
            (cx + 98, 400 + brow_h),
            (cx + 32, 380 + brow_h),
            (cx - 34, 382 + brow_h),
            (cx - 98, 406 + brow_h),
        ]
        if sign == -1:
            pts = [(2 * cx - x, y) for x, y in pts]
        bwd.polygon(pts, fill=(52, 35, 24, 240 if male else 218))
    brow_layer = brow_layer.filter(ImageFilter.GaussianBlur(radius=4))
    img = Image.alpha_composite(img, brow_layer)

    # Eyes
    fd = ImageDraw.Draw(img)
    for sign in (-1, 1):
        cx = 512 + sign * 185
        fd.ellipse([cx - 80, 434, cx + 80, 498], fill=(224, 217, 206, 255))
        fd.arc([cx - 82, 429, cx + 82, 503], start=190, end=350, fill=(38, 26, 20, 250), width=11)
        iris_col = (78, 56, 36, 255) if male else (82, 62, 42, 255)
        fd.ellipse([cx - 32, 436, cx + 32, 496], fill=iris_col)
        fd.ellipse([cx - 26, 442, cx + 26, 490], fill=(104, 78, 50, 255))
        fd.ellipse([cx - 14, 453, cx + 14, 480], fill=(18, 14, 12, 255))
        fd.ellipse([cx - 10, 448, cx + 2, 460], fill=(244, 238, 230, 225))
        fd.arc([cx - 72, 446, cx + 72, 504], start=20, end=160, fill=(108, 72, 54, 125), width=4)

    # Nose shadow & nostrils
    nd = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ndraw = ImageDraw.Draw(nd)
    ndraw.ellipse([448, 568, 576, 636], fill=(102, 65, 48, 92 if male else 72))
    ndraw.ellipse([465, 596, 498, 616], fill=(54, 32, 22, 175))
    ndraw.ellipse([526, 596, 559, 616], fill=(54, 32, 22, 175))
    nd = nd.filter(ImageFilter.GaussianBlur(radius=6))
    img = Image.alpha_composite(img, nd)

    # Natural lips
    ld = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ldraw = ImageDraw.Draw(ld)
    lip_w = 92 if male else 98
    lip_c_top = (138, 82, 70, 178) if male else (154, 88, 78, 195)
    lip_c_bot = (152, 92, 80, 172) if male else (168, 100, 88, 190)
    ldraw.chord([512 - lip_w, 674, 512 + lip_w, 742], start=180, end=360, fill=lip_c_top)
    ldraw.chord([512 - lip_w + 6, 692, 512 + lip_w - 6, 758], start=0, end=180, fill=lip_c_bot)
    ldraw.line([(512 - lip_w, 708), (512, 714), (512 + lip_w, 708)], fill=(80, 44, 36, 200), width=5)
    ld = ld.filter(ImageFilter.GaussianBlur(radius=4))
    img = Image.alpha_composite(img, ld)

    arr = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
    save_pair("survivor_face_male" if male else "survivor_face_female", arr, n1 * 0.25 + pores * 0.45, normal_strength=0.75)


def make_woven_fabric(prefix: str, hex_color: str, seed: int, contrast: float = 0.12) -> None:
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = 0.5 + 0.5 * np.sin(xx * (2.0 * np.pi / 10.0))
    weft = 0.5 + 0.5 * np.sin(yy * (2.0 * np.pi / 10.0))
    checker = (np.floor(xx / 5.0) + np.floor(yy / 5.0)) % 2.0
    weave = warp * checker + weft * (1.0 - checker)
    slub = fbm_periodic(SIZE, octaves=4, base_freq=8, seed=seed)
    fold = fbm_periodic(SIZE, octaves=3, base_freq=4, seed=seed + 1)
    base = hex_rgb(hex_color)
    shade = 0.90 + weave * contrast + (slub - 0.5) * 0.14 + (fold - 0.5) * 0.10
    col = base[None, None, :] * shade[..., None]
    height = weave * 0.65 + slub * 0.25 + fold * 0.10
    save_pair(prefix, col, height, normal_strength=3.2)


def make_accent_trim() -> None:
    """Neutral light woven Neolithic geometric border trim (tinted madder-red or woad-blue in Godot)."""
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = 0.5 + 0.5 * np.sin(xx * (2.0 * np.pi / 8.0))
    weft = 0.5 + 0.5 * np.sin(yy * (2.0 * np.pi / 8.0))
    weave = 0.5 * (warp + weft)
    slub = fbm_periodic(SIZE, octaves=3, base_freq=10, seed=44)
    # Subtle woven chevron/diamond edge motif along V
    band = ((yy % 128) < 16) | ((yy % 128) > 112)
    chevron = np.abs(((xx % 64) / 32.0) - 1.0)
    motif = (np.abs(((yy % 128) / 128.0) - 0.5) * 2.0 - chevron * 0.55)
    motif_line = (np.abs(motif) < 0.14).astype(np.float32)
    val = 0.80 + weave * 0.14 + (slub - 0.5) * 0.08
    # Lightly lighten geometric thread stitches so tint reads richly woven
    val = np.where(band, val * 0.72, val)
    val = np.clip(val + motif_line * 0.16, 0.35, 1.0)
    col = np.stack([val, val * 0.99, val * 0.97], axis=-1)
    height = weave * 0.55 + motif_line * 0.35 + slub * 0.10
    save_pair("survivor_accent", col, height, normal_strength=3.4)


def make_hide_or_leather(prefix: str, hex_a: str, hex_b: str, seed: int, normal_str: float) -> None:
    n1 = fbm_periodic(SIZE, octaves=5, base_freq=6, seed=seed)
    grain = fbm_periodic(SIZE, octaves=3, base_freq=42, seed=seed + 1)
    ca, cb = hex_rgb(hex_a), hex_rgb(hex_b)
    col = ca * (1.0 - n1[..., None]) + cb * n1[..., None] + (grain[..., None] - 0.5) * 0.06
    save_pair(prefix, col, n1 * 0.4 + grain * 0.6, normal_strength=normal_str)


def make_bronze() -> None:
    n1 = fbm_periodic(SIZE, octaves=5, base_freq=6, seed=71)
    hammer = fbm_periodic(SIZE, octaves=3, base_freq=18, seed=72)
    dent = np.abs(hammer - 0.5) * 2.0
    c_bright = np.array([0.82, 0.60, 0.28], dtype=np.float32)
    c_patina = np.array([0.46, 0.34, 0.19], dtype=np.float32)
    t = np.clip(n1 * 0.65 + (1.0 - dent) * 0.35, 0.0, 1.0)
    save_pair("survivor_bronze", c_patina * (1.0 - t[..., None]) + c_bright * t[..., None], dent * 0.72 + n1 * 0.28, normal_strength=2.4)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    make_skin()
    make_face(male=True)
    make_face(male=False)
    make_woven_fabric("survivor_linen", "#DCC7A4", seed=31, contrast=0.14)
    make_woven_fabric("survivor_wool", "#B0926A", seed=37, contrast=0.18)
    make_accent_trim()
    make_hide_or_leather("survivor_hide", "#493323", "#6B4E37", seed=51, normal_str=3.5)
    make_hide_or_leather("survivor_leather", "#231710", "#3E2B1E", seed=61, normal_str=2.8)
    make_bronze()
    print(f"[DONE] Generated 9 PBR texture pairs in {OUT_DIR}")


if __name__ == "__main__":
    main()
