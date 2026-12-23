"""Generate crisp 64x64 RGBA RPG icons for Conquestlands inventory & character panel.

Renders at 256x256 supersampled resolution and downsamples via LANCZOS into:
- game/assets/icons/*.png (32 item icons + 7 empty equipment slot silhouettes)
- art/previews/icons_contact_sheet.png (preview sheet for visual inspection)
"""

import math
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "game" / "assets" / "icons"
SHEET_PATH = ROOT / "art" / "previews" / "icons_contact_sheet.png"

S = 256  # Supersample size
FINAL = 64
OUTLINE = (24, 20, 18, 255)


def new_canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def save_icon(img: Image.Image, name: str) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    final = img.resize((FINAL, FINAL), Image.Resampling.LANCZOS)
    final.save(OUT_DIR / f"{name}.png")


def poly(d: ImageDraw.ImageDraw, pts, fill, outline=OUTLINE, width=9):
    d.polygon(pts, fill=fill)
    if outline and width > 0:
        d.line(pts + [pts[0]], fill=outline, width=width, joint="curve")


# ==============================================================================
# RESOURCES (8)
# ==============================================================================

def draw_wood() -> Image.Image:
    img, d = new_canvas()
    # Two stacked logs
    for ox, oy, col in ((0, 26, (124, 78, 42, 255)), (-18, -22, (152, 98, 52, 255))):
        body = [(52 + ox, 118 + oy), (186 + ox, 64 + oy), (210 + ox, 110 + oy), (76 + ox, 166 + oy)]
        poly(d, body, col, OUTLINE, 9)
        d.ellipse([40 + ox, 112 + oy, 94 + ox, 170 + oy], fill=(208, 166, 114, 255), outline=OUTLINE, width=8)
        d.ellipse([54 + ox, 126 + oy, 80 + ox, 156 + oy], outline=(146, 102, 58, 255), width=5)
        d.line([(98 + ox, 116 + oy), (168 + ox, 86 + oy)], fill=(96, 58, 30, 255), width=6)
    return img


def draw_stone() -> Image.Image:
    img, d = new_canvas()
    rock = [(46, 170), (62, 94), (124, 52), (192, 82), (214, 148), (178, 198), (88, 202)]
    poly(d, rock, (132, 138, 144, 255), OUTLINE, 10)
    poly(d, [(62, 94), (124, 52), (156, 112), (96, 130)], (176, 182, 188, 255), None, 0)
    poly(d, [(156, 112), (192, 82), (214, 148), (178, 198), (132, 178)], (96, 102, 110, 255), None, 0)
    d.line([(62, 94), (124, 52), (192, 82), (214, 148), (178, 198), (88, 202), (46, 170), (62, 94)], fill=OUTLINE, width=10, joint="curve")
    d.line([(96, 130), (156, 112), (132, 178)], fill=(70, 74, 80, 255), width=6)
    return img


def draw_hide() -> Image.Image:
    img, d = new_canvas()
    pts = [
        (82, 42), (128, 60), (174, 42), (206, 76), (186, 128),
        (214, 184), (168, 212), (128, 188), (88, 212), (42, 184),
        (70, 128), (50, 76),
    ]
    poly(d, pts, (164, 112, 68, 255), OUTLINE, 10)
    inner = [
        (96, 68), (128, 82), (160, 68), (176, 92), (162, 128),
        (178, 168), (148, 182), (128, 166), (108, 182), (78, 168),
        (94, 128), (80, 92),
    ]
    poly(d, inner, (196, 144, 96, 255), (124, 80, 44, 255), 5)
    d.line([(128, 84), (128, 164)], fill=(124, 80, 44, 255), width=6)
    return img


def draw_ore(vein_col, highlight_col) -> Image.Image:
    img = draw_stone()
    d = ImageDraw.Draw(img)
    crystals = [
        [(100, 124), (120, 68), (146, 102), (132, 140)],
        [(142, 144), (178, 96), (192, 134), (162, 164)],
        [(78, 152), (100, 132), (118, 166), (86, 178)],
    ]
    for c in crystals:
        poly(d, c, vein_col, OUTLINE, 8)
        d.line([c[0], c[1]], fill=highlight_col, width=7)
    return img


def draw_bronze() -> Image.Image:
    img, d = new_canvas()
    # Isometric bronze ingot
    poly(d, [(36, 142), (156, 74), (222, 108), (102, 178)], (232, 172, 82, 255), OUTLINE, 9)
    poly(d, [(36, 142), (102, 178), (102, 206), (36, 170)], (178, 118, 44, 255), OUTLINE, 9)
    poly(d, [(102, 178), (222, 108), (222, 136), (102, 206)], (134, 86, 28, 255), OUTLINE, 9)
    d.line([(72, 138), (160, 88)], fill=(255, 224, 152, 255), width=8)
    return img


def draw_arrows() -> Image.Image:
    img, d = new_canvas()
    for ox, oy in ((-24, 16), (0, 0), (24, -14)):
        d.line([(68 + ox, 198 + oy), (182 + ox, 66 + oy)], fill=(156, 106, 58, 255), width=12)
        d.line([(68 + ox, 198 + oy), (182 + ox, 66 + oy)], fill=OUTLINE, width=4)
        # Head
        poly(d, [(172 + ox, 58 + oy), (206 + ox, 44 + oy), (192 + ox, 82 + oy)], (178, 186, 196, 255), OUTLINE, 7)
        # Fletching
        poly(d, [(56 + ox, 194 + oy), (44 + ox, 164 + oy), (82 + ox, 174 + oy)], (218, 72, 62, 255), OUTLINE, 6)
        poly(d, [(66 + ox, 206 + oy), (96 + ox, 212 + oy), (84 + ox, 180 + oy)], (236, 228, 210, 255), OUTLINE, 6)
    return img


def draw_yarrow() -> Image.Image:
    img, d = new_canvas()
    stem_col = (96, 128, 74, 255)
    leaf_col = (74, 104, 58, 255)
    # Stems (dark outline pass under green pass so edges stay inked).
    tips = [(128, 54), (72, 88), (184, 88)]
    for tip in tips:
        d.line([(128, 234), tip], fill=OUTLINE, width=26)
        d.line([(128, 234), tip], fill=stem_col, width=15)
    # Basal fern leaves: pointed leaflets fanning from the stem bases.
    for cx, cy, dx, dy in [(104, 196, -46, 26), (152, 196, 46, 26), (92, 164, -38, 20), (164, 164, 38, 20)]:
        poly(d, [(cx, cy), (cx + dx, cy + dy - 14), (cx + dx * 1.35, cy + dy + 6),
                 (cx + dx * 0.4, cy + dy + 12)], leaf_col, OUTLINE, 8)
    for cx, cy, dx, dy in [(120, 220, -40, 14), (136, 220, 40, 14)]:
        poly(d, [(cx, cy), (cx + dx, cy + dy - 12), (cx + dx * 1.3, cy + dy + 5),
                 (cx + dx * 0.4, cy + dy + 10)], leaf_col, OUTLINE, 8)
    # Flower heads: clusters of cream florets with golden centres.
    for cx, cy in tips:
        for dx, dy in [(-26, 10), (26, 10), (-13, -12), (13, -12), (0, 16), (-20, -4), (20, -4)]:
            x, y = cx + dx, cy + dy
            d.ellipse([x - 17, y - 17, x + 17, y + 17], fill=(246, 238, 214, 255), outline=OUTLINE, width=7)
        for dx, dy in [(-26, 10), (26, 10), (-13, -12), (13, -12), (0, 16), (-20, -4), (20, -4), (0, 0)]:
            x, y = cx + dx, cy + dy
            d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=(210, 160, 50, 255), outline=OUTLINE, width=4)
    return img


# ==============================================================================
# TOOLS, WEAPONS & SHIELDS (9)
# ==============================================================================

def draw_plant_fiber() -> Image.Image:
    img, d = new_canvas()
    stems = [
        ([(108, 220), (100, 146), (62, 61)], (169, 186, 85, 255)),
        ([(119, 224), (125, 143), (111, 35)], (200, 202, 109, 255)),
        ([(131, 223), (142, 142), (161, 48)], (135, 164, 73, 255)),
        ([(148, 221), (160, 129), (202, 70)], (188, 177, 93, 255)),
    ]
    for points, color in stems:
        d.line(points, fill=OUTLINE, width=29, joint="curve")
        d.line(points, fill=color, width=15, joint="curve")
    poly(d, [(95, 169), (158, 175), (156, 196), (97, 190)], (172, 122, 65, 255), OUTLINE, 6)
    return img


def draw_stone_sickle() -> Image.Image:
    img, d = new_canvas()
    d.line([(54, 216), (112, 123)], fill=OUTLINE, width=31)
    d.line([(54, 216), (112, 123)], fill=(153, 98, 57, 255), width=17)
    outline = [(96, 133), (93, 99), (110, 64), (142, 43), (181, 43),
               (213, 64), (229, 101), (204, 80), (178, 76), (151, 86),
               (134, 111), (129, 143)]
    poly(d, outline, (137, 151, 158, 255), OUTLINE, 9)
    d.line(outline[6:12], fill=(211, 223, 222, 255), width=8)
    poly(d, [(92, 126), (132, 141), (123, 159), (83, 143)], (133, 83, 47, 255), OUTLINE, 6)
    return img


def draw_axe(head_col, hi_col, lash_col) -> Image.Image:
    img, d = new_canvas()
    # Handle
    d.line([(56, 208), (176, 62)], fill=OUTLINE, width=30)
    d.line([(56, 208), (176, 62)], fill=(152, 102, 56, 255), width=18)
    # Grip wrap
    d.line([(62, 200), (96, 158)], fill=lash_col, width=22)
    # Wedge blade
    blade = [(134, 80), (178, 42), (218, 92), (196, 146), (146, 104)]
    poly(d, blade, head_col, OUTLINE, 10)
    d.line([(178, 42), (218, 92), (196, 146)], fill=hi_col, width=8)
    # Collar lashing
    d.line([(132, 92), (166, 68)], fill=lash_col, width=16)
    d.line([(136, 108), (168, 86)], fill=lash_col, width=12)
    return img


def draw_pickaxe(head_col, hi_col, lash_col) -> Image.Image:
    img, d = new_canvas()
    d.line([(58, 210), (170, 74)], fill=OUTLINE, width=30)
    d.line([(58, 210), (170, 74)], fill=(152, 102, 56, 255), width=18)
    d.line([(64, 202), (98, 162)], fill=lash_col, width=22)
    head = [(92, 54), (156, 48), (216, 108), (226, 156), (186, 114), (142, 82), (98, 82)]
    poly(d, head, head_col, OUTLINE, 10)
    d.line([(156, 48), (216, 108), (226, 156)], fill=hi_col, width=7)
    d.ellipse([136, 56, 174, 96], fill=lash_col, outline=OUTLINE, width=8)
    return img


def draw_spear(tip_col, hi_col, collar_col) -> Image.Image:
    img, d = new_canvas()
    d.line([(42, 216), (174, 82)], fill=OUTLINE, width=24)
    d.line([(42, 216), (174, 82)], fill=(154, 106, 58, 255), width=14)
    d.line([(154, 102), (174, 82)], fill=collar_col, width=22)
    tip = [(158, 70), (222, 32), (186, 96), (168, 88)]
    poly(d, tip, tip_col, OUTLINE, 9)
    d.line([(168, 88), (222, 32)], fill=hi_col, width=6)
    return img


def draw_bow() -> Image.Image:
    img, d = new_canvas()
    # Bowstring
    d.line([(154, 34), (154, 222)], fill=(224, 212, 184, 255), width=7)
    # Recurve limbs
    pts = [(154, 34), (112, 46), (78, 88), (68, 128), (78, 168), (112, 210), (154, 222)]
    d.line(pts, fill=OUTLINE, width=26, joint="curve")
    d.line(pts, fill=(166, 112, 58, 255), width=14, joint="curve")
    # Leather grip
    d.rectangle([58, 108, 82, 148], fill=(120, 74, 40, 255), outline=OUTLINE, width=6)
    # Nocked arrow
    d.line([(154, 128), (218, 128)], fill=(192, 148, 86, 255), width=8)
    poly(d, [(204, 112), (234, 128), (204, 144)], (178, 186, 196, 255), OUTLINE, 6)
    return img


def draw_shield(body_col, rim_col, boss_col, planks: bool) -> Image.Image:
    img, d = new_canvas()
    d.ellipse([36, 36, 220, 220], fill=rim_col, outline=OUTLINE, width=12)
    d.ellipse([58, 58, 198, 198], fill=body_col, outline=OUTLINE, width=8)
    if planks:
        for px in (96, 128, 160):
            d.line([(px, 60), (px, 196)], fill=(112, 72, 38, 255), width=5)
    else:
        for a in range(0, 360, 45):
            rad = math.radians(a)
            rx = 128 + math.cos(rad) * 80
            ry = 128 + math.sin(rad) * 80
            d.ellipse([rx - 7, ry - 7, rx + 7, ry + 7], fill=(248, 212, 124, 255), outline=OUTLINE, width=3)
    d.ellipse([98, 98, 158, 158], fill=boss_col, outline=OUTLINE, width=9)
    d.arc([108, 108, 148, 148], 200, 310, fill=(255, 236, 192, 255), width=7)
    return img


# ==============================================================================
# ARMOR PIECES (3 TIERS x 5 SLOTS = 15)
# ==============================================================================

def draw_helm(main_col, trim_col, hi_col, is_hood=False, is_plate=False) -> Image.Image:
    img, d = new_canvas()
    if is_hood:
        pts = [(56, 206), (48, 128), (78, 62), (128, 42), (178, 62), (208, 128), (200, 206), (168, 200), (162, 142), (128, 118), (94, 142), (88, 200)]
        poly(d, pts, main_col, OUTLINE, 10)
        d.arc([78, 68, 178, 184], 180, 360, fill=trim_col, width=10)
    else:
        pts = [(64, 186), (58, 118), (82, 62), (128, 44), (174, 62), (198, 118), (192, 186), (156, 186), (150, 134), (128, 126), (106, 134), (100, 186)]
        poly(d, pts, main_col, OUTLINE, 10)
        d.rectangle([62, 112, 194, 132], fill=trim_col, outline=OUTLINE, width=6)
        if is_plate:
            d.rectangle([120, 44, 136, 146], fill=trim_col, outline=OUTLINE, width=5)
            d.arc([84, 58, 172, 120], 200, 290, fill=hi_col, width=8)
    return img


def draw_chest(main_col, trim_col, hi_col) -> Image.Image:
    img, d = new_canvas()
    pts = [
        (78, 48), (106, 68), (128, 74), (150, 68), (178, 48),
        (216, 86), (196, 128), (174, 116), (178, 208),
        (78, 208), (82, 116), (60, 128), (40, 86),
    ]
    poly(d, pts, main_col, OUTLINE, 10)
    d.rectangle([80, 170, 176, 192], fill=trim_col, outline=OUTLINE, width=6)
    d.rectangle([118, 166, 138, 196], fill=hi_col, outline=OUTLINE, width=5)
    d.line([(128, 76), (128, 168)], fill=trim_col, width=7)
    d.line([(86, 82), (112, 102)], fill=hi_col, width=7)
    return img


def draw_legs(main_col, trim_col, hi_col) -> Image.Image:
    img, d = new_canvas()
    pts = [
        (68, 48), (188, 48), (200, 208), (144, 208),
        (128, 126), (112, 208), (56, 208),
    ]
    poly(d, pts, main_col, OUTLINE, 10)
    d.rectangle([66, 48, 190, 74], fill=trim_col, outline=OUTLINE, width=7)
    d.rectangle([118, 46, 138, 76], fill=hi_col, outline=OUTLINE, width=5)
    d.line([(72, 148), (108, 148)], fill=trim_col, width=8)
    d.line([(148, 148), (184, 148)], fill=trim_col, width=8)
    return img


def draw_boots(main_col, trim_col, hi_col) -> Image.Image:
    img, d = new_canvas()
    pts = [(74, 52), (142, 52), (146, 138), (206, 158), (208, 200), (66, 200), (66, 138)]
    poly(d, pts, main_col, OUTLINE, 10)
    d.rectangle([68, 52, 148, 80], fill=trim_col, outline=OUTLINE, width=7)
    d.rectangle([62, 184, 212, 204], fill=(64, 54, 46, 255), outline=OUTLINE, width=6)
    d.line([(84, 100), (132, 100)], fill=hi_col, width=7)
    return img


def draw_wrists(main_col, trim_col, hi_col) -> Image.Image:
    img, d = new_canvas()
    # Pair of cuffed bracers/vambraces angled side by side
    for ox, oy in ((-42, 8), (42, -8)):
        pts = [(88 + ox, 76 + oy), (156 + ox, 66 + oy), (168 + ox, 182 + oy), (102 + ox, 194 + oy)]
        poly(d, pts, main_col, OUTLINE, 9)
        d.line([(92 + ox, 100 + oy), (156 + ox, 90 + oy)], fill=trim_col, width=10)
        d.line([(98 + ox, 158 + oy), (164 + ox, 148 + oy)], fill=trim_col, width=10)
        d.line([(122 + ox, 96 + oy), (130 + ox, 152 + oy)], fill=hi_col, width=6)
    return img


# ==============================================================================
# EMPTY CHARACTER SLOT SILHOUETTES (7)
# ==============================================================================

def draw_silhouette(kind: str) -> Image.Image:
    img, d = new_canvas()
    c = (150, 162, 178, 120)
    if kind == "head":
        d.arc([68, 56, 188, 190], 180, 360, fill=c, width=12)
        d.line([(68, 122), (68, 184), (102, 184), (108, 140), (148, 140), (154, 184), (188, 184), (188, 122)], fill=c, width=12, joint="curve")
    elif kind == "chest":
        pts = [(82, 54), (128, 76), (174, 54), (206, 92), (184, 124), (170, 114), (172, 200), (84, 200), (86, 114), (72, 124), (50, 92)]
        d.line(pts + [pts[0]], fill=c, width=11, joint="curve")
    elif kind == "legs":
        pts = [(70, 54), (186, 54), (196, 200), (144, 200), (128, 126), (112, 200), (60, 200)]
        d.line(pts + [pts[0]], fill=c, width=11, joint="curve")
    elif kind == "feet":
        pts = [(78, 58), (138, 58), (142, 140), (202, 158), (202, 196), (68, 196)]
        d.line(pts + [pts[0]], fill=c, width=11, joint="curve")
    elif kind == "wrists":
        for ox in (-38, 38):
            pts = [(94 + ox, 76), (154 + ox, 68), (164 + ox, 180), (106 + ox, 188)]
            d.line(pts + [pts[0]], fill=c, width=10, joint="curve")
    elif kind == "weapon":
        d.line([(56, 202), (176, 80)], fill=c, width=16)
        pts = [(158, 66), (212, 42), (186, 96)]
        d.line(pts + [pts[0]], fill=c, width=11, joint="curve")
    elif kind == "off_hand":
        d.ellipse([48, 48, 208, 208], outline=c, width=12)
        d.ellipse([98, 98, 158, 158], outline=c, width=10)
    return img


def main() -> None:
    icons: dict[str, Image.Image] = {}

    # Resources
    icons["wood"] = draw_wood()
    icons["stone"] = draw_stone()
    icons["hide"] = draw_hide()
    icons["copper"] = draw_ore((228, 118, 48, 255), (255, 192, 128, 255))
    icons["tin"] = draw_ore((186, 208, 228, 255), (238, 246, 255, 255))
    icons["iron"] = draw_ore((132, 72, 49, 255), (229, 181, 151, 255))
    icons["bronze"] = draw_bronze()
    icons["arrows"] = draw_arrows()
    icons["yarrow"] = draw_yarrow()
    icons["plant_fiber"] = draw_plant_fiber()

    # Tools & Weapons
    icons["stone_axe"] = draw_axe((146, 152, 158, 255), (206, 212, 218, 255), (124, 78, 42, 255))
    icons["bronze_axe"] = draw_axe((214, 154, 62, 255), (255, 220, 140, 255), (112, 68, 34, 255))
    icons["stone_pickaxe"] = draw_pickaxe((146, 152, 158, 255), (206, 212, 218, 255), (124, 78, 42, 255))
    icons["bronze_pickaxe"] = draw_pickaxe((214, 154, 62, 255), (255, 220, 140, 255), (112, 68, 34, 255))
    icons["spear"] = draw_spear((156, 162, 168, 255), (224, 230, 236, 255), (132, 82, 46, 255))
    icons["bronze_spear"] = draw_spear((218, 158, 64, 255), (255, 226, 148, 255), (186, 126, 44, 255))
    icons["light_bow"] = draw_bow()
    icons["stone_sickle"] = draw_stone_sickle()

    # 2 Off-Hand Shields
    icons["wood_shield"] = draw_shield((166, 114, 64, 255), (108, 68, 36, 255), (186, 138, 68, 255), True)
    icons["bronze_buckler"] = draw_shield((206, 148, 58, 255), (134, 88, 30, 255), (242, 198, 108, 255), False)

    # 15 Armor Pieces (Hide / Improved Leather / Bronze Plate)
    h_main, h_trim, h_hi = (176, 132, 86, 255), (122, 84, 48, 255), (224, 186, 140, 255)
    icons["hide_hood"] = draw_helm(h_main, h_trim, h_hi, is_hood=True)
    icons["hide_tunic"] = draw_chest(h_main, h_trim, h_hi)
    icons["hide_leggings"] = draw_legs(h_main, h_trim, h_hi)
    icons["hide_boots"] = draw_boots(h_main, h_trim, h_hi)
    icons["hide_bracers"] = draw_wrists(h_main, h_trim, h_hi)

    l_main, l_trim, l_hi = (118, 72, 42, 255), (188, 138, 66, 255), (224, 178, 106, 255)
    icons["leather_helm"] = draw_helm(l_main, l_trim, l_hi)
    icons["leather_jerkin"] = draw_chest(l_main, l_trim, l_hi)
    icons["leather_trousers"] = draw_legs(l_main, l_trim, l_hi)
    icons["leather_boots"] = draw_boots(l_main, l_trim, l_hi)
    icons["leather_bracers"] = draw_wrists(l_main, l_trim, l_hi)

    b_main, b_trim, b_hi = (206, 148, 58, 255), (124, 82, 28, 255), (255, 224, 144, 255)
    icons["bronze_helm"] = draw_helm(b_main, b_trim, b_hi, is_plate=True)
    icons["bronze_cuirass"] = draw_chest(b_main, b_trim, b_hi)
    icons["bronze_greaves"] = draw_legs(b_main, b_trim, b_hi)
    icons["bronze_boots"] = draw_boots(b_main, b_trim, b_hi)
    icons["bronze_vambraces"] = draw_wrists(b_main, b_trim, b_hi)

    # 7 Empty Slot Silhouettes
    for s_kind in ("head", "chest", "legs", "feet", "wrists", "weapon", "off_hand"):
        icons[f"slot_{s_kind}"] = draw_silhouette(s_kind)

    # 6 HUD & Structure Icons
    def _draw_wood_palisade() -> Image.Image:
        img, d = new_canvas()
        for i, sx in enumerate((50, 84, 118, 152, 186)):
            h_off = 12 if (i % 2 == 1) else 0
            stake = [(sx, 92 + h_off), (sx + 15, 56 + h_off), (sx + 30, 92 + h_off), (sx + 30, 212), (sx, 212)]
            poly(d, stake, (148, 98, 54, 255) if i % 2 == 0 else (126, 82, 44, 255), OUTLINE, 7)
            d.line([(sx + 10, 96 + h_off), (sx + 10, 204)], fill=(182, 128, 76, 255), width=4)
        for ry in (116, 174):
            d.rounded_rectangle([38, ry, 224, ry + 18], radius=6, fill=(176, 140, 84, 255), outline=OUTLINE, width=6)
        return img

    def _draw_reinforced_wall() -> Image.Image:
        img, d = new_canvas()
        d.rounded_rectangle([40, 56, 216, 214], radius=10, fill=(122, 128, 136, 255), outline=OUTLINE, width=9)
        for r, by in enumerate((66, 114, 162)):
            off = 22 if (r % 2 == 1) else 0
            for bx in range(44 - off, 212, 54):
                x0, x1 = max(46, bx), min(210, bx + 48)
                d.rounded_rectangle([x0, by, x1, by + 40], radius=5, fill=(146, 152, 160, 255) if (r + bx) % 2 == 0 else (108, 114, 122, 255), outline=(66, 70, 76, 255), width=4)
        # Bronze reinforcement straps
        for by in (100, 168):
            d.rounded_rectangle([36, by, 220, by + 16], radius=4, fill=(206, 148, 58, 255), outline=OUTLINE, width=6)
        for bx in (54, 194):
            d.rectangle([bx, 50, bx + 16, 218], fill=(198, 142, 54, 255), outline=OUTLINE, width=6)
        # Crenellation notches
        for mx in (64, 118, 172):
            d.rounded_rectangle([mx, 36, mx + 28, 62], radius=4, fill=(154, 160, 168, 255), outline=OUTLINE, width=7)
        return img

    def _draw_smelter() -> Image.Image:
        img, d = new_canvas()
        body = [(52, 212), (68, 108), (94, 48), (162, 48), (188, 108), (204, 212)]
        poly(d, body, (124, 126, 130, 255), OUTLINE, 9)
        poly(d, [(68, 108), (94, 48), (128, 48), (128, 212), (52, 212)], (152, 154, 158, 255), None, 0)
        d.line(body + [body[0]], fill=OUTLINE, width=9, joint="curve")
        # Chimney lip & bronze collar
        d.rounded_rectangle([84, 38, 172, 60], radius=6, fill=(96, 98, 104, 255), outline=OUTLINE, width=7)
        d.rounded_rectangle([62, 114, 194, 132], radius=5, fill=(204, 146, 56, 255), outline=OUTLINE, width=6)
        # Glowing firebox arch
        d.rounded_rectangle([94, 146, 162, 210], radius=28, fill=(24, 14, 10, 255), outline=OUTLINE, width=7)
        d.pieslice([100, 154, 156, 210], 180, 360, fill=(248, 126, 36, 255))
        d.ellipse([110, 174, 146, 206], fill=(255, 224, 96, 255))
        return img

    def _draw_sun() -> Image.Image:
        img, d = new_canvas()
        cx, cy = 128, 128
        for i in range(12):
            ang = i * math.tau / 12.0
            ca, sa = math.cos(ang), math.sin(ang)
            pa, pb = -sa * 14.0, ca * 14.0
            r_out = 112 if i % 2 == 0 else 94
            pts = [
                (cx + ca * 56 + pa, cy + sa * 56 + pb),
                (cx + ca * r_out, cy + sa * r_out),
                (cx + ca * 56 - pa, cy + sa * 56 - pb),
            ]
            poly(d, pts, (248, 186, 62, 255), OUTLINE, 5)
        d.ellipse([70, 70, 186, 186], fill=(252, 212, 86, 255), outline=OUTLINE, width=8)
        d.ellipse([86, 84, 162, 160], fill=(255, 240, 158, 255))
        return img

    def _draw_moon() -> Image.Image:
        img, d = new_canvas()
        d.ellipse([48, 42, 212, 214], fill=(186, 210, 248, 255), outline=OUTLINE, width=8)
        # Carve crescent shadow on upper right using alpha mask
        mask = Image.new("L", (S, S), 0)
        dm = ImageDraw.Draw(mask)
        dm.ellipse([48, 42, 212, 214], fill=255)
        dm.ellipse([96, 22, 246, 178], fill=0)
        out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        out.paste(img, (0, 0), mask)
        do = ImageDraw.Draw(out)
        # Crisp bright inner rim star accent
        star = [(186, 64), (194, 86), (216, 94), (194, 102), (186, 124), (178, 102), (156, 94), (178, 86)]
        poly(do, star, (238, 246, 255, 255), (36, 48, 72, 255), 4)
        return out

    def _draw_shield_stat() -> Image.Image:
        img, d = new_canvas()
        pts = [(128, 34), (206, 64), (196, 154), (128, 222), (60, 154), (50, 64)]
        poly(d, pts, (194, 144, 62, 255), OUTLINE, 9)
        inner = [(128, 52), (188, 76), (180, 146), (128, 200), (76, 146), (68, 76)]
        poly(d, inner, (124, 134, 146, 255), OUTLINE, 5)
        poly(d, [(128, 52), (128, 200), (76, 146), (68, 76)], (166, 176, 188, 255), None, 0)
        d.line([(128, 52), (128, 200)], fill=OUTLINE, width=4)
        d.line(inner + [inner[0]], fill=OUTLINE, width=5)
        return img

    icons["wood_palisade"] = _draw_wood_palisade()
    icons["reinforced_wall"] = _draw_reinforced_wall()
    icons["smelter"] = _draw_smelter()
    icons["icon_sun"] = _draw_sun()
    icons["icon_moon"] = _draw_moon()
    icons["icon_shield_stat"] = _draw_shield_stat()

    for name, img in icons.items():
        save_icon(img, name)

    # Visual contact sheet
    cols = 8
    cell = 88
    rows = math.ceil(len(icons) / cols)
    sheet = Image.new("RGBA", (cols * cell + 24, rows * cell + 24), (26, 29, 36, 255))
    sd = ImageDraw.Draw(sheet)
    for i, (name, img) in enumerate(icons.items()):
        r, c = divmod(i, cols)
        x = 12 + c * cell
        y = 12 + r * cell
        sd.rounded_rectangle([x + 4, y + 4, x + cell - 4, y + cell - 4], radius=8, fill=(40, 44, 54, 255), outline=(92, 84, 68, 255), width=2)
        thumb = img.resize((FINAL, FINAL), Image.Resampling.LANCZOS)
        sheet.alpha_composite(thumb, (x + (cell - FINAL) // 2, y + 6))
        sd.text((x + 6, y + cell - 18), name[:12], fill=(220, 224, 232, 255))
    SHEET_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHEET_PATH)
    print(f"Generated {len(icons)} icons in {OUT_DIR} and sheet at {SHEET_PATH}")


if __name__ == "__main__":
    main()
