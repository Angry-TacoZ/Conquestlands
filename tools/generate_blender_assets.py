"""Generate Conquestlands 3D assets in Blender 5.2.3 LTS with PBR normal maps.

Pass -- --wildlife-only to rebuild the deer and rabbit GLBs and wildlife.blend,
or -- --sickle-only to rebuild the Stone Sickle GLB.

Outputs:
- game/assets/models/*.glb (glTF Binary files)
- art/blender/conquestlands_assets.blend
- art/blender/previews/player_and_tools_closeup.png
- art/blender/previews/animals_and_trees_closeup.png
- art/blender/previews/asset_showcase.png
"""

import math
import sys
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler


ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from mining_boulders import build_boulder

TEX_DIR = ROOT / "game" / "assets" / "textures"
MODEL_DIR = ROOT / "game" / "assets" / "models"
BLEND_PATH = ROOT / "art" / "blender" / "conquestlands_assets.blend"
PREVIEW_PATH = ROOT / "art" / "blender" / "previews" / "asset_showcase.png"
CLOSEUP_PATH = ROOT / "art" / "blender" / "previews" / "player_and_tools_closeup.png"
ANIMALS_CLOSEUP_PATH = ROOT / "art" / "blender" / "previews" / "animals_and_trees_closeup.png"


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_textured_material(
    name: str,
    tex_filename: str | None = None,
    tint: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
    metallic: float = 0.0,
    roughness: float = 0.75,
    normal_strength: float = 0.85,
    emission_color: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    if tex_filename:
        tex_path = TEX_DIR / tex_filename
        if tex_path.exists():
            img = bpy.data.images.load(str(tex_path), check_existing=True)
            tex_node = nodes.new("ShaderNodeTexImage")
            tex_node.image = img
            tex_node.location = (-420, 260)
            if tint != (1.0, 1.0, 1.0, 1.0):
                mix = nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                mix.inputs[7].default_value = tint
                mix.location = (-160, 260)
                links.new(tex_node.outputs["Color"], mix.inputs[6])
                links.new(mix.outputs[2], bsdf.inputs["Base Color"])
            else:
                links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])

            nrm_path = TEX_DIR / f"{Path(tex_filename).stem}_normal.png"
            if nrm_path.exists():
                nrm_img = bpy.data.images.load(str(nrm_path), check_existing=True)
                nrm_img.colorspace_settings.name = "Non-Color"
                nrm_tex = nodes.new("ShaderNodeTexImage")
                nrm_tex.image = nrm_img
                nrm_tex.location = (-440, -80)
                nrm_map = nodes.new("ShaderNodeNormalMap")
                nrm_map.inputs["Strength"].default_value = normal_strength
                nrm_map.location = (-180, -80)
                links.new(nrm_tex.outputs["Color"], nrm_map.inputs["Color"])
                links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
        else:
            bsdf.inputs["Base Color"].default_value = tint
    else:
        bsdf.inputs["Base Color"].default_value = tint

    if emission_color and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def smart_uv_object(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


def create_mesh_part(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material,
    location=(0.0, 0.0, 0.0),
    rotation=(0.0, 0.0, 0.0),
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    obj.data.materials.append(mat)
    if len(obj.data.uv_layers) == 0:
        smart_uv_object(obj)
    return obj


def bm_box(sx: float, sy: float, sz: float, center_z: float = 0.0) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if center_z != 0.0:
        bmesh.ops.translate(bm, vec=(0.0, 0.0, center_z), verts=bm.verts)
    return bm


def bm_beveled_box(sx: float, sy: float, sz: float, bevel_amt: float = 0.02, center_z: float = 0.0) -> bmesh.types.BMesh:
    bm = bm_box(sx, sy, sz, 0.0)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel_amt, segments=1, affect="EDGES")
    if center_z != 0.0:
        bmesh.ops.translate(bm, vec=(0.0, 0.0, center_z), verts=bm.verts)
    return bm


def bm_cylinder(r_bottom: float, r_top: float, height: float, segs: int = 10, center_z: float = 0.0) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r_bottom,
        radius2=r_top,
        depth=height,
    )
    if center_z != 0.0:
        bmesh.ops.translate(bm, vec=(0.0, 0.0, center_z), verts=bm.verts)
    return bm


def bm_icosphere(radius: float, subdivisions: int = 1, scale=(1.0, 1.0, 1.0), seed_jitter: float = 0.0, seed: int = 1) -> bmesh.types.BMesh:
    import random
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    if seed_jitter > 0.0:
        rng = random.Random(seed)
        for v in bm.verts:
            f = 1.0 + rng.uniform(-seed_jitter, seed_jitter)
            v.co *= f
    return bm


def bm_axe_wedge(length_y: float = 0.16, height_z: float = 0.095, spine_x: float = 0.036, edge_x: float = 0.004) -> bmesh.types.BMesh:
    """Chiseled wedge axe head extending along +Y with sharp bevel edge."""
    bm = bmesh.new()
    y0, y1, y2 = -0.02, length_y * 0.55, length_y
    hx0, hx1, hx2 = spine_x * 0.5, spine_x * 0.42, edge_x * 0.5
    hz0, hz1, hz2 = height_z * 0.34, height_z * 0.48, height_z * 0.52

    rings = [
        [(-hx0, y0, -hz0), (hx0, y0, -hz0), (hx0, y0, hz0), (-hx0, y0, hz0)],
        [(-hx1, y1, -hz1), (hx1, y1, -hz1), (hx1, y1, hz1), (-hx1, y1, hz1)],
        [(-hx2, y2, -hz2), (hx2, y2, -hz2), (hx2, y2, hz2), (-hx2, y2, hz2)],
    ]
    v_rings = [[bm.verts.new(p) for p in r] for r in rings]
    for i in range(len(v_rings) - 1):
        r0, r1 = v_rings[i], v_rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new([r0[j], r0[jn], r1[jn], r1[j]])
    bm.faces.new(list(reversed(v_rings[0])))
    bm.faces.new(v_rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_leaf_spearhead(length_y: float = 0.28, half_w: float = 0.044, thickness: float = 0.014) -> bmesh.types.BMesh:
    """Diamond cross-section leaf spearhead pointing along +Y."""
    bm = bmesh.new()
    v_base = [
        bm.verts.new((0.0, 0.0, thickness)),
        bm.verts.new((half_w * 0.35, 0.0, 0.0)),
        bm.verts.new((0.0, 0.0, -thickness)),
        bm.verts.new((-half_w * 0.35, 0.0, 0.0)),
    ]
    v_mid = [
        bm.verts.new((0.0, length_y * 0.35, thickness * 1.1)),
        bm.verts.new((half_w, length_y * 0.35, 0.0)),
        bm.verts.new((0.0, length_y * 0.35, -thickness * 1.1)),
        bm.verts.new((-half_w, length_y * 0.35, 0.0)),
    ]
    v_tip = bm.verts.new((0.0, length_y, 0.0))
    for j in range(4):
        jn = (j + 1) % 4
        bm.faces.new([v_base[j], v_base[jn], v_mid[jn], v_mid[j]])
        bm.faces.new([v_mid[j], v_mid[jn], v_tip])
    bm.faces.new(list(reversed(v_base)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_pick_head() -> bmesh.types.BMesh:
    """Continuous curved bronze pickaxe head (rear adze -> socket -> curved forward spike along +Y)."""
    bm = bmesh.new()
    # Profile from rear adze (-Y) through center socket to forward spike tip (+Y): (y, z, half_w_x, half_h_z)
    profile = [
        (-0.085, 0.012, 0.022, 0.005),
        (-0.045, 0.006, 0.024, 0.018),
        (0.000,  0.000, 0.027, 0.027),
        (0.065,  0.006, 0.022, 0.022),
        (0.135, -0.004, 0.014, 0.015),
        (0.205, -0.026, 0.007, 0.008),
        (0.255, -0.052, 0.002, 0.002),
    ]
    rings = []
    for py, pz, hx, hz in profile:
        rings.append([
            bm.verts.new((-hx, py, pz - hz)),
            bm.verts.new((hx, py, pz - hz)),
            bm.verts.new((hx, py, pz + hz)),
            bm.verts.new((-hx, py, pz + hz)),
        ])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new([r0[j], r0[jn], r1[jn], r1[j]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_recurve_bow(half_h: float = 0.54) -> bmesh.types.BMesh:
    """Continuous smooth lofted recurve bow mesh (zero segment gaps)."""
    bm = bmesh.new()
    # Profile points from bottom tip (-half_h) to top tip (+half_h): (y_forward, z_up, width_x, depth_y)
    profile = [
        (-0.075, -0.54, 0.011, 0.014),
        (-0.055, -0.46, 0.015, 0.018),
        (-0.005, -0.35, 0.020, 0.022),
        (0.032, -0.22, 0.025, 0.026),
        (0.050, -0.10, 0.030, 0.034),
        (0.055, 0.00, 0.032, 0.038),
        (0.050, 0.10, 0.030, 0.034),
        (0.032, 0.22, 0.025, 0.026),
        (-0.005, 0.35, 0.020, 0.022),
        (-0.055, 0.46, 0.015, 0.018),
        (-0.075, 0.54, 0.011, 0.014),
    ]
    rings = []
    for py, pz, wx, dy in profile:
        hx, hy = wx * 0.5, dy * 0.5
        rings.append([
            bm.verts.new((-hx, py - hy, pz)),
            bm.verts.new((hx, py - hy, pz)),
            bm.verts.new((hx, py + hy, pz)),
            bm.verts.new((-hx, py + hy, pz)),
        ])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new([r0[j], r0[jn], r1[jn], r1[j]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_curved_blade(
    w: float = 0.055,
    h: float = 0.36,
    curve_y: float = 0.06,
    segs: int = 5,
    swell: bool = False,
) -> bmesh.types.BMesh:
    """Smooth-shaded V-creased tapered curved blade (+Z) with explicit UV layer (u=0/0.5/1, v=t)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    rows = []
    for i in range(segs + 1):
        t = i / segs
        z = t * h
        y = (t * t) * curve_y
        if swell:
            # Fern frond silhouette: narrow stem base, fuller mid-frond, sharp tapered tip
            prof = math.sin(min(1.0, t * 0.92 + 0.08) * math.pi) * (1.0 - t * 0.35) + (1.0 - t) * 0.14
            hw = w * 0.5 * max(0.06, prof)
        else:
            hw = w * 0.5 * (1.0 - (t ** 1.25) * 0.94)
        crease = hw * 0.38
        v_l = bm.verts.new((-hw, y, z))
        v_m = bm.verts.new((0.0, y - crease, z))
        v_r = bm.verts.new((hw, y, z))
        rows.append((t, v_l, v_m, v_r))
    for i in range(segs):
        t0, l0, m0, r0 = rows[i]
        t1, l1, m1, r1 = rows[i + 1]
        f_left = bm.faces.new([l0, m0, m1, l1])
        f_left.smooth = True
        for loop, uv in zip(f_left.loops, [(0.0, t0), (0.5, t0), (0.5, t1), (0.0, t1)]):
            loop[uv_layer].uv = uv
        f_right = bm.faces.new([m0, r0, r1, m1])
        f_right.smooth = True
        for loop, uv in zip(f_right.loops, [(0.5, t0), (1.0, t0), (1.0, t1), (0.5, t1)]):
            loop[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_cupped_blossom(petal_radius: float = 0.068, petals: int = 5) -> bmesh.types.BMesh:
    """Delicate cupped 5-petal wildflower blossom facing +Z (replaces flat hexagonal icosphere)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for i in range(petals):
        ang = (i / petals) * math.tau
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        r_in = petal_radius * 0.22
        r_mid = petal_radius * 0.62
        r_out = petal_radius * 1.02
        pw_mid = petal_radius * 0.34
        pw_out = petal_radius * 0.14
        z_in = 0.004
        z_mid = petal_radius * 0.20
        z_out = petal_radius * 0.30
        v0 = bm.verts.new((ca * r_in, sa * r_in, z_in))
        v1 = bm.verts.new((ca * r_mid + px * pw_mid, sa * r_mid + py * pw_mid, z_mid))
        v2 = bm.verts.new((ca * r_out + px * pw_out, sa * r_out + py * pw_out, z_out))
        v3 = bm.verts.new((ca * r_out - px * pw_out, sa * r_out - py * pw_out, z_out))
        v4 = bm.verts.new((ca * r_mid - px * pw_mid, sa * r_mid - py * pw_mid, z_mid))
        f1 = bm.faces.new([v0, v1, v2, v4])
        f1.smooth = True
        for loop, uv in zip(f1.loops, [(0.5, 0.0), (0.0, 0.6), (0.2, 1.0), (1.0, 0.6)]):
            loop[uv_layer].uv = uv
        f2 = bm.faces.new([v4, v2, v3])
        f2.smooth = True
        for loop, uv in zip(f2.loops, [(1.0, 0.6), (0.2, 1.0), (0.8, 1.0)]):
            loop[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def join_parts(parts: list[bpy.types.Object], final_name: str, origin_at_z0: bool = False) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = final_name
    obj.data.name = final_name
    bpy.ops.object.transform_apply(location=origin_at_z0, rotation=True, scale=True)
    if origin_at_z0:
        min_z = min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices:
            v.co.z -= min_z
    return obj


def join_parts_at_pivot(
    parts: list[bpy.types.Object],
    name: str,
    pivot: tuple[float, float, float],
) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    pv = Vector(pivot)
    for v in obj.data.vertices:
        v.co -= pv
    obj.location = pv
    return obj


def make_empty_root(name: str, location=(0.0, 0.0, 0.0)) -> bpy.types.Object:
    empty = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(empty)
    empty.location = location
    return empty


def attach_child(child: bpy.types.Object, parent: bpy.types.Object) -> None:
    bpy.context.view_layer.update()
    world_loc = child.matrix_world.translation.copy()
    parent_loc = parent.matrix_world.translation.copy()
    child.parent = parent
    child.location = world_loc - parent_loc
    bpy.context.view_layer.update()


def iter_hierarchy(obj: bpy.types.Object):
    yield obj
    for child in obj.children:
        yield from iter_hierarchy(child)


def set_hide_render_recursive(obj: bpy.types.Object, hidden: bool) -> None:
    for node in iter_hierarchy(obj):
        node.hide_render = hidden


def export_glb(obj: bpy.types.Object, filename: str) -> None:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    out_path = MODEL_DIR / filename
    bpy.ops.object.select_all(action="DESELECT")
    for node in iter_hierarchy(obj):
        node.select_set(True)
    bpy.context.view_layer.objects.active = obj
    saved_loc = obj.location.copy()
    obj.location = (0.0, 0.0, 0.0)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )
    obj.location = saved_loc


# ==============================================================================
# UPGRADED ASSET BUILDERS
# ==============================================================================

def build_player_character(mats: dict) -> bpy.types.Object:
    parts = []
    # Articulated boots & tapered legs (feet at z=0, facing +Y)
    for sx in (-0.13, 0.13):
        parts.append(create_mesh_part("sole", bm_beveled_box(0.14, 0.25, 0.05, 0.015, 0.025), mats["wood_bark"], (sx, 0.03, 0.0)))
        parts.append(create_mesh_part("boot_cuff", bm_cylinder(0.082, 0.095, 0.24, 10, 0.16), mats["wood_bark"], (sx, 0.0, 0.0)))
        parts.append(create_mesh_part("shin", bm_cylinder(0.075, 0.088, 0.26, 10, 0.38), mats["hide"], (sx, 0.0, 0.0)))
        parts.append(create_mesh_part("thigh", bm_cylinder(0.092, 0.108, 0.30, 10, 0.64), mats["hide"], (sx, 0.0, 0.0)))

    # Tunic skirt & tapered armored torso
    parts.append(create_mesh_part("tunic_skirt", bm_cylinder(0.24, 0.21, 0.22, 10, 0.78), mats["hide"]))
    parts.append(create_mesh_part("torso", bm_beveled_box(0.44, 0.26, 0.48, 0.04, 1.09), mats["hide"]))
    # Bronze waist belt + buckle + diagonal chest harness strap (centered at z=0 before rotation!)
    parts.append(create_mesh_part("belt", bm_beveled_box(0.47, 0.29, 0.09, 0.018, 0.87), mats["bronze"]))
    parts.append(create_mesh_part("buckle", bm_beveled_box(0.11, 0.05, 0.10, 0.01, 0.87), mats["bronze"], (0.0, 0.14, 0.0)))
    parts.append(create_mesh_part("pelvis", bm_beveled_box(0.36, 0.24, 0.20, 0.03, 0.82), mats["hide"]))
    parts.append(create_mesh_part("chest_strap", bm_beveled_box(0.07, 0.275, 0.50, 0.01, 0.0), mats["wood_bark"], (0.0, 0.0, 1.11), (0.0, 0.45, 0.0)))

    # Survival bedroll pack on back (-Y)
    parts.append(create_mesh_part("pack", bm_beveled_box(0.32, 0.15, 0.36, 0.03, 1.08), mats["wood_bark"], (0.0, -0.18, 0.0)))
    parts.append(create_mesh_part("bedroll", bm_cylinder(0.075, 0.075, 0.38, 10, 0.0), mats["hide"], (0.0, -0.20, 1.30), (0.0, math.pi / 2.0, 0.0)))

    # Layered shoulder pauldrons, tapered arms, and gloved hands (all rotated around own center!)
    for sx in (-0.30, 0.30):
        tilt = -0.10 if sx < 0 else 0.10
        parts.append(create_mesh_part("pauldron", bm_icosphere(0.125, 2, (1.15, 1.05, 0.72)), mats["bronze"], (sx * 0.96, 0.0, 1.31)))
        parts.append(create_mesh_part("upper_arm", bm_cylinder(0.068, 0.078, 0.28, 10, 0.0), mats["skin"], (sx, 0.0, 1.14), (0.0, tilt, 0.0)))
        parts.append(create_mesh_part("forearm", bm_cylinder(0.058, 0.068, 0.26, 10, 0.0), mats["wood_bark"], (sx * 1.04, 0.03, 0.90), (-0.18, tilt, 0.0)))
        parts.append(create_mesh_part("glove", bm_icosphere(0.062, 2, (0.95, 1.1, 1.0)), mats["hide"], (sx * 1.05, 0.07, 0.74)))
        for fx in (-0.045, -0.015, 0.015, 0.045):
            parts.append(create_mesh_part("finger", bm_cylinder(0.013, 0.016, 0.085, 8, 0.0), mats["hide"], (sx * 1.05 + fx, 0.115, 0.70), (-0.45, 0.0, 0.0)))
            parts.append(create_mesh_part("fingertip", bm_icosphere(0.016, 1), mats["hide"], (sx * 1.05 + fx, 0.150, 0.67)))
        thumb_side = -1.0 if sx > 0.0 else 1.0
        parts.append(create_mesh_part("thumb", bm_cylinder(0.015, 0.018, 0.075, 8, 0.0), mats["hide"], (sx * 1.05 + thumb_side * 0.058, 0.105, 0.715), (-0.35, thumb_side * 0.5, 0.0)))

    # Neck, chamfered head, hair/hood cap, and visor brow band (+Y front)
    parts.append(create_mesh_part("neck", bm_cylinder(0.068, 0.075, 0.12, 10, 1.39), mats["skin"]))
    parts.append(create_mesh_part("head", bm_beveled_box(0.24, 0.25, 0.27, 0.045, 1.56), mats["skin"]))
    parts.append(create_mesh_part("hair_cap", bm_beveled_box(0.255, 0.265, 0.11, 0.03, 1.66), mats["wood_bark"], (0.0, -0.015, 0.0)))
    parts.append(create_mesh_part("headband", bm_beveled_box(0.255, 0.26, 0.055, 0.012, 1.60), mats["team_neutral"], (0.0, 0.012, 0.0)))

    return join_parts(parts, "player_character", origin_at_z0=True)


def build_fp_stone_axe(mats: dict) -> bpy.types.Object:
    parts = []
    # Ergonomic multi-segment curved handle (rotated around each segment's own center!)
    parts.append(create_mesh_part("pommel", bm_cylinder(0.022, 0.016, 0.05, 10, 0.0), mats["bronze"], (0.0, -0.02, -0.01)))
    parts.append(create_mesh_part("grip", bm_cylinder(0.017, 0.019, 0.24, 10, 0.0), mats["hide"], (0.0, -0.005, 0.12), (-0.08, 0.0, 0.0)))
    parts.append(create_mesh_part("shaft_upper", bm_cylinder(0.019, 0.022, 0.26, 10, 0.0), mats["wood_plank"], (0.0, 0.022, 0.34), (-0.18, 0.0, 0.0)))
    # Tight rawhide lashing collar hugging the axe socket
    parts.append(create_mesh_part("lash_1", bm_beveled_box(0.046, 0.064, 0.045, 0.008, 0.0), mats["hide"], (0.0, 0.050, 0.43), (0.0, 0.32, 0.0)))
    parts.append(create_mesh_part("lash_2", bm_beveled_box(0.046, 0.064, 0.045, 0.008, 0.0), mats["hide"], (0.0, 0.050, 0.43), (0.0, -0.32, 0.0)))
    # Beveled chipped-flint wedge axe head pointing +Y
    parts.append(create_mesh_part("blade", bm_axe_wedge(0.165, 0.098, 0.038, 0.004), mats["stone"], (0.0, 0.055, 0.43)))
    return join_parts(parts, "fp_stone_axe")


def build_fp_stone_sickle(mats: dict) -> bpy.types.Object:
    blade = bmesh.new()
    previous = None
    for step in range(10):
        t = step / 9
        angle = math.pi - t * 2.82
        outer_radius = 0.145 - 0.008 * t
        inner_radius = outer_radius - 0.060 * (1.0 - t) ** 0.7 - 0.004
        cy, cz = math.cos(angle), math.sin(angle)
        thickness = 0.012 * (1.0 - 0.88 * t)
        section = [
            blade.verts.new((-thickness, 0.145 + outer_radius * cy, 0.35 + outer_radius * cz)),
            blade.verts.new((thickness, 0.145 + outer_radius * cy, 0.35 + outer_radius * cz)),
            blade.verts.new((0.0, 0.145 + inner_radius * cy, 0.35 + inner_radius * cz)),
        ]
        if previous is None:
            blade.faces.new(section)
        else:
            for i in range(3):
                j = (i + 1) % 3
                blade.faces.new((previous[i], previous[j], section[j], section[i]))
        previous = section
    blade.faces.new(previous)
    bmesh.ops.recalc_face_normals(blade, faces=list(blade.faces))

    parts = [
        create_mesh_part("sickle_handle", bm_cylinder(0.021, 0.018, 0.36, 10, 0.0), mats["sickle_wood"], (0.0, 0.0, 0.17)),
        create_mesh_part("sickle_grip", bm_cylinder(0.023, 0.021, 0.13, 10, 0.0), mats["sickle_lash"], (0.0, 0.0, 0.07)),
        create_mesh_part("sickle_lash", bm_cylinder(0.028, 0.028, 0.05, 10, 0.0), mats["sickle_lash"], (0.0, 0.008, 0.335)),
        create_mesh_part("flint_hook", blade, mats["sickle_flint"], (0.0, 0.0, 0.0)),
    ]
    return join_parts(parts, "fp_stone_sickle")


def build_fp_bronze_axe(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("pommel", bm_cylinder(0.022, 0.017, 0.05, 10, 0.0), mats["bronze"], (0.0, -0.02, -0.01)))
    parts.append(create_mesh_part("grip", bm_cylinder(0.017, 0.019, 0.24, 10, 0.0), mats["hide"], (0.0, -0.005, 0.12), (-0.08, 0.0, 0.0)))
    parts.append(create_mesh_part("shaft_upper", bm_cylinder(0.019, 0.022, 0.27, 10, 0.0), mats["wood_plank"], (0.0, 0.022, 0.34), (-0.18, 0.0, 0.0)))
    parts.append(create_mesh_part("socket", bm_beveled_box(0.052, 0.072, 0.058, 0.01, 0.0), mats["bronze"], (0.0, 0.048, 0.43)))
    parts.append(create_mesh_part("blade", bm_axe_wedge(0.18, 0.115, 0.040, 0.003), mats["bronze"], (0.0, 0.055, 0.422)))
    return join_parts(parts, "fp_bronze_axe")


def build_fp_stone_pickaxe(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("pommel", bm_cylinder(0.022, 0.016, 0.05, 10, 0.0), mats["bronze"], (0.0, -0.02, -0.01)))
    parts.append(create_mesh_part("grip", bm_cylinder(0.017, 0.019, 0.24, 10, 0.0), mats["hide"], (0.0, -0.005, 0.12), (-0.08, 0.0, 0.0)))
    parts.append(create_mesh_part("shaft_upper", bm_cylinder(0.019, 0.022, 0.27, 10, 0.0), mats["wood_plank"], (0.0, 0.022, 0.34), (-0.16, 0.0, 0.0)))
    parts.append(create_mesh_part("lash_1", bm_beveled_box(0.048, 0.068, 0.046, 0.008, 0.0), mats["hide"], (0.0, 0.048, 0.43), (0.0, 0.30, 0.0)))
    parts.append(create_mesh_part("lash_2", bm_beveled_box(0.048, 0.068, 0.046, 0.008, 0.0), mats["hide"], (0.0, 0.048, 0.43), (0.0, -0.30, 0.0)))
    parts.append(create_mesh_part("pick_head", bm_pick_head(), mats["stone"], (0.0, 0.045, 0.43)))
    return join_parts(parts, "fp_stone_pickaxe")


def build_fp_bronze_pickaxe(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("pommel", bm_cylinder(0.022, 0.017, 0.05, 10, 0.0), mats["bronze"], (0.0, -0.02, -0.01)))
    parts.append(create_mesh_part("grip", bm_cylinder(0.017, 0.019, 0.24, 10, 0.0), mats["hide"], (0.0, -0.005, 0.12), (-0.08, 0.0, 0.0)))
    parts.append(create_mesh_part("shaft_upper", bm_cylinder(0.019, 0.022, 0.27, 10, 0.0), mats["wood_plank"], (0.0, 0.022, 0.34), (-0.16, 0.0, 0.0)))
    # Continuous curved bronze pickaxe head + collar
    parts.append(create_mesh_part("collar", bm_beveled_box(0.056, 0.072, 0.058, 0.01, 0.0), mats["bronze"], (0.0, 0.045, 0.43)))
    parts.append(create_mesh_part("pick_head", bm_pick_head(), mats["bronze"], (0.0, 0.045, 0.43)))
    return join_parts(parts, "fp_bronze_pickaxe")


def build_fp_spear(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("shaft", bm_cylinder(0.018, 0.016, 1.38, 10, 0.0), mats["wood_plank"], (0.0, 0.42, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("grip_wrap", bm_cylinder(0.022, 0.022, 0.28, 10, 0.0), mats["hide"], (0.0, 0.08, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("collar_wrap", bm_cylinder(0.024, 0.022, 0.10, 10, 0.0), mats["hide"], (0.0, 1.09, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("tip", bm_leaf_spearhead(0.28, 0.044, 0.014), mats["stone"], (0.0, 1.13, 0.0)))
    return join_parts(parts, "fp_spear")


def build_fp_bronze_spear(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("butt_cap", bm_cylinder(0.020, 0.014, 0.08, 10, 0.0), mats["bronze"], (0.0, -0.26, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("shaft", bm_cylinder(0.018, 0.017, 1.38, 10, 0.0), mats["wood_plank"], (0.0, 0.42, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("grip_wrap", bm_cylinder(0.022, 0.022, 0.28, 10, 0.0), mats["hide"], (0.0, 0.08, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("socket", bm_cylinder(0.025, 0.018, 0.12, 10, 0.0), mats["bronze"], (0.0, 1.12, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("bronze_tip", bm_leaf_spearhead(0.32, 0.052, 0.016), mats["bronze"], (0.0, 1.17, 0.0)))
    return join_parts(parts, "fp_bronze_spear")


def build_fp_bow(mats: dict) -> bpy.types.Object:
    # Separate Limbs/String/Arrow nodes so gameplay code can animate the
    # string pull and nocked arrow. Third-person/showcase use static String.
    limb_parts = []
    limb_parts.append(create_mesh_part("limbs", bm_recurve_bow(0.54), mats["wood_plank"]))
    limb_parts.append(create_mesh_part("riser", bm_beveled_box(0.036, 0.046, 0.20, 0.008, 0.0), mats["hide"], (0.0, 0.055, 0.0)))
    limbs_obj = join_parts(limb_parts, "Limbs")
    string_obj = join_parts([create_mesh_part("string", bm_cylinder(0.0035, 0.0035, 1.04, 6, 0.0), mats["hide"], (0.0, -0.068, 0.0))], "String")
    arrow_parts = []
    arrow_parts.append(create_mesh_part("arrow_shaft", bm_cylinder(0.0075, 0.0075, 0.68, 8, 0.0), mats["wood_plank"], (0.028, 0.22, 0.02), (-math.pi / 2.0, 0.0, 0.0)))
    arrow_parts.append(create_mesh_part("arrow_head", bm_leaf_spearhead(0.09, 0.020, 0.006), mats["stone"], (0.028, 0.55, 0.02)))
    for ang in (0.0, 2.09, 4.19):
        arrow_parts.append(create_mesh_part("fletch", bm_beveled_box(0.003, 0.085, 0.022, 0.001), mats["team_neutral"], (0.028, -0.06, 0.02), (0.0, ang, 0.0)))
    arrow_obj = join_parts(arrow_parts, "Arrow")
    root = make_empty_root("fp_bow")
    attach_child(limbs_obj, root)
    attach_child(string_obj, root)
    attach_child(arrow_obj, root)
    return root


def build_fp_wood_shield(mats: dict) -> bpy.types.Object:
    """Round timber plank shield facing outward (+Y -> Godot -Z) with rear leather grip."""
    parts = []
    parts.append(create_mesh_part("rim", bm_cylinder(0.305, 0.305, 0.038, 16, 0.0), mats["wood_bark"], (0.0, -0.010, 0.0), (math.pi * 0.5, 0.0, 0.0)))
    parts.append(create_mesh_part("face", bm_cylinder(0.270, 0.270, 0.032, 16, 0.0), mats["wood_plank"], (0.0, 0.006, 0.0), (math.pi * 0.5, 0.0, 0.0)))
    parts.append(create_mesh_part("boss", bm_icosphere(0.082, 2, (1.0, 0.55, 1.0)), mats["bronze"], (0.0, 0.030, 0.0)))
    parts.append(create_mesh_part("brace_a", bm_beveled_box(0.49, 0.022, 0.055, 0.006, 0.0), mats["wood_bark"], (0.0, 0.026, 0.11)))
    parts.append(create_mesh_part("brace_b", bm_beveled_box(0.49, 0.022, 0.055, 0.006, 0.0), mats["wood_bark"], (0.0, 0.026, -0.11)))
    parts.append(create_mesh_part("grip", bm_beveled_box(0.045, 0.085, 0.16, 0.008, 0.0), mats["hide"], (0.0, -0.062, 0.0)))
    return join_parts(parts, "fp_wood_shield")


def build_fp_bronze_buckler(mats: dict) -> bpy.types.Object:
    """Reinforced round bronze-plated buckler facing outward (+Y -> Godot -Z)."""
    parts = []
    parts.append(create_mesh_part("backing", bm_cylinder(0.275, 0.275, 0.032, 18, 0.0), mats["wood_bark"], (0.0, -0.012, 0.0), (math.pi * 0.5, 0.0, 0.0)))
    parts.append(create_mesh_part("plate", bm_cylinder(0.248, 0.248, 0.028, 18, 0.0), mats["bronze"], (0.0, 0.008, 0.0), (math.pi * 0.5, 0.0, 0.0)))
    parts.append(create_mesh_part("inner_ring", bm_cylinder(0.185, 0.185, 0.018, 18, 0.0), mats["wood_bark"], (0.0, 0.020, 0.0), (math.pi * 0.5, 0.0, 0.0)))
    parts.append(create_mesh_part("boss", bm_icosphere(0.090, 2, (1.0, 0.62, 1.0)), mats["bronze"], (0.0, 0.034, 0.0)))
    parts.append(create_mesh_part("grip", bm_beveled_box(0.042, 0.082, 0.15, 0.008, 0.0), mats["hide"], (0.0, -0.060, 0.0)))
    return join_parts(parts, "fp_bronze_buckler")


def build_tree_node(mats: dict) -> bpy.types.Object:
    parts = []
    # Root flare + tapered bark trunk
    parts.append(create_mesh_part("root_flare", bm_cylinder(0.68, 0.40, 0.55, 8, 0.275), mats["wood_bark"]))
    parts.append(create_mesh_part("trunk", bm_cylinder(0.40, 0.18, 2.45, 10, 1.50), mats["wood_bark"]))
    # Layered organic pine tiers with rotated branch silhouette
    parts.append(create_mesh_part("foliage_1", bm_cylinder(1.95, 0.40, 1.85, 9, 2.70), mats["foliage"], (0.0, 0.0, 0.0), (0.0, 0.0, 0.1)))
    parts.append(create_mesh_part("foliage_2", bm_cylinder(1.52, 0.28, 1.65, 9, 3.92), mats["foliage"], (0.0, 0.0, 0.0), (0.0, 0.0, 0.45)))
    parts.append(create_mesh_part("foliage_3", bm_cylinder(1.10, 0.06, 1.55, 8, 5.05), mats["foliage"], (0.0, 0.0, 0.0), (0.0, 0.0, 0.8)))
    return join_parts(parts, "tree_node", origin_at_z0=True)


def build_tree_oak(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("root_flare", bm_cylinder(0.72, 0.44, 0.62, 8, 0.31), mats["wood_bark"]))
    parts.append(create_mesh_part("trunk", bm_cylinder(0.44, 0.28, 2.55, 10, 1.68), mats["wood_bark"]))
    # 3 angled boughs radiating into wide canopy
    for idx, (loc, rot) in enumerate([
        ((0.48, 0.22, 2.95), (-0.35, 0.62, 0.4)),
        ((-0.50, 0.12, 3.05), (-0.20, -0.68, -0.3)),
        ((0.05, -0.48, 2.85), (0.62, 0.08, 0.1)),
    ]):
        parts.append(create_mesh_part(f"limb_{idx}", bm_cylinder(0.18, 0.11, 1.55, 7, 0.0), mats["wood_bark"], loc, rot))
    # 7 overlapping organic canopy lobes (~5.8m tall, wide crown)
    lobes = [
        ((0.0, 0.0, 4.35), 1.48, (1.28, 1.22, 0.92), 101),
        ((1.18, 0.48, 3.82), 1.12, (1.15, 1.05, 0.85), 102),
        ((-1.20, 0.32, 3.92), 1.16, (1.12, 1.10, 0.88), 103),
        ((0.15, -1.12, 3.74), 1.08, (1.18, 1.02, 0.84), 104),
        ((-0.45, -0.65, 4.65), 1.02, (1.05, 1.08, 0.82), 105),
        ((0.68, -0.35, 4.82), 0.96, (1.02, 0.98, 0.84), 106),
        ((0.05, 0.82, 4.20), 1.04, (1.10, 1.05, 0.82), 107),
    ]
    for idx, (loc, rad, sc, sd) in enumerate(lobes):
        parts.append(create_mesh_part(f"canopy_{idx}", bm_icosphere(rad, 1, sc, 0.18, sd), mats["foliage_oak"], loc))
    return join_parts(parts, "tree_oak", origin_at_z0=True)


def build_tree_birch(mats: dict) -> bpy.types.Object:
    parts = []
    # Slender tall pale trunk with dark bark knot bands
    parts.append(create_mesh_part("root_flare", bm_cylinder(0.42, 0.24, 0.48, 8, 0.24), mats["birch_bark"]))
    parts.append(create_mesh_part("trunk", bm_cylinder(0.24, 0.12, 3.85, 9, 2.28), mats["birch_bark"]))
    for idx, kz in enumerate((1.10, 1.85, 2.65, 3.35)):
        kr = 0.23 - idx * 0.025
        parts.append(create_mesh_part(f"knot_{idx}", bm_cylinder(kr, kr * 0.97, 0.13, 9, kz), mats["wood_bark"], (0.0, 0.0, 0.0), (0.0, 0.0, idx * 0.8)))
    # Forked upper branches
    parts.append(create_mesh_part("fork_a", bm_cylinder(0.11, 0.06, 1.65, 7, 0.0), mats["birch_bark"], (0.34, 0.10, 4.25), (-0.15, 0.42, 0.0)))
    parts.append(create_mesh_part("fork_b", bm_cylinder(0.10, 0.06, 1.55, 7, 0.0), mats["birch_bark"], (-0.30, -0.14, 4.10), (0.20, -0.45, 0.0)))
    # 6 airy golden-green canopy lobes (~6.2m tall)
    lobes = [
        ((0.0, 0.0, 5.25), 1.08, (1.02, 1.00, 1.12), 201),
        ((0.78, 0.30, 4.65), 0.86, (1.05, 0.95, 0.95), 202),
        ((-0.72, -0.26, 4.55), 0.88, (0.98, 1.05, 0.96), 203),
        ((0.25, -0.68, 4.82), 0.80, (1.00, 0.94, 0.90), 204),
        ((-0.34, 0.62, 4.92), 0.82, (0.96, 1.02, 0.92), 205),
        ((0.08, 0.08, 5.88), 0.72, (0.95, 0.92, 0.98), 206),
    ]
    for idx, (loc, rad, sc, sd) in enumerate(lobes):
        parts.append(create_mesh_part(f"canopy_{idx}", bm_icosphere(rad, 1, sc, 0.19, sd), mats["foliage_birch"], loc))
    return join_parts(parts, "tree_birch", origin_at_z0=True)


def build_tree_autumn(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("root_flare", bm_cylinder(0.62, 0.38, 0.58, 8, 0.29), mats["wood_bark"]))
    parts.append(create_mesh_part("trunk", bm_cylinder(0.38, 0.22, 2.75, 10, 1.72), mats["wood_bark"]))
    for idx, (loc, rot) in enumerate([
        ((0.46, -0.18, 3.05), (0.28, 0.58, -0.2)),
        ((-0.44, 0.28, 3.15), (-0.42, -0.52, 0.3)),
    ]):
        parts.append(create_mesh_part(f"bough_{idx}", bm_cylinder(0.15, 0.09, 1.45, 7, 0.0), mats["wood_bark"], loc, rot))
    # 7 layered warm amber/crimson maple canopy lobes (~5.9m tall)
    lobes = [
        ((0.0, 0.0, 4.55), 1.38, (1.22, 1.18, 0.94), 301, "foliage_autumn"),
        ((1.10, -0.35, 3.92), 1.06, (1.12, 1.08, 0.86), 302, "foliage_autumn_deep"),
        ((-1.08, 0.42, 4.02), 1.08, (1.10, 1.12, 0.88), 303, "foliage_autumn"),
        ((0.25, 1.05, 3.88), 1.00, (1.08, 1.04, 0.82), 304, "foliage_autumn_deep"),
        ((-0.38, -0.95, 4.10), 0.98, (1.10, 1.02, 0.85), 305, "foliage_autumn"),
        ((0.55, 0.28, 5.10), 0.92, (1.02, 0.98, 0.88), 306, "foliage_autumn_deep"),
        ((-0.42, -0.12, 5.20), 0.88, (0.98, 1.02, 0.90), 307, "foliage_autumn"),
    ]
    for idx, (loc, rad, sc, sd, m_key) in enumerate(lobes):
        parts.append(create_mesh_part(f"canopy_{idx}", bm_icosphere(rad, 1, sc, 0.19, sd), mats[m_key], loc))
    return join_parts(parts, "tree_autumn", origin_at_z0=True)


def articulated_leg(parent, name, x, profile, radii, fur, sole, foot_size, toe_offset):
    """Four independent pivots. Profile pairs are forward distance and height."""
    points = [Vector((x, y, z)) for y, z in profile]
    for i, suffix in enumerate(("", "_shin", "_ankle")):
        start, end = points[i:i + 2]
        delta = end - start
        tilt = math.atan2(delta.y, -delta.z)
        radius = radii[i]
        parts = [
            create_mesh_part("segment", bm_cylinder(radii[i+1], radius, delta.length, 9),
                             fur, (start + end) * 0.5, (tilt, 0, 0)),
            create_mesh_part("joint", bm_icosphere(radius, 2), fur, start),
        ]
        if i == 0:
            parts.append(create_mesh_part("muscle", bm_icosphere(radius, 2, (1, 1.22, 1.65)),
                                          fur, start + delta * 0.33, (tilt, 0, 0)))
        joint = join_parts_at_pivot(parts, name + suffix, start)
        attach_child(joint, parent)
        parent = joint
    foot = create_mesh_part("sole", bm_beveled_box(*foot_size, foot_size[2] * 0.28),
                            sole, points[-1] + Vector((0, toe_offset, 0)))
    attach_child(join_parts_at_pivot([foot], name + "_foot", points[-1]), parent)


def build_animal_rabbit(mats: dict) -> bpy.types.Object:
    """Articulated cottontail rabbit facing +Y (~0.58m long, ~0.48m tall) with hop rig."""
    root = make_empty_root("animal_rabbit", (0.0, 0.0, 0.0))

    # Torso / haunch / belly pivoted at body center
    body_parts = [
        create_mesh_part("haunch", bm_icosphere(0.155, 2, (0.92, 1.15, 0.95)), mats["rabbit_fur"], (0.0, -0.07, 0.16)),
        create_mesh_part("chest", bm_icosphere(0.125, 2, (0.86, 1.05, 0.88)), mats["rabbit_fur"], (0.0, 0.10, 0.19)),
        create_mesh_part("belly", bm_icosphere(0.105, 1, (0.80, 1.25, 0.55)), mats["fur_white"], (0.0, 0.03, 0.10)),
    ]
    body_root = join_parts_at_pivot(body_parts, "rabbit_body", (0.0, 0.0, 0.16))
    attach_child(body_root, root)

    # Head pivoted at base of neck
    head_parts = [
        create_mesh_part("head_mesh", bm_icosphere(0.098, 2, (0.90, 1.15, 0.92)), mats["rabbit_fur"], (0.0, 0.21, 0.27)),
        create_mesh_part("nose", bm_icosphere(0.022, 1, (1.1, 0.9, 0.85)), mats["pink_nose"], (0.0, 0.315, 0.265)),
    ]
    for sx in (-0.068, 0.068):
        head_parts.append(create_mesh_part("eye", bm_icosphere(0.018, 1), mats["animal_eye"], (sx, 0.275, 0.295)))
    head_obj = join_parts_at_pivot(head_parts, "rabbit_head", (0.0, 0.16, 0.24))
    attach_child(head_obj, body_root)

    # Ears pivoted at base on skull
    for sx, e_name in ((-0.068, "rabbit_ear_l"), (0.068, "rabbit_ear_r")):
        tilt_y = -0.14 if sx < 0 else 0.14
        ear_parts = [
            create_mesh_part("ear", bm_icosphere(0.036, 1, (0.55, 0.38, 2.75)), mats["rabbit_fur"], (sx * 0.72, 0.18, 0.41), (-0.18, tilt_y, 0.0)),
            create_mesh_part("ear_inner", bm_icosphere(0.022, 1, (0.45, 0.22, 2.25)), mats["pink_nose"], (sx * 0.72, 0.194, 0.41), (-0.18, tilt_y, 0.0)),
        ]
        ear_obj = join_parts_at_pivot(ear_parts, e_name, (sx * 0.72, 0.185, 0.32))
        attach_child(ear_obj, head_obj)

    # Fluffy white cottontail at -Y
    tail_obj = join_parts_at_pivot(
        [create_mesh_part("tail_mesh", bm_icosphere(0.068, 1, (0.95, 1.00, 1.05)), mats["fur_white"], (0.0, -0.24, 0.17))],
        "rabbit_tail",
        (0.0, -0.20, 0.17),
    )
    attach_child(tail_obj, body_root)

    for side, tag in ((-1, "l"), (1, "r")):
        articulated_leg(body_root, "rabbit_hind_" + tag, side * 0.115,
                        [(-0.09, 0.15), (-0.015, 0.095), (-0.15, 0.066), (-0.09, 0.022)],
                        (0.056, 0.038, 0.023, 0.018), mats["rabbit_fur"], mats["rabbit_fur"],
                        (0.059, 0.146, 0.044), 0.045)
        articulated_leg(body_root, "rabbit_front_" + tag, side * 0.072,
                        [(0.15, 0.16), (0.121, 0.105), (0.179, 0.073), (0.15, 0.018)],
                        (0.031, 0.023, 0.018, 0.014), mats["rabbit_fur"], mats["fur_white"],
                        (0.049, 0.076, 0.036), 0.016)

    return root


def build_animal_deer(mats: dict) -> bpy.types.Object:
    """Articulated woodland stag facing +Y (~1.55m long, ~1.55m tall with antlers)."""
    root = make_empty_root("animal_deer", (0.0, 0.0, 0.0))

    # Slender tawny torso + white belly + rump patch pivoted at center of mass
    body_obj = join_parts_at_pivot([
        create_mesh_part("torso", bm_icosphere(0.32, 2, (0.86, 1.78, 0.88)), mats["deer_fur"], (0.0, 0.0, 0.84)),
        create_mesh_part("chest_mus", bm_icosphere(0.24, 1, (0.90, 1.15, 1.05)), mats["deer_fur"], (0.0, 0.36, 0.88)),
        create_mesh_part("belly", bm_icosphere(0.23, 1, (0.76, 1.80, 0.50)), mats["fur_white"], (0.0, 0.0, 0.66)),
        create_mesh_part("rump_patch", bm_icosphere(0.15, 1, (0.88, 0.55, 0.90)), mats["fur_white"], (0.0, -0.52, 0.83)),
    ], "deer_body", (0.0, 0.0, 0.84))
    attach_child(body_obj, root)

    # Tail pivoted at rump
    tail_obj = join_parts_at_pivot(
        [create_mesh_part("tail_mesh", bm_icosphere(0.065, 1, (0.75, 0.65, 1.85)), mats["fur_white"], (0.0, -0.56, 0.89), (0.35, 0.0, 0.0))],
        "deer_tail",
        (0.0, -0.54, 0.87),
    )
    attach_child(tail_obj, body_obj)

    for sx, tag in ((-0.16, "l"), (0.16, "r")):
        for y, bend, end in ((0.38, -1, "f"), (-0.36, 1, "b")):
            articulated_leg(body_obj, "deer_leg_" + end + tag, sx,
                            [(y, 0.76), (y + bend * 0.08, 0.54), (y - bend * (0.08 * 0.28 / 0.22), 0.32), (y, 0.04)],
                            (0.096 if bend > 0 else 0.082, 0.052, 0.041, 0.029),
                            mats["deer_fur"], mats["animal_eye"], (0.088, 0.125, 0.08), 0.012)

    # Angled graceful neck + head + muzzle + ears + connected forked antlers pivoted at chest base
    nh_parts = [
        create_mesh_part("neck", bm_cylinder(0.13, 0.095, 0.52, 9, 0.0), mats["deer_fur"], (0.0, 0.48, 1.09), (-0.42, 0.0, 0.0)),
        create_mesh_part("head", bm_icosphere(0.125, 2, (0.78, 1.18, 0.82)), mats["deer_fur"], (0.0, 0.62, 1.32)),
        create_mesh_part("muzzle", bm_cylinder(0.052, 0.075, 0.18, 8, 0.0), mats["deer_fur"], (0.0, 0.76, 1.29), (-math.pi * 0.46, 0.0, 0.0)),
        create_mesh_part("nose", bm_icosphere(0.036, 1, (1.05, 0.9, 0.82)), mats["animal_eye"], (0.0, 0.85, 1.29)),
    ]
    for sx in (-0.088, 0.088):
        nh_parts.append(create_mesh_part("eye", bm_icosphere(0.022, 1), mats["animal_eye"], (sx, 0.68, 1.34)))
        tilt_y = -0.68 if sx < 0 else 0.68
        nh_parts.append(create_mesh_part("ear", bm_icosphere(0.055, 1, (0.48, 0.35, 1.65)), mats["deer_fur"], (sx * 1.48, 0.54, 1.41), (-0.25, tilt_y, 0.0)))
        side = -1.0 if sx < 0 else 1.0
        base_start = Vector((side * 0.06, 0.58, 1.38))
        main_end = Vector((side * 0.24, 0.48, 1.72))
        main_mid = (base_start + main_end) * 0.5
        main_vec = main_end - base_start
        main_rot = main_vec.normalized().to_track_quat("Z", "Y").to_euler()
        nh_parts.append(create_mesh_part("antler_main", bm_cylinder(0.025, 0.014, main_vec.length + 0.04, 6, 0.0), mats["antler"], main_mid, main_rot))
        for tine_frac, tine_tip in [
            (0.42, Vector((side * 0.20, 0.68, 1.67))),
            (0.66, Vector((side * 0.34, 0.46, 1.82))),
            (0.84, Vector((side * 0.22, 0.42, 1.88))),
        ]:
            t_start = base_start.lerp(main_end, tine_frac)
            t_vec = tine_tip - t_start
            t_mid = (t_start + tine_tip) * 0.5
            t_rot = t_vec.normalized().to_track_quat("Z", "Y").to_euler()
            nh_parts.append(create_mesh_part("antler_tine", bm_cylinder(0.016, 0.008, t_vec.length + 0.02, 6, 0.0), mats["antler"], t_mid, t_rot))
    nh_obj = join_parts_at_pivot(nh_parts, "deer_neck_head", (0.0, 0.42, 0.90))
    attach_child(nh_obj, body_obj)

    return root


def build_animal_bear(mats: dict) -> bpy.types.Object:
    """Heavy grizzly bear facing +Y (~2.05m long, ~1.38m tall)."""
    parts = []
    # Barrel torso + iconic shoulder hump + stubby tail
    parts.append(create_mesh_part("torso", bm_icosphere(0.46, 2, (1.02, 1.65, 0.96)), mats["bear_fur"], (0.0, -0.04, 0.72)))
    parts.append(create_mesh_part("hump", bm_icosphere(0.36, 2, (0.98, 1.05, 0.88)), mats["bear_fur"], (0.0, 0.34, 0.96)))
    parts.append(create_mesh_part("tail", bm_icosphere(0.11, 1, (0.90, 0.90, 0.90)), mats["bear_fur"], (0.0, -0.78, 0.74)))
    # 4 thick pillar legs with broad paws and pale claws
    for sx in (-0.30, 0.30):
        for sy in (0.42, -0.44):
            parts.append(create_mesh_part("leg", bm_cylinder(0.145, 0.19, 0.56, 9, 0.30), mats["bear_fur"], (sx, sy, 0.0)))
            parts.append(create_mesh_part("paw", bm_beveled_box(0.24, 0.30, 0.10, 0.03, 0.05), mats["bear_fur"], (sx, sy + 0.04, 0.0)))
            for cx in (-0.07, 0.0, 0.07):
                parts.append(create_mesh_part("claw", bm_cylinder(0.018, 0.004, 0.085, 5, 0.0), mats["antler"], (sx + cx, sy + 0.21, 0.045), (-math.pi * 0.45, 0.0, 0.0)))
    # Thick neck + broad head + lighter protruding snout + nose/eyes/ears
    parts.append(create_mesh_part("neck", bm_cylinder(0.28, 0.24, 0.34, 9, 0.0), mats["bear_fur"], (0.0, 0.64, 0.90), (-0.82, 0.0, 0.0)))
    parts.append(create_mesh_part("head", bm_icosphere(0.255, 2, (1.04, 1.05, 0.94)), mats["bear_fur"], (0.0, 0.80, 0.96)))
    parts.append(create_mesh_part("snout", bm_cylinder(0.10, 0.145, 0.24, 8, 0.0), mats["bear_snout"], (0.0, 1.04, 0.90), (-math.pi * 0.48, 0.0, 0.0)))
    parts.append(create_mesh_part("nose", bm_icosphere(0.055, 1, (1.2, 0.85, 0.85)), mats["animal_eye"], (0.0, 1.15, 0.92)))
    for sx in (-0.15, 0.15):
        parts.append(create_mesh_part("eye", bm_icosphere(0.028, 1), mats["animal_eye"], (sx, 0.96, 1.03)))
        parts.append(create_mesh_part("ear", bm_icosphere(0.072, 1, (0.85, 0.55, 0.95)), mats["bear_fur"], (sx * 1.28, 0.72, 1.19)))
    return join_parts(parts, "animal_bear", origin_at_z0=True)


def build_territory_node(mats: dict) -> bpy.types.Object:
    parts = []
    # Stepped stone pedestal + carved obelisk + bronze crown collar (team crystal spawned by TerritoryNode.gd)
    parts.append(create_mesh_part("base_step1", bm_cylinder(1.55, 1.40, 0.38, 8, 0.19), mats["stone_brick"]))
    parts.append(create_mesh_part("base_step2", bm_cylinder(1.12, 0.95, 0.42, 8, 0.59), mats["stone_brick"]))
    parts.append(create_mesh_part("obelisk", bm_cylinder(0.55, 0.28, 2.35, 4, 1.97), mats["stone"], (0.0, 0.0, 0.0), (0.0, 0.0, math.pi / 4.0)))
    parts.append(create_mesh_part("collar", bm_cylinder(0.44, 0.44, 0.22, 8, 3.16), mats["bronze"]))
    return join_parts(parts, "territory_node", origin_at_z0=True)


def build_wall_wood(mats: dict) -> bpy.types.Object:
    parts = []
    count = 7
    width = 3.2
    step = width / count
    for i in range(count):
        x = -width / 2.0 + step * (i + 0.5)
        h = 2.65 + (0.18 if i % 2 == 0 else 0.0)
        parts.append(create_mesh_part(f"log_{i}", bm_cylinder(0.23, 0.21, h - 0.35, 8, (h - 0.35) * 0.5), mats["wood_plank"], (x, 0.0, 0.0)))
        parts.append(create_mesh_part(f"tip_{i}", bm_cylinder(0.21, 0.02, 0.38, 8, h - 0.16), mats["wood_plank"], (x, 0.0, 0.0)))
    parts.append(create_mesh_part("beam_low", bm_beveled_box(3.22, 0.56, 0.18, 0.02, 0.72), mats["wood_bark"]))
    parts.append(create_mesh_part("beam_high", bm_beveled_box(3.22, 0.56, 0.18, 0.02, 1.92), mats["wood_bark"]))
    return join_parts(parts, "wall_wood", origin_at_z0=True)


def build_wall_bronze_stone(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("wall_body", bm_beveled_box(3.20, 0.68, 2.60, 0.03, 1.30), mats["stone_brick"]))
    parts.append(create_mesh_part("band_low", bm_beveled_box(3.26, 0.74, 0.18, 0.02, 0.55), mats["bronze"]))
    parts.append(create_mesh_part("band_high", bm_beveled_box(3.26, 0.74, 0.20, 0.02, 2.48), mats["bronze"]))
    for sx in (-1.15, 0.0, 1.15):
        parts.append(create_mesh_part("merlon", bm_beveled_box(0.68, 0.72, 0.52, 0.03, 2.86), mats["stone_brick"], (sx, 0.0, 0.0)))
    return join_parts(parts, "wall_bronze_stone", origin_at_z0=True)


def build_smelter(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("hearth", bm_cylinder(0.84, 0.78, 0.52, 10, 0.26), mats["stone_brick"]))
    parts.append(create_mesh_part("dome", bm_cylinder(0.76, 0.36, 1.08, 10, 1.05), mats["stone"]))
    parts.append(create_mesh_part("chimney", bm_cylinder(0.28, 0.24, 0.55, 8, 1.82), mats["stone_brick"]))
    parts.append(create_mesh_part("chimney_ring", bm_cylinder(0.31, 0.31, 0.10, 8, 2.06), mats["bronze"]))
    parts.append(create_mesh_part("arch_frame", bm_beveled_box(0.64, 0.30, 0.54, 0.03, 0.60), mats["stone_brick"], (0.0, -0.62, 0.0)))
    parts.append(create_mesh_part("firebox", bm_box(0.42, 0.18, 0.34, 0.54), mats["ember"], (0.0, -0.70, 0.0)))
    return join_parts(parts, "smelter", origin_at_z0=True)


def build_clutter_grass_tuft(mats: dict) -> bpy.types.Object:
    """Lush 20-blade slender V-creased meadow grass clump spanning ~0.62m across."""
    import random
    rng = random.Random(4242)
    parts = []
    # Inner tall slender blades
    for i in range(7):
        ang = (i / 7.0) * math.tau + rng.uniform(-0.22, 0.22)
        dist = rng.uniform(0.02, 0.10)
        x, y = math.cos(ang) * dist, math.sin(ang) * dist
        h = rng.uniform(0.32, 0.52)
        w = rng.uniform(0.044, 0.068)
        tilt = rng.uniform(0.10, 0.24)
        parts.append(create_mesh_part(f"blade_in_{i}", bm_curved_blade(w, h, rng.uniform(0.09, 0.17), segs=5), mats["clutter_grass"], (x, y, 0.0), (tilt, 0.0, ang)))
    # Mid fuller ring
    for i in range(6):
        ang = (i / 6.0) * math.tau + 0.31 + rng.uniform(-0.20, 0.20)
        dist = rng.uniform(0.08, 0.17)
        x, y = math.cos(ang) * dist, math.sin(ang) * dist
        h = rng.uniform(0.24, 0.42)
        w = rng.uniform(0.046, 0.072)
        tilt = rng.uniform(0.22, 0.38)
        parts.append(create_mesh_part(f"blade_mid_{i}", bm_curved_blade(w, h, rng.uniform(0.12, 0.22), segs=5), mats["clutter_grass"], (x, y, 0.0), (tilt, 0.0, ang)))
    # Outer arching blades for wide natural clump silhouette
    for i in range(7):
        ang = (i / 7.0) * math.tau + 0.52 + rng.uniform(-0.20, 0.20)
        dist = rng.uniform(0.14, 0.26)
        x, y = math.cos(ang) * dist, math.sin(ang) * dist
        h = rng.uniform(0.18, 0.34)
        w = rng.uniform(0.042, 0.064)
        tilt = rng.uniform(0.34, 0.56)
        parts.append(create_mesh_part(f"blade_out_{i}", bm_curved_blade(w, h, rng.uniform(0.14, 0.24), segs=5), mats["clutter_grass"], (x, y, 0.0), (tilt, 0.0, ang)))
    return join_parts(parts, "clutter_grass_tuft", origin_at_z0=True)


def build_clutter_fern(mats: dict) -> bpy.types.Object:
    """Lush 9-frond sculpted woodland fern rosette with V-creased arching fronds."""
    parts = []
    for i in range(9):
        ang = (i / 9.0) * math.tau + 0.14 * (i % 2)
        h = 0.54 if i % 3 == 0 else (0.44 if i % 3 == 1 else 0.36)
        w = 0.24 if i % 3 == 0 else 0.20
        tilt = 0.90 if i % 3 == 0 else (0.70 if i % 3 == 1 else 0.54)
        parts.append(create_mesh_part(f"frond_{i}", bm_curved_blade(w, h, 0.28, segs=6, swell=True), mats["foliage_oak"], (0.0, 0.0, 0.02), (tilt, 0.0, ang)))
    return join_parts(parts, "clutter_fern", origin_at_z0=True)


def build_clutter_wildflower(mats: dict) -> bpy.types.Object:
    """Delicate meadow wildflower clump with slender stems, basal leaves & 5-petal cupped blossoms."""
    import random
    rng = random.Random(8811)
    parts = []
    flower_mats = [mats["flower_yellow"], mats["flower_white"], mats["flower_violet"]]
    pollen_mat = mats["flower_yellow"]
    for i in range(6):
        ang = (i / 6.0) * math.tau + rng.uniform(-0.22, 0.22)
        dist = rng.uniform(0.05, 0.20)
        sx, sy = math.cos(ang) * dist, math.sin(ang) * dist
        h = rng.uniform(0.28, 0.46)
        tilt = rng.uniform(0.10, 0.26)
        stem_rot = (tilt, 0.0, ang)
        parts.append(create_mesh_part(f"stem_{i}", bm_curved_blade(0.024, h, 0.08, segs=4), mats["clutter_grass"], (sx, sy, 0.0), stem_rot))
        # Small basal leaf near stem root
        parts.append(create_mesh_part(f"leaf_{i}", bm_curved_blade(0.044, 0.17, 0.06, segs=3, swell=True), mats["clutter_grass"], (sx, sy, 0.01), (0.65, 0.0, ang + 1.1)))
        # Cupped 5-petal blossom + rounded pollen center at stem tip
        tip_dir = Euler(stem_rot).to_matrix() @ Vector((0.0, 0.08, h))
        b_loc = (sx + tip_dir.x, sy + tip_dir.y, max(0.20, tip_dir.z))
        b_rot = (tilt * 0.65, rng.uniform(-0.18, 0.18), ang)
        f_mat = flower_mats[i % 3]
        parts.append(create_mesh_part(f"bloom_{i}", bm_cupped_blossom(rng.uniform(0.058, 0.082), petals=5), f_mat, b_loc, b_rot))
        center_bm = bm_icosphere(0.020, 1, (1.0, 1.0, 0.55))
        for f in center_bm.faces:
            f.smooth = True
        c_mat = pollen_mat if f_mat != pollen_mat else mats["wood_bark"]
        parts.append(create_mesh_part(f"pollen_{i}", center_bm, c_mat, (b_loc[0], b_loc[1], b_loc[2] + 0.010), b_rot))
    return join_parts(parts, "clutter_wildflower", origin_at_z0=True)


def build_clutter_bush(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("stem", bm_cylinder(0.08, 0.04, 0.35, 6, 0.175), mats["wood_bark"]))
    clusters = [
        ((0.0, 0.0, 0.42), 0.44, (1.15, 1.10, 0.85), 51),
        ((0.30, 0.18, 0.32), 0.32, (1.05, 1.0, 0.85), 52),
        ((-0.28, 0.16, 0.34), 0.34, (1.0, 1.1, 0.82), 53),
        ((0.05, -0.28, 0.30), 0.30, (1.1, 1.0, 0.80), 54),
        ((0.0, 0.05, 0.64), 0.28, (0.95, 0.95, 0.90), 55),
    ]
    for idx, (loc, rad, sc, sd) in enumerate(clusters):
        parts.append(create_mesh_part(f"shrub_{idx}", bm_icosphere(rad, 1, sc, 0.18, sd), mats["foliage"], loc))
    return join_parts(parts, "clutter_bush", origin_at_z0=True)


def build_clutter_pebbles(mats: dict) -> bpy.types.Object:
    """5 smooth-shaded natural trail stones resting half-embedded along dirt paths."""
    parts = []
    pebbles = [
        ((0.0, 0.0, 0.022), 0.105, (1.28, 0.96, 0.48), 61),
        ((0.20, 0.11, 0.016), 0.072, (1.12, 1.24, 0.46), 62),
        ((-0.18, 0.14, 0.018), 0.082, (0.98, 1.18, 0.50), 63),
        ((0.09, -0.18, 0.014), 0.064, (1.22, 0.88, 0.44), 64),
        ((-0.11, -0.13, 0.012), 0.052, (1.08, 1.04, 0.46), 65),
    ]
    for idx, (loc, rad, sc, sd) in enumerate(pebbles):
        bm = bm_icosphere(rad, 2, sc, 0.16, sd)
        for f in bm.faces:
            f.smooth = True
        parts.append(create_mesh_part(f"pebble_{idx}", bm, mats["stone"], loc))
    return join_parts(parts, "clutter_pebbles", origin_at_z0=True)


def build_pickup_stick(mats: dict) -> bpy.types.Object:
    parts = []
    # Fallen woody branch + 2 crossed twigs resting on the ground
    parts.append(create_mesh_part("main_branch", bm_cylinder(0.042, 0.030, 0.72, 8, 0.0), mats["wood_plank"], (0.0, 0.0, 0.042), (math.pi * 0.49, 0.0, 0.25)))
    parts.append(create_mesh_part("twig_a", bm_cylinder(0.028, 0.018, 0.48, 8, 0.0), mats["wood_bark"], (0.10, 0.08, 0.055), (math.pi * 0.47, 0.12, -0.55)))
    parts.append(create_mesh_part("twig_b", bm_cylinder(0.026, 0.016, 0.40, 8, 0.0), mats["wood_plank"], (-0.12, -0.06, 0.048), (math.pi * 0.48, -0.10, 0.85)))
    return join_parts(parts, "pickup_stick", origin_at_z0=True)


def build_pickup_stone(mats: dict) -> bpy.types.Object:
    parts = []
    rocks = [
        ((0.0, 0.0, 0.12), 0.19, (1.25, 1.05, 0.72), 71),
        ((0.20, 0.10, 0.09), 0.14, (1.10, 1.20, 0.68), 72),
        ((-0.18, 0.12, 0.08), 0.13, (1.05, 0.95, 0.75), 73),
    ]
    for idx, (loc, rad, sc, sd) in enumerate(rocks):
        parts.append(create_mesh_part(f"stone_{idx}", bm_icosphere(rad, 1, sc, 0.20, sd), mats["pickup_stone"], loc))
    obj = join_parts(parts, "pickup_stone", origin_at_z0=True)
    for v in obj.data.vertices:
        v.co.z -= 0.035
    return obj


# ==============================================================================
# MAIN & STUDIO RENDERS
# ==============================================================================

def setup_studio_environment() -> None:
    world = bpy.data.worlds.new("StudioWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.38, 0.52, 0.70, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    sun_data = bpy.data.lights.new("KeySun", type="SUN")
    sun_data.energy = 3.4
    sun_data.color = (1.0, 0.94, 0.84)
    sun_obj = bpy.data.objects.new("KeySun", sun_data)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (-0.62, 0.28, 0.52)

    fill_data = bpy.data.lights.new("FillArea", type="AREA")
    fill_data.energy = 750.0
    fill_data.size = 16.0
    fill_obj = bpy.data.objects.new("FillArea", fill_data)
    bpy.context.collection.objects.link(fill_obj)
    fill_obj.location = (-5.0, -14.0, 10.0)
    fill_obj.rotation_euler = (-0.9, 0.0, 0.3)


def render_closeup_player_and_tools(objs_by_name: dict[str, bpy.types.Object]) -> None:
    focus_names = [
        "player_character",
        "fp_stone_axe",
        "fp_stone_sickle",
        "fp_bronze_axe",
        "fp_stone_pickaxe",
        "fp_bronze_pickaxe",
        "fp_spear",
        "fp_bronze_spear",
        "fp_bow",
        "fp_wood_shield",
        "fp_bronze_buckler",
        "pickup_stick",
        "pickup_stone",
    ]
    for name, obj in objs_by_name.items():
        set_hide_render_recursive(obj, name not in focus_names)

    objs_by_name["player_character"].location = (-2.35, 0.0, 0.0)
    objs_by_name["player_character"].rotation_euler = (0.0, 0.0, math.pi + 0.35)
    objs_by_name["fp_stone_axe"].location = (-1.35, 0.0, 0.60)
    objs_by_name["fp_stone_axe"].rotation_euler = (0.0, 0.0, -1.25)
    objs_by_name["fp_stone_sickle"].location = (-0.85, -0.95, 0.55)
    objs_by_name["fp_bronze_axe"].location = (-0.75, 0.0, 0.60)
    objs_by_name["fp_bronze_axe"].rotation_euler = (0.0, 0.0, -1.25)
    objs_by_name["fp_stone_pickaxe"].location = (-0.15, 0.0, 0.60)
    objs_by_name["fp_stone_pickaxe"].rotation_euler = (0.0, 0.0, -1.25)
    objs_by_name["fp_bronze_pickaxe"].location = (0.45, 0.0, 0.60)
    objs_by_name["fp_bronze_pickaxe"].rotation_euler = (0.0, 0.0, -1.25)
    objs_by_name["fp_spear"].location = (1.15, 0.0, 0.45)
    objs_by_name["fp_spear"].rotation_euler = (1.15, 0.0, -1.10)
    objs_by_name["fp_bronze_spear"].location = (1.75, 0.0, 0.45)
    objs_by_name["fp_bronze_spear"].rotation_euler = (1.15, 0.0, -1.10)
    objs_by_name["fp_bow"].location = (2.45, 0.0, 0.88)
    objs_by_name["fp_bow"].rotation_euler = (0.0, 0.0, -1.20)
    objs_by_name["fp_wood_shield"].location = (1.35, -1.2, 0.42)
    objs_by_name["fp_wood_shield"].rotation_euler = (0.0, 0.0, math.pi)
    objs_by_name["fp_bronze_buckler"].location = (2.25, -1.2, 0.42)
    objs_by_name["fp_bronze_buckler"].rotation_euler = (0.0, 0.0, math.pi)
    objs_by_name["pickup_stick"].location = (-0.85, -1.2, 0.0)
    objs_by_name["pickup_stone"].location = (0.15, -1.2, 0.0)

    cam_data = bpy.data.cameras.new("CloseupCam")
    cam_data.lens = 38.0
    cam_obj = bpy.data.objects.new("CloseupCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.05, -6.9, 1.65)
    direction = Vector((0.05, 0.0, 0.82)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = str(CLOSEUP_PATH)
    CLOSEUP_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)

    # Restore visibility and rotations for full showcase
    for obj in objs_by_name.values():
        set_hide_render_recursive(obj, False)
        obj.rotation_euler = (0.0, 0.0, 0.0)


def render_closeup_animals_and_trees(objs_by_name: dict[str, bpy.types.Object]) -> None:
    focus_names = [
        "animal_rabbit",
        "animal_deer",
        "animal_bear",
        "tree_node",
        "tree_oak",
        "tree_birch",
        "tree_autumn",
    ]
    for name, obj in objs_by_name.items():
        set_hide_render_recursive(obj, name not in focus_names)

    # Animals in foreground, angled 3/4 so faces, ears, antlers, tails, and claws are clear
    objs_by_name["animal_rabbit"].location = (-3.1, -3.2, 0.0)
    objs_by_name["animal_rabbit"].rotation_euler = (0.0, 0.0, -2.05)
    objs_by_name["animal_deer"].location = (-0.5, -3.0, 0.0)
    objs_by_name["animal_deer"].rotation_euler = (0.0, 0.0, -2.10)
    objs_by_name["animal_bear"].location = (2.7, -3.0, 0.0)
    objs_by_name["animal_bear"].rotation_euler = (0.0, 0.0, -2.15)

    # Four distinct tree species lined up behind the wildlife
    objs_by_name["tree_node"].location = (-6.2, 4.2, 0.0)
    objs_by_name["tree_oak"].location = (-2.1, 4.2, 0.0)
    objs_by_name["tree_birch"].location = (2.1, 4.2, 0.0)
    objs_by_name["tree_autumn"].location = (6.2, 4.2, 0.0)

    cam_data = bpy.data.cameras.new("AnimalsTreesCam")
    cam_data.lens = 30.0
    cam_obj = bpy.data.objects.new("AnimalsTreesCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.0, -13.2, 3.0)
    direction = Vector((0.0, 0.8, 1.9)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj

    scene = bpy.context.scene
    scene.render.filepath = str(ANIMALS_CLOSEUP_PATH)
    ANIMALS_CLOSEUP_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)

    for obj in objs_by_name.values():
        set_hide_render_recursive(obj, False)
        obj.rotation_euler = (0.0, 0.0, 0.0)


def build_showcase(objs_by_name: dict[str, bpy.types.Object]) -> None:
    floor_mat = make_textured_material("StudioFloor", None, (0.24, 0.36, 0.18, 1.0), roughness=0.92)
    create_mesh_part("StudioFloor", bm_box(52.0, 30.0, 0.2, -0.1), floor_mat, (0.8, 1.2, 0.0))
    setup_studio_environment()

    render_closeup_player_and_tools(objs_by_name)
    render_closeup_animals_and_trees(objs_by_name)

    positions = {
        "player_character": (-14.5, -4.5, 0.0),
        "fp_stone_axe": (-12.5, -4.5, 0.6),
        "fp_stone_sickle": (-11.65, -4.5, 0.6),
        "fp_bronze_axe": (-10.8, -4.5, 0.6),
        "fp_stone_pickaxe": (-9.1, -4.5, 0.6),
        "fp_bronze_pickaxe": (-7.4, -4.5, 0.6),
        "fp_spear": (-5.5, -4.5, 0.7),
        "fp_bronze_spear": (-3.5, -4.5, 0.7),
        "fp_bow": (-1.5, -4.5, 0.7),
        "fp_wood_shield": (-0.2, -4.5, 0.45),
        "fp_bronze_buckler": (0.8, -4.5, 0.45),
        "pickup_stick": (1.9, -4.5, 0.0),
        "pickup_stone": (3.1, -4.5, 0.0),
        "clutter_grass_tuft": (4.3, -4.5, 0.0),
        "clutter_fern": (5.5, -4.5, 0.0),
        "clutter_wildflower": (6.6, -4.5, 0.0),
        "clutter_bush": (7.8, -4.5, 0.0),
        "clutter_pebbles": (9.0, -4.5, 0.0),
        "animal_rabbit": (8.5, -4.5, 0.0),
        "animal_deer": (10.6, -4.5, 0.0),
        "animal_bear": (13.6, -4.5, 0.0),
        "smelter": (16.5, -4.5, 0.0),
        "tree_node": (-16.0, 4.5, 0.0),
        "tree_oak": (-11.6, 4.5, 0.0),
        "tree_birch": (-7.4, 4.5, 0.0),
        "tree_autumn": (-3.2, 4.5, 0.0),
        "stone_node": (0.8, 4.5, 0.0),
        "copper_node": (4.4, 4.5, 0.0),
        "tin_node": (8.0, 4.5, 0.0),
        "iron_node": (9.8, 1.0, 0.0),
        "territory_node": (11.6, 4.5, 0.0),
        "wall_wood": (15.6, 4.5, 0.0),
        "wall_bronze_stone": (19.6, 4.5, 0.0),
    }
    for name, pos in positions.items():
        objs_by_name[name].location = pos
    objs_by_name["player_character"].rotation_euler = (0.0, 0.0, math.pi)

    cam_data = bpy.data.cameras.new("ShowcaseCam")
    cam_data.lens = 28.0
    cam_obj = bpy.data.objects.new("ShowcaseCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.8, -23.0, 10.0)
    direction = Vector((0.8, 1.0, 1.4)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj

    bpy.context.scene.render.filepath = str(PREVIEW_PATH)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    bpy.ops.render.render(write_still=True)


def main() -> None:
    clear_scene()
    mats = {
        "wood_bark": make_textured_material("MatWoodBark", "wood_bark.png", roughness=0.88),
        "wood_plank": make_textured_material("MatWoodPlank", "wood_plank.png", roughness=0.82),
        "stone": make_textured_material("MatStone", "stone.png", roughness=0.88),
        "pickup_stone": make_textured_material("MatPickupStone", "stone.png", (1.35, 1.32, 1.24, 1.0), roughness=0.82),
        "stone_brick": make_textured_material("MatStoneBrick", "stone_brick.png", roughness=0.84),
        "bronze": make_textured_material("MatBronze", "bronze_metal.png", metallic=0.82, roughness=0.32),
        "hide": make_textured_material("MatHide", "hide_leather.png", roughness=0.78),
        "rabbit_fur": make_textured_material("MatRabbitFur", None, (0.38, 0.31, 0.25, 1.0), roughness=0.88),
        "deer_fur": make_textured_material("MatDeerFur", None, (0.38, 0.18, 0.07, 1.0), roughness=0.84),
        "bear_fur": make_textured_material("MatBearFur", None, (0.12, 0.065, 0.035, 1.0), roughness=0.90),
        "bear_snout": make_textured_material("MatBearSnout", None, (0.30, 0.20, 0.12, 1.0), roughness=0.85),
        "fur_white": make_textured_material("MatFurWhite", None, (0.92, 0.90, 0.85, 1.0), roughness=0.90),
        "antler": make_textured_material("MatAntler", None, (0.84, 0.78, 0.64, 1.0), roughness=0.72),
        "animal_eye": make_textured_material("MatAnimalEye", None, (0.06, 0.05, 0.05, 1.0), roughness=0.25),
        "pink_nose": make_textured_material("MatPinkNose", None, (0.86, 0.54, 0.56, 1.0), roughness=0.65),
        "birch_bark": make_textured_material("MatBirchBark", None, (0.84, 0.80, 0.72, 1.0), roughness=0.84),
        "foliage": make_textured_material("MatFoliage", "foliage.png", roughness=0.86),
        "foliage_oak": make_textured_material("MatFoliageOak", None, (0.18, 0.42, 0.13, 1.0), roughness=0.86),
        "foliage_birch": make_textured_material("MatFoliageBirch", None, (0.56, 0.66, 0.16, 1.0), roughness=0.84),
        "foliage_autumn": make_textured_material("MatFoliageAutumn", None, (0.84, 0.34, 0.08, 1.0), roughness=0.85),
        "foliage_autumn_deep": make_textured_material("MatFoliageAutumnDeep", None, (0.64, 0.15, 0.07, 1.0), roughness=0.85),
        "clutter_grass": make_textured_material("MatClutterGrass", None, (0.22, 0.46, 0.14, 1.0), roughness=0.86),
        "flower_yellow": make_textured_material("MatFlowerYellow", None, (0.96, 0.78, 0.14, 1.0), roughness=0.72),
        "flower_white": make_textured_material("MatFlowerWhite", None, (0.96, 0.94, 0.88, 1.0), roughness=0.75),
        "flower_violet": make_textured_material("MatFlowerViolet", None, (0.64, 0.42, 0.88, 1.0), roughness=0.74),
        "skin": make_textured_material("MatSkin", None, (0.48, 0.28, 0.18, 1.0), roughness=0.72),
        "team_neutral": make_textured_material("MatNodeCrystal", "node_neutral.png", metallic=0.1, roughness=0.3, emission_color=(0.85, 0.92, 1.0, 1.0), emission_strength=1.2),
        "ember": make_textured_material("MatEmber", None, (1.0, 0.42, 0.08, 1.0), roughness=0.5, emission_color=(1.0, 0.38, 0.06, 1.0), emission_strength=4.0),
    }

    mats.update({
        "sickle_wood": make_textured_material("SickleAsh", None, (0.30, 0.15, 0.059, 1.0), roughness=0.85),
        "sickle_lash": make_textured_material("SickleRawhide", None, (0.14, 0.067, 0.030, 1.0), roughness=0.91),
        "sickle_flint": make_textured_material("SickleFlint", None, (0.20, 0.22, 0.25, 1.0), roughness=0.65),
    })
    if "--sickle-only" in sys.argv:
        export_glb(build_fp_stone_sickle(mats), "fp_stone_sickle.glb")
        return

    builders = [
        ("player_character.glb", lambda: build_player_character(mats)),
        ("fp_stone_axe.glb", lambda: build_fp_stone_axe(mats)),
        ("fp_stone_sickle.glb", lambda: build_fp_stone_sickle(mats)),
        ("fp_bronze_axe.glb", lambda: build_fp_bronze_axe(mats)),
        ("fp_stone_pickaxe.glb", lambda: build_fp_stone_pickaxe(mats)),
        ("fp_bronze_pickaxe.glb", lambda: build_fp_bronze_pickaxe(mats)),
        ("fp_spear.glb", lambda: build_fp_spear(mats)),
        ("fp_bronze_spear.glb", lambda: build_fp_bronze_spear(mats)),
        ("fp_bow.glb", lambda: build_fp_bow(mats)),
        ("fp_wood_shield.glb", lambda: build_fp_wood_shield(mats)),
        ("fp_bronze_buckler.glb", lambda: build_fp_bronze_buckler(mats)),
        ("pickup_stick.glb", lambda: build_pickup_stick(mats)),
        ("pickup_stone.glb", lambda: build_pickup_stone(mats)),
        ("clutter_grass_tuft.glb", lambda: build_clutter_grass_tuft(mats)),
        ("clutter_fern.glb", lambda: build_clutter_fern(mats)),
        ("clutter_wildflower.glb", lambda: build_clutter_wildflower(mats)),
        ("clutter_bush.glb", lambda: build_clutter_bush(mats)),
        ("clutter_pebbles.glb", lambda: build_clutter_pebbles(mats)),
        ("animal_rabbit.glb", lambda: build_animal_rabbit(mats)),
        ("animal_deer.glb", lambda: build_animal_deer(mats)),
        ("animal_bear.glb", lambda: build_animal_bear(mats)),
        ("smelter.glb", lambda: build_smelter(mats)),
        ("tree_node.glb", lambda: build_tree_node(mats)),
        ("tree_oak.glb", lambda: build_tree_oak(mats)),
        ("tree_birch.glb", lambda: build_tree_birch(mats)),
        ("tree_autumn.glb", lambda: build_tree_autumn(mats)),
        ("stone_node.glb", lambda: build_boulder("stone")),
        ("copper_node.glb", lambda: build_boulder("copper")),
        ("tin_node.glb", lambda: build_boulder("tin")),
        ("iron_node.glb", lambda: build_boulder("iron")),
        ("territory_node.glb", lambda: build_territory_node(mats)),
        ("wall_wood.glb", lambda: build_wall_wood(mats)),
        ("wall_bronze_stone.glb", lambda: build_wall_bronze_stone(mats)),
    ]

    if "--mineral" in sys.argv:
        kind = sys.argv[sys.argv.index("--mineral") + 1]
        export_glb(build_boulder(kind), kind + "_node.glb")
        return

    if "--wildlife-only" in sys.argv:
        for filename, fn in builders:
            if filename in ("animal_rabbit.glb", "animal_deer.glb"):
                animal = fn()
                export_glb(animal, filename)
                if filename == "animal_rabbit.glb":
                    animal.location.x = 0.78
        bpy.ops.object.select_all(action="DESELECT")
        for area in bpy.context.screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.region_3d.view_distance = 3.4
                space.region_3d.view_location = (0.3, 0.0, 0.74)
                space.shading.color_type = "MATERIAL"
        bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH.with_name("wildlife.blend")))
        return

    objs_by_name = {}
    for filename, fn in builders:
        obj = fn()
        export_glb(obj, filename)
        objs_by_name[Path(filename).stem] = obj
        print(f"Exported {filename}")

    build_showcase(objs_by_name)
    print(f"Saved blend file to {BLEND_PATH} and rendered closeup + showcase previews")


if __name__ == "__main__":
    main()
