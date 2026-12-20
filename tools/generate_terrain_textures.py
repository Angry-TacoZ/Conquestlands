"""Generate 4 matching 512x512 RGBA8 texture pairs for Terrain3D v1.1.0:
- Albedo PNGs pack height data in the Alpha channel (for Terrain3D height-blending).
- Normal PNGs pack roughness in the Alpha channel.
Slots:
  0: t3d_grass   (derived from game/assets/textures/grass.png + grass_normal.png)
  1: t3d_dirt    (derived from game/assets/textures/dirt.png + dirt_normal.png)
  2: t3d_riverbed (synthesized seamless wet pebble/sand riverbank + gravel)
  3: t3d_rock    (derived from game/assets/textures/stone.png + stone_normal.png)
"""
from pathlib import Path
import math
import random
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_TEX = REPO_ROOT / "game/assets/textures"
OUT_DIR = REPO_ROOT / "game/assets/terrain/textures"
SIZE = 512


def _lum_height(rgb_img: Image.Image, contrast: float = 1.25, bias: int = 128) -> Image.Image:
    gray = rgb_img.convert("L")
    px = gray.load()
    out = Image.new("L", rgb_img.size)
    opx = out.load()
    for y in range(rgb_img.size[1]):
        for x in range(rgb_img.size[0]):
            v = int((px[x, y] - 128) * contrast + bias)
            opx[x, y] = max(0, min(255, v))
    return out


def _convert_pair(src_albedo: str, src_normal: str, prefix: str, roughness: float, tint=(1.0, 1.0, 1.0)) -> None:
    alb = Image.open(SRC_TEX / src_albedo).convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    if tint != (1.0, 1.0, 1.0):
        px = alb.load()
        for y in range(SIZE):
            for x in range(SIZE):
                r, g, b = px[x, y]
                px[x, y] = (
                    max(0, min(255, int(r * tint[0]))),
                    max(0, min(255, int(g * tint[1]))),
                    max(0, min(255, int(b * tint[2]))),
                )
    h_chan = _lum_height(alb, contrast=1.35, bias=128)
    alb_rgba = alb.copy()
    alb_rgba.putalpha(h_chan)
    alb_out = OUT_DIR / f"{prefix}_albedo.png"
    alb_rgba.save(alb_out, "PNG")

    nrm = Image.open(SRC_TEX / src_normal).convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    rough_val = max(0, min(255, int(roughness * 255)))
    rough_chan = Image.new("L", (SIZE, SIZE), rough_val)
    nrm_rgba = nrm.copy()
    nrm_rgba.putalpha(rough_chan)
    nrm_out = OUT_DIR / f"{prefix}_normal.png"
    nrm_rgba.save(nrm_out, "PNG")
    print(f"Saved {alb_out.name} & {nrm_out.name} (512x512 RGBA8, rough={roughness})")


def _hash2(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _tile_noise(u: float, v: float, fx: int, fy: int, seed: int) -> float:
    x, y = u * fx, v * fy
    ix, iy = int(math.floor(x)), int(math.floor(y))
    rx, ry = x - ix, y - iy
    ux, uy = rx * rx * (3.0 - 2.0 * rx), ry * ry * (3.0 - 2.0 * ry)
    x0, x1 = ix % fx, (ix + 1) % fx
    y0, y1 = iy % fy, (iy + 1) % fy
    a = _hash2(x0, y0, seed)
    b = _hash2(x1, y0, seed)
    c = _hash2(x0, y1, seed)
    d = _hash2(x1, y1, seed)
    return (a * (1.0 - ux) + b * ux) * (1.0 - uy) + (c * (1.0 - ux) + d * ux) * uy


def _height_to_normal(height_img: Image.Image, strength: float, roughness: float) -> Image.Image:
    hpx = height_img.load()
    w, h = height_img.size
    out = Image.new("RGBA", (w, h))
    opx = out.load()
    r_byte = max(0, min(255, int(roughness * 255)))
    for y in range(h):
        ym, yp = (y - 1) % h, (y + 1) % h
        for x in range(w):
            xm, xp = (x - 1) % w, (x + 1) % w
            dx = (hpx[xp, y] - hpx[xm, y]) / 255.0 * strength
            dy = (hpx[x, yp] - hpx[x, ym]) / 255.0 * strength
            nx, ny, nz = -dx, -dy, 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            opx[x, y] = (
                max(0, min(255, int((nx * inv * 0.5 + 0.5) * 255))),
                max(0, min(255, int((ny * inv * 0.5 + 0.5) * 255))),
                max(0, min(255, int((nz * inv * 0.5 + 0.5) * 255))),
                r_byte,
            )
    return out


def _generate_riverbed(prefix: str) -> None:
    rng = random.Random(42077)
    alb = Image.new("RGB", (SIZE, SIZE))
    hmap = Image.new("L", (SIZE, SIZE), 75)
    apx = alb.load()
    hpx = hmap.load()

    # Warm wet sand/silt base
    for y in range(SIZE):
        v = y / SIZE
        for x in range(SIZE):
            u = x / SIZE
            n = _tile_noise(u, v, 8, 8, 17) * 0.6 + _tile_noise(u, v, 24, 24, 31) * 0.4
            apx[x, y] = (
                int(122 + (n - 0.5) * 32),
                int(110 + (n - 0.5) * 28),
                int(88 + (n - 0.5) * 24),
            )
            hpx[x, y] = max(0, min(255, int(68 + (n - 0.5) * 40)))

    adraw = ImageDraw.Draw(alb)
    hdraw = ImageDraw.Draw(hmap)
    # Seamless scattered smooth river pebbles (wrapped across edges)
    for _ in range(520):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        rx = rng.randint(5, 19)
        ry = rng.randint(4, 15)
        shade = rng.randint(76, 174)
        warm = rng.randint(-12, 16)
        col = (
            max(40, min(220, shade + warm)),
            max(40, min(215, shade + warm // 3)),
            max(40, min(210, shade - warm // 2)),
        )
        peb_h = max(110, min(245, 130 + int((rx + ry) * 3.0) + rng.randint(-18, 22)))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if cx + ox + rx < 0 or cx + ox - rx > SIZE or cy + oy + ry < 0 or cy + oy - ry > SIZE:
                    continue
                box = [cx + ox - rx, cy + oy - ry, cx + ox + rx, cy + oy + ry]
                adraw.ellipse(box, fill=col)
                hdraw.ellipse(box, fill=peb_h)

    alb = alb.filter(ImageFilter.GaussianBlur(radius=0.5))
    hmap = hmap.filter(ImageFilter.GaussianBlur(radius=1.0))

    alb_rgba = alb.copy()
    alb_rgba.putalpha(hmap)
    alb_out = OUT_DIR / f"{prefix}_albedo.png"
    alb_rgba.save(alb_out, "PNG")

    nrm_rgba = _height_to_normal(hmap, strength=3.2, roughness=0.48)
    nrm_out = OUT_DIR / f"{prefix}_normal.png"
    nrm_rgba.save(nrm_out, "PNG")
    print(f"Saved {alb_out.name} & {nrm_out.name} (512x512 RGBA8, rough=0.48)")


def _generate_forest_floor(prefix: str) -> None:
    rng = random.Random(88319)
    alb = Image.new("RGB", (SIZE, SIZE))
    hmap = Image.new("L", (SIZE, SIZE), 95)
    apx = alb.load()
    hpx = hmap.load()

    # Deep damp Appalachian humus soil mottled with velvety dark woodland moss
    for y in range(SIZE):
        v = y / SIZE
        for x in range(SIZE):
            u = x / SIZE
            n_moss = _tile_noise(u, v, 5, 5, 91) * 0.62 + _tile_noise(u, v, 15, 15, 107) * 0.38
            n_patch = _tile_noise(u, v, 10, 10, 127)
            n_fine = _tile_noise(u, v, 38, 38, 131)
            moss_w = max(0.0, min(1.0, (n_moss - 0.50) / 0.28))
            soil_r = 46 + (n_fine - 0.5) * 20 + (n_patch - 0.5) * 14
            soil_g = 34 + (n_fine - 0.5) * 15 + (n_patch - 0.5) * 10
            soil_b = 22 + (n_fine - 0.5) * 11 + (n_patch - 0.5) * 8
            moss_r = 34 + (n_fine - 0.5) * 14
            moss_g = 56 + (n_fine - 0.5) * 22
            moss_b = 22 + (n_fine - 0.5) * 10
            r = int(soil_r * (1.0 - moss_w) + moss_r * moss_w)
            g = int(soil_g * (1.0 - moss_w) + moss_g * moss_w)
            b = int(soil_b * (1.0 - moss_w) + moss_b * moss_w)
            apx[x, y] = (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
            hpx[x, y] = max(0, min(255, int(68 + moss_w * 52 + (n_fine - 0.5) * 32)))

    adraw = ImageDraw.Draw(alb)
    hdraw = ImageDraw.Draw(hmap)

    # Seamless decomposing dark twigs & hemlock needles
    for _ in range(1900):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        ang = rng.uniform(0.0, math.tau)
        ln = rng.randint(6, 20)
        dx = int(math.cos(ang) * ln)
        dy = int(math.sin(ang) * ln)
        col = rng.choice([
            (62, 43, 25),
            (74, 51, 29),
            (48, 35, 21),
            (84, 58, 31),
            (44, 48, 24),
        ])
        w = 2 if rng.random() < 0.22 else 1
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                x0, y0 = cx + ox, cy + oy
                x1, y1 = x0 + dx, y0 + dy
                if max(x0, x1) < 0 or min(x0, x1) >= SIZE or max(y0, y1) < 0 or min(y0, y1) >= SIZE:
                    continue
                adraw.line([x0, y0, x1, y1], fill=col, width=w)
                hdraw.line([x0, y0, x1, y1], fill=136 + w * 8, width=w)

    # Layered organic fallen oak/maple/beech leaf litter polygons (wrapped seamlessly)
    for _ in range(1150):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        ang = rng.uniform(0.0, math.tau)
        ln = rng.uniform(9.0, 21.0)
        wd = ln * rng.uniform(0.46, 0.72)
        col = rng.choice([
            (88, 56, 28),
            (102, 64, 30),
            (72, 46, 24),
            (114, 74, 35),
            (64, 41, 21),
            (96, 54, 27),
            (78, 58, 30),
            (58, 46, 23),
        ])
        lh = rng.randint(145, 224)
        ca, sa = math.cos(ang), math.sin(ang)
        local_pts = [
            (-ln * 0.5, 0.0),
            (-ln * 0.22, -wd * 0.45),
            (0.0, -wd * 0.52),
            (ln * 0.26, -wd * 0.38),
            (ln * 0.52, 0.0),
            (ln * 0.24, wd * 0.40),
            (0.0, wd * 0.52),
            (-ln * 0.24, wd * 0.44),
        ]
        rad_pad = int(ln) + 2
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if cx + ox + rad_pad < 0 or cx + ox - rad_pad > SIZE or cy + oy + rad_pad < 0 or cy + oy - rad_pad > SIZE:
                    continue
                pts = [(cx + ox + px * ca - py * sa, cy + oy + px * sa + py * ca) for (px, py) in local_pts]
                adraw.polygon(pts, fill=col)
                hdraw.polygon(pts, fill=lh)

    # Small dark scattered forest pebbles & humus flecks
    for _ in range(280):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        r = rng.randint(2, 5)
        sh = rng.randint(44, 86)
        adraw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(sh + 4, sh + 2, sh - 2))

    alb = alb.filter(ImageFilter.GaussianBlur(radius=0.35))
    hmap = hmap.filter(ImageFilter.GaussianBlur(radius=0.80))

    alb_rgba = alb.copy()
    alb_rgba.putalpha(hmap)
    alb_out = OUT_DIR / f"{prefix}_albedo.png"
    alb_rgba.save(alb_out, "PNG")

    nrm_rgba = _height_to_normal(hmap, strength=3.2, roughness=0.94)
    nrm_out = OUT_DIR / f"{prefix}_normal.png"
    nrm_rgba.save(nrm_out, "PNG")
    print(f"Saved {alb_out.name} & {nrm_out.name} (512x512 RGBA8, rough=0.94)")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    _convert_pair("grass.png", "grass_normal.png", "t3d_grass", roughness=0.88, tint=(0.94, 1.02, 0.90))
    _convert_pair("dirt_path.png", "dirt_path_normal.png", "t3d_dirt", roughness=0.92, tint=(1.02, 0.96, 0.88))
    _generate_riverbed("t3d_riverbed")
    _convert_pair("stone.png", "stone_normal.png", "t3d_rock", roughness=0.86, tint=(0.92, 0.95, 1.00))
    _generate_forest_floor("t3d_forest")


if __name__ == "__main__":
    main()
