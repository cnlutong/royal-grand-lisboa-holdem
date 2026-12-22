"""
Royal Grand Lisboa Hold'em — Hero 2 (蝶姐) 4-Limb IK Humanoid Animation Library Builder
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/build-hero2-animations.py

Uses true 4-Limb Inverse Kinematics in Blender:
  - Floor-pinned Foot IK (LeftFoot / RightFoot): heels NEVER slide during hip sway & twists!
  - World-space Hand IK (LeftHand / RightHand) + outward Elbow Pole targets:
      arms lift, sweep, hold the Butterfly Fan beside her cheek, and gesture wide
      with ZERO torso/chest self-intersection!
  - Natural Clavicle (LeftShoulder / RightShoulder) auto-follow + Spinal S-curve twist
  - Articulated 5-finger fan grip + graceful dancer left hand
  - Synchronized Facial BlendShape curves (Blink_L, Blink_R, Smile, Smirk, MouthOpen, BrowUp, BrowFurrow)
  - Secondary HairLockR & EarringL/R inertial sway

Exports 12 studio-grade clips into an ultra-compact (~680 KB) Godot Humanoid AnimationLibrary:
  client-godot/assets/animations/hero_2_anims.glb
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/tong/Documents/Projects/dp"
HERO2_GLB = os.path.join(PROJECT_ROOT, "client-godot", "assets", "models", "hero_2.glb")
OUT_ANIM_DIR = os.path.join(PROJECT_ROOT, "client-godot", "assets", "animations")
OUT_ANIM_GLB = os.path.join(OUT_ANIM_DIR, "hero_2_anims.glb")
os.makedirs(OUT_ANIM_DIR, exist_ok=True)

FPS = 30

# Firm, authentic right-hand fan grip:
# In RightIndex/Middle/Ring/Little local space, negative Z curls fingers INWARD into the palm (+X)!
# Thumb folds smoothly across the front guard rib so fingers visibly wrap around the fan handle.
FAN_GRIP_R = {
    "RightThumbMetacarpal": (18, 22, -34),
    "RightThumbDistal":     (22,  0, -28),
    "RightIndexProximal":   (0,  -6, -68),
    "RightIndexDistal":     (0,   0, -56),
    "RightMiddleProximal":  (0,  -3, -74),
    "RightMiddleDistal":    (0,   0, -62),
    "RightRingProximal":    (0,   2, -78),
    "RightRingDistal":      (0,   0, -64),
    "RightLittleProximal":  (0,   6, -66),
    "RightLittleDistal":    (0,   0, -52),
}

# Relaxed free right hand (used when fan is stowed on shock / lose expressions!)
FREE_HAND_R = {
    "RightThumbMetacarpal": (6,   8, -10),
    "RightThumbDistal":     (8,   0,  -8),
    "RightIndexProximal":   (0,  -5, -14),
    "RightIndexDistal":     (0,   0, -10),
    "RightMiddleProximal":  (0,  -2, -20),
    "RightMiddleDistal":    (0,   0, -14),
    "RightRingProximal":    (0,   2, -24),
    "RightRingDistal":      (0,   0, -18),
    "RightLittleProximal":  (0,   5, -16),
    "RightLittleDistal":    (0,   0, -12),
}

# Elegant relaxed female left hand
GRACEFUL_HAND_L = {
    "LeftThumbMetacarpal": (6, -8, 10),
    "LeftThumbDistal":     (8,  0,  8),
    "LeftIndexProximal":   (0,  5, 10),
    "LeftIndexDistal":     (0,  0,  8),
    "LeftMiddleProximal":  (0,  2, 16),
    "LeftMiddleDistal":    (0,  0, 12),
    "LeftRingProximal":    (0, -2, 22),
    "LeftRingDistal":      (0,  0, 16),
    "LeftLittleProximal":  (0, -5, 14),
    "LeftLittleDistal":    (0,  0, 10),
}


def merge_dicts(*dicts):
    out = {}
    for d in dicts:
        if d:
            out.update(d)
    return out


def build_clip_definitions():
    """
    Each keyframe specifies:
      - t_norm: 0.0..1.0
      - bones: dict of local Euler XYZ degrees for Spine/Head/Clavicles/Hands/Fingers/Secondary
      - hip_loc: (dx, dy, dz) in meters (Foot IK keeps heels glued to floor!)
      - hand_r: world (x, y, z) target for RightHand wrist (character's Right is -X, front is -Y, up is +Z; shoulder ~ (-0.13, 0, 1.42))
      - hand_l: world (x, y, z) target for LeftHand wrist (character's Left is +X, front is -Y, up is +Z; shoulder ~ (+0.13, 0, 1.42))
      - sk: Facial BlendShape values (0..1)
    """
    # Reusable torso/head/hand presets
    # Stance 0: 血蝶慵懒 — Sultry S-curve, right hand holds fan gracefully poised at mid-right, left hand relaxed outward
    b_idle0_a = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (0.0, -10.0,  2.8),
        "Spine":         (0.0,   3.5, -1.4),
        "Chest":         (-1.5,  4.5, -1.2),
        "UpperChest":    (-1.0,  3.5, -0.8),
        "Neck":          (0.8,  -2.0,  1.6),
        "Head":          (1.4,  -3.5,  2.8),
        "RightShoulder": (0.0,   0.0, -4.0),
        "LeftShoulder":  (0.0,   0.0,  2.0),
        "RightHand":     (10.0, -12.0, -8.0),
        "LeftHand":      (8.0,   6.0,   8.0),
        "HairLockR":     (2.0,   0.0,  -3.0),
        "EarringL":      (1.5,   0.0,  -2.5),
        "EarringR":      (1.5,   0.0,  -2.5),
    })
    b_idle0_b = merge_dicts(b_idle0_a, {
        "Hips":          (0.8,  -6.5,  1.4),
        "Chest":         (0.6,   2.8, -0.5),
        "UpperChest":    (0.8,   2.2, -0.4),
        "Head":          (0.2,  -1.5,  4.4),
        "RightHand":     (18.0, -22.0, -2.0),
        "HairLockR":     (-2.5,  0.0,   3.5),
        "EarringL":      (-2.0,  0.0,   3.0),
        "EarringR":      (-2.0,  0.0,   3.0),
    })

    # Stance 1: 执扇掩笑 — Iconic femme fatale: fan lifted gracefully beside her right cheek/shoulder!
    b_idle1_a = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (0.0,  10.0, -2.5),
        "Spine":         (0.5,  -3.5,  1.3),
        "Chest":         (-1.0, -4.5,  1.2),
        "UpperChest":    (-1.0, -4.0,  0.8),
        "Neck":          (0.5,   2.5, -1.6),
        "Head":          (1.2,   4.8, -3.5),
        "RightShoulder": (0.0,   0.0, -10.0),
        "LeftShoulder":  (0.0,   0.0,   3.0),
        "RightHand":     (14.0, -16.0, -10.0),
        "LeftHand":      (10.0,   8.0,  10.0),
        "HairLockR":     (1.5,    0.0,   2.5),
        "EarringL":      (1.5,    0.0,   2.0),
        "EarringR":      (1.5,    0.0,   2.0),
    })
    b_idle1_b = merge_dicts(b_idle1_a, {
        "Hips":          (0.6,   7.5, -1.3),
        "UpperChest":    (0.6,  -2.8,  0.5),
        "Head":          (2.4,   2.4, -5.0),
        "RightHand":     (22.0, -26.0, -4.0),
        "HairLockR":     (-2.0,   0.0, -3.5),
        "EarringL":      (-2.0,   0.0, -3.0),
        "EarringR":      (-2.0,   0.0, -3.0),
    })

    # Stance 2: 睥睨赌局 — Commanding Queen gaze, chin lifted, fan held poised low-outward
    b_idle2_a = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (-1.0, -12.0,  2.0),
        "Spine":         (-1.5,   4.0, -1.0),
        "Chest":         (-2.5,   5.5, -1.0),
        "UpperChest":    (-2.0,   4.5, -0.6),
        "Neck":          (-1.5,  -2.5,  0.8),
        "Head":          (-3.2,  -4.8,  1.8),
        "RightShoulder": (0.0,    0.0, -3.0),
        "LeftShoulder":  (0.0,    0.0,  5.0),
        "RightHand":     (12.0, -18.0, -12.0),
        "LeftHand":      (12.0,  10.0,   8.0),
    })
    b_idle2_b = merge_dicts(b_idle2_a, {
        "Chest":         (-0.8,   4.0, -0.5),
        "Head":          (-1.8,  -7.0,  3.0),
        "RightHand":     (20.0, -26.0, -6.0),
    })

    # Emotion & Ultimate upper-body overlays
    b_smug = merge_dicts(b_idle1_a, {
        "Hips":          (0.0,  12.0, -3.0),
        "UpperChest":    (1.5,  -5.5,  1.4),
        "Neck":          (1.2,   3.0, -2.5),
        "Head":          (2.5,   6.0, -6.5),
        "RightShoulder": (0.0,   0.0, -12.0),
        "RightHand":     (24.0, -24.0, -6.0),
        "HairLockR":     (-5.0,  0.0,  -9.0),
        "EarringL":      (-4.0,  0.0,  -8.0),
        "EarringR":      (-4.0,  0.0,  -8.0),
    })
    b_smug_flick = merge_dicts(b_smug, {
        "Head":          (-1.0,  2.0,  3.5),
        "RightHand":     (-12.0, 18.0, 12.0),
        "HairLockR":     (6.0,   0.0,  10.0),
        "EarringL":      (5.0,   0.0,   9.0),
        "EarringR":      (5.0,   0.0,   9.0),
    })
    b_happy = merge_dicts(b_idle0_a, {
        "Hips":          (-1.5, -13.0,  3.2),
        "Spine":         (-2.5,   4.5, -1.8),
        "Chest":         (-3.5,   5.5, -1.6),
        "Head":          (-3.0,  -4.0,  6.5),
        "RightShoulder": (0.0,    0.0, -14.0),
        "LeftShoulder":  (0.0,    0.0,  10.0),
        "RightHand":     (22.0, -22.0, -8.0),
        "HairLockR":     (-6.0,   0.0,   8.0),
        "EarringL":      (-5.0,   0.0,   8.0),
        "EarringR":      (-5.0,   0.0,   8.0),
    })
    b_angry_wind = merge_dicts(b_idle2_a, {
        "Hips":          (1.0, -14.0,  1.6),
        "Spine":         (-3.0,  6.0, -1.0),
        "Chest":         (-4.0,  8.0, -1.0),
        "RightShoulder": (0.0,   0.0, -16.0),
        "RightHand":     (26.0, -14.0, -12.0),
    })
    b_angry_snap = merge_dicts(b_idle2_a, {
        "Hips":          (3.0,  12.0, -2.0),
        "Spine":         (5.0,  -5.0,  1.0),
        "Chest":         (6.0,  -7.0,  1.0),
        "UpperChest":    (4.0,  -5.0,  0.5),
        "Neck":          (-2.5,  3.5, -1.0),
        "Head":          (-4.5,  6.0, -2.5),
        "RightShoulder": (0.0,   0.0,  -8.0),
        "RightHand":     (-18.0, 22.0, 10.0),
        "HairLockR":     (10.0,  0.0, -14.0),
        "EarringL":      (9.0,   0.0, -12.0),
        "EarringR":      (9.0,   0.0, -12.0),
    })
    b_shock = merge_dicts(b_idle0_a, FREE_HAND_R, {
        "Hips":          (-3.0,  -4.0,  1.0),
        "Spine":         (-5.0,   2.0,  0.0),
        "Chest":         (-6.5,   2.0,  0.0),
        "Neck":          (-2.5,   0.0,  1.5),
        "Head":          (-5.0,   0.0,  3.5),
        "RightShoulder": (0.0,    0.0, -12.0),
        "LeftShoulder":  (0.0,    0.0,  12.0),
        "RightHand":     (6.0,   -6.0,  -6.0),
        "HairLockR":     (-12.0,  0.0,   5.0),
        "EarringL":      (-10.0,  0.0,   5.0),
        "EarringR":      (-10.0,  0.0,   5.0),
    })
    b_think = merge_dicts(b_idle1_a, {
        "Spine":         (3.0,  -3.0,  1.2),
        "Chest":         (3.5,  -4.0,  1.2),
        "Neck":          (1.5,   2.5,  2.5),
        "Head":          (3.0,   5.5,  5.5),
        "RightShoulder": (0.0,   0.0, -10.0),
        "RightHand":     (16.0, -18.0, -8.0),
    })
    b_lose = merge_dicts(b_idle0_a, FREE_HAND_R, {
        "Hips":          (1.5,  -8.0,  1.8),
        "Spine":         (4.5,   2.0, -1.0),
        "Chest":         (5.0,   2.5, -1.0),
        "Neck":          (2.5,  -4.5,  2.5),
        "Head":          (5.5,  -9.0,  5.0),
        "RightShoulder": (0.0,   0.0,  3.0),
        "LeftShoulder":  (0.0,   0.0, -3.0),
        "RightHand":     (-8.0,  4.0, -4.0),
    })

    # Ultimate dramatic torso poses
    b_ult0_coil = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (2.0, -22.0,  2.8),
        "Spine":         (3.0,  -8.0, -1.2),
        "Chest":         (2.0, -10.0, -1.2),
        "UpperChest":    (1.0,  -8.0, -0.8),
        "Neck":          (-1.0, 10.0,  1.5),
        "Head":          (-2.0, 18.0,  3.0),
        "RightShoulder": (0.0,   0.0, -16.0),
        "LeftShoulder":  (0.0,   0.0,   8.0),
        "RightHand":     (26.0, -24.0, -10.0),
        "HairLockR":     (-10.0, 0.0,  14.0),
        "EarringL":      (-9.0,  0.0,  14.0),
        "EarringR":      (-9.0,  0.0,  14.0),
    })
    b_ult0_slash = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (2.0,  18.0, -3.2),
        "Spine":         (4.0,   6.0,  1.5),
        "Chest":         (3.0,   8.0,  1.5),
        "UpperChest":    (2.0,   6.0,  1.0),
        "Neck":          (-1.5, -8.0, -1.8),
        "Head":          (-3.0, -14.0, -3.5),
        "RightShoulder": (0.0,   0.0, -10.0),
        "LeftShoulder":  (0.0,   0.0,   6.0),
        "RightHand":     (-16.0, 26.0, 12.0),
        "HairLockR":     (14.0,  0.0, -18.0),
        "EarringL":      (12.0,  0.0, -16.0),
        "EarringR":      (12.0,  0.0, -16.0),
    })
    b_ult0_pose = merge_dicts(b_idle1_a, {
        "Hips":          (-1.0, 14.0, -3.0),
        "Spine":         (-2.0, -4.0,  1.5),
        "Chest":         (-3.0, -6.0,  1.5),
        "UpperChest":    (-2.0, -5.0,  1.0),
        "Neck":          (0.5,   3.0, -2.0),
        "Head":          (1.2,   5.5, -4.5),
        "RightShoulder": (0.0,   0.0, -12.0),
        "LeftShoulder":  (0.0,   0.0,   8.0),
        "RightHand":     (22.0, -22.0, -8.0),
        "HairLockR":     (-4.0,  0.0,   6.0),
        "EarringL":      (-4.0,  0.0,   5.0),
        "EarringR":      (-4.0,  0.0,   5.0),
    })
    b_ult1_lift = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (-2.0, -14.0,  3.2),
        "Spine":         (-4.0,   4.0, -1.8),
        "Chest":         (-6.0,   6.0, -1.8),
        "UpperChest":    (-4.0,   5.0, -1.2),
        "Neck":          (-2.5,  -3.0,  1.8),
        "Head":          (-4.5,  -6.0,  4.0),
        "RightShoulder": (0.0,    0.0, -20.0),
        "LeftShoulder":  (0.0,    0.0,  16.0),
        "RightHand":     (24.0, -26.0, -10.0),
        "HairLockR":     (-12.0,  0.0,  10.0),
        "EarringL":      (-10.0,  0.0,  10.0),
        "EarringR":      (-10.0,  0.0,  10.0),
    })
    b_ult2_bow = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (4.0,  -12.0,  2.2),
        "Spine":         (8.0,    3.0, -1.0),
        "Chest":         (9.0,    4.0, -1.0),
        "UpperChest":    (6.0,    3.0, -0.6),
        "Neck":          (-4.0,  -2.0,  1.2),
        "Head":          (-7.5,  -4.0,  2.5),
        "RightShoulder": (0.0,    0.0,  -8.0),
        "LeftShoulder":  (0.0,    0.0,   6.0),
        "RightHand":     (16.0, -18.0,  -8.0),
    })
    b_ult2_bloom = merge_dicts(FAN_GRIP_R, GRACEFUL_HAND_L, {
        "Hips":          (-2.5,  14.0, -3.2),
        "Spine":         (-5.0,  -5.0,  1.8),
        "Chest":         (-6.5,  -6.5,  1.6),
        "UpperChest":    (-4.5,  -5.5,  1.2),
        "Neck":          (-2.0,   3.5, -2.0),
        "Head":          (-3.5,   6.0, -4.5),
        "RightShoulder": (0.0,    0.0, -18.0),
        "LeftShoulder":  (0.0,    0.0,  16.0),
        "RightHand":     (26.0, -26.0, -10.0),
        "HairLockR":     (-14.0,  0.0, -12.0),
        "EarringL":      (-12.0,  0.0, -12.0),
        "EarringR":      (-12.0,  0.0, -12.0),
    })

    # World-space Hand IK targets (x, y, z) in meters (character faces -Y, Right=-X, Left=+X)
    # Rest wrists are at (±0.35, 0.0, 1.06); shoulders at (±0.13, 0.0, 1.42).
    # Keep all hand Z <= 1.38 (right) and <= 1.28 (left) so A-pose bare shoulders NEVER stretch!
    HR_RELAX   = (-0.29, -0.18, 1.18)  # Poised fan mid-right in front of waist
    HR_FLUTTER = (-0.27, -0.22, 1.24)  # Gentle flutter slightly higher
    HR_CHEEK   = (-0.26, -0.24, 1.34)  # Iconic fan held beside right shoulder/cheek (clean deltoid!)
    HR_CHEEK2  = (-0.28, -0.26, 1.37)  # Slight playful lift beside cheek
    HR_LOW_OUT = (-0.34, -0.16, 1.10)  # Queen poise fan low-outward
    HR_HIGH    = (-0.38, -0.24, 1.38)  # High celebratory fan flourish (zero underarm stretch!)
    HR_WINDUP  = (-0.43, -0.10, 1.34)  # Wide wind-up outside right shoulder
    HR_SLASH   = (-0.19, -0.34, 1.18)  # Dramatic forward diagonal slash (cleanly forward of chest!)
    HR_BLOOM   = (-0.41, -0.22, 1.36)  # Regal wide blooming fan spread

    HL_RELAX   = ( 0.30, -0.06, 1.02)  # Relaxed dancer hand beside left hip
    HL_WAIST   = ( 0.27, -0.16, 1.10)  # Graceful poise near left waist
    HL_OUT     = ( 0.36, -0.10, 1.14)  # Open elegant balance
    HL_HIGH    = ( 0.38, -0.20, 1.26)  # Celebratory / Butterfly swarm lift (clean bare shoulder!)
    HL_GUARD   = ( 0.26, -0.24, 1.22)  # Shock recoil hand lift
    HL_BACK    = ( 0.32,  0.08, 1.06)  # Counter-balance sweep back during slash

    # Format per keyframe: (t_norm, bones_dict, hip_loc, hand_r, hand_l, sk_dict)
    return {
        "idle_femme_fatale": {
            "dur": 4.2, "loop": True,
            "keys": [
                (0.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {"Smirk": 0.25}),
                (0.32, b_idle0_b, (0.008, 0.002, -0.005), HR_FLUTTER, HL_WAIST, {"Smirk": 0.34}),
                (0.48, b_idle0_b, (0.006, 0.002, -0.004), HR_FLUTTER, HL_WAIST, {"Smirk": 0.30, "Blink_L": 0.92, "Blink_R": 0.92}),
                (0.55, b_idle0_b, (0.004, 0.001, -0.002), HR_RELAX,   HL_WAIST, {"Smirk": 0.28}),
                (0.78, b_idle0_a, (-0.005, 0.000, 0.002), HR_RELAX,   HL_RELAX, {"Smirk": 0.22}),
                (1.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {"Smirk": 0.25}),
            ],
        },
        "idle_fan_tease": {
            "dur": 4.0, "loop": True,
            "keys": [
                (0.00, b_idle1_a, (0.000, 0.000,  0.000), HR_CHEEK,  HL_WAIST, {"Smirk": 0.45, "Smile": 0.20}),
                (0.35, b_idle1_b, (-0.008, 0.002, -0.004), HR_CHEEK2, HL_OUT,   {"Smirk": 0.58, "Smile": 0.25}),
                (0.58, b_idle1_b, (-0.005, 0.001, -0.003), HR_CHEEK2, HL_OUT,   {"Smirk": 0.50, "Blink_L": 0.90, "Blink_R": 0.90}),
                (0.65, b_idle1_a, (-0.002, 0.000,  0.001), HR_CHEEK,  HL_WAIST, {"Smirk": 0.48}),
                (1.00, b_idle1_a, (0.000, 0.000,  0.000), HR_CHEEK,  HL_WAIST, {"Smirk": 0.45, "Smile": 0.20}),
            ],
        },
        "idle_queen_gaze": {
            "dur": 4.4, "loop": True,
            "keys": [
                (0.00, b_idle2_a, (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"Smirk": 0.20, "BrowFurrow": 0.15}),
                (0.42, b_idle2_b, (0.006, 0.000, -0.004), HR_RELAX,   HL_OUT,   {"Smirk": 0.30, "BrowFurrow": 0.10}),
                (0.68, b_idle2_b, (0.004, 0.000, -0.002), HR_RELAX,   HL_OUT,   {"Smirk": 0.25, "Blink_L": 0.90, "Blink_R": 0.90}),
                (0.75, b_idle2_a, (0.001, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"Smirk": 0.22}),
                (1.00, b_idle2_a, (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"Smirk": 0.20, "BrowFurrow": 0.15}),
            ],
        },
        "expr_smug": {
            "dur": 1.85, "loop": False,
            "keys": [
                (0.00, b_idle0_a,    (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {"Smirk": 0.25}),
                (0.24, b_smug,       (-0.010, 0.002, -0.006), HR_CHEEK2,  HL_WAIST, {"Smirk": 0.95, "Blink_R": 0.95, "BrowUp": 0.35}),
                (0.52, b_smug,       (-0.010, 0.002, -0.005), HR_CHEEK2,  HL_WAIST, {"Smirk": 0.92, "Blink_R": 0.90, "BrowUp": 0.30}),
                (0.76, b_smug_flick, (0.005, -0.005,  0.002), HR_WINDUP,  HL_OUT,   {"Smirk": 0.85, "Smile": 0.35}),
                (1.00, b_idle0_a,    (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {"Smirk": 0.25}),
            ],
        },
        "expr_happy": {
            "dur": 1.80, "loop": False,
            "keys": [
                (0.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smile": 0.15}),
                (0.26, b_happy,   (0.008, -0.004,  0.006), HR_HIGH,   HL_HIGH,  {"Smile": 0.98, "BrowUp": 0.35, "MouthOpen": 0.35}),
                (0.55, b_happy,   (0.006, -0.003,  0.004), HR_BLOOM,  HL_OUT,   {"Smile": 0.92, "Blink_L": 0.78, "Blink_R": 0.78}),
                (0.78, b_idle1_b, (-0.003, 0.000,  0.001), HR_CHEEK,  HL_WAIST, {"Smile": 0.60, "Smirk": 0.30}),
                (1.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smirk": 0.25}),
            ],
        },
        "expr_angry": {
            "dur": 1.85, "loop": False,
            "keys": [
                (0.00, b_idle2_a,    (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"BrowFurrow": 0.20}),
                (0.22, b_angry_wind, (0.012, 0.006,  0.002), HR_WINDUP,  HL_OUT,   {"BrowFurrow": 0.85}),
                (0.46, b_angry_snap, (-0.014, -0.015, -0.012), HR_SLASH,   HL_BACK,  {"BrowFurrow": 1.00, "MouthOpen": 0.65}),
                (0.74, b_angry_snap, (-0.010, -0.010, -0.008), HR_SLASH,   HL_BACK,  {"BrowFurrow": 0.92, "Smirk": 0.35}),
                (1.00, b_idle2_a,    (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"BrowFurrow": 0.15}),
            ],
        },
        "expr_shock": {
            "dur": 1.65, "loop": False,
            "keys": [
                (0.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX, HL_RELAX, {}),
                (0.18, b_shock,   (0.000, 0.018,  0.005), HR_CHEEK, HL_GUARD, {"BrowUp": 1.00, "MouthOpen": 0.85}),
                (0.52, b_shock,   (0.002, 0.014,  0.002), HR_CHEEK, HL_GUARD, {"BrowUp": 0.85, "MouthOpen": 0.60}),
                (1.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX, HL_RELAX, {"Smirk": 0.20}),
            ],
        },
        "expr_think": {
            "dur": 1.95, "loop": False,
            "keys": [
                (0.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {}),
                (0.28, b_think,   (-0.006, -0.005, -0.005), HR_CHEEK,  HL_WAIST, {"BrowFurrow": 0.35, "Smirk": 0.30}),
                (0.62, b_think,   (-0.007, -0.006, -0.006), HR_CHEEK2, HL_WAIST, {"BrowFurrow": 0.40, "Smirk": 0.45, "Blink_L": 0.40, "Blink_R": 0.40}),
                (1.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smirk": 0.25}),
            ],
        },
        "expr_lose": {
            "dur": 1.90, "loop": False,
            "keys": [
                (0.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {}),
                (0.32, b_lose,    (0.004, 0.006, -0.012), HR_LOW_OUT, HL_RELAX, {"BrowFurrow": 0.55, "Blink_L": 0.85, "Blink_R": 0.85}),
                (0.72, b_lose,    (0.005, 0.006, -0.014), HR_LOW_OUT, HL_RELAX, {"BrowFurrow": 0.45, "Blink_L": 0.60, "Blink_R": 0.60}),
                (1.00, b_idle0_a, (0.000, 0.000,  0.000), HR_RELAX,   HL_RELAX, {"Smirk": 0.20}),
            ],
        },
        "ult_blood_flutter": {
            "dur": 2.40, "loop": False,
            "keys": [
                (0.00, b_idle0_a,    (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smirk": 0.30}),
                (0.22, b_ult0_coil,  (0.018, 0.010, -0.014), HR_WINDUP, HL_OUT,   {"BrowFurrow": 0.70, "Smirk": 0.50}),
                (0.46, b_ult0_slash, (-0.018, -0.020, -0.008), HR_SLASH,  HL_BACK,  {"BrowFurrow": 0.90, "MouthOpen": 0.55}),
                (0.72, b_ult0_pose,  (-0.010, -0.008,  0.004), HR_CHEEK2, HL_WAIST, {"Smirk": 0.95, "Blink_R": 0.80, "BrowUp": 0.35}),
                (1.00, b_idle1_a,    (0.000, 0.000,  0.000), HR_CHEEK,  HL_WAIST, {"Smirk": 0.45}),
            ],
        },
        "ult_thousand_butterflies": {
            "dur": 2.45, "loop": False,
            "keys": [
                (0.00, b_idle0_a,   (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smirk": 0.30}),
                (0.25, b_ult0_coil, (0.014, 0.008, -0.012), HR_WINDUP, HL_WAIST, {"Smile": 0.50, "BrowUp": 0.30}),
                (0.52, b_ult1_lift, (0.008, -0.010,  0.010), HR_HIGH,   HL_HIGH,  {"Smile": 0.95, "BrowUp": 0.55, "MouthOpen": 0.45}),
                (0.78, b_ult0_pose, (-0.008, -0.006,  0.002), HR_CHEEK2, HL_OUT,   {"Smirk": 0.92, "Smile": 0.40}),
                (1.00, b_idle0_a,   (0.000, 0.000,  0.000), HR_RELAX,  HL_RELAX, {"Smirk": 0.25}),
            ],
        },
        "ult_spider_lily": {
            "dur": 2.50, "loop": False,
            "keys": [
                (0.00, b_idle2_a,    (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"Smirk": 0.25}),
                (0.28, b_ult2_bow,   (0.010, -0.014, -0.022), HR_CHEEK,   HL_GUARD, {"BrowFurrow": 0.60, "Smirk": 0.65}),
                (0.58, b_ult2_bloom, (-0.014, -0.008,  0.012), HR_BLOOM,   HL_HIGH,  {"Smile": 0.85, "BrowUp": 0.45, "MouthOpen": 0.50}),
                (0.80, b_ult0_pose,  (-0.008, -0.004,  0.004), HR_CHEEK2,  HL_WAIST, {"Smirk": 0.95, "Blink_R": 0.85}),
                (1.00, b_idle2_a,    (0.000, 0.000,  0.000), HR_LOW_OUT, HL_WAIST, {"Smirk": 0.25}),
            ],
        },
    }


def add_four_limb_ik_rig(arm_obj):
    """Creates temporary Floor Foot IK + World Hand IK + Outward Elbow Pole Targets."""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones
    helper_names = []
    rest_hand_pos = {}

    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        # Foot IK pinned on ground
        foot = eb[f"{side}Foot"]
        ik_f = eb.new(f"IK_Foot_{side}")
        ik_f.head = foot.head.copy()
        ik_f.tail = foot.head + Vector((0, 0.10, 0))
        ik_f.use_deform = False
        helper_names.append(ik_f.name)

        # Hand IK target at wrist (LowerArm tail / Hand head)
        hand = eb[f"{side}Hand"]
        rest_hand_pos[side] = hand.head.copy()
        ik_h = eb.new(f"IK_Hand_{side}")
        ik_h.head = hand.head.copy()
        ik_h.tail = hand.head + Vector((0, -0.08, 0))
        ik_h.use_deform = False
        helper_names.append(ik_h.name)

        # Outward & slightly backward Elbow Pole so elbows ALWAYS bend gracefully outward away from ribs!
        pole = eb.new(f"IK_Pole_{side}")
        pole.head = Vector((sx * 0.58, 0.42, 1.18))
        pole.tail = pole.head + Vector((0, 0.08, 0))
        pole.use_deform = False
        helper_names.append(pole.name)

    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        # Foot IK
        c_f = pb[f"{side}LowerLeg"].constraints.new("IK")
        c_f.target = arm_obj
        c_f.subtarget = f"IK_Foot_{side}"
        c_f.chain_count = 2
        c_f.use_tail = True

        # Hand IK + Pole Target
        c_h = pb[f"{side}LowerArm"].constraints.new("IK")
        c_h.target = arm_obj
        c_h.subtarget = f"IK_Hand_{side}"
        c_h.pole_target = arm_obj
        c_h.pole_subtarget = f"IK_Pole_{side}"
        c_h.pole_angle = math.radians(-90.0 if side == "Right" else 90.0)
        c_h.chain_count = 2
        c_h.use_tail = True

    bpy.ops.object.mode_set(mode="OBJECT")
    return helper_names, rest_hand_pos


def remove_four_limb_ik_rig(arm_obj, helper_names):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for side in ("Left", "Right"):
        for bn in (f"{side}LowerLeg", f"{side}LowerArm"):
            for c in list(arm_obj.pose.bones[bn].constraints):
                arm_obj.pose.bones[bn].constraints.remove(c)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones
    for n in helper_names:
        if n in eb:
            eb.remove(eb[n])
    bpy.ops.object.mode_set(mode="OBJECT")


def set_bezier_handles(act):
    if act is None:
        return
    fcurves = []
    if hasattr(act, "fcurves"):
        fcurves = list(act.fcurves)
    elif hasattr(act, "layers"):
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    fcurves.extend(bag.fcurves)
    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"


def make_tiny_proxy_mesh_with_shapekeys(mesh_obj, arm_obj):
    sk_names = [k.name for k in mesh_obj.data.shape_keys.key_blocks] if mesh_obj.data.shape_keys else []
    sk_nla_tracks = []
    if mesh_obj.data.shape_keys and mesh_obj.data.shape_keys.animation_data:
        for tr in mesh_obj.data.shape_keys.animation_data.nla_tracks:
            for st in tr.strips:
                sk_nla_tracks.append((tr.name, st.action, int(st.frame_end)))

    mname = mesh_obj.name
    bpy.data.objects.remove(mesh_obj, do_unlink=True)

    bm = bmesh.new()
    v0 = bm.verts.new((0.0, 0.0, 0.0))
    v1 = bm.verts.new((0.001, 0.0, 0.0))
    v2 = bm.verts.new((0.0, 0.001, 0.0))
    bm.faces.new((v0, v1, v2))
    me = bpy.data.meshes.new(mname)
    bm.to_mesh(me)
    bm.free()

    proxy = bpy.data.objects.new(mname, me)
    bpy.context.collection.objects.link(proxy)
    proxy.parent = arm_obj
    mod = proxy.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    vg = proxy.vertex_groups.new(name="Hips")
    vg.add([0, 1, 2], 1.0, "REPLACE")

    if sk_names:
        for idx, kname in enumerate(sk_names):
            sk = proxy.shape_key_add(name=kname, from_mix=False)
            if idx > 0:
                sk.data[0].co.z += 0.0001
        proxy.data.shape_keys.animation_data_create()
        for tname, act, fend in sk_nla_tracks:
            tr = proxy.data.shape_keys.animation_data.nla_tracks.new()
            tr.name = tname
            st = tr.strips.new(tname, 1, act)
            st.frame_end = fend
    return proxy


def build_all_animations():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=HERO2_GLB)

    arm_obj = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    mesh_obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bpy.context.scene.render.fps = FPS

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for b in arm_obj.pose.bones:
        b.rotation_mode = "QUATERNION"
    bpy.ops.object.mode_set(mode="OBJECT")

    helper_names, rest_hand_pos = add_four_limb_ik_rig(arm_obj)
    clips = build_clip_definitions()

    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    if mesh_obj.data.shape_keys and not mesh_obj.data.shape_keys.animation_data:
        mesh_obj.data.shape_keys.animation_data_create()

    baked_actions = []
    sk_actions = []
    # Bones driven directly by IK (do not manually keyframe before bake!)
    ik_driven = {"LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg",
                 "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm"}

    for clip_name, cfg in clips.items():
        dur = float(cfg["dur"])
        end_frame = max(2, int(round(dur * FPS))) + 1
        keys = cfg["keys"]

        raw_act = bpy.data.actions.new(name=f"__raw_{clip_name}")
        arm_obj.animation_data.action = raw_act
        if hasattr(raw_act, "slots") and len(raw_act.slots) == 0:
            sl = raw_act.slots.new(id_type="OBJECT", name=arm_obj.name)
            arm_obj.animation_data.action_slot = sl

        sk_act = None
        if mesh_obj.data.shape_keys:
            sk_act = bpy.data.actions.new(name=f"{clip_name}_Face")
            mesh_obj.data.shape_keys.animation_data.action = sk_act
            if hasattr(sk_act, "slots") and len(sk_act.slots) == 0:
                sl_k = sk_act.slots.new(id_type="KEY", name=mesh_obj.data.shape_keys.name)
                mesh_obj.data.shape_keys.animation_data.action_slot = sl_k

        pb = arm_obj.pose.bones
        sks = mesh_obj.data.shape_keys.key_blocks if mesh_obj.data.shape_keys else None

        touched_bones = set(["Hips"])
        for _, pdict, _, _, _, _ in keys:
            touched_bones.update(pdict.keys())

        for t_norm, pdict, hip_loc, hand_r, hand_l, sk_vals in keys:
            frame = 1 + int(round(t_norm * (end_frame - 1)))
            bpy.context.scene.frame_set(frame)

            for b in pb:
                b.location = (0.0, 0.0, 0.0)
                b.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)

            # Keyframe Hips translation (Foot IK keeps feet planted!)
            pb["Hips"].location = Vector(hip_loc)
            pb["Hips"].keyframe_insert(data_path="location", frame=frame)

            # Keyframe Hand IK targets in bone-local offset from rest hand position!
            for side, tgt_world in (("Right", Vector(hand_r)), ("Left", Vector(hand_l))):
                ik_b = pb[f"IK_Hand_{side}"]
                # Convert world offset into bone-local space via rest matrix
                rest_mat_inv = arm_obj.data.bones[f"IK_Hand_{side}"].matrix_local.to_3x3().inverted()
                delta_w = tgt_world - rest_hand_pos[side]
                ik_b.location = rest_mat_inv @ delta_w
                ik_b.keyframe_insert(data_path="location", frame=frame)

            # Keyframe FK bones (Spine/Head/Clavicles/Hands/Fingers/Secondary)
            for bname in touched_bones:
                if bname in pb and bname not in ik_driven:
                    rx, ry, rz = pdict.get(bname, (0.0, 0.0, 0.0))
                    pb[bname].rotation_quaternion = Euler(
                        (math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ"
                    ).to_quaternion()
                    pb[bname].keyframe_insert(data_path="rotation_quaternion", frame=frame)

            if sks:
                for k in sks:
                    if k.name == "Basis":
                        continue
                    k.value = float(sk_vals.get(k.name, 0.0))
                    k.keyframe_insert(data_path="value", frame=frame)

        set_bezier_handles(raw_act)
        set_bezier_handles(sk_act)

        # Bake visual keying of ALL 4-limb IK + FK bones cleanly into final Quaternion action!
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.mode_set(mode="POSE")
        bpy.ops.pose.select_all(action="DESELECT")
        for b in pb:
            if not b.name.startswith("IK_"):
                b.select = True

        bpy.ops.nla.bake(
            frame_start=1,
            frame_end=end_frame,
            step=1,
            only_selected=True,
            visual_keying=True,
            clear_constraints=False,
            clear_parents=False,
            use_current_action=False,
            clean_curves=True,
            bake_types={"POSE"},
        )
        baked_act = arm_obj.animation_data.action
        baked_act.name = clip_name
        baked_act.use_fake_user = True
        baked_actions.append((clip_name, baked_act, end_frame))
        if sk_act:
            sk_act.use_fake_user = True
            sk_actions.append((clip_name, sk_act, end_frame))

        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.data.actions.remove(raw_act)
        print(f"  Baked 4-Limb IK Clip '{clip_name}' ({dur:.2f}s, {end_frame} frames)")

    remove_four_limb_ik_rig(arm_obj, helper_names)

    arm_obj.animation_data.action = None
    for clip_name, act, end_frame in baked_actions:
        tr = arm_obj.animation_data.nla_tracks.new()
        tr.name = clip_name
        st = tr.strips.new(clip_name, 1, act)
        st.frame_end = end_frame

    if mesh_obj.data.shape_keys and sk_actions:
        mesh_obj.data.shape_keys.animation_data.action = None
        for clip_name, sk_act, end_frame in sk_actions:
            tr = mesh_obj.data.shape_keys.animation_data.nla_tracks.new()
            tr.name = clip_name
            st = tr.strips.new(clip_name, 1, sk_act)
            st.frame_end = end_frame

    make_tiny_proxy_mesh_with_shapekeys(mesh_obj, arm_obj)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)

    bpy.ops.export_scene.gltf(
        filepath=OUT_ANIM_GLB,
        export_format="GLB",
        export_yup=True,
        export_skins=True,
        export_morph=True,
        export_morph_animation=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips_merged_animation_name="Merged",
        export_bake_animation=True,
        export_materials="NONE",
    )
    sz_kb = os.path.getsize(OUT_ANIM_GLB) / 1024.0
    print(f"\nEXPORTED 4-LIMB IK HUMANOID LIBRARY: {OUT_ANIM_GLB} ({sz_kb:.1f} KB, {len(baked_actions)} clips)")


if __name__ == "__main__":
    build_all_animations()
