"""Extract curated in-place male and/or female melee/locomotion animations from a
locally owned Kevin Iglesias Human Melee Animations 2.0 FREE ZIP into gitignored
animation-only GLBs.

Usage (Blender 5.2+):
  blender --background --factory-startup --python tools/import_local_melee_anims.py -- \
    --zip path/to/Human_Melee_Animations_FREE.zip \
    --out-dir game/assets/local_packs/human_melee \
    --gender both

Note: Do NOT commit the generated GLBs or source ZIP to a public repository.
"""
import argparse
import os
import sys
import tempfile
import zipfile
import bpy

def clips_for_gender(gender: str) -> list:
    cap = "Male" if gender == "male" else "Female"
    pfx = "HumanM" if gender == "male" else "HumanF"
    return [
        ("Idle01", f"Animations/{cap}/Idles/{pfx}@Idle01.fbx"),
        ("CombatIdle01", f"Animations/{cap}/Combat/{pfx}@CombatIdle01.fbx"),
        ("CombatIdle1H01", f"Animations/{cap}/Combat/1H/{pfx}@CombatIdle1H01.fbx"),
        ("CombatIdlePolearm01", f"Animations/{cap}/Combat/Polearm/{pfx}@CombatIdlePolearm01.fbx"),
        ("Run01_Forward", f"Animations/{cap}/Movement/Run/{pfx}@Run01_Forward.fbx"),
        ("Run01_Backward", f"Animations/{cap}/Movement/Run/{pfx}@Run01_Backward.fbx"),
        ("Run01_Left", f"Animations/{cap}/Movement/Run/{pfx}@Run01_Left.fbx"),
        ("Run01_Right", f"Animations/{cap}/Movement/Run/{pfx}@Run01_Right.fbx"),
        ("Run01_ForwardLeft", f"Animations/{cap}/Movement/Run/{pfx}@Run01_ForwardLeft.fbx"),
        ("Run01_ForwardRight", f"Animations/{cap}/Movement/Run/{pfx}@Run01_ForwardRight.fbx"),
        ("Run01_BackwardLeft", f"Animations/{cap}/Movement/Run/{pfx}@Run01_BackwardLeft.fbx"),
        ("Run01_BackwardRight", f"Animations/{cap}/Movement/Run/{pfx}@Run01_BackwardRight.fbx"),
        ("Attack1H01_R", f"Animations/{cap}/Combat/1H/{pfx}@Attack1H01_R.fbx"),
        ("Attack1H01_L", f"Animations/{cap}/Combat/1H/{pfx}@Attack1H01_L.fbx"),
        ("Attack2H01", f"Animations/{cap}/Combat/2H/{pfx}@Attack2H01.fbx"),
        ("AttackPolearm01", f"Animations/{cap}/Combat/Polearm/{pfx}@AttackPolearm01.fbx"),
        ("AttackShield01", f"Animations/{cap}/Combat/Shield/{pfx}@AttackShield01.fbx"),
        ("CombatDamage01", f"Animations/{cap}/Combat/{pfx}@CombatDamage01.fbx"),
        ("Death01", f"Animations/{cap}/Combat/{pfx}@Death01.fbx"),
        ("HandsClosed01", "Animations/Masked Poses/Human@HandsClosed01.fbx"),
        ("ObjectGripHands01", "Animations/Masked Poses/Human@ObjectGripHands01.fbx"),
    ]


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--zip", required=True, help="Path to Human_Melee_Animations_FREE.zip")
    parser.add_argument("--out-dir", default="game/assets/local_packs/human_melee", help="Output directory")
    parser.add_argument("--gender", choices=["male", "female", "both"], default="both")
    return parser.parse_args(argv)


def iter_fcurves(action: bpy.types.Action):
    if hasattr(action, "layers") and len(action.layers) > 0:
        for layer in action.layers:
            for strip in layer.strips:
                if hasattr(strip, "channelbags"):
                    for bag in strip.channelbags:
                        for fc in bag.fcurves:
                            yield fc
    elif hasattr(action, "fcurves"):
        for fc in action.fcurves:
            yield fc


def scale_location_fcurves(action: bpy.types.Action, factor: float) -> int:
    scaled = 0
    for fc in iter_fcurves(action):
        if fc.data_path.endswith(".location") or fc.data_path == "location":
            for kp in fc.keyframe_points:
                kp.co.y *= factor
                kp.handle_left.y *= factor
                kp.handle_right.y *= factor
            fc.update()
            scaled += 1
    return scaled


def export_gender(zip_path: str, out_dir: str, gender: str) -> None:
    out_path = os.path.join(out_dir, f"melee_anims_{gender}.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30
    curated = clips_for_gender(gender)

    with tempfile.TemporaryDirectory(prefix=f"cl_melee_{gender}_") as tmp_dir:
        base_arm = None
        collected_actions = []

        with zipfile.ZipFile(zip_path, "r") as zf:
            names = set(zf.namelist())
            for clip_name, member in curated:
                if member not in names:
                    print(f"[WARN] Missing member in ZIP ({gender}): {member}")
                    continue
                fbx_path = os.path.join(tmp_dir, os.path.basename(member))
                with open(fbx_path, "wb") as f:
                    f.write(zf.read(member))

                before_objs = set(bpy.data.objects)
                before_acts = set(bpy.data.actions)
                bpy.ops.import_scene.fbx(filepath=fbx_path, ignore_leaf_bones=False, automatic_bone_orientation=False)
                new_objs = [o for o in bpy.data.objects if o not in before_objs]
                new_acts = [a for a in bpy.data.actions if a not in before_acts]

                temp_arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
                if base_arm is None:
                    base_arm = temp_arm
                    base_arm.name = "Armature"
                    base_arm.data.name = f"SurvivorSkeleton_{gender}"
                    for o in new_objs:
                        if o != base_arm:
                            bpy.data.objects.remove(o, do_unlink=True)
                else:
                    for o in new_objs:
                        bpy.data.objects.remove(o, do_unlink=True)

                if not new_acts:
                    print(f"[WARN] No action found in {member}")
                    continue
                act = new_acts[0]
                act.name = clip_name
                act.use_fake_user = True
                scale_location_fcurves(act, 0.01)
                collected_actions.append(act)

        if base_arm is None or not collected_actions:
            raise RuntimeError(f"Failed to import {gender} armature or animations.")

        bpy.ops.object.select_all(action="DESELECT")
        base_arm.select_set(True)
        bpy.context.view_layer.objects.active = base_arm
        if base_arm.animation_data:
            base_arm.animation_data.action = None
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

        if base_arm.animation_data is None:
            base_arm.animation_data_create()
        base_arm.animation_data.action = None
        for act in collected_actions:
            track = base_arm.animation_data.nla_tracks.new()
            track.name = act.name
            start_frame = int(round(act.frame_range[0]))
            strip = track.strips.new(act.name, start_frame, act)
            strip.name = act.name
            if hasattr(strip, "action_slot") and hasattr(act, "slots") and len(act.slots) > 0:
                strip.action_slot = act.slots[0]
            track.mute = True

        bpy.ops.object.select_all(action="DESELECT")
        base_arm.select_set(True)
        bpy.context.view_layer.objects.active = base_arm
        bpy.ops.export_scene.gltf(
            filepath=out_path,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_animations=True,
            export_animation_mode="NLA_TRACKS",
            export_nla_strips=True,
            export_force_sampling=True,
            export_optimize_animation_size=True,
        )
        size_kb = os.path.getsize(out_path) / 1024.0
        print(f"[DONE] ({gender}) Exported {len(collected_actions)} clips to {out_path} ({size_kb:.1f} KB)")


def main() -> None:
    args = parse_args()
    zip_path = os.path.abspath(args.zip)
    out_dir = os.path.abspath(args.out_dir)
    if not os.path.isfile(zip_path):
        raise FileNotFoundError(f"ZIP not found: {zip_path}")
    os.makedirs(out_dir, exist_ok=True)
    genders = ["male", "female"] if args.gender == "both" else [args.gender]
    for g in genders:
        export_gender(zip_path, out_dir, g)


if __name__ == "__main__":
    main()
