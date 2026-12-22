"""
Royal Grand Lisboa Hold'em — Next-Gen Humanoid Auto-Rigging, Facial BlendShapes & Secondary Bone Pipeline
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/rig-hero-humanoid.py -- 2

Upgrades raw multi-view AI .glb models in docs/characters/raw_glb/hero_{id}.glb into
Godot 4 SkeletonProfileHumanoid-compatible skinned .glb assets in client-godot/assets/models/:
  1. Welds UV-seam split vertices & face/hand-protected Collapse Decimation (~48k tris)
     preserving 2K PBR Albedo / Metallic-Roughness / Normal maps.
  2. Measures exact anatomical A-pose landmarks (chin, nose, eyes, lips, neck, clavicles,
     shoulders, elbows, wrists, thumb, fingers, hips, knees, ankles, toes).
  3. Builds a 100% Godot SkeletonProfileHumanoid-standard Armature:
       Hips -> Spine -> Chest -> UpperChest -> Neck -> Head
       LeftShoulder/RightShoulder (clavicles!) -> LeftUpperArm -> LeftLowerArm -> LeftHand
         -> LeftThumbProximal/Distal + LeftIndex/Middle/Ring/LittleProximal (and Right*)
       LeftUpperLeg -> LeftLowerLeg -> LeftFoot -> LeftToes (and Right*)
       + Secondary physics bones for Hero 2: HairLockR, EarringL, EarringR
  4. Computes smooth anatomical skinning weights with clavicle shoulder falloff,
     strict torso/sleeve air-corridor isolation, separated thumb/4-finger weights,
     and secondary dangling lock/earring weights.
  5. Synthesizes calibrated Facial Shape Keys (BlendShapes) directly on HeroPBRMesh:
       Blink_L, Blink_R, Smile, Smirk, MouthOpen, BrowUp, BrowFurrow
  6. Exports compressed GLB with Shape Keys + Humanoid Skeleton to client-godot/assets/models/hero_{id}.glb
     and renders full-body posed + facial BlendShape verification sheets!
"""

import bpy
import bmesh
import math
import os
import sys
import numpy as np
from mathutils import Vector, Matrix, Euler

PROJECT_ROOT = "/Users/tong/Documents/Projects/dp"
RAW_GLB_DIR = os.path.join(PROJECT_ROOT, "docs", "characters", "raw_glb")
OUT_MODELS_DIR = os.path.join(PROJECT_ROOT, "client-godot", "assets", "models")
PREVIEW_DIR = os.environ.get(
    "HUMANOID_PREVIEW_DIR",
    "/Users/tong/.gemini/antigravity/brain/52b67f2b-b8aa-48e2-9fba-8a5b064b0d9e/scratch/hero2_step1",
)
os.makedirs(OUT_MODELS_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)

HERO_SPECS = {
    0: {
        "name": "龙哥", "is_f": False, "height": 1.88, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "male_coat",
    },
    1: {
        "name": "刃", "is_f": False, "height": 1.86, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "male_haori",
    },
    2: {
        "name": "蝶姐", "is_f": True, "height": 1.78, "target_tris": 50000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "hero2_qipao",
        # Calibrated from hero_2 orthographic face mesh inspection (normalized to H=1.78m)
        "face_cal": {
            "eye_x": 0.0365, "eye_z": 1.5920, "eye_rx": 0.0190, "eye_rz": 0.0095,
            "brow_z": 1.6115, "mouth_z": 1.5310, "mouth_rx": 0.0200, "chin_z": 1.5000,
        },
    },
    3: {
        "name": "红玫", "is_f": True, "height": 1.76, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "female_bustle",
    },
    4: {
        "name": "莉莎", "is_f": True, "height": 1.74, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "female_long_hair",
    },
    5: {
        "name": "白石", "is_f": True, "height": 1.72, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "female_ol_long",
    },
    6: {
        "name": "浅田美", "is_f": True, "height": 1.72, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "female_bob",
        "glasses_guard": True,
    },
    7: {
        "name": "银成文", "is_f": False, "height": 1.84, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "male_suit",
    },
    99: {
        "name": "首席荷官", "is_f": True, "height": 1.76, "target_tris": 48000, "tex_max": 2048,
        "protect_face": True, "protect_hands": True, "spring_profile": "dealer_gown",
    },
}


def auto_calibrate_face(mesh_obj, lm: dict, is_f: bool, glasses_guard: bool = False) -> dict:
    """Auto-measures front nose tip, chin, eye & mouth landmarks from any normalized Humanoid hero mesh."""
    co = np.empty(len(mesh_obj.data.vertices) * 3, dtype=np.float32)
    mesh_obj.data.vertices.foreach_get("co", co)
    pts = co.reshape(-1, 3)
    H = lm["H"]

    face_mid = pts[(np.abs(pts[:, 0]) < 0.020) & (pts[:, 2] > 0.82 * H) & (pts[:, 2] < 0.96 * H)]
    if len(face_mid) > 10:
        ni = int(np.argmin(face_mid[:, 1]))
        nose_z = float(face_mid[ni, 2])
        nose_y = float(face_mid[ni, 1])
    else:
        nose_z = lm["chin_z"] + 0.062
        nose_y = -0.12

    chin_band = pts[
        (np.abs(pts[:, 0]) < 0.025)
        & (pts[:, 1] < nose_y + 0.042)
        & (pts[:, 2] < nose_z - 0.022)
        & (pts[:, 2] > max(0.78 * H, lm["neck_z"] - 0.005))
    ]
    chin_z_raw = float(np.percentile(chin_band[:, 2], 5)) if len(chin_band) > 5 else (nose_z - 0.068)
    chin_z = max(lm["chin_z"] - 0.014, min(nose_z - 0.048, chin_z_raw))
    face_span = max(0.052, min(0.085, nose_z - chin_z))

    mouth_z = chin_z + face_span * 0.45
    eye_z = nose_z + face_span * (0.42 if is_f else 0.46)
    brow_z = eye_z + (0.021 if is_f else 0.024)

    head_band = pts[(np.abs(pts[:, 2] - eye_z) < 0.015) & (pts[:, 1] < 0.02)]
    head_hw = float(np.percentile(np.abs(head_band[:, 0]), 90)) if len(head_band) > 10 else 0.088
    eye_x = max(0.028, min(0.044, head_hw * (0.39 if is_f else 0.41)))

    cal = {
        "eye_x": eye_x,
        "eye_z": eye_z,
        "eye_rx": 0.0195 if is_f else 0.0175,
        "eye_rz": 0.0100 if is_f else 0.0082,
        "brow_z": brow_z,
        "mouth_z": mouth_z,
        "mouth_rx": 0.0195 if is_f else 0.0235,
        "chin_z": chin_z,
        "nose_y": nose_y,
        "glasses_guard": glasses_guard,
    }
    print(f"  Auto face_cal: chin={chin_z:.3f} mouth={mouth_z:.3f} nose={nose_z:.3f} eye={eye_z:.3f} brow={brow_z:.3f} eye_x={eye_x:.3f}")
    return cal


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def smoothstep(a: float, b: float, x: float) -> float:
    if abs(b - a) < 1e-6:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def join_and_normalize_meshes(target_height: float):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No mesh objects found in imported GLB")

    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = "HeroPBRMesh"

    co = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", co)
    pts = co.reshape(-1, 3)

    min_v = pts.min(axis=0)
    max_v = pts.max(axis=0)
    size = max_v - min_v
    cx = float((min_v[0] + max_v[0]) * 0.5)
    cy = float((min_v[1] + max_v[1]) * 0.5)
    z0 = float(min_v[2])
    h = max(float(size[2]), 1e-4)
    sc = target_height / h

    pts[:, 0] = (pts[:, 0] - cx) * sc
    pts[:, 1] = (pts[:, 1] - cy) * sc
    pts[:, 2] = (pts[:, 2] - z0) * sc
    obj.data.vertices.foreach_set("co", pts.ravel())
    obj.data.update()

    if len(obj.data.polygons) > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        obj.data.update()

    return obj


def measure_landmarks(obj, is_f: bool):
    co = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", co)
    pts = co.reshape(-1, 3)
    H = float(pts[:, 2].max())

    # 1. Neck & chin measurement
    slices = []
    for zf in np.linspace(0.79, 0.89, 41):
        zc = zf * H
        band = pts[(np.abs(pts[:, 2] - zc) < 0.008 * H) & (np.abs(pts[:, 0]) < 0.14 * H)]
        if len(band) > 10:
            w = float(np.percentile(band[:, 0], 96) - np.percentile(band[:, 0], 4))
            fy = float(np.percentile(band[:, 1], 5))
            slices.append((zc, w, fy))

    neck_candidates = [s for s in slices if s[0] < 0.875 * H and s[1] < 0.17 * H]
    if neck_candidates:
        best_neck = max(neck_candidates, key=lambda s: s[2] - s[1] * 0.35)
        neck_z, neck_w, neck_fy = best_neck
    else:
        neck_z, neck_w, neck_fy = 0.825 * H, 0.13 * H, -0.05

    chin_z = neck_z + 0.025 * H
    for zc, w, fy in slices:
        if zc > neck_z + 0.005 and (neck_fy - fy) >= 0.022:
            chin_z = zc
            break
    head_z = max(neck_z + 0.012, chin_z - 0.006)

    # 2. Shoulder, elbow, wrist, hand & fingers
    sh_z = min(neck_z - (0.040 * H if is_f else 0.046 * H), 0.815 * H)
    arm_band = pts[(pts[:, 2] > 0.36 * H) & (pts[:, 2] < 0.64 * H)]
    max_x_pos = float(np.percentile(arm_band[:, 0], 99.6))
    min_x_neg = float(np.percentile(arm_band[:, 0], 0.4))
    hand_tip_x = 0.5 * (abs(max_x_pos) + abs(min_x_neg))

    outer_pts = arm_band[np.abs(arm_band[:, 0]) > hand_tip_x * 0.80]
    tip_z = float(np.median(outer_pts[:, 2])) if len(outer_pts) > 5 else 0.45 * H
    hand_min_z = float(outer_pts[:, 2].min()) if len(outer_pts) > 5 else (tip_z - 0.14)
    tip_y = float(np.median(outer_pts[:, 1])) if len(outer_pts) > 5 else 0.0

    sh_x = (0.088 if is_f else 0.115) * H
    sh_outer_band = pts[np.abs(pts[:, 2] - sh_z) < 0.025 * H]
    if len(sh_outer_band) > 20:
        sh_outer_x = float(np.percentile(np.abs(sh_outer_band[:, 0]), 98.5))
        sh_x = min(sh_x, max(0.068 * H, sh_outer_x - (0.036 if is_f else 0.048)))
    sh_band = pts[(np.abs(pts[:, 2] - sh_z) < 0.025 * H) & (np.abs(pts[:, 0]) > sh_x * 0.7) & (np.abs(pts[:, 0]) < sh_x * 1.4)]
    sh_y = float(np.median(sh_band[:, 1])) if len(sh_band) > 10 else 0.0

    p_sh_l = Vector((sh_x, sh_y, sh_z))
    p_tip_l = Vector((hand_tip_x, tip_y, tip_z))
    arm_dir = p_tip_l - p_sh_l
    p_el_l = p_sh_l + arm_dir * 0.42
    p_wr_l = p_sh_l + arm_dir * 0.78

    for p_ref in (p_el_l, p_wr_l):
        near = pts[(np.abs(pts[:, 0] - p_ref.x) < 0.04) & (np.abs(pts[:, 2] - p_ref.z) < 0.04)]
        if len(near) > 8:
            p_ref.y = float(np.median(near[:, 1]))

    # Refine actual fingertip extreme (lowest Z of hand on +X side)
    hand_pts_l = pts[(pts[:, 0] > p_wr_l.x - 0.03) & (pts[:, 2] < p_wr_l.z + 0.03) & (pts[:, 2] > hand_min_z - 0.03)]
    if len(hand_pts_l) > 20:
        low_mask = hand_pts_l[:, 2] <= np.percentile(hand_pts_l[:, 2], 6)
        p_fingertip_l = Vector((
            float(np.median(hand_pts_l[low_mask, 0])),
            float(np.median(hand_pts_l[low_mask, 1])),
            float(np.percentile(hand_pts_l[:, 2], 1.5)),
        ))
        # Thumb sits on inner (-X relative to palm) and slightly forward (-Y) side of hand
        thumb_cand = hand_pts_l[
            (hand_pts_l[:, 0] < p_wr_l.x + 0.025)
            & (hand_pts_l[:, 2] < p_wr_l.z - 0.025)
            & (hand_pts_l[:, 2] > p_fingertip_l.z + 0.045)
        ]
        if len(thumb_cand) > 15:
            p_thumb_tip_l = Vector((
                float(np.percentile(thumb_cand[:, 0], 12)),
                float(np.percentile(thumb_cand[:, 1], 25)),
                float(np.percentile(thumb_cand[:, 2], 25)),
            ))
        else:
            p_thumb_tip_l = p_wr_l + Vector((-0.015, -0.025, -0.085))
    else:
        p_fingertip_l = p_tip_l
        p_thumb_tip_l = p_wr_l + Vector((-0.015, -0.025, -0.085))

    # 3. Torso / Hips / Legs
    hip_z = (0.525 if is_f else 0.520) * H
    knee_z = 0.275 * H
    ankle_z = 0.055 * H

    leg_band = pts[(pts[:, 2] > 0.12 * H) & (pts[:, 2] < 0.34 * H)]
    left_leg = leg_band[leg_band[:, 0] > 0.015]
    right_leg = leg_band[leg_band[:, 0] < -0.015]
    if len(left_leg) > 20 and len(right_leg) > 20:
        leg_x = 0.5 * (float(np.median(left_leg[:, 0])) + abs(float(np.median(right_leg[:, 0]))))
        leg_y = 0.5 * (float(np.median(left_leg[:, 1])) + float(np.median(right_leg[:, 1])))
    else:
        leg_x = 0.062 * H
        leg_y = 0.0

    hip_x = max(leg_x * 0.96, 0.052 * H)
    torso_band = pts[(pts[:, 2] > hip_z - 0.04) & (pts[:, 2] < hip_z + 0.06) & (np.abs(pts[:, 0]) < sh_x)]
    hip_y = float(np.median(torso_band[:, 1])) if len(torso_band) > 10 else 0.0

    waist_band = pts[(np.abs(pts[:, 2] - (hip_z + 0.12 * H)) < 0.03 * H) & (np.abs(pts[:, 0]) < sh_x * 1.15)]
    waist_half_w = float(np.percentile(np.abs(waist_band[:, 0]), 95)) if len(waist_band) > 10 else (0.08 * H)

    gap_band = pts[(pts[:, 2] >= hand_min_z - 0.02) & (pts[:, 2] <= hip_z + 0.06)]
    gap_ax = np.abs(gap_band[:, 0])
    scan_lo = max(waist_half_w + 0.02, 0.12 * H)
    scan_hi = max(scan_lo + 0.04, p_wr_l.x - 0.03)
    bins = np.linspace(scan_lo, scan_hi, 40)
    counts, edges = np.histogram(gap_ax, bins=bins)
    zero_bins = np.where(counts == counts.min())[0]
    arm_gap_x = float(0.5 * (edges[zero_bins[0]] + edges[zero_bins[-1] + 1]))

    gap_z_samples = []
    gap_x_samples = []
    for zs_slice in np.linspace(max(hand_min_z, hip_z - 0.12), sh_z - 0.035 * H, 18):
        sl = pts[np.abs(pts[:, 2] - zs_slice) < 0.016]
        if len(sl) < 20:
            continue
        ax_sl = np.abs(sl[:, 0])
        max_ax_sl = float(np.percentile(ax_sl, 99.0))
        if max_ax_sl < sh_x + 0.03:
            continue
        s_lo = 0.075 * H
        s_hi = max(s_lo + 0.03, max_ax_sl - 0.028)
        h_bins = np.linspace(s_lo, s_hi, 36)
        h_cnt, h_edg = np.histogram(ax_sl, bins=h_bins)
        z_idx = np.where(h_cnt == 0)[0]
        if len(z_idx) > 0:
            splits = np.where(np.diff(z_idx) > 1)[0] + 1
            runs = np.split(z_idx, splits)
            best_run = max(runs, key=lambda r: len(r))
            gx = float(0.5 * (h_edg[best_run[0]] + h_edg[best_run[-1] + 1]))
            gap_z_samples.append(float(zs_slice))
            gap_x_samples.append(gx)

    lm = {
        "H": H,
        "hip_z": hip_z, "hip_x": hip_x, "hip_y": hip_y,
        "knee_z": knee_z, "ankle_z": ankle_z, "leg_x": leg_x, "leg_y": leg_y,
        "neck_z": neck_z, "head_z": head_z, "chin_z": chin_z,
        "sh_x": p_sh_l.x, "sh_y": p_sh_l.y, "sh_z": p_sh_l.z,
        "el_x": p_el_l.x, "el_y": p_el_l.y, "el_z": p_el_l.z,
        "wr_x": p_wr_l.x, "wr_y": p_wr_l.y, "wr_z": p_wr_l.z,
        "tip_x": p_fingertip_l.x, "tip_y": p_fingertip_l.y, "tip_z": p_fingertip_l.z,
        "thumb_x": p_thumb_tip_l.x, "thumb_y": p_thumb_tip_l.y, "thumb_z": p_thumb_tip_l.z,
        "hand_min_z": hand_min_z,
        "waist_half_w": waist_half_w,
        "arm_gap_x": arm_gap_x,
        "gap_z_samples": gap_z_samples,
        "gap_x_samples": gap_x_samples,
    }
    print(f"  Landmarks: H={H:.3f}, neck_z={neck_z:.3f}, chin_z={chin_z:.3f}, head_z={head_z:.3f}, "
          f"sh=({lm['sh_x']:.3f},{lm['sh_z']:.3f}), wr=({lm['wr_x']:.3f},{lm['wr_z']:.3f}), "
          f"tip=({lm['tip_x']:.3f},{lm['tip_z']:.3f}), thumb=({lm['thumb_x']:.3f},{lm['thumb_z']:.3f})")
    return lm


def decimate_preserving_face_and_hands(obj, target_tris: int, lm: dict, protect_face=True, protect_hands=True):
    obj.data.calc_loop_triangles()
    orig_tris = len(obj.data.loop_triangles)

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.00005, use_unselected=False, use_sharp_edge_from_normals=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    if orig_tris <= target_tris * 1.05:
        print(f"  Mesh already compact ({orig_tris} tris), skipping decimate")
        return orig_tris

    H = lm["H"]
    chin_z = lm["chin_z"]
    wr_x, wr_z = lm["wr_x"], lm["wr_z"]
    hand_min_z = lm["hand_min_z"]

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="VERT")
    bpy.ops.mesh.select_all(action="DESELECT")

    bm = bmesh.from_edit_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    zs = np.array([v.co.z for v in bm.verts], dtype=np.float32)
    ys = np.array([v.co.y for v in bm.verts], dtype=np.float32)
    head_ys = ys[zs > chin_z]
    head_y_med = float(np.median(head_ys)) if len(head_ys) > 10 else 0.0

    z_lo = min(0.835 * H, chin_z - 0.014)
    z_hi = 1.001 * H
    y_hi = head_y_med + 0.012 * H
    x_lim = 0.095 * H

    protected_verts = 0
    total_verts = len(bm.verts)
    for v in bm.verts:
        is_face = protect_face and (z_lo <= v.co.z <= z_hi) and (v.co.y <= y_hi) and (abs(v.co.x) <= x_lim)
        # Mildly protect fingers/hands so 5 fingers remain clean & separated
        is_hand = protect_hands and (abs(v.co.x) >= wr_x - 0.025) and (hand_min_z - 0.02 <= v.co.z <= wr_z + 0.02)
        if is_face:
            v.select = False
            protected_verts += 1
        elif is_hand:
            # Keep every 2nd vertex dense enough -> actually protect hands from ultra-aggressive body collapse,
            # then do a gentle separate decimation on hands if needed. For simplicity keep hands untouched (~10k verts)
            # or decimate hands lightly after!
            v.select = False
            protected_verts += 1
        else:
            v.select = True

    bm.select_flush_mode()
    bmesh.update_edit_mesh(obj.data, loop_triangles=False, destructive=False)

    body_verts = max(1, total_verts - protected_verts)
    # Reserve ~14k tris for face + hands, spend remainder on body
    body_target = max(14000, target_tris - 18000)
    body_ratio = max(0.005, min(0.95, float(body_target) / max(1.0, float(orig_tris) * (body_verts / float(total_verts)))))
    bpy.ops.mesh.decimate(ratio=body_ratio)

    # Gentle hand decimation so hands aren't 50k tris each, keeping crisp 5-finger geometry (~5k tris total for both hands)
    if protect_hands:
        bpy.ops.mesh.select_all(action="DESELECT")
        bm = bmesh.from_edit_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        hand_count = 0
        for v in bm.verts:
            if (abs(v.co.x) >= wr_x - 0.020) and (hand_min_z - 0.02 <= v.co.z <= wr_z + 0.015):
                v.select = True
                hand_count += 1
        bm.select_flush_mode()
        bmesh.update_edit_mesh(obj.data, loop_triangles=False, destructive=False)
        if hand_count > 3500:
            h_ratio = max(0.05, min(0.5, 2800.0 / float(hand_count)))
            bpy.ops.mesh.decimate(ratio=h_ratio)

    # Gentle face decimation so face stays crisp (~12k tris) without bloating mobile triangle count
    if protect_face:
        bpy.ops.mesh.select_all(action="DESELECT")
        bm = bmesh.from_edit_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        face_count = 0
        for v in bm.verts:
            if (z_lo <= v.co.z <= z_hi) and (v.co.y <= y_hi) and (abs(v.co.x) <= x_lim):
                v.select = True
                face_count += 1
        bm.select_flush_mode()
        bmesh.update_edit_mesh(obj.data, loop_triangles=False, destructive=False)
        if face_count > 10000:
            f_ratio = max(0.08, min(0.65, 7500.0 / float(face_count)))
            bpy.ops.mesh.decimate(ratio=f_ratio)

    bpy.ops.object.mode_set(mode="OBJECT")
    if len(obj.data.polygons) > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.validate(clean_customdata=False)
    obj.data.update()
    obj.data.calc_loop_triangles()
    final_tris = len(obj.data.loop_triangles)
    print(f"  Welded & Decimated: {orig_tris:,} -> {final_tris:,} tris")
    return final_tris


def downscale_textures_if_needed(max_dim: int):
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w > max_dim or h > max_dim:
            scale = max_dim / float(max(w, h))
            nw, nh = max(64, int(round(w * scale))), max(64, int(round(h * scale)))
            img.scale(nw, nh)
            img.pack()


def create_humanoid_armature(lm: dict, spring_profile: str = "hero2_qipao"):
    """
    Creates a 100% Godot 4 SkeletonProfileHumanoid-standard Armature!
    Bone naming matches Godot's built-in SkeletonProfileHumanoid verbatim so BoneMap
    and shared AnimationLibrary retargeting work seamlessly.
    """
    arm_data = bpy.data.armatures.new("GeneralSkeleton")
    arm_obj = bpy.data.objects.new("GeneralSkeleton", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    hip_z, hip_y = lm["hip_z"], lm["hip_y"]
    neck_z, head_z = lm["neck_z"], lm["head_z"]
    H = lm["H"]

    spine_z = hip_z + (neck_z - hip_z) * 0.22
    chest_z = hip_z + (neck_z - hip_z) * 0.48
    uchest_z = hip_z + (neck_z - hip_z) * 0.74

    def add_bone(bname, head, tail, parent_bone=None, roll=0.0):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if (b.tail - b.head).length < 1e-4:
            b.tail = b.head + Vector((0, 0, 0.02))
        b.roll = roll
        if parent_bone:
            b.parent = parent_bone
        return b

    # Core Spine (Godot SkeletonProfileHumanoid exact names)
    b_root   = add_bone("Root",       (0, hip_y, 0.0),         (0, hip_y, 0.12))
    b_hips   = add_bone("Hips",       (0, hip_y, hip_z),       (0, hip_y, spine_z), b_root)
    b_spine  = add_bone("Spine",      (0, hip_y, spine_z),     (0, hip_y, chest_z), b_hips)
    b_chest  = add_bone("Chest",      (0, hip_y, chest_z),     (0, lm["sh_y"], uchest_z), b_spine)
    b_uchest = add_bone("UpperChest", (0, lm["sh_y"], uchest_z), (0, lm["sh_y"], neck_z), b_chest)
    b_neck   = add_bone("Neck",       (0, lm["sh_y"], neck_z), (0, lm["sh_y"], head_z), b_uchest)
    b_head   = add_bone("Head",       (0, lm["sh_y"], head_z), (0, lm["sh_y"], H), b_neck)

    # Arms + Clavicles + Fingers + Legs (note: in Blender character faces -Y, so character's Left is +X, Right is -X!)
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        p_clav = Vector((side * (lm["sh_x"] * 0.28), lm["sh_y"] - 0.005, lm["sh_z"] + 0.012))
        p_sh   = Vector((side * lm["sh_x"],  lm["sh_y"],  lm["sh_z"]))
        p_el   = Vector((side * lm["el_x"],  lm["el_y"],  lm["el_z"]))
        p_wr   = Vector((side * lm["wr_x"],  lm["wr_y"],  lm["wr_z"]))
        p_tip  = Vector((side * lm["tip_x"], lm["tip_y"], lm["tip_z"]))
        p_palm = p_wr.lerp(p_tip, 0.44)
        p_th_tip = Vector((side * lm["thumb_x"], lm["thumb_y"], lm["thumb_z"]))
        p_th_base = p_wr.lerp(p_th_tip, 0.28)
        p_th_mid  = p_wr.lerp(p_th_tip, 0.65)

        b_clav = add_bone(f"{prefix}Shoulder", p_clav, p_sh, b_uchest)
        b_uarm = add_bone(f"{prefix}UpperArm", p_sh,   p_el, b_clav)
        b_larm = add_bone(f"{prefix}LowerArm", p_el,   p_wr, b_uarm)
        b_hand = add_bone(f"{prefix}Hand",     p_wr,   p_palm, b_larm)

        # Direction B: Collinear Twist bones (exact zero rest delta vs parent!)
        # Driven live in Godot _HumanoidLiveModifier to eliminate wrist/sleeve & shoulder candy-wrapper pinching!
        p_uarm_mid = p_sh.lerp(p_el, 0.50)
        p_larm_mid = p_el.lerp(p_wr, 0.50)
        add_bone(f"{prefix}UpperArmTwist", p_sh,       p_uarm_mid, b_uarm)
        add_bone(f"{prefix}LowerArmTwist", p_larm_mid, p_wr,       b_larm)

        # Dedicated detached-prop grip socket bone sitting squarely in the inner palm / thumb-index web
        # (completely clear of wide sleeves/cuffs — Godot BoneAttachment3D binds to bone HEAD!)
        p_grip = p_palm.lerp(p_tip, 0.36) + Vector((-side * 0.018, -0.018, 0.0))
        b_grip = add_bone(f"{prefix}HandGrip", p_grip, p_grip + Vector((-side * 0.015, -0.055, -0.015)), b_hand)
        b_grip.use_deform = False

        # Articulated Thumb + 4-finger proximal/distal chain (enables holding fan / pinching chips / gestures!)
        b_th1 = add_bone(f"{prefix}ThumbMetacarpal", p_th_base, p_th_mid, b_hand)
        add_bone(f"{prefix}ThumbDistal", p_th_mid, p_th_tip, b_th1)

        # Four fingers arrayed slightly along hand front-to-back (-Y is index, +Y is little finger in A-pose)
        finger_defs = [
            ("Index",  -0.020, 0.96),
            ("Middle", -0.005, 1.00),
            ("Ring",    0.010, 0.94),
            ("Little",  0.024, 0.84),
        ]
        for fname, y_off, len_sc in finger_defs:
            f_base = p_palm + Vector((0.0, y_off, 0.006))
            f_tip = f_base + (p_tip - p_palm) * len_sc
            f_mid = f_base.lerp(f_tip, 0.55)
            b_fp = add_bone(f"{prefix}{fname}Proximal", f_base, f_mid, b_hand)
            add_bone(f"{prefix}{fname}Distal", f_mid, f_tip, b_fp)

        # Legs + Toes
        p_hip  = Vector((side * lm["hip_x"], lm["leg_y"], hip_z - 0.02))
        p_knee = Vector((side * lm["leg_x"], lm["leg_y"], lm["knee_z"]))
        p_ank  = Vector((side * lm["leg_x"], lm["leg_y"], lm["ankle_z"]))
        p_ball = Vector((side * lm["leg_x"], lm["leg_y"] - 0.085, 0.018))
        p_toe  = Vector((side * lm["leg_x"], lm["leg_y"] - 0.145, 0.012))

        b_uleg = add_bone(f"{prefix}UpperLeg", p_hip,  p_knee, b_hips)
        b_lleg = add_bone(f"{prefix}LowerLeg", p_knee, p_ank,  b_uleg)
        b_foot = add_bone(f"{prefix}Foot",     p_ank,  p_ball, b_lleg)
        add_bone(f"{prefix}Toes",              p_ball, p_toe,  b_foot)

    # Secondary Physics / Multi-Strand AAA SpringBone Chains (7-13 chains per character!)
    # Driven natively in Godot 4.8 by C++ SpringBoneSimulator3D + head/torso/leg colliders!
    hip_z_b = lm["hip_z"]
    head_z_b = lm["head_z"]
    sh_z_b = lm["sh_z"]
    sh_x_b = lm["sh_x"]

    if spring_profile == "hero2_qipao":
        # 12 chains: 6 head/hair/jewelry + 2 flared crimson bell sleeves + 4-panel asymmetric brocade qipao skirt!
        b_hl1 = add_bone("HairLockR",        (-0.074, -0.055, 1.566), (-0.077, -0.052, 1.514), b_head)
        add_bone("HairLockR_02",             (-0.077, -0.052, 1.514), (-0.079, -0.048, 1.456), b_hl1)
        b_el1 = add_bone("EarringL",         (0.068,  -0.004, 1.540), (0.069,  -0.004, 1.510), b_head)
        add_bone("EarringL_02",              (0.069,  -0.004, 1.510), (0.069,  -0.004, 1.478), b_el1)
        b_er1 = add_bone("EarringR",         (-0.064, -0.012, 1.540), (-0.065, -0.012, 1.504), b_head)
        add_bone("EarringR_02",              (-0.065, -0.012, 1.504), (-0.066, -0.012, 1.464), b_er1)
        b_ht1 = add_bone("HairpinTasselR",   (-0.126,  0.092, 1.662), (-0.128,  0.093, 1.612), b_head)
        add_bone("HairpinTasselR_02",        (-0.128,  0.093, 1.612), (-0.130,  0.094, 1.558), b_ht1)
        add_bone("HairBangL",                (0.052,  -0.062, 1.620), (0.060,  -0.064, 1.560), b_head)
        add_bone("HairpinWingR",             (-0.095,  0.045, 1.690), (-0.145,  0.065, 1.725), b_head)
        add_bone("SleeveCuffL", (0.312, 0.006, 1.122), (0.362, 0.005, 1.032), eb["LeftLowerArm"])
        add_bone("SleeveCuffR", (-0.312, 0.006, 1.122), (-0.362, 0.005, 1.032), eb["RightLowerArm"])
        # 4-panel rippling qipao hem (FrontL/R + BackL/R double-segment!)
        for tag, x0, y0, y1, y2 in (
            ("SkirtFrontL",  0.075, -0.088, -0.092, -0.096),
            ("SkirtFrontR", -0.045, -0.088, -0.092, -0.096),
            ("SkirtBackL",   0.068,  0.098,  0.106,  0.114),
            ("SkirtBackR",  -0.068,  0.098,  0.106,  0.114),
        ):
            b1 = add_bone(f"{tag}_01", (x0, y0, 0.700), (x0, y1, 0.520), b_hips)
            add_bone(f"{tag}_02",      (x0, y1, 0.520), (x0, y2, 0.340), b1)

    elif spring_profile in ("male_coat", "male_suit"):
        # 6-panel 360° rippling mafia trench coat / tailored suit hem + necklace/hair fringe!
        is_short = (spring_profile == "male_suit")
        dz1 = 0.10 if is_short else 0.15
        dz2 = 0.18 if is_short else 0.28
        for tag, x0, y0 in (("CoatFrontL", 0.095, -0.105), ("CoatFrontR", -0.095, -0.105)):
            b1 = add_bone(f"{tag}_01", (x0, y0, hip_z_b - 0.01), (x0, y0 - 0.008, hip_z_b - dz1), b_hips)
            if not is_short:
                add_bone(f"{tag}_02",  (x0, y0 - 0.008, hip_z_b - dz1), (x0, y0 - 0.012, hip_z_b - dz2), b1)
        for tag, x0, y0 in (("CoatBackL", 0.078, 0.112), ("CoatBackR", -0.078, 0.112)):
            b1 = add_bone(f"{tag}_01", (x0, y0, hip_z_b - 0.01), (x0, y0 + 0.010, hip_z_b - dz1), b_hips)
            if not is_short:
                add_bone(f"{tag}_02",  (x0, y0 + 0.010, hip_z_b - dz1), (x0, y0 + 0.016, hip_z_b - dz2), b1)
        add_bone("CoatSideL", (0.165, 0.015, hip_z_b - 0.02), (0.175, 0.015, hip_z_b - dz2), b_hips)
        add_bone("CoatSideR", (-0.165, 0.015, hip_z_b - 0.02), (-0.175, 0.015, hip_z_b - dz2), b_hips)
        add_bone("HairBangL", (0.036, -0.095, head_z_b + 0.14), (0.042, -0.102, head_z_b + 0.09), b_head)
        if spring_profile == "male_coat":
            add_bone("Necklace_01", (0.0, -0.105, sh_z_b - 0.02), (0.0, -0.115, sh_z_b - 0.09), b_uchest)

    elif spring_profile == "male_haori":
        # 12 chains: twin waist obi tassels + 4-panel haori tail + 2 wide kimono sleeves + 4 spiky hair strands!
        add_bone("ObiTasselL", (0.042, -0.125, hip_z_b + 0.06), (0.055, -0.138, hip_z_b - 0.08), b_hips)
        add_bone("ObiTasselR", (-0.042, -0.125, hip_z_b + 0.06), (-0.055, -0.138, hip_z_b - 0.08), b_hips)
        for tag, x0 in (("CoatBackL", 0.075), ("CoatBackR", -0.075)):
            b1 = add_bone(f"{tag}_01", (x0, 0.112, hip_z_b - 0.01), (x0, 0.122, hip_z_b - 0.14), b_hips)
            add_bone(f"{tag}_02",      (x0, 0.122, hip_z_b - 0.14), (x0, 0.130, hip_z_b - 0.27), b1)
        add_bone("CoatSideL", (0.162, 0.015, hip_z_b - 0.02), (0.172, 0.015, hip_z_b - 0.26), b_hips)
        add_bone("CoatSideR", (-0.162, 0.015, hip_z_b - 0.02), (-0.172, 0.015, hip_z_b - 0.26), b_hips)
        la_l, la_r = eb["LeftLowerArm"], eb["RightLowerArm"]
        add_bone("SleeveCuffL", la_l.head.lerp(la_l.tail, 0.45), la_l.tail, la_l)
        add_bone("SleeveCuffR", la_r.head.lerp(la_r.tail, 0.45), la_r.tail, la_r)
        add_bone("HairBackL", (0.052, 0.086, head_z_b + 0.03), (0.060, 0.095, head_z_b - 0.06), b_head)
        add_bone("HairBackR", (-0.052, 0.086, head_z_b + 0.03), (-0.060, 0.095, head_z_b - 0.06), b_head)
        add_bone("HairBangL", (0.048, -0.095, head_z_b + 0.13), (0.055, -0.105, head_z_b + 0.05), b_head)
        add_bone("HairBangR", (-0.048, -0.095, head_z_b + 0.13), (-0.055, -0.105, head_z_b + 0.05), b_head)

    elif spring_profile == "female_bustle":
        # 12 chains: twin gold shoulder epaulettes + 6-panel pleated red bustle skirt + 4-strand bob hair!
        add_bone("EpauletteL", (sh_x_b + 0.025, 0.0, sh_z_b + 0.038), (sh_x_b + 0.052, 0.0, sh_z_b - 0.015), eb["LeftShoulder"])
        add_bone("EpauletteR", (-sh_x_b - 0.025, 0.0, sh_z_b + 0.038), (-sh_x_b - 0.052, 0.0, sh_z_b - 0.015), eb["RightShoulder"])
        add_bone("SkirtFrontL", (0.088, -0.105, hip_z_b - 0.01), (0.100, -0.118, hip_z_b - 0.14), b_hips)
        add_bone("SkirtFrontR", (-0.088, -0.105, hip_z_b - 0.01), (-0.100, -0.118, hip_z_b - 0.14), b_hips)
        add_bone("SkirtSideL",  (0.165, 0.010, hip_z_b - 0.01), (0.198, 0.010, hip_z_b - 0.16), b_hips)
        add_bone("SkirtSideR",  (-0.165, 0.010, hip_z_b - 0.01), (-0.198, 0.010, hip_z_b - 0.16), b_hips)
        for tag, x0 in (("SkirtBackL", 0.068), ("SkirtBackR", -0.068)):
            b1 = add_bone(f"{tag}_01", (x0, 0.105, hip_z_b - 0.01), (x0, 0.120, hip_z_b - 0.16), b_hips)
            add_bone(f"{tag}_02",      (x0, 0.120, hip_z_b - 0.16), (x0, 0.132, hip_z_b - 0.30), b1)
        add_bone("HairSideL", (0.078, 0.005, head_z_b + 0.05), (0.086, 0.005, head_z_b - 0.04), b_head)
        add_bone("HairSideR", (-0.078, 0.005, head_z_b + 0.05), (-0.086, 0.005, head_z_b - 0.04), b_head)
        add_bone("HairBackL", (0.048, 0.085, head_z_b + 0.04), (0.054, 0.094, head_z_b - 0.05), b_head)
        add_bone("HairBackR", (-0.048, 0.085, head_z_b + 0.04), (-0.054, 0.094, head_z_b - 0.05), b_head)

    elif spring_profile in ("female_long_hair", "female_ol_long"):
        # 10 chains: 5-strand flowing long hair curtain (all double-seg!) + twin bangs + hip charm / blazer tails!
        is_ol = (spring_profile == "female_ol_long")
        h_len1 = 0.16 if is_ol else 0.13
        h_len2 = 0.33 if is_ol else 0.26
        for tag, x0 in (("HairBackL", 0.072), ("HairBack", 0.0), ("HairBackR", -0.072)):
            b1 = add_bone(f"{tag}_01", (x0, 0.092, head_z_b + 0.01), (x0, 0.104, head_z_b - h_len1), b_head)
            add_bone(f"{tag}_02",      (x0, 0.104, head_z_b - h_len1), (x0, 0.112, head_z_b - h_len2), b1)
        for tag, sx in (("HairSideL", 1.0), ("HairSideR", -1.0)):
            b1 = add_bone(f"{tag}_01", (sx * 0.082, 0.008, head_z_b + 0.02), (sx * 0.092, 0.005, head_z_b - 0.09), b_head)
            add_bone(f"{tag}_02",      (sx * 0.092, 0.005, head_z_b - 0.09), (sx * 0.098, 0.002, head_z_b - 0.19), b1)
        add_bone("HairBangL", (0.046, -0.095, head_z_b + 0.12), (0.052, -0.102, head_z_b + 0.04), b_head)
        add_bone("HairBangR", (-0.046, -0.095, head_z_b + 0.12), (-0.052, -0.102, head_z_b + 0.04), b_head)
        if is_ol:
            add_bone("CoatFrontL", (0.085, -0.098, hip_z_b + 0.03), (0.092, -0.105, hip_z_b - 0.08), b_hips)
            add_bone("CoatFrontR", (-0.085, -0.098, hip_z_b + 0.03), (-0.092, -0.105, hip_z_b - 0.08), b_hips)
            add_bone("CoatBack_01", (0.0, 0.105, hip_z_b + 0.02), (0.0, 0.115, hip_z_b - 0.10), b_hips)
        else:
            add_bone("HipChainL", (0.135, -0.068, hip_z_b + 0.04), (0.165, -0.045, hip_z_b - 0.05), b_hips)
            add_bone("SkirtFront_01", (0.0, -0.105, hip_z_b - 0.04), (0.0, -0.110, hip_z_b - 0.18), b_hips)
            add_bone("SkirtBack_01",  (0.0,  0.108, hip_z_b - 0.04), (0.0,  0.115, hip_z_b - 0.18), b_hips)

    elif spring_profile == "female_bob":
        # 8 chains: 5-strand bouncy soft bob hair + lace sweater-dress hem ripple + collarbone pendant!
        add_bone("HairBackL",   (0.056, 0.082, head_z_b + 0.03), (0.062, 0.090, head_z_b - 0.06), b_head)
        add_bone("HairBack_01", (0.000, 0.086, head_z_b + 0.03), (0.000, 0.094, head_z_b - 0.06), b_head)
        add_bone("HairBackR",   (-0.056, 0.082, head_z_b + 0.03), (-0.062, 0.090, head_z_b - 0.06), b_head)
        for tag, sx in (("HairSideL", 1.0), ("HairSideR", -1.0)):
            b1 = add_bone(f"{tag}_01", (sx * 0.080, 0.005, head_z_b + 0.05), (sx * 0.086, 0.005, head_z_b - 0.01), b_head)
            add_bone(f"{tag}_02",      (sx * 0.086, 0.005, head_z_b - 0.01), (sx * 0.082, 0.002, head_z_b - 0.06), b1)
        add_bone("SkirtFront_01", (0.0, -0.105, hip_z_b - 0.05), (0.0, -0.110, hip_z_b - 0.19), b_hips)
        add_bone("SkirtBack_01",  (0.0,  0.108, hip_z_b - 0.05), (0.0,  0.114, hip_z_b - 0.19), b_hips)
        add_bone("Necklace_01",   (0.0, -0.092, sh_z_b + 0.01), (0.0, -0.100, sh_z_b - 0.05), b_uchest)

    elif spring_profile == "dealer_gown":
        # 13 chains: 5-strand wavy chestnut hair + twin 2-seg pearl earrings + 6-panel floor-length mermaid gown!
        for tag, x0 in (("HairBackL", 0.070), ("HairBack", 0.0), ("HairBackR", -0.070)):
            b1 = add_bone(f"{tag}_01", (x0, 0.092, head_z_b + 0.01), (x0, 0.104, head_z_b - 0.12), b_head)
            add_bone(f"{tag}_02",      (x0, 0.104, head_z_b - 0.12), (x0, 0.112, head_z_b - 0.24), b1)
        for tag, sx in (("HairSideL", 1.0), ("HairSideR", -1.0)):
            b1 = add_bone(f"{tag}_01", (sx * 0.082, 0.008, head_z_b + 0.02), (sx * 0.090, 0.005, head_z_b - 0.07), b_head)
            add_bone(f"{tag}_02",      (sx * 0.090, 0.005, head_z_b - 0.07), (sx * 0.095, 0.002, head_z_b - 0.15), b1)
        for tag, sx in (("EarringL", 1.0), ("EarringR", -1.0)):
            b1 = add_bone(tag, (sx * 0.072, -0.010, head_z_b + 0.042), (sx * 0.073, -0.010, head_z_b + 0.010), b_head)
            add_bone(f"{tag}_02", (sx * 0.073, -0.010, head_z_b + 0.010), (sx * 0.074, -0.010, head_z_b - 0.022), b1)
        for tag, x0, y0, y1, y2 in (
            ("SkirtFrontL",  0.072, -0.095, -0.102, -0.110),
            ("SkirtFrontR", -0.072, -0.095, -0.102, -0.110),
            ("SkirtSideL",   0.145,  0.010,  0.012,  0.016),
            ("SkirtSideR",  -0.145,  0.010,  0.012,  0.016),
            ("SkirtBackL",   0.072,  0.102,  0.112,  0.124),
            ("SkirtBackR",  -0.072,  0.102,  0.112,  0.124),
        ):
            b1 = add_bone(f"{tag}_01", (x0, y0, 0.680), (x0, y1, 0.460), b_hips)
            add_bone(f"{tag}_02",      (x0, y1, 0.460), (x0, y2, 0.240), b1)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def skin_humanoid_mesh(mesh_obj, arm_obj, lm: dict, is_f: bool, spring_profile: str = "hero2_qipao"):
    """
    Upgraded Humanoid Skinning:
      - Smooth clavicle (LeftShoulder/RightShoulder) deltoid transition so raising arms never pinches!
      - Strict empty-air corridor isolation between torso/qipao and sleeves/arms!
      - Thumb vs. 4-finger proximal/distal separation so hands can hold props & gesture!
      - Dedicated secondary bone weights for Hero 2's HairLockR & crimson EarringL/R tassels!
      - Rigid facial lock (z >= chin_z -> Head=1.0, excluding secondary lock/earrings) so face never warps!
    """
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj

    vgroups = {b.name: mesh_obj.vertex_groups.new(name=b.name) for b in arm_obj.data.bones}

    H = lm["H"]
    hip_z = lm["hip_z"]
    neck_z = lm["neck_z"]
    head_z = lm["head_z"]
    chin_z = lm["chin_z"]
    knee_z = lm["knee_z"]
    ankle_z = lm["ankle_z"]
    sh_x, sh_y, sh_z = lm["sh_x"], lm["sh_y"], lm["sh_z"]
    wr_x, wr_y, wr_z = lm["wr_x"], lm["wr_y"], lm["wr_z"]
    tip_x, tip_y, tip_z = lm["tip_x"], lm["tip_y"], lm["tip_z"]
    thumb_x, thumb_y, thumb_z = lm["thumb_x"], lm["thumb_y"], lm["thumb_z"]
    hand_min_z = lm["hand_min_z"]
    arm_gap_x = lm["arm_gap_x"]

    spine_z = hip_z + (neck_z - hip_z) * 0.22
    chest_z = hip_z + (neck_z - hip_z) * 0.48
    uchest_z = hip_z + (neck_z - hip_z) * 0.74

    p_sh_l = Vector((sh_x, sh_y, sh_z))
    p_wr_l = Vector((wr_x, wr_y, wr_z))
    p_tip_l = Vector((tip_x, tip_y, tip_z))
    p_palm_l = p_wr_l.lerp(p_tip_l, 0.44)
    p_thumb_l = Vector((thumb_x, thumb_y, thumb_z))

    arm_vec_l = p_wr_l - p_sh_l
    arm_len_sq = max(1e-5, arm_vec_l.length_squared)

    hand_vec_l = p_tip_l - p_wr_l
    hand_len_sq = max(1e-5, hand_vec_l.length_squared)

    gap_zs = lm.get("gap_z_samples") or []
    gap_xs = lm.get("gap_x_samples") or []
    armpit_x0, armpit_z0 = sh_x * 0.88, sh_z - 0.045 * H
    armpit_x1, armpit_z1 = arm_gap_x, hip_z + 0.02 * H

    def eval_torso_edge_x(zv: float) -> float:
        if len(gap_zs) >= 2:
            if zv <= gap_zs[0]:
                return gap_xs[0]
            if zv <= gap_zs[-1]:
                return float(np.interp(zv, gap_zs, gap_xs))
            u_top = max(0.0, min(1.0, (zv - gap_zs[-1]) / max(0.03, sh_z - gap_zs[-1])))
            return gap_xs[-1] * (1.0 - u_top) + armpit_x0 * u_top
        tz = max(0.0, min(1.0, (armpit_z0 - zv) / max(1e-4, armpit_z0 - armpit_z1)))
        return armpit_x0 * (1.0 - tz) + armpit_x1 * tz

    max_arm_r = 0.165 if not is_f else 0.135

    for v in mesh_obj.data.vertices:
        co = v.co
        x, y, z = co.x, co.y, co.z
        ax = abs(x)
        prefix = "Left" if x >= 0.0 else "Right"

        # 1. Head & Neck zone
        if z > neck_z - 0.030 and ax < sh_x * 0.96:
            w_head = smoothstep(head_z - 0.018, chin_z - 0.002, z)
            w_neck = smoothstep(neck_z - 0.025, neck_z + 0.008, z) * (1.0 - w_head)
            w_uc = max(0.0, 1.0 - w_head - w_neck)
            wmap = {"Head": w_head, "Neck": w_neck, "UpperChest": w_uc}
        else:
            co_pos = Vector((ax, y, z))
            t_arm = (co_pos - p_sh_l).dot(arm_vec_l) / arm_len_sq
            t_clamped = max(0.0, min(1.65, t_arm))
            proj = p_sh_l + arm_vec_l * t_clamped
            d_arm = (co_pos - proj).length

            torso_edge_x = eval_torso_edge_x(z)
            in_hand_box = (ax > torso_edge_x and z >= hand_min_z - 0.06 and z <= wr_z + 0.10)
            is_arm_zone = in_hand_box or (
                z >= hand_min_z - 0.06
                and z <= sh_z + 0.10
                and d_arm < max_arm_r
                and ax > torso_edge_x
            )

            if is_arm_zone:
                if len(gap_zs) >= 2 and z <= gap_zs[-1] + 0.005:
                    w_arm = 1.0
                else:
                    w_arm = 1.0 if in_hand_box else max(
                        smoothstep(torso_edge_x - 0.012, torso_edge_x + 0.034, ax),
                        smoothstep(0.10, 0.26, t_arm),
                    )

                # Smooth Clavicle (Shoulder) share around upper shoulder cap (t_arm near 0..0.18)
                w_clav = (1.0 - smoothstep(-0.04, 0.18, t_arm)) * (1.0 - w_arm * 0.45)

                # Hand & Fingers breakdown when t_arm >= 0.90
                t_hand = (co_pos - p_wr_l).dot(hand_vec_l) / hand_len_sq
                w_hand_total = 1.0 if (in_hand_box and t_arm >= 0.94) else smoothstep(0.86, 1.02, t_arm)
                w_larm = smoothstep(0.38, 0.56, t_arm) * (1.0 - w_hand_total)
                w_uarm = max(0.0, 1.0 - w_larm - w_hand_total)

                u_uarm_base = w_arm * w_uarm * (0.45 + 0.55 * smoothstep(0.0, 0.16, t_arm))
                t_uarm_tw = 1.0 - smoothstep(0.08, 0.38, t_arm)
                t_larm_tw = smoothstep(0.54, 0.92, t_arm)

                wmap = {
                    "UpperChest": max(0.0, (1.0 - w_arm) * (1.0 - w_clav)),
                    f"{prefix}Shoulder": max(0.0, (1.0 - w_arm) * w_clav + w_arm * w_uarm * (1.0 - smoothstep(0.0, 0.16, t_arm)) * 0.55),
                    f"{prefix}UpperArmTwist": u_uarm_base * t_uarm_tw,
                    f"{prefix}UpperArm": u_uarm_base * (1.0 - t_uarm_tw),
                    f"{prefix}LowerArm": w_arm * w_larm * (1.0 - t_larm_tw),
                    f"{prefix}LowerArmTwist": w_arm * w_larm * t_larm_tw,
                }

                if w_hand_total > 0.005:
                    # Distinguish Thumb vs 4 fingers vs Palm
                    d_thumb = (co_pos - p_thumb_l).length
                    is_thumb = (d_thumb < 0.045) and (ax < p_palm_l.x - 0.002) and (t_hand > 0.16) and (t_hand < 0.85)
                    if is_thumb:
                        w_th_d = smoothstep(0.45, 0.72, t_hand)
                        wmap[f"{prefix}ThumbDistal"] = w_arm * w_hand_total * w_th_d
                        wmap[f"{prefix}ThumbMetacarpal"] = w_arm * w_hand_total * (1.0 - w_th_d)
                    elif t_hand > 0.44:
                        # 4 fingers split gently by Y coordinate (front=-Y -> Index, back=+Y -> Little)
                        # Softmax-stabilized (subtract min_d2) so wide male hands NEVER underflow to Hips!
                        rel_y = y - p_palm_l.y
                        f_centers = [("Index", -0.024), ("Middle", -0.006), ("Ring", 0.012), ("Little", 0.028)]
                        d2s = {fn: ((rel_y - fy) / 0.022) ** 2 for fn, fy in f_centers}
                        min_d2 = min(d2s.values())
                        f_ws = {fn: math.exp(-(d2 - min_d2)) for fn, d2 in d2s.items()}
                        f_sum = max(1e-6, sum(f_ws.values()))
                        w_dist = smoothstep(0.68, 0.86, t_hand)
                        w_prox = smoothstep(0.42, 0.56, t_hand) * (1.0 - w_dist)
                        w_palm = max(0.0, 1.0 - w_prox - w_dist)
                        wmap[f"{prefix}Hand"] = w_arm * w_hand_total * w_palm
                        for fn, fw in f_ws.items():
                            share = fw / f_sum
                            if w_prox * share > 0.002:
                                wmap[f"{prefix}{fn}Proximal"] = w_arm * w_hand_total * w_prox * share
                            if w_dist * share > 0.002:
                                wmap[f"{prefix}{fn}Distal"] = w_arm * w_hand_total * w_dist * share
                    else:
                        wmap[f"{prefix}Hand"] = w_arm * w_hand_total
            elif z >= hip_z - 0.03:
                # 3. Torso (Hips -> Spine -> Chest -> UpperChest + gentle Clavicle on outer upper shoulders)
                w_uc = smoothstep(chest_z + 0.02, uchest_z + 0.04, z)
                w_ch = smoothstep(spine_z + 0.02, chest_z + 0.04, z) * (1.0 - w_uc)
                w_sp = smoothstep(hip_z + 0.01, spine_z + 0.04, z) * (1.0 - w_ch - w_uc)
                w_hi = max(0.0, 1.0 - w_sp - w_ch - w_uc)

                # Outer collar / shoulder strap smoothly shared with Clavicle for natural shrugging
                w_cl = smoothstep(sh_z - 0.05, sh_z + 0.01, z) * smoothstep(sh_x * 0.45, sh_x * 0.92, ax) * 0.55
                wmap = {
                    "Hips": w_hi,
                    "Spine": w_sp,
                    "Chest": w_ch,
                    "UpperChest": w_uc * (1.0 - w_cl),
                    f"{prefix}Shoulder": w_uc * w_cl,
                }
            else:
                # 4. Lower body / Legs / Skirt / Toes
                w_toe = smoothstep(ankle_z - 0.010, ankle_z - 0.032, z) * smoothstep(lm["leg_y"] - 0.04, lm["leg_y"] - 0.10, y)
                w_foot = smoothstep(ankle_z + 0.045, ankle_z - 0.015, z) * (1.0 - w_toe)
                w_lleg = smoothstep(knee_z + 0.055, knee_z - 0.055, z) * (1.0 - w_foot - w_toe)
                w_uleg = max(0.0, 1.0 - w_lleg - w_foot - w_toe)
                w_hip = smoothstep(hip_z - 0.16, hip_z - 0.02, z)

                hip_share = w_hip * 0.62
                leg_share = 1.0 - hip_share
                wmap = {
                    "Hips": hip_share,
                    f"{prefix}UpperLeg": leg_share * w_uleg,
                    f"{prefix}LowerLeg": leg_share * w_lleg,
                    f"{prefix}Foot": leg_share * w_foot,
                    f"{prefix}Toes": leg_share * w_toe,
                }

        tot = sum(wmap.values())
        if tot <= 1e-6:
            vgroups["Hips"].add([v.index], 1.0, "REPLACE")
        else:
            for bname, w in wmap.items():
                if w > 0.002 and bname in vgroups:
                    vgroups[bname].add([v.index], w / tot, "REPLACE")

    # Smooth vertex weights gently along topology
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.45, repeat=3, expand=0.0)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # CRITICAL POST-LOCK: Lock skull/face/jaw/lips/cheeks strictly to Head=1.0
    # EXCEPT Hero 2's separated flowing secondary physics chains (HairLockR, EarringL/R, HairpinTasselR)!
    head_vg = vgroups["Head"]
    other_vgs = [vg for bname, vg in vgroups.items() if bname != "Head"]
    skull_indices = []
    # Map: vert_idx -> [(bone_name, weight), ...] for 2-segment secondary head chains
    sec_head_assign = {}

    for v in mesh_obj.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        if spring_profile == "hero2_qipao":
            # 1. Front-right wavy hair lock hanging down past right cheek (2 segments: HairLockR -> HairLockR_02)
            if (-0.110 <= x <= -0.054) and (y < -0.025) and (1.450 <= z <= 1.570):
                t_tot = smoothstep(1.568, 1.515, z)
                t_tip = smoothstep(1.522, 1.478, z)
                sec_head_assign[v.index] = [
                    ("Head", 1.0 - t_tot),
                    ("HairLockR", t_tot * (1.0 - t_tip)),
                    ("HairLockR_02", t_tot * t_tip),
                ]
                continue
            # 2. Left crimson tassel earring (2 segments: EarringL -> EarringL_02)
            if (0.052 <= x <= 0.092) and (-0.045 <= y <= 0.016) and (1.465 <= z <= 1.540):
                t_tot = smoothstep(1.538, 1.515, z)
                t_tip = smoothstep(1.514, 1.490, z)
                sec_head_assign[v.index] = [
                    ("Head", 1.0 - t_tot),
                    ("EarringL", t_tot * (1.0 - t_tip)),
                    ("EarringL_02", t_tot * t_tip),
                ]
                continue
            # 3. Right crimson tassel earring (2 segments: EarringR -> EarringR_02)
            if (-0.088 <= x <= -0.049) and (-0.036 <= y <= 0.015) and (1.460 <= z <= 1.540):
                t_tot = smoothstep(1.538, 1.512, z)
                t_tip = smoothstep(1.510, 1.482, z)
                sec_head_assign[v.index] = [
                    ("Head", 1.0 - t_tot),
                    ("EarringR", t_tot * (1.0 - t_tip)),
                    ("EarringR_02", t_tot * t_tip),
                ]
                continue
            # 4. Hanging crimson tassel on gold butterfly hairpin (2 segments: HairpinTasselR -> HairpinTasselR_02)
            if (-0.148 <= x <= -0.112) and (0.065 <= y <= 0.120) and (1.550 <= z <= 1.678):
                t_tot = smoothstep(1.668, 1.622, z)
                t_tip = smoothstep(1.620, 1.576, z)
                sec_head_assign[v.index] = [
                    ("Head", 1.0 - t_tot),
                    ("HairpinTasselR", t_tot * (1.0 - t_tip)),
                    ("HairpinTasselR_02", t_tot * t_tip),
                ]
                continue
        elif spring_profile == "dealer_gown":
            # 2-segment pearl drop earrings on Chief Dealer 99
            if (0.056 <= abs(x) <= 0.095) and (-0.042 <= y <= 0.016) and (head_z - 0.025 <= z <= head_z + 0.045):
                t_tot = smoothstep(head_z + 0.040, head_z + 0.005, z)
                t_tip = smoothstep(head_z + 0.012, head_z - 0.015, z)
                ebn = "EarringL" if x > 0 else "EarringR"
                sec_head_assign[v.index] = [
                    ("Head", 1.0 - t_tot),
                    (ebn, t_tot * (1.0 - t_tip)),
                    (f"{ebn}_02", t_tot * t_tip),
                ]
                continue

        # Dynamic chin/jawline lock to Head=1.0 for ALL heights (eliminates chin spikes on upward head pitches!)
        if z >= chin_z - 0.002 or (y < -0.022 and z >= chin_z - 0.030 and abs(x) < 0.068):
            skull_indices.append(v.index)

    if skull_indices:
        for vg in other_vgs:
            vg.remove(skull_indices)
        head_vg.add(skull_indices, 1.0, "REPLACE")

    def shift_weights(v, pairs):
        tot_add = sum(w for _, w in pairs)
        if tot_add <= 0.015:
            return False
        tot_add = min(0.82, tot_add)
        existing = [(g.group, g.weight) for g in v.groups if g.weight > 0.005]
        scale_old = 1.0 - tot_add
        for gid, gw in existing:
            mesh_obj.vertex_groups[gid].add([v.index], gw * scale_old, "REPLACE")
        for bname, w in pairs:
            if w > 0.015 and bname in vgroups:
                vgroups[bname].add([v.index], w, "REPLACE")
        return True

    def split_strands(val: float, centers: list, sigma: float) -> list:
        d2s = [((val - c) / sigma) ** 2 for _, c in centers]
        m = min(d2s)
        ws = [math.exp(-(d - m)) for d in d2s]
        s = max(1e-6, sum(ws))
        return [(name, w / s) for (name, _), w in zip(centers, ws) if (w / s) > 0.04]

    if spring_profile == "hero2_qipao":
        if sec_head_assign:
            idxs = list(sec_head_assign.keys())
            for vg in vgroups.values():
                vg.remove(idxs)
            for idx, pairs in sec_head_assign.items():
                for bname, w in pairs:
                    if w > 0.015 and bname in vgroups:
                        vgroups[bname].add([idx], w, "REPLACE")
            print(f"  Head SpringBone chains bound: {len(sec_head_assign)} verts (HairLockR, EarringL/R, HairpinTasselR)")

        # Subtle front-left fringe + butterfly hairpin wing tip micro-tremor
        extra_h2 = 0
        for v in mesh_obj.data.vertices:
            x, y, z = v.co.x, v.co.y, v.co.z
            if (0.045 <= x <= 0.088) and (y < -0.042) and (1.555 <= z <= 1.630):
                w_b = smoothstep(1.628, 1.575, z) * 0.45
                if shift_weights(v, [("HairBangL", w_b)]):
                    extra_h2 += 1
            elif (-0.165 <= x <= -0.095) and (0.025 <= y <= 0.095) and (1.675 <= z <= 1.755):
                w_w = smoothstep(-0.095, -0.145, x) * 0.55
                if shift_weights(v, [("HairpinWingR", w_w)]):
                    extra_h2 += 1

        sleeve_bound = 0
        for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
            la_bone = arm_obj.data.bones[f"{prefix}LowerArm"]
            p_el_v = la_bone.head_local.copy()
            v_la = la_bone.tail_local - la_bone.head_local
            la_len = max(1e-5, v_la.length)
            u_la = v_la / la_len
            for v in mesh_obj.data.vertices:
                if v.co.x * side < 0.21 or not (0.96 <= v.co.z <= 1.23):
                    continue
                rel = v.co - p_el_v
                t_p = rel.dot(u_la) / la_len
                if not (0.52 <= t_p <= 1.18):
                    continue
                rad = (rel - u_la * (t_p * la_len)).length
                if rad <= 0.050:
                    continue
                w_cuff = smoothstep(0.050, 0.092, rad) * smoothstep(0.54, 0.94, t_p) * 0.68
                if shift_weights(v, [(f"SleeveCuff{prefix[0]}", w_cuff)]):
                    sleeve_bound += 1

        # 4-panel asymmetric rippling qipao skirt aprons (SkirtFrontL/R + SkirtBackL/R double-segment!)
        l_leg_xy = Vector((arm_obj.data.bones["LeftUpperLeg"].head_local.x, arm_obj.data.bones["LeftUpperLeg"].head_local.y))
        r_leg_xy = Vector((arm_obj.data.bones["RightUpperLeg"].head_local.x, arm_obj.data.bones["RightUpperLeg"].head_local.y))
        skirt_bound = 0
        for v in mesh_obj.data.vertices:
            x, y, z = v.co.x, v.co.y, v.co.z
            if not (0.30 <= z <= 0.71):
                continue
            v_xy = Vector((x, y))
            d_leg = min((v_xy - l_leg_xy).length, (v_xy - r_leg_xy).length)
            if d_leg <= 0.070:
                continue
            is_front = (y < -0.035) and (-0.12 <= x <= 0.175)
            is_back = (y > 0.068) and (-0.165 <= x <= 0.165)
            if not (is_front or is_back):
                continue
            w_skirt = smoothstep(0.70, 0.42, z) * smoothstep(0.070, 0.108, d_leg) * 0.72
            if w_skirt <= 0.03:
                continue
            t_low = smoothstep(0.55, 0.37, z)
            centers = [("SkirtFrontL", 0.075), ("SkirtFrontR", -0.045)] if is_front else [("SkirtBackL", 0.068), ("SkirtBackR", -0.068)]
            pairs = []
            for base_bn, sw in split_strands(x, centers, 0.070):
                pairs.append((f"{base_bn}_01", w_skirt * sw * (1.0 - t_low)))
                pairs.append((f"{base_bn}_02", w_skirt * sw * t_low))
            if shift_weights(v, pairs):
                skirt_bound += 1
        print(f"  Hero 2 12-chain SpringBone bound: extra_head={extra_h2}, sleeve={sleeve_bound}, 4-panel_skirt={skirt_bound}")

    else:
        # Generalized Multi-Strand AAA SpringBone binding for all other heroes (0, 1, 3, 4, 5, 6, 7, 99)
        if sec_head_assign:
            idxs = list(sec_head_assign.keys())
            for vg in vgroups.values():
                vg.remove(idxs)
            for idx, pairs in sec_head_assign.items():
                for bname, w in pairs:
                    if w > 0.015 and bname in vgroups:
                        vgroups[bname].add([idx], w, "REPLACE")

        l_leg_xy = Vector((arm_obj.data.bones["LeftUpperLeg"].head_local.x, arm_obj.data.bones["LeftUpperLeg"].head_local.y))
        r_leg_xy = Vector((arm_obj.data.bones["RightUpperLeg"].head_local.x, arm_obj.data.bones["RightUpperLeg"].head_local.y))
        hair_b, coat_b, sleeve_b, skirt_b, acc_b = 0, 0, 0, 0, 0

        # A. Multi-Strand Hair Curtain (up to 5-strand back/side + twin front bangs!)
        has_3back = ("HairBackL_01" in vgroups and "HairBack_01" in vgroups and "HairBackR_01" in vgroups)
        has_3back_1 = ("HairBackL" in vgroups and "HairBack_01" in vgroups and "HairBackR" in vgroups)
        has_2back = ("HairBackL" in vgroups and "HairBackR" in vgroups and not has_3back_1)
        has_side2 = ("HairSideL_01" in vgroups and "HairSideL_02" in vgroups)
        has_side1 = ("HairSideL" in vgroups)
        has_bangs = ("HairBangL" in vgroups or "HairBangR" in vgroups)

        if has_3back or has_3back_1 or has_2back or has_side2 or has_side1 or has_bangs:
            z_bot_hair = head_z - (0.35 if has_3back else (0.12 if (has_3back_1 or has_2back) else 0.02))
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if not (z_bot_hair <= z <= head_z + 0.16):
                    continue
                # 1. Back hair multi-strand curtain (y > 0.072, strictly clear of torso!)
                if y > 0.072 and abs(x) < 0.155 and z <= head_z + 0.055:
                    if has_3back:
                        w_h = smoothstep(head_z + 0.045, head_z - 0.05, z) * smoothstep(0.072, 0.102, y) * 0.65
                        t2 = smoothstep(head_z - 0.10, head_z - 0.24, z)
                        pairs = []
                        for bn, sw in split_strands(x, [("HairBackL", 0.072), ("HairBack", 0.0), ("HairBackR", -0.072)], 0.052):
                            pairs.append((f"{bn}_01", w_h * sw * (1.0 - t2)))
                            pairs.append((f"{bn}_02", w_h * sw * t2))
                        if shift_weights(v, pairs):
                            hair_b += 1
                    elif has_3back_1:
                        w_h = smoothstep(head_z + 0.045, head_z - 0.03, z) * smoothstep(0.072, 0.100, y) * 0.58
                        pairs = [(bn, w_h * sw) for bn, sw in split_strands(x, [("HairBackL", 0.056), ("HairBack_01", 0.0), ("HairBackR", -0.056)], 0.045)]
                        if shift_weights(v, pairs):
                            hair_b += 1
                    elif has_2back:
                        w_h = smoothstep(head_z + 0.045, head_z - 0.03, z) * smoothstep(0.072, 0.100, y) * 0.58
                        pairs = [(bn, w_h * sw) for bn, sw in split_strands(x, [("HairBackL", 0.052), ("HairBackR", -0.052)], 0.048)]
                        if shift_weights(v, pairs):
                            hair_b += 1
                # 2. Side hair drapes (1-seg or 2-seg!)
                elif (has_side2 or has_side1) and (0.068 <= abs(x) <= 0.150) and (-0.042 <= y <= 0.072) and (head_z - 0.21 <= z <= head_z + 0.055):
                    w_s = smoothstep(head_z + 0.045, head_z - 0.03, z) * smoothstep(0.068, 0.095, abs(x)) * 0.58
                    base = "HairSideL" if x > 0 else "HairSideR"
                    if has_side2:
                        t2 = smoothstep(head_z - 0.05, head_z - 0.14, z)
                        if shift_weights(v, [(f"{base}_01", w_s * (1.0 - t2)), (f"{base}_02", w_s * t2)]):
                            hair_b += 1
                    elif shift_weights(v, [(base, w_s)]):
                        hair_b += 1
                # 3. Front bangs / spiky hair tips (strictly protruding front hair ABOVE eye line!)
                elif has_bangs and (y < -0.075) and (head_z + 0.065 <= z <= head_z + 0.160) and (0.015 <= abs(x) <= 0.088):
                    bn = "HairBangL" if x > 0 else "HairBangR"
                    if bn in vgroups:
                        w_bg = smoothstep(head_z + 0.150, head_z + 0.085, z) * smoothstep(-0.075, -0.102, y) * 0.36
                        if shift_weights(v, [(bn, w_bg)]):
                            hair_b += 1

        # B. Accessories: Epaulettes (Hero 3), Obi Tassels (Hero 1), Hip Chain (Hero 4), Chest Necklace (Hero 0, 6)
        if "EpauletteL" in vgroups:
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if (sh_x - 0.01 <= abs(x) <= sh_x + 0.085) and (-0.055 <= y <= 0.055) and (sh_z - 0.020 <= z <= sh_z + 0.055):
                    w_ep = smoothstep(sh_z + 0.048, sh_z - 0.005, z) * smoothstep(sh_x - 0.005, sh_x + 0.035, abs(x)) * 0.52
                    if shift_weights(v, [("EpauletteL" if x > 0 else "EpauletteR", w_ep)]):
                        acc_b += 1

        if "ObiTasselL" in vgroups:
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if (0.010 <= abs(x) <= 0.095) and (y < -0.105) and (hip_z - 0.10 <= z <= hip_z + 0.07):
                    w_ob = smoothstep(hip_z + 0.06, hip_z - 0.06, z) * smoothstep(-0.105, -0.132, y) * 0.65
                    if shift_weights(v, [("ObiTasselL" if x > 0 else "ObiTasselR", w_ob)]):
                        acc_b += 1

        if "HipChainL" in vgroups:
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if (0.095 <= x <= 0.185) and (-0.115 <= y <= 0.020) and (hip_z - 0.06 <= z <= hip_z + 0.05):
                    w_hc = smoothstep(0.095, 0.150, x) * smoothstep(hip_z + 0.045, hip_z - 0.035, z) * 0.50
                    if shift_weights(v, [("HipChainL", w_hc)]):
                        acc_b += 1

        if "Necklace_01" in vgroups:
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if (abs(x) <= 0.048) and (y < -0.095) and (sh_z - 0.095 <= z <= sh_z + 0.015):
                    w_nk = smoothstep(sh_z + 0.010, sh_z - 0.065, z) * smoothstep(-0.095, -0.118, y) * 0.42
                    if shift_weights(v, [("Necklace_01", w_nk)]):
                        acc_b += 1

        # C. Wide Haori / Kimono Sleeve Cuffs (Hero 1)
        if "SleeveCuffL" in vgroups:
            for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
                la_bone = arm_obj.data.bones[f"{prefix}LowerArm"]
                p_el_v = la_bone.head_local.copy()
                v_la = la_bone.tail_local - la_bone.head_local
                la_len = max(1e-5, v_la.length)
                u_la = v_la / la_len
                for v in mesh_obj.data.vertices:
                    if v.co.x * side < 0.20:
                        continue
                    rel = v.co - p_el_v
                    t_p = rel.dot(u_la) / la_len
                    if not (0.28 <= t_p <= 1.05):
                        continue
                    rad = (rel - u_la * (t_p * la_len)).length
                    if rad <= 0.058:
                        continue
                    w_c = smoothstep(0.058, 0.105, rad) * smoothstep(0.32, 0.80, t_p) * 0.60
                    if shift_weights(v, [(f"SleeveCuff{prefix[0]}", w_c)]):
                        sleeve_b += 1

        # D. Multi-Panel 360° Male Long Coat / Haori / Suit & OL Blazer Flaps
        # Strictly bounded INSIDE torso corridor (ax < eval_torso_edge_x(z) - 0.015) so hands/arms are NEVER touched!
        if "CoatBackL_01" in vgroups or "CoatBack_01" in vgroups:
            is_ol = (spring_profile == "female_ol_long")
            is_short = (spring_profile == "male_suit")
            z_lo_c = (hip_z - 0.11) if is_ol else ((hip_z - 0.16) if is_short else (hip_z - 0.26))
            z_hi_c = (hip_z + 0.03) if is_ol else (hip_z - 0.01)
            has_c2 = ("CoatBackL_02" in vgroups)
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if not (z_lo_c <= z <= z_hi_c):
                    continue
                ax_v = abs(x)
                if ax_v >= eval_torso_edge_x(z) - 0.015:
                    continue
                v_xy = Vector((x, y))
                d_leg = min((v_xy - l_leg_xy).length, (v_xy - r_leg_xy).length)
                if d_leg <= (0.082 if is_ol else 0.095):
                    continue
                # Back coat panels (split L/R for 3D wave!)
                if y > 0.092 and ax_v < 0.185:
                    w_c = smoothstep(z_hi_c, z_lo_c + 0.05, z) * smoothstep(0.092, 0.130, y) * 0.56
                    if "CoatBackL_01" in vgroups:
                        t2 = smoothstep(z_hi_c - 0.08, z_lo_c + 0.04, z) if has_c2 else 0.0
                        pairs = []
                        for bn, sw in split_strands(x, [("CoatBackL", 0.078), ("CoatBackR", -0.078)], 0.065):
                            pairs.append((f"{bn}_01", w_c * sw * (1.0 - t2)))
                            if has_c2:
                                pairs.append((f"{bn}_02", w_c * sw * t2))
                        if shift_weights(v, pairs):
                            coat_b += 1
                    elif shift_weights(v, [("CoatBack_01", w_c)]):
                        coat_b += 1
                # Front open coat lapels/flaps (split L/R!)
                elif y < -0.090 and ax_v > 0.030 and ("CoatFrontL_01" in vgroups or "CoatFrontL" in vgroups):
                    w_c = smoothstep(z_hi_c, z_lo_c + 0.05, z) * smoothstep(-0.090, -0.125, y) * 0.50
                    side_b = "CoatFrontL" if x > 0 else "CoatFrontR"
                    if f"{side_b}_02" in vgroups:
                        t2 = smoothstep(z_hi_c - 0.08, z_lo_c + 0.04, z)
                        if shift_weights(v, [(f"{side_b}_01", w_c * (1.0 - t2)), (f"{side_b}_02", w_c * t2)]):
                            coat_b += 1
                    elif f"{side_b}_01" in vgroups:
                        if shift_weights(v, [(f"{side_b}_01", w_c)]):
                            coat_b += 1
                    elif shift_weights(v, [(side_b, w_c)]):
                        coat_b += 1
                # Side coat panels
                elif "CoatSideL" in vgroups and ax_v > 0.152 and (-0.090 <= y <= 0.092):
                    w_c = smoothstep(z_hi_c, z_lo_c + 0.05, z) * smoothstep(0.152, 0.190, ax_v) * 0.50
                    if shift_weights(v, [("CoatSideL" if x > 0 else "CoatSideR", w_c)]):
                        coat_b += 1

        # E. Multi-Panel 360° Bustle Skirt (Hero 3), Evening Gown (Hero 99) & Mini-Skirt Lace Hem (Hero 4, 6)
        # Strictly bounded INSIDE torso corridor so gloved fingertips are NEVER touched!
        if "SkirtBackL_01" in vgroups or "SkirtBack_01" in vgroups:
            is_gown = (spring_profile == "dealer_gown")
            is_mini = (spring_profile in ("female_long_hair", "female_bob"))
            z_lo_s = 0.22 if is_gown else ((hip_z - 0.20) if is_mini else (hip_z - 0.26))
            z_hi_s = 0.70 if is_gown else ((hip_z - 0.04) if is_mini else (hip_z + 0.01))
            for v in mesh_obj.data.vertices:
                x, y, z = v.co.x, v.co.y, v.co.z
                if not (z_lo_s <= z <= z_hi_s):
                    continue
                ax_v = abs(x)
                if ax_v >= eval_torso_edge_x(z) - 0.015:
                    continue
                v_xy = Vector((x, y))
                d_leg = min((v_xy - l_leg_xy).length, (v_xy - r_leg_xy).length)
                if d_leg <= (0.070 if is_mini else 0.075):
                    continue
                # Front skirt panels (on bustle skirt Hero 3, front hem is short: z >= hip_z - 0.12 so bare thighs stay untouched!)
                if y < -0.042 and (is_gown or is_mini or z >= hip_z - 0.12) and ("SkirtFrontL_01" in vgroups or "SkirtFrontL" in vgroups or "SkirtFront_01" in vgroups):
                    w_s = smoothstep(z_hi_s, z_lo_s + 0.06, z) * smoothstep(0.072, 0.112, d_leg) * (0.42 if is_mini else 0.66)
                    if "SkirtFrontL_01" in vgroups:
                        t2 = smoothstep(0.50, 0.28, z)
                        pairs = []
                        for bn, sw in split_strands(x, [("SkirtFrontL", 0.072), ("SkirtFrontR", -0.072)], 0.065):
                            pairs.append((f"{bn}_01", w_s * sw * (1.0 - t2)))
                            pairs.append((f"{bn}_02", w_s * sw * t2))
                        if shift_weights(v, pairs):
                            skirt_b += 1
                    elif "SkirtFrontL" in vgroups:
                        pairs = [(bn, w_s * sw) for bn, sw in split_strands(x, [("SkirtFrontL", 0.085), ("SkirtFrontR", -0.085)], 0.065)]
                        if shift_weights(v, pairs):
                            skirt_b += 1
                    elif shift_weights(v, [("SkirtFront_01", w_s)]):
                        skirt_b += 1
                # Back skirt panels
                elif y > 0.074 and ax_v < 0.195:
                    w_s = smoothstep(z_hi_s, z_lo_s + 0.06, z) * smoothstep(0.072, 0.112, d_leg) * (0.42 if is_mini else 0.66)
                    if "SkirtBackL_01" in vgroups:
                        t2 = smoothstep((z_hi_s + z_lo_s) * 0.52, z_lo_s + 0.06, z)
                        pairs = []
                        for bn, sw in split_strands(x, [("SkirtBackL", 0.070), ("SkirtBackR", -0.070)], 0.065):
                            pairs.append((f"{bn}_01", w_s * sw * (1.0 - t2)))
                            pairs.append((f"{bn}_02", w_s * sw * t2))
                        if shift_weights(v, pairs):
                            skirt_b += 1
                    elif shift_weights(v, [("SkirtBack_01", w_s)]):
                        skirt_b += 1
                # Side skirt panels (2-seg on evening gown, 1-seg on bustle skirt!)
                elif ("SkirtSideL_01" in vgroups or "SkirtSideL" in vgroups) and ax_v > (0.135 if is_gown else 0.162):
                    w_s = smoothstep(z_hi_s, z_lo_s + 0.08, z) * smoothstep(0.135 if is_gown else 0.162, 0.195, ax_v) * 0.58
                    base = "SkirtSideL" if x > 0 else "SkirtSideR"
                    if f"{base}_01" in vgroups:
                        t2 = smoothstep(0.50, 0.28, z)
                        if shift_weights(v, [(f"{base}_01", w_s * (1.0 - t2)), (f"{base}_02", w_s * t2)]):
                            skirt_b += 1
                    elif shift_weights(v, [(base, w_s)]):
                        skirt_b += 1

        print(f"  Multi-strand SpringBone '{spring_profile}' bound: hair={hair_b}, acc={acc_b}, sleeve={sleeve_b}, coat={coat_b}, skirt={skirt_b}, earrings={len(sec_head_assign)}")


def add_facial_blendshapes(mesh_obj, face_cal: dict):
    """
    Synthesizes clean, subtle, zero-artifact Facial Shape Keys (BlendShapes) directly on the
    high-density face surface of HeroPBRMesh!
      - Blink_L / Blink_R: lowers upper eyelid curve smoothly onto lower lash line
      - Smile: lifts both lip corners + subtle cheek raise
      - Smirk: asymmetric knowing side-smile (signature 蝶姐!)
      - MouthOpen: gently opens lower lip & softens chin for talking / gasp
      - BrowUp: graceful arched brow lift
      - BrowFurrow: intense inner-brow knit & slight lower
    """
    bpy.context.view_layer.objects.active = mesh_obj
    basis = mesh_obj.shape_key_add(name="Basis", from_mix=False)
    basis.interpolation = "KEY_LINEAR"

    verts = mesh_obj.data.vertices
    n_verts = len(verts)
    base_co = np.empty(n_verts * 3, dtype=np.float32)
    verts.foreach_get("co", base_co)
    pts = base_co.reshape(-1, 3)

    eye_x = face_cal["eye_x"]
    eye_z = face_cal["eye_z"]
    eye_rx = face_cal["eye_rx"]
    eye_rz = face_cal["eye_rz"]
    brow_z = face_cal["brow_z"]
    mouth_z = face_cal["mouth_z"]
    mouth_rx = face_cal["mouth_rx"]
    chin_z_fc = face_cal.get("chin_z", mouth_z - 0.031)
    glasses_guard = bool(face_cal.get("glasses_guard", False))
    eye_amp = 0.55 if glasses_guard else 1.0

    # Dynamic front face mask calibrated per hero height (never touches back of head/hair/ears!)
    front_face = (
        (pts[:, 1] < -0.048)
        & (pts[:, 2] > chin_z_fc - 0.012)
        & (pts[:, 2] < brow_z + 0.044)
        & (np.abs(pts[:, 0]) < 0.082)
    )
    # For glasses wearers (Hero 6), exclude outer protruding eyeglass rim vertices from eye/brow shape keys!
    eye_mask = front_face
    if glasses_guard:
        nose_y = float(face_cal.get("nose_y", -0.104))
        eye_mask = front_face & (pts[:, 1] > nose_y - 0.002)

    def make_key(kname: str, delta: np.ndarray):
        sk = mesh_obj.shape_key_add(name=kname, from_mix=False)
        sk.value = 0.0
        new_pts = pts + delta
        sk.data.foreach_set("co", new_pts.ravel())
        return sk

    # 1. Blink_L (+X) and Blink_R (-X)
    for suf, sx in (("L", 1.0), ("R", -1.0)):
        d = np.zeros_like(pts)
        ex = sx * eye_x
        dx = (pts[:, 0] - ex) / (eye_rx * 1.12)
        dz_up = (pts[:, 2] - (eye_z + eye_rz * 0.45)) / (eye_rz * 1.35)
        w_lid = np.exp(-(dx ** 2 * 1.35 + dz_up ** 2 * 1.45))
        w_above_bot = np.clip((pts[:, 2] - (eye_z - eye_rz * 0.85)) / (eye_rz * 1.25), 0.0, 1.0)
        w = eye_mask * w_lid * w_above_bot
        d[:, 2] = -0.0112 * eye_amp * w
        d[:, 1] = -0.0018 * eye_amp * w
        make_key(f"Blink_{suf}", d)

    # 2. Smile (both mouth corners lift + subtle warm cheek fullness)
    d_smile = np.zeros_like(pts)
    for sx in (-1.0, 1.0):
        cx = sx * (mouth_rx * 0.88)
        dx = (pts[:, 0] - cx) / 0.018
        dz = (pts[:, 2] - mouth_z) / 0.014
        w_c = front_face * np.exp(-(dx ** 2 + dz ** 2))
        d_smile[:, 2] += 0.0052 * w_c
        d_smile[:, 0] += sx * 0.0024 * w_c
        d_smile[:, 1] += 0.0022 * w_c  # corners pull gently back along jaw curve
        # Subtle cheek lift
        ch_dx = (pts[:, 0] - sx * 0.036) / 0.024
        ch_dz = (pts[:, 2] - (mouth_z + 0.028)) / 0.020
        w_ch = front_face * np.exp(-(ch_dx ** 2 + ch_dz ** 2))
        d_smile[:, 2] += 0.0024 * w_ch
        d_smile[:, 1] -= 0.0016 * w_ch
    make_key("Smile", d_smile)

    # 3. Smirk (asymmetric playful/dangerous right-corner lift — character's Left +X)
    d_smirk = np.zeros_like(pts)
    dx_l = (pts[:, 0] - mouth_rx * 0.90) / 0.019
    dz_l = (pts[:, 2] - mouth_z) / 0.015
    w_l = front_face * np.exp(-(dx_l ** 2 + dz_l ** 2))
    d_smirk[:, 2] += 0.0068 * w_l
    d_smirk[:, 0] += 0.0032 * w_l
    d_smirk[:, 1] += 0.0026 * w_l
    # Slight opposite corner tighten
    dx_r = (pts[:, 0] + mouth_rx * 0.85) / 0.016
    w_r = front_face * np.exp(-(dx_r ** 2 + dz_l ** 2))
    d_smirk[:, 2] -= 0.0012 * w_r
    make_key("Smirk", d_smirk)

    # 4. MouthOpen (subtle refined lower-lip & jaw drop — keeps painted lips crisp without stretching!)
    d_open = np.zeros_like(pts)
    dx_m = pts[:, 0] / (mouth_rx * 1.10)
    dz_lo = (pts[:, 2] - (mouth_z - 0.008)) / 0.011
    w_lo = front_face * np.exp(-(dx_m ** 2 + dz_lo ** 2)) * np.clip((mouth_z + 0.001 - pts[:, 2]) / 0.007, 0.0, 1.0)
    d_open[:, 2] -= 0.0040 * w_lo
    d_open[:, 1] += 0.0014 * w_lo
    dz_chin = (pts[:, 2] - (chin_z_fc + 0.008)) / 0.018
    w_chin = front_face * np.exp(-((pts[:, 0] / 0.028) ** 2 + dz_chin ** 2)) * np.clip((mouth_z - pts[:, 2]) / 0.014, 0.0, 1.0)
    d_open[:, 2] -= 0.0026 * w_chin
    make_key("MouthOpen", d_open)

    # 5. BrowUp (expressive arched eyebrow raise)
    d_bu = np.zeros_like(pts)
    for sx in (-1.0, 1.0):
        bx = sx * eye_x
        dx_b = (pts[:, 0] - bx) / (eye_rx * 1.25)
        dz_b = (pts[:, 2] - brow_z) / 0.011
        w_b = eye_mask * np.exp(-(dx_b ** 2 + dz_b ** 2))
        d_bu[:, 2] += 0.0052 * eye_amp * w_b
    make_key("BrowUp", d_bu)

    # 6. BrowFurrow (sharp menacing inner-brow knit downward)
    d_bf = np.zeros_like(pts)
    for sx in (-1.0, 1.0):
        bx = sx * (eye_x * 0.62)
        dx_b = (pts[:, 0] - bx) / 0.018
        dz_b = (pts[:, 2] - brow_z) / 0.011
        w_b = eye_mask * np.exp(-(dx_b ** 2 + dz_b ** 2))
        d_bf[:, 2] -= 0.0050 * eye_amp * w_b
        d_bf[:, 0] -= sx * 0.0026 * eye_amp * w_b
    make_key("BrowFurrow", d_bf)

    print("  Synthesized 7 Facial Shape Keys: Blink_L, Blink_R, Smile, Smirk, MouthOpen, BrowUp, BrowFurrow")


def add_eye_socket_bones(mesh_obj, arm_obj, face_cal: dict):
    """
    Direction B: Adds calibrated non-deform EyeL / EyeR socket bones parented to Head
    positioned ~3.5mm in front of each hero's measured cornea surface so Godot can drive
    subtle, gaze-darting 3D wet-eye catchlights that dart *ahead* of head turns!
    """
    co = np.empty(len(mesh_obj.data.vertices) * 3, dtype=np.float32)
    mesh_obj.data.vertices.foreach_get("co", co)
    pts = co.reshape(-1, 3)

    eye_x = float(face_cal["eye_x"])
    eye_z = float(face_cal["eye_z"])
    if "nose_y" in face_cal:
        nose_y = float(face_cal["nose_y"])
    else:
        face_mid = pts[(np.abs(pts[:, 0]) < 0.020) & (pts[:, 2] > eye_z - 0.09) & (pts[:, 2] < eye_z + 0.02)]
        nose_y = float(np.min(face_mid[:, 1])) if len(face_mid) > 5 else -0.105

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones
    b_head = eb["Head"]

    eye_ys = {}
    for suf, sx in (("L", 1.0), ("R", -1.0)):
        ex = sx * eye_x
        near = pts[
            (np.abs(pts[:, 0] - ex) < 0.010)
            & (np.abs(pts[:, 2] - eye_z) < 0.008)
            & (pts[:, 1] < -0.035)
        ]
        if len(near) > 3:
            ey_raw = float(np.percentile(near[:, 1], 12))
        else:
            ey_raw = nose_y + 0.016
        ey = max(nose_y + 0.003, min(nose_y + 0.036, ey_raw))
        b = eb.new(f"Eye{suf}")
        b.head = Vector((ex, ey - 0.0035, eye_z))
        b.tail = Vector((ex, ey - 0.0035, eye_z + 0.020))
        b.roll = 0.0
        b.parent = b_head
        b.use_deform = False
        eye_ys[suf] = ey - 0.0035

    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"  Added EyeL/EyeR catchlight sockets: eye_x={eye_x:.4f}, eye_z={eye_z:.4f}, yL={eye_ys['L']:.4f}, yR={eye_ys['R']:.4f}")


def render_step1_verification(hid: int, lm: dict, arm_obj, mesh_obj):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.06, 0.03, 0.05, 1.0)
    bg.inputs["Strength"].default_value = 0.78

    def add_light(name, loc, rot, energy, col, size=2.2):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy; ld.color = col; ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc; lo.rotation_euler = rot
        bpy.context.collection.objects.link(lo)

    add_light("Key",  (1.5, -2.6, 2.2), Euler((1.12, 0, 0.52)), 95, (1.0, 0.96, 0.90), 2.4)
    add_light("Fill", (-1.8, -2.0, 1.5), Euler((1.30, 0, -0.68)), 48, (0.86, 0.90, 1.0), 2.6)
    add_light("Rim",  (0.2, 2.1, 2.1), Euler((-1.10, 0, 3.05)), 120, (1.0, 0.76, 0.44), 1.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o

    def aim(loc, tgt, lens=55.0):
        cam_d.lens = lens
        cam_o.location = Vector(loc)
        cam_o.rotation_euler = (Vector(tgt) - cam_o.location).to_track_quat("-Z", "Y").to_euler()

    # 1. Pose verification: raised-arm fan-holding pose (tests clavicle + shoulder + elbow + fingers!)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones

    def rot(bname, rx, ry, rz):
        if bname in pb:
            pb[bname].rotation_mode = "XYZ"
            pb[bname].rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    rot("Hips", 0, -10, 2.5)
    rot("Spine", 0, 3, -1.5)
    rot("Chest", -1, 4, -1.2)
    rot("UpperChest", -1, 4, -0.8)
    rot("Neck", 1, -2, 1.5)
    rot("Head", 2, -4, 3.0)
    # Right arm raised gracefully (with clavicle lift!)
    rot("RightShoulder", 0, -8, -14)
    rot("RightUpperArm", -38, 12, -26)
    rot("RightLowerArm", -64, 0, -12)
    rot("RightHand", 10, -8, -12)
    # Left arm relaxed on waist/side
    rot("LeftShoulder", 0, 4, 6)
    rot("LeftUpperArm", 6, -4, 18)
    rot("LeftLowerArm", -22, 0, 10)
    rot("LeftUpperLeg", 0, 5, -2.5)
    rot("RightUpperLeg", 0, 5, -2.5)
    bpy.ops.object.mode_set(mode="OBJECT")

    H = lm["H"]
    scene.render.resolution_x = 540
    scene.render.resolution_y = 810
    aim((0.26, -2.95, H * 0.54), (0.0, 0.0, H * 0.52), lens=55.0)
    scene.render.filepath = os.path.join(PREVIEW_DIR, f"hero_{hid}_humanoid_pose.png")
    bpy.ops.render.render(write_still=True)

    # 2. Facial BlendShape verification renders (neutral, wink+smirk, smile, angry+mouth_open)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for b in pb:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.rotation_euler = (0, 0, 0)
    bpy.ops.object.mode_set(mode="OBJECT")

    scene.render.resolution_x = 420
    scene.render.resolution_y = 420
    aim((0.0, -0.78, 1.575), (0.0, -0.05, 1.575), lens=85.0)
    sks = mesh_obj.data.shape_keys.key_blocks

    tests = [
        ("face_neutral", {}),
        ("face_wink_smirk", {"Blink_R": 0.95, "Smirk": 0.90, "BrowUp": 0.35}),
        ("face_blink_smile", {"Blink_L": 0.95, "Blink_R": 0.95, "Smile": 0.95}),
        ("face_angry_open", {"BrowFurrow": 0.95, "MouthOpen": 0.85}),
    ]
    for tag, vals in tests:
        for k in sks:
            if k.name != "Basis":
                k.value = vals.get(k.name, 0.0)
        scene.render.filepath = os.path.join(PREVIEW_DIR, f"hero_{hid}_{tag}.png")
        bpy.ops.render.render(write_still=True)

    for k in sks:
        if k.name != "Basis":
            k.value = 0.0


def process_hero(hid: int, skip_render: bool = False):
    raw_path = os.path.join(RAW_GLB_DIR, f"hero_{hid}.glb")
    if not os.path.exists(raw_path):
        raise FileNotFoundError(raw_path)

    spec = HERO_SPECS[hid]
    sp_prof = spec.get("spring_profile", "none")
    print(f"\n=== HUMANOID RIGGING hero_{hid} ({spec['name']}, profile={sp_prof}) ===")
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=raw_path)

    mesh_obj = join_and_normalize_meshes(spec["height"])
    pre_lm = measure_landmarks(mesh_obj, spec["is_f"])
    decimate_preserving_face_and_hands(
        mesh_obj,
        spec["target_tris"],
        pre_lm,
        protect_face=spec.get("protect_face", True),
        protect_hands=spec.get("protect_hands", True),
    )
    downscale_textures_if_needed(spec["tex_max"])

    lm = measure_landmarks(mesh_obj, spec["is_f"])
    arm_obj = create_humanoid_armature(lm, spring_profile=sp_prof)
    skin_humanoid_mesh(mesh_obj, arm_obj, lm, spec["is_f"], spring_profile=sp_prof)
    face_cal = spec.get("face_cal") or auto_calibrate_face(
        mesh_obj, lm, spec["is_f"], glasses_guard=bool(spec.get("glasses_guard", False))
    )
    add_facial_blendshapes(mesh_obj, face_cal)
    add_eye_socket_bones(mesh_obj, arm_obj, face_cal)

    # Export clean Rest A-Pose Humanoid GLB with embedded textures & Shape Keys!
    out_glb = os.path.join(OUT_MODELS_DIR, f"hero_{hid}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        export_skins=True,
        export_morph=True,
        export_morph_normal=False,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    sz_mb = os.path.getsize(out_glb) / (1024 * 1024)
    print(f"  EXPORTED HUMANOID GLB: {out_glb} ({sz_mb:.2f} MB)")

    if not skip_render:
        render_step1_verification(hid, lm, arm_obj, mesh_obj)
    return True


if __name__ == "__main__":
    ids = [2]
    skip_render = False
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1:]
        if "--no-render" in extra:
            skip_render = True
            extra = [x for x in extra if x != "--no-render"]
        if extra:
            if extra[0] == "all":
                ids = sorted(HERO_SPECS.keys())
            else:
                ids = [int(x) for x in extra]
    for hid in ids:
        process_hero(hid, skip_render=skip_render)
    print("\nHUMANOID_RIG_DONE:", ids)
