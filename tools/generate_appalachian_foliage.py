"""Generate high-volume Appalachian PA summer leaf-cluster sheets & bark textures.

Outputs (in game/assets/models/cosmo_trees/):
- leaf_oak.png         (512x512 RGBA8, 64-74% opaque, lobed oak leaves + alpha bleed)
- leaf_maple.png       (512x512 RGBA8, 66-75% opaque, 5-lobed sugar maple cluster)
- leaf_beech.png       (512x512 RGBA8, 68-76% opaque, elliptical beech fan cluster)
- leaf_birch.png       (512x512 RGBA8, 56-65% opaque, serrate yellow/paper birch spray)
- leaf_hemlock.png     (512x512 RGBA8, 68-78% opaque, drooping feathery hemlock boughs)
- bark_beech.png       (512x512 RGB seamless smooth elephant-skin gray bark + moss)
- bark_beech_normal.png (512x512 RGB seamless normal map)
- bark_dead.png        (512x512 RGB seamless weathered silver-brown cracked snag bark)
"""
from pathlib import Path
import math
import random
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "game" / "assets" / "models" / "cosmo_trees"
SIZE = 512


def _clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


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


def _alpha_bleed(img: Image.Image, passes: int = 12) -> Image.Image:
    """Propagate edge RGB into transparent pixels to eliminate mipmap halo fringes."""
    w, h = img.size
    rgba = img.copy()
    px = rgba.load()
    # Compute average opaque color as fallback
    rs, gs, bs, cnt = 0, 0, 0, 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a > 128:
                rs += r
                gs += g
                bs += b
                cnt += 1
    avg = (rs // max(1, cnt), gs // max(1, cnt), bs // max(1, cnt))

    cur = bytearray(rgba.tobytes())
    nxt = bytearray(cur)
    for _ in range(passes):
        changed = False
        for y in range(h):
            y0 = max(0, y - 1)
            y1 = min(h - 1, y + 1)
            row = y * w * 4
            for x in range(w):
                idx = row + x * 4
                if cur[idx + 3] > 20:
                    continue
                x0 = max(0, x - 1)
                x1 = min(w - 1, x + 1)
                sr, sg, sb, n = 0, 0, 0, 0
                for ny in range(y0, y1 + 1):
                    nrow = ny * w * 4
                    for nx in range(x0, x1 + 1):
                        nidx = nrow + nx * 4
                        if cur[nidx + 3] > 20:
                            sr += cur[nidx]
                            sg += cur[nidx + 1]
                            sb += cur[nidx + 2]
                            n += 1
                if n > 0:
                    nxt[idx] = sr // n
                    nxt[idx + 1] = sg // n
                    nxt[idx + 2] = sb // n
                    nxt[idx + 3] = 255  # temporary marker for propagation
                    changed = True
        cur[:] = nxt
        if not changed:
            break

    # Restore original alpha channel while keeping bled RGB
    orig_bytes = img.tobytes()
    out_bytes = bytearray(cur)
    for i in range(0, len(out_bytes), 4):
        oa = orig_bytes[i + 3]
        out_bytes[i + 3] = oa
        if oa == 0 and out_bytes[i] == 0 and out_bytes[i + 1] == 0 and out_bytes[i + 2] == 0:
            out_bytes[i], out_bytes[i + 1], out_bytes[i + 2] = avg
    return Image.frombytes("RGBA", (w, h), bytes(out_bytes))


def _opaque_ratio(img: Image.Image) -> float:
    b = img.tobytes()
    total = img.size[0] * img.size[1]
    op = 0
    for i in range(3, len(b), 4):
        if b[i] >= 90:
            op += 1
    return op / float(total)


def _rot_pt(x: float, y: float, cx: float, cy: float, ang: float):
    ca, sa = math.cos(ang), math.sin(ang)
    return (cx + x * ca - y * sa, cy + x * sa + y * ca)


def _draw_oak_leaf(draw: ImageDraw.ImageDraw, cx: float, cy: float, length: float, width: float, ang: float, color, vein_color) -> None:
    pts = []
    # Lobed oak silhouette around local axis (0 = petiole base, -length = tip)
    steps = 28
    for i in range(steps + 1):
        t = i / steps
        y = -t * length
        base_env = math.sin(t * math.pi) ** 0.72
        lobe = 0.62 + 0.38 * max(0.0, math.sin(t * math.pi * 4.5 - 0.35))
        if t < 0.12:
            lobe = t / 0.12
        rx = width * 0.5 * base_env * lobe
        pts.append(_rot_pt(rx, y, cx, cy, ang))
    for i in range(steps, -1, -1):
        t = i / steps
        y = -t * length
        base_env = math.sin(t * math.pi) ** 0.72
        lobe = 0.62 + 0.38 * max(0.0, math.sin(t * math.pi * 4.5 - 0.35))
        if t < 0.12:
            lobe = t / 0.12
        rx = -width * 0.5 * base_env * lobe
        pts.append(_rot_pt(rx, y, cx, cy, ang))
    draw.polygon(pts, fill=color)
    tip = _rot_pt(0.0, -length * 0.88, cx, cy, ang)
    draw.line([(cx, cy), tip], fill=vein_color, width=max(1, int(width * 0.06)))


def _draw_maple_leaf(draw: ImageDraw.ImageDraw, cx: float, cy: float, size: float, ang: float, color, vein_color) -> None:
    # Pointed 5-lobed sugar maple silhouette
    pts = []
    lobes = [
        (-1.68, 0.34), (-1.28, 0.24),
        (-1.05, 0.72), (-0.72, 0.38),
        (-0.34, 0.84), (0.0, 1.06), (0.34, 0.84),
        (0.72, 0.38),
        (1.05, 0.72), (1.28, 0.24),
        (1.68, 0.34), (1.02, 0.04),
        (0.0, -0.02),
        (-1.02, 0.04),
    ]
    for a_off, r_frac in lobes:
        r = size * r_frac
        lx = math.sin(a_off) * r * 0.92
        ly = -math.cos(a_off) * r
        pts.append(_rot_pt(lx, ly, cx, cy, ang))
    draw.polygon(pts, fill=color)
    for v_ang, v_len in [(-1.02, 0.62), (0.0, 0.86), (1.02, 0.62)]:
        ep = _rot_pt(math.sin(v_ang) * size * v_len * 0.90, -math.cos(v_ang) * size * v_len, cx, cy, ang)
        draw.line([(cx, cy), ep], fill=vein_color, width=max(1, int(size * 0.03)))


def _draw_elliptic_leaf(draw: ImageDraw.ImageDraw, cx: float, cy: float, length: float, width: float, ang: float, color, vein_color, serrate: float = 0.06) -> None:
    pts = []
    steps = 22
    for side in (1.0, -1.0):
        rng_i = range(steps + 1) if side > 0 else range(steps, -1, -1)
        for i in rng_i:
            t = i / steps
            y = -t * length
            env = math.sin(t * math.pi) ** 0.82
            if side > 0 and t > 0.7:
                env *= (1.0 - (t - 0.7) * 0.25)
            tooth = 1.0 + serrate * (1.0 if (i % 2 == 0) else -1.0) * env
            pts.append(_rot_pt(side * width * 0.5 * env * tooth, y, cx, cy, ang))
    draw.polygon(pts, fill=color)
    tip = _rot_pt(0.0, -length * 0.90, cx, cy, ang)
    draw.line([(cx, cy), tip], fill=vein_color, width=max(1, int(width * 0.05)))


def _tint_leaf(base_lo, base_hi, depth_t: float, rng: random.Random):
    t = _clamp(depth_t + rng.uniform(-0.14, 0.14))
    r = int(base_lo[0] + (base_hi[0] - base_lo[0]) * t)
    g = int(base_lo[1] + (base_hi[1] - base_lo[1]) * t)
    b = int(base_lo[2] + (base_hi[2] - base_lo[2]) * t)
    return (max(10, min(255, r)), max(10, min(255, g)), max(10, min(255, b)), 255)


def _vein_col(col):
    return (max(8, int(col[0] * 0.82)), max(8, int(col[1] * 0.84)), max(8, int(col[2] * 0.78)), 255)


def _draw_twigs(draw: ImageDraw.ImageDraw, rng: random.Random, branches: int = 7) -> list:
    anchors = []
    root = (SIZE * 0.5, SIZE * 0.96)
    twig_col = (56, 42, 30, 255)
    # Main stem reaching up inside cluster
    stem_pts = [root, (SIZE * 0.5 + rng.uniform(-12, 12), SIZE * 0.65),
                (SIZE * 0.5 + rng.uniform(-18, 18), SIZE * 0.36),
                (SIZE * 0.5 + rng.uniform(-16, 16), SIZE * 0.14)]
    for i in range(len(stem_pts) - 1):
        draw.line([stem_pts[i], stem_pts[i + 1]], fill=twig_col, width=max(3, 8 - i * 2))
        for k in range(3):
            u = (k + 0.4) / 3.0
            anchors.append((stem_pts[i][0] + (stem_pts[i + 1][0] - stem_pts[i][0]) * u,
                            stem_pts[i][1] + (stem_pts[i + 1][1] - stem_pts[i][1]) * u))
    for bi in range(branches):
        side = -1.0 if bi % 2 == 0 else 1.0
        base_y = SIZE * (0.82 - (bi / float(branches)) * 0.62)
        bx0 = SIZE * 0.5 + rng.uniform(-10, 10)
        blen = SIZE * rng.uniform(0.22, 0.40) * (1.0 - max(0.0, (0.35 - base_y / SIZE) * 0.9))
        ang = side * rng.uniform(0.55, 1.18)
        bx1 = bx0 + math.sin(ang) * blen
        by1 = base_y - math.cos(ang) * blen
        draw.line([(bx0, base_y), (bx1, by1)], fill=twig_col, width=4)
        for s in (0.28, 0.55, 0.78, 0.98):
            anchors.append((bx0 + (bx1 - bx0) * s, base_y + (by1 - base_y) * s))
    return anchors


def _finalize_foliage(img: Image.Image, target_lo: float, target_hi: float, name: str) -> None:
    ratio = _opaque_ratio(img)
    # Slight RGB softness inside cluster without destroying crisp scissor edges
    bled = _alpha_bleed(img, passes=10)
    out = OUT_DIR / f"{name}.png"
    bled.save(out, "PNG")
    print(f"Saved {out.name}: opaque={ratio * 100.0:.1f}% (target {target_lo*100:.0f}-{target_hi*100:.0f}%)")


def gen_oak() -> None:
    rng = random.Random(10101)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    anchors = _draw_twigs(draw, rng, branches=8)
    lo, hi = (38, 66, 28), (92, 122, 50)
    # Dense background shaded leaves filling cluster interior
    for i in range(280):
        ax, ay = rng.choice(anchors)
        px = ax + rng.uniform(-78, 78)
        py = ay + rng.uniform(-68, 68)
        # Keep organic oval mask away from square borders
        dx, dy = (px - SIZE * 0.5) / (SIZE * 0.47), (py - SIZE * 0.50) / (SIZE * 0.48)
        if dx * dx + dy * dy > 1.06:
            continue
        ang = rng.uniform(-math.pi, math.pi)
        col = _tint_leaf(lo, hi, 0.22 if i < 155 else 0.72, rng)
        _draw_oak_leaf(draw, px, py, rng.uniform(68, 108), rng.uniform(40, 64), ang, col, _vein_col(col))
    # Outer sunlit crown rim leaves
    for _ in range(96):
        th = rng.uniform(0, math.tau)
        rad = rng.uniform(0.54, 0.94)
        px = SIZE * 0.5 + math.cos(th) * SIZE * 0.37 * rad
        py = SIZE * 0.50 + math.sin(th) * SIZE * 0.39 * rad
        col = _tint_leaf(lo, hi, rng.uniform(0.58, 0.96), rng)
        _draw_oak_leaf(draw, px, py, rng.uniform(56, 88), rng.uniform(34, 54), th + math.pi * 0.5 + rng.uniform(-0.5, 0.5), col, _vein_col(col))
    _finalize_foliage(img, 0.64, 0.74, "leaf_oak")


def gen_maple() -> None:
    rng = random.Random(20202)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    anchors = _draw_twigs(draw, rng, branches=8)
    lo, hi = (44, 76, 30), (108, 138, 56)
    for i in range(290):
        ax, ay = rng.choice(anchors)
        px = ax + rng.uniform(-80, 80)
        py = ay + rng.uniform(-68, 68)
        dx, dy = (px - SIZE * 0.5) / (SIZE * 0.47), (py - SIZE * 0.49) / (SIZE * 0.48)
        if dx * dx + dy * dy > 1.05:
            continue
        ang = rng.uniform(-math.pi, math.pi)
        col = _tint_leaf(lo, hi, 0.20 if i < 160 else 0.74, rng)
        _draw_maple_leaf(draw, px, py, rng.uniform(62, 102), ang, col, _vein_col(col))
    for _ in range(92):
        th = rng.uniform(0, math.tau)
        rad = rng.uniform(0.52, 0.94)
        px = SIZE * 0.5 + math.cos(th) * SIZE * 0.37 * rad
        py = SIZE * 0.49 + math.sin(th) * SIZE * 0.39 * rad
        col = _tint_leaf(lo, hi, rng.uniform(0.60, 0.96), rng)
        _draw_maple_leaf(draw, px, py, rng.uniform(52, 80), th + math.pi * 0.5 + rng.uniform(-0.5, 0.5), col, _vein_col(col))
    _finalize_foliage(img, 0.66, 0.75, "leaf_maple")


def gen_beech() -> None:
    rng = random.Random(30303)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    anchors = _draw_twigs(draw, rng, branches=9)
    lo, hi = (34, 64, 26), (86, 118, 48)
    for i in range(300):
        ax, ay = rng.choice(anchors)
        px = ax + rng.uniform(-76, 76)
        py = ay + rng.uniform(-66, 66)
        dx, dy = (px - SIZE * 0.5) / (SIZE * 0.47), (py - SIZE * 0.50) / (SIZE * 0.48)
        if dx * dx + dy * dy > 1.06:
            continue
        ang = rng.uniform(-math.pi, math.pi)
        col = _tint_leaf(lo, hi, 0.20 if i < 165 else 0.72, rng)
        _draw_elliptic_leaf(draw, px, py, rng.uniform(66, 102), rng.uniform(40, 62), ang, col, _vein_col(col), serrate=0.05)
    for _ in range(95):
        th = rng.uniform(0, math.tau)
        rad = rng.uniform(0.55, 0.94)
        px = SIZE * 0.5 + math.cos(th) * SIZE * 0.37 * rad
        py = SIZE * 0.50 + math.sin(th) * SIZE * 0.39 * rad
        col = _tint_leaf(lo, hi, rng.uniform(0.55, 0.92), rng)
        _draw_elliptic_leaf(draw, px, py, rng.uniform(54, 84), rng.uniform(32, 50), th + math.pi * 0.5 + rng.uniform(-0.4, 0.4), col, _vein_col(col), serrate=0.05)
    _finalize_foliage(img, 0.68, 0.76, "leaf_beech")


def gen_birch() -> None:
    rng = random.Random(40404)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    anchors = _draw_twigs(draw, rng, branches=9)
    lo, hi = (58, 94, 34), (120, 148, 60)
    for i in range(260):
        ax, ay = rng.choice(anchors)
        px = ax + rng.uniform(-74, 74)
        py = ay + rng.uniform(-62, 62)
        dx, dy = (px - SIZE * 0.5) / (SIZE * 0.45), (py - SIZE * 0.49) / (SIZE * 0.47)
        if dx * dx + dy * dy > 1.03:
            continue
        ang = rng.uniform(-math.pi, math.pi)
        col = _tint_leaf(lo, hi, 0.25 if i < 130 else 0.78, rng)
        _draw_elliptic_leaf(draw, px, py, rng.uniform(54, 84), rng.uniform(32, 52), ang, col, _vein_col(col), serrate=0.10)
    for _ in range(72):
        th = rng.uniform(0, math.tau)
        rad = rng.uniform(0.50, 0.90)
        px = SIZE * 0.5 + math.cos(th) * SIZE * 0.35 * rad
        py = SIZE * 0.49 + math.sin(th) * SIZE * 0.37 * rad
        col = _tint_leaf(lo, hi, rng.uniform(0.60, 0.96), rng)
        _draw_elliptic_leaf(draw, px, py, rng.uniform(46, 72), rng.uniform(28, 44), th + math.pi * 0.5 + rng.uniform(-0.4, 0.4), col, _vein_col(col), serrate=0.10)
    _finalize_foliage(img, 0.56, 0.65, "leaf_birch")


def _draw_hemlock_spray(draw: ImageDraw.ImageDraw, x0: float, y0: float, length: float, ang: float, rng: random.Random, lo, hi, depth_t: float) -> None:
    x1 = x0 + math.sin(ang) * length
    y1 = y0 - math.cos(ang) * length
    steps = max(24, int(length / 3.8))
    # Central woody stem
    draw.line([(x0, y0), (x1, y1)], fill=(44, 34, 24, 255), width=4)
    for i in range(steps):
        t = i / float(steps)
        sx = x0 + (x1 - x0) * t
        sy = y0 + (y1 - y0) * t
        nlen = (1.0 - t * 0.50) * rng.uniform(26.0, 44.0)
        for side in (-1.0, 1.0):
            nang = ang + side * rng.uniform(0.82, 1.18)
            nx = sx + math.sin(nang) * nlen
            ny = sy - math.cos(nang) * nlen
            px = -math.cos(nang) * 4.5
            py = -math.sin(nang) * 4.5
            col = _tint_leaf(lo, hi, depth_t + t * 0.28, rng)
            draw.polygon([(sx - px, sy - py), (sx + px, sy + py), (nx, ny)], fill=col)


def gen_hemlock() -> None:
    rng = random.Random(50505)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    lo, hi = (22, 46, 22), (56, 86, 40)
    # Dense layered feathery drooping flat-needle boughs filling 68-78%
    for pass_i in range(3):
        depth_base = 0.08 if pass_i == 0 else (0.36 if pass_i == 1 else 0.64)
        count = 28 if pass_i == 0 else (26 if pass_i == 1 else 22)
        for k in range(count):
            t = k / float(count - 1)
            side = -1.0 if k % 2 == 0 else 1.0
            bx = SIZE * 0.5 + rng.uniform(-38, 38)
            by = SIZE * (0.94 - t * 0.78)
            max_len = SIZE * (0.48 - abs(t - 0.40) * 0.28)
            ang = side * rng.uniform(0.38, 1.38) + rng.uniform(-0.20, 0.20)
            _draw_hemlock_spray(draw, bx, by, max_len * rng.uniform(0.80, 1.10), ang, rng, lo, hi, depth_base)
    # Fill core upward leaders
    for _ in range(16):
        bx = SIZE * 0.5 + rng.uniform(-56, 56)
        by = SIZE * rng.uniform(0.55, 0.92)
        _draw_hemlock_spray(draw, bx, by, rng.uniform(135, 220), rng.uniform(-0.45, 0.45), rng, lo, hi, 0.42)
    _finalize_foliage(img, 0.68, 0.78, "leaf_hemlock")


def _height_to_normal_rgb(hmap: Image.Image, strength: float) -> Image.Image:
    hpx = hmap.load()
    w, h = hmap.size
    out = Image.new("RGB", (w, h))
    opx = out.load()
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
            )
    return out


def gen_bark_beech() -> None:
    rng = random.Random(60606)
    alb = Image.new("RGB", (SIZE, SIZE))
    hmap = Image.new("L", (SIZE, SIZE), 128)
    apx, hpx = alb.load(), hmap.load()
    for y in range(SIZE):
        v = y / SIZE
        for x in range(SIZE):
            u = x / SIZE
            n_macro = _tile_noise(u, v, 5, 5, 11) * 0.6 + _tile_noise(u, v, 14, 14, 23) * 0.4
            n_fine = _tile_noise(u, v, 36, 18, 37)
            n_moss = _tile_noise(u, v, 6, 8, 53) * 0.7 + _tile_noise(u, v, 16, 16, 71) * 0.3
            base = 118 + (n_macro - 0.5) * 34 + (n_fine - 0.5) * 16
            r = base * 0.96
            g = base * 0.97
            b = base * 0.92
            if n_moss > 0.66:
                mw = _clamp((n_moss - 0.66) / 0.24) * 0.62
                r = r * (1.0 - mw) + 52 * mw
                g = g * (1.0 - mw) + 74 * mw
                b = b * (1.0 - mw) + 42 * mw
            apx[x, y] = (int(_clamp(r, 0, 255)), int(_clamp(g, 0, 255)), int(_clamp(b, 0, 255)))
            hpx[x, y] = int(_clamp(120 + (n_macro - 0.5) * 44 + (n_fine - 0.5) * 28, 0, 255))
    adraw, hdraw = ImageDraw.Draw(alb), ImageDraw.Draw(hmap)
    for _ in range(340):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        ln = rng.randint(10, 42)
        col = rng.randint(74, 98)
        for ox in (-SIZE, 0, SIZE):
            if cx + ox + ln < 0 or cx + ox > SIZE:
                continue
            adraw.line([cx + ox, cy, cx + ox + ln, cy], fill=(col, col - 2, col - 6), width=rng.randint(1, 2))
            hdraw.line([cx + ox, cy, cx + ox + ln, cy], fill=92, width=1)
    hmap = hmap.filter(ImageFilter.GaussianBlur(radius=0.7))
    nrm = _height_to_normal_rgb(hmap, strength=2.2)
    alb.save(OUT_DIR / "bark_beech.png", "PNG")
    nrm.save(OUT_DIR / "bark_beech_normal.png", "PNG")
    print("Saved bark_beech.png & bark_beech_normal.png")


def gen_bark_dead() -> None:
    rng = random.Random(70707)
    alb = Image.new("RGB", (SIZE, SIZE))
    apx = alb.load()
    for y in range(SIZE):
        v = y / SIZE
        for x in range(SIZE):
            u = x / SIZE
            n_fib = _tile_noise(u, v, 28, 6, 83) * 0.65 + _tile_noise(u, v, 64, 14, 97) * 0.35
            n_m = _tile_noise(u, v, 6, 6, 109)
            base = 82 + (n_fib - 0.5) * 46 + (n_m - 0.5) * 24
            apx[x, y] = (
                int(_clamp(base * 1.03, 20, 175)),
                int(_clamp(base * 0.96, 20, 165)),
                int(_clamp(base * 0.86, 18, 150)),
            )
    adraw = ImageDraw.Draw(alb)
    for _ in range(180):
        cx = rng.randint(0, SIZE - 1)
        cy = rng.randint(0, SIZE - 1)
        ln = rng.randint(45, 160)
        for oy in (-SIZE, 0, SIZE):
            adraw.line([cx, cy + oy, cx + rng.randint(-6, 6), cy + oy + ln], fill=(38, 33, 28), width=rng.randint(1, 3))
    alb = alb.filter(ImageFilter.GaussianBlur(radius=0.4))
    alb.save(OUT_DIR / "bark_dead.png", "PNG")
    print("Saved bark_dead.png")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    gen_oak()
    gen_maple()
    gen_beech()
    gen_birch()
    gen_hemlock()
    gen_bark_beech()
    gen_bark_dead()


if __name__ == "__main__":
    main()
