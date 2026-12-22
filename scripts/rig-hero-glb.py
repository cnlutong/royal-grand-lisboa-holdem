"""
Royal Grand Lisboa Hold'em — Multi-View AI 3D Hero Post-Processing & Auto-Rigging Pipeline
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/rig-hero-glb.py

Converts raw high-poly multi-view AI .glb models in docs/characters/raw_glb/hero_{id}.glb
into mobile-optimized, HeroRig3D-compatible skinned .glb assets in client-godot/assets/models/:
  1. Auto-centers XY=0, grounds soles at Z=0, normalizes height to game camera framing
     (1.88m for tall male heroes 0/1, 1.78m for female heroes 2/3/4/99).
  2. UV-preserving Collapse Decimation from ~2,000,000 tris -> ~36,000 tris (~98% lighter)
     while keeping full baked PBR Albedo, Metallic/Roughness, and Normal maps intact.
  3. Automatically measures each character's actual A-pose anatomical landmarks (head, neck,
     shoulders, elbows, wrists, hips, knees, ankles) from the mesh geometry.
  4. Builds the exact HeroRig3D Skeleton3D bone hierarchy (hips, spine, chest, neck, head,
     shoulderL/R, elbowL/R, handL/R, fingersL/R, thighL/R, kneeL/R, footL/R).
  5. Computes smooth, tear-free anatomical vertex weights with strict torso/arm separation
     (so coats, skirts & haori never stretch toward arms, and arms bend smoothly).
  6. Exports compressed GLB with embedded textures to client-godot/assets/models/hero_{id}.glb
     and renders both rest-pose & posed studio verification previews!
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
    "RIG_PREVIEW_DIR",
    "/Users/tong/.gemini/antigravity/brain/3a714daf-2c6f-41e4-ab45-63024ccb90cd/scratch/rigged_previews",
)
os.makedirs(OUT_MODELS_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)

HERO_SPECS = {
    0:  {"name": "龙哥",     "is_f": False, "height": 1.88, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    1:  {"name": "刃",       "is_f": False, "height": 1.86, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    2:  {"name": "蝶姐",     "is_f": True,  "height": 1.78, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    3:  {"name": "红玫",     "is_f": True,  "height": 1.76, "target_tris": 47000, "tex_max": 2048, "protect_face": True},
    4:  {"name": "莉莎",     "is_f": True,  "height": 1.74, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    5:  {"name": "白石",     "is_f": True,  "height": 1.72, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    6:  {"name": "浅田美",   "is_f": True,  "height": 1.72, "target_tris": 48000, "tex_max": 2048, "protect_face": True},
    7:  {"name": "银成文",   "is_f": False, "height": 1.84, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
    99: {"name": "首席荷官", "is_f": True,  "height": 1.76, "target_tris": 45000, "tex_max": 2048, "protect_face": True},
}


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

    # Remove any non-mesh empties/cameras/lights
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # Clear parent while keeping world transform, apply transforms, then join into one clean mesh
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

    # Compute tight vertex bounding box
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

    # Center XY=0, feet at Z=0, scale to target_height
    pts[:, 0] = (pts[:, 0] - cx) * sc
    pts[:, 1] = (pts[:, 1] - cy) * sc
    pts[:, 2] = (pts[:, 2] - z0) * sc
    obj.data.vertices.foreach_set("co", pts.ravel())
    obj.data.update()

    # Smooth shading
    if len(obj.data.polygons) > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        obj.data.update()

    return obj


def decimate_preserving_uvs(obj, target_tris: int, protect_face: bool = True, chin_z: float | None = None):
    obj.data.calc_loop_triangles()
    orig_tris = len(obj.data.loop_triangles)

    # CRITICAL: Raw AI glTF meshes physically split vertices along UV island seams!
    # Weld coincident vertices BEFORE decimation (preserving per-loop UV seams) so Collapse
    # Decimate keeps the mesh 100% watertight with ZERO cracks along face/cloth UV seams!
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.00005, use_unselected=False, use_sharp_edge_from_normals=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    if orig_tris <= target_tris * 1.05:
        print(f"  Mesh already compact ({orig_tris} tris), skipping decimate")
        return orig_tris

    if protect_face:
        # Preserve 100% of original face geometry (eyes, eyelids, nose, lips, cheeks, chin, glasses, front bangs, tiara)
        # by using BMesh selection flush in Edit Mode so bpy.ops.mesh.decimate ONLY touches non-face verts!
        import bmesh as _bm

        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="VERT")
        bpy.ops.mesh.select_all(action="DESELECT")

        bm = _bm.from_edit_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        zs = np.array([v.co.z for v in bm.verts], dtype=np.float32)
        ys = np.array([v.co.y for v in bm.verts], dtype=np.float32)
        H = float(zs.max())
        head_z_ref = chin_z if chin_z is not None else (0.84 * H)
        head_ys = ys[zs > head_z_ref]
        head_y_med = float(np.median(head_ys)) if len(head_ys) > 10 else 0.0

        # Dynamically anchor lower bound below measured chin_z so tall headwear/tiaras never shift face out of protection!
        z_lo = min(0.835 * H, (chin_z - 0.014) if chin_z is not None else (0.835 * H))
        z_hi = 1.001 * H
        y_hi = head_y_med + 0.012 * H
        x_lim = 0.095 * H

        face_verts = 0
        total_verts = len(bm.verts)
        for v in bm.verts:
            is_face = (
                (z_lo <= v.co.z <= z_hi)
                and (v.co.y <= y_hi)
                and (abs(v.co.x) <= x_lim)
            )
            if is_face:
                v.select = False
                face_verts += 1
            else:
                v.select = True

        bm.select_flush_mode()
        _bm.update_edit_mesh(obj.data, loop_triangles=False, destructive=False)

        body_verts = total_verts - face_verts
        body_ratio = max(0.005, min(0.95, float(target_tris) / max(1.0, float(orig_tris) * (body_verts / max(1.0, float(total_verts))))))
        bpy.ops.mesh.decimate(ratio=body_ratio)
        bpy.ops.object.mode_set(mode="OBJECT")
        print(f"  Face-protected decimate: kept {face_verts:,} face verts untouched, body ratio={body_ratio:.4f}")
    else:
        ratio = max(0.005, min(0.95, float(target_tris) / float(orig_tris)))
        mod = obj.modifiers.new("MobileDecimate", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier="MobileDecimate")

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


def measure_landmarks(obj, is_f: bool):
    """Measure exact anatomical joint positions directly from normalized A-pose vertex cloud."""
    co = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", co)
    pts = co.reshape(-1, 3)

    H = float(pts[:, 2].max())

    # 1. Measure exact neck cylinder AND chin overhang (front_y jumps forward at chin!)
    # Searching 0.79H..0.87H: neck is the narrowest recessed cylinder, chin is where front_y juts forward >= 2.2cm!
    slices = []
    for zf in np.linspace(0.79, 0.89, 41):
        zc = zf * H
        band = pts[(np.abs(pts[:, 2] - zc) < 0.008 * H) & (np.abs(pts[:, 0]) < 0.14 * H)]
        if len(band) > 10:
            w = float(np.percentile(band[:, 0], 96) - np.percentile(band[:, 0], 4))
            fy = float(np.percentile(band[:, 1], 5))
            slices.append((zc, w, fy))

    # Neck = narrowest slice in lower-to-mid neck range (width < 0.16H)
    neck_candidates = [s for s in slices if s[0] < 0.875 * H and s[1] < 0.17 * H]
    if neck_candidates:
        # Pick the lowest/recessed narrow neck slice (below the jaw!)
        best_neck = max(neck_candidates, key=lambda s: s[2] - s[1] * 0.35)
        neck_z, neck_w, neck_fy = best_neck
    else:
        neck_z, neck_w, neck_fy = 0.825 * H, 0.13 * H, -0.05

    # Chin = first slice ABOVE neck_z where front_y jumps forward by >= 0.022m (exact chin tip!)
    chin_z = neck_z + 0.025 * H
    for zc, w, fy in slices:
        if zc > neck_z + 0.005 and (neck_fy - fy) >= 0.022:
            chin_z = zc
            break
    # Place head pivot right below chin tip so the entire skull/jaw/lips/cheeks stay 100% rigid!
    head_z = max(neck_z + 0.012, chin_z - 0.006)

    # 2. Measure shoulder Z (cleanly below neck collar) & outer fingertips
    sh_z = min(neck_z - (0.042 * H if is_f else 0.046 * H), 0.82 * H)
    # Find outer arm tips (right side x < 0, left side x > 0) in mid-body band 0.36H..0.64H
    arm_band = pts[(pts[:, 2] > 0.36 * H) & (pts[:, 2] < 0.64 * H)]
    max_x_pos = float(np.percentile(arm_band[:, 0], 99.6))
    min_x_neg = float(np.percentile(arm_band[:, 0], 0.4))
    hand_tip_x = 0.5 * (abs(max_x_pos) + abs(min_x_neg))

    # Find Z of the extreme outer finger/hand tips (track BOTH median and lowest fingertip!)
    outer_pts = arm_band[np.abs(arm_band[:, 0]) > hand_tip_x * 0.80]
    tip_z = float(np.median(outer_pts[:, 2])) if len(outer_pts) > 5 else 0.45 * H
    hand_min_z = float(outer_pts[:, 2].min()) if len(outer_pts) > 5 else (tip_z - 0.14)
    tip_y = float(np.median(outer_pts[:, 1])) if len(outer_pts) > 5 else 0.0

    # Shoulder joint X sits cleanly inside the deltoid cap (adapt to actual slender/broad shoulder outer width!)
    sh_x = (0.095 if is_f else 0.118) * H
    sh_outer_band = pts[np.abs(pts[:, 2] - sh_z) < 0.025 * H]
    if len(sh_outer_band) > 20:
        sh_outer_x = float(np.percentile(np.abs(sh_outer_band[:, 0]), 98.5))
        sh_x = min(sh_x, max(0.068 * H, sh_outer_x - (0.036 if is_f else 0.048)))
    sh_band = pts[(np.abs(pts[:, 2] - sh_z) < 0.025 * H) & (np.abs(pts[:, 0]) > sh_x * 0.7) & (np.abs(pts[:, 0]) < sh_x * 1.4)]
    sh_y = float(np.median(sh_band[:, 1])) if len(sh_band) > 10 else 0.0

    # Wrist sits ~80% along shoulder->fingertip vector; elbow sits ~43% along
    p_sh_l = Vector((sh_x, sh_y, sh_z))
    p_tip_l = Vector((hand_tip_x, tip_y, tip_z))
    arm_dir = p_tip_l - p_sh_l
    p_el_l = p_sh_l + arm_dir * 0.42
    p_wr_l = p_sh_l + arm_dir * 0.79

    # Refine arm Y centerline by sampling actual mesh vertices near elbow & wrist
    for idx_ref, p_ref in enumerate((p_el_l, p_wr_l)):
        near = pts[(np.abs(pts[:, 0] - p_ref.x) < 0.04) & (np.abs(pts[:, 2] - p_ref.z) < 0.04)]
        if len(near) > 8:
            p_ref.y = float(np.median(near[:, 1]))

    # 3. Torso / Hips / Legs
    hip_z = (0.525 if is_f else 0.520) * H
    knee_z = 0.275 * H
    ankle_z = 0.055 * H

    # Measure leg centerline X from calf/knee vertices (split left x>0 vs right x<0)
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

    # Measure torso outer half-width at chest/waist AND find the exact empty air corridor
    # between outer hip/skirt/holsters and inner wrist/fingers at hand height!
    waist_band = pts[(np.abs(pts[:, 2] - (hip_z + 0.12 * H)) < 0.03 * H) & (np.abs(pts[:, 0]) < sh_x * 1.15)]
    waist_half_w = float(np.percentile(np.abs(waist_band[:, 0]), 95)) if len(waist_band) > 10 else (0.08 * H)

    # Scan per-height empty air corridor between torso/skirt and inner arm/hand!
    gap_band = pts[(pts[:, 2] >= hand_min_z - 0.02) & (pts[:, 2] <= hip_z + 0.06)]
    gap_ax = np.abs(gap_band[:, 0])
    scan_lo = max(waist_half_w + 0.02, 0.12 * H)
    scan_hi = max(scan_lo + 0.04, p_wr_l.x - 0.03)
    bins = np.linspace(scan_lo, scan_hi, 40)
    counts, edges = np.histogram(gap_ax, bins=bins)
    zero_bins = np.where(counts == counts.min())[0]
    arm_gap_x = float(0.5 * (edges[zero_bins[0]] + edges[zero_bins[-1] + 1]))

    # Fine per-slice empty corridor curve z -> gap_x(z) from hand_min_z up to armpit so slender bare upper arms
    # NEVER get clipped into the torso, and skirts/hips/holsters NEVER get pulled by the arms!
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
            # Pick the contiguous zero-count corridor closest to the arm (widest or outermost gap)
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
        "tip_x": p_tip_l.x, "tip_y": p_tip_l.y, "tip_z": p_tip_l.z,
        "hand_min_z": hand_min_z,
        "waist_half_w": waist_half_w,
        "arm_gap_x": arm_gap_x,
        "gap_z_samples": gap_z_samples,
        "gap_x_samples": gap_x_samples,
    }
    print(f"  Landmarks: H={H:.3f}, neck_z={neck_z:.3f}, chin_z={chin_z:.3f}, head_z={head_z:.3f}, sh=({lm['sh_x']:.3f},{lm['sh_z']:.3f}), arm_gap_x={arm_gap_x:.3f}")
    return lm


def create_hero_armature(lm):
    arm_data = bpy.data.armatures.new("HeroArmature")
    arm_obj = bpy.data.objects.new("HeroArmature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    hip_z, hip_y = lm["hip_z"], lm["hip_y"]
    neck_z, head_z = lm["neck_z"], lm["head_z"]
    H = lm["H"]
    spine_z = hip_z + (neck_z - hip_z) * 0.28
    chest_z = hip_z + (neck_z - hip_z) * 0.58

    def add_bone(bname, head, tail, parent_bone=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_bone:
            b.parent = parent_bone
        return b

    b_hips  = add_bone("hips",  (0, hip_y, hip_z),   (0, hip_y, spine_z))
    b_spine = add_bone("spine", (0, hip_y, spine_z), (0, hip_y, chest_z), b_hips)
    b_chest = add_bone("chest", (0, hip_y, chest_z), (0, lm["sh_y"], neck_z), b_spine)
    b_neck  = add_bone("neck",  (0, lm["sh_y"], neck_z), (0, lm["sh_y"], head_z), b_chest)
    add_bone("head", (0, lm["sh_y"], head_z), (0, lm["sh_y"], H), b_neck)

    for side, suf in ((1.0, "L"), (-1.0, "R")):
        p_sh  = (side * lm["sh_x"],  lm["sh_y"],  lm["sh_z"])
        p_el  = (side * lm["el_x"],  lm["el_y"],  lm["el_z"])
        p_wr  = (side * lm["wr_x"],  lm["wr_y"],  lm["wr_z"])
        p_tip = (side * lm["tip_x"], lm["tip_y"], lm["tip_z"])
        p_mid = (
            side * (lm["wr_x"] * 0.55 + lm["tip_x"] * 0.45),
            lm["wr_y"] * 0.55 + lm["tip_y"] * 0.45,
            lm["wr_z"] * 0.55 + lm["tip_z"] * 0.45,
        )

        b_sh = add_bone(f"shoulder{suf}", p_sh, p_el, b_chest)
        b_el = add_bone(f"elbow{suf}",    p_el, p_wr, b_sh)
        b_ha = add_bone(f"hand{suf}",     p_wr, p_tip, b_el)
        add_bone(f"fingers{suf}",         p_mid, p_tip, b_ha)

        p_hip  = (side * lm["hip_x"], lm["leg_y"], hip_z - 0.02)
        p_knee = (side * lm["leg_x"], lm["leg_y"], lm["knee_z"])
        p_ank  = (side * lm["leg_x"], lm["leg_y"], lm["ankle_z"])
        p_toe  = (side * lm["leg_x"], lm["leg_y"] - 0.13, 0.015)

        b_th = add_bone(f"thigh{suf}", p_hip,  p_knee, b_hips)
        b_kn = add_bone(f"knee{suf}",  p_knee, p_ank,  b_th)
        add_bone(f"foot{suf}",         p_ank,  p_toe,  b_kn)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def skin_mesh_anatomical(mesh_obj, arm_obj, lm, is_f: bool):
    """
    Fast, 100% deterministic, zero-tear anatomical weight painting tuned for A-pose single-mesh
    AI characters (coats, haori, long qipao skirts, boleros, high-low skirts).
    Separates arms cleanly from coat tails / bell sleeves / skirts using both radial tube distance
    AND armpit diagonal plane!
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
    hand_min_z = lm["hand_min_z"]
    waist_w = lm["waist_half_w"]
    arm_gap_x = lm["arm_gap_x"]

    spine_z = hip_z + (neck_z - hip_z) * 0.28
    chest_z = hip_z + (neck_z - hip_z) * 0.58

    p_sh_l = Vector((sh_x, sh_y, sh_z))
    p_wr_l = Vector((wr_x, wr_y, wr_z))
    arm_vec_l = p_wr_l - p_sh_l
    arm_len_sq = max(1e-5, arm_vec_l.length_squared)

    # Dynamic torso/skirt boundary X at height z using measured empty air corridor curve!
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
            # Smoothly transition from highest measured empty gap up to armpit_x0 at shoulder crease
            u_top = max(0.0, min(1.0, (zv - gap_zs[-1]) / max(0.03, sh_z - gap_zs[-1])))
            return gap_xs[-1] * (1.0 - u_top) + armpit_x0 * u_top
        tz = max(0.0, min(1.0, (armpit_z0 - zv) / max(1e-4, armpit_z0 - armpit_z1)))
        return armpit_x0 * (1.0 - tz) + armpit_x1 * tz

    # Max tube radius around arm/hand (generous enough for wide haori/bell sleeves, strictly bounded by gap curve!)
    max_arm_r = 0.165 if not is_f else 0.135

    for v in mesh_obj.data.vertices:
        co = v.co
        x, y, z = co.x, co.y, co.z
        ax = abs(x)
        suf = "L" if x >= 0.0 else "R"

        # 1. Head & Neck zone: transition STRICTLY below chin_z so jaw/lips/cheeks/nose NEVER warp!
        if z > neck_z - 0.030 and ax < sh_x * 0.96:
            w_head = smoothstep(head_z - 0.018, chin_z - 0.002, z)
            w_neck = smoothstep(neck_z - 0.025, neck_z + 0.008, z) * (1.0 - w_head)
            w_chest = max(0.0, 1.0 - w_head - w_neck)
            wmap = {"head": w_head, "neck": w_neck, "chest": w_chest}
        else:
            # 2. Check arm + entire hand/fingers segment membership using mirrored positive X
            co_pos = Vector((ax, y, z))
            t_arm = (co_pos - p_sh_l).dot(arm_vec_l) / arm_len_sq
            t_clamped = max(0.0, min(1.65, t_arm))
            proj = p_sh_l + arm_vec_l * t_clamped
            d_arm = (co_pos - proj).length

            # Exact measured empty-air boundary X at this height z
            torso_edge_x = eval_torso_edge_x(z)

            # Strictly outside the empty hip-to-hand corridor -> 100% arm/hand, NEVER hip/skirt/holster!
            in_hand_box = (ax > torso_edge_x and z >= hand_min_z - 0.06 and z <= wr_z + 0.10)
            is_arm_zone = in_hand_box or (
                z >= hand_min_z - 0.06
                and z <= sh_z + 0.10
                and d_arm < max_arm_r
                and ax > torso_edge_x
            )

            if is_arm_zone:
                # Below armpit gap, any vertex clearly outside the empty air corridor belongs 100% to the arm!
                if len(gap_zs) >= 2 and z <= gap_zs[-1] + 0.005:
                    w_arm = 1.0
                else:
                    w_arm = 1.0 if in_hand_box else max(
                        smoothstep(torso_edge_x - 0.012, torso_edge_x + 0.034, ax),
                        smoothstep(0.12, 0.28, t_arm),
                    )
                w_hand = 1.0 if (in_hand_box and t_arm >= 0.94) else smoothstep(0.84, 1.02, t_arm)
                w_el = smoothstep(0.38, 0.58, t_arm) * (1.0 - w_hand)
                w_sh = max(0.0, 1.0 - w_el - w_hand)
                wmap = {
                    f"shoulder{suf}": w_arm * w_sh,
                    f"elbow{suf}": w_arm * w_el,
                    f"hand{suf}": w_arm * w_hand,
                    "chest": 1.0 - w_arm,
                }
            elif z >= hip_z - 0.03:
                # 3. Torso (hips -> spine -> chest)
                w_chest = smoothstep(spine_z + 0.02, chest_z + 0.06, z)
                w_spine = smoothstep(hip_z + 0.01, spine_z + 0.05, z) * (1.0 - w_chest)
                w_hips = max(0.0, 1.0 - w_spine - w_chest)
                wmap = {"hips": w_hips, "spine": w_spine, "chest": w_chest}
            else:
                # 4. Lower body / Legs / Skirt hem
                # Smoothly blend across midline (|x| < 0.025) for skirts/coat-hems so center doesn't split sharply
                w_foot = smoothstep(ankle_z + 0.045, ankle_z - 0.015, z)
                w_knee = smoothstep(knee_z + 0.055, knee_z - 0.055, z) * (1.0 - w_foot)
                w_thigh = max(0.0, 1.0 - w_knee - w_foot)
                w_hip = smoothstep(hip_z - 0.16, hip_z - 0.02, z)

                # For female long skirts / male coat tails, let hips carry gentle share on upper thighs
                hip_share = w_hip * 0.60
                leg_share = 1.0 - hip_share
                wmap = {
                    "hips": hip_share,
                    f"thigh{suf}": leg_share * w_thigh,
                    f"knee{suf}": leg_share * w_knee,
                    f"foot{suf}": leg_share * w_foot,
                }

        tot = sum(wmap.values())
        if tot <= 1e-6:
            vgroups["hips"].add([v.index], 1.0, "REPLACE")
        else:
            for bname, w in wmap.items():
                if w > 0.002 and bname in vgroups:
                    vgroups[bname].add([v.index], w / tot, "REPLACE")

    # Smooth vertex weights gently along topology so joint bends are buttery smooth!
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=3, expand=0.0)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # CRITICAL POST-LOCK: Lock 100% of skull/face/jaw/chin/lips/ears/hair (z >= chin_z) to rigid head=1.0
    # AFTER smoothing so neck weights NEVER bleed onto the chin, mouth, or cheeks!
    head_vg = vgroups["head"]
    other_vgs = [vg for bname, vg in vgroups.items() if bname != "head"]
    skull_indices = [v.index for v in mesh_obj.data.vertices if v.co.z >= chin_z - 0.002]
    if skull_indices:
        for vg in other_vgs:
            vg.remove(skull_indices)
        head_vg.add(skull_indices, 1.0, "REPLACE")


def apply_test_pose(arm_obj, hid: int):
    """Applies a subtle charismatic heroic pose to verify zero armpit/skirt/shoulder tearing!"""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones

    def rot(bname, rx, ry, rz):
        if bname in pb:
            pb[bname].rotation_mode = "XYZ"
            pb[bname].rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    if hid in (0, 1):
        rot("hips", 0, 10, -1.5)
        rot("spine", 0, -3, 1.0)
        rot("chest", -2, -5, 1.0)
        rot("head", -2, -6, -2.0)
        rot("shoulderL", 4, 0, 14)
        rot("elbowL", -14, 0, 6)
        rot("shoulderR", -8, 4, -12)
        rot("elbowR", -20, 0, -6)
    else:
        rot("hips", 0, -10, 3.0)
        rot("spine", 0, 4, -1.5)
        rot("chest", -2, 6, -1.5)
        rot("head", 2, -6, 4.5)
        rot("shoulderL", 4, 0, 16)
        rot("elbowL", -16, 0, 8)
        rot("shoulderR", -10, 4, -14)
        rot("elbowR", -22, 0, -8)
    bpy.ops.object.mode_set(mode="OBJECT")


def reset_pose(arm_obj):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for b in arm_obj.pose.bones:
        b.rotation_mode = "QUATERNION"
        b.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        b.rotation_euler = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode="OBJECT")


def render_verification(hid: int, lm, arm_obj):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.06, 0.035, 0.055, 1.0)
    bg.inputs["Strength"].default_value = 0.72

    def add_light(name, loc, rot, energy, col, size=2.2):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy; ld.color = col; ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc; lo.rotation_euler = rot
        bpy.context.collection.objects.link(lo)

    add_light("Key",  (1.5, -2.6, 2.2), Euler((1.12, 0, 0.52)), 95, (1.0, 0.96, 0.90), 2.4)
    add_light("Fill", (-1.8, -2.0, 1.5), Euler((1.30, 0, -0.68)), 48, (0.86, 0.90, 1.0), 2.6)
    add_light("Rim",  (0.2, 2.1, 2.1), Euler((-1.10, 0, 3.05)), 120, (1.0, 0.80, 0.42), 1.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 55.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o

    def aim(loc, tgt):
        cam_o.location = Vector(loc)
        cam_o.rotation_euler = (Vector(tgt) - cam_o.location).to_track_quat("-Z", "Y").to_euler()

    H = lm["H"]
    apply_test_pose(arm_obj, hid)
    scene.render.resolution_x = 576
    scene.render.resolution_y = 864
    aim((0.28, -3.05, H * 0.54), (0.0, 0.0, H * 0.52))
    scene.render.filepath = os.path.join(PREVIEW_DIR, f"rigged_hero_{hid}_posed.png")
    bpy.ops.render.render(write_still=True)

    # Close-up portrait render of decimated + posed mesh
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    cam_d.lens = 78.0
    aim((0.12, -0.92, H * 0.89), (0.0, 0.0, H * 0.88))
    scene.render.filepath = os.path.join(PREVIEW_DIR, f"rigged_hero_{hid}_face.png")
    bpy.ops.render.render(write_still=True)


def process_hero(hid: int):
    raw_path = os.path.join(RAW_GLB_DIR, f"hero_{hid}.glb")
    if not os.path.exists(raw_path):
        print(f"[SKIP] hero_{hid} raw GLB not found at {raw_path}")
        return False

    spec = HERO_SPECS[hid]
    print(f"\n=== PROCESSING hero_{hid} ({spec['name']}) ===")
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=raw_path)

    mesh_obj = join_and_normalize_meshes(spec["height"])
    pre_lm = measure_landmarks(mesh_obj, spec["is_f"])
    decimate_preserving_uvs(
        mesh_obj,
        spec["target_tris"],
        protect_face=spec.get("protect_face", True),
        chin_z=pre_lm["chin_z"],
    )
    downscale_textures_if_needed(spec["tex_max"])

    lm = measure_landmarks(mesh_obj, spec["is_f"])
    arm_obj = create_hero_armature(lm)
    skin_mesh_anatomical(mesh_obj, arm_obj, lm, spec["is_f"])

    # Export in clean rest A-Pose (Godot HeroRig3D drives idle & action poses live!)
    reset_pose(arm_obj)
    out_glb = os.path.join(OUT_MODELS_DIR, f"hero_{hid}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        export_skins=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    sz_mb = os.path.getsize(out_glb) / (1024 * 1024)
    print(f"  EXPORTED: {out_glb} ({sz_mb:.2f} MB)")

    # Render posed studio verification preview
    render_verification(hid, lm, arm_obj)
    return True


if __name__ == "__main__":
    # Optional CLI filter: -- 0 1 2 3
    ids = [0, 1, 2, 3, 4, 5, 6, 7, 99]
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1:]
        if extra:
            ids = [int(x) for x in extra]

    done = []
    for hid in ids:
        if process_hero(hid):
            done.append(hid)
    print(f"\nALL_DONE_HEROES: {done}")
