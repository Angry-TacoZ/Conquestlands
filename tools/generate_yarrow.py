"""Generate the Yarrow plant and harvested bundle assets in Blender (headless).

Built from the Yarrow reference model sheet: a basal rosette of finely
divided fern-like leaves, several tall green stems each topped with a
flat-topped cluster (corymb) of small cream-white flowers with pale
yellow centres, smaller pinnate leaves along the stems, and a tied
harvested bundle of flowering stems.

Outputs:
- game/assets/models/yarrow_plant.glb
- game/assets/models/yarrow_bundle.glb
- art/blender/yarrow_plant.blend
- art/blender/previews/yarrow/*.png (front/side/back/three-quarter/top/bundle)

Run:
    blender -b --factory-startup --python-exit-code 1 -P tools/generate_yarrow.py

Plant scale is real-world: main stem ~0.84 m, basal spread ~0.9 m.
"""

import math
import random
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "game" / "assets" / "models"
BLEND_PATH = ROOT / "art" / "blender" / "yarrow_plant.blend"
PREVIEW_DIR = ROOT / "art" / "blender" / "previews" / "yarrow"

SEED = 4242
UP = Vector((0.0, 0.0, 1.0))


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _linear(hex_color: str) -> tuple[float, float, float, float]:
    def channel(i: int) -> float:
        c = int(hex_color[i:i + 2], 16) / 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (channel(0), channel(2), channel(4), 1.0)


def make_mat(name: str, hex_color: str, roughness: float = 0.8, double_sided: bool = False,
             emission_hex: str | None = None, emission_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = _linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    if emission_hex is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = _linear(emission_hex)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    if double_sided:
        mat.use_backface_culling = False
    return mat


def make_obj(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material, smooth: bool = False) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def add_tube(bm: bmesh.types.BMesh, pts: list[Vector], radii: list[float], sides: int = 5, cap_end: bool = True) -> None:
    rings: list[list] = []
    for i, p in enumerate(pts):
        if i == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            tangent = (pts[i + 1] - pts[i - 1]).normalized()
        ref = Vector((1.0, 0.0, 0.0)) if abs(tangent.z) > 0.9 else UP
        right = tangent.cross(ref).normalized()
        bnorm = right.cross(tangent).normalized()
        ring = []
        for s in range(sides):
            a = (s / sides) * math.tau
            ring.append(bm.verts.new(p + (right * math.cos(a) + bnorm * math.sin(a)) * radii[i]))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    if cap_end:
        bm.faces.new(rings[-1])


# Standard icosahedron vertex/face tables (unit sphere, 20 faces).
_T = (1.0 + math.sqrt(5.0)) / 2.0
_ICO_VERTS = [
    (-1, _T, 0), (1, _T, 0), (-1, -_T, 0), (1, -_T, 0),
    (0, -1, _T), (0, 1, _T), (0, -1, -_T), (0, 1, -_T),
    (_T, 0, -1), (-_T, 0, -1), (_T, 0, 1), (-_T, 0, 1),
]
_ICO_FACES = [
    (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
    (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
    (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
    (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
]


def add_blob(bm: bmesh.types.BMesh, center: Vector, ax1: Vector, ax2: Vector, ax3: Vector,
             r1: float, r2: float, r3: float) -> None:
    verts = []
    for vx, vy, vz in _ICO_VERTS:
        verts.append(bm.verts.new(center + ax1 * (vx * r1) + ax2 * (vy * r2) + ax3 * (vz * r3)))
    for f in _ICO_FACES:
        bm.faces.new((verts[f[0]], verts[f[1]], verts[f[2]]))


def _pitch_at(start_deg: float, end_deg: float, t: float) -> float:
    return math.radians(start_deg + (end_deg - start_deg) * t)


def _sample_centerline(pts: list[Vector], t: float) -> Vector:
    f = t * (len(pts) - 1)
    i = min(int(f), len(pts) - 2)
    frac = f - i
    return pts[i].lerp(pts[i + 1], frac)


def add_pinnate_leaf(bm: bmesh.types.BMesh, rng: random.Random, origin: Vector, azimuth: float,
                     length: float, width: float, start_pitch_deg: float, end_pitch_deg: float,
                     pairs: int = 9) -> None:
    """One fern-like yarrow leaf: curved rachis with paired pointed leaflets."""
    fwd = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
    side = Vector((-math.sin(azimuth), math.cos(azimuth), 0.0))
    segs = 7
    pts: list[Vector] = [origin.copy()]
    p = origin.copy()
    for i in range(segs):
        pitch = _pitch_at(start_pitch_deg, end_pitch_deg, (i + 0.5) / segs)
        direction = fwd * math.cos(pitch) + UP * math.sin(pitch)
        p = p + direction * (length / segs)
        pts.append(p.copy())
    scale_r = max(0.6, min(1.5, length / 0.4))
    radii = [0.0085 * scale_r * (1.0 - 0.75 * (i / segs)) for i in range(segs + 1)]
    add_tube(bm, pts, radii, sides=4, cap_end=True)

    def leaflet(base: Vector, tangent: Vector, ll: float, sgn: float) -> None:
        d = (side * (sgn * 0.57) + tangent * 0.82).normalized()
        n = d.cross(tangent)
        if n.length < 1e-6:
            n = UP.copy()
        n.normalize()
        perp = n.cross(d).normalized()
        bv = bm.verts.new(base)
        tip = bm.verts.new(base + d * ll)
        half_w = 0.17 * ll + 0.003
        mid = base + d * (ll * 0.42) + n * 0.004
        ca = bm.verts.new(mid + perp * half_w)
        cb = bm.verts.new(mid - perp * half_w)
        bm.faces.new((bv, ca, tip))
        bm.faces.new((bv, tip, cb))

    for k in range(pairs):
        t = 0.16 + 0.80 * (k / max(1, pairs - 1))
        base = _sample_centerline(pts, t)
        pitch = _pitch_at(start_pitch_deg, end_pitch_deg, t)
        tangent = (fwd * math.cos(pitch) + UP * math.sin(pitch)).normalized()
        ll = width * (math.sin(math.pi * min(max(t, 0.03), 0.97)) ** 0.75) * rng.uniform(0.85, 1.15)
        if ll < 0.008:
            continue
        leaflet(base, tangent, ll, -1.0)
        leaflet(base, tangent, ll * rng.uniform(0.9, 1.1), 1.0)
    # Terminal leaflet continues the rachis line.
    tip_base = _sample_centerline(pts, 0.97)
    pitch_tip = _pitch_at(start_pitch_deg, end_pitch_deg, 1.0)
    tip_tangent = (fwd * math.cos(pitch_tip) + UP * math.sin(pitch_tip)).normalized()
    leaflet(tip_base, tip_tangent, width * 0.6, 0.0)


def add_octahedron(bm: bmesh.types.BMesh, center: Vector, ax1: Vector, ax2: Vector, ax3: Vector,
                   r1: float, r2: float, r3: float) -> None:
    """Pointed oval blob (6 verts, 8 faces): one petal or flower centre."""
    v = [
        bm.verts.new(center + ax1 * r1), bm.verts.new(center - ax1 * r1),
        bm.verts.new(center + ax2 * r2), bm.verts.new(center - ax2 * r2),
        bm.verts.new(center + ax3 * r3), bm.verts.new(center - ax3 * r3),
    ]
    for f in [(4, 0, 2), (4, 2, 1), (4, 1, 3), (4, 3, 0), (5, 2, 0), (5, 1, 2), (5, 3, 1), (5, 0, 3)]:
        bm.faces.new((v[f[0]], v[f[1]], v[f[2]]))


def add_flower(bm_petal: bmesh.types.BMesh, bm_center: bmesh.types.BMesh, pos: Vector, normal: Vector,
               radial_hint: Vector, s: float = 1.0) -> None:
    n = normal.normalized()
    radial = radial_hint - n * radial_hint.dot(n)
    if radial.length < 1e-5:
        ref = Vector((1.0, 0.0, 0.0)) if abs(n.z) < 0.9 else Vector((0.0, 1.0, 0.0))
        radial = ref - n * ref.dot(n)
    radial.normalize()
    tangent = n.cross(radial).normalized()
    add_octahedron(bm_center, pos, radial, tangent, n, 0.0058 * s, 0.0058 * s, 0.0032 * s)
    for k in range(5):
        a = k * math.tau / 5.0 + 0.35
        pd = radial * math.cos(a) + tangent * math.sin(a)
        pt = n.cross(pd).normalized()
        pc = pos + pd * (0.0098 * s) + n * (0.0006 * s)
        add_octahedron(bm_petal, pc, pd, pt, n, 0.0088 * s, 0.0062 * s, 0.0024 * s)


def add_flower_head(rng: random.Random, bm_stem: bmesh.types.BMesh, bm_petal: bmesh.types.BMesh,
                    bm_center: bmesh.types.BMesh, top: Vector, facing: Vector, disc_radius: float) -> None:
    """One flat-topped corymb: individual flowers on pedicels fanning from
    the stem tip, so the head reads as distinct small flowers (like the
    reference detail view) instead of a solid cap."""
    n = facing.normalized()
    ref = UP if abs(n.z) < 0.85 else Vector((1.0, 0.0, 0.0))
    r_axis = (ref - n * ref.dot(n)).normalized()
    t_axis = n.cross(r_axis).normalized()
    disc_center = top + n * 0.045
    # (count, radius fraction, flower scale, height along facing)
    # A shallow dome plus a sparser underlayer gives the head visible
    # thickness from the side instead of a paper-thin disc.
    rings = [
        (1, 0.0, 1.0, 0.034),
        (6, 0.34, 0.96, 0.024),
        (12, 0.62, 0.90, 0.012),
        (18, 0.92, 0.84, -0.002),
        (8, 0.45, 0.85, 0.004),
        (14, 0.78, 0.78, -0.012),
    ]
    for count, frac, fscale, height_off in rings:
        base_a = rng.uniform(0.0, math.tau)
        for k in range(count):
            a = base_a + k * math.tau / count + rng.uniform(-0.10, 0.10)
            radial = r_axis * math.cos(a) + t_axis * math.sin(a)
            pos = disc_center + radial * (disc_radius * frac) + n * height_off
            fn = (n + radial * 0.18).normalized()
            mid = top.lerp(pos, 0.45) + n * 0.012
            add_tube(bm_stem, [top.copy(), mid, pos - n * 0.006], [0.0032, 0.0022, 0.0014], sides=4, cap_end=True)
            add_flower(bm_petal, bm_center, pos, fn, radial, fscale * 1.30 * rng.uniform(0.9, 1.1))


def build_flowering_stem(rng: random.Random, bm_stem: bmesh.types.BMesh, bm_leaf: bmesh.types.BMesh,
                         bm_petal: bmesh.types.BMesh, bm_center: bmesh.types.BMesh,
                         azimuth: float, height: float, lean_deg: float, head_scale: float,
                         base: Vector) -> None:
    lean_dir = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
    lean = math.tan(math.radians(lean_deg))
    top = base + Vector((lean_dir.x * height * lean * 0.85, lean_dir.y * height * lean * 0.85, height))
    bend_side = Vector((-math.sin(azimuth), math.cos(azimuth), 0.0)) * rng.uniform(-0.02, 0.02)
    pts = [
        base + Vector((0.0, 0.0, -0.03)),
        base + lean_dir * (height * lean * 0.22) + Vector((0.0, 0.0, height * 0.30)) + bend_side * 0.4,
        base + lean_dir * (height * lean * 0.52) + Vector((0.0, 0.0, height * 0.62)) + bend_side,
        base + lean_dir * (height * lean * 0.74) + Vector((0.0, 0.0, height * 0.86)) + bend_side * 0.5,
        top,
    ]
    radii = [0.012, 0.010, 0.0075, 0.0052, 0.0038]
    add_tube(bm_stem, pts, radii, sides=6, cap_end=True)

    # Smaller pinnate leaves alternately up the stem.
    leaf_specs = [(1, 0.24, 1), (2, 0.19, -1), (3, 0.15, 1)]
    for idx, llen, sgn in leaf_specs:
        la = azimuth + sgn * math.radians(68.0) + rng.uniform(-0.15, 0.15)
        add_pinnate_leaf(bm_leaf, rng, pts[idx].copy(), la, llen * head_scale,
                         0.068 * head_scale, 38.0, 10.0, pairs=8)

    # One flat-topped head per stem, facing mostly up with a slight lean
    # along the stem direction, as on the reference sheet.
    facing = (UP * 0.82 + lean_dir * 0.30).normalized()
    add_flower_head(rng, bm_stem, bm_petal, bm_center, top, facing, 0.100 * head_scale)


def build_bundle(rng: random.Random, bm_stem: bmesh.types.BMesh, bm_leaf: bmesh.types.BMesh,
                 bm_petal: bmesh.types.BMesh, bm_center: bmesh.types.BMesh, bm_twine: bmesh.types.BMesh,
                 origin: Vector) -> None:
    """Harvested bundle: six flowering stems tied with twine, lying along +Y."""
    count = 6
    for i in range(count):
        frac = i / (count - 1)
        # Stems stay nearly parallel and their heads converge into one
        # tight cluster at the far end, as in the harvested reference.
        spread = math.radians(-8.0 + frac * 18.0)
        off = Vector((math.cos(i * 2.4) * 0.020, math.sin(i * 2.4) * 0.020, 0.05 + frac * 0.02))
        start = origin + off
        top = origin + Vector((math.sin(spread) * 0.60 + rng.uniform(-0.015, 0.015),
                               math.cos(spread) * 0.60,
                               0.17 + frac * 0.10 + rng.uniform(-0.01, 0.01)))
        mid = start.lerp(top, 0.5) + Vector((0.0, 0.0, 0.015))
        add_tube(bm_stem, [start, mid, top], [0.006, 0.0045, 0.0028], sides=5, cap_end=True)
        la = math.atan2(top.y - start.y, top.x - start.x) + (0.9 if i % 2 == 0 else -0.9)
        add_pinnate_leaf(bm_leaf, rng, mid.copy(), la, 0.16, 0.05, 18.0, 2.0, pairs=7)
        facing = (Vector((math.sin(spread), math.cos(spread) * 0.35, 0.9))).normalized()
        add_flower_head(rng, bm_stem, bm_petal, bm_center, top, facing, 0.085)
    # Twine wraps around the gathered stems near their base.
    axis = Vector((0.05, 1.0, 0.10)).normalized()
    u = axis.cross(UP).normalized() if abs(axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    v = axis.cross(u).normalized()
    for ring_i in range(3):
        c = origin + axis * (0.10 + ring_i * 0.014) + Vector((0.0, 0.0, 0.055))
        pts = []
        for k in range(11):
            a = k * math.tau / 10.0
            pts.append(c + (u * math.cos(a) + v * math.sin(a)) * 0.034)
        add_tube(bm_twine, pts, [0.0065] * len(pts), sides=5, cap_end=False)
    knot = origin + axis * 0.12 + Vector((0.0, 0.0, 0.055)) + u * 0.034
    for tail_dir in (u * 0.06 + Vector((0.0, -0.03, -0.05)), u * 0.045 + Vector((0.02, -0.05, -0.035))):
        add_tube(bm_twine, [knot.copy(), knot + tail_dir * 0.5, knot + tail_dir], [0.0055, 0.0045, 0.003], sides=5, cap_end=True)


def export_glb(filename: str, objects: list[bpy.types.Object]) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    out = MODEL_DIR / filename
    bpy.ops.export_scene.gltf(
        filepath=str(out),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=False,
        export_normals=True,
    )
    print(f"Exported {out.name} ({out.stat().st_size / 1024.0:.1f} KB)")


def _look_at(obj: bpy.types.Object, target: Vector) -> None:
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_previews(plant_objects: list[bpy.types.Object], bundle_objects: list[bpy.types.Object]) -> None:
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.resolution_percentage = 100
    try:
        scene.view_settings.view_transform = "AgX"
    except Exception:
        pass

    world = bpy.data.worlds.new("YarrowWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = _linear("ECECEC")
    bg.inputs[1].default_value = 1.05

    # Shadow-catcher floor over transparent film: contact shadow only,
    # no horizon line across the frame.
    scene.render.film_transparent = True
    bm_floor = bmesh.new()
    bmesh.ops.create_grid(bm_floor, x_segments=1, y_segments=1, size=40.0)
    floor_mat = make_mat("PreviewFloor", "ECECEC", roughness=0.95)
    floor = make_obj("PreviewFloor", bm_floor, floor_mat)
    floor.is_shadow_catcher = True

    sun_data = bpy.data.lights.new("Sun", type="SUN")
    sun_data.energy = 2.4
    sun = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun)
    sun.location = (-2.5, -3.0, 4.0)
    _look_at(sun, Vector((0.0, 0.0, 0.3)))

    fill_data = bpy.data.lights.new("Fill", type="AREA")
    fill_data.energy = 120.0
    fill_data.size = 3.0
    fill = bpy.data.objects.new("Fill", fill_data)
    scene.collection.objects.link(fill)
    fill.location = (2.5, -3.5, 2.0)
    _look_at(fill, Vector((0.0, 0.0, 0.3)))

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 55.0
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    center = Vector((0.0, 0.0, 0.42))
    views = [
        ("front", Vector((0.0, -2.1, 0.55))),
        ("side", Vector((2.1, 0.0, 0.55))),
        ("back", Vector((0.0, 2.1, 0.55))),
        ("threequarter", Vector((-1.5, -1.5, 0.85))),
        ("top", Vector((0.0, -0.35, 2.3))),
    ]
    for obj in bundle_objects:
        obj.hide_render = True
    for name, loc in views:
        cam.location = loc
        _look_at(cam, center)
        scene.render.filepath = str(PREVIEW_DIR / f"yarrow_{name}.png")
        bpy.ops.render.render(write_still=True)
        print(f"Rendered {name}")
    for obj in plant_objects:
        obj.hide_render = True
    for obj in bundle_objects:
        obj.hide_render = False
    scene.render.resolution_x = 800
    scene.render.resolution_y = 600
    cam_data.lens = 58.0
    cam.location = Vector((3.35, -0.75, 1.35))
    _look_at(cam, Vector((2.22, 0.34, 0.17)))
    scene.render.filepath = str(PREVIEW_DIR / "yarrow_bundle.png")
    bpy.ops.render.render(write_still=True)
    print("Rendered bundle")
    for obj in plant_objects:
        obj.hide_render = False
    for obj in bundle_objects:
        obj.hide_render = True
    floor.hide_render = True


def main() -> None:
    clear_scene()
    rng = random.Random(SEED)
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)

    leaf_mat = make_mat("YarrowLeaf", "5F7D4A", roughness=0.82, double_sided=True)
    stem_mat = make_mat("YarrowStem", "6E8A52", roughness=0.78)
    # No emissive: herbs stay moonlit-realistic at night on the 24 h cycle.
    petal_mat = make_mat("YarrowPetal", "F7F0DC", roughness=0.62)
    center_mat = make_mat("YarrowCenter", "C79A2E", roughness=0.65)
    twine_mat = make_mat("BundleTwine", "8A6B48", roughness=0.92)

    bm_leaf, bm_stem = bmesh.new(), bmesh.new()
    bm_petal, bm_center = bmesh.new(), bmesh.new()

    # Basal rosette: wide low fronds plus upright young leaves in the middle.
    for i in range(9):
        az = i * math.tau / 9.0 + rng.uniform(-0.18, 0.18)
        add_pinnate_leaf(bm_leaf, rng, Vector((0.0, 0.0, 0.015)), az,
                         rng.uniform(0.36, 0.50), rng.uniform(0.082, 0.100), 40.0, -10.0, pairs=9)
    for i in range(5):
        az = i * math.tau / 5.0 + 0.35 + rng.uniform(-0.2, 0.2)
        add_pinnate_leaf(bm_leaf, rng, Vector((0.0, 0.0, 0.02)), az,
                         rng.uniform(0.20, 0.27), 0.052, 62.0, 28.0, pairs=8)

    # Flowering stems: one tall centre stem (front = -Y) and four leaning
    # companions, so front/back views read like the sheet and the plant
    # stays full from every angle in game.
    stem_defs = [
        (-90.0, 0.84, 4.0, 1.05),
        (-152.0, 0.72, 16.0, 0.92),
        (-28.0, 0.70, 15.0, 0.90),
        (148.0, 0.66, 20.0, 0.85),
        (32.0, 0.62, 22.0, 0.82),
    ]
    for az_deg, height, lean, head_scale in stem_defs:
        az = math.radians(az_deg)
        base = Vector((math.cos(az) * 0.018, math.sin(az) * 0.018, 0.0))
        build_flowering_stem(rng, bm_stem, bm_leaf, bm_petal, bm_center, az, height, lean, head_scale, base)

    plant_objects = [
        make_obj("YarrowFoliage", bm_leaf, leaf_mat),
        make_obj("YarrowStems", bm_stem, stem_mat, smooth=True),
        make_obj("YarrowPetals", bm_petal, petal_mat),
        make_obj("YarrowCenters", bm_center, center_mat),
    ]

    bm_bstem, bm_bleaf = bmesh.new(), bmesh.new()
    bm_bpetal, bm_bcenter, bm_twine = bmesh.new(), bmesh.new(), bmesh.new()
    # Bundle is built and exported centred on the origin; the x offset
    # for .blend/preview layout is applied after export (see below).
    build_bundle(rng, bm_bstem, bm_bleaf, bm_bpetal, bm_bcenter, bm_twine, Vector((0.0, 0.0, 0.0)))
    bundle_objects = [
        make_obj("BundleStems", bm_bstem, stem_mat, smooth=True),
        make_obj("BundleLeaves", bm_bleaf, leaf_mat),
        make_obj("BundlePetals", bm_bpetal, petal_mat),
        make_obj("BundleCenters", bm_bcenter, center_mat),
        make_obj("BundleTwine", bm_twine, twine_mat),
    ]

    bpy.context.view_layer.update()
    for obj in plant_objects + bundle_objects:
        dims = obj.dimensions
        print(f"[YARROW] {obj.name}: dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f}) polys={len(obj.data.polygons)}")

    export_glb("yarrow_plant.glb", plant_objects)
    export_glb("yarrow_bundle.glb", bundle_objects)
    # Layout offset for previews/.blend only (export above is origin-centred).
    for obj in bundle_objects:
        obj.location.x += 2.2
    render_previews(plant_objects, bundle_objects)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    print(f"Saved blend to {BLEND_PATH}")


if __name__ == "__main__":
    main()
