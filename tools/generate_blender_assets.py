"""Generate all 13 Conquestlands 3D assets in Blender 5.2.3 LTS.

Outputs:
- game/assets/models/*.glb (13 glTF Binary files)
- art/blender/conquestlands_assets.blend
- art/blender/previews/asset_showcase.png
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Matrix


ROOT = Path(__file__).resolve().parent.parent
TEX_DIR = ROOT / "game" / "assets" / "textures"
MODEL_DIR = ROOT / "game" / "assets" / "models"
BLEND_PATH = ROOT / "art" / "blender" / "conquestlands_assets.blend"
PREVIEW_PATH = ROOT / "art" / "blender" / "previews" / "asset_showcase.png"


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_textured_material(
    name: str,
    tex_filename: str | None = None,
    tint: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
    metallic: float = 0.0,
    roughness: float = 0.75,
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
            tex_node.location = (-360, 260)
            if tint != (1.0, 1.0, 1.0, 1.0):
                mix = nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                mix.inputs[7].default_value = tint
                mix.location = (-140, 260)
                links.new(tex_node.outputs["Color"], mix.inputs[6])
                links.new(mix.outputs[2], bsdf.inputs["Base Color"])
            else:
                links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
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
    smart_uv_object(obj)
    return obj


def bm_box(sx: float, sy: float, sz: float, center_z: float = 0.0) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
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


def join_parts(parts: list[bpy.types.Object], final_name: str, origin_at_z0: bool = False) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = final_name
    obj.data.name = final_name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if origin_at_z0:
        min_z = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
        for v in obj.data.vertices:
            v.co.z -= min_z
    return obj


def export_glb(obj: bpy.types.Object, filename: str) -> None:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    out_path = MODEL_DIR / filename
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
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
# ASSET BUILDERS
# ==============================================================================

def build_player_character(mats: dict) -> bpy.types.Object:
    parts = []
    # Boots & legs (feet at z=0)
    for sx in (-0.13, 0.13):
        parts.append(create_mesh_part("leg", bm_cylinder(0.085, 0.095, 0.78, 10, 0.39), mats["hide"], (sx, 0.0, 0.0)))
        parts.append(create_mesh_part("boot", bm_box(0.16, 0.24, 0.12, 0.06), mats["wood_bark"], (sx, 0.03, 0.0)))
    # Torso & belt
    parts.append(create_mesh_part("torso", bm_box(0.46, 0.26, 0.56, 1.06), mats["hide"], (0.0, 0.0, 0.0)))
    parts.append(create_mesh_part("belt", bm_box(0.49, 0.29, 0.10, 0.83), mats["bronze"], (0.0, 0.0, 0.0)))
    # Shoulders & arms
    for sx in (-0.31, 0.31):
        parts.append(create_mesh_part("arm", bm_cylinder(0.065, 0.075, 0.54, 8, 1.04), mats["skin"], (sx, 0.0, 0.0)))
        parts.append(create_mesh_part("pauldron", bm_box(0.16, 0.22, 0.14, 1.31), mats["hide"], (sx, 0.0, 0.0)))
    # Neck & head
    parts.append(create_mesh_part("neck", bm_cylinder(0.07, 0.07, 0.12, 8, 1.38), mats["skin"]))
    parts.append(create_mesh_part("head", bm_box(0.26, 0.26, 0.28, 1.56), mats["skin"]))
    # Visor/brow band indicating +Y front (becomes -Z in Godot)
    parts.append(create_mesh_part("headband", bm_box(0.27, 0.27, 0.07, 1.62), mats["team_neutral"], (0.0, 0.01, 0.0)))
    return join_parts(parts, "player_character", origin_at_z0=True)


def build_fp_stone_axe(mats: dict) -> bpy.types.Object:
    parts = []
    # Wooden handle oriented mostly upright (+Z) tilted slightly forward (+Y)
    parts.append(create_mesh_part("handle", bm_cylinder(0.024, 0.028, 0.62, 10, 0.22), mats["wood_plank"], (0.0, 0.0, 0.0), (0.18, 0.0, 0.0)))
    # Lashed collar
    parts.append(create_mesh_part("lashing", bm_box(0.075, 0.09, 0.08, 0.44), mats["hide"], (0.0, -0.07, 0.0)))
    # Wedge stone axe head extending forward (+Y)
    parts.append(create_mesh_part("blade", bm_box(0.055, 0.24, 0.13, 0.46), mats["stone"], (0.0, 0.02, 0.0)))
    return join_parts(parts, "fp_stone_axe")


def build_fp_spear(mats: dict) -> bpy.types.Object:
    parts = []
    # Long shaft along +Y (tilt cylinder 90 deg around X)
    parts.append(create_mesh_part("shaft", bm_cylinder(0.022, 0.022, 1.45, 10, 0.0), mats["wood_plank"], (0.0, 0.45, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("wrap", bm_cylinder(0.032, 0.032, 0.12, 10, 0.0), mats["hide"], (0.0, 1.14, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    # Sharp spearhead pointing +Y
    parts.append(create_mesh_part("tip", bm_cylinder(0.055, 0.004, 0.28, 6, 0.0), mats["stone"], (0.0, 1.32, 0.0), (-math.pi / 2.0, 0.0, 0.0)))
    return join_parts(parts, "fp_spear")


def build_fp_bow(mats: dict) -> bpy.types.Object:
    parts = []
    # Riser grip
    parts.append(create_mesh_part("riser", bm_box(0.035, 0.045, 0.24, 0.0), mats["hide"], (0.0, 0.06, 0.0)))
    # Upper & lower curved limbs
    parts.append(create_mesh_part("limb_top", bm_box(0.028, 0.04, 0.42, 0.0), mats["wood_plank"], (0.0, 0.01, 0.30), (-0.32, 0.0, 0.0)))
    parts.append(create_mesh_part("limb_bot", bm_box(0.028, 0.04, 0.42, 0.0), mats["wood_plank"], (0.0, 0.01, -0.30), (0.32, 0.0, 0.0)))
    # Bowstring
    parts.append(create_mesh_part("string", bm_cylinder(0.005, 0.005, 0.96, 6, 0.0), mats["hide"], (0.0, -0.07, 0.0)))
    # Nocked arrow pointing +Y
    parts.append(create_mesh_part("arrow_shaft", bm_cylinder(0.009, 0.009, 0.65, 6, 0.0), mats["wood_plank"], (0.03, 0.18, 0.02), (-math.pi / 2.0, 0.0, 0.0)))
    parts.append(create_mesh_part("arrow_head", bm_cylinder(0.024, 0.002, 0.10, 4, 0.0), mats["stone"], (0.03, 0.54, 0.02), (-math.pi / 2.0, 0.0, 0.0)))
    return join_parts(parts, "fp_bow")


def build_tree_node(mats: dict) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("trunk", bm_cylinder(0.42, 0.22, 2.4, 10, 1.2), mats["wood_bark"]))
    parts.append(create_mesh_part("foliage_1", bm_cylinder(1.85, 0.35, 1.8, 9, 2.6), mats["foliage"]))
    parts.append(create_mesh_part("foliage_2", bm_cylinder(1.45, 0.25, 1.6, 9, 3.8), mats["foliage"]))
    parts.append(create_mesh_part("foliage_3", bm_cylinder(1.05, 0.05, 1.5, 8, 4.9), mats["foliage"]))
    return join_parts(parts, "tree_node", origin_at_z0=True)


def build_boulder_cluster(name: str, base_mat: bpy.types.Material, accent_mat: bpy.types.Material | None, seed: int) -> bpy.types.Object:
    parts = []
    parts.append(create_mesh_part("main_rock", bm_icosphere(1.05, 2, (1.15, 0.95, 0.82), 0.18, seed), base_mat, (0.0, 0.0, 0.72)))
    parts.append(create_mesh_part("side_rock_a", bm_icosphere(0.65, 1, (1.1, 1.0, 0.8), 0.2, seed + 1), base_mat, (0.75, 0.35, 0.45)))
    parts.append(create_mesh_part("side_rock_b", bm_icosphere(0.58, 1, (1.0, 1.15, 0.75), 0.2, seed + 2), base_mat, (-0.68, -0.35, 0.42)))
    if accent_mat:
        offsets = [
            ((0.52, 0.55, 1.15), (0.35, -0.55, 0.2)),
            ((-0.58, 0.38, 1.05), (-0.45, 0.50, -0.2)),
            ((0.22, -0.68, 0.92), (0.65, 0.25, 0.4)),
            ((-0.12, 0.02, 1.56), (0.12, 0.18, 0.0)),
            ((0.88, -0.15, 0.72), (0.20, -0.75, 0.1)),
        ]
        for idx, (loc, rot) in enumerate(offsets):
            parts.append(create_mesh_part(f"ore_{idx}", bm_cylinder(0.28, 0.05, 0.72, 5, 0.0), accent_mat, loc, rot))
    return join_parts(parts, name, origin_at_z0=True)


def build_hide_cache(mats: dict) -> bpy.types.Object:
    parts = []
    # Wooden tanning A-frame posts + crossbar + stretched animal hide sheet
    for sx in (-0.65, 0.65):
        parts.append(create_mesh_part("post_l", bm_cylinder(0.055, 0.045, 1.45, 8, 0.72), mats["wood_plank"], (sx, -0.22, 0.0), (0.18, 0.0, 0.0)))
        parts.append(create_mesh_part("post_r", bm_cylinder(0.055, 0.045, 1.45, 8, 0.72), mats["wood_plank"], (sx, 0.22, 0.0), (-0.18, 0.0, 0.0)))
    parts.append(create_mesh_part("top_bar", bm_cylinder(0.05, 0.05, 1.65, 8, 0.0), mats["wood_plank"], (0.0, 0.0, 1.32), (0.0, math.pi / 2.0, 0.0)))
    parts.append(create_mesh_part("bot_bar", bm_cylinder(0.04, 0.04, 1.55, 8, 0.0), mats["wood_plank"], (0.0, 0.0, 0.35), (0.0, math.pi / 2.0, 0.0)))
    parts.append(create_mesh_part("hide_sheet", bm_box(1.15, 0.06, 0.92, 0.85), mats["hide"], (0.0, 0.0, 0.0)))
    # Side crate
    parts.append(create_mesh_part("crate", bm_box(0.45, 0.45, 0.40, 0.20), mats["wood_bark"], (0.95, 0.15, 0.0)))
    return join_parts(parts, "hide_cache", origin_at_z0=True)


def build_territory_node(mats: dict) -> bpy.types.Object:
    parts = []
    # Stepped octagonal/cylinder stone pedestal
    parts.append(create_mesh_part("base_step1", bm_cylinder(1.55, 1.40, 0.38, 8, 0.19), mats["stone_brick"]))
    parts.append(create_mesh_part("base_step2", bm_cylinder(1.12, 0.95, 0.42, 8, 0.59), mats["stone_brick"]))
    # Carved tapered stone obelisk
    parts.append(create_mesh_part("obelisk", bm_cylinder(0.55, 0.28, 2.35, 4, 1.97), mats["stone"], (0.0, 0.0, 0.0), (0.0, 0.0, math.pi / 4.0)))
    # Bronze collar
    parts.append(create_mesh_part("collar", bm_cylinder(0.42, 0.42, 0.20, 8, 3.12), mats["bronze"]))
    # Hovering claim crystal
    parts.append(create_mesh_part("crystal_top", bm_cylinder(0.28, 0.02, 0.55, 6, 3.92), mats["team_neutral"]))
    parts.append(create_mesh_part("crystal_bot", bm_cylinder(0.02, 0.28, 0.40, 6, 3.45), mats["team_neutral"]))
    return join_parts(parts, "territory_node", origin_at_z0=True)


def build_wall_wood(mats: dict) -> bpy.types.Object:
    parts = []
    # 7 sharpened vertical palisade logs spanning 3.2m wide
    count = 7
    width = 3.2
    step = width / count
    for i in range(count):
        x = -width / 2.0 + step * (i + 0.5)
        h = 2.65 + (0.18 if i % 2 == 0 else 0.0)
        parts.append(create_mesh_part(f"log_{i}", bm_cylinder(0.23, 0.21, h - 0.35, 8, (h - 0.35) * 0.5), mats["wood_plank"], (x, 0.0, 0.0)))
        parts.append(create_mesh_part(f"tip_{i}", bm_cylinder(0.21, 0.02, 0.38, 8, h - 0.16), mats["wood_plank"], (x, 0.0, 0.0)))
    # Two horizontal crossbeams
    parts.append(create_mesh_part("beam_low", bm_box(3.22, 0.56, 0.18, 0.72), mats["wood_bark"]))
    parts.append(create_mesh_part("beam_high", bm_box(3.22, 0.56, 0.18, 1.92), mats["wood_bark"]))
    return join_parts(parts, "wall_wood", origin_at_z0=True)


def build_wall_bronze_stone(mats: dict) -> bpy.types.Object:
    parts = []
    # Main fortified stone masonry body
    parts.append(create_mesh_part("wall_body", bm_box(3.20, 0.68, 2.60, 1.30), mats["stone_brick"]))
    # Bronze horizontal reinforcement bands
    parts.append(create_mesh_part("band_low", bm_box(3.26, 0.74, 0.18, 0.55), mats["bronze"]))
    parts.append(create_mesh_part("band_high", bm_box(3.26, 0.74, 0.20, 2.48), mats["bronze"]))
    # Crenellations / battlements along top
    for sx in (-1.15, 0.0, 1.15):
        parts.append(create_mesh_part("merlon", bm_box(0.68, 0.72, 0.52, 2.86), mats["stone_brick"], (sx, 0.0, 0.0)))
    return join_parts(parts, "wall_bronze_stone", origin_at_z0=True)


def build_smelter(mats: dict) -> bpy.types.Object:
    parts = []
    # Stone hearth base
    parts.append(create_mesh_part("hearth", bm_cylinder(0.84, 0.78, 0.52, 10, 0.26), mats["stone_brick"]))
    # Domed furnace body
    parts.append(create_mesh_part("dome", bm_cylinder(0.76, 0.36, 1.08, 10, 1.05), mats["stone"]))
    # Chimney
    parts.append(create_mesh_part("chimney", bm_cylinder(0.28, 0.24, 0.55, 8, 1.82), mats["stone_brick"]))
    # Bronze rim & framed firebox arch on -Y front (also mirrored on +Y? Keep +Y as front)
    parts.append(create_mesh_part("chimney_ring", bm_cylinder(0.31, 0.31, 0.10, 8, 2.06), mats["bronze"]))
    parts.append(create_mesh_part("arch_frame", bm_box(0.64, 0.30, 0.54, 0.60), mats["stone_brick"], (0.0, -0.62, 0.0)))
    parts.append(create_mesh_part("firebox", bm_box(0.42, 0.18, 0.34, 0.54), mats["ember"], (0.0, -0.70, 0.0)))
    return join_parts(parts, "smelter", origin_at_z0=True)


# ==============================================================================
# MAIN & SHOWCASE RENDER
# ==============================================================================

def build_showcase(objects: list[bpy.types.Object]) -> None:
    # Arrange all 13 objects cleanly facing -Y camera, well inside 16:9 frame
    positions = [
        (-9.5, -2.5, 0.0),   # player_character
        (-6.2, -2.5, 0.6),   # fp_stone_axe
        (-3.2, -2.5, 0.7),   # fp_spear
        (0.0, -2.5, 0.7),    # fp_bow
        (3.4, -2.5, 0.0),    # hide_cache
        (7.4, -2.5, 0.0),    # smelter
        (-11.0, 4.0, 0.0),   # tree_node
        (-7.2, 4.0, 0.0),    # stone_node
        (-3.6, 4.0, 0.0),    # copper_node
        (0.0, 4.0, 0.0),     # tin_node
        (4.0, 4.0, 0.0),     # territory_node
        (8.4, 4.0, 0.0),     # wall_wood
        (12.8, 4.0, 0.0),    # wall_bronze_stone
    ]
    for obj, pos in zip(objects, positions):
        obj.location = pos

    # Studio floor
    floor_mat = make_textured_material("StudioFloor", "grass.png", (0.75, 0.80, 0.75, 1.0), roughness=0.9)
    floor = create_mesh_part("StudioFloor", bm_box(42.0, 24.0, 0.2, -0.1), floor_mat, (0.8, 1.0, 0.0))
    floor.hide_render = False

    # World sky lighting
    world = bpy.data.worlds.new("StudioWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.35, 0.48, 0.65, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    # Key Sun + Fill Light
    sun_data = bpy.data.lights.new("KeySun", type="SUN")
    sun_data.energy = 3.2
    sun_obj = bpy.data.objects.new("KeySun", sun_data)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (-0.65, 0.25, 0.55)

    fill_data = bpy.data.lights.new("FillArea", type="AREA")
    fill_data.energy = 700.0
    fill_data.size = 16.0
    fill_obj = bpy.data.objects.new("FillArea", fill_data)
    bpy.context.collection.objects.link(fill_obj)
    fill_obj.location = (-5.0, -14.0, 10.0)
    fill_obj.rotation_euler = (-0.9, 0.0, 0.3)

    # Camera at -Y looking toward +Y so -X is left and +X is right, framing all 13 assets
    cam_data = bpy.data.cameras.new("ShowcaseCam")
    cam_data.lens = 28.0
    cam_obj = bpy.data.objects.new("ShowcaseCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.9, -22.0, 9.6)
    direction = Vector((0.9, 1.2, 1.4)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = str(PREVIEW_PATH)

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
        "stone_brick": make_textured_material("MatStoneBrick", "stone_brick.png", roughness=0.84),
        "copper": make_textured_material("MatCopper", "copper_ore.png", metallic=0.35, roughness=0.62),
        "copper_crystal": make_textured_material("MatCopperCrystal", None, (0.88, 0.44, 0.16, 1.0), metallic=0.75, roughness=0.35),
        "tin": make_textured_material("MatTin", "tin_ore.png", metallic=0.35, roughness=0.60),
        "tin_crystal": make_textured_material("MatTinCrystal", None, (0.78, 0.86, 0.94, 1.0), metallic=0.85, roughness=0.28),
        "bronze": make_textured_material("MatBronze", "bronze_metal.png", metallic=0.80, roughness=0.35),
        "hide": make_textured_material("MatHide", "hide_leather.png", roughness=0.78),
        "foliage": make_textured_material("MatFoliage", "grass.png", (0.55, 0.82, 0.48, 1.0), roughness=0.86),
        "skin": make_textured_material("MatSkin", None, (0.84, 0.64, 0.50, 1.0), roughness=0.75),
        "team_neutral": make_textured_material("MatNodeCrystal", "node_neutral.png", metallic=0.1, roughness=0.25, emission_color=(0.85, 0.92, 1.0, 1.0), emission_strength=1.5),
        "ember": make_textured_material("MatEmber", None, (1.0, 0.42, 0.08, 1.0), roughness=0.5, emission_color=(1.0, 0.38, 0.06, 1.0), emission_strength=4.0),
    }

    builders = [
        ("player_character.glb", lambda: build_player_character(mats)),
        ("fp_stone_axe.glb", lambda: build_fp_stone_axe(mats)),
        ("fp_spear.glb", lambda: build_fp_spear(mats)),
        ("fp_bow.glb", lambda: build_fp_bow(mats)),
        ("hide_cache.glb", lambda: build_hide_cache(mats)),
        ("smelter.glb", lambda: build_smelter(mats)),
        ("tree_node.glb", lambda: build_tree_node(mats)),
        ("stone_node.glb", lambda: build_boulder_cluster("stone_node", mats["stone"], None, 11)),
        ("copper_node.glb", lambda: build_boulder_cluster("copper_node", mats["copper"], mats["copper_crystal"], 22)),
        ("tin_node.glb", lambda: build_boulder_cluster("tin_node", mats["tin"], mats["tin_crystal"], 33)),
        ("territory_node.glb", lambda: build_territory_node(mats)),
        ("wall_wood.glb", lambda: build_wall_wood(mats)),
        ("wall_bronze_stone.glb", lambda: build_wall_bronze_stone(mats)),
    ]

    built_objects = []
    for filename, fn in builders:
        obj = fn()
        export_glb(obj, filename)
        built_objects.append(obj)
        print(f"Exported {filename}")

    build_showcase(built_objects)
    print(f"Saved blend file to {BLEND_PATH} and rendered preview to {PREVIEW_PATH}")


if __name__ == "__main__":
    main()
