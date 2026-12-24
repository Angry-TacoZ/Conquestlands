#!/usr/bin/env python3
"""Generate all 9 Godot-ready Age 1 village .glb models into game/assets/models/village/.

Includes:
  - 2 polished Muse Ember 1.1 houses (age1_round_hut.glb, age1_longhouse.glb)
  - 7 reference-sheet village buildings & props (medium cottage, market stall,
    palisade wall, campfire, drying rack, firewood pile, clay pots)

Every asset is:
  - Real first-person meter scale (doorways ~2.05-2.12 m tall)
  - Centered at (0, 0, 0) with floor at Z = 0 (-0.75 m slope skirts on structures)
  - Merged into 1 mesh object per .glb with valid meter-scaled box UVs (0 missing UVs)
  - 100% PBR image textures (0 Blender procedural shader graphs)
  - Tagged with a neutral-linen TeamAccent material slot for runtime Crimson/Cobalt tinting
"""

from __future__ import annotations

import math
import random
from pathlib import Path
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

REPO_ROOT = Path(__file__).resolve().parent.parent
TEX_DIR = REPO_ROOT / "build" / "age1_textures"
GLB_DIR = REPO_ROOT / "game" / "assets" / "models" / "village"


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    GLB_DIR.mkdir(parents=True, exist_ok=True)


def make_pbr_mat(
    name: str,
    tex_base: str,
    roughness: float = 0.85,
    normal_strength: float = 0.85,
    emission_tex: str | None = None,
    emission_strength: float = 0.0,
    metallic: float = 0.0,
    two_sided: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.use_backface_culling = not two_sided
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    albedo_path = TEX_DIR / f"{tex_base}_albedo.png"
    if not albedo_path.is_file():
        raise FileNotFoundError(
            f"Missing texture {albedo_path}. Run 'python tools/generate_age1_textures.py' first."
        )
    alb_node = nt.nodes.new("ShaderNodeTexImage")
    alb_node.location = (-360, 180)
    alb_node.image = bpy.data.images.load(str(albedo_path), check_existing=True)
    alb_node.image.colorspace_settings.name = "sRGB"
    nt.links.new(alb_node.outputs["Color"], bsdf.inputs["Base Color"])

    nrm_path = TEX_DIR / f"{tex_base}_normal.png"
    if nrm_path.is_file() and normal_strength > 0.0:
        nrm_node = nt.nodes.new("ShaderNodeTexImage")
        nrm_node.location = (-360, -140)
        nrm_node.image = bpy.data.images.load(str(nrm_path), check_existing=True)
        nrm_node.image.colorspace_settings.name = "Non-Color"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-80, -140)
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(nrm_node.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if emission_tex:
        em_path = TEX_DIR / emission_tex
        em_node = nt.nodes.new("ShaderNodeTexImage")
        em_node.location = (-360, -440)
        em_node.image = bpy.data.images.load(str(em_path), check_existing=True)
        em_node.image.colorspace_settings.name = "sRGB"
        nt.links.new(em_node.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def make_common_mats() -> dict[str, bpy.types.Material]:
    return {
        "thatch": make_pbr_mat("Thatch", "thatch", roughness=0.95, normal_strength=1.0, two_sided=True),
        "wattle": make_pbr_mat("Wattle", "wattle", roughness=0.90, normal_strength=1.0),
        "plaster": make_pbr_mat("Plaster", "plaster", roughness=0.92, normal_strength=0.75),
        "leather": make_pbr_mat("Leather", "leather", roughness=0.78, normal_strength=0.7, two_sided=True),
        "metal": make_pbr_mat("AgedMetal", "metal", roughness=0.42, normal_strength=0.65, metallic=0.82),
        "timber": make_pbr_mat("Timber", "timber", roughness=0.84, normal_strength=0.85),
        "bark": make_pbr_mat("Bark", "bark", roughness=0.92, normal_strength=0.95),
        "split_wood": make_pbr_mat("SplitWood", "split_wood", roughness=0.80, normal_strength=0.65),
        "stone": make_pbr_mat("Stone", "stone", roughness=0.88, normal_strength=1.0),
        "terracotta": make_pbr_mat("Terracotta", "terracotta", roughness=0.78, normal_strength=0.7),
        "wicker": make_pbr_mat("Wicker", "wicker", roughness=0.90, normal_strength=0.95),
        "team": make_pbr_mat("TeamAccent", "cloth", roughness=0.88, normal_strength=0.6, two_sided=True),
        "rope": make_pbr_mat("Rope", "rope", roughness=0.95, normal_strength=0.9),
        "charcoal": make_pbr_mat(
            "Charcoal", "charcoal", roughness=0.96, normal_strength=0.9,
            emission_tex="charcoal_emission.png", emission_strength=3.0,
        ),
        "fish": make_pbr_mat("DriedFish", "fish", roughness=0.55, normal_strength=0.65),
        "interior": make_pbr_mat("InteriorDark", "interior", roughness=1.0, normal_strength=0.0),
        "meat": make_pbr_mat("DriedMeat", "meat", roughness=0.78, normal_strength=0.75),
        "grain": make_pbr_mat("MarketGrain", "grain", roughness=0.95, normal_strength=0.9),
    }


def apply_box_uv(obj: bpy.types.Object, scale: float = 0.65) -> None:
    me = obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data
    verts = me.vertices
    mat_w = obj.matrix_world
    rot_w = mat_w.to_3x3().normalized()
    for poly in me.polygons:
        n = rot_w @ poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            v = mat_w @ verts[me.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_layer[li].uv = (v.x * scale, v.y * scale)
            elif ax >= ay:
                uv_layer[li].uv = (v.y * scale, v.z * scale)
            else:
                uv_layer[li].uv = (v.x * scale, v.z * scale)


def link_obj(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material,
    uv_scale: float = 0.65,
    smooth: bool = False,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    apply_box_uv(obj, scale=uv_scale)
    return obj


def add_box(
    bm: bmesh.types.BMesh,
    size: tuple[float, float, float],
    pos: tuple[float, float, float],
    rot: tuple[float, float, float] = (0, 0, 0),
    bevel: float = 0.0,
) -> None:
    m = Matrix.Translation(pos) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    if bevel > 0.0:
        verts = ret["verts"]
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)


def add_cyl_between(
    bm: bmesh.types.BMesh,
    p0: Vector,
    p1: Vector,
    r0: float,
    r1: float | None = None,
    segs: int = 8,
    cap: bool = True,
) -> None:
    if r1 is None:
        r1 = r0
    vec = p1 - p0
    length = vec.length
    if length < 1e-5:
        return
    rot = Vector((0.0, 0.0, 1.0)).rotation_difference(vec.normalized()).to_matrix().to_4x4()
    m = Matrix.Translation((p0 + p1) * 0.5) @ rot
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=segs, radius1=r0, radius2=r1, depth=length, matrix=m)


def add_stone(
    bm: bmesh.types.BMesh,
    pos: tuple[float, float, float],
    scale: tuple[float, float, float],
    rng: random.Random,
    subdivisions: int = 1,
) -> None:
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    rot = Matrix.Rotation(rng.uniform(0.0, math.tau), 3, "Z")
    for v in ret["verts"]:
        j = rng.uniform(0.84, 1.14)
        p = Vector((v.co.x * scale[0] * j, v.co.y * scale[1] * j, v.co.z * scale[2] * j))
        if p.z < -scale[2] * 0.35:
            p.z = -scale[2] * 0.35
        v.co = (rot @ p) + Vector(pos)


def add_wavy_pennant(
    bm: bmesh.types.BMesh,
    pole_top: Vector,
    length: float = 0.95,
    height: float = 0.42,
    dir_vec: Vector = Vector((1.0, 0.0, 0.0)),
) -> None:
    """Clean single-plane waving swallowtail pennant (two-sided material avoids dark V-notch edges)."""
    d = dir_vec.normalized()
    side = Vector((-d.y, d.x, 0.0)).normalized()
    cols = 8
    top_v, bot_v = [], []
    for i in range(cols + 1):
        t = i / cols
        wave = math.sin(t * math.pi * 2.0) * 0.08 * t
        taper = 1.0 - 0.10 * t
        base = pole_top + d * (t * length) + side * wave
        top_v.append(bm.verts.new(Vector((base.x, base.y, pole_top.z + height * 0.46 * taper))))
        bot_v.append(bm.verts.new(Vector((base.x, base.y, pole_top.z - height * 0.54 * taper))))
    notch_pos = pole_top + d * (length * 0.74) + side * (math.sin(math.pi * 1.48) * 0.06)
    nv = bm.verts.new(Vector((notch_pos.x, notch_pos.y, pole_top.z - height * 0.04)))
    for i in range(cols):
        if i < cols - 1:
            bm.faces.new((top_v[i], top_v[i + 1], bot_v[i + 1], bot_v[i]))
        else:
            bm.faces.new((top_v[i], top_v[i + 1], nv, bot_v[i]))
            bm.faces.new((bot_v[i], nv, bot_v[i + 1]))


def add_notched_banner(
    bm: bmesh.types.BMesh,
    top_center: Vector,
    width: float = 0.56,
    length: float = 0.96,
    normal_dir: Vector = Vector((0.0, -1.0, 0.0)),
) -> None:
    n = normal_dir.normalized()
    right = Vector((-n.y, n.x, 0.0)).normalized()
    rows = 6
    lv, rv = [], []
    for i in range(rows + 1):
        t = i / rows
        sway = math.sin(t * math.pi) * 0.03 + 0.015 * t
        c = top_center + n * sway - Vector((0, 0, t * length))
        hw = width * 0.5 * (1.0 - 0.04 * t)
        lv.append(bm.verts.new(c - right * hw))
        rv.append(bm.verts.new(c + right * hw))
    for i in range(rows):
        bm.faces.new((lv[i], rv[i], rv[i + 1], lv[i + 1]))
    nv = bm.verts.new(top_center + n * 0.015 - Vector((0, 0, length * 0.84)))
    bm.faces.new((lv[rows], nv, rv[rows]))


def add_rope_ring(bm: bmesh.types.BMesh, center: Vector, axis_dir: Vector, radius: float, tube_r: float = 0.022, segs: int = 12) -> None:
    d = axis_dir.normalized()
    ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    u = d.cross(ref).normalized()
    v = d.cross(u).normalized()
    pts = [center + (u * math.cos(i * math.tau / segs) + v * math.sin(i * math.tau / segs)) * radius for i in range(segs)]
    for i in range(segs):
        add_cyl_between(bm, pts[i], pts[(i + 1) % segs], tube_r, tube_r, segs=6, cap=False)


def add_lathe(
    bm: bmesh.types.BMesh,
    profile: list[tuple[float, float]],
    pos: tuple[float, float, float] = (0, 0, 0),
    segs: int = 20,
    cap_bottom: bool = True,
    cap_top: bool = False,
) -> None:
    ox, oy, oz = pos
    rings = [
        [bm.verts.new((ox + math.cos(i * math.tau / segs) * r, oy + math.sin(i * math.tau / segs) * r, oz + z)) for i in range(segs)]
        for r, z in profile
    ]
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    if cap_bottom and profile[0][0] > 1e-4:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and profile[-1][0] > 1e-4:
        bm.faces.new(rings[-1])


def add_pitched_thatch_roof(
    bm_thatch: bmesh.types.BMesh,
    bm_timber: bmesh.types.BMesh,
    roof_run: float,
    roof_hl: float,
    eave_z: float,
    ridge_z: float,
    n_tiers: int,
    pole_count: int,
    rng: random.Random,
) -> None:
    roof_drop = ridge_z - (eave_z - 0.32)
    slope_len = math.sqrt(roof_run * roof_run + roof_drop * roof_drop)
    slope_ang = math.atan2(roof_drop, roof_run)

    for side in (-1.0, 1.0):
        mid_x = side * (roof_run * 0.48)
        mid_z = ridge_z - roof_drop * 0.48 - 0.14
        add_box(bm_timber, (slope_len * 0.94, roof_hl * 1.90, 0.09), (mid_x, 0.0, mid_z), rot=(0.0, side * slope_ang, 0.0))
        for ti in range(n_tiers):
            t0 = ti / n_tiers
            t1 = (ti + 1.18) / n_tiers
            layer_lift = 0.08 + (n_tiers - ti) * 0.022
            tier_hl = roof_hl + (n_tiers - ti) * 0.008 + (0.004 if side > 0 else 0.0)
            segs_y = 22
            thick = 0.15
            top_f, bot_f, top_b, bot_b = [], [], [], []
            for sy in range(segs_y + 1):
                u = sy / segs_y
                yy = -tier_hl + u * (tier_hl * 2.0)
                scallop = math.sin(u * math.pi * 14.0 + ti * 1.7) * 0.075 + rng.uniform(-0.02, 0.02)
                x_top = side * (t0 * roof_run)
                z_top = ridge_z - t0 * roof_drop + layer_lift
                x_bot = side * ((t1 * roof_run) + scallop * 0.55)
                z_bot = ridge_z - (t1 * roof_drop) - abs(scallop) * 0.25 + layer_lift - 0.05
                nx = side * math.sin(slope_ang) * thick
                nz = math.cos(slope_ang) * thick
                top_f.append(bm_thatch.verts.new((x_top + nx, yy, z_top + nz)))
                bot_f.append(bm_thatch.verts.new((x_bot + nx, yy, z_bot + nz)))
                top_b.append(bm_thatch.verts.new((x_top, yy, z_top)))
                bot_b.append(bm_thatch.verts.new((x_bot, yy, z_bot)))
            for sy in range(segs_y):
                bm_thatch.faces.new((top_f[sy], top_f[sy + 1], bot_f[sy + 1], bot_f[sy]))
                bm_thatch.faces.new((bot_b[sy], bot_b[sy + 1], top_b[sy + 1], top_b[sy]))
                bm_thatch.faces.new((bot_f[sy], bot_f[sy + 1], bot_b[sy + 1], bot_b[sy]))
                bm_thatch.faces.new((top_b[sy], top_b[sy + 1], top_f[sy + 1], top_f[sy]))
            bm_thatch.faces.new((top_f[0], bot_f[0], bot_b[0], top_b[0]))
            bm_thatch.faces.new((top_b[segs_y], bot_b[segs_y], bot_f[segs_y], top_f[segs_y]))
    bmesh.ops.recalc_face_normals(bm_thatch, faces=bm_thatch.faces)
    add_cyl_between(bm_thatch, Vector((0, -roof_hl - 0.08, ridge_z + 0.26)), Vector((0, roof_hl + 0.08, ridge_z + 0.26)), 0.27, 0.27, segs=14)
    for idx in range(pole_count):
        t = idx / max(pole_count - 1, 1)
        py = (-roof_hl + 0.14) + t * ((roof_hl - 0.14) * 2.0)
        for side in (-1.0, 1.0):
            add_cyl_between(
                bm_timber,
                Vector((side * (roof_run + 0.10), py, eave_z - 0.26)),
                Vector((-side * 0.42, py, ridge_z + 0.86)),
                0.068, 0.052, segs=8,
            )


def finalize_and_export(name: str, objs: list[bpy.types.Object]) -> Path:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    merged = bpy.context.view_layer.objects.active
    merged.name = name
    merged.data.name = f"{name}_Mesh"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    out_path = GLB_DIR / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        use_selection=True,
        export_format="GLB",
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"[EXPORT] {out_path.name} ({out_path.stat().st_size / 1024:.1f} KB)")
    return out_path


# ---------------------------------------------------------------------------
# 1) POLISHED MUSE EMBER 1.1: ROUND HUT (~4.4 m dia, 5.4 m tall, -0.75 m skirt)
# ---------------------------------------------------------------------------
def build_round_hut() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(701)
    r_wall = 1.98
    skirt_z = -0.75
    stone_h = 0.46
    wattle_h = 1.24
    eave_z = 2.34
    cone_top_z = 4.62

    bm_stone = bmesh.new()
    bm_wattle = bmesh.new()
    bm_plaster = bmesh.new()
    bm_timber = bmesh.new()
    bm_thatch = bmesh.new()
    bm_leather = bmesh.new()
    bm_rope = bmesh.new()
    bm_team = bmesh.new()
    bm_int = bmesh.new()

    # Subterranean cobblestone foundation cylinder + varied perimeter boulders
    add_cyl_between(bm_stone, Vector((0, 0, skirt_z)), Vector((0, 0, stone_h)), r_wall + 0.14, r_wall + 0.14, segs=22)
    n_stones = 18
    for i in range(n_stones):
        a = -math.pi * 0.5 + i * math.tau / n_stones
        # Leave clean doorway opening at front (-Y, angle ~ -pi/2)
        if abs(math.sin(a) + 1.0) < 0.08 and abs(math.cos(a)) < 0.34:
            continue
        rr = r_wall + 0.12 + rng.uniform(-0.04, 0.04)
        add_stone(
            bm_stone,
            (math.cos(a) * rr, math.sin(a) * rr, rng.uniform(0.18, 0.28)),
            (rng.uniform(0.24, 0.32), rng.uniform(0.22, 0.30), rng.uniform(0.20, 0.26)),
            rng,
            subdivisions=2,
        )

    # Lower woven wattle skirt + upper warm plaster cylinder
    add_cyl_between(bm_wattle, Vector((0, 0, stone_h - 0.02)), Vector((0, 0, wattle_h)), r_wall + 0.01, r_wall + 0.01, segs=24)
    add_cyl_between(bm_plaster, Vector((0, 0, wattle_h - 0.02)), Vector((0, 0, eave_z + 0.06)), r_wall - 0.01, r_wall - 0.01, segs=24)

    # 10 vertical timber wall posts + horizontal wattle-band rings
    for i in range(10):
        a = -math.pi * 0.5 + 0.32 + i * (math.tau / 10.0)
        px, py = math.cos(a) * (r_wall + 0.04), math.sin(a) * (r_wall + 0.04)
        add_cyl_between(bm_timber, Vector((px, py, stone_h - 0.06)), Vector((px, py, eave_z + 0.08)), 0.088, 0.082, segs=8)
    for rz in (stone_h + 0.02, (stone_h + wattle_h) * 0.5, wattle_h):
        add_rope_ring(bm_timber, Vector((0, 0, rz)), Vector((0, 0, 1)), r_wall + 0.055, 0.042, segs=24)

    # Front doorway (-Y) with TeamAccent lintel, dark interior recess & softly draped leather flap
    d_w, d_h = 1.15, 2.05
    d_y = -r_wall - 0.02
    add_box(bm_int, (d_w - 0.08, 0.28, d_h - 0.08), (0.0, d_y, d_h * 0.5))
    add_box(bm_stone, (d_w + 0.36, 0.44, 0.14), (0.0, d_y - 0.12, 0.05), bevel=0.015)
    add_box(bm_timber, (0.14, 0.24, d_h), (-d_w * 0.5 - 0.04, d_y - 0.05, d_h * 0.5), bevel=0.012)
    add_box(bm_timber, (0.14, 0.24, d_h), (d_w * 0.5 + 0.04, d_y - 0.05, d_h * 0.5), bevel=0.012)
    add_box(bm_team, (d_w + 0.34, 0.26, 0.18), (0.0, d_y - 0.08, d_h + 0.04), bevel=0.012)

    # Softly curved draped leather door flap tied back to the left
    rows_f, cols_f = 7, 5
    fverts = []
    for ri in range(rows_f + 1):
        v = ri / rows_f
        zz = d_h - 0.04 - v * (d_h - 0.26)
        right_edge_pull = math.sin(v * math.pi * 0.85) * 0.52 * v
        row_list = []
        for ci in range(cols_f + 1):
            u = ci / cols_f
            xx = -d_w * 0.46 + u * (d_w * 0.90 - right_edge_pull)
            yy = d_y - 0.13 - math.sin(u * math.pi) * 0.06 * (0.4 + 0.6 * v)
            row_list.append(bm_leather.verts.new((xx, yy, zz)))
        fverts.append(row_list)
    for ri in range(rows_f):
        for ci in range(cols_f):
            bm_leather.faces.new((fverts[ri][ci], fverts[ri][ci + 1], fverts[ri + 1][ci + 1], fverts[ri + 1][ci]))

    # Side hanging TeamAccent notched banner
    b_ang = -math.pi * 0.5 + 0.96
    b_pos = Vector((math.cos(b_ang) * (r_wall + 0.14), math.sin(b_ang) * (r_wall + 0.14), 1.98))
    b_norm = Vector((math.cos(b_ang), math.sin(b_ang), 0.0))
    b_right = Vector((-b_norm.y, b_norm.x, 0.0))
    add_cyl_between(bm_timber, b_pos - b_right * 0.30, b_pos + b_right * 0.30, 0.032, 0.032, segs=6)
    add_notched_banner(bm_team, b_pos - Vector((0, 0, 0.02)), width=0.52, length=0.86, normal_dir=b_norm)

    # 4-tier shaggy conical thatch roof with scalloped eaves (zero Z-fighting)
    segs_c = 28
    tiers = [
        (2.74, 2.02, 1.56, 2.98),
        (2.24, 2.74, 1.06, 3.68),
        (1.64, 3.44, 0.56, 4.24),
        (1.02, 4.02, 0.22, cone_top_z),
    ]
    for ti, (rb, zb, rt, zt) in enumerate(tiers):
        bot_ring, top_ring = [], []
        for i in range(segs_c):
            a = i * math.tau / segs_c
            sc = math.sin(a * 11.0 + ti * 1.6) * 0.085 + rng.uniform(-0.02, 0.02)
            bot_ring.append(bm_thatch.verts.new((math.cos(a) * (rb + sc * 0.6), math.sin(a) * (rb + sc * 0.6), zb - abs(sc) * 0.35)))
            top_ring.append(bm_thatch.verts.new((math.cos(a) * rt, math.sin(a) * rt, zt)))
        for i in range(segs_c):
            ni = (i + 1) % segs_c
            bm_thatch.faces.new((bot_ring[i], bot_ring[ni], top_ring[ni], top_ring[i]))
        if ti == 0:
            # Close underside eaves disk cleanly
            add_lathe(bm_timber, [(r_wall + 0.05, zb + 0.14), (rb - 0.12, zb + 0.10)], pos=(0, 0, 0), segs=22)

    # Apex binding collar + 4 crossed smoke-hole poles
    add_cyl_between(bm_rope, Vector((0, 0, cone_top_z - 0.06)), Vector((0, 0, cone_top_z + 0.18)), 0.25, 0.22, segs=12)
    for i in range(4):
        a = i * math.tau / 4.0 + 0.35
        add_cyl_between(
            bm_timber,
            Vector((-math.cos(a) * 0.18, -math.sin(a) * 0.18, cone_top_z - 0.12)),
            Vector((math.cos(a) * 0.56, math.sin(a) * 0.56, cone_top_z + 0.88)),
            0.055, 0.042, segs=7,
        )

    # Rear angled flagpole with wavy TeamAccent pennant
    fp_base = Vector((0.88, 1.32, 3.05))
    fp_top = Vector((1.38, 1.92, 4.18))
    add_cyl_between(bm_timber, fp_base, fp_top, 0.048, 0.038, segs=8)
    add_wavy_pennant(bm_team, fp_top - Vector((0, 0, 0.14)), length=0.92, height=0.40, dir_vec=Vector((1.0, 0.15, 0.0)))

    objs = [
        link_obj("Stone", bm_stone, mats["stone"], uv_scale=0.55, smooth=True),
        link_obj("Wattle", bm_wattle, mats["wattle"], uv_scale=0.72),
        link_obj("Plaster", bm_plaster, mats["plaster"], uv_scale=0.55, smooth=True),
        link_obj("Timber", bm_timber, mats["timber"], uv_scale=0.55),
        link_obj("Thatch", bm_thatch, mats["thatch"], uv_scale=0.52),
        link_obj("Leather", bm_leather, mats["leather"], uv_scale=0.85, smooth=True),
        link_obj("Rope", bm_rope, mats["rope"], uv_scale=1.2),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=0.8),
        link_obj("Interior", bm_int, mats["interior"], uv_scale=1.0),
    ]
    return finalize_and_export("age1_round_hut", objs)


# ---------------------------------------------------------------------------
# 2) POLISHED MUSE EMBER 1.1: LONGHOUSE (~4.8 x 7.0 x 4.9 m, -0.75 m skirt)
# ---------------------------------------------------------------------------
def build_longhouse() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(702)
    W, L = 4.6, 6.8
    hw, hl = W * 0.5, L * 0.5
    skirt_z = -0.75
    plinth_h = 0.42
    eave_z = 2.46
    ridge_z = 4.42
    door_w, door_h = 1.20, 2.12
    door_x = -0.68

    bm_stone = bmesh.new()
    bm_timber = bmesh.new()
    bm_bark = bmesh.new()
    bm_thatch = bmesh.new()
    bm_team = bmesh.new()
    bm_metal = bmesh.new()
    bm_int = bmesh.new()

    # Subterranean stone foundation skirt + perimeter cobblestones
    add_box(bm_stone, (W + 0.36, L + 0.36, plinth_h - skirt_z), (0.0, 0.0, (plinth_h + skirt_z) * 0.5))
    for side_x in (-hw - 0.14, hw + 0.14):
        for i in range(13):
            yy = -hl + (i + 0.5) * (L / 13.0)
            add_stone(bm_stone, (side_x + rng.uniform(-0.04, 0.04), yy, rng.uniform(0.16, 0.25)),
                      (rng.uniform(0.18, 0.24), rng.uniform(0.24, 0.31), rng.uniform(0.19, 0.24)), rng)
    for side_y in (-hl - 0.14, hl + 0.14):
        for i in range(9):
            xx = -hw + (i + 0.5) * (W / 9.0)
            if side_y < 0 and abs(xx - door_x) < door_w * 0.62:
                continue
            add_stone(bm_stone, (xx, side_y + rng.uniform(-0.04, 0.04), rng.uniform(0.16, 0.25)),
                      (rng.uniform(0.24, 0.31), rng.uniform(0.18, 0.24), rng.uniform(0.19, 0.24)), rng)

    # Flush watertight timber plank shell + triangular gable walls (fixes all Muse corner/gable gaps)
    add_box(bm_timber, (W - 0.04, L - 0.04, eave_z - plinth_h + 0.08), (0.0, 0.0, (eave_z + plinth_h) * 0.5))
    g_half = hw - 0.02
    for gy in (-hl + 0.03, hl - 0.03):
        thick = 0.20 if gy < 0 else -0.20
        v0 = bm_timber.verts.new((-g_half, gy, eave_z - 0.02))
        v1 = bm_timber.verts.new((g_half, gy, eave_z - 0.02))
        v2 = bm_timber.verts.new((0.0, gy, ridge_z - 0.02))
        v3 = bm_timber.verts.new((-g_half, gy + thick, eave_z - 0.02))
        v4 = bm_timber.verts.new((g_half, gy + thick, eave_z - 0.02))
        v5 = bm_timber.verts.new((0.0, gy + thick, ridge_z - 0.02))
        bm_timber.faces.new((v0, v1, v2))
        bm_timber.faces.new((v5, v4, v3))
        bm_timber.faces.new((v0, v3, v4, v1))
        bm_timber.faces.new((v1, v4, v5, v2))
        bm_timber.faces.new((v2, v5, v3, v0))

    # Corner & side framing posts + eaves tie beams
    for px in (-hw, hw):
        for py in (-hl, -hl * 0.34, hl * 0.34, hl):
            add_box(bm_bark, (0.24, 0.24, eave_z - plinth_h + 0.24), (px, py, (eave_z + plinth_h) * 0.5), bevel=0.015)
        add_box(bm_bark, (0.22, L + 0.30, 0.18), (px, 0.0, eave_z), bevel=0.012)
    for py in (-hl, hl):
        add_box(bm_bark, (W + 0.30, 0.22, 0.18), (0.0, py, eave_z), bevel=0.012)
        add_box(bm_team, (0.26, 0.26, 0.24), (-hw, py, eave_z), bevel=0.012)
        add_box(bm_team, (0.26, 0.26, 0.24), (hw, py, eave_z), bevel=0.012)
        # Diagonal gable braces
        add_cyl_between(bm_bark, Vector((-hw * 0.72, py + (-0.06 if py < 0 else 0.06), eave_z)), Vector((0.0, py + (-0.06 if py < 0 else 0.06), ridge_z - 0.22)), 0.09, 0.085, segs=6)
        add_cyl_between(bm_bark, Vector((hw * 0.72, py + (-0.06 if py < 0 else 0.06), eave_z)), Vector((0.0, py + (-0.06 if py < 0 else 0.06), ridge_z - 0.22)), 0.09, 0.085, segs=6)

    # Front doorway (-Y) with TeamAccent frame, dark recess & visible interior wooden loft ladder
    add_box(bm_int, (door_w - 0.08, 0.26, door_h - 0.08), (door_x, -hl - 0.03, door_h * 0.5 + 0.02))
    add_box(bm_stone, (door_w + 0.36, 0.44, 0.14), (door_x, -hl - 0.14, 0.05), bevel=0.015)
    add_box(bm_team, (0.16, 0.24, door_h), (door_x - door_w * 0.5 - 0.02, -hl - 0.08, door_h * 0.5 + 0.02), bevel=0.012)
    add_box(bm_team, (0.16, 0.24, door_h), (door_x + door_w * 0.5 + 0.02, -hl - 0.08, door_h * 0.5 + 0.02), bevel=0.012)
    add_box(bm_team, (door_w + 0.34, 0.26, 0.18), (door_x, -hl - 0.10, door_h + 0.04), bevel=0.012)
    # Interior wooden loft ladder leaning just inside doorway (Muse Longhouse signature detail)
    for lx in (door_x - 0.24, door_x + 0.24):
        add_cyl_between(bm_timber, Vector((lx, -hl - 0.06, 0.06)), Vector((lx, -hl + 0.04, 1.98)), 0.038, 0.034, segs=6)
    for rz in (0.42, 0.80, 1.18, 1.56):
        t = (rz - 0.06) / (1.98 - 0.06)
        ly = -hl - 0.06 + t * 0.10
        add_cyl_between(bm_timber, Vector((door_x - 0.24, ly, rz)), Vector((door_x + 0.24, ly, rz)), 0.026, 0.026, segs=6)

    # Iconic circular gable TeamAccent war shield with aged metal rim & central boss
    sh_c = Vector((0.0, -hl - 0.15, 3.16))
    add_cyl_between(bm_team, sh_c + Vector((0, 0.04, 0)), sh_c + Vector((0, -0.05, 0)), 0.68, 0.68, segs=22)
    add_rope_ring(bm_metal, sh_c + Vector((0, -0.05, 0)), Vector((0, -1, 0)), 0.68, 0.055, segs=22)
    add_box(bm_metal, (0.06, 0.04, 1.24), sh_c + Vector((0, -0.06, 0)))
    add_stone(bm_metal, (sh_c.x, sh_c.y - 0.09, sh_c.z), (0.18, 0.10, 0.18), rng, subdivisions=2)

    # Front hanging TeamAccent banner beside door
    b_top = Vector((0.88, -hl - 0.16, 2.02))
    add_cyl_between(bm_bark, b_top + Vector((-0.34, 0, 0)), b_top + Vector((0.34, 0, 0)), 0.035, 0.035, segs=7)
    add_notched_banner(bm_team, b_top - Vector((0, 0, 0.02)), width=0.58, length=1.02, normal_dir=Vector((0, -1, 0)))

    # Rear shuttered loft window (+Y gable)
    win_c = Vector((0.68, hl + 0.03, 2.94))
    add_box(bm_int, (0.76, 0.16, 0.72), win_c)
    add_box(bm_bark, (0.94, 0.22, 0.12), win_c + Vector((0, 0, -0.38)), bevel=0.01)
    add_box(bm_bark, (0.94, 0.22, 0.12), win_c + Vector((0, 0, 0.38)), bevel=0.01)
    add_box(bm_bark, (0.12, 0.20, 0.78), win_c + Vector((-0.40, 0, 0)), bevel=0.01)
    add_box(bm_bark, (0.12, 0.20, 0.78), win_c + Vector((0.40, 0, 0)), bevel=0.01)
    # Hinged open shutter awning
    add_box(bm_timber, (0.82, 0.56, 0.07), win_c + Vector((0, 0.28, 0.42)), rot=(0.35, 0, 0), bevel=0.008)

    # 5-tier shaggy thatch roof + 6 pairs of crossed ridge poles (zero black caps)
    add_pitched_thatch_roof(bm_thatch, bm_bark, hw + 0.64, hl + 0.52, eave_z, ridge_z, n_tiers=5, pole_count=6, rng=rng)

    # Rear flagpole & wavy TeamAccent swallowtail pennant
    fp_base = Vector((-0.26, hl - 0.10, ridge_z + 0.08))
    fp_top = Vector((-0.26, hl - 0.10, ridge_z + 1.56))
    add_cyl_between(bm_bark, fp_base, fp_top, 0.052, 0.042, segs=8)
    add_wavy_pennant(bm_team, fp_top - Vector((0, 0, 0.16)), length=0.98, height=0.44, dir_vec=Vector((1.0, 0.12, 0.0)))

    objs = [
        link_obj("Stone", bm_stone, mats["stone"], uv_scale=0.55, smooth=True),
        link_obj("Timber", bm_timber, mats["timber"], uv_scale=0.55),
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=0.55),
        link_obj("Thatch", bm_thatch, mats["thatch"], uv_scale=0.52),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=0.8),
        link_obj("AgedMetal", bm_metal, mats["metal"], uv_scale=1.0, smooth=True),
        link_obj("Interior", bm_int, mats["interior"], uv_scale=1.0),
    ]
    return finalize_and_export("age1_longhouse", objs)


# ---------------------------------------------------------------------------
# 3) MEDIUM COTTAGE
# ---------------------------------------------------------------------------
def build_medium_cottage() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(101)
    W, L = 4.2, 5.2
    hw, hl = W * 0.5, L * 0.5
    eave_z, ridge_z, skirt_z, plinth_h = 2.48, 4.28, -0.75, 0.42
    door_w, door_h, door_x = 1.15, 2.10, 0.55

    bm_stone, bm_timber, bm_wattle = bmesh.new(), bmesh.new(), bmesh.new()
    bm_thatch, bm_team, bm_int = bmesh.new(), bmesh.new(), bmesh.new()

    add_box(bm_stone, (W + 0.36, L + 0.36, plinth_h - skirt_z), (0.0, 0.0, (plinth_h + skirt_z) * 0.5))
    for side_x in (-hw - 0.14, hw + 0.14):
        for i in range(11):
            add_stone(bm_stone, (side_x + rng.uniform(-0.04, 0.04), -hl + (i + 0.5) * (L / 11.0), rng.uniform(0.14, 0.24)),
                      (rng.uniform(0.18, 0.24), rng.uniform(0.24, 0.31), rng.uniform(0.18, 0.24)), rng)
    for side_y in (-hl - 0.14, hl + 0.14):
        for i in range(9):
            xx = -hw + (i + 0.5) * (W / 9.0)
            if side_y < 0 and abs(xx - door_x) < door_w * 0.62:
                continue
            add_stone(bm_stone, (xx, side_y + rng.uniform(-0.04, 0.04), rng.uniform(0.14, 0.24)),
                      (rng.uniform(0.24, 0.31), rng.uniform(0.18, 0.24), rng.uniform(0.18, 0.24)), rng)

    add_box(bm_wattle, (W - 0.06, L - 0.06, eave_z - plinth_h + 0.10), (0.0, 0.0, (eave_z + plinth_h) * 0.5))
    g_half = hw - 0.03
    for gy in (-hl + 0.04, hl - 0.04):
        thick = 0.18 if gy < 0 else -0.18
        v0 = bm_wattle.verts.new((-g_half, gy, eave_z - 0.02))
        v1 = bm_wattle.verts.new((g_half, gy, eave_z - 0.02))
        v2 = bm_wattle.verts.new((0.0, gy, ridge_z - 0.04))
        v3 = bm_wattle.verts.new((-g_half, gy + thick, eave_z - 0.02))
        v4 = bm_wattle.verts.new((g_half, gy + thick, eave_z - 0.02))
        v5 = bm_wattle.verts.new((0.0, gy + thick, ridge_z - 0.04))
        bm_wattle.faces.new((v0, v1, v2))
        bm_wattle.faces.new((v5, v4, v3))
        bm_wattle.faces.new((v0, v3, v4, v1))
        bm_wattle.faces.new((v1, v4, v5, v2))
        bm_wattle.faces.new((v2, v5, v3, v0))

    for px in (-hw, hw):
        for py in (-hl, -hl * 0.33, hl * 0.33, hl):
            add_box(bm_timber, (0.23, 0.23, eave_z - plinth_h + 0.24), (px, py, (eave_z + plinth_h) * 0.5), bevel=0.015)
    for py in (-hl, hl):
        add_box(bm_timber, (0.19, 0.19, eave_z - plinth_h + 0.18), (-hw * 0.35, py, (eave_z + plinth_h) * 0.5), bevel=0.012)
        add_box(bm_timber, (0.19, 0.19, eave_z - plinth_h + 0.18), (hw * 0.55 if py > 0 else door_x + door_w * 0.55, py, (eave_z + plinth_h) * 0.5), bevel=0.012)
    for hz in (plinth_h + 0.06, 1.38, eave_z):
        add_box(bm_timber, (W + 0.28, 0.20, 0.16), (0.0, -hl, hz), bevel=0.012)
        add_box(bm_timber, (W + 0.28, 0.20, 0.16), (0.0, hl, hz), bevel=0.012)
        add_box(bm_timber, (0.20, L + 0.28, 0.16), (-hw, 0.0, hz), bevel=0.012)
        add_box(bm_timber, (0.20, L + 0.28, 0.16), (hw, 0.0, hz), bevel=0.012)

    for py in (-hl - 0.04, hl + 0.04):
        add_cyl_between(bm_timber, Vector((0, py, eave_z)), Vector((0, py, ridge_z - 0.12)), 0.09, 0.085, segs=6)
        add_cyl_between(bm_timber, Vector((-hw * 0.65, py, eave_z)), Vector((0, py, ridge_z - 0.38)), 0.08, 0.08, segs=6)
        add_cyl_between(bm_timber, Vector((hw * 0.65, py, eave_z)), Vector((0, py, ridge_z - 0.38)), 0.08, 0.08, segs=6)
        add_cyl_between(bm_timber, Vector((-hw + 0.08, py, plinth_h + 0.12)), Vector((-hw * 0.35, py, 1.38)), 0.065, 0.065, segs=6)
        if py > 0:
            add_cyl_between(bm_timber, Vector((hw - 0.08, py, plinth_h + 0.12)), Vector((hw * 0.35, py, 1.38)), 0.065, 0.065, segs=6)
    for px in (-hw - 0.04, hw + 0.04):
        add_cyl_between(bm_timber, Vector((px, hl * 0.33, plinth_h + 0.12)), Vector((px, hl - 0.08, 1.38)), 0.06, 0.06, segs=6)
        add_cyl_between(bm_timber, Vector((px, hl - 0.08, plinth_h + 0.12)), Vector((px, hl * 0.33, 1.38)), 0.06, 0.06, segs=6)

    add_box(bm_int, (door_w - 0.08, 0.24, door_h - 0.08), (door_x, -hl - 0.04, 0.02 + door_h * 0.5))
    add_box(bm_stone, (door_w + 0.32, 0.42, 0.14), (door_x, -hl - 0.16, 0.05), bevel=0.015)
    add_box(bm_team, (0.16, 0.22, door_h), (door_x - door_w * 0.5 - 0.02, -hl - 0.08, 0.02 + door_h * 0.5), bevel=0.012)
    add_box(bm_team, (0.16, 0.22, door_h), (door_x + door_w * 0.5 + 0.02, -hl - 0.08, 0.02 + door_h * 0.5), bevel=0.012)
    add_box(bm_team, (door_w + 0.34, 0.26, 0.18), (door_x, -hl - 0.10, 0.02 + door_h + 0.04), bevel=0.012)
    b_top = Vector((-0.62, -hl - 0.16, 2.02))
    add_cyl_between(bm_timber, b_top + Vector((-0.34, 0, 0)), b_top + Vector((0.34, 0, 0)), 0.035, 0.035, segs=8)
    add_notched_banner(bm_team, b_top - Vector((0, 0, 0.02)), width=0.58, length=0.98, normal_dir=Vector((0, -1, 0)))

    def add_window(center: Vector, axis: str) -> None:
        if axis == "x":
            add_box(bm_int, (0.14, 0.72, 0.76), center)
            add_box(bm_timber, (0.20, 0.88, 0.12), center + Vector((0, 0, -0.40)), bevel=0.01)
            add_box(bm_timber, (0.20, 0.88, 0.12), center + Vector((0, 0, 0.40)), bevel=0.01)
            add_box(bm_timber, (0.18, 0.12, 0.82), center + Vector((0, -0.38, 0)), bevel=0.01)
            add_box(bm_timber, (0.18, 0.12, 0.82), center + Vector((0, 0.38, 0)), bevel=0.01)
            for by in (-0.18, 0.0, 0.18):
                add_cyl_between(bm_timber, center + Vector((-0.05, by, -0.36)), center + Vector((-0.05, by, 0.36)), 0.028, 0.028, segs=6)
        else:
            add_box(bm_int, (0.76, 0.14, 0.72), center)
            add_box(bm_timber, (0.92, 0.20, 0.12), center + Vector((0, 0, -0.38)), bevel=0.01)
            add_box(bm_timber, (0.92, 0.20, 0.12), center + Vector((0, 0, 0.38)), bevel=0.01)
            add_box(bm_timber, (0.12, 0.18, 0.78), center + Vector((-0.40, 0, 0)), bevel=0.01)
            add_box(bm_timber, (0.12, 0.18, 0.78), center + Vector((0.40, 0, 0)), bevel=0.01)
            for bx in (-0.18, 0.0, 0.18):
                add_cyl_between(bm_timber, center + Vector((bx, 0.05, -0.34)), center + Vector((bx, 0.05, 0.34)), 0.028, 0.028, segs=6)

    add_window(Vector((-hw - 0.02, -0.85, 1.82)), "x")
    add_window(Vector((-0.48, hl + 0.02, 1.82)), "y")

    add_pitched_thatch_roof(bm_thatch, bm_timber, hw + 0.62, hl + 0.52, eave_z, ridge_z, n_tiers=5, pole_count=5, rng=rng)
    fp_base = Vector((-0.26, hl - 0.08, ridge_z + 0.08))
    fp_top = Vector((-0.26, hl - 0.08, ridge_z + 1.48))
    add_cyl_between(bm_timber, fp_base, fp_top, 0.052, 0.042, segs=8)
    add_wavy_pennant(bm_team, fp_top - Vector((0, 0, 0.16)), length=0.92, height=0.40, dir_vec=Vector((1.0, 0.12, 0.0)))

    objs = [
        link_obj("Stone", bm_stone, mats["stone"], uv_scale=0.55),
        link_obj("Timber", bm_timber, mats["timber"], uv_scale=0.55),
        link_obj("Wattle", bm_wattle, mats["wattle"], uv_scale=0.72),
        link_obj("Thatch", bm_thatch, mats["thatch"], uv_scale=0.55),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=0.8),
        link_obj("Interior", bm_int, mats["interior"], uv_scale=1.0),
    ]
    return finalize_and_export("age1_medium_cottage", objs)


# ---------------------------------------------------------------------------
# 4) MARKET STALL
# ---------------------------------------------------------------------------
def build_market_stall() -> Path:
    reset_scene()
    mats = make_common_mats()
    bm_bark, bm_timber, bm_rope, bm_team = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    bm_wicker, bm_clay, bm_grain, bm_thatch = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()

    W, D = 3.55, 2.25
    hw, hd, front_h, ridge_z = W * 0.5, D * 0.5, 2.15, 3.05

    for sx in (-hw, hw):
        for sy in (-hd, hd):
            add_cyl_between(bm_bark, Vector((sx, sy, 0.0)), Vector((sx, sy, front_h + 0.25)), 0.088, 0.072, segs=8)
            add_rope_ring(bm_rope, Vector((sx, sy, front_h)), Vector((0, 0, 1)), 0.095, 0.024)
    add_cyl_between(bm_bark, Vector((-hw - 0.25, -hd, front_h)), Vector((hw + 0.25, -hd, front_h)), 0.068, 0.064, segs=8)
    add_cyl_between(bm_bark, Vector((-hw - 0.25, hd, front_h)), Vector((hw + 0.25, hd, front_h)), 0.068, 0.064, segs=8)
    for sx in (-hw, 0.0, hw):
        add_cyl_between(bm_bark, Vector((sx, -hd - 0.28, front_h - 0.08)), Vector((sx, 0.18, ridge_z + 0.20)), 0.062, 0.048, segs=8)
        add_cyl_between(bm_bark, Vector((sx, hd + 0.28, front_h - 0.08)), Vector((sx, -0.18, ridge_z + 0.20)), 0.062, 0.048, segs=8)
        add_rope_ring(bm_rope, Vector((sx, 0.0, ridge_z)), Vector((1, 0, 0)), 0.085, 0.024)
    add_cyl_between(bm_bark, Vector((-hw - 0.30, 0.0, ridge_z)), Vector((hw + 0.30, 0.0, ridge_z)), 0.064, 0.060, segs=8)
    for sx in (-hw, hw):
        inward = -1.0 if sx > 0 else 1.0
        for sy in (-hd, hd):
            add_cyl_between(bm_bark, Vector((sx, sy, 1.50)), Vector((sx + inward * 0.55, sy, front_h)), 0.048, 0.044, segs=7)

    nu, nv = 22, 14
    thick, aw_hw, aw_hd = 0.028, hw + 0.18, hd + 0.30
    top_v = [[None] * (nv + 1) for _ in range(nu + 1)]
    for iu in range(nu + 1):
        u = iu / nu
        xx = -aw_hw + u * (aw_hw * 2.0)
        sag_x = math.sin(u * math.pi) * 0.035
        fold = math.sin(u * math.pi * 7.0) * 0.018
        for iv in range(nv + 1):
            v = iv / nv
            yy = -aw_hd + v * (aw_hd * 2.0)
            dist_ridge = abs(yy) / aw_hd
            rafter_z = ridge_z + 0.14 - dist_ridge * (ridge_z - (front_h + 0.06))
            zz = rafter_z + 0.09 - sag_x + fold - math.sin(dist_ridge * math.pi) * 0.025
            if dist_ridge > 0.91:
                zz -= (dist_ridge - 0.91) * 1.6
            top_v[iu][iv] = bm_team.verts.new((xx, yy, zz))
    for iu in range(nu):
        for iv in range(nv):
            bm_team.faces.new((top_v[iu][iv], top_v[iu + 1][iv], top_v[iu + 1][iv + 1], top_v[iu][iv + 1]))

    br_top = Vector((hw + 0.22, -hd + 0.05, 1.82))
    add_cyl_between(bm_bark, Vector((hw, -hd + 0.05, 1.82)), br_top + Vector((0.30, 0, 0)), 0.032, 0.028, segs=6)
    add_notched_banner(bm_team, br_top + Vector((0.06, 0, -0.02)), width=0.42, length=0.82, normal_dir=Vector((0, -1, 0)))

    tbl_w, tbl_d, tbl_h = 2.75, 1.05, 0.92
    for pi in range(5):
        add_box(bm_timber, (tbl_w, 0.19, 0.06), (0.0, -tbl_d * 0.42 + pi * (tbl_d * 0.21), tbl_h), bevel=0.008)
    for lx in (-tbl_w * 0.44, tbl_w * 0.44):
        for ly in (-tbl_d * 0.40, tbl_d * 0.40):
            add_box(bm_timber, (0.10, 0.10, tbl_h - 0.03), (lx, ly, (tbl_h - 0.03) * 0.5), bevel=0.008)
        add_box(bm_timber, (0.08, tbl_d * 0.84, 0.08), (lx, 0.0, 0.30))
    add_box(bm_timber, (tbl_w * 0.90, 0.08, 0.09), (0.0, -tbl_d * 0.38, tbl_h - 0.10))
    add_box(bm_timber, (tbl_w * 0.90, 0.08, 0.09), (0.0, tbl_d * 0.38, tbl_h - 0.10))
    add_box(bm_timber, (tbl_w * 0.88, tbl_d * 0.72, 0.04), (0.0, 0.0, 0.34))

    def add_basket(pos: Vector, rad: float, h: float) -> None:
        add_lathe(bm_wicker, [(rad * 0.72, 0.0), (rad * 0.90, h * 0.45), (rad, h), (rad * 0.90, h), (rad * 0.72, 0.06)], pos=(pos.x, pos.y, pos.z), segs=16, cap_bottom=True)
        add_lathe(bm_grain, [(rad * 0.86, h * 0.78), (rad * 0.62, h * 1.06), (0.02, h * 1.18)], pos=(pos.x, pos.y, pos.z), segs=12, cap_top=True)

    add_basket(Vector((-0.90, -0.10, tbl_h + 0.03)), 0.24, 0.22)
    add_basket(Vector((-0.25, 0.15, tbl_h + 0.03)), 0.20, 0.18)
    add_basket(Vector((0.35, -0.12, tbl_h + 0.03)), 0.22, 0.20)
    add_basket(Vector((1.12, 0.62, 0.0)), 0.26, 0.32)
    add_basket(Vector((-1.32, -0.58, 0.0)), 0.25, 0.28)
    add_lathe(bm_clay, [(0.11, 0.0), (0.18, 0.16), (0.16, 0.28), (0.09, 0.36), (0.11, 0.40), (0.08, 0.40), (0.07, 0.34)], pos=(0.90, 0.12, tbl_h + 0.03), segs=16, cap_bottom=True)
    add_lathe(bm_clay, [(0.08, 0.0), (0.13, 0.12), (0.11, 0.22), (0.07, 0.28), (0.09, 0.31), (0.06, 0.31)], pos=(0.68, -0.22, tbl_h + 0.03), segs=14, cap_bottom=True)

    def add_crate(pos: Vector, size: tuple[float, float, float], yaw: float = 0.0) -> None:
        add_box(bm_timber, size, (pos.x, pos.y, pos.z + size[2] * 0.5), rot=(0, 0, yaw), bevel=0.012)
        for sz in (0.16, 0.50, 0.84):
            add_box(bm_bark, (size[0] + 0.04, size[1] + 0.04, 0.045), (pos.x, pos.y, pos.z + size[2] * sz), rot=(0, 0, yaw))

    add_crate(Vector((-0.38, 0.05, 0.0)), (0.58, 0.46, 0.28), yaw=0.12)
    add_crate(Vector((-1.52, 0.62, 0.0)), (0.52, 0.44, 0.38), yaw=-0.24)
    add_crate(Vector((1.56, 0.52, 0.0)), (0.50, 0.42, 0.36), yaw=0.22)

    b_bot = Vector((-hw - 0.16, -hd - 0.12, 0.04))
    add_cyl_between(bm_bark, b_bot + Vector((0, 0, 0.22)), Vector((-hw + 0.02, -hd + 0.02, 1.48)), 0.024, 0.020, segs=6)
    add_cyl_between(bm_thatch, b_bot, b_bot + Vector((0.03, 0.03, 0.36)), 0.13, 0.035, segs=10)
    add_rope_ring(bm_rope, b_bot + Vector((0.02, 0.02, 0.26)), Vector((0, 0, 1)), 0.062, 0.014)

    objs = [
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=0.8),
        link_obj("Timber", bm_timber, mats["timber"], uv_scale=0.8),
        link_obj("Rope", bm_rope, mats["rope"], uv_scale=1.5),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=0.8),
        link_obj("Wicker", bm_wicker, mats["wicker"], uv_scale=1.2),
        link_obj("Terracotta", bm_clay, mats["terracotta"], uv_scale=1.2),
        link_obj("Grain", bm_grain, mats["grain"], uv_scale=1.4),
        link_obj("Thatch", bm_thatch, mats["thatch"], uv_scale=1.2),
    ]
    return finalize_and_export("age1_market_stall", objs)


# ---------------------------------------------------------------------------
# 5) PALISADE WALL
# ---------------------------------------------------------------------------
def build_palisade_wall() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(303)
    bm_bark, bm_split, bm_timber, bm_rope, bm_team = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()

    n_logs, span, skirt_z = 16, 4.32, -0.75
    for i in range(n_logs):
        xx = -span * 0.5 + (i + 0.5) * (span / n_logs)
        rad = rng.uniform(0.125, 0.145)
        is_flag = (i == n_logs // 2)
        h_body = 3.55 if is_flag else rng.uniform(2.15, 2.45)
        tip_h = 0.25 if is_flag else rng.uniform(0.30, 0.40)
        yy = rng.uniform(-0.025, 0.025)
        add_cyl_between(bm_bark, Vector((xx, yy, skirt_z)), Vector((xx, yy, h_body)), rad, rad * 0.96, segs=9)
        if not is_flag:
            add_cyl_between(bm_split, Vector((xx, yy, h_body)), Vector((xx, yy, h_body + tip_h)), rad * 0.96, 0.028, segs=7)
        else:
            for rz in (2.68, 2.95, 3.22):
                add_cyl_between(bm_team, Vector((xx, yy, rz)), Vector((xx, yy, rz + 0.10)), rad * 1.06, rad * 1.06, segs=10)
            add_wavy_pennant(bm_team, Vector((xx, yy, 3.72)), length=1.18, height=0.52, dir_vec=Vector((1.0, 0.08, 0.0)))

    for rz in (0.72, 1.88):
        add_cyl_between(bm_timber, Vector((-span * 0.5 - 0.12, -0.17, rz)), Vector((span * 0.5 + 0.12, -0.17, rz)), 0.072, 0.070, segs=8)
        add_cyl_between(bm_timber, Vector((-span * 0.5 - 0.12, 0.17, rz)), Vector((span * 0.5 + 0.12, 0.17, rz)), 0.072, 0.070, segs=8)
        for i in range(0, n_logs, 2):
            xx = -span * 0.5 + (i + 0.5) * (span / n_logs)
            add_rope_ring(bm_rope, Vector((xx, -0.17, rz)), Vector((1, 0, 0)), 0.088, 0.018)
            add_rope_ring(bm_rope, Vector((xx, 0.17, rz)), Vector((1, 0, 0)), 0.088, 0.018)

    wk_z, wk_w = 1.52, span - 0.08
    for pi in range(5):
        add_box(bm_timber, (wk_w, 0.21, 0.08), (0.0, 0.28 + pi * 0.24, wk_z), bevel=0.01)
    post_xs = (-span * 0.44, -span * 0.14, span * 0.14, span * 0.44)
    for px in post_xs:
        add_box(bm_timber, (0.14, 0.14, wk_z - skirt_z - 0.04), (px, 1.18, (wk_z + skirt_z) * 0.5), bevel=0.01)
        add_box(bm_timber, (0.12, 1.08, 0.12), (px, 0.72, wk_z - 0.10), bevel=0.01)
        add_cyl_between(bm_timber, Vector((px, 1.18, wk_z - 0.72)), Vector((px, 0.22, wk_z - 0.12)), 0.052, 0.052, segs=6)
    add_box(bm_timber, (wk_w, 0.12, 0.12), (0.0, 1.18, wk_z - 0.10), bevel=0.01)
    for x0, x1 in ((post_xs[0], post_xs[1]), (post_xs[2], post_xs[3])):
        add_cyl_between(bm_timber, Vector((x0, 1.18, 0.10)), Vector((x1, 1.18, wk_z - 0.14)), 0.048, 0.048, segs=6)
        add_cyl_between(bm_timber, Vector((x1, 1.18, 0.10)), Vector((x0, 1.18, wk_z - 0.14)), 0.048, 0.048, segs=6)

    objs = [
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=0.65),
        link_obj("SplitWood", bm_split, mats["split_wood"], uv_scale=0.9),
        link_obj("Timber", bm_timber, mats["timber"], uv_scale=0.65),
        link_obj("Rope", bm_rope, mats["rope"], uv_scale=1.5),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=0.8),
    ]
    return finalize_and_export("age1_palisade_wall", objs)


# ---------------------------------------------------------------------------
# 6) CAMPFIRE
# ---------------------------------------------------------------------------
def build_campfire() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(404)
    bm_stone, bm_coal, bm_bark = bmesh.new(), bmesh.new(), bmesh.new()
    for i in range(15):
        a = i * math.tau / 15.0 + rng.uniform(-0.08, 0.08)
        r = 0.72 + rng.uniform(-0.06, 0.06)
        add_stone(bm_stone, (math.cos(a) * r, math.sin(a) * r, rng.uniform(0.06, 0.12)),
                  (rng.uniform(0.15, 0.22), rng.uniform(0.14, 0.20), rng.uniform(0.12, 0.18)), rng, subdivisions=2)
    add_lathe(bm_coal, [(0.66, -0.02), (0.58, 0.08), (0.34, 0.18), (0.04, 0.24)], pos=(0, 0, 0), segs=16, cap_bottom=True, cap_top=True)
    for i in range(6):
        a = i * math.tau / 6.0 + rng.uniform(-0.14, 0.14)
        add_cyl_between(bm_bark, Vector((math.cos(a) * 0.56, math.sin(a) * 0.56, 0.08)),
                        Vector((-math.cos(a) * 0.18, -math.sin(a) * 0.18, rng.uniform(0.46, 0.62))), 0.062, 0.048, segs=7)
    objs = [
        link_obj("Stone", bm_stone, mats["stone"], uv_scale=1.1, smooth=True),
        link_obj("Charcoal", bm_coal, mats["charcoal"], uv_scale=1.5),
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=1.1),
    ]
    return finalize_and_export("age1_campfire", objs)


# ---------------------------------------------------------------------------
# 7) DRYING RACK
# ---------------------------------------------------------------------------
def build_drying_rack() -> Path:
    reset_scene()
    mats = make_common_mats()
    bm_bark, bm_rope, bm_fish, bm_meat, bm_team = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    bar_z = 1.62
    for sx in (-0.95, 0.95):
        add_cyl_between(bm_bark, Vector((sx, -0.48, 0.0)), Vector((sx, 0.12, 1.88)), 0.048, 0.038, segs=7)
        add_cyl_between(bm_bark, Vector((sx, 0.48, 0.0)), Vector((sx, -0.12, 1.88)), 0.048, 0.038, segs=7)
        add_rope_ring(bm_rope, Vector((sx, 0.0, bar_z + 0.04)), Vector((1, 0, 0)), 0.072, 0.018)
    add_cyl_between(bm_bark, Vector((-1.15, 0.0, bar_z)), Vector((1.15, 0.0, bar_z)), 0.044, 0.042, segs=8)
    add_cyl_between(bm_rope, Vector((-0.52, 0, bar_z)), Vector((-0.52, 0, 1.32)), 0.012, 0.012, segs=5)
    add_lathe(bm_fish, [(0.02, 0.0), (0.09, 0.14), (0.11, 0.28), (0.07, 0.44), (0.02, 0.50)], pos=(-0.52, 0.0, 0.86), segs=10, cap_bottom=True, cap_top=True)
    add_box(bm_fish, (0.03, 0.16, 0.14), (-0.52, 0.0, 0.82))
    for mx, ml in ((-0.12, 0.52), (0.06, 0.62), (0.24, 0.48), (0.40, 0.56)):
        add_cyl_between(bm_rope, Vector((mx, 0, bar_z)), Vector((mx, 0, bar_z - 0.12)), 0.010, 0.010, segs=5)
        add_box(bm_meat, (0.085, 0.032, ml), (mx, 0.0, bar_z - 0.12 - ml * 0.5), bevel=0.008)
    cx = 0.66
    add_box(bm_team, (0.24, 0.14, 0.08), (cx, 0.0, bar_z + 0.02), bevel=0.015)
    add_notched_banner(bm_team, Vector((cx, -0.05, bar_z + 0.01)), width=0.22, length=0.58, normal_dir=Vector((0, -1, 0)))
    add_notched_banner(bm_team, Vector((cx, 0.05, bar_z + 0.01)), width=0.22, length=0.46, normal_dir=Vector((0, 1, 0)))
    objs = [
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=1.0),
        link_obj("Rope", bm_rope, mats["rope"], uv_scale=1.6),
        link_obj("DriedFish", bm_fish, mats["fish"], uv_scale=1.8),
        link_obj("DriedMeat", bm_meat, mats["meat"], uv_scale=1.6),
        link_obj("TeamAccent", bm_team, mats["team"], uv_scale=1.2),
    ]
    return finalize_and_export("age1_drying_rack", objs)


# ---------------------------------------------------------------------------
# 8) FIREWOOD PILE
# ---------------------------------------------------------------------------
def build_firewood_pile() -> Path:
    reset_scene()
    mats = make_common_mats()
    rng = random.Random(606)
    bm_bark, bm_split = bmesh.new(), bmesh.new()

    def add_split_log(pos: Vector, length: float, rad: float, rot: Euler) -> None:
        m = Matrix.Translation(pos) @ rot.to_matrix().to_4x4()
        half_l = length * 0.5
        arc_pts = [(0.0, 0.0)] + [(math.sin(-0.85 + k * (1.70 / 4.0)) * rad, math.cos(-0.85 + k * (1.70 / 4.0)) * rad) for k in range(5)]
        f_verts = [bm_split.verts.new(m @ Vector((x, -half_l, z))) for x, z in arc_pts]
        b_verts = [bm_split.verts.new(m @ Vector((x, half_l, z))) for x, z in arc_pts]
        bm_split.faces.new(f_verts)
        bm_split.faces.new(list(reversed(b_verts)))
        bm_split.faces.new((f_verts[0], b_verts[0], b_verts[1], f_verts[1]))
        bm_split.faces.new((f_verts[-1], b_verts[-1], b_verts[0], f_verts[0]))
        bark_f = [bm_bark.verts.new(m @ Vector((x, -half_l, z))) for x, z in arc_pts[1:]]
        bark_b = [bm_bark.verts.new(m @ Vector((x, half_l, z))) for x, z in arc_pts[1:]]
        for k in range(len(bark_f) - 1):
            bm_bark.faces.new((bark_f[k], bark_b[k], bark_b[k + 1], bark_f[k + 1]))

    for row in range(6):
        count = 6 - row
        x_start = -(count - 1) * 0.225 * 0.5
        zz = row * 0.145 + 0.02
        for c in range(count):
            roll = rng.uniform(-0.35, 0.35) + (math.pi if (c + row) % 3 == 0 else 0.0)
            add_split_log(Vector((x_start + c * 0.225 + rng.uniform(-0.018, 0.018), rng.uniform(-0.07, 0.07), zz + (0.12 if abs(roll) > 1.5 else 0.0))),
                          rng.uniform(0.76, 0.90), rng.uniform(0.115, 0.135), Euler((rng.uniform(-0.03, 0.03), roll, rng.uniform(-0.05, 0.05))))
    add_split_log(Vector((-0.88, -0.18, 0.06)), 0.72, 0.12, Euler((0.0, 0.15, 0.55)))
    add_split_log(Vector((-0.82, 0.12, 0.18)), 0.68, 0.11, Euler((0.12, -0.25, 0.42)))
    objs = [
        link_obj("Bark", bm_bark, mats["bark"], uv_scale=1.1),
        link_obj("SplitWood", bm_split, mats["split_wood"], uv_scale=1.2),
    ]
    return finalize_and_export("age1_firewood_pile", objs)


# ---------------------------------------------------------------------------
# 9) CLAY POTS
# ---------------------------------------------------------------------------
def build_clay_pots() -> Path:
    reset_scene()
    mats = make_common_mats()
    bm_clay, bm_int = bmesh.new(), bmesh.new()

    def add_pot(pos: tuple[float, float, float], h: float, r_max: float, with_handles: bool = True) -> None:
        ox, oy, oz = pos
        prof = [
            (r_max * 0.52, 0.0), (r_max * 0.88, h * 0.28), (r_max, h * 0.54),
            (r_max * 0.84, h * 0.76), (r_max * 0.48, h * 0.88), (r_max * 0.62, h * 0.96),
            (r_max * 0.58, h), (r_max * 0.44, h * 0.98), (r_max * 0.42, h * 0.84),
        ]
        add_lathe(bm_clay, prof, pos=pos, segs=22, cap_bottom=True, cap_top=False)
        add_lathe(bm_int, [(r_max * 0.41, h * 0.84), (0.01, h * 0.83)], pos=pos, segs=16, cap_top=True)
        if with_handles:
            for side in (-1.0, 1.0):
                p_top = Vector((ox + side * r_max * 0.50, oy, oz + h * 0.86))
                p_mid = Vector((ox + side * r_max * 0.94, oy, oz + h * 0.74))
                p_bot = Vector((ox + side * r_max * 0.88, oy, oz + h * 0.58))
                add_cyl_between(bm_clay, p_top, p_mid, r_max * 0.09, r_max * 0.085, segs=7)
                add_cyl_between(bm_clay, p_mid, p_bot, r_max * 0.085, r_max * 0.09, segs=7)

    add_pot((0.12, 0.14, 0.0), h=0.68, r_max=0.25, with_handles=True)
    add_pot((-0.34, 0.06, 0.0), h=0.50, r_max=0.19, with_handles=True)
    add_pot((0.40, -0.22, 0.0), h=0.40, r_max=0.18, with_handles=True)
    add_pot((-0.06, -0.28, 0.0), h=0.29, r_max=0.13, with_handles=False)
    objs = [
        link_obj("Terracotta", bm_clay, mats["terracotta"], uv_scale=1.4, smooth=True),
        link_obj("Interior", bm_int, mats["interior"], uv_scale=1.0),
    ]
    return finalize_and_export("age1_clay_pots", objs)


def build_doghouse() -> Path:
    """A small open-front cottage, with a red sleeping mat and paw crest."""
    reset_scene()
    mats = make_common_mats()
    mesh = {k: bmesh.new() for k in ("timber", "thatch", "team", "wattle", "stone", "interior")}
    wood, red = mesh["timber"], mesh["team"]
    add_pitched_thatch_roof(mesh["thatch"], wood, 2.35, 2.5, 2.6, 4.28, 4, 5, random.Random(71))
    for bm in (mesh["thatch"], wood):
        bmesh.ops.scale(bm, vec=Vector((0.30,)*3), verts=list(bm.verts))
    add_box(mesh["stone"], (1.22, 1.42, .22), (0, 0, -.045), bevel=.03)
    add_box(red, (.84, 1.16, .07), (0, -.08, .09), bevel=.03)
    add_box(mesh["interior"], (1.06, .08, .8), (0, .58, .44))
    for side in (-1, 1):
        add_box(mesh["wattle"], (.08, 1.2, .75), (.51*side, 0, .42))
        add_box(mesh["wattle"], (.21, .08, .75), (.43*side, -.59, .42))
        for x in (.52, .32):
            add_box(wood, (.085, .105, .82), (x*side, -.635, .46), bevel=.009)
        for y in (-.62, .62):
            add_box(wood, (.09, .09, .81), (.52*side, y, .45), bevel=.009)
        for z in (.12, .66):
            add_box(wood, (.1, 1.25, .09), (.53*side, 0, z), bevel=.009)
        add_box(red, (.11, 1.2, .11), (.51*side, 0, .49))
        add_box(wood, (.94, .08, .09), (.325*side, -.82, .976), (0, side*.70, 0), .01)
    for y in (-.61, .61):
        for i in range(6):
            add_box(wood, (1.14 - i*.18, .09, .092), (0, y, .80+i*.088), bevel=.006)
    add_box(red, (.95, .085, .18), (0, -.703, .855), bevel=.012)
    for x, z, r in [(0, 1.069, .058), (-.079, 1.118, .026), (0, 1.154, .029), (.079, 1.118, .026)]:
        add_cyl_between(red, Vector((x,-.65,z)), Vector((x,-.69,z)), r, segs=14)
    objs = [link_obj(k, bm, mats[k], uv_scale=1.7) for k, bm in mesh.items()]
    bpy.ops.object.text_add(location=(0, -.75, .85), rotation=(math.pi/2, 0, 0))
    text = bpy.context.object
    text.data.body = "C H U B S"
    text.data.align_x = text.data.align_y = "CENTER"
    text.data.size = .16
    text.data.extrude = .004
    bpy.ops.object.convert(target="MESH")
    text.data.materials.append(make_pbr_mat("Ivory", "plaster"))
    apply_box_uv(text)
    return finalize_and_export("age1_doghouse", objs + [text])


def main() -> None:
    for fn in (
        build_doghouse,
        build_round_hut,
        build_longhouse,
        build_medium_cottage,
        build_market_stall,
        build_palisade_wall,
        build_campfire,
        build_drying_rack,
        build_firewood_pile,
        build_clay_pots,
    ):
        fn()
    print("All 10 Age 1 village .glb models exported successfully.")


if __name__ == "__main__":
    main()
