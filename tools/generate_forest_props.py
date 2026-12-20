"""Generate 6 Appalachian forest-floor & understory PBR GLB props in Blender 5.2.

Outputs (in game/assets/models/):
- forest_shrub.glb       (multi-stemmed mountain laurel / woodland shrub, ~1.4m base height)
- forest_log.glb         (decaying mossy fallen hardwood log, ~3.4m long, bottom at z=0)
- forest_branches.glb    (scattered fallen dead branches & forked twigs, ~1.8m span)
- forest_rock_small.glb  (cluster of 2-3 small mossy shale forest-floor stones)
- forest_outcrop.glb     (larger stratified mossy sandstone outcrop with embedded skirt)
- forest_mushroom.glb    (small cluster of 5 cream/tan/amber woodland mushrooms)
"""
import math
import random
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

ROOT = Path(__file__).resolve().parent.parent
TEX_DIR = ROOT / "game" / "assets" / "textures"
COSMO_DIR = ROOT / "game" / "assets" / "models" / "cosmo_trees"
MODEL_DIR = ROOT / "game" / "assets" / "models"


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, tex_path: Path | None = None, normal_path: Path | None = None,
             tint=(1.0, 1.0, 1.0, 1.0), roughness: float = 0.88, alpha_clip: bool = False) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    if tex_path and tex_path.exists():
        img = bpy.data.images.load(str(tex_path), check_existing=True)
        tnode = nt.nodes.new("ShaderNodeTexImage")
        tnode.image = img
        if tint != (1.0, 1.0, 1.0, 1.0):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[7].default_value = tint
            nt.links.new(tnode.outputs["Color"], mix.inputs[6])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tnode.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_clip:
            nt.links.new(tnode.outputs["Alpha"], bsdf.inputs["Alpha"])
            mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else "OPAQUE"
            if hasattr(mat, "alpha_threshold"):
                mat.alpha_threshold = 0.35
            mat.use_backface_culling = False
        if normal_path and normal_path.exists():
            nimg = bpy.data.images.load(str(normal_path), check_existing=True)
            nimg.colorspace_settings.name = "Non-Color"
            nnode = nt.nodes.new("ShaderNodeTexImage")
            nnode.image = nimg
            nmap = nt.nodes.new("ShaderNodeNormalMap")
            nmap.inputs["Strength"].default_value = 0.85
            nt.links.new(nnode.outputs["Color"], nmap.inputs["Color"])
            nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        bsdf.inputs["Base Color"].default_value = tint
    return mat


def make_obj(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material, do_smart_uv: bool = True) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    if do_smart_uv:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
        bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def export_glb(filename: str) -> None:
    out = MODEL_DIR / filename
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(out),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    print(f"Exported {out.name} ({out.stat().st_size / 1024.0:.1f} KB)")


def add_branch_tube(bm: bmesh.types.BMesh, pts: list[Vector], radii: list[float], sides: int = 6) -> None:
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            fwd = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            fwd = (pts[-1] - pts[-2]).normalized()
        else:
            fwd = (pts[i + 1] - pts[i - 1]).normalized()
        up = Vector((0, 0, 1)) if abs(fwd.z) < 0.92 else Vector((1, 0, 0))
        right = fwd.cross(up).normalized()
        bnorm = right.cross(fwd).normalized()
        r = radii[i]
        ring = []
        for s in range(sides):
            a = (s / sides) * math.tau
            v = bm.verts.new(p + (right * math.cos(a) + bnorm * math.sin(a)) * r)
            ring.append(v)
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(rings[-1])


def build_shrub() -> None:
    clear_scene()
    rng = random.Random(1101)
    bark_mat = make_mat("ShrubBark", TEX_DIR / "wood_bark.png", TEX_DIR / "wood_bark_normal.png",
                        tint=(0.56, 0.48, 0.40, 1.0), roughness=0.92)
    leaf_tex = COSMO_DIR / "leaf_beech.png"
    leaf_mat = make_mat("ShrubLeaf", leaf_tex, tint=(0.68, 0.78, 0.56, 1.0), roughness=0.72, alpha_clip=True)

    # Crooked woody multi-stem base (7 stems radiating upward/outward)
    bm_wood = bmesh.new()
    tips = []
    for i in range(7):
        ang = (i / 7.0) * math.tau + rng.uniform(-0.28, 0.28)
        tilt = rng.uniform(0.32, 0.78)
        ln = rng.uniform(0.72, 1.28)
        p0 = Vector((math.cos(ang) * 0.08, math.sin(ang) * 0.08, -0.05))
        p1 = p0 + Vector((math.cos(ang) * ln * 0.35 * tilt, math.sin(ang) * ln * 0.35 * tilt, ln * 0.46))
        p2 = p1 + Vector((math.cos(ang + rng.uniform(-0.3, 0.3)) * ln * 0.45 * tilt,
                          math.sin(ang + rng.uniform(-0.3, 0.3)) * ln * 0.45 * tilt, ln * 0.48))
        add_branch_tube(bm_wood, [p0, p1, p2], [0.036, 0.022, 0.011], sides=5)
        tips.append((p1, ang))
        tips.append((p2, ang))
    make_obj("ShrubStems", bm_wood, bark_mat)

    # Crossed leafy cards with proper [0..1] UVs so leaf_beech silhouette clips cleanly
    bm_leaf = bmesh.new()
    uv_layer = bm_leaf.loops.layers.uv.new("UVMap")
    for (pt, ang) in tips:
        for c_i in range(2):
            c_ang = ang + c_i * (math.pi * 0.5) + rng.uniform(-0.35, 0.35)
            pitch = rng.uniform(-0.48, 0.38)
            sz = rng.uniform(0.68, 0.96)
            rot = Euler((pitch, rng.uniform(-0.32, 0.32), c_ang)).to_matrix()
            corners = [
                Vector((-sz * 0.5, 0.0, -sz * 0.18)),
                Vector((sz * 0.5, 0.0, -sz * 0.18)),
                Vector((sz * 0.5, 0.0, sz * 0.82)),
                Vector((-sz * 0.5, 0.0, sz * 0.82)),
            ]
            uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
            verts = [bm_leaf.verts.new(pt + rot @ c) for c in corners]
            face = bm_leaf.faces.new(verts)
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv
    make_obj("ShrubFoliage", bm_leaf, leaf_mat, do_smart_uv=False)
    export_glb("forest_shrub.glb")


def build_log() -> None:
    clear_scene()
    rng = random.Random(2202)
    bark_mat = make_mat("LogBark", TEX_DIR / "wood_bark.png", TEX_DIR / "wood_bark_normal.png",
                        tint=(0.55, 0.46, 0.36, 1.0), roughness=0.94)
    moss_mat = make_mat("LogMoss", None, tint=(0.14, 0.24, 0.09, 1.0), roughness=0.96)

    bm = bmesh.new()
    segs = 8
    sides = 10
    length = 3.4
    rings = []
    for i in range(segs + 1):
        t = i / segs
        x = (t - 0.5) * length
        y = math.sin(t * math.pi * 1.3) * 0.12
        r_base = 0.27 * (1.0 - t * 0.24)
        z_c = r_base * 0.72
        ring = []
        for s in range(sides):
            a = (s / sides) * math.tau
            bump = 1.0 + rng.uniform(-0.08, 0.08)
            vy = y + math.cos(a) * r_base * bump
            vz = z_c + math.sin(a) * r_base * 0.88 * bump
            # Flatten bottom slightly so it settles into humus soil
            if vz < -0.06:
                vz = -0.06
            ring.append(bm.verts.new(Vector((x, vy, vz))))
        rings.append(ring)
    for i in range(segs):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r1[s], r1[sn], r0[sn]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    # One broken side stub branch
    add_branch_tube(bm, [Vector((-0.3, 0.12, 0.22)), Vector((-0.15, 0.38, 0.38)), Vector((-0.02, 0.56, 0.44))], [0.09, 0.06, 0.04], sides=6)
    make_obj("DecayingLog", bm, bark_mat)

    # Velvety moss pads draped along the top surface
    bm_moss = bmesh.new()
    for mx, my, mw, ml in [(-0.85, 0.05, 0.28, 0.55), (0.15, 0.04, 0.26, 0.68), (0.95, -0.05, 0.22, 0.44)]:
        ret = bmesh.ops.create_icosphere(bm_moss, subdivisions=1, radius=1.0)
        for v in ret["verts"]:
            v.co.x = mx + v.co.x * ml
            v.co.y = my + v.co.y * mw
            v.co.z = 0.33 + max(-0.04, v.co.z * 0.09)
    make_obj("LogMossPads", bm_moss, moss_mat)
    export_glb("forest_log.glb")


def build_branches() -> None:
    clear_scene()
    rng = random.Random(3303)
    bark_mat = make_mat("BranchBark", COSMO_DIR / "bark_dead.png", TEX_DIR / "wood_bark_normal.png",
                        tint=(0.68, 0.60, 0.50, 1.0), roughness=0.95)
    bm = bmesh.new()
    # 3 scattered weathered forked branches lying flat
    specs = [
        (Vector((-0.85, -0.18, 0.02)), 0.22, 1.55, 0.040),
        (Vector((-0.25, 0.42, 0.02)), -0.68, 1.22, 0.030),
        (Vector((0.20, -0.45, 0.02)), 1.05, 1.05, 0.024),
    ]
    for start, ang, ln, rad in specs:
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        perp = Vector((-d.y, d.x, 0.0))
        p0 = start
        p1 = p0 + d * (ln * 0.38) + perp * rng.uniform(-0.08, 0.08) + Vector((0, 0, 0.025))
        p2 = p1 + d * (ln * 0.35) + perp * rng.uniform(-0.10, 0.10) + Vector((0, 0, 0.015))
        p3 = p2 + d * (ln * 0.27) + Vector((0, 0, 0.03))
        add_branch_tube(bm, [p0, p1, p2, p3], [rad, rad * 0.78, rad * 0.56, rad * 0.28], sides=5)
        # Side fork twig
        fang = ang + rng.choice([-0.68, 0.68])
        fd = Vector((math.cos(fang), math.sin(fang), 0.0))
        add_branch_tube(bm, [p1, p1 + fd * (ln * 0.24) + Vector((0, 0, 0.03)), p1 + fd * (ln * 0.42) + Vector((0, 0, 0.07))],
                        [rad * 0.58, rad * 0.36, rad * 0.18], sides=4)
    make_obj("FallenBranches", bm, bark_mat)
    export_glb("forest_branches.glb")


def build_rock_small() -> None:
    clear_scene()
    rng = random.Random(4404)
    rock_mat = make_mat("ForestRock", TEX_DIR / "stone.png", TEX_DIR / "stone_normal.png",
                        tint=(0.66, 0.66, 0.62, 1.0), roughness=0.88)
    moss_mat = make_mat("RockMoss", None, tint=(0.15, 0.25, 0.10, 1.0), roughness=0.96)
    bm = bmesh.new()
    stones = [
        (Vector((0.0, 0.0, 0.05)), (0.28, 0.22, 0.15)),
        (Vector((0.28, 0.14, 0.03)), (0.18, 0.15, 0.11)),
        (Vector((-0.24, 0.16, 0.02)), (0.14, 0.13, 0.09)),
    ]
    for pos, sc in stones:
        ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
        for v in ret["verts"]:
            n = 1.0 + rng.uniform(-0.22, 0.22)
            v.co.x = pos.x + v.co.x * sc[0] * n
            v.co.y = pos.y + v.co.y * sc[1] * n
            vz = v.co.z * sc[2] * n
            v.co.z = pos.z + (vz if vz > -0.08 else -0.08)
    make_obj("ForestSmallRocks", bm, rock_mat)

    bm_m = bmesh.new()
    ret = bmesh.ops.create_icosphere(bm_m, subdivisions=1, radius=1.0)
    for v in ret["verts"]:
        v.co.x = v.co.x * 0.20
        v.co.y = v.co.y * 0.14
        v.co.z = 0.17 + max(-0.02, v.co.z * 0.04)
    make_obj("SmallRockMoss", bm_m, moss_mat)
    export_glb("forest_rock_small.glb")


def build_outcrop() -> None:
    clear_scene()
    rng = random.Random(5505)
    rock_mat = make_mat("OutcropRock", TEX_DIR / "stone.png", TEX_DIR / "stone_normal.png",
                        tint=(0.62, 0.61, 0.57, 1.0), roughness=0.90)
    moss_mat = make_mat("OutcropMoss", None, tint=(0.14, 0.24, 0.09, 1.0), roughness=0.96)
    bm = bmesh.new()
    # Stratified Appalachian sandstone ledges with deep embedded skirt (-0.55m)
    slabs = [
        (Vector((0.0, 0.0, 0.20)), (1.95, 1.25, 0.95)),
        (Vector((-0.85, 0.35, 0.05)), (1.15, 0.95, 0.72)),
        (Vector((0.95, -0.25, 0.42)), (1.25, 0.88, 1.08)),
    ]
    for pos, sc in slabs:
        ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        for v in ret["verts"]:
            strata = 1.0 + 0.10 * math.sin(v.co.z * 8.0)
            jit = rng.uniform(-0.12, 0.12)
            v.co.x = pos.x + v.co.x * sc[0] * (strata + jit)
            v.co.y = pos.y + v.co.y * sc[1] * (strata + jit)
            vz = v.co.z * sc[2]
            if vz > 0.35:
                vz = 0.35 + (vz - 0.35) * 0.55
            v.co.z = max(-0.55, pos.z + vz)
    make_obj("RockOutcrop", bm, rock_mat)

    bm_m = bmesh.new()
    for mx, my, mz, rx, ry in [(0.0, 0.0, 0.95, 1.05, 0.68), (0.95, -0.25, 1.22, 0.65, 0.45)]:
        ret = bmesh.ops.create_icosphere(bm_m, subdivisions=1, radius=1.0)
        for v in ret["verts"]:
            v.co.x = mx + v.co.x * rx
            v.co.y = my + v.co.y * ry
            v.co.z = mz + max(-0.04, v.co.z * 0.10)
    make_obj("OutcropMoss", bm_m, moss_mat)
    export_glb("forest_outcrop.glb")


def build_mushroom() -> None:
    clear_scene()
    stem_mat = make_mat("MushStem", None, tint=(0.76, 0.70, 0.58, 1.0), roughness=0.85)
    cap_mat = make_mat("MushCap", None, tint=(0.64, 0.40, 0.19, 1.0), roughness=0.68)
    bm_stem = bmesh.new()
    bm_cap = bmesh.new()
    specs = [
        (0.0, 0.0, 0.19, 0.085),
        (0.11, 0.05, 0.14, 0.062),
        (-0.09, 0.07, 0.16, 0.070),
        (0.04, -0.10, 0.11, 0.048),
        (-0.05, -0.07, 0.09, 0.042),
    ]
    for sx, sy, h, cr in specs:
        add_branch_tube(bm_stem, [Vector((sx, sy, -0.01)), Vector((sx * 1.06, sy * 1.06, h * 0.85))],
                        [cr * 0.28, cr * 0.20], sides=6)
        ret = bmesh.ops.create_icosphere(bm_cap, subdivisions=1, radius=1.0)
        for v in ret["verts"]:
            v.co.x = sx * 1.06 + v.co.x * cr
            v.co.y = sy * 1.06 + v.co.y * cr
            vz = v.co.z * cr * 0.55
            if vz < 0.0:
                vz *= 0.22
            v.co.z = h * 0.84 + vz
    make_obj("MushroomStems", bm_stem, stem_mat)
    make_obj("MushroomCaps", bm_cap, cap_mat)
    export_glb("forest_mushroom.glb")


def main() -> None:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    build_shrub()
    build_log()
    build_branches()
    build_rock_small()
    build_outcrop()
    build_mushroom()
    print("=== ALL 6 FOREST PROPS EXPORTED ===")


if __name__ == "__main__":
    main()
