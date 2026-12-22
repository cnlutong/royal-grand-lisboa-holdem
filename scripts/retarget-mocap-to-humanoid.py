"""
Royal Grand Lisboa Hold'em — Universal AI Mocap / Mixamo / BVH / FBX -> Godot Humanoid Retargeter
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/retarget-mocap-to-humanoid.py -- \
      --input /path/to/mocap.fbx \
      --clip my_custom_taunt \
      --out client-godot/assets/animations/mocap_taunt.glb \
      [--hero-rig client-godot/assets/models/hero_2.glb] \
      [--skirt-safe 0.65] \
      [--fps 30]

Supports source skeletons from:
  - Mixamo (mixamorig:Hips, mixamorig:LeftArm, ...)
  - AI Video-to-Mocap: Plask, DeepMotion, Move AI, Kinetix, Radical
  - Open-source Video-to-Mocap: GVHMR / WHAM / SMPL-X (pelvis, spine1, left_shoulder, ...)
  - Text-to-Motion AI: HY-Motion / MotionGPT / CMU BVH (Hips, Chest, LeftCollar, ...)
  - Godot Humanoid / VRM (Hips, Spine, LeftUpperArm, ...)

Retargets via world-space rotational alignment + rest-pose delta transfer onto our
Godot SkeletonProfileHumanoid skeleton (`GeneralSkeleton`), applies optional qipao/skirt-safe
thigh clamping so long dresses never tear, and exports a lightweight animation-only `.glb`
that HeroRig3D loads directly into its AnimationPlayer / AnimationTree!
"""

import argparse
import bpy
import math
import os
import sys
from mathutils import Matrix, Quaternion, Vector, Euler

PROJECT_ROOT = "/Users/tong/Documents/Projects/dp"
DEFAULT_HERO_RIG = os.path.join(PROJECT_ROOT, "client-godot", "assets", "models", "hero_2.glb")

# Canonical alias table: maps lowercase stripped bone name -> Godot SkeletonProfileHumanoid name
BONE_ALIASES = {
    # Core spine
    "hips": "Hips", "pelvis": "Hips", "hip": "Hips", "root_hips": "Hips",
    "spine": "Spine", "spine1": "Spine", "abdomen": "Spine",
    "chest": "Chest", "spine2": "Chest", "thorax": "Chest",
    "upperchest": "UpperChest", "spine3": "UpperChest", "upper_chest": "UpperChest",
    "neck": "Neck", "neck1": "Neck",
    "head": "Head",

    # Left Arm
    "leftshoulder": "LeftShoulder", "leftcollar": "LeftShoulder", "l_clavicle": "LeftShoulder", "clavicle_l": "LeftShoulder", "left_collar": "LeftShoulder",
    "leftarm": "LeftUpperArm", "leftupperarm": "LeftUpperArm", "l_upperarm": "LeftUpperArm", "upperarm_l": "LeftUpperArm", "left_shoulder": "LeftUpperArm",
    "leftforearm": "LeftLowerArm", "leftlowerarm": "LeftLowerArm", "l_forearm": "LeftLowerArm", "lowerarm_l": "LeftLowerArm", "left_elbow": "LeftLowerArm",
    "lefthand": "LeftHand", "l_hand": "LeftHand", "hand_l": "LeftHand", "left_wrist": "LeftHand",

    # Right Arm
    "rightshoulder": "RightShoulder", "rightcollar": "RightShoulder", "r_clavicle": "RightShoulder", "clavicle_r": "RightShoulder", "right_collar": "RightShoulder",
    "rightarm": "RightUpperArm", "rightupperarm": "RightUpperArm", "r_upperarm": "RightUpperArm", "upperarm_r": "RightUpperArm", "right_shoulder": "RightUpperArm",
    "rightforearm": "RightLowerArm", "rightlowerarm": "RightLowerArm", "r_forearm": "RightLowerArm", "lowerarm_r": "RightLowerArm", "right_elbow": "RightLowerArm",
    "righthand": "RightHand", "r_hand": "RightHand", "hand_r": "RightHand", "right_wrist": "RightHand",

    # Left Leg
    "leftupleg": "LeftUpperLeg", "leftupperleg": "LeftUpperLeg", "leftthigh": "LeftUpperLeg", "l_thigh": "LeftUpperLeg", "thigh_l": "LeftUpperLeg", "left_hip": "LeftUpperLeg",
    "leftleg": "LeftLowerLeg", "leftlowerleg": "LeftLowerLeg", "leftshin": "LeftLowerLeg", "l_calf": "LeftLowerLeg", "calf_l": "LeftLowerLeg", "left_knee": "LeftLowerLeg",
    "leftfoot": "LeftFoot", "l_foot": "LeftFoot", "foot_l": "LeftFoot", "left_ankle": "LeftFoot",
    "lefttoebase": "LeftToes", "lefttoes": "LeftToes", "lefttoe": "LeftToes", "l_toe": "LeftToes",

    # Right Leg
    "rightupleg": "RightUpperLeg", "rightupperleg": "RightUpperLeg", "rightthigh": "RightUpperLeg", "r_thigh": "RightUpperLeg", "thigh_r": "RightUpperLeg", "right_hip": "RightUpperLeg",
    "rightleg": "RightLowerLeg", "rightlowerleg": "RightLowerLeg", "rightshin": "RightLowerLeg", "r_calf": "RightLowerLeg", "calf_r": "RightLowerLeg", "right_knee": "RightLowerLeg",
    "rightfoot": "RightFoot", "r_foot": "RightFoot", "foot_r": "RightFoot", "right_ankle": "RightFoot",
    "righttoebase": "RightToes", "righttoes": "RightToes", "righttoe": "RightToes", "r_toe": "RightToes",
}


def normalize_bone_key(name: str) -> str:
    n = name.strip()
    if ":" in n:
        n = n.split(":")[-1]
    for pfx in ("mixamorig_", "mixamorig", "bip01_", "bip001_", "valvebiped_", "j_bip_c_", "def-"):
        if n.lower().startswith(pfx):
            n = n[len(pfx):]
    return n.lower().replace(" ", "").replace("-", "").replace(".", "")


def import_any_mocap(filepath: str):
    ext = os.path.splitext(filepath)[1].lower()
    before = set(bpy.context.scene.objects)
    if ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
    elif ext == ".bvh":
        bpy.ops.import_anim.bvh(filepath=filepath)
    elif ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    else:
        raise ValueError(f"Unsupported mocap format: {ext} (supported: .fbx, .bvh, .glb, .gltf)")
    added = [o for o in bpy.context.scene.objects if o not in before]
    arms = [o for o in added if o.type == "ARMATURE"]
    if not arms:
        raise RuntimeError(f"No armature found in mocap file: {filepath}")
    return arms[0], added


def clamp_quat_angle(q: Quaternion, max_deg: float) -> Quaternion:
    axis, ang = q.to_axis_angle()
    max_rad = math.radians(max_deg)
    if ang > max_rad:
        return Quaternion(axis, max_rad)
    return q


def retarget(input_path: str, clip_name: str, out_path: str, hero_rig_path: str, skirt_safe: float, fps: int):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = fps

    # 1. Import target Humanoid skeleton
    bpy.ops.import_scene.gltf(filepath=hero_rig_path)
    tgt_arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    tgt_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]

    # 2. Import source mocap armature
    src_arm, src_objs = import_any_mocap(input_path)

    # Determine source frame range
    f_start, f_end = 1, 60
    if src_arm.animation_data and src_arm.animation_data.action:
        fr = src_arm.animation_data.action.frame_range
        f_start, f_end = int(round(fr[0])), max(int(round(fr[0])) + 1, int(round(fr[1])))

    # 3. Auto-map source bones -> target Humanoid bones
    tgt_bnames = {b.name for b in tgt_arm.data.bones}
    bone_map = {}  # tgt_name -> src_name
    for sb in src_arm.data.bones:
        if sb.name in tgt_bnames:
            bone_map[sb.name] = sb.name
            continue
        k = normalize_bone_key(sb.name)
        mapped = BONE_ALIASES.get(k)
        if mapped and mapped in tgt_bnames and mapped not in bone_map:
            bone_map[mapped] = sb.name

    print(f"Mapped {len(bone_map)} Humanoid bones from '{os.path.basename(input_path)}':")
    for t_b, s_b in sorted(bone_map.items()):
        print(f"  {s_b} -> {t_b}")

    if "Hips" not in bone_map:
        raise RuntimeError("Could not map Hips/Pelvis bone from source mocap!")

    # Compute rest-pose basis alignment matrices (world-space delta transfer!)
    bpy.context.scene.frame_set(f_start)
    src_rest_w = {}
    tgt_rest_w = {}
    for t_b, s_b in bone_map.items():
        src_rest_w[s_b] = (src_arm.matrix_world @ src_arm.data.bones[s_b].matrix_local).to_3x3().normalized()
        tgt_rest_w[t_b] = (tgt_arm.matrix_world @ tgt_arm.data.bones[t_b].matrix_local).to_3x3().normalized()

    # Hip height ratio for root motion scaling
    src_hip_z = max(0.1, (src_arm.matrix_world @ src_arm.data.bones[bone_map["Hips"]].head_local).z)
    tgt_hip_z = max(0.1, (tgt_arm.matrix_world @ tgt_arm.data.bones["Hips"].head_local).z)
    hip_scale = tgt_hip_z / src_hip_z
    src_hip_f0 = (src_arm.matrix_world @ src_arm.pose.bones[bone_map["Hips"]].head).copy()

    # Create target action
    if not tgt_arm.animation_data:
        tgt_arm.animation_data_create()
    out_act = bpy.data.actions.new(name=clip_name)
    tgt_arm.animation_data.action = out_act

    for pb in tgt_arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    # 4. Frame-by-frame world-delta retargeting!
    for f in range(f_start, f_end + 1):
        bpy.context.scene.frame_set(f)
        out_f = (f - f_start) + 1

        # Transfer Hips relative displacement (subtle XY/Z scaled by hip_scale)
        src_hip_cur = src_arm.matrix_world @ src_arm.pose.bones[bone_map["Hips"]].head
        hip_delta = (src_hip_cur - src_hip_f0) * hip_scale
        # Keep character centered on stage while retaining vertical bounce & subtle sway
        hip_pb = tgt_arm.pose.bones["Hips"]
        hip_pb.location = Vector((hip_delta.x * 0.45, hip_delta.y * 0.45, hip_delta.z))
        hip_pb.keyframe_insert(data_path="location", frame=out_f)

        # Transfer rotations top-down (parent before child)
        for tb in tgt_arm.data.bones:
            t_b = tb.name
            if t_b not in bone_map:
                continue
            s_b = bone_map[t_b]
            spb = src_arm.pose.bones[s_b]
            tpb = tgt_arm.pose.bones[t_b]

            # World-space rotation delta of source bone from its rest pose:
            src_cur_w = (src_arm.matrix_world @ spb.matrix).to_3x3().normalized()
            delta_w = src_cur_w @ src_rest_w[s_b].transposed()

            # Target desired world orientation = delta_w @ tgt_rest_w
            desired_w = delta_w @ tgt_rest_w[t_b]

            # Convert desired world orientation to target bone's local pose rotation
            if tb.parent:
                p_cur_w = (tgt_arm.matrix_world @ tgt_arm.pose.bones[tb.parent.name].matrix).to_3x3().normalized()
                p_rest_w = (tgt_arm.matrix_world @ tb.parent.matrix_local).to_3x3().normalized()
                local_rest = p_rest_w.transposed() @ tgt_rest_w[t_b]
                local_cur = p_cur_w.transposed() @ desired_w
                pose_rot_m = local_rest.transposed() @ local_cur
            else:
                pose_rot_m = tgt_rest_w[t_b].transposed() @ desired_w

            q = pose_rot_m.to_quaternion().normalized()

            # Qipao / Long-skirt safety clamping on thighs & knees!
            if skirt_safe < 1.0:
                if t_b in ("LeftUpperLeg", "RightUpperLeg"):
                    q = Quaternion().slerp(q, skirt_safe)
                    q = clamp_quat_angle(q, 24.0)
                elif t_b in ("LeftLowerLeg", "RightLowerLeg"):
                    q = clamp_quat_angle(q, 38.0)

            tpb.rotation_quaternion = q
            tpb.keyframe_insert(data_path="rotation_quaternion", frame=out_f)

    # 5. Clean up source objects & heavy textures, push to NLA and export GLB
    for o in src_objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    for m in tgt_meshes:
        if m.name in bpy.data.objects:
            bpy.data.objects.remove(m, do_unlink=True)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)

    tr = tgt_arm.animation_data.nla_tracks.new()
    tr.name = clip_name
    st = tr.strips.new(clip_name, 1, out_act)
    st.frame_end = (f_end - f_start) + 1
    tgt_arm.animation_data.action = None

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_materials="NONE",
    )
    print(f"RETARGETED MOCAP -> {out_path} ({os.path.getsize(out_path)/1024:.1f} KB, clip='{clip_name}', frames={f_end - f_start + 1})")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True, help="Path to source .fbx / .bvh / .glb mocap file")
    ap.add_argument("--clip", required=True, help="Output animation clip name (e.g. mocap_taunt)")
    ap.add_argument("--out", required=True, help="Output .glb path under client-godot/assets/animations/")
    ap.add_argument("--hero-rig", default=DEFAULT_HERO_RIG, help="Target Humanoid hero GLB")
    ap.add_argument("--skirt-safe", type=float, default=0.65, help="Leg amplitude scale (0.0-1.0) for long skirts/qipao")
    ap.add_argument("--fps", type=int, default=30)
    return ap.parse_args(argv)


if __name__ == "__main__":
    args = parse_args()
    retarget(args.input, args.clip, args.out, args.hero_rig, args.skirt_safe, args.fps)
