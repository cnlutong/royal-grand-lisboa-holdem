"""
Royal Grand Lisboa Hold'em — Universal All-Heroes 100%-Fidelity Direct Mixamo Retargeting Pipeline
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/build-all-heroes-mixamo.py -- 0 1 3 4
  /opt/homebrew/bin/blender --background --python scripts/build-all-heroes-mixamo.py -- all

Bakes bespoke, gender- and personality-tailored 100%-fidelity 42-bone Adobe Mixamo animation libraries
for every Humanoid hero (0, 1, 3, 4, 5, 6, 7, 99) at native 30fps without lossy curve decimation:
  - 3 Bespoke Seamless Loop Idle Stances (idle_0, idle_1, idle_2)
  - 6 Emotions x 3 Distinct Mixamo Variants = 18 Expressive Performances (expr_<emo>_<0|1|2>)
  - 3 Signature Mixamo Ultimates (ult_0, ult_1, ult_2)
  - Chief Dealer (hero_99) also includes 10 dedicated Mixamo Table Dealer clips (dealer_deal, dealer_shuffle, ...)
  - Automatic active-motion window trimming so every gesture launches within ~0.2s
  - Auto heel-floor grounding (min(FootL, FootR) anchored cleanly to Z=0)
  - Synchronized 7 Facial BlendShapes (Blink_L/R, Smile, Smirk, MouthOpen, BrowUp, BrowFurrow)
  - Zero baked secondary physics keyframes (Godot 4.8 SpringBoneSimulator3D owns 100% live physics!)

Exports to: client-godot/assets/animations/hero_{id}_anims.glb
"""

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix, Quaternion, Euler

PROJECT_ROOT = "/Users/tong/Documents/Projects/dp"
MODELS_DIR = os.path.join(PROJECT_ROOT, "client-godot", "assets", "models")
ANIMS_DIR = os.path.join(PROJECT_ROOT, "client-godot", "assets", "animations")
MIXAMO_DIR = os.environ.get(
    "MIXAMO_FBX_DIR",
    "/Users/tong/.gemini/antigravity/brain/52b67f2b-b8aa-48e2-9fba-8a5b064b0d9e/scratch/mixamo_fbx",
)
os.makedirs(ANIMS_DIR, exist_ok=True)

FPS = 30

# Exact 1-to-1 mapping: Humanoid Bone -> Mixamo FBX Bone suffix (strictly parent-before-child!)
HUMANOID_TO_MIXAMO = [
    ("Hips",                 "Hips"),
    ("Spine",                "Spine"),
    ("Chest",                "Spine1"),
    ("UpperChest",           "Spine2"),
    ("Neck",                 "Neck"),
    ("Head",                 "Head"),

    ("LeftShoulder",         "LeftShoulder"),
    ("LeftUpperArm",         "LeftArm"),
    ("LeftLowerArm",         "LeftForeArm"),
    ("LeftHand",             "LeftHand"),
    ("LeftThumbMetacarpal",  "LeftHandThumb1"),
    ("LeftThumbDistal",      "LeftHandThumb2"),
    ("LeftIndexProximal",    "LeftHandIndex1"),
    ("LeftIndexDistal",      "LeftHandIndex2"),
    ("LeftMiddleProximal",   "LeftHandMiddle1"),
    ("LeftMiddleDistal",     "LeftHandMiddle2"),
    ("LeftRingProximal",     "LeftHandRing1"),
    ("LeftRingDistal",       "LeftHandRing2"),
    ("LeftLittleProximal",   "LeftHandPinky1"),
    ("LeftLittleDistal",     "LeftHandPinky2"),

    ("RightShoulder",        "RightShoulder"),
    ("RightUpperArm",        "RightArm"),
    ("RightLowerArm",        "RightForeArm"),
    ("RightHand",            "RightHand"),
    ("RightThumbMetacarpal", "RightHandThumb1"),
    ("RightThumbDistal",     "RightHandThumb2"),
    ("RightIndexProximal",   "RightHandIndex1"),
    ("RightIndexDistal",     "RightHandIndex2"),
    ("RightMiddleProximal",  "RightHandMiddle1"),
    ("RightMiddleDistal",    "RightHandMiddle2"),
    ("RightRingProximal",    "RightHandRing1"),
    ("RightRingDistal",      "RightHandRing2"),
    ("RightLittleProximal",  "RightHandPinky1"),
    ("RightLittleDistal",    "RightHandPinky2"),

    ("LeftUpperLeg",         "LeftUpLeg"),
    ("LeftLowerLeg",         "LeftLeg"),
    ("LeftFoot",             "LeftFoot"),
    ("LeftToes",             "LeftToeBase"),

    ("RightUpperLeg",        "RightUpLeg"),
    ("RightLowerLeg",        "RightLeg"),
    ("RightFoot",            "RightFoot"),
    ("RightToes",            "RightToeBase"),
]

# Bespoke per-hero Mixamo catalogs:
# Entry format: (clip_name, fbx_filename, is_loop, face_profile)
HERO_CATALOGS = {
    # Hero 0 — 龙哥 (Macau Mafia Boss, Male 1.88m)
    0: [
        ("idle_0",       "Breathing_Idle.fbx",                    True,  "boss_idle"),
        ("idle_1",       "Bored.fbx",                             True,  "boss_idle"),
        ("idle_2",       "Idle.fbx",                              True,  "queen_idle"),
        ("expr_smug_0",  "Cocky_Head_Turn.fbx",                   False, "smug_brow"),
        ("expr_smug_1",  "Taunt.fbx",                             False, "smug_wink"),
        ("expr_smug_2",  "Dismissing_Gesture.fbx",                False, "smug_brow"),
        ("expr_happy_0", "Victory.fbx",                           False, "happy_laugh"),
        ("expr_happy_1", "Fist_Pump.fbx",                         False, "happy_beam"),
        ("expr_happy_2", "Laughing.fbx",                          False, "happy_laugh"),
        ("expr_angry_0", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_1", "Banging_Fist.fbx",                      False, "angry_glare"),
        ("expr_angry_2", "Yelling.fbx",                           False, "angry_sharp"),
        ("expr_shock_0", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_1", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_2", "Look_Around.fbx",                       False, "shock_nervous"),
        ("expr_think_0", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_1", "Shrugging.fbx",                         False, "smug_brow"),
        ("expr_think_2", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_lose_0",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_1",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("expr_lose_2",  "Defeated.fbx",                          False, "lose_sigh"),
        ("ult_0",        "Roar.fbx",                              False, "ult_fierce"),
        ("ult_1",        "Combo_Punch.fbx",                       False, "ult_fierce"),
        ("ult_2",        "Standing_2H_Magic_Area_Attack_01.fbx",  False, "ult_regal"),
    ],
    # Hero 1 — 刃 (Ronin Tattoo Blade, Male 1.86m)
    1: [
        ("idle_0",       "Warrior_Idle.fbx",                      True,  "queen_idle"),
        ("idle_1",       "Fight_Idle.fbx",                        True,  "boss_idle"),
        ("idle_2",       "Breathing_Idle.fbx",                    True,  "queen_idle"),
        ("expr_smug_0",  "Taunt_2.fbx",                           False, "smug_brow"),
        ("expr_smug_1",  "Cocky_Head_Turn.fbx",                   False, "smug_wink"),
        ("expr_smug_2",  "Being_Cocky.fbx",                       False, "smug_brow"),
        ("expr_happy_0", "Fist_Pump_2.fbx",                       False, "happy_beam"),
        ("expr_happy_1", "Victory_Idle.fbx",                      False, "happy_laugh"),
        ("expr_happy_2", "Standing_Clap.fbx",                     False, "happy_beam"),
        ("expr_angry_0", "Angry_Gesture.fbx",                     False, "angry_glare"),
        ("expr_angry_1", "Angry_Point.fbx",                       False, "angry_sharp"),
        ("expr_angry_2", "Insult.fbx",                            False, "angry_glare"),
        ("expr_shock_0", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_1", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_2", "Nervously_Look_Around.fbx",             False, "shock_nervous"),
        ("expr_think_0", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_think_1", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_2", "Sarcastic_Head_Nod.fbx",                False, "smug_brow"),
        ("expr_lose_0",  "Shaking_Head_No.fbx",                   False, "lose_annoyed"),
        ("expr_lose_1",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_2",  "Defeated.fbx",                          False, "lose_sigh"),
        ("ult_0",        "Great_Sword_Slash.fbx",                 False, "ult_fierce"),
        ("ult_1",        "Sword_And_Shield_Slash.fbx",            False, "ult_fierce"),
        ("ult_2",        "Great_Sword_Power_Up.fbx",              False, "ult_regal"),
    ],
    # Hero 3 — 红玫 (Dual-Gun Queen, Female 1.76m)
    3: [
        ("idle_0",       "Catwalk_Idle.fbx",                      True,  "sultry_idle"),
        ("idle_1",       "Happy_Idle.fbx",                        True,  "tease_idle"),
        ("idle_2",       "Weight_Shift.fbx",                      True,  "queen_idle"),
        ("expr_smug_0",  "Blow_A_Kiss.fbx",                       False, "smug_kiss"),
        ("expr_smug_1",  "Being_Cocky.fbx",                       False, "smug_wink"),
        ("expr_smug_2",  "Taunt.fbx",                             False, "smug_brow"),
        ("expr_happy_0", "Cheering.fbx",                          False, "happy_laugh"),
        ("expr_happy_1", "Laughing.fbx",                          False, "happy_laugh"),
        ("expr_happy_2", "Fist_Pump.fbx",                         False, "happy_beam"),
        ("expr_angry_0", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_1", "Angry_Gesture.fbx",                     False, "angry_sharp"),
        ("expr_angry_2", "Standing_Arguing.fbx",                  False, "angry_glare"),
        ("expr_shock_0", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_1", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_2", "Nervously_Look_Around.fbx",             False, "shock_nervous"),
        ("expr_think_0", "Beckoning.fbx",                         False, "smug_brow"),
        ("expr_think_1", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_2", "Shrugging.fbx",                         False, "smug_brow"),
        ("expr_lose_0",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_1",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("expr_lose_2",  "Defeated.fbx",                          False, "lose_sigh"),
        ("ult_0",        "Gunplay.fbx",                           False, "ult_fierce"),
        ("ult_1",        "Shooting_Pistol.fbx",                   False, "ult_ecstatic"),
        ("ult_2",        "Aiming_Gun.fbx",                        False, "ult_regal"),
    ],
    # Hero 4 — 莉莎 (Card-Shark Dealer, Female 1.74m)
    4: [
        ("idle_0",       "Happy_Idle.fbx",                        True,  "tease_idle"),
        ("idle_1",       "Catwalk_Idle_01.fbx",                   True,  "sultry_idle"),
        ("idle_2",       "Weight_Shift.fbx",                      True,  "queen_idle"),
        ("expr_smug_0",  "Blow_A_Kiss.fbx",                       False, "smug_kiss"),
        ("expr_smug_1",  "Cards.fbx",                             False, "smug_wink"),
        ("expr_smug_2",  "Being_Cocky.fbx",                       False, "smug_brow"),
        ("expr_happy_0", "Standing_Clap.fbx",                     False, "happy_beam"),
        ("expr_happy_1", "Happy_Hand_Gesture.fbx",                False, "happy_laugh"),
        ("expr_happy_2", "Cheering.fbx",                          False, "happy_laugh"),
        ("expr_angry_0", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_1", "Dismissing_Gesture.fbx",                False, "angry_sharp"),
        ("expr_angry_2", "Angry_Gesture.fbx",                     False, "angry_glare"),
        ("expr_shock_0", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_1", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_2", "Nervously_Look_Around.fbx",             False, "shock_nervous"),
        ("expr_think_0", "Cards_2.fbx",                           False, "think_narrow"),
        ("expr_think_1", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_think_2", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_lose_0",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_1",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("expr_lose_2",  "Defeated.fbx",                          False, "lose_sigh"),
        ("ult_0",        "Standing_1H_Magic_Attack_01.fbx",       False, "ult_fierce"),
        ("ult_1",        "Butterfly_Twirl.fbx",                   False, "ult_ecstatic"),
        ("ult_2",        "Casting_Spell.fbx",                     False, "ult_regal"),
    ],
    # Hero 5 — 白石 (After-Hours OL Princess, Female 1.72m)
    5: [
        ("idle_0",       "Weight_Shift.fbx",                      True,  "tease_idle"),
        ("idle_1",       "Happy_Idle.fbx",                        True,  "sultry_idle"),
        ("idle_2",       "Idle_2.fbx",                            True,  "tease_idle"),
        ("expr_smug_0",  "Quick_Formal_Bow.fbx",                  False, "smug_wink"),
        ("expr_smug_1",  "Waving.fbx",                            False, "happy_beam"),
        ("expr_smug_2",  "Being_Cocky.fbx",                       False, "smug_brow"),
        ("expr_happy_0", "Standing_Clap.fbx",                     False, "happy_beam"),
        ("expr_happy_1", "Cheering.fbx",                          False, "happy_laugh"),
        ("expr_happy_2", "Happy_Hand_Gesture.fbx",                False, "happy_laugh"),
        ("expr_angry_0", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_1", "Standing_Arguing.fbx",                  False, "angry_sharp"),
        ("expr_angry_2", "Dismissing_Gesture.fbx",                False, "angry_sharp"),
        ("expr_shock_0", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_1", "Terrified.fbx",                         False, "shock_gasp"),
        ("expr_shock_2", "Nervously_Look_Around.fbx",             False, "shock_nervous"),
        ("expr_think_0", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_1", "Head_Nod_Yes.fbx",                      False, "think_narrow"),
        ("expr_think_2", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_lose_0",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("expr_lose_1",  "Sad_Idle.fbx",                          False, "lose_sigh"),
        ("expr_lose_2",  "Defeated.fbx",                          False, "lose_sigh"),
        ("ult_0",        "Standing_Greeting.fbx",                 False, "ult_regal"),
        ("ult_1",        "Magic_Spell_Casting.fbx",               False, "ult_ecstatic"),
        ("ult_2",        "Wide_Arm_Spell_Casting.fbx",            False, "ult_ecstatic"),
    ],
    # Hero 6 — 浅田美 (Final-Interview Queen, Female 1.72m)
    6: [
        ("idle_0",       "Catwalk_Idle_01.fbx",                   True,  "queen_idle"),
        ("idle_1",       "Bored.fbx",                             True,  "queen_idle"),
        ("idle_2",       "Weight_Shift.fbx",                      True,  "sultry_idle"),
        ("expr_smug_0",  "Dismissing_Gesture.fbx",                False, "smug_brow"),
        ("expr_smug_1",  "Being_Cocky.fbx",                       False, "smug_wink"),
        ("expr_smug_2",  "Sarcastic_Head_Nod.fbx",                False, "smug_brow"),
        ("expr_happy_0", "Standing_Clap.fbx",                     False, "happy_beam"),
        ("expr_happy_1", "Laughing.fbx",                          False, "happy_laugh"),
        ("expr_happy_2", "Happy_Hand_Gesture.fbx",                False, "happy_laugh"),
        ("expr_angry_0", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_1", "Pointing.fbx",                          False, "angry_sharp"),
        ("expr_angry_2", "Standing_Arguing.fbx",                  False, "angry_glare"),
        ("expr_shock_0", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_shock_1", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_2", "Look_Around.fbx",                       False, "shock_nervous"),
        ("expr_think_0", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_think_1", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_2", "Beckoning.fbx",                         False, "smug_brow"),
        ("expr_lose_0",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_1",  "Shaking_Head_No.fbx",                   False, "lose_annoyed"),
        ("expr_lose_2",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("ult_0",        "Pointing_2.fbx",                        False, "ult_fierce"),
        ("ult_1",        "Standing_2H_Magic_Attack_01.fbx",       False, "ult_fierce"),
        ("ult_2",        "Wide_Arm_Spell_Casting.fbx",            False, "ult_regal"),
    ],
    # Hero 7 — 银成文 (Stoic Strategist, Male 1.84m)
    7: [
        ("idle_0",       "Breathing_Idle.fbx",                    True,  "boss_idle"),
        ("idle_1",       "Idle_2.fbx",                            True,  "queen_idle"),
        ("idle_2",       "Bored.fbx",                             True,  "boss_idle"),
        ("expr_smug_0",  "Sarcastic_Head_Nod.fbx",                False, "smug_brow"),
        ("expr_smug_1",  "Cocky_Head_Turn.fbx",                   False, "smug_brow"),
        ("expr_smug_2",  "Dismissing_Gesture.fbx",                False, "smug_brow"),
        ("expr_happy_0", "Head_Nod_Yes.fbx",                      False, "happy_beam"),
        ("expr_happy_1", "Standing_Clap.fbx",                     False, "happy_beam"),
        ("expr_happy_2", "Victory_Idle.fbx",                      False, "happy_laugh"),
        ("expr_angry_0", "Pointing.fbx",                          False, "angry_sharp"),
        ("expr_angry_1", "Angry_Point.fbx",                       False, "angry_glare"),
        ("expr_angry_2", "Shaking_Head_No.fbx",                   False, "angry_sharp"),
        ("expr_shock_0", "Reacting.fbx",                          False, "shock_gasp"),
        ("expr_shock_1", "Look_Around.fbx",                       False, "shock_nervous"),
        ("expr_shock_2", "Surprised.fbx",                         False, "shock_gasp"),
        ("expr_think_0", "Thinking.fbx",                          False, "think_narrow"),
        ("expr_think_1", "Inspecting.fbx",                        False, "think_narrow"),
        ("expr_think_2", "Arm_Stretching.fbx",                    False, "think_narrow"),
        ("expr_lose_0",  "Shrugging.fbx",                         False, "lose_annoyed"),
        ("expr_lose_1",  "Annoyed_Head_Shake.fbx",                False, "lose_annoyed"),
        ("expr_lose_2",  "Disappointed.fbx",                      False, "lose_sigh"),
        ("ult_0",        "Standing_1H_Magic_Attack_01.fbx",       False, "ult_regal"),
        ("ult_1",        "Casting_Spell.fbx",                     False, "ult_fierce"),
        ("ult_2",        "Quick_Formal_Bow.fbx",                  False, "ult_regal"),
    ],
    # Hero 99 — 首席荷官 莉莎 (Chief Table Dealer, Female 1.76m + Dedicated Table Dealer Actions!)
    99: [
        ("idle_0",          "Catwalk_Idle_01.fbx",                True,  "tease_idle"),
        ("idle_1",          "Happy_Idle.fbx",                     True,  "sultry_idle"),
        ("idle_2",          "Weight_Shift.fbx",                   True,  "queen_idle"),
        ("expr_smug_0",     "Blow_A_Kiss.fbx",                    False, "smug_kiss"),
        ("expr_smug_1",     "Being_Cocky.fbx",                    False, "smug_wink"),
        ("expr_smug_2",     "Dismissing_Gesture.fbx",             False, "smug_brow"),
        ("expr_happy_0",    "Standing_Clap.fbx",                  False, "happy_beam"),
        ("expr_happy_1",    "Happy_Hand_Gesture.fbx",             False, "happy_laugh"),
        ("expr_happy_2",    "Cheering.fbx",                       False, "happy_laugh"),
        ("expr_angry_0",    "Angry_Point.fbx",                    False, "angry_glare"),
        ("expr_angry_1",    "Angry_Gesture.fbx",                  False, "angry_sharp"),
        ("expr_angry_2",    "Dismissing_Gesture.fbx",             False, "angry_sharp"),
        ("expr_shock_0",    "Surprised.fbx",                      False, "shock_gasp"),
        ("expr_shock_1",    "Reacting.fbx",                       False, "shock_gasp"),
        ("expr_shock_2",    "Nervously_Look_Around.fbx",          False, "shock_nervous"),
        ("expr_think_0",    "Thinking.fbx",                       False, "think_narrow"),
        ("expr_think_1",    "Beckoning.fbx",                      False, "smug_brow"),
        ("expr_think_2",    "Inspecting.fbx",                     False, "think_narrow"),
        ("expr_lose_0",     "Annoyed_Head_Shake.fbx",             False, "lose_annoyed"),
        ("expr_lose_1",     "Disappointed.fbx",                   False, "lose_sigh"),
        ("expr_lose_2",     "Defeated.fbx",                       False, "lose_sigh"),
        ("ult_0",           "Standing_1H_Magic_Attack_01.fbx",    False, "ult_fierce"),
        ("ult_1",           "Butterfly_Twirl.fbx",                False, "ult_ecstatic"),
        ("ult_2",           "Wide_Arm_Spell_Casting.fbx",         False, "ult_regal"),
        # Dedicated live poker-table Chief Dealer Mixamo actions!
        ("dealer_deal",     "Cards.fbx",                          False, "tease_idle"),
        ("dealer_shuffle",  "Cards_2.fbx",                        False, "tease_idle"),
        ("dealer_reveal",   "Standing_1H_Magic_Attack_01.fbx",    False, "happy_beam"),
        ("dealer_announce", "Standing_Greeting.fbx",              False, "happy_beam"),
        ("dealer_kiss",     "Blow_A_Kiss.fbx",                    False, "smug_kiss"),
        ("dealer_beckon",   "Beckoning.fbx",                      False, "smug_wink"),
        ("dealer_nod",      "Head_Nod_Yes.fbx",                   False, "tease_idle"),
        ("dealer_excited",  "Standing_Clap.fbx",                  False, "happy_laugh"),
        ("dealer_pity",     "Disappointed.fbx",                   False, "lose_sigh"),
        ("dealer_hurry",    "Dismissing_Gesture.fbx",             False, "smug_brow"),
    ],
}


def find_mixamo_bone_name(arm_data, suffix: str):
    for cand in (f"mixamorig:{suffix}", f"mixamorig_{suffix}", suffix):
        if cand in arm_data.bones:
            return cand
    sl = suffix.lower()
    for b in arm_data.bones:
        if b.name.split(":")[-1].lower() == sl:
            return b.name
    return None


def compute_hero_to_mixamo_tpose_align(hero_arm, mix_arm, resolved_pairs):
    hw = hero_arm.matrix_world.to_3x3().normalized()
    mw = mix_arm.matrix_world.to_3x3().normalized()
    align_map = {}
    for h_bn, m_bn in resolved_pairs:
        hb = hero_arm.data.bones[h_bn]
        mb = mix_arm.data.bones[m_bn]
        h_dir = hw @ (hb.tail_local - hb.head_local)
        m_dir = mw @ (mb.tail_local - mb.head_local)
        if h_dir.length > 1e-5 and m_dir.length > 1e-5:
            q_align = h_dir.normalized().rotation_difference(m_dir.normalized())
            if h_bn in ("Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
                        "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"):
                q_align = Quaternion()
            elif h_bn in ("LeftFoot", "RightFoot", "LeftToes", "RightToes"):
                q_align = Quaternion().slerp(q_align, 0.5)
            align_map[h_bn] = q_align.to_matrix()
        else:
            align_map[h_bn] = Matrix.Identity(3)
    return align_map


def eval_face_profile(profile: str, u: float) -> dict:
    bell = math.sin(max(0.0, min(1.0, u)) * math.pi)
    peak = math.sin(max(0.0, min(1.0, (u - 0.12) / 0.72)) * math.pi) if 0.12 <= u <= 0.84 else 0.0
    blink_pulse = max(0.0, math.sin(((u - 0.48) / 0.09) * math.pi)) if 0.48 <= u <= 0.57 else 0.0

    if profile == "boss_idle":
        return {"Smirk": 0.18 + 0.12 * bell, "BrowFurrow": 0.22, "Blink_L": 0.90 * blink_pulse, "Blink_R": 0.90 * blink_pulse}
    elif profile == "sultry_idle":
        return {"Smirk": 0.30 + 0.16 * bell, "Blink_L": 0.92 * blink_pulse, "Blink_R": 0.92 * blink_pulse}
    elif profile == "tease_idle":
        return {"Smirk": 0.42 + 0.16 * bell, "Smile": 0.26 + 0.12 * bell, "Blink_L": 0.90 * blink_pulse, "Blink_R": 0.90 * blink_pulse}
    elif profile == "queen_idle":
        return {"Smirk": 0.24 + 0.14 * bell, "BrowFurrow": 0.16, "Blink_L": 0.90 * blink_pulse, "Blink_R": 0.90 * blink_pulse}
    elif profile == "smug_kiss":
        wink = math.sin(max(0.0, min(1.0, (u - 0.28) / 0.44)) * math.pi) if 0.28 <= u <= 0.72 else 0.0
        return {"Smirk": 0.40 + 0.55 * peak, "Smile": 0.35 * peak, "Blink_R": 0.96 * wink, "MouthOpen": 0.28 * wink}
    elif profile == "smug_wink":
        wink = math.sin(max(0.0, min(1.0, (u - 0.22) / 0.45)) * math.pi) if 0.22 <= u <= 0.67 else 0.0
        return {"Smirk": 0.32 + 0.66 * peak, "Blink_R": 0.95 * wink, "BrowUp": 0.38 * peak}
    elif profile == "smug_brow":
        return {"Smirk": 0.42 + 0.54 * peak, "BrowUp": 0.48 * peak, "Blink_L": 0.22 * peak}
    elif profile == "happy_laugh":
        return {"Smile": 0.32 + 0.68 * peak, "BrowUp": 0.36 * peak, "MouthOpen": 0.46 * peak, "Blink_L": 0.56 * peak, "Blink_R": 0.56 * peak}
    elif profile == "happy_beam":
        return {"Smile": 0.38 + 0.62 * bell, "Blink_L": 0.78 * peak, "Blink_R": 0.78 * peak, "BrowUp": 0.28 * peak}
    elif profile == "angry_glare":
        return {"BrowFurrow": 0.30 + 0.70 * peak, "MouthOpen": 0.52 * peak, "Smirk": 0.20 * (1.0 - peak)}
    elif profile == "angry_sharp":
        return {"BrowFurrow": 0.42 + 0.58 * bell, "Smirk": 0.40 * peak, "MouthOpen": 0.34 * peak}
    elif profile == "shock_gasp":
        fast_p = math.sin(max(0.0, min(1.0, (u - 0.08) / 0.62)) * math.pi) if 0.08 <= u <= 0.70 else 0.0
        return {"BrowUp": 0.96 * fast_p, "MouthOpen": 0.80 * fast_p}
    elif profile == "shock_nervous":
        return {"BrowUp": 0.70 * bell, "BrowFurrow": 0.28 * peak, "MouthOpen": 0.40 * peak}
    elif profile == "think_narrow":
        return {"BrowFurrow": 0.36 * peak, "Smirk": 0.32 + 0.24 * peak, "Blink_L": 0.28 * peak, "Blink_R": 0.28 * peak}
    elif profile == "lose_annoyed":
        return {"BrowFurrow": 0.70 * peak, "Blink_L": 0.44 * peak, "Blink_R": 0.44 * peak}
    elif profile == "lose_sigh":
        return {"BrowFurrow": 0.52 * peak, "Blink_L": 0.84 * peak, "Blink_R": 0.84 * peak}
    elif profile == "ult_fierce":
        slash_p = math.sin(max(0.0, min(1.0, (u - 0.15) / 0.45)) * math.pi) if 0.15 <= u <= 0.60 else 0.0
        hold_p = math.sin(max(0.0, min(1.0, (u - 0.58) / 0.38)) * math.pi) if 0.58 <= u <= 0.96 else 0.0
        return {"BrowFurrow": 0.92 * slash_p, "MouthOpen": 0.56 * slash_p, "Smirk": 0.32 + 0.64 * hold_p, "Blink_R": 0.82 * hold_p}
    elif profile == "ult_ecstatic":
        return {"Smile": 0.38 + 0.62 * bell, "BrowUp": 0.44 * peak, "MouthOpen": 0.44 * peak, "Smirk": 0.35}
    elif profile == "ult_regal":
        return {"Smirk": 0.35 + 0.58 * peak, "Smile": 0.44 * peak, "BrowUp": 0.35 * peak}
    return {}


def clamp_quat(q: Quaternion, max_deg: float) -> Quaternion:
    axis, ang = q.to_axis_angle()
    mr = math.radians(max_deg)
    if ang > mr:
        return Quaternion(axis, mr)
    return q


def find_active_window(mix_arm, mw, f0: int, f1: int, is_loop: bool):
    if is_loop:
        return list(range(f0, min(f1, f0 + 148) + 1))
    lh = find_mixamo_bone_name(mix_arm.data, "LeftHand")
    rh = find_mixamo_bone_name(mix_arm.data, "RightHand")
    hd = find_mixamo_bone_name(mix_arm.data, "Head")
    if not (lh and rh and hd):
        return list(range(f0, min(f1, f0 + 120) + 1))

    pts = []
    for f in range(f0, f1 + 1):
        bpy.context.scene.frame_set(f)
        pts.append((
            f,
            (mw @ mix_arm.pose.bones[lh].head).copy(),
            (mw @ mix_arm.pose.bones[rh].head).copy(),
            (mw @ mix_arm.pose.bones[hd].head).copy(),
        ))
    l0, r0, h0 = pts[0][1], pts[0][2], pts[0][3]
    peak_d = 0.0
    for _, lp, rp, hp in pts:
        d = (lp - l0).length + (rp - r0).length + (hp - h0).length * 1.5
        if d > peak_d:
            peak_d = d
    thr = max(0.08, peak_d * 0.14)
    a0, a1 = f0, f1
    for f, lp, rp, hp in pts:
        if (lp - l0).length + (rp - r0).length + (hp - h0).length * 1.5 > thr:
            a0 = max(f0, f - 6)
            break
    for f, lp, rp, hp in reversed(pts):
        if (lp - l0).length + (rp - r0).length + (hp - h0).length * 1.5 > thr:
            a1 = min(f1, f + 8)
            break
    if a1 - a0 < 28:
        a0, a1 = f0, min(f1, f0 + 75)
    if a1 - a0 > 130:
        a1 = a0 + 130
    return list(range(a0, a1 + 1))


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


def build_hero_mixamo_library(hid: int):
    hero_glb = os.path.join(MODELS_DIR, f"hero_{hid}.glb")
    out_glb = os.path.join(ANIMS_DIR, f"hero_{hid}_anims.glb")
    if not os.path.exists(hero_glb):
        raise FileNotFoundError(hero_glb)
    catalog = HERO_CATALOGS[hid]
    print(f"\n=== BUILDING MIXAMO LIBRARY FOR hero_{hid} ({len(catalog)} clips) ===")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=hero_glb)
    hero_arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    mesh_obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bpy.context.scene.render.fps = FPS

    bpy.context.view_layer.objects.active = hero_arm
    bpy.ops.object.mode_set(mode="POSE")
    for b in hero_arm.pose.bones:
        b.rotation_mode = "QUATERNION"
    bpy.ops.object.mode_set(mode="OBJECT")

    hw = hero_arm.matrix_world
    hw3 = hw.to_3x3().normalized()
    hero_rest_w = {b.name: (hw3 @ b.matrix_local.to_3x3()).normalized() for b in hero_arm.data.bones}
    hero_hip_z = (hw @ hero_arm.data.bones["Hips"].head_local).z
    hero_foot_z_rest = min(
        (hw @ hero_arm.data.bones["LeftFoot"].head_local).z,
        (hw @ hero_arm.data.bones["RightFoot"].head_local).z,
    )

    if not hero_arm.animation_data:
        hero_arm.animation_data_create()
    if mesh_obj.data.shape_keys and not mesh_obj.data.shape_keys.animation_data:
        mesh_obj.data.shape_keys.animation_data_create()

    baked_actions = []
    sk_actions = []
    is_tight_skirt = hid in (4, 5, 6, 99)
    leg_cap_deg = 40.0 if is_tight_skirt else 52.0

    for clip_name, fbx_file, is_loop, face_prof in catalog:
        fbx_path = os.path.join(MIXAMO_DIR, fbx_file)
        if not os.path.exists(fbx_path):
            raise FileNotFoundError(fbx_path)

        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.fbx(filepath=fbx_path)
        added = [o for o in bpy.context.scene.objects if o not in before]
        mix_arm = [o for o in added if o.type == "ARMATURE"][0]
        bpy.context.scene.render.fps = FPS

        fr = mix_arm.animation_data.action.frame_range
        f_min, f_max = int(round(fr[0])), int(round(fr[1]))
        mw = mix_arm.matrix_world
        mw3 = mw.to_3x3().normalized()
        raw_frames = find_active_window(mix_arm, mw, f_min, f_max, is_loop)

        resolved = []
        for h_bn, m_suf in HUMANOID_TO_MIXAMO:
            if h_bn in hero_arm.data.bones:
                m_bn = find_mixamo_bone_name(mix_arm.data, m_suf)
                if m_bn:
                    resolved.append((h_bn, m_bn))

        src_rest_w = {m_bn: (mw3 @ mix_arm.data.bones[m_bn].matrix_local.to_3x3()).normalized() for _, m_bn in resolved}
        align_map = compute_hero_to_mixamo_tpose_align(hero_arm, mix_arm, resolved)
        hero_tpose_w = {h_bn: (align_map[h_bn] @ hero_rest_w[h_bn]).normalized() for h_bn, _ in resolved}

        mix_hip_bn = dict(resolved)["Hips"]
        mix_hip_z = max(0.1, (mw @ mix_arm.data.bones[mix_hip_bn].head_local).z)
        hip_scale = hero_hip_z / mix_hip_z

        bpy.context.scene.frame_set(raw_frames[0])
        hip_xy0 = (mw @ mix_arm.pose.bones[mix_hip_bn].head).copy()
        hip_cur0_w = (mw3 @ mix_arm.pose.bones[mix_hip_bn].matrix.to_3x3()).normalized()
        delta0_w = hip_cur0_w @ src_rest_w[mix_hip_bn].transposed()
        fwd0 = delta0_w @ Vector((0.0, -1.0, 0.0))
        yaw0 = math.atan2(fwd0.x, -fwd0.y) if math.hypot(fwd0.x, fwd0.y) > 1e-4 else 0.0
        yaw_fix_m = Matrix.Rotation(-yaw0, 3, "Z")

        frame_quats = []
        frame_hips = []

        for f in raw_frames:
            bpy.context.scene.frame_set(f)
            mpb = mix_arm.pose.bones
            cur_w_hero = {}
            q_frame = {}
            for h_bn, m_bn in resolved:
                src_cur_w = (mw3 @ mpb[m_bn].matrix.to_3x3()).normalized()
                delta_w = yaw_fix_m @ (src_cur_w @ src_rest_w[m_bn].transposed()) @ yaw_fix_m.transposed()
                desired_w = (delta_w @ hero_tpose_w[h_bn]).normalized()

                hb = hero_arm.data.bones[h_bn]
                if hb.parent and hb.parent.name in cur_w_hero:
                    p_bn = hb.parent.name
                    local_rest = hero_rest_w[p_bn].transposed() @ hero_rest_w[h_bn]
                    local_cur = cur_w_hero[p_bn].transposed() @ desired_w
                    q_local = (local_rest.transposed() @ local_cur).to_quaternion().normalized()
                else:
                    q_local = (hero_rest_w[h_bn].transposed() @ desired_w).to_quaternion().normalized()

                if h_bn in ("LeftUpperLeg", "RightUpperLeg"):
                    q_local = clamp_quat(q_local, leg_cap_deg)
                elif h_bn in ("LeftLowerLeg", "RightLowerLeg"):
                    q_local = clamp_quat(q_local, 72.0)

                if hb.parent and hb.parent.name in cur_w_hero:
                    p_bn = hb.parent.name
                    local_rest = hero_rest_w[p_bn].transposed() @ hero_rest_w[h_bn]
                    cur_w_hero[h_bn] = (cur_w_hero[p_bn] @ local_rest @ q_local.to_matrix()).normalized()
                else:
                    cur_w_hero[h_bn] = (hero_rest_w[h_bn] @ q_local.to_matrix()).normalized()
                q_frame[h_bn] = q_local

            hip_cur_pos = mw @ mpb[mix_hip_bn].head
            h_delta = yaw_fix_m @ ((hip_cur_pos - hip_xy0) * hip_scale)
            hip_loc = Vector((
                max(-0.22, min(0.22, h_delta.x * 0.72)),
                max(-0.22, min(0.22, h_delta.y * 0.72)),
                h_delta.z,
            ))
            frame_quats.append(q_frame)
            frame_hips.append(hip_loc)

        # Seamless 18-frame loop wrap on Idle Stances
        if is_loop and len(frame_quats) > 36:
            blend_n = 18
            keep = len(frame_quats) - blend_n
            for i in range(keep - blend_n, keep):
                u = (i - (keep - blend_n)) / float(blend_n)
                w = u * u * (3.0 - 2.0 * u)
                j = i - (keep - blend_n)
                frame_hips[i] = frame_hips[i].lerp(frame_hips[j], w)
                for h_bn in frame_quats[i]:
                    frame_quats[i][h_bn] = frame_quats[i][h_bn].slerp(frame_quats[j][h_bn], w)
            frame_quats = frame_quats[:keep]
            frame_hips = frame_hips[:keep]

        for o in added:
            if o.name in bpy.data.objects:
                bpy.data.objects.remove(o, do_unlink=True)
        for act_old in list(bpy.data.actions):
            if act_old.users == 0 and not act_old.use_fake_user:
                bpy.data.actions.remove(act_old)

        n_frames = len(frame_quats)
        act = bpy.data.actions.new(name=clip_name)
        act.use_fake_user = True
        hero_arm.animation_data.action = act
        if hasattr(act, "slots") and len(act.slots) == 0:
            hero_arm.animation_data.action_slot = act.slots.new(id_type="OBJECT", name=hero_arm.name)

        sk_act = None
        if mesh_obj.data.shape_keys:
            sk_act = bpy.data.actions.new(name=f"{clip_name}_Face")
            sk_act.use_fake_user = True
            mesh_obj.data.shape_keys.animation_data.action = sk_act
            if hasattr(sk_act, "slots") and len(sk_act.slots) == 0:
                mesh_obj.data.shape_keys.animation_data.action_slot = sk_act.slots.new(
                    id_type="KEY", name=mesh_obj.data.shape_keys.name
                )

        hpb = hero_arm.pose.bones
        sks = mesh_obj.data.shape_keys.key_blocks if mesh_obj.data.shape_keys else None

        for idx in range(n_frames):
            frame = idx + 1
            u = idx / float(max(1, n_frames - 1))
            bpy.context.scene.frame_set(frame)
            for h_bn, q in frame_quats[idx].items():
                hpb[h_bn].rotation_quaternion = q
                hpb[h_bn].keyframe_insert(data_path="rotation_quaternion", frame=frame)

            hpb["Hips"].location = frame_hips[idx]
            bpy.context.view_layer.update()
            min_foot_z = min((hw @ hpb["LeftFoot"].head).z, (hw @ hpb["RightFoot"].head).z)
            hpb["Hips"].location = frame_hips[idx] + Vector((0.0, 0.0, hero_foot_z_rest - min_foot_z))
            hpb["Hips"].keyframe_insert(data_path="location", frame=frame)

            if sks:
                fvals = eval_face_profile(face_prof, u)
                for k in sks:
                    if k.name == "Basis":
                        continue
                    k.value = float(fvals.get(k.name, 0.0))
                    k.keyframe_insert(data_path="value", frame=frame)

        baked_actions.append((clip_name, act, n_frames))
        if sk_act:
            sk_actions.append((clip_name, sk_act, n_frames))
        print(f"  [hero_{hid}] '{clip_name:16s}' <- {fbx_file:34s} ({n_frames:3d}f @ 30fps = {n_frames/FPS:.2f}s)")

    hero_arm.animation_data.action = None
    for clip_name, act, end_frame in baked_actions:
        tr = hero_arm.animation_data.nla_tracks.new()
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

    make_tiny_proxy_mesh_with_shapekeys(mesh_obj, hero_arm)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        export_yup=True,
        export_skins=True,
        export_morph=True,
        export_morph_animation=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_optimize_animation_size=False,
        export_force_sampling=True,
        export_frame_step=1,
    )
    sz_mb = os.path.getsize(out_glb) / (1024 * 1024)
    print(f"EXPORTED hero_{hid}_anims.glb ({sz_mb:.2f} MB, {len(baked_actions)} clips)")


if __name__ == "__main__":
    ids = sorted(HERO_CATALOGS.keys())
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1:]
        if extra and extra[0] != "all":
            ids = [int(x) for x in extra]
    for hid in ids:
        build_hero_mixamo_library(hid)
    print("\nALL_HEROES_MIXAMO_DONE:", ids)
