"""Generate realistically proportioned 3000-4000 BCE Male and Female villager
characters, 15 fitted Hide/Leather/Bronze armor overlays per body, and matching
sculpted first-person arms/hands in Blender 5.2.3 LTS.

The editable MPFB-derived villager meshes live under art/blender. Their
embedded colors are preserved except for the team trim, which shares the
same named materials as the rig's armor. No Blender extensions are required.
"""

import json
import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "game", "assets", "models")
SPEC_MALE = os.path.join(REPO_ROOT, "tools", "survivor_skeleton_spec.json")
SPEC_FEMALE = os.path.join(REPO_ROOT, "tools", "survivor_skeleton_spec_female.json")


def make_placeholder_mat(name: str, color: tuple, roughness: float = 0.85, metallic: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def build_materials() -> dict:
    # Preview colors match the Red villager palette from the 3000-4000 BCE reference sheet.
    # Godot SurvivorRig.gd binds the real 1K PBR textures and swaps accents per team.
    return {
        "skin": make_placeholder_mat("SurvivorSkin", (0.74, 0.55, 0.42, 1.0), 0.70),
        "linen": make_placeholder_mat("VillagerLinen", (0.86, 0.78, 0.64, 1.0), 0.90),       # #DCC7A4
        "wool": make_placeholder_mat("VillagerWool", (0.69, 0.57, 0.42, 1.0), 0.94),         # #B0926A
        "accent_primary": make_placeholder_mat("TeamAccentPrimary", (0.66, 0.18, 0.18, 1.0), 0.88),     # #A82E2E
        "accent_secondary": make_placeholder_mat("TeamAccentSecondary", (0.76, 0.29, 0.21, 1.0), 0.88), # #C14A36
        "accent_deep": make_placeholder_mat("TeamAccentDeep", (0.50, 0.11, 0.11, 1.0), 0.88),           # #801C1C
        "hide": make_placeholder_mat("SurvivorHide", (0.35, 0.25, 0.18, 1.0), 0.88),         # #5A402D
        "leather": make_placeholder_mat("SurvivorLeather", (0.18, 0.12, 0.09, 1.0), 0.66),   # #2E1F16
        "bronze": make_placeholder_mat("SurvivorBronze", (0.78, 0.56, 0.26, 1.0), 0.34, 0.82),
        "bronze_dark": make_placeholder_mat("SurvivorBronzeDark", (0.52, 0.38, 0.20, 1.0), 0.44, 0.76),
        "bone": make_placeholder_mat("SurvivorBone", (0.84, 0.78, 0.66, 1.0), 0.62),
    }


def build_armature(spec_path: str) -> tuple:
    with open(spec_path, "r", encoding="utf-8") as f:
        spec = json.load(f)
    arm_data = bpy.data.armatures.new("SurvivorSkeleton")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    created = {}
    for entry in spec:
        eb = arm_data.edit_bones.new(entry["name"])
        eb.head = Vector(entry["head"])
        eb.tail = Vector(entry["tail"])
        eb.roll = float(entry["roll"])
        eb.use_deform = True
        created[entry["name"]] = eb
    for entry in spec:
        pn = entry["parent"]
        if pn and pn in created:
            created[entry["name"]].parent = created[pn]
            created[entry["name"]].use_connect = False

    bpy.ops.object.mode_set(mode="OBJECT")
    bones_info = {e["name"]: (Vector(e["head"]), Vector(e["tail"]), e["parent"]) for e in spec}
    return arm_obj, bones_info


# ------------------------------------------------------------------------------
# Mesh & Loft Helpers
# ------------------------------------------------------------------------------

def finalize_bm(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material, uv_mode: str = "box") -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True

    uv_layer = mesh.uv_layers.new(name="UVMap")
    if uv_mode == "cyl_z":
        for poly in mesh.polygons:
            for li in poly.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                ang = math.atan2(v.x, -v.y)
                uv_layer.data[li].uv = ((ang / (2.0 * math.pi)) + 0.5, v.z * 1.6)
    else:
        for poly in mesh.polygons:
            n = poly.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for li in poly.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                if az >= ax and az >= ay:
                    uv_layer.data[li].uv = (v.x * 2.2, v.y * 2.2)
                elif ax >= ay:
                    uv_layer.data[li].uv = (v.y * 2.2, v.z * 2.2)
                else:
                    uv_layer.data[li].uv = (v.x * 2.2, v.z * 2.2)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def add_loft(bm: bmesh.types.BMesh, rings: list, segs: int, cap_start: bool = False, cap_end: bool = False) -> None:
    vert_rings = [[bm.verts.new(p) for p in pts] for pts in rings]
    for ri in range(len(vert_rings) - 1):
        r0, r1 = vert_rings[ri], vert_rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            f = bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
            f.smooth = True
    if cap_start:
        f = bm.faces.new(list(reversed(vert_rings[0])))
        f.smooth = True
    if cap_end:
        f = bm.faces.new(vert_rings[-1])
        f.smooth = True


def ring_ellipse_z(z: float, rx: float, ry: float, segs: int, cx: float = 0.0, cy: float = 0.0, shape_fn=None) -> list:
    pts = []
    for i in range(segs):
        ang = (2.0 * math.pi * i) / segs
        x = rx * math.sin(ang)
        y = -ry * math.cos(ang)
        dz = 0.0
        if shape_fn is not None:
            dx, dy, dz = shape_fn(ang, x, y)
            x += dx
            y += dy
        pts.append(Vector((cx + x, cy + y, z + dz)))
    return pts


def tube_along_points(bm: bmesh.types.BMesh, centers: list, radii_xy: list, segs: int = 14, cap_start: bool = True, cap_end: bool = True, init_side: tuple = (0.0, -1.0, 0.0)) -> None:
    rings = []
    n = len(centers)
    prev_side = Vector(init_side).normalized()
    for i, c in enumerate(centers):
        if i == 0:
            tangent = (centers[1] - centers[0]).normalized()
        elif i == n - 1:
            tangent = (centers[-1] - centers[-2]).normalized()
        else:
            tangent = (centers[i + 1] - centers[i - 1]).normalized()
        side = prev_side - tangent * prev_side.dot(tangent)
        if side.length < 1e-4:
            ref = Vector((0.0, 0.0, 1.0)) if abs(tangent.z) < 0.9 else Vector((1.0, 0.0, 0.0))
            side = ref.cross(tangent)
        side.normalize()
        up = tangent.cross(side).normalized()
        prev_side = side
        r = radii_xy[i]
        rx, ry = (r[0], r[1]) if isinstance(r, (tuple, list)) else (r, r)
        ring = []
        for s in range(segs):
            ang = (2.0 * math.pi * s) / segs
            ring.append(c + side * (math.cos(ang) * rx) + up * (math.sin(ang) * ry))
        rings.append(ring)
    add_loft(bm, rings, segs, cap_start=cap_start, cap_end=cap_end)


def join_objects(name: str, objs: list) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    return joined


def torso_radii(z: float, is_female: bool) -> tuple:
    if is_female:
        pts = [
            (0.955, 0.140, 0.104, -0.020),
            (1.035, 0.128, 0.098, -0.020),  # defined slender waist
            (1.135, 0.140, 0.108, -0.020),
            (1.235, 0.158, 0.128, -0.022),  # bust contour
            (1.315, 0.168, 0.122, -0.016),
            (1.390, 0.178, 0.112, -0.008),  # narrower shoulders
            (1.445, 0.150, 0.098, -0.005),
            (1.478, 0.104, 0.084, -0.006),
        ]
    else:
        pts = [
            (0.990, 0.156, 0.112, -0.020),
            (1.060, 0.154, 0.114, -0.022),
            (1.150, 0.166, 0.120, -0.022),
            (1.245, 0.184, 0.130, -0.020),
            (1.335, 0.206, 0.138, -0.016),
            (1.420, 0.222, 0.132, -0.008),
            (1.472, 0.188, 0.114, -0.005),
            (1.508, 0.118, 0.092, -0.006),
        ]
    if z <= pts[0][0]:
        return pts[0][1], pts[0][2], pts[0][3]
    if z >= pts[-1][0]:
        return pts[-1][1], pts[-1][2], pts[-1][3]
    for i in range(len(pts) - 1):
        z0, rx0, ry0, cy0 = pts[i]
        z1, rx1, ry1, cy1 = pts[i + 1]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return rx0 + (rx1 - rx0) * t, ry0 + (ry1 - ry0) * t, cy0 + (cy1 - cy0) * t
    return 0.17, 0.12, -0.015


# ------------------------------------------------------------------------------
# Anatomy & 3000-4000 BCE Villager Garments
# ------------------------------------------------------------------------------

def build_arms(mats: dict, bones_info: dict, is_female: bool) -> bpy.types.Object:
    r_sc = 0.86 if is_female else 1.00
    objs = []
    for side in ("L", "R"):
        sx = 1.0 if side == "L" else -1.0
        ua_h, ua_t, _ = bones_info[f"B-upperArm.{side}"]
        fa_h, fa_t, _ = bones_info[f"B-forearm.{side}"]
        ha_h, ha_t, _ = bones_info[f"B-hand.{side}"]
        bm = bmesh.new()
        arm_pts = [ua_h + Vector((-sx * 0.032, 0.0, -0.008)), ua_h, ua_h.lerp(ua_t, 0.5), ua_t, fa_h.lerp(fa_t, 0.28), fa_h.lerp(fa_t, 0.62), fa_h.lerp(fa_t, 0.86), ha_h]
        arm_rad = [
            (0.056 * r_sc, 0.058 * r_sc),
            (0.054 * r_sc, 0.056 * r_sc),
            (0.048 * r_sc, 0.048 * r_sc),
            (0.044 * r_sc, 0.044 * r_sc),
            (0.048 * r_sc, 0.044 * r_sc),
            (0.042 * r_sc, 0.038 * r_sc),
            (0.033 * r_sc, 0.028 * r_sc),
            (0.028 * r_sc, 0.021 * r_sc),
        ]
        idx_b = bones_info[f"B-indexFinger01.{side}"][0]
        pnk_b = bones_info[f"B-pinky01.{side}"][0]
        knuckle = (idx_b + pnk_b) * 0.5
        # Continuous forearm -> wrist -> palm loft (zero wrist pinch or brightness step)
        arm_palm_pts = [
            ua_h + Vector((-sx * 0.032, 0.0, -0.008)),
            ua_h,
            ua_h.lerp(ua_t, 0.5),
            ua_t,
            fa_h.lerp(fa_t, 0.28),
            fa_h.lerp(fa_t, 0.62),
            fa_h.lerp(fa_t, 0.86),
            ha_h,
            ha_h.lerp(knuckle, 0.45),
            ha_h.lerp(knuckle, 0.90),
            knuckle + Vector((sx * 0.004, 0.0, 0.0)),
        ]
        arm_palm_rad = [
            (0.056 * r_sc, 0.058 * r_sc),
            (0.054 * r_sc, 0.056 * r_sc),
            (0.048 * r_sc, 0.048 * r_sc),
            (0.044 * r_sc, 0.044 * r_sc),
            (0.048 * r_sc, 0.044 * r_sc),
            (0.042 * r_sc, 0.038 * r_sc),
            (0.033 * r_sc, 0.029 * r_sc),
            (0.029 * r_sc, 0.021 * r_sc),
            (0.038 * r_sc, 0.022 * r_sc),
            (0.044 * r_sc, 0.020 * r_sc),
            (0.039 * r_sc, 0.015 * r_sc),
        ]
        tube_along_points(bm, arm_palm_pts, arm_palm_rad, segs=14, cap_start=True, cap_end=True)
        # Smooth rounded deltoid cap bridging shoulder cleanly (tucked inside male sleeve)
        d_sc = 0.050 * r_sc if is_female else 0.044 * r_sc
        m_delt = Matrix.Translation(ua_h + Vector((-sx * 0.012, -0.004, -0.006))) @ Matrix.Scale(d_sc, 4, (1, 0, 0)) @ Matrix.Scale(d_sc, 4, (0, 1, 0)) @ Matrix.Scale(d_sc, 4, (0, 0, 1))
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0, matrix=m_delt)

        # Fleshy thenar thumb pad blending palm naturally into thumb base
        th_h1 = bones_info[f"B-thumb01.{side}"][0]
        pad_c = ha_h.lerp(idx_b, 0.38) + Vector((0.0, -0.016 * r_sc, -0.008 * r_sc))
        m_pad = Matrix.Translation(pad_c.lerp(th_h1, 0.25)) @ Matrix.Scale(0.022 * r_sc, 4, (1, 0, 0)) @ Matrix.Scale(0.018 * r_sc, 4, (0, 1, 0)) @ Matrix.Scale(0.017 * r_sc, 4, (0, 0, 1))
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=8, radius=1.0, matrix=m_pad)

        for fname, r0, r1, r2, r3 in [
            ("indexFinger", 0.0110, 0.0098, 0.0086, 0.0072),
            ("middleFinger", 0.0114, 0.0102, 0.0090, 0.0074),
            ("ringFinger", 0.0106, 0.0094, 0.0082, 0.0068),
            ("pinky", 0.0092, 0.0082, 0.0072, 0.0058),
            ("thumb", 0.0138, 0.0120, 0.0102, 0.0082),
        ]:
            h1, _, _ = bones_info[f"B-{fname}01.{side}"]
            h2, _, _ = bones_info[f"B-{fname}02.{side}"]
            h3, t3, _ = bones_info[f"B-{fname}03.{side}"]
            if fname == "thumb":
                # Web thumb base organically into thenar mound & keep tip compact on wrist bend
                p0 = pad_c
                p1 = h1.lerp(h2, 0.65)
                p2 = h2.lerp(h3, 0.85) + Vector((0.0, 0.0, -0.004 * r_sc))
                p3 = h3.lerp(t3, 0.22) + Vector((0.0, 0.0, -0.008 * r_sc))
                tube_along_points(bm, [p0, p1, p2, p3], [r0 * r_sc, r1 * r_sc, r2 * r_sc, r3 * r_sc], segs=10)
            else:
                # Knuckle sphere + subtle natural relaxed downward curl
                m_kn = Matrix.Translation(h1) @ Matrix.Scale(r0 * 1.12 * r_sc, 4, (1, 0, 0)) @ Matrix.Scale(r0 * 1.05 * r_sc, 4, (0, 1, 0)) @ Matrix.Scale(r0 * 1.02 * r_sc, 4, (0, 0, 1))
                bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=1.0, matrix=m_kn)
                p2 = h2 + Vector((0.0, 0.0, -0.005 * r_sc))
                p3 = h3 + Vector((0.0, 0.0, -0.011 * r_sc))
                p4 = h3.lerp(t3, 0.56) + Vector((0.0, 0.0, -0.015 * r_sc))
                tube_along_points(bm, [h1, p2, p3, p4], [r0 * r_sc, r1 * r_sc, r2 * r_sc, r3 * r_sc], segs=10)

        objs.append(finalize_bm(f"Body_Arm_{side}", bm, mats["skin"], uv_mode="box"))
        # Simple rawhide + team-accent wrist cord on bare forearm
        wr_bm = bmesh.new()
        w0, w1 = fa_h.lerp(fa_t, 0.80), fa_h.lerp(fa_t, 0.88)
        tube_along_points(wr_bm, [w0, w1], [(0.039 * r_sc, 0.034 * r_sc), (0.036 * r_sc, 0.031 * r_sc)], segs=12, cap_start=False, cap_end=False)
        objs.append(finalize_bm(f"Body_WristCord_{side}", wr_bm, mats["accent_deep"], uv_mode="box"))
    return join_objects("Body_Arms", objs)


def build_armors(mats: dict, bones_info: dict, is_female: bool) -> dict:
    hd_h = bones_info["B-head"][0]
    dz_head = hd_h.z - 1.607
    w_sc = 0.94 if is_female else 1.00
    r_sc = 0.90 if is_female else 1.00
    z_bot = 0.975 if is_female else 1.020
    z_top = 1.460 if is_female else 1.490
    armors = {}

    def chest_shell(name: str, mat: bpy.types.Material, exp: float) -> bpy.types.Object:
        bm = bmesh.new()
        z_samples = [z_bot, z_bot + 0.12, z_bot + 0.25, z_top - 0.12, z_top - 0.04, z_top]
        rings = []
        for z in z_samples:
            rx, ry, cy = torso_radii(z, is_female)
            def sh(ang, x, y, _z=z):
                fwd = math.cos(ang)
                dy = -0.014 * ((fwd - 0.72) / 0.28) if (fwd > 0.72 and z_bot + 0.10 <= _z <= z_top - 0.06 and mat == mats["bronze"]) else 0.0
                return 0.0, dy, 0.0
            rings.append(ring_ellipse_z(z, rx + exp + 0.012, ry + exp + 0.027, 24, cy=cy, shape_fn=sh))
        add_loft(bm, rings, 24, cap_start=True, cap_end=False)
        return finalize_bm(name, bm, mat, uv_mode="cyl_z")

    # HEAD
    h_bm = bmesh.new()
    hr = [ring_ellipse_z(z + dz_head, rx * w_sc, ry, 20, cy=cy) for z, rx, ry, cy in [(1.62, 0.098, 0.122, 0.016), (1.71, 0.106, 0.130, 0.014), (1.78, 0.108, 0.132, 0.008), (1.84, 0.090, 0.114, 0.010), (1.87, 0.044, 0.064, 0.014)]]
    for ring in hr[:3]:
        for p in ring:
            if p.y < -0.045:
                p.y = -0.045
    add_loft(h_bm, hr, 20, cap_start=True, cap_end=True)
    armors["Armor_head_hide"] = finalize_bm("Armor_head_hide", h_bm, mats["hide"], uv_mode="box")

    lh_bm = bmesh.new()
    add_loft(lh_bm, [ring_ellipse_z(z + dz_head, rx * w_sc, ry, 20, cy=cy) for z, rx, ry, cy in [(1.745, 0.099, 0.122, 0.0), (1.795, 0.102, 0.126, 0.002), (1.842, 0.079, 0.102, 0.006), (1.868, 0.032, 0.048, 0.008)]], 20, cap_end=True)
    armors["Armor_head_leather"] = finalize_bm("Armor_head_leather", lh_bm, mats["leather"], uv_mode="box")

    bh_bm = bmesh.new()
    add_loft(bh_bm, [ring_ellipse_z(z + dz_head, rx * w_sc, ry, 22, cy=cy) for z, rx, ry, cy in [(1.748, 0.101, 0.125, 0.0), (1.794, 0.103, 0.127, 0.002), (1.840, 0.080, 0.102, 0.006), (1.876, 0.028, 0.038, 0.008)]], 22, cap_end=True)
    add_loft(bh_bm, [ring_ellipse_z(1.744 + dz_head, 0.107 * w_sc, 0.131, 22), ring_ellipse_z(1.762 + dz_head, 0.107 * w_sc, 0.131, 22)], 22, cap_start=True, cap_end=True)
    bmesh.ops.create_cube(bh_bm, size=1.0, matrix=Matrix.Translation((0.0, -0.128, 1.714 + dz_head)) @ Matrix.Diagonal((0.017, 0.014, 0.072, 1.0)))
    for sx in (-1.0, 1.0):
        bmesh.ops.create_cube(bh_bm, size=1.0, matrix=Matrix.Translation((sx * 0.095 * w_sc, -0.025, 1.692 + dz_head)) @ Matrix.Diagonal((0.014, 0.056, 0.098, 1.0)))
    hb = finalize_bm("Armor_head_bronze_base", bh_bm, mats["bronze"], uv_mode="box")
    cr_bm = bmesh.new()
    bmesh.ops.create_cube(cr_bm, size=1.0, matrix=Matrix.Translation((0.0, 0.014, 1.878 + dz_head)) @ Matrix.Diagonal((0.022, 0.172, 0.048, 1.0)))
    armors["Armor_head_bronze"] = join_objects("Armor_head_bronze", [hb, finalize_bm("Armor_head_bronze_crest", cr_bm, mats["accent_primary"], uv_mode="box")])

    # The new head has a wider hairline and a higher crown.
    for helmet in armors.values():
        for v in helmet.data.vertices:
            v.co.x *= 1.12
            v.co.y *= 1.10
            v.co.z += 0.002

    # CHEST
    hc = chest_shell("Armor_chest_hide_core", mats["hide"], 0.018)
    fm_bm = bmesh.new()
    rx_s, ry_s, cy_s = torso_radii(z_top - 0.05, is_female)
    add_loft(fm_bm, [ring_ellipse_z(z_top - 0.09, rx_s + 0.063, ry_s + 0.065, 22, cy=cy_s), ring_ellipse_z(z_top - 0.03, rx_s + 0.068, ry_s + 0.062, 22, cy=cy_s), ring_ellipse_z(z_top + 0.01, rx_s + 0.012, ry_s + 0.012, 22, cy=cy_s)], 22, cap_start=True, cap_end=True)
    armors["Armor_chest_hide"] = join_objects("Armor_chest_hide", [hc, finalize_bm("Armor_chest_hide_fur", fm_bm, mats["wool"], uv_mode="box")])

    lc = chest_shell("Armor_chest_leather_core", mats["leather"], 0.020)
    lp_bm = bmesh.new()
    for sx in (-1.0, 1.0):
        ua_h = bones_info[f"B-upperArm.{'L' if sx > 0 else 'R'}"][0]
        m = Matrix.Translation((ua_h.x + sx * 0.02, ua_h.y - 0.01, ua_h.z + 0.01)) @ Matrix.Rotation(-sx * 0.25, 4, "Y") @ Matrix.Scale(0.088 * w_sc, 4, (1, 0, 0)) @ Matrix.Scale(0.102, 4, (0, 1, 0)) @ Matrix.Scale(0.068, 4, (0, 0, 1))
        bmesh.ops.create_uvsphere(lp_bm, u_segments=12, v_segments=8, radius=1.0, matrix=m)
    armors["Armor_chest_leather"] = join_objects("Armor_chest_leather", [lc, finalize_bm("Armor_chest_leather_pads", lp_bm, mats["leather"], uv_mode="box")])

    bc = chest_shell("Armor_chest_bronze_core", mats["bronze"], 0.024)
    bp_bm = bmesh.new()
    for sx in (-1.0, 1.0):
        ua_h = bones_info[f"B-upperArm.{'L' if sx > 0 else 'R'}"][0]
        m = Matrix.Translation((ua_h.x + sx * 0.025, ua_h.y - 0.01, ua_h.z + 0.015)) @ Matrix.Rotation(-sx * 0.28, 4, "Y") @ Matrix.Scale(0.100 * w_sc, 4, (1, 0, 0)) @ Matrix.Scale(0.114, 4, (0, 1, 0)) @ Matrix.Scale(0.078, 4, (0, 0, 1))
        bmesh.ops.create_uvsphere(bp_bm, u_segments=14, v_segments=10, radius=1.0, matrix=m)
    armors["Armor_chest_bronze"] = join_objects("Armor_chest_bronze", [bc, finalize_bm("Armor_chest_bronze_pads", bp_bm, mats["bronze_dark"], uv_mode="box")])

    # LEGS (extra flare clearance so linen tunic never pokes through tassets)
    for tier, mkey, exp in [("hide", "hide", 0.030), ("leather", "leather", 0.036), ("bronze", "bronze", 0.042)]:
        parts = []
        sk_bm = bmesh.new()
        z_t = 0.960 if is_female else 0.995
        add_loft(sk_bm, [
            ring_ellipse_z(z_t, 0.194 * w_sc + exp, 0.146 + exp, 24, cy=-0.018),
            ring_ellipse_z(z_t - 0.16, 0.232 * w_sc + exp, 0.172 + exp, 24, cy=-0.014),
            ring_ellipse_z(z_t - 0.31, 0.258 * w_sc + exp, 0.188 + exp, 24, cy=-0.012),
        ], 24)
        parts.append(finalize_bm(f"Armor_legs_{tier}_skirt", sk_bm, mats[mkey], uv_mode="cyl_z"))
        for side in ("L", "R"):
            sh_h, sh_t, _ = bones_info[f"B-shin.{side}"]
            g_bm = bmesh.new()
            tube_along_points(g_bm, [sh_h.lerp(sh_t, 0.08), sh_h.lerp(sh_t, 0.35), sh_h.lerp(sh_t, 0.85)], [(0.068 * r_sc + exp, 0.072 * r_sc + exp), (0.070 * r_sc + exp, 0.075 * r_sc + exp), (0.056 * r_sc + exp, 0.059 * r_sc + exp)], segs=14)
            parts.append(finalize_bm(f"Armor_legs_{tier}_{side}", g_bm, mats[mkey], uv_mode="cyl_z"))
        armors[f"Armor_legs_{tier}"] = join_objects(f"Armor_legs_{tier}", parts)

    # FEET
    for tier, mkey, exp in [("hide", "wool", 0.008), ("leather", "leather", 0.010), ("bronze", "bronze", 0.014)]:
        parts = []
        for side in ("L", "R"):
            fx = bones_info[f"B-foot.{side}"][0].x
            fb_bm = bmesh.new()
            rings = [ring_ellipse_z(z, width + exp, depth + exp, 20, cy=cy)
                     for z, width, depth, cy in [
                         (0.0, 0.067, 0.151, -0.07), (0.045, 0.067, 0.151, -0.07),
                         (0.085, 0.065, 0.12, -0.06), (0.142, 0.061, 0.077, -0.01)]]
            for ring in rings:
                for point in ring:
                    point.x += fx
            add_loft(fb_bm, rings, 20, cap_start=True, cap_end=True)
            parts.append(finalize_bm(f"Armor_feet_{tier}_{side}", fb_bm, mats[mkey], uv_mode="box"))
        armors[f"Armor_feet_{tier}"] = join_objects(f"Armor_feet_{tier}", parts)

    # WRISTS
    for tier, mkey, exp in [("hide", "hide", 0.008), ("leather", "leather", 0.010), ("bronze", "bronze", 0.013)]:
        parts = []
        for side in ("L", "R"):
            fa_h, fa_t, _ = bones_info[f"B-forearm.{side}"]
            wb_bm = bmesh.new()
            tube_along_points(wb_bm, [fa_h.lerp(fa_t, 0.42), fa_h.lerp(fa_t, 0.72), fa_h.lerp(fa_t, 0.96)], [(0.048 * r_sc + exp, 0.044 * r_sc + exp), (0.040 * r_sc + exp, 0.036 * r_sc + exp), (0.033 * r_sc + exp, 0.028 * r_sc + exp)], segs=12)
            parts.append(finalize_bm(f"Armor_wrists_{tier}_{side}", wb_bm, mats[mkey], uv_mode="cyl_z"))
        armors[f"Armor_wrists_{tier}"] = join_objects(f"Armor_wrists_{tier}", parts)

    return armors


# ------------------------------------------------------------------------------
# Smooth Analytic Skinning
# ------------------------------------------------------------------------------

def point_seg_dist(p: Vector, a: Vector, b: Vector) -> float:
    ab = b - a
    len_sq = ab.length_squared
    if len_sq < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / len_sq))
    return (p - (a + ab * t)).length


def bind_bones(obj: bpy.types.Object, arm_obj: bpy.types.Object, bones_info: dict, cands: list, sigma: float = 0.085) -> None:
    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    vgroups = {bn: obj.vertex_groups.new(name=bn) for bn in cands if bn in bones_info}
    for v in obj.data.vertices:
        p = v.co
        scored = []
        for bn in vgroups:
            h, t, _ = bones_info[bn]
            d = point_seg_dist(p, h, t)
            w = math.exp(-(d * d) / (2.0 * sigma * sigma))
            if w > 0.002:
                scored.append((w, bn))
        if not scored:
            scored = [(1.0, min(vgroups, key=lambda bn: point_seg_dist(p, bones_info[bn][0], bones_info[bn][1])))]
        scored.sort(key=lambda x: x[0], reverse=True)
        scored = scored[:4]
        tot = sum(w for w, _ in scored)
        for w, bn in scored:
            vgroups[bn].add([v.index], w / tot, "REPLACE")


def bind_side_specific(obj: bpy.types.Object, arm_obj: bpy.types.Object, bones_info: dict, base_bones: list, sigma: float = 0.045) -> None:
    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    names = list(dict.fromkeys([bn if (bn.endswith(".L") or bn.endswith(".R")) else f"{bn}{s}" for bn in base_bones for s in ((".L", ".R") if not (bn.endswith(".L") or bn.endswith(".R")) else ("",))]))
    vgroups = {bn: obj.vertex_groups.new(name=bn) for bn in names if bn in bones_info}
    for v in obj.data.vertices:
        p = v.co
        side = ".L" if p.x >= 0.0 else ".R"
        cands = [bn for bn in vgroups if bn.endswith(side)]
        scored = []
        for bn in cands:
            h, t, _ = bones_info[bn]
            d = point_seg_dist(p, h, t)
            w = math.exp(-(d * d) / (2.0 * sigma * sigma))
            if w > 0.001:
                scored.append((w, bn))
        if not scored:
            scored = [(1.0, min(cands, key=lambda bn: point_seg_dist(p, bones_info[bn][0], bones_info[bn][1])))]
        scored.sort(key=lambda x: x[0], reverse=True)
        scored = scored[:4]
        tot = sum(w for w, _ in scored)
        for w, bn in scored:
            vgroups[bn].add([v.index], w / tot, "REPLACE")


# ------------------------------------------------------------------------------
# Builders
# ------------------------------------------------------------------------------

def build_character(gender: str) -> None:
    is_female = (gender == "female")
    spec_path = SPEC_FEMALE if is_female else SPEC_MALE
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = build_materials()
    arm_obj, bones_info = build_armature(spec_path)

    source = os.path.join(REPO_ROOT, "art", "blender", f"villager_{gender}.blend")
    with bpy.data.libraries.load(source, link=False) as (_, assets):
        assets.objects = ["Body_" + part for part in ("Head", "Hair", "Torso", "PelvisTunic", "Belt", "Legs")]
    head_obj, hair_obj, torso_obj, pelvis_obj, belt_obj, legs_obj = assets.objects
    for obj in assets.objects:
        bpy.context.collection.objects.link(obj)
        for slot in obj.material_slots:
            for key in ("accent_primary", "accent_deep"):
                if slot.material.name.split(".")[0] == mats[key].name:
                    slot.material = mats[key]
        # Give woven trim a non-degenerate UV map for Godot's shared fabric.
        uv = obj.data.uv_layers.new(name="UVMap")
        for loop in obj.data.loops:
            x, y, z = obj.data.vertices[loop.vertex_index].co
            uv.data[loop.index].uv = (x + y, z)

    arms_obj = build_arms(mats, bones_info, is_female)
    armors = build_armors(mats, bones_info, is_female)
    bind_bones(head_obj, arm_obj, bones_info, ["B-head"])
    bind_bones(hair_obj, arm_obj, bones_info, ["B-head"])
    bind_bones(torso_obj, arm_obj, bones_info, ["B-hips", "B-spine", "B-chest", "B-upperArm.L", "B-upperArm.R"], sigma=0.075)
    # A loose hem should follow each thigh on its side, with a shared
    # center panel. Distance to spine alone pins the skirt while sitting.
    pelvis_obj.parent = arm_obj
    pelvis_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj
    hips, left, right = [pelvis_obj.vertex_groups.new(name=name)
                         for name in ("B-hips", "B-thigh.L", "B-thigh.R")]
    for v in pelvis_obj.data.vertices:
        thigh = min(1.0, max(0.0, (0.99 - v.co.z) / 0.19))
        side = min(1.0, max(0.0, 0.5 + v.co.x / 0.20))
        hips.add([v.index], 1.0 - thigh, "REPLACE")
        left.add([v.index], thigh * side, "REPLACE")
        right.add([v.index], thigh * (1.0 - side), "REPLACE")
    bind_bones(belt_obj, arm_obj, bones_info, ["B-hips", "B-spine"], sigma=0.10)

    arm_bones = ["B-upperArm", "B-forearm", "B-hand"]
    for fn in ("indexFinger", "middleFinger", "ringFinger", "pinky", "thumb"):
        arm_bones.extend([f"B-{fn}01", f"B-{fn}02", f"B-{fn}03"])
    bind_side_specific(arms_obj, arm_obj, bones_info, arm_bones, sigma=0.015)
    bind_side_specific(legs_obj, arm_obj, bones_info, ["B-thigh", "B-shin", "B-foot", "B-toe"], sigma=0.075)

    for aname, aobj in armors.items():
        if "_head_" in aname:
            bind_bones(aobj, arm_obj, bones_info, ["B-head"])
        elif "_chest_" in aname:
            bind_bones(aobj, arm_obj, bones_info, ["B-hips", "B-spine", "B-chest", "B-shoulder.L", "B-shoulder.R", "B-upperArm.L", "B-upperArm.R"], sigma=0.11)
        elif "_legs_" in aname:
            # The rigid armor skirt blends across the hips. Greaves follow each leg.
            aobj.parent = arm_obj
            l_mod = aobj.modifiers.new(name="Armature", type="ARMATURE")
            l_mod.object = arm_obj
            sk_cands = ["B-hips", "B-spine", "B-thigh.L", "B-thigh.R"]
            gr_names = ["B-thigh.L", "B-thigh.R", "B-shin.L", "B-shin.R"]
            all_names = list(dict.fromkeys(sk_cands + gr_names))
            l_vgs = {bn: aobj.vertex_groups.new(name=bn) for bn in all_names if bn in bones_info}
            for v in aobj.data.vertices:
                p = v.co
                if p.z > 0.58:
                    cands = [bn for bn in sk_cands if bn in l_vgs]
                    sig = 0.13
                else:
                    side = ".L" if p.x >= 0.0 else ".R"
                    cands = [bn for bn in gr_names if bn.endswith(side) and bn in l_vgs]
                    sig = 0.085
                scored = []
                for bn in cands:
                    h, t, _ = bones_info[bn]
                    d = point_seg_dist(p, h, t)
                    w = math.exp(-(d * d) / (2.0 * sig * sig))
                    if w > 0.002:
                        scored.append((w, bn))
                if not scored:
                    scored = [(1.0, min(cands, key=lambda bn: point_seg_dist(p, bones_info[bn][0], bones_info[bn][1])))]
                scored.sort(key=lambda x: x[0], reverse=True)
                scored = scored[:4]
                tot = sum(w for w, _ in scored)
                for w, bn in scored:
                    l_vgs[bn].add([v.index], w / tot, "REPLACE")
        elif "_feet_" in aname:
            bind_side_specific(aobj, arm_obj, bones_info, ["B-foot", "B-toe"], sigma=0.065)
        elif "_wrists_" in aname:
            bind_side_specific(aobj, arm_obj, bones_info, ["B-forearm", "B-hand"], sigma=0.055)

    out_path = os.path.join(OUT_DIR, f"survivor_{gender}.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_skins=True,
    )
    base_objs = [head_obj, hair_obj, torso_obj, pelvis_obj, belt_obj, arms_obj, legs_obj]
    b_polys = sum(len(o.data.polygons) for o in base_objs)
    t_polys = b_polys + sum(len(o.data.polygons) for o in armors.values())
    print(f"[DONE] {os.path.basename(out_path)} (base={b_polys} total={t_polys} polys, {os.path.getsize(out_path)/1024:.1f} KB)")

    if gender == "male":
        pc_path = os.path.join(OUT_DIR, "player_character.glb")
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        for o in base_objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=pc_path,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_materials="EXPORT",
            export_skins=True,
        )
        print(f"[DONE] player_character.glb ({os.path.getsize(pc_path)/1024:.1f} KB)")


def build_fp_arm(side_sign: float, gender: str) -> None:
    """Build first-person arm & upright fist authored directly in camera-local space.

    Player.gd loads this GLB with `inst.rotation.y = PI`. Combined with Blender's
    `export_yup=True`, Blender (bx, by, bz) = (-cx, cz, cy) maps 1:1 to Godot
    camera-local (+cx = RIGHT, +cy = UP, -cz = FORWARD, +cz = BACK).
    """
    is_female = (gender == "female")
    r_sc = 0.86 if is_female else 1.00
    h_sc = 1.12 * r_sc
    s = 1.0 if side_sign > 0.0 else -1.0  # +1 = Right arm, -1 = Left arm
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = build_materials()

    def cam(cx: float, cy: float, cz: float) -> Vector:
        return Vector((-cx, cz, cy))

    def cam_dir(v: Vector) -> Vector:
        return Vector((-v.x, v.z, v.y))

    # Hand frame in camera space (natural upright fist / tool grip canted ~20 deg inward)
    h_fwd = Vector((0.0, 0.0, -1.0))
    h_up = Vector((-s * 0.34, 0.94, 0.0)).normalized()   # knuckle width: index at +h_up, pinky at -h_up
    h_out = Vector((s * 0.94, 0.34, 0.0)).normalized()   # back of hand outward; -h_out = palm inward!
    h_fwd_b = cam_dir(h_fwd)
    h_up_b = cam_dir(h_up)
    h_out_b = cam_dir(h_out)

    # Centerline points from outer lower-back shoulder to knuckles (camera space)
    cl_cam = [
        Vector((s * 0.140, -0.165, 0.360)),
        Vector((s * 0.090, -0.105, 0.240)),
        Vector((s * 0.048, -0.054, 0.135)),
        Vector((s * 0.018, -0.018, 0.055)),
        Vector((0.0, 0.0, 0.010)),
        Vector((0.0, 0.0, -0.036)),
        Vector((0.0, 0.0, -0.080)),
    ]
    cl_rad = [
        (0.054 * r_sc, 0.050 * r_sc),  # (along h_up, along h_out)
        (0.051 * r_sc, 0.046 * r_sc),
        (0.043 * r_sc, 0.037 * r_sc),
        (0.036 * r_sc, 0.029 * r_sc),
        (0.034 * h_sc, 0.025 * h_sc),
        (0.047 * h_sc, 0.022 * h_sc),  # fuller sculpted palm
        (0.044 * h_sc, 0.019 * h_sc),  # thick knuckle ridge
    ]

    def interp_center(cz: float) -> tuple:
        for i in range(len(cl_cam) - 1):
            p0, p1 = cl_cam[i], cl_cam[i + 1]
            if p0.z >= cz >= p1.z:
                t = (p0.z - cz) / max(p0.z - p1.z, 1e-6)
                c = p0.lerp(p1, t)
                ru = cl_rad[i][0] + (cl_rad[i + 1][0] - cl_rad[i][0]) * t
                ro = cl_rad[i][1] + (cl_rad[i + 1][1] - cl_rad[i][1]) * t
                return c, ru, ro
        if cz > cl_cam[0].z:
            return cl_cam[0], cl_rad[0][0], cl_rad[0][1]
        return cl_cam[-1], cl_rad[-1][0], cl_rad[-1][1]

    def make_ring(c_cam: Vector, ru: float, ro: float, segs: int = 18, concave: float = 0.0) -> list:
        cb = cam(c_cam.x, c_cam.y, c_cam.z)
        pts = []
        for i in range(segs):
            ang = 2.0 * math.pi * i / segs
            co = math.cos(ang)
            si = math.sin(ang)
            # Subtle concavity on palm inner side (-h_out)
            r_out = ro * (1.0 - concave * max(0.0, -co) * (1.0 - si * si))
            pts.append(cb + h_up_b * (si * ru) + h_out_b * (co * r_out))
        return pts

    # Continuous forearm -> wrist -> sculpted canted palm loft (zero wrist seam, zero twist)
    a_bm = bmesh.new()
    segs = 18
    arm_rings = [make_ring(cl_cam[i], cl_rad[i][0], cl_rad[i][1], segs=segs, concave=0.18 if i >= 5 else 0.0) for i in range(len(cl_cam))]
    add_loft(a_bm, arm_rings, segs, cap_start=True, cap_end=True)

    # Fleshy thenar thumb mound blending smoothly from inner wrist into thumb base
    thenar_pts = [
        cam(0.0, 0.0, -0.012) + h_up_b * (0.014 * h_sc) - h_out_b * (0.008 * h_sc),
        cam(0.0, 0.0, -0.034) + h_up_b * (0.025 * h_sc) - h_out_b * (0.015 * h_sc),
        cam(0.0, 0.0, -0.056) + h_up_b * (0.034 * h_sc) - h_out_b * (0.022 * h_sc),
    ]
    tube_along_points(a_bm, thenar_pts, [0.020 * h_sc, 0.022 * h_sc, 0.018 * h_sc], segs=12)

    # Exact grip cavity centered at (-s*0.024, 0, -0.080) inside curled fingers & palm
    grip_b = cam(0.0, 0.0, -0.080) - h_out_b * (0.024 * h_sc)
    knuck_b = cam(0.0, 0.0, -0.078)
    for v_off, r0 in [
        (0.0285, 0.0132),   # index (top)
        (0.0095, 0.0135),   # middle
        (-0.0095, 0.0126),  # ring
        (-0.0275, 0.0110),  # pinky (bottom)
    ]:
        vo = v_off * h_sc
        # Rounded MCP knuckle cap
        mc = knuck_b + h_up_b * vo + h_out_b * (0.008 * h_sc)
        m_kn = Matrix.Translation(mc) @ Matrix.Scale(r0 * 1.10 * h_sc, 4, (1, 0, 0)) @ Matrix.Scale(r0 * 1.10 * h_sc, 4, (0, 1, 0)) @ Matrix.Scale(r0 * 1.10 * h_sc, 4, (0, 0, 1))
        bmesh.ops.create_uvsphere(a_bm, u_segments=10, v_segments=8, radius=1.0, matrix=m_kn)
        p0 = grip_b + h_up_b * vo + h_out_b * (0.024 * h_sc) - h_fwd_b * (0.004 * h_sc)
        p1 = grip_b + h_up_b * vo + h_out_b * (0.012 * h_sc) + h_fwd_b * (0.026 * h_sc)
        p2 = grip_b + h_up_b * vo - h_out_b * (0.020 * h_sc) + h_fwd_b * (0.018 * h_sc)
        p3 = grip_b + h_up_b * vo - h_out_b * (0.024 * h_sc) - h_fwd_b * (0.008 * h_sc)
        tube_along_points(a_bm, [p0, p1, p2, p3], [r0 * h_sc, r0 * 0.96 * h_sc, r0 * 0.88 * h_sc, r0 * 0.72 * h_sc], segs=10)

    # Sculpted thumb rooted in thenar mound, arching over top and pressing cleanly over front-top of index
    t0 = cam(0.0, 0.0, -0.020) + h_up_b * (0.020 * h_sc) - h_out_b * (0.012 * h_sc)
    t1 = cam(0.0, 0.0, -0.056) + h_up_b * (0.039 * h_sc) - h_out_b * (0.024 * h_sc)
    t2 = cam(0.0, 0.0, -0.084) + h_up_b * (0.042 * h_sc) - h_out_b * (0.036 * h_sc)
    t3 = cam(0.0, 0.0, -0.094) + h_up_b * (0.028 * h_sc) - h_out_b * (0.044 * h_sc)
    tube_along_points(a_bm, [t0, t1, t2, t3], [0.0170 * h_sc, 0.0145 * h_sc, 0.0125 * h_sc, 0.0098 * h_sc], segs=10)
    finalize_bm("FPArm_Skin", a_bm, mats["skin"], uv_mode="box")

    def add_concentric_band(name: str, z_list: list, pad: float, mat: bpy.types.Material, cap: bool = False) -> None:
        bm = bmesh.new()
        rings = []
        for cz in z_list:
            c, ru, ro = interp_center(cz)
            rings.append(make_ring(c, ru + pad, ro + pad, segs=segs))
        add_loft(bm, rings, segs, cap_start=cap, cap_end=cap)
        finalize_bm(name, bm, mat, uv_mode="cyl_z")

    if not is_female:
        # Concentric short unbleached linen sleeve + Red/Blue accent trim band
        add_concentric_band("FPArm_Sleeve", [0.375, 0.295, 0.215], 0.011, mats["linen"], cap=False)
        add_concentric_band("FPArm_Trim", [0.242, 0.205], 0.015, mats["accent_primary"], cap=False)
    else:
        # Concentric snug team-accent wrist wrap (zero slant, zero gap, zero z-fighting)
        add_concentric_band("FPArm_Trim", [0.095, 0.075, 0.055], 0.004, mats["accent_primary"], cap=False)

    for tier, mkey, exp in [("hide", "hide", 0.007), ("leather", "leather", 0.009), ("bronze", "bronze", 0.012)]:
        add_concentric_band(f"Bracer_{tier}", [0.210, 0.125, 0.040], exp, mats[mkey], cap=False)

    side_name = "right" if s > 0.0 else "left"
    out_path = os.path.join(OUT_DIR, f"fp_survivor_arm_{side_name}_{gender}.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_materials="EXPORT")
    print(f"[DONE] {os.path.basename(out_path)} ({os.path.getsize(out_path)/1024:.1f} KB)")


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    build_character("male")
    build_character("female")
    for g in ("male", "female"):
        build_fp_arm(1.0, g)
        build_fp_arm(-1.0, g)


if __name__ == "__main__":
    main()
