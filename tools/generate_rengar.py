"""Blender 5.2 -b --factory-startup -P tools/generate_rengar.py
Coordinates in cm. Front is -Y, seat Z=0. All motions are in place.
"""

import sys
from math import atan2, cos, exp, pi, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector as V

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art/blender/previews/rengar"
OUT.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = 30
verts, faces, colors, mats, weights = [], [], [], [], []
bones = {}
groom_faces = {}
coat_uvs = {}


def joint(name, xyz, parent=None):
    bones[name] = (V(xyz), parent)
    return name


def rgb(h):
    return V(tuple((v / 255) ** 2.2 for v in bytes.fromhex(h)))


def mix(a, b, t):
    return a.lerp(b, max(0, min(1, t)))


def smooth(rows, steps):
    points = list(map(V, rows))
    for i in range(len(points) - 1):
        a, b, c, d = [
            points[max(0, min(j, len(points) - 1))] for j in (i - 1, i, i + 1, i + 2)
        ]
        for j in range(steps):
            t = j / steps
            yield b + 0.5 * t * (
                (c - a) + t * ((2 * a - 5 * b + 4 * c - d) + t * (3 * (b - c) + d - a))
            )
    yield points[-1]


def surface(rings, color, bone, mat=0, fur=None):
    start = len(verts)
    n = len(rings[0])

    def uv(i, j):
        repeats = {"body": 4, "neck": 4, "tail": 1, "face": 4, "leg": 1}
        u = j / n * repeats[fur]
        v = i / (len(rings) - 1)
        if fur == "body":
            u -= 0.38 * sin(2 * pi * v - 0.8) * cos(2 * pi * j / n)
        return u, v * {"body": 4.4, "neck": 1.9, "tail": 2.1, "face": 2.1, "leg": 2.5}[
            fur
        ]

    for i, ring in enumerate(rings):
        for j, p in enumerate(ring):
            verts.append(V(p) * 0.01)
            col = color(*p) if callable(color) else color
            colors.append((*col, 1))
            weights.append(bone(*p) if callable(bone) else {bone: 1})
            if i:
                a = start + i * n + j
                b = start + i * n + (j + 1) % n
                if fur:
                    groom_faces[len(faces)] = fur
                    coat_uvs[len(faces)] = [
                        uv(i - 1, j),
                        uv(i - 1, j + 1),
                        uv(i, j + 1),
                        uv(i, j),
                    ]
                faces.append((a - n, b - n, b, a))
                mats.append(4 if fur else mat)
    faces.extend(
        [
            tuple(range(start + n - 1, start - 1, -1)),
            tuple(range(len(verts) - n, len(verts))),
        ]
    )
    mats.extend([mat, mat])


def loft(rows, col, bone, axis="z", n=32, steps=4, mat=0, fur=None):
    # [axial station, lateral center, second center, radii]
    rings = []
    for z, x, y, w, h in smooth(rows, steps):
        ring = []
        for j in range(n):
            t = 2 * pi * j / n
            u, v = x + max(0.002, w) * cos(t), y + max(0.002, h) * sin(t)
            ring.append((u, v, z) if axis == "z" else (u, z, 2 * y - v))
        rings.append(ring)
    surface(rings, col, bone, mat, fur)


def oval(center, size, col, bone, tilt=0, mat=0, n=20, fur=None):
    rings = []
    for i in range(n // 2 + 1):
        a = pi * (i + 0.005) / (n // 2 + 0.01) - pi / 2
        ring = []
        for j in range(n):
            t = 2 * pi * j / n
            x, y, z = (
                size[0] * cos(a) * cos(t),
                size[1] * cos(a) * sin(t),
                size[2] * sin(a),
            )
            ring.append(
                (
                    center[0] + cos(tilt) * x - sin(tilt) * z,
                    center[1] + y,
                    center[2] + cos(tilt) * z + sin(tilt) * x,
                )
            )
        rings.append(ring)
    surface(rings, col, bone, mat, fur)


def sweep(rows, col, bone, depth=1, axis=(0, 1, 0), n=10, steps=3, mat=0, fur=None):
    pts = list(smooth(rows, steps))
    rings = []
    for i, row in enumerate(pts):
        t = V((pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])[:3]).normalized()
        u = t.cross(V(axis)).normalized()
        v = t.cross(u)
        rings.append(
            [
                V(row[:3])
                + max(0.003, row[3])
                * (u * cos(2 * pi * j / n) + v * depth * sin(2 * pi * j / n))
                for j in range(n)
            ]
        )
    surface(rings, col, bone, mat, fur)


body = joint("Breath", (-0.7, -9, 8.5))
hip = joint("Hips", (2, 10, 9))
neck = joint("Neck", (-2, -12, 12))
head = joint("Head", (-2, -12, 14))
paw = joint("Reach", (3, -9, 8))
wrist = joint("Wrist", (3, -19.55, 1.85), paw)
other = joint("Tuck", (-5.6, -9, 8))
rear = {i: joint("KneeFold" + str(i), (1 + i * 6, 3, 1.9)) for i in (-1, 1)}
feet = {i: joint("Hock" + str(i), (1 + 6 * i, 8, 2.1)) for i in (-1, 1)}
tail = joint("TailTip", (11, 6, 2))
root = joint("Tail", (3, 17, 6))
tag = joint("Tag", (-2, -19, 10), neck)


def ease(t):
    t = max(0, min(1, t))
    return t * t * (3 - 2 * t)


def spine(x, y, z):
    w = ease((y + 7) / 16)
    return {body: 1 - w, hip: w}


ginger, honey, cream, snow, rust, pink, dark = map(
    rgb, ["dbac7b", "efcfa1", "f7e2c5", "fff8eb", "b77947", "d4817a", "462820"]
)


def coat(x, y, z):
    base = mix(ginger, honey, 0.45 - 0.03 * z)
    stripe = cos(y * 1.59 + 0.39 * z + sin(x * 0.43 + z * 0.43) + 0.43 * sin(y * 0.85))
    base = mix(base, rust, 0.48 * max(0, stripe) ** 2)
    # Let the pale throat taper into the brisket across both neck and torso.
    bib = ease((-y - 8.4 - 0.56 * abs(x + 1.6) + 0.12 * (z - 9)) / 4.0)
    belly = ease((5.6 - z) / 3.5)
    return mix(base, snow, 1 - (1 - belly) * (1 - bib))


loft(
    [
        (-17, -1, 8, 0.1, 0.1),
        (-15, -1, 8, 4.85, 6.9),
        (-10, -0.7, 8.35, 7.5, 8.35),
        (-6, -0.35, 8.95, 8.45, 8.75),
        (-2, 0.15, 8.85, 8.25, 8.45),
        (1, 0.5, 8.85, 8.15, 8.55),
        (6, 1.25, 9.2, 9.85, 9.1),
        (12, 2, 9, 10.4, 9.1),
        (17, 2, 8.3, 8.6, 7.9),
        (21, 2, 8, 5, 5),
        (22, 2, 8, 0.1, 0.1),
    ],
    coat,
    spine,
    "y",
    64,
    10,
    fur="body",
)
loft(
    [
        (3, -1, -10, 3.6, 4.6),
        (6, -1.25, -10.9, 5.15, 5.9),
        (9, -1.65, -11.55, 6.05, 6.12),
        (13, -2, -12, 6.6, 6.5),
        (18, -2, -13, 5.4, 5.4),
    ],
    coat,
    neck,
    n=48,
    fur="neck",
)
# Folded haunches, elbows and white mittens
for s in [-1, 1]:
    # A low forward knee folds into the shin. Bury the wider hip in the flank.
    def thigh(x, y, z, foot=rear[s]):
        bend = 0.31 * ease((10 - y) / 7) * ease((11 - z) / 6)
        return {hip: 1 - bend, foot: bend}

    loft(
        [
            (0.7, 1 + s * 6.8, 5.3, 0.08, 0.12),
            (1.6, 1 + s * 7.1, 5.1, 1.82, 2.02),
            (3.5, 1 + s * 7.45, 5.3, 2.83, 3.42),
            (6, 1.4 + s * 7.47, 5.95, 3.33, 4.65),
            (9, 1.8 + s * 7.22, 6.92, 3.59, 5.44),
            (12, 2 + s * 6.52, 7.74, 3.76, 5.88),
            (15, 2 + s * 5.2, 8.18, 3.92, 5.72),
            (18, 2 + s * 3.7, 8.4, 3.16, 4.22),
            (20, 2 + s * 2.5, 8.5, 0.1, 0.1),
        ],
        coat,
        thigh,
        "y",
        48,
        5,
        fur="body",
    )

    # The calf runs back from the stifle to the heel. Bind by cross section
    # so the inner and outer edges of the bend move together.
    x = 1 + s * 6
    start = len(verts)
    sweep(
        [
            (x - s * 0.93, 5.18, 7.9, 0.55),
            (x - s * 0.27, 5.45, 6.45, 2.42),
            (x + s * 0.35, 6.19, 5.04, 3.15),
            (x + s * 0.5, 7.2, 3.77, 2.49),
            (x + s * 0.18, 8.04, 2.58, 1.95),
            (x, 8.08, 2.06, 1.75),
            (x, 8, 1.7, 0.58),
        ],
        lambda x, y, z: mix(cream, coat(x, y, z), ease((z - 2) / 4)),
        hip,
        axis=(1, 0, 0),
        n=32,
        steps=6,
        fur="leg",
    )
    for idx in range(start, len(verts)):
        f = ease(((idx - start) // 32 - 2) / 27)
        weights[idx] = {hip: 1 - f, feet[s]: f}

    # Flatten the metatarsus into a white sock with a slightly wider toe box.
    loft(
        [
            (-1.85, x, 1.6, 0.1, 0.1),
            (-1.23, x, 1.59, 1.63, 1.19),
            (0.28, x, 1.67, 1.94, 1.56),
            (2.3, x, 1.74, 1.63, 1.44),
            (5.7, x, 1.96, 1.57, 1.53),
            (7.83, x, 2.05, 1.8, 1.74),
            (9.12, x, 2.1, 1.33, 1.33),
            (9.68, x, 2.1, 0.04, 0.04),
        ],
        lambda x, y, z: mix(snow, cream, ease((y - 1) / 5)),
        feet[s],
        "y",
        32,
        5,
        fur="leg",
    )
    for toe in (-1, 0, 1):
        oval(
            (x + toe * 1.04, -1.08 + 0.26 * abs(toe), 1.41),
            (0.81, 1.42, 1.19),
            snow,
            feet[s],
            fur="leg",
        )
    bone = paw if s > 0 else other
    x = 3 if s > 0 else -5.6
    y = -20 if s > 0 else -16.8
    sweep(
        [
            (x, -6, 9, 1),
            (x, -8, 6, 3.2),
            (x, -9, 3.4, 3.2),
            (x, -12, 2.5, 2.5),
            (x, y + 1, 2, 1.85),
        ],
        lambda x, y, z: mix(honey, cream, 0.45 + 0.3 * cos(y * 2)),
        bone,
        axis=(1, 0, 0),
        n=28,
        fur="leg",
    )
    if s > 0:
        # Soft transition into the paw with the white toes fully on the wrist.
        oval((x, y + 1.37, 2.04), (2.06, 2.05, 1.94), cream, bone, fur="leg")
        bone = wrist
    oval((x, y, 1.85), (2.3, 3.45, 1.8), snow, bone, fur="leg")
    for i in range(-1, 2):
        oval(
            (x + i * 1.13, y - 2.3 + 0.32 * abs(i), 1.35),
            (0.91, 1.56, 1.26),
            snow,
            bone,
            fur="leg",
        )


def rings(x, y, z):
    return mix(ginger, rust, 0.68 * (0.5 + 0.5 * cos(y * 1.55 - x * 0.58)) ** 2)


sweep(
    [
        (1, 17, 8, 0.6),
        (4, 20, 6, 2.4),
        (10, 18, 3, 2.35),
        (13, 13, 2.2, 2.18),
        (13.7, 6, 2.1, 2),
        (13, 0, 2, 1.97),
        (11, -5, 2, 1.86),
        (8, -7, 2.2, 1.74),
        (6.5, -7.4, 2.25, 1.08),
        (6, -7.4, 2.3, 0.06),
    ],
    rings,
    lambda x, y, z: {
        tail: max(0, min(1, (6 - y) / 8)),
        root: max(0, min(1, (y + 2) / 8)),
    },
    axis=(0, 0, 1),
    n=32,
    steps=16,
    fur="tail",
)


# Sculpt the face around the narrow white blaze and paired forehead stripes.
def face(x, y, z):
    a = abs(x + 2)
    c = mix(ginger, honey, 0.55)
    if y < -14:
        stripe = exp(-(((a - 0.72 - 0.18 * (z - 21) - 0.12 * sin(z * 2)) / 0.34) ** 2)) + exp(
            -(((a - 2 - 0.33 * (z - 21)) / 0.41) ** 2)
        )
        c = mix(c, rust, 0.92 * stripe * exp(-(((z - 22) / 2.6) ** 2)))
        c = mix(
            c,
            rust,
            0.53 * max(0, cos(3 * z - a * 0.95)) ** 4 * min(1, max(0, (a - 3) * 0.6)),
        )
        c = mix(
            c,
            snow,
            max(
                (16.55 - z) * 0.57 + 0.65 * exp(-((a / 2.3) ** 4)),
                (0.95 - a - 0.15 * (z - 17) + 0.12 * sin(z * 3))
                * 2.6
                * min(1, max(0, 21.5 - z)),
            ),
        )
        socket = ((a - 2.74) / 1.75) ** 2 + ((z - 19.3 - 0.13 * (a - 2.74)) / 1.41) ** 2
        c = mix(c, rgb("865742"), 0.95 * exp(-socket * 0.77))
        c = mix(
            c,
            rgb("925738"),
            0.68
            * exp(
                -(((a - 1.48 - 0.21 * (19 - z)) / 0.32) ** 2)
                - ((z - 18.58) / 1.15) ** 2
            ),
        )
    return c


# The chin, whisker pads and bridge share the cheek surface. Sample the
# same contour for the whisker roots so they stay on the skin in profile.
def muzzle(a, z):
    pads = 0.34 * ((a - 1.06) ** 2 + 0.95 * (z - 15.92) ** 2)
    chin = 0.26 * a * a + 0.62 * (z - 14.45) ** 2 + 0.66
    return -22.16 + min(pads, chin) - 0.17 * exp(-4 * abs(pads - chin))


skull_start = len(verts)
loft(
    [
        (13.05, -2, -17.2, 0.1, 0.1),
        (13.5, -2, -17, 2.25, 3.8),
        (14.5, -2, -16, 3.9, 4.8),
        (15.8, -2, -15.1, 5.23, 5.51),
        (17.7, -2, -14.55, 6.53, 6.13),
        (19.35, -2, -14.35, 6.64, 6.27),
        (21.1, -2, -14.27, 6.31, 6.12),
        (22.8, -2, -14.1, 5.53, 5.12),
        (24.1, -2, -14, 3.5, 3.62),
        (24.56, -2, -14, 0.03, 0.03),
    ],
    face,
    head,
    n=184,
    steps=10,
    fur="face",
)
for v in verts[skull_start:]:
    x, y, z = v * 100
    if y < -17:
        a = abs(x + 2)
        bridge = 1.65 * exp(-((a / 1.14) ** 2) - ((z - 16.85) / 2.22) ** 2)
        socket = exp(-((a - 2.69) / 1.65) ** 2 - ((z - 19.32) / 1.14) ** 2)
        skin = y - bridge + 0.52 * socket
        pad = muzzle(a, z)
        # Smooth minimum at the transition from the whisker pads to the cheek.
        blend = max(0, 1 - abs(pad - skin) / 1.12)
        front = min(skin, pad) - 0.28 * blend * blend
        v.y = (y + (front - y) * ease((-17 - y) / 2) * ease((z - 13.05) / 0.85)) * 0.01

for s in [-1, 1]:
    # Tall ears with a recessed pink bowl and a pale folded rim.
    ear = joint("Ear" + str(s), (-2 + 4.4 * s, -14, 21.8), head)

    rows = [
        (20, -2 + s * 4, -13, 2.7, 2.1),
        (22, -2 + s * 4.4, -13.7, 3, 2.2),
        (24, -2 + s * 5.05, -13.9, 2.37, 1.8),
        (26.7, -2 + s * 6.04, -14.2, 1.47, 1.13),
        (28.7, -2 + s * 6.7, -14.55, 0.52, 0.5),
        (29, -2 + s * 6.77, -14.6, 0.03, 0.04),
    ]
    loops = []
    for z, x, y, w, h in smooth(rows, 8):
        ring = []
        for j in range(52):
            a = 2 * pi * j / 52
            ring.append(
                (x + w * cos(a), y + h * (sin(a) + 0.83 * max(0, -sin(a)) ** 5), z)
            )
        loops.append(ring)
    start = len(verts)
    surface(loops, honey, ear, fur="face")
    for i in range(start, len(verts)):
        angle = (i - start) % 52 * 2 * pi / 52
        amount = (
            min(1, max(0, (-sin(angle) - 0.67) * 4.2))
            * min(1, max(0, (verts[i].z * 100 - 22.1) * 1.4))
            * min(1, max(0, (28.6 - verts[i].z * 100) * 1.2))
        )
        colors[i] = (*mix(honey, rgb("bb776c"), amount), 1)
    # Form the lids along the same arc as the cornea and bind them to the blink.
    lids = [[], []]
    x = -2 + 2.76 * s
    eye = joint("Blink" + str(s), (x, -20, 19.32), head)
    for i in range(73):
        u = i / 36 - 1
        arc = max(0, 1 - u * u) ** 0.66
        for j in range(41):
            k = j / 20 - 1
            v = k * arc * (0.98 - 0.14 * u if k > 0 else 1.10)
            depth = -19.91 + 0.61 * u + 0.20 * u * u - 0.55 * (1 - u * u - (v / 1.44) ** 2)
            verts.append(V((x + s * 1.33 * u, depth, 19.32 + v + 0.14 * u)) * 0.01)
            if j in (0, 40) and i % 3 == 0:
                radius = (0.075 if j else 0.047) * arc + 0.025
                lids[j // 40].append((x + s * 1.33 * u, depth + 0.025, 19.32 + v + 0.14 * u, radius))
            dx = u + 0.032
            r = (dx * dx + (v / 1.5) ** 2) ** 0.5
            angle = atan2(v, dx * 1.5)
            iris = mix(rgb("64744c"), rgb("becf97"), 0.54 - 0.39 * v)
            iris *= 0.94 + 0.08 * sin(69 * angle + 3 * r) + 0.05 * sin(143 * angle)
            iris = mix(iris, rgb("b49452"), 0.49 * exp(-((r - 0.48) / 0.13) ** 2))
            pupil = (dx / 0.39) ** 2 + ((v - 0.015) / 0.76) ** 2
            c = mix(rgb("101419"), iris, ease((pupil - 0.89) * 4))
            c = mix(c, rgb("283026"), ease((r - 0.77) * 4.5))
            c = mix(c, rgb("422c23"), ease((abs(k) - 0.83) * 7))
            c = mix(c, snow, ease((0.032 - (1.33 * u * s + 0.36) ** 2 - (v - 0.48) ** 2) * 53))
            colors.append((*c, 1))
            weights.append({eye: 1})
            if i and j:
                n = len(verts) - 1
                quad = (n - 42, n - 1, n, n - 41)
                faces.append(quad if s < 0 else quad[::-1])
                mats.append(1)
    for lid in lids:
        sweep(lid, rgb("473127"), eye, depth=1.25, steps=2)
    sweep(
        [
            (-2, -22.23, 15.94, 0.036),
            (-2 + 0.46 * s, -22.06, 15.4, 0.043),
            (-2 + 1.5 * s, -21.96, 15.25, 0.01),
        ],
        dark,
        head,
    )
    for j in range(5):
        u = j - 2
        sweep(
            [
                (-2 + 1.83 * s, muzzle(1.83, 15.9 + 0.16 * u) + 0.14, 15.9 + 0.16 * u, 0.034),
                (-2 + 3.65 * s, -22.1, 16 + 0.49 * u, 0.026),
                (-2 + (8 + 0.5 * cos(j)) * s, -21.8 + 0.2 * u, 15.95 + 0.83 * u, 0.013),
                (-2 + 10 * s, -21, 15.1 + 1.1 * u, 0.003),
            ],
            snow,
            head,
            n=5,
        )
        oval(
            (
                -2 + s * (1.4 + 0.38 * (j % 2)),
                muzzle(1.4 + 0.38 * (j % 2), 15.98 + 0.205 * u),
                15.98 + 0.205 * u,
            ),
            (0.053, 0.05, 0.05),
            rust,
            head,
        )
loft(
    [
        (15.95, -2, -22.12, 0.08, 0.11),
        (16.39, -2, -22.13, 0.48, 0.32),
        (16.79, -2, -22, 0.98, 0.46),
        (17.03, -2, -21.96, 0.72, 0.29),
        (17.09, -2, -21.91, 0.1, 0.08),
    ],
    lambda x, y, z: mix(
        pink, rgb("6e3f36"),
        exp(-((abs(x + 2) - 0.61) / 0.18) ** 2 - ((z - 16.65) / 0.12) ** 2),
    ),
    head,
    n=64,
    steps=8,
)
sweep(
    [(-2, -22.19, 16.25, 0.056), (-2, -22.13, 15.79, 0.04), (-2, -22.07, 15.44, 0.028)],
    dark,
    head,
)

for v in verts[skull_start:]:
    v.z -= 0.0045 * ease((0.19 - v.z) / 0.022)

# Blue bow, small embroidered crosses, and name alone on the red pet tag.
blue = rgb("327dad")
strap = []
for i in range(73):
    a = 2 * pi * i / 72
    strap.append(
        [
            (
                -1.78 + (7.18 + 0.18 * cos(b)) * sin(a),
                -11.93 - (7.05 + 0.18 * cos(b)) * cos(a),
                12.18 + 0.54 * sin(b),
            )
            for b in [j * pi / 6 for j in range(12)]
        ]
    )
surface(strap, blue, neck)

for s in [-1, 1]:
    oval((-2 + s * 2.12, -18.98, 11.8), (2.03, 0.87, 1.48), blue, neck, 0.14 * s, n=32)
    for j in range(3):
        x = -2 + s * (1.32 + j * 0.76)
        z = 11.7 + 0.63 * (-1) ** j
        for dx, dz in [(0.22, 0.037), (0.037, 0.22)]:
            oval((x, -19.741 + 0.022 * j, z), (dx, 0.05, dz), cream, neck, n=10)
oval((-2, -19.66, 11.8), (1.03, 0.83, 1.07), rgb("235385"), neck)
oval((-2, -19.2, 10.27), (0.22, 0.18, 1.33), rgb("d9b47c"), neck, mat=2)
oval((-2, -19.39, 8.72), (2.16, 0.24, 1.56), rgb("a72c31"), tag, mat=1, n=40)
bpy.ops.object.text_add(location=(-0.02, -0.19655, 0.0872), rotation=(pi / 2, 0, 0))
label = bpy.context.object
label.data.body = "Rengar"
label.data.align_x = label.data.align_y = "CENTER"
label.data.size = 0.0095
label.data.extrude = 0.00016
bpy.ops.object.convert(target="MESH")
off = len(verts)
for v in label.data.vertices:
    verts.append(label.matrix_world @ v.co)
    colors.append((*snow, 1))
    weights.append({tag: 1})
for p in label.data.polygons:
    faces.append(tuple(off + i for i in p.vertices))
    mats.append(0)
bpy.data.objects.remove(label, do_unlink=True)


# Sample contact against the seat using skin vertices, excluding fine hair tips.
support = {}
for name in (body, hip, head, paw, other, wrist, *feet.values()):
    support[name] = np.array(
        [
            tuple(pt * 100 - bones[name][0])
            for pt, w in zip(verts, weights)
            if w.get(name, 0) > 0.96 and (name != head or abs(pt.x + 0.02) < 0.069)
        ]
    )


def groom():
    """Grow tapered locks from the skin triangles, sharing the underlying bone weights."""
    from random import Random

    rng = Random(227)
    for index, region in groom_faces.items():
        quad = faces[index]
        if len(quad) != 4:
            continue
        for a, b, c in ((quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])):
            base = verts[a]
            ab, ac = verts[b] - base, verts[c] - base
            normal = ab.cross(ac)
            area = normal.length * 0.5
            if area < 1e-10:
                continue
            normal.normalize()
            # Comb toward the rump and down the flanks. Shorter hairs fan
            # out from the forehead. Follow the spiral on the tail.
            x, y, _ = (base + verts[b] + verts[c]) / 3
            length = 0.0062
            if region == "face":
                direction = V(((x + 0.02) * 7, 0.7, 0.8 if y < -0.185 else -0.8))
                length = 0.0023 if y < -0.185 else 0.0037
            elif region == "tail":
                direction = V((-0.45, -1.0, 0.07))
                length = 0.004
            elif region == "leg":
                direction = V((0, 0.24, -1))
                length = 0.0035
            elif region == "neck":
                direction = V((x * 2.8, 0.4, -1))
                length = 0.0038
            else:
                direction = V((x * 3, 1, -0.78 + 0.19 * sin(53 * y + 18 * x)))
            flow = direction - normal * normal.dot(direction)
            if flow.length < 0.001:
                continue
            flow.normalize()
            transverse = flow.cross(normal)
            density = 91000 if region == "face" else 54000
            for _ in range(int(area * density + rng.random())):
                u, v = rng.random(), rng.random()
                if u + v > 1:
                    u, v = 1 - u, 1 - v
                center = base + ab * u + ac * v
                strand = flow + transverse * rng.uniform(-0.33, 0.33)
                width = rng.uniform(0.00021, 0.00049) * (
                    0.75 if region == "face" else 1
                )
                side = transverse * width
                root = center - normal * 0.00008
                tip = center + (
                    strand + normal * rng.uniform(0.09, 0.23)
                ) * length * rng.uniform(0.55, 1.28)
                shade = rng.uniform(0.72, 1.21)
                col = (
                    V(colors[a][:3]) * (1 - u - v)
                    + V(colors[b][:3]) * u
                    + V(colors[c][:3]) * v
                )
                w = {}
                for corner, fraction in [(a, 1 - u - v), (b, u), (c, v)]:
                    for key, value in weights[corner].items():
                        w[key] = w.get(key, 0.0) + value * fraction
                i = len(verts)
                verts.extend((root - side, root + side, tip))
                colors.extend(
                    [(*(col * shade * 0.83), 1)] * 2 + [(*(col * shade * 1.23), 1)]
                )
                weights.extend([w] * 3)
                faces.append((i, i + 1, i + 2))
                mats.append(0)


groom()


def fur_texture():
    # Periodic, combed fibres at two scales. Packed with the mesh for GLB.
    import numpy as np

    rng = np.random.default_rng(141)
    size = 512
    y, x = np.indices((size, size))

    def streaks(width, length):
        noise = rng.standard_normal((size, size))
        freq = np.fft.fftfreq(size) * 2 * np.pi
        kernel = np.exp(
            -0.5 * ((freq[None, :] * width) ** 2 + (freq[:, None] * length) ** 2)
        )
        field = np.fft.ifft2(np.fft.fft2(noise) * kernel).real
        return field / field.std()

    warp = streaks(19, 29) * 2.9 + 2.6 * np.sin((x + 2 * y) * 2 * np.pi / size)
    comb = streaks(0.56, 5.3) * 0.128 + streaks(2.3, 13) * 0.052
    u = x + warp
    field = comb[y, np.floor(u).astype(int) % size] * (1 - u % 1) + comb[
        y, np.ceil(u).astype(int) % size
    ] * (u % 1)
    pixels = np.ones((size, size, 4), dtype=np.float32)
    pixels[:, :, :3] = np.clip(0.863 + 0.48 * field, 0.31, 1.0)[:, :, None]
    image = bpy.data.images.new("Rengar_Tabby", size, size, alpha=False)
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    return image


mesh = bpy.data.meshes.new("Rengar")
mesh.from_pydata(verts, [], faces)
mesh.update()
cat = bpy.data.objects.new("Rengar", mesh)
sc.collection.objects.link(cat)
attr = mesh.color_attributes.new(name="Coat", type="FLOAT_COLOR", domain="POINT")
for item, c in zip(attr.data, colors):
    item.color = c
uv_layer = mesh.uv_layers.new(name="Groom")
for idx, uvs in coat_uvs.items():
    for loop, uv in zip(mesh.polygons[idx].loop_indices, uvs):
        uv_layer.data[loop].uv = uv
for idx in {v for face_id in coat_uvs for v in faces[face_id]}:
    attr.data[idx].color = (*(V(colors[idx][:3]) * 1.34), 1)
for name, rough, metal in [
    ("Velvet", 0.88, 0),
    ("Gloss", 0.25, 0),
    ("Silver", 0.27, 0.83),
    ("Catchlight", 0.25, 0),
    ("Short tabby", 0.93, 0),
]:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    col = nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Coat"
    col.location = (-420, 200)
    mat.node_tree.links.new(col.outputs[0], shader.inputs["Base Color"])
    if name == "Short tabby":
        texture = nodes.new("ShaderNodeTexImage")
        texture.image = fur_texture()
        texture.location = (-720, -150)
        multiply = nodes.new("ShaderNodeMixRGB")
        multiply.blend_type = "MULTIPLY"
        multiply.inputs[0].default_value = 1.0
        multiply.location = (-235, 40)
        mat.node_tree.links.new(texture.outputs[0], multiply.inputs[1])
        mat.node_tree.links.new(col.outputs[0], multiply.inputs[2])
        mat.node_tree.links.new(multiply.outputs[0], shader.inputs["Base Color"])
    if name == "Catchlight":
        shader.inputs["Emission Strength"].default_value = 0.5
        shader.inputs["Emission Color"].default_value = (1, 0.98, 0.9, 1)
    mesh.materials.append(mat)
for poly, idx in zip(mesh.polygons, mats):
    poly.material_index = idx
    poly.use_smooth = True

arm = bpy.data.armatures.new("Rengar rig")
rig = bpy.data.objects.new("Rengar_Rig", arm)
sc.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, (pos, parent) in bones.items():
    b = arm.edit_bones.new(name)
    b.head = pos * 0.01
    b.tail = b.head + V((0, 0.035, 0))
    if parent:
        b.parent = arm.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
arm.display_type = "STICK"
for name in bones:
    cat.vertex_groups.new(name=name)
for i, d in enumerate(weights):
    for key, w in d.items():
        if w > 0:
            cat.vertex_groups[key].add([i], w, "REPLACE")
cat.parent = rig
cat.modifiers.new("Rig", "ARMATURE").object = rig


def studio():
    sc.world = bpy.data.worlds.new("Skylight")
    sc.world.color = (0.38, 0.41, 0.48)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.001))
    floor = bpy.context.object
    floor.name = "Studio"
    slate = bpy.data.materials.new("Slate")
    slate.use_nodes = True
    slate.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (
        0.087,
        0.157,
        0.186,
        1,
    )
    floor.data.materials.append(slate)
    for pos, power, size, color in [
        ((-0.56, -0.78, 1.1), 19, 0.65, (1, 0.87, 0.7)),
        ((0.7, -0.5, 0.55), 8, 0.52, (0.81, 0.91, 1)),
        ((0, 0.55, 0.9), 26, 0.48, (1, 0.84, 0.65)),
    ]:
        bpy.ops.object.light_add(type="AREA", location=pos)
        light = bpy.context.object
        light.data.energy = power
        light.data.size = size
        light.data.color = color
        light.rotation_euler = (
            (V((0, 0, 0.22)) - light.location).to_track_quat("-Z", "Y").to_euler()
        )
    bpy.ops.object.camera_add()
    sc.camera = bpy.context.object
    sc.camera.data.type = "ORTHO"
    sc.camera.data.clip_start = 0.01
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 8
    sc.cycles.use_denoising = True
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for dev in prefs.devices:
        dev.use = dev.type == "OPTIX"
    if any(d.use for d in prefs.devices):
        sc.cycles.device = "GPU"
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.render.resolution_x = sc.render.resolution_y = 620


def view(pos, focus, width):
    cam = sc.camera
    cam.location = pos
    cam.rotation_euler = (V(focus) - V(pos)).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = width


sc.render.use_stamp_filename = False
sc.render.use_stamp_hostname = False


def still(name, pos, focus, width):
    view(pos, focus, width)
    sc.render.filepath = str(OUT / (name + ".png"))
    bpy.ops.render.render(write_still=True)


studio()


def pose(clip, t):
    a = 2 * pi * t
    swat = clip == "Play"
    attention = sin(pi * t) ** 2 if swat else 0
    lift = exp(-(((t - 0.44) / 0.105) ** 2)) if swat else 0
    blink = (
        exp(-(((t - 0.82) / 0.049) ** 2)) if swat else exp(-(((t - 0.59) / 0.06) ** 4))
    )
    curl = clip in ("Curl", "Sleep")
    progress = t if clip == "Curl" else float(clip == "Sleep")
    shift = ease((progress - 0.03) / 0.56)
    tuck = ease((progress - 0.16) / 0.61)
    lower = ease((progress - 0.37) / 0.56)
    if curl:
        blink = ease((progress - 0.42) / 0.28)
    for b in rig.pose.bones:
        b.location = (0, 0, 0)
        b.scale = (1, 1, 1)
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
    pb = rig.pose.bones
    breath = 0.011 * sin(a)
    pb[body].scale.z = 1 + breath
    pb[head].rotation_euler = (
        0.04 + 0.05 * blink - 0.38 * attention + 0.016 * sin(a),
        0.09 * sin(a) * attention,
        0.06 + 0.33 * attention * sin(a),
    )
    pb[paw].rotation_euler.x = -0.98 * lift
    if clip == "Fold":
        # Raise the forearm for clearance, flex the wrist, then settle on the toes.
        f = ease((t - 0.05) / 0.24) * ease((0.97 - t) / 0.23)
        pb[paw].rotation_euler.x = -0.216 * f - 0.14 * sin(pi * f)
        pb[paw].rotation_euler.z = 0.10 * f
        pb[wrist].rotation_euler = (2.65 * f, 0.10 * f, 0.26 * f)
        # Slide the white paw below the cream cuff. Use the actual toe surface
        # to keep it clear through flexion and in contact while tucked.
        forearm = pb[paw].rotation_euler.to_matrix()
        sole = forearm @ pb[wrist].rotation_euler.to_matrix()
        offset = V((0, 1.65 * f, 0))
        height = (
            bones[paw][0].z + (forearm @ (bones[wrist][0] - bones[paw][0] + offset)).z
        )
        lowest = height + float((support[wrist] @ np.array(sole[2])).min())
        offset.z = (0.05 + 0.46 * sin(pi * f) - lowest) * ease(6 * f) / forearm[2][2]
        pb[wrist].location = offset * 0.01
    pb[tail].rotation_euler.z = 0.12 * sin(a) + attention * 0.21 * sin(3 * a)
    pb[tag].rotation_euler.y = 0.05 * sin(a)
    if curl:

        def settle(name, dest, angles, f, arc=0):
            b = pb[name]
            pivot = bones[name][0]
            b.rotation_euler = V(angles) * f
            center = pivot.lerp(V(dest), f)
            center.z += arc * sin(pi * f)
            if name in support:
                row = np.array(b.rotation_euler.to_matrix()[2]) * np.array(b.scale)
                center.z = max(center.z, -float((support[name] @ row).min()))
            b.location = (center - pivot) * 0.01

        settle(hip, (-3, 8, 9), (0, -1.09, -0.51), shift)
        settle(body, (-5, -7, 8), (0, -1.17, 0.57), shift)
        settle(neck, (-2, -11, 8.1), (0, -0.64, 0.75), 0.5 * (shift + lower))
        settle(other, (0.3, -6, 3), (0.08, -0.43, 1.18), shift, 0.84)
        settle(paw, (1, -4, 8.7), (0.045, -0.64, 1.46), tuck, 2.2)
        for side in (-1, 1):
            settle(
                rear[side],
                (8.4 + side * 0.86, 3.4, 4.1 + side * 2.1),
                (0, -0.14, 0.07),
                tuck,
                1.2,
            )
            upper = side > 0
            settle(
                feet[side],
                (12.7, 9.8, 5.36) if upper else (11.6, 7.48, 2.05),
                (0.32, -0.46, 0.32) if upper else (0, -0.27, -0.03),
                ease((progress - (0.125 if upper else 0.075)) / 0.59),
                1.3 if upper else 0.4,
            )
        settle(root, (5.35, 12.7, 6), (0, 0, 0.33), tuck)
        # Let the tail unfurl outside the two heels as they extend.
        pb[tail].location = V((0.068, -0.025, 0)) * ease((progress - 0.06) / 0.56)
        pb[tail].rotation_euler.z = -0.058 * tuck + 0.12 * sin(a) * (1 - tuck)
        turn = 0.37 * shift + 0.63 * lower
        settle(head, (1.4, -15.5, 2.7), (0.24, -0.88, 1.12), turn, 1.1)
        pb[head].rotation_euler.x += (0.04 + 0.016 * sin(a)) * (1 - turn)
        pb[head].rotation_euler.z += 0.06 * (1 - turn)
        pb[tag].rotation_euler.y = 0.48 * tuck
    for s in (-1, 1):
        pb["Blink" + str(s)].scale.z = (0.87 + 0.13 * attention) * (1 - 0.994 * blink)
        pb["Ear" + str(s)].rotation_euler.y = (
            s * 0.21 * exp(-(((t - 0.22 * s - 0.48) / 0.034) ** 2))
        )


clips = {"Rest": 144, "Play": 96, "Curl": 144, "Sleep": 144, "Fold": 144}
ad = rig.animation_data_create()
actions = {}
for clip, frames in clips.items():
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    actions[clip] = action
    ad.action = action
    for frame in range(frames + 1):
        pose(clip, frame / frames)
        for pb in rig.pose.bones:
            for path in ["location", "rotation_euler", "scale"]:
                pb.keyframe_insert(data_path=path, frame=frame + 1, group=pb.name)
    ad.action = None
ad.action = actions["Curl"]
sc.frame_start = 1
sc.frame_end = 144
sc.frame_set(1)
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
cat.select_set(True)

bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(
    filepath=str(ROOT / "game/assets/models/rengar.glb"),
    export_format="GLB",
    use_selection=True,
    export_animation_mode="ACTIONS",
    export_force_sampling=True,
    export_vertex_color="NAME",
    export_vertex_color_name="Coat",
    export_anim_slide_to_zero=True,
)

sc.frame_end = 144
view((0.5, -1, 0.53), (0, -0.02, 0.138), 0.58)


still("profile", (0.96, -0.62, 0.56), (0, -0.02, 0.136), 0.57)
# The chair has its own mesh and pivot. Its seat surface is local Z=0.
bpy.ops.object.select_all(action="DESELECT")
parts = []


def block(name, pos, size, color, radius=0.012, tilt=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    o = bpy.context.object
    o.name = name
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.rotation_euler.x = tilt
    mat = bpy.data.materials.get(color) or bpy.data.materials.new(color)
    mat.diffuse_color = (*rgb(color), 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = 0.78
    o.data.materials.append(mat)
    bevel = o.modifiers.new("Rounded seams", "BEVEL")
    bevel.width = radius
    bevel.segments = 4
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    parts.append(o)


wood = "63412d"
navy = "192639"
cloth = "2f5488"
brass = "d39a52"
block("Seat", (0, 0, -0.065), (0.59, 0.56, 0.048), wood)
block("Padded seat", (0, 0, -0.031), (0.585, 0.55, 0.062), cloth, 0.03)
block("Piping", (0, 0, -0.036), (0.588, 0.553, 0.008), brass, 0.004)
block("Rest", (0, 0.292, 0.216), (0.564, 0.075, 0.54), navy, 0.035, -0.13)
block("Cobalt", (0, 0.254, 0.24), (0.445, 0.05, 0.41), cloth, 0.024, -0.13)
for sign in (-1, 1):
    x = sign * 0.26
    for y in (-0.215, 0.217):
        block("Leg", (x, y, -0.31), (0.05, 0.055, 0.482), wood, 0.008)
        block("Ferrule", (x, y, -0.476), (0.054, 0.059, 0.028), brass, 0.005)
    block("Rail", (x, 0, -0.36), (0.03, 0.45, 0.034), wood, 0.004)
    block("Stile", (x, 0.29, 0.225), (0.049, 0.085, 0.57), wood, 0.009, -0.13)
    block("Crown", (x, 0.326, 0.496), (0.053, 0.09, 0.023), brass, 0.005, -0.13)
    for z in [0.158, 0.193, 0.306, 0.341]:
        block(
            "Embroidery",
            (sign * 0.185, 0.222 + (z - 0.24) * 0.13, z),
            (0.012, 0.009, 0.019),
            brass,
            0.004,
            -0.13,
        )
block("Crossbar", (0, 0.316, 0.469), (0.53, 0.086, 0.048), wood)
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
chair = bpy.context.object
chair.name = "Rengar's chair"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.export_scene.gltf(
    filepath=str(ROOT / "game/assets/models/rengar_chair.glb"),
    use_selection=True,
    export_format="GLB",
)
bpy.data.objects["Studio"].location.z = -0.552
bpy.ops.object.select_all(action="DESELECT")
view((0.41, -1, 0.53), (0, 0, 0.145), 0.66)
sc.frame_end = 144
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        area.spaces.active.region_3d.view_perspective = "CAMERA"
        area.spaces.active.overlay.show_overlays = False
        area.spaces.active.shading.color_type = "VERTEX"
sc.render.resolution_x = sc.render.resolution_y = 1080
sc.cycles.samples = 12
sc.render.filepath = "//previews/rengar/profile.png"
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "art/blender/Rengar.blend"), relative_remap=False)
still("seat", (0.5, -1, 0.46), (0, 0, 0.15), 0.71)
still("face", (0, -1, 0.25), (-0.02, -0.16, 0.175), 0.32)
ad.action = actions["Play"]
sc.frame_set(43)
still("reach", (0.57, -1, 0.25), (-0.01, -0.095, 0.15), 0.55)
ad.action = actions["Rest"]
sc.frame_set(86)
still("blink", (0.23, -1, 0.32), (0, -0.11, 0.16), 0.43)
ad.action = actions["Fold"]
for frame, name in [(26, "flex"), (64, "fold")]:
    sc.frame_set(frame)
    still(name, (0.79, -1, 0.3), (0.01, -0.076, 0.124), 0.55)
ad.action = actions["Curl"]
for frame, name in [(73, "turn"), (145, "curl")]:
    sc.frame_set(frame)
    still(name, (0.82, -0.72, 1.12), (0, 0, 0.074), 0.54)
still("side", (0.56, -1, 0.24), (0, -0.06, 0.08), 0.49)
if "--movie" in sys.argv:
    sc.render.resolution_x = 1440
    sc.render.resolution_y = 1080
    sc.render.use_persistent_data = True
    sc.cycles.samples = 6
    sc.cycles.max_bounces = 3
    sc.cycles.denoiser = "OPTIX" if sc.cycles.device == "GPU" else "OPENIMAGEDENOISE"
    dest = ROOT / "build/feet_frames"
    dest.mkdir(parents=True, exist_ok=True)
    for i in range(408):
        if i < 144:
            ad.action = actions["Fold"]
            sc.frame_set(i + 1)
            view(
                (0.68 + 0.19 * sin(pi * i / 144), -1, 0.27), (0.01, -0.10, 0.122), 0.63
            )
        else:
            ad.action = actions["Curl" if i < 288 else "Sleep"]
            sc.frame_set(i - 143 if i < 288 else i - 287)
            t = ease((i - 144) / 237)
            view(
                (0.39 + 0.49 * t, -1 + 0.33 * t, 0.52 + 0.48 * t),
                (0, -0.025, 0.145 - 0.07 * t),
                0.79 - 0.15 * t,
            )
        sc.render.filepath = str(dest / f"{i:04}.png")
        bpy.ops.render.render(write_still=True)
