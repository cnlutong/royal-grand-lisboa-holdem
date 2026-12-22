"""
Royal Grand Lisboa Hold'em — AAA High-Precision 3D Character Remodel Pipeline (V5)
Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/build-studio-heroes.py

V5 High-Craft Character Design Overhaul (No Low-Poly Compromises):
  - Ultra-fine Voxel Remesh (0.0048m) + smooth anatomical sculpting (~20k-32k tris/hero):
      * Commanding heroic male proportions (7.5-head, broad V-taper shoulders, chiseled jaw,
        sculpted pectorals/abs, sharp hunter eyes, swagger props & Irezumi tattoos).
      * Alluring hourglass female proportions (graceful slender neck & collarbones, natural
        sculpted teardrop bust, cinched waist, curvy hips, toned slender legs, sheer lace-top
        stockings, couture cutouts/slits, sultry cat-eye makeup & glossy lips).
  - 2048x2048 Studio Anime Face Textures + 1024x1024 Seamless Body Skin Textures (clavicle &
    bust shading, male abs/pectoral shading, Hero 1 full crimson-black Irezumi Yakuza tattoo,
    anti-aliased lace-top thigh-high stockings & garter straps — ZERO jagged poly borders!).
  - Dense 28-36 lock 14-segment silky gradient-textured anime hair canopies.
  - Bespoke signature props:
      0 龙哥: Draped Boss Overcoat + Gold Cuban Chain + Dragon Pin + Watch + Glowing Cigar
      1 刃  : Full Irezumi Tattoo + Open Storm-Wave Haori + Crimson Obi + Curved Katana
      2 蝶姐: Keyhole-Cutout Brocade Qipao + Side-Slit + Silk Shawl + Gilded Butterfly Fan
      3 红玫: Laced Leather Bustier + Scarlet Bolero + High-Low Ruffle Skirt + Dual Gold Pistols
      4 莉莎: Sweetheart Satin Casino Corset + Tuxedo Collar/Bowtie/Cuffs + Royal Flush Fan
      99 首席荷官: Plunging Sweetheart Velvet & Liquid-Gold Mermaid Gown + Diamond Choker + Empress Tiara
"""

import bpy
import bmesh
import math
import os
import numpy as np
from mathutils import Vector, Matrix, Euler

PROJECT_ROOT = "/Users/tong/Documents/Projects/dp"
OUT_MODELS_DIR = os.path.join(PROJECT_ROOT, "client-godot", "assets", "models")
PREVIEW_DIR = "/Users/tong/.gemini/antigravity/brain/5c110def-2482-4c5b-9d9f-a11c627f4b72/scratch/studio_previews_v5"
os.makedirs(OUT_MODELS_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def hex_to_linear(hex_str: str):
    h = hex_str.lstrip("#")
    r, g, b = int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_lin(r), to_lin(g), to_lin(b), 1.0)


def hex_to_srgb(hex_str: str):
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)


def make_mat(name: str, color_hex: str, roughness=0.64, metallic=0.0,
             emission_hex=None, emission_strength=0.0, sheen=0.0, coat=0.0,
             image_tex=None, roughness_tex=None, normal_tex=None, normal_strength=0.55, spec=0.30):
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if image_tex is not None:
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = image_tex
        tex_node.interpolation = "Linear"
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = hex_to_linear(color_hex)
    if roughness_tex is not None:
        r_node = nt.nodes.new("ShaderNodeTexImage")
        r_node.image = roughness_tex
        r_node.interpolation = "Linear"
        try:
            roughness_tex.colorspace_settings.name = "Non-Color"
        except Exception:
            pass
        nt.links.new(r_node.outputs["Color"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = roughness
    if normal_tex is not None:
        n_node = nt.nodes.new("ShaderNodeTexImage")
        n_node.image = normal_tex
        n_node.interpolation = "Linear"
        try:
            normal_tex.colorspace_settings.name = "Non-Color"
        except Exception:
            pass
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(n_node.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = spec
    if "Sheen Weight" in bsdf.inputs and sheen > 0.0:
        bsdf.inputs["Sheen Weight"].default_value = sheen
    if "Coat Weight" in bsdf.inputs and coat > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(obj):
    if obj.type == "MESH" and obj.data and len(obj.data.polygons) > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        obj.data.update()


def assign_mat(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a))) if abs(b - a) > 1e-6 else (1.0 if x >= b else 0.0)
    return t * t * (3.0 - 2.0 * t)


# ─────────────────────────────────────────────────────────────────────────────
# 1. AAA 2048x2048 Anime Face Albedo + 1024x1024 Roughness & Normal Maps (V6!)
# ─────────────────────────────────────────────────────────────────────────────

def paint_anime_face_texture(name: str, skin_hex: str, iris_hex: str,
                             brow_hex: str, lip_hex: str, is_f: bool,
                             fierce=False, sultry=False, scar=False, mole=False,
                             smirk=False, stubble=False, iris_accent_hex="#FFE082"):
    """
    V6 AAA Studio Face Map Suite:
      - 2048x2048 Albedo: radial gemstone iris spokes, multi-catchlight wet eyes,
        individual curved lash spikes, warm tear-duct & lower-lid aegyosal glow,
        feathered multi-stroke eyebrows, smoky eyeshadow, soft subsurface cheek/nose
        gradients, plush gradient glossy lips & character scars/moles/stubble.
      - 1024x1024 Roughness: crystal-wet eyes (0.06), wet glossy lips (0.14),
        satin nose/cheeks (0.46), velvet skin (0.68), matte ink lashes/brows (0.84).
      - 1024x1024 Tangent Normal: crisp eyelid creases, lip contour, nose bridge & scar groove!
    Returns (albedo_img, rough_img, normal_img).
    """
    W, H = 2048, 2048
    sr, sg, sb = hex_to_srgb(skin_hex)
    ir, ig, ib = hex_to_srgb(iris_hex)
    iar, iag, iab = hex_to_srgb(iris_accent_hex)
    br, bg, bb = hex_to_srgb(brow_hex)
    lr, lg, lb = hex_to_srgb(lip_hex)

    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    ASP = 1.40

    img = np.zeros((H, W, 4), dtype=np.float32)
    img[..., 0] = sr
    img[..., 1] = sg
    img[..., 2] = sb
    img[..., 3] = 1.0

    # Roughness & analytic micro-heightfield (computed at 2048 then cleanly downsampled 2x to 1024!)
    rough = np.full((H, W), 0.68, dtype=np.float32)
    height = np.zeros((H, W), dtype=np.float32)

    def blend(mask, r, g, b, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + r * a
        img[..., 1] = img[..., 1] * (1.0 - a) + g * a
        img[..., 2] = img[..., 2] * (1.0 - a) + b * a

    def set_rough(mask, target_r, strength=1.0):
        a = np.clip(mask, 0.0, 1.0) * strength
        rough[:] = rough * (1.0 - a) + target_r * a

    # ── 1. Warm Subsurface Facial Depth, Temple & Jaw Contour ──
    # Soft hairline cast shadow on upper forehead
    blend(np.clip((v - 0.69) / 0.28, 0.0, 1.0) ** 1.6, sr * 0.85, sg * 0.77, sb * 0.76, 0.34)
    # Soft warm-cool under-chin & jawline contour (defines V-line / chiseled jaw!)
    blend(np.clip((0.15 - v) / 0.15, 0.0, 1.0) ** 1.35, sr * 0.80, sg * 0.71, sb * 0.72, 0.42)
    # Subtle temple/side-of-face 3D roundness shading
    side_sh = np.clip((np.abs(u - 0.5) - 0.25) / 0.24, 0.0, 1.0) ** 1.5
    blend(side_sh, sr * 0.88, sg * 0.80, sb * 0.80, 0.30)

    # Masculine stubble / 5-o'clock Godfather jaw contour (0 龙哥)
    if stubble:
        stub_u = (u - 0.5) / 0.22
        stub_v = (v - 0.185) / (0.095 * ASP)
        stub_zone = np.clip(1.0 - np.sqrt(stub_u ** 2 + stub_v ** 2), 0.0, 1.0) ** 1.4
        # Fine pore/stubble micro-grain
        grain = 0.5 + 0.5 * np.sin(u * 420.0 + np.cos(v * 380.0)) * np.cos(v * 460.0)
        blend(stub_zone * (0.45 + 0.55 * grain), sr * 0.62, sg * 0.58, sb * 0.60, 0.20)
        set_rough(stub_zone, 0.78, 0.5)

    # Cheekbones: luminous rose-peach gradient blush (female) vs chiseled hollow contour (male)
    for sx in (-1.0, 1.0):
        cx = 0.5 + sx * (0.145 if is_f else 0.172)
        cy = 0.352 if is_f else 0.338
        if is_f:
            # Outer soft peach-rose blush wash
            d = np.sqrt(((u - cx) / 0.088) ** 2 + ((v - cy) / (0.048 * ASP)) ** 2)
            blend(np.clip(1.0 - d, 0.0, 1.0) ** 1.65, min(1.0, sr * 1.03), sg * 0.58, sb * 0.62, 0.48 if sultry else 0.42)
            # Subtle warm anime highlighter ribbon on high cheekbone
            hd = np.sqrt(((u - (cx + sx * 0.014)) / 0.022) ** 2 + ((v - (cy + 0.016)) / (0.009 * ASP)) ** 2)
            hl_m = np.clip(1.0 - hd, 0.0, 1.0) ** 2.0
            blend(hl_m, 1.0, 0.96, 0.95, 0.44)
            set_rough(hl_m, 0.42, 0.85)
        else:
            # Sculpted cheekbone underside contour -> chiseled masculine face planes!
            d = np.sqrt(((u - cx) / 0.072) ** 2 + ((v - (cy - 0.024)) / (0.056 * ASP)) ** 2)
            blend(np.clip(1.0 - d, 0.0, 1.0) ** 1.6, sr * 0.74, sg * 0.65, sb * 0.65, 0.40)
            # Subtle upper cheekbone highlight
            hd = np.sqrt(((u - (cx - sx * 0.010)) / 0.036) ** 2 + ((v - (cy + 0.028)) / (0.016 * ASP)) ** 2)
            blend(np.clip(1.0 - hd, 0.0, 1.0) ** 2.0, min(1.0, sr * 1.06), min(1.0, sg * 1.04), min(1.0, sb * 1.02), 0.28)

    # ── 2. Sculpted Nose Bridge, Subtle Alar Nostril Wings & Subsurface Warm Tip ──
    # Dual-sided bridge shadow (stronger on right side for classic anime 3D clarity)
    nd_r = np.sqrt(((u - 0.514) / (0.010 if is_f else 0.013)) ** 2 + ((v - 0.368) / (0.052 * ASP)) ** 2)
    nd_l = np.sqrt(((u - 0.486) / (0.008 if is_f else 0.011)) ** 2 + ((v - 0.372) / (0.044 * ASP)) ** 2)
    blend(np.clip(1.0 - nd_r, 0.0, 1.0) ** 1.6, sr * 0.72, sg * 0.60, sb * 0.60, 0.48 if is_f else 0.56)
    blend(np.clip(1.0 - nd_l, 0.0, 1.0) ** 1.8, sr * 0.80, sg * 0.70, sb * 0.69, 0.26 if is_f else 0.36)
    # Warm rosy subsurface scatter tint on nose tip + crisp specular highlight dot
    nt_warm = np.sqrt(((u - 0.500) / 0.022) ** 2 + ((v - 0.320) / (0.014 * ASP)) ** 2)
    blend(np.clip(1.0 - nt_warm, 0.0, 1.0) ** 1.8, min(1.0, sr * 1.02), sg * 0.74, sb * 0.74, 0.28 if is_f else 0.18)
    # Crisp under-nose cast shadow & delicate nostril ticks
    ntick = np.sqrt(((u - 0.502) / (0.014 if is_f else 0.018)) ** 2 + ((v - 0.300) / (0.0065 * ASP)) ** 2)
    blend(np.clip(1.0 - ntick, 0.0, 1.0) ** 1.5, sr * 0.60, sg * 0.48, sb * 0.48, 0.56)
    for sx in (-1.0, 1.0):
        nst = np.sqrt(((u - (0.5 + sx * (0.014 if is_f else 0.018))) / 0.0055) ** 2 + ((v - 0.304) / (0.0030 * ASP)) ** 2)
        blend(np.clip(1.0 - nst, 0.0, 1.0) ** 1.4, sr * 0.52, sg * 0.40, sb * 0.41, 0.52 if is_f else 0.64)
    # Nose bridge & tip highlight + micro-heightfield bump
    nh = np.sqrt(((u - 0.498) / 0.0065) ** 2 + ((v - 0.340) / (0.024 * ASP)) ** 2)
    nh_m = np.clip(1.0 - nh, 0.0, 1.0) ** 1.8
    blend(nh_m, 1.0, 0.97, 0.94, 0.48)
    set_rough(nh_m, 0.40, 0.85)
    height += 0.35 * np.exp(-(((u - 0.5) / 0.014) ** 2 + ((v - 0.345) / (0.048 * ASP)) ** 2))
    # Subtle philtrum hollow above Cupid's bow
    ph_d = np.sqrt(((u - 0.5) / 0.009) ** 2 + ((v - 0.264) / (0.016 * ASP)) ** 2)
    blend(np.clip(1.0 - ph_d, 0.0, 1.0) ** 1.8, sr * 0.82, sg * 0.72, sb * 0.72, 0.30)
    height -= 0.16 * np.clip(1.0 - ph_d, 0.0, 1.0) ** 1.6

    # ── 3. AAA GEMSTONE ANIME EYES (2048px Radial Fibers + Lash Spikes + Wet Gloss!) ──
    eye_dx = 0.118 if is_f else 0.122
    eye_y = 0.452 if is_f else 0.478
    ew = (0.085 if sultry else 0.083) if is_f else 0.075
    eh = ((0.052 if sultry else 0.057) if is_f else (0.032 if fierce else 0.036)) * ASP

    for sx in (-1.0, 1.0):
        ex = 0.5 + sx * eye_dx
        dx = (u - ex) * sx
        dy = v - eye_y
        nx = dx / ew

        # Orbital socket depth & multi-tone couture eyeshadow
        if is_f:
            # Outer smoky burgundy/plum cat-eye wing eyeshadow gradient
            sh_outer = np.sqrt(((dx - ew * 0.35) / (ew * 1.25)) ** 2 + ((dy - eh * 0.52) / (eh * 0.88)) ** 2)
            blend(np.clip(1.0 - sh_outer, 0.0, 1.0) ** 1.5,
                  min(1.0, lr * 0.72), lg * 0.30, lb * 0.42, 0.54 if sultry else 0.36)
            # Subtle warm champagne-gold shimmer on center upper eyelid!
            sh_lid = np.sqrt(((dx + ew * 0.05) / (ew * 0.75)) ** 2 + ((dy - eh * 0.75) / (eh * 0.50)) ** 2)
            sh_m = np.clip(1.0 - sh_lid, 0.0, 1.0) ** 1.8
            blend(sh_m, 1.0, 0.90, 0.80, 0.28 if sultry else 0.22)
            set_rough(sh_m, 0.32, 0.7)
            # Under-eye rosy tint + luminous aegyosal puff highlight!
            ue_tint = np.sqrt(((dx - ew * 0.12) / (ew * 1.10)) ** 2 + ((dy + eh * 0.82) / (eh * 0.46)) ** 2)
            blend(np.clip(1.0 - ue_tint, 0.0, 1.0) ** 1.7, min(1.0, lr * 0.88), lg * 0.44, lb * 0.50, 0.34 if sultry else 0.22)
            aeg_hl = np.sqrt(((dx + ew * 0.04) / (ew * 0.68)) ** 2 + ((dy + eh * 0.74) / (eh * 0.20)) ** 2)
            blend(np.clip(1.0 - aeg_hl, 0.0, 1.0) ** 1.8, 1.0, 0.95, 0.93, 0.38)
            aeg_sh = np.sqrt(((dx + ew * 0.02) / (ew * 0.72)) ** 2 + ((dy + eh * 1.08) / (eh * 0.16)) ** 2)
            blend(np.clip(1.0 - aeg_sh, 0.0, 1.0) ** 1.8, sr * 0.78, sg * 0.66, sb * 0.66, 0.34)
            height += 0.18 * np.clip(1.0 - aeg_hl, 0.0, 1.0) ** 1.5
        else:
            # Intense deep-set masculine orbital brow shadow
            sh_orb = np.sqrt(((dx + ew * 0.08) / (ew * 1.38)) ** 2 + ((dy - eh * 0.75) / (eh * 1.05)) ** 2)
            blend(np.clip(1.0 - sh_orb, 0.0, 1.0) ** 1.5, sr * 0.58, sg * 0.49, sb * 0.52, 0.54)
            # Subtle tired/dangerous lower-lid edge shadow
            ue_m = np.sqrt(((dx - ew * 0.06) / (ew * 1.05)) ** 2 + ((dy + eh * 0.78) / (eh * 0.34)) ** 2)
            blend(np.clip(1.0 - ue_m, 0.0, 1.0) ** 1.8, sr * 0.68, sg * 0.59, sb * 0.60, 0.36)

        tilt = (0.21 if sultry else 0.14) if is_f else (0.15 if fierce else 0.10)
        tilt_dy = dy - dx * tilt * ASP
        top_curve = eh * np.power(np.clip(1.0 - np.abs(np.clip((nx - 0.06) / 1.06, -1.0, 1.0)) ** (2.6 if not is_f else 2.25), 0.0, 1.0), 0.72)
        bot_curve = -eh * (0.56 if is_f else 0.48) * (1.0 - np.clip(nx / 1.04, -1.2, 1.2) ** 2)

        in_x = np.clip((1.0 - np.abs(nx)) * 30.0, 0.0, 1.0)
        sclera_m = in_x * np.clip((top_curve - tilt_dy) * 210.0, 0.0, 1.0) * np.clip((tilt_dy - bot_curve) * 210.0, 0.0, 1.0)

        # Sclera with realistic warm pink inner tear-duct (caruncle) + soft upper-lid cast shadow!
        blend(sclera_m, 0.985, 0.978, 0.985, 1.0)
        caruncle = sclera_m * np.clip(((-nx - 0.72) / 0.28), 0.0, 1.0)
        blend(caruncle, 0.92, 0.58, 0.60, 0.58)
        upper_sclera_sh = sclera_m * np.clip((tilt_dy - eh * 0.04) / (eh * 0.88), 0.0, 1.0)
        blend(upper_sclera_sh, 0.58, 0.56, 0.72, 0.58)
        # Crystal wet eyeball roughness!
        set_rough(sclera_m, 0.06, 0.96)

        # Gemstone Multi-Layered Iris with Radial Crystalline Fibers & Luminous Lower Ring!
        ir_rx = ew * (0.58 if is_f else 0.46)
        ir_ry = eh * (0.90 if is_f else 0.86)
        ix = dx + ew * 0.01
        iy = tilt_dy - eh * (0.04 if is_f else 0.02)
        ir_d = np.sqrt((ix / ir_rx) ** 2 + (iy / ir_ry) ** 2)
        ir_ang = np.arctan2(iy / ir_ry, ix / ir_rx)
        iris_m = sclera_m * np.clip((1.0 - ir_d) * 24.0, 0.0, 1.0)

        # Dark outer limbal ring
        blend(iris_m, ir * 0.12, ig * 0.09, ib * 0.16, 1.0)
        inner_m = sclera_m * np.clip((0.88 - ir_d) * 26.0, 0.0, 1.0)
        # Base jewel color modulated by fine radial iris fiber striations!
        fibers = 0.5 + 0.32 * np.sin(ir_ang * 28.0) + 0.18 * np.cos(ir_ang * 46.0 + ir_d * 6.0)
        blend(inner_m, ir * (0.64 + 0.26 * fibers), ig * (0.62 + 0.26 * fibers), ib * (0.68 + 0.24 * fibers), 1.0)
        # Glowing lower-half jewel crescent with secondary accent shimmer!
        cresc = inner_m * np.clip((-iy / ir_ry - 0.04) * 1.85, 0.0, 1.0) * np.clip((ir_d - 0.22) * 3.2, 0.0, 1.0)
        blend(cresc, min(1.0, ir * 1.48 + iar * 0.34), min(1.0, ig * 1.44 + iag * 0.30), min(1.0, ib * 1.36 + iab * 0.24), 0.96)
        # Crisp bright concentric inner jewel halo ring around pupil!
        ring_m = inner_m * np.clip((0.11 - np.abs(ir_d - 0.48)) * 12.0, 0.0, 1.0) * (0.45 + 0.55 * fibers)
        blend(ring_m, min(1.0, iar * 1.15), min(1.0, iag * 1.10), min(1.0, iab * 1.05), 0.52)
        # Deep shadowed upper third of iris (classic high-budget anime eye depth!)
        top_ir_sh = inner_m * np.clip((iy / ir_ry + 0.16) * 1.65, 0.0, 1.0)
        blend(top_ir_sh, ir * 0.10, ig * 0.07, ib * 0.16, 0.86)

        # Deep crisp pupil (with subtle inner color tint)
        pup_sc = 0.41 if is_f else 0.35
        pup_d = np.sqrt((ix / (ir_rx * pup_sc)) ** 2 + ((iy + ir_ry * 0.03) / (ir_ry * (pup_sc + 0.03))) ** 2)
        blend(sclera_m * np.clip((1.0 - pup_d) * 26.0, 0.0, 1.0), 0.03, 0.015, 0.05, 1.0)

        # Triple Studio Anime Catchlights (hero gem + lower bounce pearl + pinpoint star!)
        g1 = np.sqrt(((ix + ir_rx * 0.35 * sx) / (ir_rx * 0.27)) ** 2 + ((iy - ir_ry * 0.38) / (ir_ry * 0.23)) ** 2)
        blend(sclera_m * np.clip((1.0 - g1) * 22.0, 0.0, 1.0), 1.0, 1.0, 1.0, 0.99)
        g2 = np.sqrt(((ix - ir_rx * 0.32 * sx) / (ir_rx * 0.14)) ** 2 + ((iy + ir_ry * 0.38) / (ir_ry * 0.13)) ** 2)
        blend(sclera_m * np.clip((1.0 - g2) * 22.0, 0.0, 1.0), 1.0, 0.97, 0.92, 0.94)
        g3 = np.sqrt(((ix - ir_rx * 0.18 * sx) / (ir_rx * 0.08)) ** 2 + ((iy - ir_ry * 0.46) / (ir_ry * 0.08)) ** 2)
        blend(sclera_m * np.clip((1.0 - g3) * 24.0, 0.0, 1.0), 1.0, 1.0, 1.0, 0.90)

        # Sculpted Winged Eyeliner + Individual Curved Eyelash Spikes!
        wing_max = 1.36 if (is_f and sultry) else (1.28 if is_f else 1.14)
        lash_nx = np.clip(nx, -1.04, wing_max)
        taper = np.clip((nx + 1.02) / 0.38, 0.24, 1.0) * np.clip((wing_max - nx) / 0.26, 0.15, 1.0)
        wing_lift = np.clip((nx - 0.65) / 0.58, 0.0, 1.0) ** 1.32 * ((0.028 if sultry else 0.020) if is_f else 0.006) * ASP
        lash_cy = eh * np.power(np.clip(1.0 - np.abs(np.clip((lash_nx - 0.06) / 1.08, -1.0, 1.0)) ** 2.35, 0.0, 1.0), 0.72) + wing_lift
        lash_th = ((0.0150 if sultry else 0.0132) if is_f else 0.0108) * ASP * taper
        lash_x_m = np.clip((wing_max - nx) * 28.0, 0.0, 1.0) * np.clip((nx + 1.02) * 28.0, 0.0, 1.0)
        lash_m = lash_x_m * np.clip((lash_th - np.abs(tilt_dy - lash_cy)) * 220.0, 0.0, 1.0)
        blend(lash_m, 0.04, 0.018, 0.035, 1.0)
        set_rough(lash_m, 0.84, 0.9)

        # Delicate individual fanned outer lash spikes on females!
        if is_f:
            for sp_nx, sp_len, sp_ang in ((0.72, 0.018, 0.55), (0.94, 0.024, 0.42), (1.14, 0.026, 0.32)):
                sp_x0 = sp_nx * ew
                sp_y0 = eh * (max(0.0, 1.0 - abs(min(1.0, (sp_nx - 0.06) / 1.08)) ** 2.35) ** 0.72) + max(0.0, (sp_nx - 0.65) / 0.58) ** 1.32 * (0.028 if sultry else 0.020) * ASP
                lx_s = dx - sp_x0
                ly_s = (tilt_dy - sp_y0) / ASP
                ca, sa = math.cos(sp_ang), math.sin(sp_ang)
                along = lx_s * ca + ly_s * sa
                perp = -lx_s * sa + ly_s * ca
                sp_w = 0.0038 * np.clip(1.0 - along / sp_len, 0.0, 1.0)
                sp_m = np.clip((along + 0.002) * 300.0, 0.0, 1.0) * np.clip((sp_len - along) * 260.0, 0.0, 1.0) * np.clip((sp_w - np.abs(perp)) * 420.0, 0.0, 1.0)
                blend(sp_m, 0.05, 0.02, 0.04, 0.96)

        # Delicate lower lash line + fine lower outer lash ticks
        low_x = np.clip((1.05 - nx) * 28.0, 0.0, 1.0) * np.clip((nx + 0.25) * 10.0, 0.0, 1.0)
        low_m = low_x * np.clip((0.0036 * ASP - np.abs(tilt_dy - bot_curve)) * 260.0, 0.0, 1.0)
        blend(low_m, 0.11, 0.045, 0.065, 0.80)

        # Crisp double-eyelid crease (plus normal-map indentation!)
        lid_cy = eh * (1.36 if is_f else 1.28) * np.power(np.clip(1.0 - np.abs(np.clip((nx - 0.04) / 1.12, -1.0, 1.0)) ** 2.2, 0.0, 1.0), 0.75)
        lid_x = np.clip((0.94 - np.abs(nx - 0.04)) * 16.0, 0.0, 1.0)
        lid_m = lid_x * np.clip((0.0026 * ASP - np.abs(tilt_dy - lid_cy)) * 280.0, 0.0, 1.0)
        blend(lid_m, sr * 0.38, sg * 0.26, sb * 0.28, 0.82)
        height -= 0.26 * lid_x * np.exp(-(((tilt_dy - lid_cy) / (0.0045 * ASP)) ** 2))

        # Feathered Hair-Stroke Eyebrows!
        brow_y = eye_y + eh * (1.66 if is_f else (1.56 if fierce else 1.62))
        brow_nx = (dx - ew * 0.04) / (ew * 1.18)
        if is_f:
            brow_arch = (0.015 * ASP) * (1.0 - brow_nx ** 2) + brow_nx * (0.005 if sultry else 0.0) * ASP
            brow_th = 0.0068 * ASP * np.clip(1.16 - np.abs(brow_nx) * 0.80, 0.26, 1.0)
        else:
            brow_arch = (0.008 * ASP) * (1.0 - brow_nx ** 2) + brow_nx * (0.019 if fierce else 0.012) * ASP
            brow_th = 0.0158 * ASP * np.clip(1.24 - np.abs(brow_nx) * 0.64, 0.42, 1.0)
        bw_x = np.clip((1.0 - np.abs(brow_nx)) * 22.0, 0.0, 1.0)
        # Ultra-fine feathered brow hair texture + soft inner-head fade (zero zebra banding!)
        brow_hair = 0.90 + 0.10 * np.sin((dx * 560.0 - dy * 380.0) * math.pi)
        inner_fade = np.clip((brow_nx + 1.06) / 0.48, 0.35, 1.0)
        brow_m = bw_x * np.clip((brow_th - np.abs((v - brow_y) - brow_arch)) * 230.0, 0.0, 1.0) * brow_hair * inner_fade
        # Scar notch right through Hero 0's left eyebrow!
        if scar and sx > 0.0:
            notch = np.clip((0.011 - np.abs(u - 0.622)) * 200.0, 0.0, 1.0)
            brow_m *= (1.0 - 0.88 * notch)
        blend(brow_m, br, bg, bb, 0.96)
        set_rough(brow_m, 0.84, 0.9)

    # ── 4. PLUSH VELVET-GRADIENT GLOSSY LIPS vs SCULPTED ALPHA SMIRK ──
    my = 0.222 if is_f else 0.230
    mw = (0.072 if sultry else 0.066) if is_f else 0.082
    mx = u - 0.5
    mnx = mx / mw
    smile_curve = ((0.0085 if smirk else 0.004) * mnx ** 2 + (0.0085 * mnx if smirk else 0.0)) * ASP
    dy_m = (v - my) - smile_curve
    mx_in = np.clip((1.0 - np.abs(mnx)) * 26.0, 0.0, 1.0)

    if is_f:
        # Soft Cupid's bow upper lip + lush pillowy lower lip with feathered outer edge!
        up_h = (0.0165 if sultry else 0.0140) * ASP * (1.0 - mnx ** 2) * (0.76 + 0.24 * np.cos(mnx * math.pi * 2.0))
        lo_h = -(0.0255 if sultry else 0.0215) * ASP * (1.0 - np.clip(mnx / 0.90, -1.2, 1.2) ** 2)
        # Feathered softer lip boundary (looks like real lipstick, never a flat sticker!)
        lip_m = mx_in * np.clip((up_h - dy_m) * 145.0, 0.0, 1.0) * np.clip((dy_m - lo_h) * 145.0, 0.0, 1.0)
        blend(lip_m, lr, lg, lb, 0.94)
        # Deeper velvet-rose inner mouth gradient
        inner_lip = lip_m * np.clip(1.0 - np.abs(dy_m) / (0.013 * ASP), 0.0, 1.0)
        blend(inner_lip, lr * 0.50, lg * 0.22, lb * 0.28, 0.66)
        # Crisp glossy wet-lip highlights + REAL low roughness (0.14) so Godot lights gleam on lips!
        gl1 = np.clip(1.0 - np.sqrt(((mx + 0.011) / 0.022) ** 2 + ((dy_m + 0.011 * ASP) / (0.0055 * ASP)) ** 2), 0.0, 1.0)
        gl2 = np.clip(1.0 - np.sqrt(((mx - 0.017) / 0.012) ** 2 + ((dy_m + 0.010 * ASP) / (0.0042 * ASP)) ** 2), 0.0, 1.0)
        blend(lip_m * np.maximum(gl1, gl2 * 0.85), 1.0, 0.95, 0.97, 0.84)
        # Delicate Cupid's bow sheen above upper lip
        cb_hl = np.clip(1.0 - np.sqrt((mx / 0.026) ** 2 + ((dy_m - 0.019 * ASP) / (0.005 * ASP)) ** 2), 0.0, 1.0)
        blend(cb_hl, 1.0, 0.96, 0.94, 0.34)
        set_rough(lip_m, 0.14, 0.95)
        height += 0.32 * lip_m - 0.28 * mx_in * np.exp(-((dy_m / (0.0038 * ASP)) ** 2))
        ul_d = np.sqrt((mx / 0.038) ** 2 + ((v - (my - 0.035 * ASP)) / (0.010 * ASP)) ** 2)
        blend(np.clip(1.0 - ul_d, 0.0, 1.0) ** 2.0, sr * 0.70, sg * 0.59, sb * 0.60, 0.44)
    else:
        # Subtle natural male upper/lower lip tone + crisp under-lip shadow
        lo_m = mx_in * np.clip((-dy_m) * 180.0, 0.0, 1.0) * np.clip((dy_m + 0.013 * ASP * (1.0 - mnx ** 2)) * 180.0, 0.0, 1.0)
        blend(lo_m, lr * 0.95, lg * 0.92, lb * 0.92, 0.42)
        set_rough(lo_m, 0.44, 0.8)
        height += 0.18 * lo_m - 0.24 * mx_in * np.exp(-((dy_m / (0.0035 * ASP)) ** 2))
        ul_d = np.sqrt((mx / 0.046) ** 2 + ((v - (my - 0.019 * ASP)) / (0.009 * ASP)) ** 2)
        blend(np.clip(1.0 - ul_d, 0.0, 1.0) ** 1.7, sr * 0.68, sg * 0.58, sb * 0.58, 0.54)

    # Crisp mouth parting crease + subtle lip-corner smile dimples!
    part_m = mx_in * np.clip((0.0030 * ASP - np.abs(dy_m)) * 320.0, 0.0, 1.0)
    blend(part_m, lr * 0.30, lg * 0.16, lb * 0.19, 0.94)
    for sx in (-1.0, 1.0):
        dimp = np.sqrt(((mx - sx * mw * 0.96) / 0.0075) ** 2 + ((dy_m) / (0.0055 * ASP)) ** 2)
        blend(np.clip(1.0 - dimp, 0.0, 1.0) ** 1.5, sr * 0.58, sg * 0.46, sb * 0.47, 0.58)

    if scar:
        # Hyper-detailed Godfather blade scar slicing over left brow, eye & cheek (0 龙哥)
        sc_u = u - 0.626
        sc_v = (v - 0.445) / ASP
        rot_x = sc_u * 0.93 + sc_v * 0.37
        rot_y = -sc_u * 0.37 + sc_v * 0.93
        sc_core = np.clip((0.0052 - np.abs(rot_x)) * 300.0, 0.0, 1.0) * np.clip((0.128 - np.abs(rot_y)) * 55.0, 0.0, 1.0)
        blend(sc_core, 0.48, 0.14, 0.14, 0.94)
        sc_hl = np.clip((0.0034 - np.abs(rot_x - 0.0052)) * 280.0, 0.0, 1.0) * np.clip((0.118 - np.abs(rot_y)) * 55.0, 0.0, 1.0)
        blend(sc_hl, min(1.0, sr * 1.10), min(1.0, sg * 1.06), min(1.0, sb * 1.03), 0.52)
        # Recessed normal-map slash groove!
        height -= 0.55 * np.exp(-((rot_x / 0.0055) ** 2)) * np.clip((0.125 - np.abs(rot_y)) * 45.0, 0.0, 1.0)

    if mole:
        md = np.sqrt(((u - 0.600) / 0.0068) ** 2 + ((v - 0.376) / (0.0068 * ASP)) ** 2)
        blend(np.clip((1.0 - md) * 7.0, 0.0, 1.0), 0.10, 0.04, 0.06, 0.96)

    # Pack 2048x2048 Albedo
    bimg = bpy.data.images.new(name, width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()

    # Downsample 2x -> 1024x1024 Roughness Map
    r1024 = rough.reshape(1024, 2, 1024, 2).mean(axis=(1, 3))
    r_rgba = np.ones((1024, 1024, 4), dtype=np.float32)
    r_rgba[..., 0] = r1024
    r_rgba[..., 1] = r1024
    r_rgba[..., 2] = r1024
    rimg = bpy.data.images.new(f"{name}_Rough", width=1024, height=1024, alpha=True)
    rimg.pixels.foreach_set(r_rgba.ravel())
    rimg.pack()

    # Downsample 2x -> 1024x1024 Tangent-Space Normal Map from heightfield gradient!
    h1024 = height.reshape(1024, 2, 1024, 2).mean(axis=(1, 3))
    gy, gx = np.gradient(h1024)
    strength = 18.0
    nx_n = -gx * strength
    ny_n = -gy * strength
    nz_n = np.ones_like(nx_n)
    nlen = np.sqrt(nx_n ** 2 + ny_n ** 2 + nz_n ** 2) + 1e-6
    n_rgba = np.ones((1024, 1024, 4), dtype=np.float32)
    n_rgba[..., 0] = np.clip(0.5 + 0.5 * (nx_n / nlen), 0.0, 1.0)
    n_rgba[..., 1] = np.clip(0.5 + 0.5 * (ny_n / nlen), 0.0, 1.0)
    n_rgba[..., 2] = np.clip(0.5 + 0.5 * (nz_n / nlen), 0.0, 1.0)
    nimg = bpy.data.images.new(f"{name}_Normal", width=1024, height=1024, alpha=True)
    nimg.pixels.foreach_set(n_rgba.ravel())
    nimg.pack()

    return bimg, rimg, nimg


# ─────────────────────────────────────────────────────────────────────────────
# 2. High-Res 1024x1024 Body Skin Texture Painter (Shading, Irezumi Tattoo, Stockings!)
# ─────────────────────────────────────────────────────────────────────────────

def paint_body_skin_texture(name: str, skin_hex: str, is_f: bool,
                            irezumi=False, stockings=False, garter_hex="#C41630",
                            stocking_top_v=0.455, bust_contour=True):
    """
    Paints seamless studio body skin texture mapped to cylindrical body UV:
      u = 0.5 is dead front (-Y); v = z / 1.58 in [0, 1].
    Gives 100% RAZOR-SHARP anti-aliased lace-top thigh-high stockings, garter straps,
    clavicle/cleavage anime contour shading, sculpted male pectoral/6-pack shading,
    and Hero 1 刃's full crimson-and-black Yakuza Irezumi tattoo!
    """
    W, H = 1024, 1024
    sr, sg, sb = hex_to_srgb(skin_hex)
    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]

    img = np.zeros((H, W, 4), dtype=np.float32)
    img[..., 0] = sr
    img[..., 1] = sg
    img[..., 2] = sb
    img[..., 3] = 1.0

    def blend(mask, r, g, b, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + r * a
        img[..., 1] = img[..., 1] * (1.0 - a) + g * a
        img[..., 2] = img[..., 2] * (1.0 - a) + b * a

    front_du = u - 0.5

    if is_f:
        # Delicate sculpted collarbone shadow + warm sternum hollow!
        for sx in (-1.0, 1.0):
            cd = np.sqrt(((front_du - sx * 0.085) / 0.055) ** 2 + ((v - 0.875 + abs(front_du) * 0.08) / 0.010) ** 2)
            blend(np.clip(1.0 - cd, 0.0, 1.0) ** 1.6, sr * 0.78, sg * 0.68, sb * 0.66, 0.42)
        if bust_contour:
            # Subtle warm cleavage & under-bust anime shadow for alluring depth!
            clv = np.sqrt((front_du / 0.014) ** 2 + ((v - 0.805) / 0.042) ** 2)
            blend(np.clip(1.0 - clv, 0.0, 1.0) ** 1.5, sr * 0.74, sg * 0.62, sb * 0.62, 0.46)
            for sx in (-1.0, 1.0):
                ub = np.sqrt(((front_du - sx * 0.068) / 0.052) ** 2 + ((v - 0.758) / 0.018) ** 2)
                blend(np.clip(1.0 - ub, 0.0, 1.0) ** 1.6, sr * 0.80, sg * 0.68, sb * 0.68, 0.34)
        # Sheer black lace-top thigh-high stockings + crimson garter straps (ZERO jagged edges!)
        if stockings:
            # Sheer black nylon below stocking_top_v (slightly lighter skin-peek glow in center front of thighs!)
            lace_wave = 0.008 * np.cos(u * math.pi * 44.0)
            st_m = np.clip((stocking_top_v + lace_wave - v) * 180.0, 0.0, 1.0)
            sheen = 0.14 * np.exp(-((np.abs(front_du) - 0.06) / 0.05) ** 2)
            blend(st_m, 0.10 + sheen * sr * 0.65, 0.08 + sheen * sg * 0.55, 0.11 + sheen * sb * 0.60, 0.86)
            # Crisp dark lace band at top of thigh-highs
            band = np.clip((0.022 - np.abs(v - (stocking_top_v - 0.010))) * 160.0, 0.0, 1.0)
            lace_pat = 0.5 + 0.5 * np.sin(u * math.pi * 44.0) * np.cos(v * math.pi * 120.0)
            blend(band, 0.05, 0.03, 0.06, 0.65 + 0.30 * lace_pat)
            # Alluring crimson silk garter ribbon bow & strap accent!
            gr, gg, gb = hex_to_srgb(garter_hex)
            g_ring = np.clip((0.006 - np.abs(v - (stocking_top_v - 0.002))) * 220.0, 0.0, 1.0)
            blend(g_ring, gr, gg, gb, 0.92)
    else:
        # Sculpted athletic male pectorals + defined 6-pack abs contour!
        for sx in (-1.0, 1.0):
            pec = np.sqrt(((front_du - sx * 0.088) / 0.065) ** 2 + ((v - 0.805) / 0.016) ** 2)
            blend(np.clip(1.0 - pec, 0.0, 1.0) ** 1.5, sr * 0.76, sg * 0.67, sb * 0.65, 0.44)
        # Center linea alba + 6-pack shadows
        mid_l = np.clip((0.008 - np.abs(front_du)) * 140.0, 0.0, 1.0) * np.clip((0.84 - v) * 20.0, 0.0, 1.0) * np.clip((v - 0.62) * 20.0, 0.0, 1.0)
        blend(mid_l, sr * 0.78, sg * 0.69, sb * 0.66, 0.42)
        for ab_v in (0.745, 0.700, 0.655):
            for sx in (-1.0, 1.0):
                abd = np.sqrt(((front_du - sx * 0.044) / 0.036) ** 2 + ((v - ab_v) / 0.009) ** 2)
                blend(np.clip(1.0 - abd, 0.0, 1.0) ** 1.6, sr * 0.80, sg * 0.71, sb * 0.68, 0.34)

        # Hero 1 刃 — Iconic Full Right-Chest & Shoulder Crimson-and-Black Irezumi Yakuza Tattoo!!
        if irezumi:
            # Swirling tribal dragon-flame ink across right pec & shoulder (front_du in [-0.22 .. -0.01], v in [0.70 .. 0.92])
            tx = (front_du + 0.115) * 9.5
            ty = (v - 0.825) * 11.0
            in_zone = np.exp(-((tx / 1.15) ** 2 + (ty / 1.10) ** 2))
            swirl = np.sin(tx * 3.8 + np.sin(ty * 4.2) * 1.4) * np.cos(ty * 3.2 - tx * 1.5)
            ink_black = np.clip((swirl - 0.18) * 5.0, 0.0, 1.0) * np.clip((in_zone - 0.18) * 3.5, 0.0, 1.0)
            ink_red = np.clip((-swirl - 0.32) * 5.0, 0.0, 1.0) * np.clip((in_zone - 0.25) * 3.5, 0.0, 1.0)
            blend(ink_black, 0.08, 0.09, 0.13, 0.88)
            blend(ink_red, 0.76, 0.12, 0.18, 0.86)

    bimg = bpy.data.images.new(name, width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


def paint_fabric_texture(name: str, base_hex: str, accent_hex: str,
                         pattern="pinstripe", gold_hex="#E2BC4B"):
    W, H = 512, 512
    br, bg, bb = hex_to_srgb(base_hex)
    ar, ag, ab = hex_to_srgb(accent_hex)
    gr, gg, gb = hex_to_srgb(gold_hex)

    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]

    img = np.zeros((H, W, 4), dtype=np.float32)
    weave = 0.016 * np.sin((u * 140.0 + v * 140.0) * math.pi)
    img[..., 0] = np.clip(br + weave, 0, 1)
    img[..., 1] = np.clip(bg + weave, 0, 1)
    img[..., 2] = np.clip(bb + weave, 0, 1)
    img[..., 3] = 1.0

    def blend(mask, r, g, b, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + r * a
        img[..., 1] = img[..., 1] * (1.0 - a) + g * a
        img[..., 2] = img[..., 2] * (1.0 - a) + b * a

    if pattern == "pinstripe":
        stripe = np.clip((0.055 - np.abs((u * 28.0) % 1.0 - 0.5)) * 22.0, 0.0, 1.0)
        blend(stripe, gr, gg, gb, 0.28)
        img[..., :3] *= np.clip(1.0 - v * 0.14, 0.82, 1.0)[..., None]
    elif pattern == "brocade":
        gx = (u * 9.0) % 1.0 - 0.5
        gy = (v * 9.0) % 1.0 - 0.5
        diam = np.abs(gx) + np.abs(gy)
        ring = np.clip((0.036 - np.abs(diam - 0.34)) * 30.0, 0.0, 1.0)
        blend(ring, gr, gg, gb, 0.52)
        dot = np.clip((0.072 - np.sqrt(gx ** 2 + gy ** 2)) * 22.0, 0.0, 1.0)
        blend(dot, ar, ag, ab, 0.62)
        hem = np.clip((0.055 - v) * 42.0, 0.0, 1.0) * np.clip((v - 0.012) * 42.0, 0.0, 1.0)
        blend(hem, gr, gg, gb, 0.88)
    elif pattern == "haori":
        wx = (u * 10.0) % 1.0 - 0.5
        wy = (v * 10.0) % 1.0 - 0.5
        r = np.sqrt(wx ** 2 + wy ** 2)
        arc = np.clip((0.026 - np.abs((r * 4.0) % 1.0 - 0.5)) * 26.0, 0.0, 1.0)
        blend(arc, ar, ag, ab, 0.28)
        hem = np.clip((0.062 - v) * 36.0, 0.0, 1.0)
        blend(hem, gr, gg, gb, 0.78)
    elif pattern == "velvet_gold":
        sheen_v = 0.09 * np.sin(u * math.pi * 6.0) ** 2
        img[..., :3] = np.clip(img[..., :3] + sheen_v[..., None] * 0.42, 0, 1)
        fx = (u * 12.0) % 1.0 - 0.5
        fan_r = np.sqrt(fx ** 2 + (v * 3.6) ** 2)
        fan = np.clip((0.036 - np.abs((fan_r * 5.0) % 1.0 - 0.5)) * 24.0, 0.0, 1.0) * np.clip((0.22 - v) * 10.0, 0.0, 1.0)
        blend(fan, gr, gg, gb, 0.82)
    elif pattern == "corset_lace":
        # Vertical satin boning ribs + subtle gold filigree border
        rib = np.clip((0.06 - np.abs((u * 12.0) % 1.0 - 0.5)) * 18.0, 0.0, 1.0)
        blend(rib, ar, ag, ab, 0.45)
        edge_g = np.clip((0.055 - v) * 35.0, 0.0, 1.0) + np.clip((v - 0.945) * 35.0, 0.0, 1.0)
        blend(edge_g, gr, gg, gb, 0.72)
    elif pattern == "pleats":
        pl = 0.5 + 0.5 * np.cos(u * math.pi * 34.0)
        img[..., :3] *= (0.76 + 0.24 * pl)[..., None]

    bimg = bpy.data.images.new(name, width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


def paint_hair_gradient(name: str, root_hex: str, mid_hex: str, tip_hex: str):
    """Paints a 256x512 silky anisotropic anime hair gradient with luminous crown halo sheen!"""
    W, H = 256, 512
    rr, rg, rb = hex_to_srgb(root_hex)
    mr, mg, mb = hex_to_srgb(mid_hex)
    tr, tg, tb = hex_to_srgb(tip_hex)
    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]

    # v=0 root -> v=0.5 mid -> v=1 tip
    t1 = np.clip(v * 2.0, 0.0, 1.0)
    t2 = np.clip((v - 0.5) * 2.0, 0.0, 1.0)
    img = np.zeros((H, W, 4), dtype=np.float32)
    for c, (rc, mc, tc) in enumerate(((rr, mr, tr), (rg, mg, tg), (rb, mb, tb))):
        col = np.where(v < 0.5, rc * (1 - t1) + mc * t1, mc * (1 - t2) + tc * t2)
        # Fine vertical hair fiber striation + bright silk halo sheen at v ~ 0.32!
        strand = 0.055 * np.sin(u * math.pi * 48.0)
        halo = 0.18 * np.exp(-(((v - 0.30) / 0.09) ** 2)) * (0.65 + 0.35 * np.cos(u * math.pi * 16.0))
        img[..., c] = np.clip(col + strand + halo, 0.0, 1.0)
    img[..., 3] = 1.0

    bimg = bpy.data.images.new(name, width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


# ─────────────────────────────────────────────────────────────────────────────
# 3. High-Precision Mesh Primitives
# ─────────────────────────────────────────────────────────────────────────────

def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mat=None):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    set_smooth(obj)
    if mat:
        assign_mat(obj, mat)
    return obj


def add_capsule_bm(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float,
                   sx0=1.0, sy0=1.0, sx1=1.0, sy1=1.0, segs=22, rings=12):
    axis = p1 - p0
    L = axis.length
    if L < 1e-5:
        return
    z_dir = axis.normalized()
    up_ref = Vector((0, 1, 0)) if abs(z_dir.y) < 0.92 else Vector((1, 0, 0))
    x_dir = up_ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    ring_verts = []
    samples = []
    for k in range(3):
        ang = -math.pi * 0.5 + (k / 3.0) * (math.pi * 0.5)
        samples.append((-r0 * 0.65 * math.sin(-ang), r0 * math.cos(ang) * sx0, r0 * math.cos(ang) * sy0))
    for i in range(rings + 1):
        t = i / rings
        rx = (r0 * (1 - t) + r1 * t) * (sx0 * (1 - t) + sx1 * t)
        ry = (r0 * (1 - t) + r1 * t) * (sy0 * (1 - t) + sy1 * t)
        samples.append((t * L, rx, ry))
    for k in range(1, 4):
        ang = (k / 3.0) * (math.pi * 0.5)
        samples.append((L + r1 * 0.65 * math.sin(ang), r1 * math.cos(ang) * sx1, r1 * math.cos(ang) * sy1))

    v_bot = bm.verts.new(p0 - z_dir * (r0 * 0.65))
    for dist, rx, ry in samples[1:-1]:
        if rx < 1e-4 or ry < 1e-4:
            continue
        c = p0 + z_dir * dist
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            ring.append(bm.verts.new(c + x_dir * (math.cos(a) * rx) + y_dir * (math.sin(a) * ry)))
        ring_verts.append(ring)
    v_top = bm.verts.new(p1 + z_dir * (r1 * 0.65))

    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((v_bot, ring_verts[0][sn], ring_verts[0][s]))
    for r in range(len(ring_verts) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((ring_verts[r][s], ring_verts[r][sn], ring_verts[r + 1][sn], ring_verts[r + 1][s]))
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((ring_verts[-1][s], ring_verts[-1][sn], v_top))


def add_ellipsoid_bm(bm: bmesh.types.BMesh, center: Vector, radii: Vector, rot_euler=(0, 0, 0), segs=22, rings=14):
    mat = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((radii.x, radii.y, radii.z, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=mat)


def build_limb_sleeve_cuff(name: str, p0: Vector, p1: Vector, r0: float, r1: float, mat, thickness=0.007, segs=28):
    bm = bmesh.new()
    axis = p1 - p0
    L = axis.length
    z_dir = axis.normalized()
    up_ref = Vector((0, 1, 0)) if abs(z_dir.y) < 0.92 else Vector((1, 0, 0))
    x_dir = up_ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    rings = []
    for k in range(6):
        t = k / 5.0
        c = p0 + z_dir * (t * L)
        r = r0 * (1 - t) + r1 * t
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            ring.append(bm.verts.new(c + x_dir * (math.cos(a) * r) + y_dir * (math.sin(a) * r)))
        rings.append(ring)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    for r in range(len(rings) - 1):
        v0, v1 = r / (len(rings) - 1), (r + 1) / (len(rings) - 1)
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[r][s], rings[r][sn], rings[r + 1][sn], rings[r + 1][s]))
            f.loops[0][uv_layer].uv = (s / segs, v0)
            f.loops[1][uv_layer].uv = ((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = ((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = (s / segs, v1)

    obj = create_mesh_obj(name, bm, mat)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = thickness
    sol.offset = 1.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(obj)
    return obj


def build_sculpted_loft(name: str, sections, segs=48, mat=None, cap_bot=False, cap_top=False):
    bm = bmesh.new()
    rings = []
    for sec in sections:
        z, rx, ry, yo, xo = sec[0], sec[1], sec[2], sec[3], sec[4]
        p_amp = sec[5] if len(sec) > 5 else 0.0
        p_n = sec[6] if len(sec) > 6 else 0
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            wave = 1.0 + p_amp * math.cos(a * p_n) if p_amp != 0.0 else 1.0
            ring.append(bm.verts.new((xo + math.cos(a) * rx * wave, yo + math.sin(a) * ry * wave, z)))
        rings.append(ring)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    z_min, z_max = sections[0][0], sections[-1][0]
    z_span = max(1e-4, z_max - z_min)

    for r in range(len(rings) - 1):
        v0 = (sections[r][0] - z_min) / z_span
        v1 = (sections[r + 1][0] - z_min) / z_span
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[r][s], rings[r][sn], rings[r + 1][sn], rings[r + 1][s]))
            f.loops[0][uv_layer].uv = (s / segs, v0)
            f.loops[1][uv_layer].uv = ((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = ((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = (s / segs, v1)

    if cap_bot:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top:
        bm.faces.new(rings[-1])
    return create_mesh_obj(name, bm, mat)


def build_sculpted_hair_lock(name: str, pts, widths, thicknesses, mat):
    """High-resolution 14-segment sculpted hair lock with UV gradient mapping (root->tip) for silky halo sheen!"""
    bm = bmesh.new()
    vecs = [Vector(p) for p in pts]
    n = len(vecs)
    profile = [
        (-1.0,  0.0),
        (-0.58, 0.56),
        ( 0.0,  0.92),
        ( 0.58, 0.56),
        ( 1.0,  0.0),
        ( 0.0, -0.46),
    ]
    P = len(profile)
    rings = []
    for i in range(n):
        if i == 0:
            tan = (vecs[1] - vecs[0]).normalized()
        elif i == n - 1:
            tan = (vecs[-1] - vecs[-2]).normalized()
        else:
            tan = (vecs[i + 1] - vecs[i - 1]).normalized()
        radial = vecs[i] - Vector((0.0, 0.01, 1.64))
        radial.z *= 0.28
        if radial.length < 1e-4:
            radial = Vector((0, -1, 0))
        out_n = radial.normalized()
        side = tan.cross(out_n)
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        side.normalize()
        out_n = side.cross(tan).normalized()
        w, th = widths[i], thicknesses[i]
        rings.append([bm.verts.new(vecs[i] + side * (px * w) + out_n * (py * th)) for px, py in profile])

    uv_layer = bm.loops.layers.uv.new("UVMap")
    v_tip = bm.verts.new(vecs[-1] + (vecs[-1] - vecs[-2]).normalized() * 0.014)
    for i in range(n - 1):
        v0 = i / max(1, n - 1)
        v1 = (i + 1) / max(1, n - 1)
        for p in range(P):
            pn = (p + 1) % P
            f = bm.faces.new((rings[i][p], rings[i][pn], rings[i + 1][pn], rings[i + 1][p]))
            f.loops[0][uv_layer].uv = (p / P, v0)
            f.loops[1][uv_layer].uv = (pn / P, v0)
            f.loops[2][uv_layer].uv = (pn / P, v1)
            f.loops[3][uv_layer].uv = (p / P, v1)
    for p in range(P):
        pn = (p + 1) % P
        f = bm.faces.new((rings[-1][p], rings[-1][pn], v_tip))
        for lp in f.loops:
            lp[uv_layer].uv = (p / P, 1.0)
    f_root = bm.faces.new(list(reversed(rings[0])))
    for lp in f_root.loops:
        lp[uv_layer].uv = (0.5, 0.0)
    return create_mesh_obj(name, bm, mat)


# ─────────────────────────────────────────────────────────────────────────────
# 4. Ultra-Fine Sculpted High-Precision Body (Heroic Male vs Hourglass Female!)
# ─────────────────────────────────────────────────────────────────────────────

def create_armature(is_f: bool):
    arm_data = bpy.data.armatures.new("HeroArmature")
    arm_obj = bpy.data.objects.new("HeroArmature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    hip_z = 0.96 if is_f else 0.98
    # Commanding broad heroic male shoulders (0.242!) vs graceful feminine shoulders (0.162!)
    sh_x = 0.162 if is_f else 0.242
    sh_z = 1.42 if is_f else 1.48
    el_x = sh_x + (0.072 if is_f else 0.088)
    el_z = sh_z - (0.258 if is_f else 0.285)
    wr_x = el_x + (0.056 if is_f else 0.064)
    wr_z = el_z - (0.240 if is_f else 0.258)
    hip_x = 0.095 if is_f else 0.104
    neck_z = sh_z + (0.048 if is_f else 0.058)
    head_z = neck_z + (0.078 if is_f else 0.088)

    def add_bone(bname, head, tail, parent_bone=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_bone:
            b.parent = parent_bone
        return b

    b_hips = add_bone("hips", (0, 0, hip_z), (0, 0, hip_z + 0.14))
    b_spine = add_bone("spine", (0, 0, hip_z + 0.14), (0, 0, hip_z + 0.30), b_hips)
    b_chest = add_bone("chest", (0, 0, hip_z + 0.30), (0, 0, neck_z), b_spine)
    b_neck = add_bone("neck", (0, 0, neck_z), (0, 0, head_z), b_chest)
    add_bone("head", (0, 0, head_z), (0, 0, head_z + 0.23), b_neck)

    m = {
        "hip_z": hip_z, "sh_x": sh_x, "sh_z": sh_z,
        "el_x": el_x, "el_z": el_z, "wr_x": wr_x, "wr_z": wr_z, "hip_x": hip_x,
        "neck_z": neck_z, "head_z": head_z,
    }

    for side, suf in ((1.0, "L"), (-1.0, "R")):
        b_sh = add_bone(f"shoulder{suf}", (side * sh_x, 0, sh_z), (side * el_x, 0, el_z), b_chest)
        b_el = add_bone(f"elbow{suf}", (side * el_x, 0, el_z), (side * wr_x, 0, wr_z), b_sh)
        b_ha = add_bone(f"hand{suf}", (side * wr_x, 0, wr_z), (side * (wr_x + 0.022), -0.015, wr_z - 0.105), b_el)
        add_bone(f"fingers{suf}", (side * (wr_x + 0.012), -0.012, wr_z - 0.06),
                 (side * (wr_x + 0.020), -0.02, wr_z - 0.12), b_ha)

        b_th = add_bone(f"thigh{suf}", (side * hip_x, 0, hip_z - 0.02), (side * (hip_x + 0.004), 0, 0.49), b_hips)
        b_kn = add_bone(f"knee{suf}", (side * (hip_x + 0.004), 0, 0.49), (side * (hip_x + 0.006), 0, 0.08), b_th)
        add_bone(f"foot{suf}", (side * (hip_x + 0.006), 0, 0.08), (side * (hip_x + 0.006), -0.14, 0.02), b_kn)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj, m


def build_high_craft_body(m, is_f: bool, skin_mat, torso_mat=None, sleeve_mat=None,
                          pant_mat=None, shoe_mat=None, glove_mat=None,
                          glove_start_t=None, glove_end_t=None,
                          torso_cut_z=None, sleeve_start_t=None, sleeve_end_t=None,
                          bare_chest=False, bust_glam=1.0, pant_cut_z=None):
    """
    V5 Ultra-Fine Sculpted Body (voxel_size = 0.0052 -> ~20k-26k super-smooth tris!):
      - Heroic Alpha Male: broad muscular V-taper chest, defined deltoid caps, sculpted pectorals,
        narrow athletic waist, thick commanding neck, strong forearms & hands.
      - Alluring Glamorous Female: graceful slender neck, delicate horizontal collarbones,
        sculpted natural high-fashion teardrop bust (fused smoothly with sternum & upper ribcage),
        cinched hourglass waist, curvy hips, toned slender thighs & calves!
    """
    sh_x, sh_z = m["sh_x"], m["sh_z"]
    el_x, el_z = m["el_x"], m["el_z"]
    wr_x, wr_z = m["wr_x"], m["wr_z"]
    hip_z, hip_x = m["hip_z"], m["hip_x"]
    neck_z, head_z = m["neck_z"], m["head_z"]

    bm = bmesh.new()

    # 1. Sculpted Neck
    neck_r = 0.041 if is_f else 0.062
    add_capsule_bm(bm, Vector((0, 0.005, sh_z + 0.008)), Vector((0, 0.004, head_z + 0.025)),
                   neck_r * 1.08, neck_r * 0.94)

    # 2. Clavicle / Shoulder Shelf + Trapezius (sleek feminine slope vs commanding male traps!)
    add_capsule_bm(bm, Vector((-sh_x * 0.94, 0.006, sh_z + (0.000 if is_f else 0.005))),
                   Vector((sh_x * 0.94, 0.006, sh_z + (0.000 if is_f else 0.005))),
                   0.033 if is_f else 0.062, 0.033 if is_f else 0.062,
                   sx0=1.0, sy0=1.12, sx1=1.0, sy1=1.12)
    for side in (-1.0, 1.0):
        add_capsule_bm(bm, Vector((side * neck_r * 0.65, 0.014, neck_z + 0.010)),
                       Vector((side * sh_x * 0.78, 0.010, sh_z + (0.004 if is_f else 0.014))),
                       0.022 if is_f else 0.048, 0.022 if is_f else 0.052)

    # 3. Torso & Hourglass / V-Taper Sculpting!
    if is_f:
        # Graceful ribcage tapering into a cinched hourglass waist!
        add_capsule_bm(bm, Vector((0, 0.004, hip_z + 0.21)), Vector((0, 0.004, sh_z - 0.008)),
                       0.086, 0.114, sx0=1.06, sy0=0.80, sx1=1.16, sy1=0.78)
        # Sculpted glamorous teardrop bust — naturally sloped from upper chest, fuller lower curve!
        add_ellipsoid_bm(bm, Vector((0, -0.042, sh_z - 0.110)), Vector((0.082, 0.046, 0.048)))
        for side in (-1.0, 1.0):
            # Upper chest smooth transition slope
            add_capsule_bm(bm, Vector((side * 0.052, -0.036, sh_z - 0.062)),
                           Vector((side * 0.058, -0.068 * bust_glam, sh_z - 0.128)),
                           0.042, 0.058 * bust_glam, sx0=1.05, sy0=0.82, sx1=1.04, sy1=0.92)
            # Soft rounded lower-outer bust fullness
            add_ellipsoid_bm(bm, Vector((side * 0.058, -0.066 * bust_glam, sh_z - 0.132)),
                             Vector((0.058 * bust_glam, 0.052 * bust_glam, 0.052 * bust_glam)),
                             rot_euler=(0.18, 0.0, side * 0.14))
        # Narrow cinched hourglass waist (with subtle feminine lower-back arch!)
        add_capsule_bm(bm, Vector((0, 0.006, hip_z + 0.08)), Vector((0, 0.002, hip_z + 0.24)),
                       0.084, 0.080, sx0=1.06, sy0=0.80, sx1=1.04, sy1=0.78)
        # Curvy alluring pelvis, hips & sculpted glutes!
        add_capsule_bm(bm, Vector((0, 0.008, hip_z - 0.06)), Vector((0, 0.005, hip_z + 0.10)),
                       0.136, 0.106, sx0=1.18, sy0=0.88, sx1=1.12, sy1=0.82)
        for side in (-1.0, 1.0):
            add_ellipsoid_bm(bm, Vector((side * 0.072, 0.042, hip_z - 0.045)), Vector((0.078, 0.072, 0.082)))
    else:
        # Commanding broad V-taper alpha male torso!
        add_capsule_bm(bm, Vector((0, 0.005, hip_z + 0.25)), Vector((0, 0.004, sh_z + 0.008)),
                       0.128, 0.178, sx0=1.12, sy0=0.82, sx1=1.28, sy1=0.80)
        # Broad sculpted athletic pectorals (angled sharply like a heroic anime boss!)
        for side in (-1.0, 1.0):
            add_ellipsoid_bm(bm, Vector((side * 0.088, -0.068, sh_z - 0.102)),
                             Vector((0.088, 0.056, 0.066)), rot_euler=(0.10, 0.0, -side * 0.12))
            # Lats flaring under arms for imposing V-silhouette!
            add_capsule_bm(bm, Vector((side * 0.118, 0.016, hip_z + 0.24)),
                           Vector((side * 0.168, 0.018, sh_z - 0.06)), 0.045, 0.062)
        # Sculpted lean waist & abs
        add_capsule_bm(bm, Vector((0, 0.004, hip_z + 0.07)), Vector((0, 0.004, hip_z + 0.26)),
                       0.118, 0.128, sx0=1.10, sy0=0.82, sx1=1.12, sy1=0.82)
        # Strong male hips
        add_capsule_bm(bm, Vector((0, 0.005, hip_z - 0.05)), Vector((0, 0.004, hip_z + 0.10)),
                       0.126, 0.122, sx0=1.14, sy0=0.84, sx1=1.12, sy1=0.82)

    # 4. Seamless Sculpted Arms + Hands with Thumbs & Curled Fingers
    for side in (1.0, -1.0):
        p_sh = Vector((side * sh_x, 0.004, sh_z))
        p_el = Vector((side * el_x, 0.008, el_z))
        p_wr = Vector((side * wr_x, -0.008, wr_z))

        # Sculpted deltoid cap (broad muscular cap on men, delicate tapered shoulder on women!)
        del_r = 0.034 if is_f else 0.064
        add_ellipsoid_bm(bm, p_sh + Vector((side * (0.002 if is_f else 0.005), 0.0, -0.010 if is_f else -0.004)),
                         Vector((del_r, del_r * 0.94, del_r * 1.04)))
        add_capsule_bm(bm, p_sh, p_el, 0.033 if is_f else 0.058, 0.027 if is_f else 0.046)
        add_capsule_bm(bm, p_el, p_wr, 0.028 if is_f else 0.048, 0.019 if is_f else 0.033)

        palm_end = p_wr + Vector((side * 0.012, -0.012, -0.050))
        add_capsule_bm(bm, p_wr + Vector((0, 0, -0.005)), palm_end,
                       0.021 if is_f else 0.032, 0.025 if is_f else 0.036,
                       sx0=0.62, sy0=1.0, sx1=0.56, sy1=1.08)
        th_base = p_wr + Vector((-side * 0.009, -0.021, -0.020))
        th_tip = th_base + Vector((-side * 0.018, -0.025, -0.034))
        add_capsule_bm(bm, th_base, th_tip, 0.0085 if is_f else 0.0125, 0.0062 if is_f else 0.0095)
        fg_mid = palm_end + Vector((-side * 0.005, -0.016, -0.036))
        fg_tip = fg_mid + Vector((-side * 0.012, -0.014, -0.026))
        add_capsule_bm(bm, palm_end, fg_mid, 0.021 if is_f else 0.030, 0.017 if is_f else 0.026,
                       sx0=0.44, sy0=1.05, sx1=0.38, sy1=0.94)
        add_capsule_bm(bm, fg_mid, fg_tip, 0.015 if is_f else 0.024, 0.010 if is_f else 0.016,
                       sx0=0.36, sy0=0.88, sx1=0.34, sy1=0.72)

    # 5. Seamless Sculpted Legs (slender glamorous female thighs/calves vs strong heroic male legs!)
    for side in (1.0, -1.0):
        p_hip = Vector((side * hip_x, 0.004, hip_z - 0.03))
        p_kn = Vector((side * (hip_x + 0.004), -0.006, 0.49))
        p_an = Vector((side * (hip_x + 0.006), 0.008, 0.08))
        add_capsule_bm(bm, p_hip, p_kn, 0.080 if is_f else 0.086, 0.044 if is_f else 0.058)
        add_capsule_bm(bm, p_kn, p_an, 0.044 if is_f else 0.058, 0.027 if is_f else 0.039)

    body_obj = create_mesh_obj("BodyBase", bm, skin_mat)

    # HIGH-PRECISION VOXEL REMESH (0.0052m -> silky smooth high-craft anatomy!)
    body_obj.data.remesh_voxel_size = 0.0052
    bpy.context.view_layer.objects.active = body_obj
    body_obj.select_set(True)
    bpy.ops.object.voxel_remesh()

    sm = body_obj.modifiers.new("Smooth", "SMOOTH")
    sm.factor = 0.62
    sm.iterations = 10
    bpy.ops.object.modifier_apply(modifier="Smooth")

    # Gentle decimate preserving high precision (~20k-26k sculpted tris!)
    dec = body_obj.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = 0.52
    bpy.ops.object.modifier_apply(modifier="Decimate")
    set_smooth(body_obj)

    # Seamless cylindrical UV mapping for skin contour, tattoos & stockings!
    bm2 = bmesh.new()
    bm2.from_mesh(body_obj.data)
    uv_layer = bm2.loops.layers.uv.verify()
    for f in bm2.faces:
        for lp in f.loops:
            co = lp.vert.co
            u = 0.5 + math.atan2(co.x, -co.y) / (2.0 * math.pi)
            v = max(0.0, min(1.0, co.z / 1.58))
            lp[uv_layer].uv = (u, v)
    bm2.to_mesh(body_obj.data)
    bm2.free()

    # Slots: 0=skin, 1=torso, 2=sleeve, 3=pants/boots, 4=glove
    mats = [skin_mat, torso_mat or skin_mat, sleeve_mat or skin_mat,
            pant_mat or skin_mat, glove_mat or sleeve_mat or skin_mat]
    body_obj.data.materials.clear()
    for mt in mats:
        body_obj.data.materials.append(mt)

    leg_cut = pant_cut_z if pant_cut_z is not None else (hip_z - 0.015)

    for poly in body_obj.data.polygons:
        c = poly.center
        ax = abs(c.x)
        in_arm = False
        if ax > sh_x - 0.032 and c.z < sh_z + 0.075:
            p_sh = Vector((sh_x if c.x >= 0 else -sh_x, 0.0, sh_z))
            p_wr = Vector((wr_x if c.x >= 0 else -wr_x, 0.0, wr_z))
            seg = p_wr - p_sh
            t = (c - p_sh).dot(seg) / seg.length_squared
            if t > -0.05 or ax > sh_x + 0.01:
                in_arm = True
                if glove_start_t is not None and glove_end_t is not None and glove_start_t <= t <= glove_end_t:
                    poly.material_index = 4
                elif sleeve_start_t is not None and sleeve_end_t is not None and sleeve_start_t <= t <= sleeve_end_t:
                    poly.material_index = 2
                else:
                    poly.material_index = 0
        if not in_arm:
            if c.z < leg_cut:
                poly.material_index = 3
            elif bare_chest:
                poly.material_index = 0
            elif torso_cut_z is not None:
                poly.material_index = 1 if (hip_z - 0.03 <= c.z < torso_cut_z) else 0
            else:
                poly.material_index = 1 if (hip_z - 0.03 <= c.z < neck_z + 0.01) else 0

    shoes = []
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        fx = side * (hip_x + 0.006)
        sbm = bmesh.new()
        if is_f:
            add_capsule_bm(sbm, Vector((fx, 0.01, 0.090)), Vector((fx, -0.108, 0.024)), 0.032, 0.021, sx0=0.94, sy0=1.0, sx1=0.78, sy1=0.68)
            add_capsule_bm(sbm, Vector((fx, 0.028, 0.078)), Vector((fx, 0.034, 0.005)), 0.009, 0.006)
        else:
            add_capsule_bm(sbm, Vector((fx, 0.015, 0.058)), Vector((fx, -0.145, 0.030)), 0.046, 0.034, sx0=1.0, sy0=0.85, sx1=0.92, sy1=0.68)
        shoes.append(create_mesh_obj(f"Shoe_{suf}", sbm, shoe_mat or pant_mat or skin_mat))

    return body_obj, shoes


# ─────────────────────────────────────────────────────────────────────────────
# 5. High-Precision Sculpted Anime Head (Chiseled Male vs Delicate Female!)
# ─────────────────────────────────────────────────────────────────────────────

def build_sculpted_anime_head(name: str, head_z: float, is_f: bool, face_mat, skin_mat,
                              sultry=False, fierce=False, lash_mat=None, gold_mat=None,
                              earring_style="none", gem_mat=None):
    """
    V6 AAA High-Density Sculpted Anime Head (96x72 -> ~13,800 tris on head alone!):
      - Recessed orbital eye sockets (eyes sit naturally inside the skull, never bulging on a sphere!)
      - Sculpted brow ridge, cheekbones, buccal hollow & crisp jaw angle (alpha male vs delicate V-chin female)
      - Exact UV-aligned 3D nose bridge, refined tip, alar wings & philtrum groove
      - Exact UV-aligned 3D upper lip (Cupid's bow), recessed parting crease, lower lip cushion & chin cleft
      - Real 3D floating curved winged eyelashes (Genshin / Honkai Star Rail craft!)
      - Sculpted helix/concha ears + character earrings!
    """
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=72, radius=1.0)

    cx, cy, cz = 0.0, -0.004, head_z + (0.114 if is_f else 0.126)
    rx = 0.095 if is_f else 0.106
    ry = 0.105 if is_f else 0.116
    rz = 0.118 if is_f else 0.132

    eye_zs = -0.109 if is_f else -0.055
    eye_dx_s = 0.402 if is_f else 0.415

    def sculpt_point(x: float, y: float, z: float) -> Vector:
        # 1. Jawline, Cheekbones & Chin Architecture
        if z < 0.08:
            t_low = max(0.0, (0.08 - z) / 1.08)
            if is_f:
                # Refined graceful anime cheek taper into dainty V-chin
                x *= (1.0 - 0.42 * (t_low ** 1.32))
            else:
                # Broad chiseled masculine jaw angle (gonion) -> strong defined chin!
                gonion = 0.065 * math.exp(-(((z + 0.50) / 0.18) ** 2)) * (abs(x) ** 1.4)
                x *= (1.0 - 0.25 * (t_low ** 1.58) + gonion)
            if y < 0.0:
                chin_bump = math.exp(-((x / (0.30 if is_f else 0.36)) ** 2 + ((z + 0.87) / 0.20) ** 2))
                y -= (0.068 if is_f else 0.098) * chin_bump
                z -= (0.034 if is_f else 0.048) * chin_bump
                y *= (0.94 + 0.06 * abs(x))
        if z > 0.15:
            x *= 1.02
            if y > 0.0:
                y *= 1.05

        if y < -0.35:
            ax = abs(x)
            # 2. Recessed Orbital Eye Sockets (porcelain-soft on females, deep-set heroic on males!)
            orb_d = ((ax - eye_dx_s) / 0.25) ** 2 + ((z - eye_zs) / (0.24 if is_f else 0.19)) ** 2
            y += (0.032 if is_f else 0.068) * math.exp(-orb_d)

            # 3. Sculpted Brow Ridge & Glabella (gentle smooth arch on females, commanding overhang on males!)
            brow_z = eye_zs + (0.23 if is_f else 0.19)
            brow_o = math.exp(-(((z - brow_z) / (0.12 if is_f else 0.095)) ** 2)) * math.exp(-((x / 0.66) ** 2))
            y -= (0.012 if is_f else 0.068) * brow_o

            # 4. Sculpted Cheekbones (Zygomatic Arch) + Subtle Buccal Hollow!
            cheek_o = math.exp(-(((ax - (0.52 if is_f else 0.58)) / 0.22) ** 2 + ((z + 0.28) / 0.18) ** 2))
            y -= (0.036 if is_f else 0.042) * cheek_o
            if not is_f:
                buccal = math.exp(-(((ax - 0.48) / 0.16) ** 2 + ((z + 0.50) / 0.16) ** 2))
                y += 0.032 * buccal

            # 5. Exact UV-Aligned 3D Nose Bridge, Refined Nasal Tip, Alar Wings & Philtrum!
            # UV nose bridge v=0.31..0.44 -> sphere z=-0.40..-0.13
            nx_m = math.exp(-((x / (0.088 if is_f else 0.100)) ** 2))
            nz_bridge = math.exp(-(((z + 0.24) / 0.19) ** 2))
            nz_tip = math.exp(-(((z + 0.375) / 0.078) ** 2))
            y -= ((0.074 if is_f else 0.102) * nz_bridge + (0.118 if is_f else 0.145) * nz_tip) * nx_m
            # Subtle sculpted alar wings (nostrils)
            alar = math.exp(-(((ax - (0.115 if is_f else 0.135)) / 0.060) ** 2 + ((z + 0.405) / 0.052) ** 2))
            y -= (0.032 if is_f else 0.044) * alar
            # Delicate recessed philtrum groove
            phil = math.exp(-((x / 0.055) ** 2 + ((z + 0.495) / 0.055) ** 2))
            y += 0.018 * phil

            # 6. Exact UV-Aligned 3D Lips (Cupid's Bow Upper Lip + Mouth Parting Crease + Full Lower Lip + Chin Cleft!)
            # UV mouth v=0.222 (female) / 0.230 (male) -> sphere z = -0.583 / -0.566
            mz = -0.582 if is_f else -0.566
            mw_s = 0.23 if is_f else 0.25
            lip_x = math.exp(-((x / mw_s) ** 2))
            cupid = 0.84 + 0.16 * math.cos(min(math.pi, abs(x) / 0.095 * math.pi))
            up_lip = math.exp(-(((z - (mz + 0.034)) / 0.034) ** 2)) * lip_x * cupid
            lo_lip = math.exp(-(((z - (mz - 0.040)) / 0.040) ** 2)) * lip_x
            crease = math.exp(-(((z - mz) / 0.018) ** 2)) * lip_x
            mento = math.exp(-(((z - (mz - 0.125)) / 0.055) ** 2)) * math.exp(-((x / 0.22) ** 2))
            y -= (0.052 if is_f else 0.038) * up_lip + (0.062 if is_f else 0.040) * lo_lip
            y += 0.024 * crease + 0.028 * mento

        return Vector((cx + x * rx, cy + y * ry, cz + z * rz))

    for v in bm.verts:
        v.co = sculpt_point(v.co.x, v.co.y, v.co.z)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    z_min, z_max = cz - rz * 1.04, cz + rz * 1.02
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lx, ly = (co.x - cx) / rx, (co.y - cy) / ry
            theta = math.atan2(lx, -ly)
            u_val = max(0.015, min(0.985, 0.5 + theta / (math.pi * 1.12)))
            v_val = max(0.01, min(0.99, (co.z - z_min) / (z_max - z_min)))
            lp[uv_layer].uv = (u_val, v_val)

    head_obj = create_mesh_obj(name, bm, face_mat)
    extras = []

    # ── REAL 3D FLOATING WINGED ANIME EYELASHES (Genshin / Honkai Star Rail Craft!) ──
    if lash_mat is None:
        lash_mat = make_mat(f"{name}_LashMat", "#0A050A", roughness=0.82)
    ASP = 1.40
    eye_dx = 0.118 if is_f else 0.122
    eye_y = 0.452 if is_f else 0.478
    ew = (0.085 if sultry else 0.083) if is_f else 0.075
    eh = ((0.052 if sultry else 0.057) if is_f else (0.032 if fierce else 0.036)) * ASP
    tilt = (0.21 if sultry else 0.14) if is_f else (0.15 if fierce else 0.10)
    wing_max = 1.32 if (is_f and sultry) else (1.22 if is_f else 1.08)

    for sx, suf in ((1.0, "L"), (-1.0, "R")):
        lbm = bmesh.new()
        steps = 16
        inner_v, outer_v = [], []
        for k in range(steps + 1):
            nx = -0.92 + (k / steps) * (wing_max + 0.92)
            dx = nx * ew
            u_p = 0.5 + sx * (eye_dx + dx)
            wing_lift = max(0.0, (nx - 0.65) / 0.58) ** 1.32 * ((0.028 if sultry else 0.020) if is_f else 0.006) * ASP
            clamped_nx = max(-1.0, min(1.0, (nx - 0.06) / 1.08))
            lash_cy = eh * (max(0.0, 1.0 - abs(clamped_nx) ** 2.35) ** 0.72) + wing_lift
            v_p = eye_y + lash_cy + dx * tilt * ASP
            z_s = max(-0.96, min(0.96, -1.04 + 2.06 * v_p))
            theta = (u_p - 0.5) * math.pi * 1.12
            r_xy = math.sqrt(max(0.01, 1.0 - z_s * z_s))
            base_pt = sculpt_point(math.sin(theta) * r_xy, -math.cos(theta) * r_xy, z_s)
            out_dir = Vector((math.sin(theta) * 0.45, -math.cos(theta), 0.18 if is_f else 0.04)).normalized()
            taper = min(1.0, (nx + 0.98) / 0.35) * min(1.0, (wing_max + 0.08 - nx) / 0.25)
            proj = ((0.0068 if sultry else 0.0056) if is_f else 0.0036) * (0.45 + 0.55 * taper)
            inner_v.append(lbm.verts.new(base_pt + out_dir * 0.0014))
            outer_v.append(lbm.verts.new(base_pt + out_dir * (0.0014 + proj) + Vector((0, 0, proj * (0.35 if is_f else 0.12)))))
        for k in range(steps):
            if sx > 0:
                lbm.faces.new((inner_v[k], inner_v[k + 1], outer_v[k + 1], outer_v[k]))
            else:
                lbm.faces.new((inner_v[k], outer_v[k], outer_v[k + 1], inner_v[k + 1]))
        l_obj = create_mesh_obj(f"{name}_Lash3D_{suf}", lbm, lash_mat)
        sl = l_obj.modifiers.new("Solidify", "SOLIDIFY")
        sl.thickness = 0.0018 if is_f else 0.0014
        bpy.context.view_layer.objects.active = l_obj
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(l_obj)
        extras.append(l_obj)

    # ── SCULPTED ANATOMICAL EARS (Helix Rim + Ear Lobe) + CHARACTER JEWELRY! ──
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        ebm = bmesh.new()
        ec = Vector((side * (rx * 0.96), cy + 0.012, cz - 0.012))
        add_ellipsoid_bm(ebm, ec, Vector((0.012, 0.021, 0.030)), rot_euler=(0.0, side * 0.18, -side * 0.22))
        # Outer ear helix ridge
        add_capsule_bm(ebm, ec + Vector((side * 0.004, 0.008, 0.024)), ec + Vector((side * 0.007, 0.016, -0.018)), 0.0055, 0.0048, segs=10, rings=4)
        # Soft earlobe
        add_ellipsoid_bm(ebm, ec + Vector((side * 0.002, 0.002, -0.026)), Vector((0.008, 0.010, 0.010)))
        extras.append(create_mesh_obj(f"{name}_Ear{suf}", ebm, skin_mat))

        # Character-specific refined ear jewelry
        lobe_p = ec + Vector((side * 0.006, 0.000, -0.034))
        if earring_style == "tassel" and gold_mat:
            jbm = bmesh.new()
            add_ellipsoid_bm(jbm, lobe_p, Vector((0.0055, 0.0055, 0.0055)))
            add_capsule_bm(jbm, lobe_p, lobe_p + Vector((0, 0, -0.034)), 0.0022, 0.0042)
            extras.append(create_mesh_obj(f"{name}_GoldEarDrop{suf}", jbm, gold_mat))
            if gem_mat:
                gbm2 = bmesh.new()
                add_ellipsoid_bm(gbm2, lobe_p + Vector((0, 0, -0.012)), Vector((0.005, 0.005, 0.006)))
                extras.append(create_mesh_obj(f"{name}_RubyEarGem{suf}", gbm2, gem_mat))
        elif earring_style == "hoop_ruby" and gold_mat:
            jbm = bmesh.new()
            for k in range(12):
                a0, a1 = math.tau * k / 12, math.tau * (k + 1) / 12
                p0 = lobe_p + Vector((0, math.cos(a0) * 0.011, -0.011 + math.sin(a0) * 0.011))
                p1 = lobe_p + Vector((0, math.cos(a1) * 0.011, -0.011 + math.sin(a1) * 0.011))
                add_capsule_bm(jbm, p0, p1, 0.0020, 0.0020, segs=8, rings=1)
            extras.append(create_mesh_obj(f"{name}_GoldHoop{suf}", jbm, gold_mat))
        elif earring_style == "pearl_stud" and gold_mat:
            jbm = bmesh.new()
            add_ellipsoid_bm(jbm, lobe_p + Vector((side * 0.002, -0.002, 0.0)), Vector((0.006, 0.006, 0.006)))
            extras.append(create_mesh_obj(f"{name}_GoldStud{suf}", jbm, gold_mat))
        elif earring_style == "samurai_cuff" and side > 0 and gold_mat:
            jbm = bmesh.new()
            add_ellipsoid_bm(jbm, lobe_p + Vector((0.003, 0.0, 0.002)), Vector((0.0055, 0.0055, 0.0055)))
            add_capsule_bm(jbm, lobe_p + Vector((0.003, 0.0, 0.0)), lobe_p + Vector((0.004, 0.0, -0.022)), 0.0022, 0.0014)
            extras.append(create_mesh_obj(f"{name}_GoldEarCuff{suf}", jbm, gold_mat))

    return head_obj, extras, Vector((cx, cy, cz)), Vector((rx, ry, rz))


# ─────────────────────────────────────────────────────────────────────────────
# 6. Haute-Couture Tailored Garment Builders (Slit Gowns, Keyhole Qipao, Boss Coats!)
# ─────────────────────────────────────────────────────────────────────────────

def build_tailored_open_jacket(name: str, m, is_f: bool, mat, trim_mat=None,
                               hem_z=0.72, open_w_top=0.062, open_w_bot=0.068,
                               collar_h=0.056, lapel_w=0.058, wrap_shoulders=True,
                               dramatic_flare=0.0):
    sh_x, sh_z = m["sh_x"], m["sh_z"]
    hip_z = m["hip_z"]
    bm = bmesh.new()

    top_z = sh_z + (0.064 if wrap_shoulders else 0.038)
    z_levels = [
        (hem_z,             (0.154 if is_f else 0.186) + dramatic_flare, (0.126 if is_f else 0.146) + dramatic_flare * 0.6, open_w_bot),
        (hip_z - 0.02,      0.148 if is_f else 0.172, 0.118 if is_f else 0.136, open_w_bot * 0.92),
        (hip_z + 0.14,      0.114 if is_f else 0.152, 0.096 if is_f else 0.124, open_w_bot * 0.86),
        (sh_z - 0.13,       0.142 if is_f else 0.194, 0.114 if is_f else 0.144, open_w_top * 1.15),
        (sh_z - 0.005,      sh_x + 0.038,             0.100 if is_f else 0.122, open_w_top),
        (top_z,             sh_x * 0.94,              0.078 if is_f else 0.098, open_w_top * 0.92),
    ]
    segs = 40
    rings = []
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for z, rx, ry, ow in z_levels:
        gap_ang = math.asin(min(0.85, ow / max(0.06, rx)))
        a_start = -math.pi * 0.5 + gap_ang
        a_end = math.pi * 1.5 - gap_ang
        ring = []
        for s in range(segs + 1):
            a = a_start + (s / segs) * (a_end - a_start)
            ring.append(bm.verts.new((math.cos(a) * rx, 0.005 + math.sin(a) * ry, z)))
        rings.append(ring)

    for r in range(len(rings) - 1):
        v0, v1 = r / (len(rings) - 1), (r + 1) / (len(rings) - 1)
        for s in range(segs):
            f = bm.faces.new((rings[r][s], rings[r][s + 1], rings[r + 1][s + 1], rings[r + 1][s]))
            f.loops[0][uv_layer].uv = (s / segs, v0)
            f.loops[1][uv_layer].uv = ((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = ((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = (s / segs, v1)

    obj = create_mesh_obj(name, bm, mat)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.013
    sol.offset = 1.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(obj)
    extras = [obj]

    if wrap_shoulders:
        for side, suf in ((1.0, "L"), (-1.0, "R")):
            ybm = bmesh.new()
            p0 = Vector((side * 0.070, 0.006, sh_z + 0.038))
            p1 = Vector((side * (sh_x + 0.014), 0.004, sh_z + 0.010))
            add_capsule_bm(ybm, p0, p1, 0.038 if is_f else 0.056, 0.040 if is_f else 0.058,
                           sx0=1.0, sy0=1.22, sx1=1.0, sy1=1.14)
            uv_l = ybm.loops.layers.uv.verify()
            for f in ybm.faces:
                for lp in f.loops:
                    lp[uv_l].uv = (0.5, 0.72)
            extras.append(create_mesh_obj(f"{name}_ShoulderPad{suf}", ybm, mat))

    for side, suf in ((1.0, "L"), (-1.0, "R")):
        lbm = bmesh.new()
        p_bot = Vector((side * (open_w_bot * 0.86), -(0.120 if is_f else 0.146), hip_z + 0.16))
        p_mid = Vector((side * (open_w_top * 1.15), -(0.124 if is_f else 0.152), sh_z - 0.10))
        p_top = Vector((side * (open_w_top * 0.90), -(0.084 if is_f else 0.106), top_z - 0.004))
        pts_in = [p_bot, p_mid, p_top]
        pts_out = [
            p_bot + Vector((side * lapel_w * 0.38, -0.010, 0.01)),
            p_mid + Vector((side * lapel_w * 1.30, -0.014, 0.025)),
            p_top + Vector((side * lapel_w * 0.85, -0.005, 0.010)),
        ]
        vi = [lbm.verts.new(p) for p in pts_in]
        vo = [lbm.verts.new(p) for p in pts_out]
        for k in range(2):
            if side > 0:
                lbm.faces.new((vi[k], vo[k], vo[k + 1], vi[k + 1]))
            else:
                lbm.faces.new((vi[k], vi[k + 1], vo[k + 1], vo[k]))
        lap = create_mesh_obj(f"{name}_Lapel{suf}", lbm, trim_mat or mat)
        s2 = lap.modifiers.new("Solidify", "SOLIDIFY")
        s2.thickness = 0.010
        bpy.context.view_layer.objects.active = lap
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(lap)
        extras.append(lap)

    cbm = bmesh.new()
    c_segs = 28
    r_c = 0.056 if is_f else 0.078
    c_rings = []
    for rz_off, rad_sc in ((0.0, 1.06), (collar_h, 1.18)):
        ring = []
        for s in range(c_segs + 1):
            a = -math.pi * 0.24 + (s / c_segs) * (math.pi * 1.48)
            ring.append(cbm.verts.new((math.cos(a) * r_c * rad_sc, 0.006 + math.sin(a) * r_c * rad_sc, sh_z + 0.036 + rz_off)))
        c_rings.append(ring)
    for s in range(c_segs):
        cbm.faces.new((c_rings[0][s], c_rings[0][s + 1], c_rings[1][s + 1], c_rings[1][s]))
    col_obj = create_mesh_obj(f"{name}_Collar", cbm, trim_mat or mat)
    s3 = col_obj.modifiers.new("Solidify", "SOLIDIFY")
    s3.thickness = 0.009
    bpy.context.view_layer.objects.active = col_obj
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(col_obj)
    extras.append(col_obj)

    return extras


def build_tailored_skirt(name: str, waist_z: float, hip_z: float, hem_z: float,
                         waist_rx: float, waist_ry: float, hem_rx: float, hem_ry: float,
                         mat, pleat_n=18, pleat_amp=0.055,
                         high_slit_side=None, high_low_front=0.0):
    """
    Haute-couture 3-stage hourglass skirt supporting:
      - high_slit_side (+1.0 or -1.0): alluring thigh-high Qipao / Evening Gown slit showing leg & stockings!
      - high_low_front (> 0.0): short front / dramatic flowing train back!
    """
    hip_rx = max(waist_rx * 1.44, 0.168)
    hip_ry = max(waist_ry * 1.38, 0.138)
    bm = bmesh.new()
    segs = 72
    rings = []
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 9 vertical rings from hem (i=0) to waist (i=8)
    for i in range(9):
        t_all = i / 8.0
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            # Local hem_z modulation for high-low train or thigh-high side slit!
            local_hem = hem_z
            if high_low_front > 0.0:
                # Front is -Y (sin(a) = -1), Back is +Y (sin(a) = +1)
                front_w = max(0.0, -math.sin(a))
                local_hem += high_low_front * (front_w ** 1.3)
            if high_slit_side is not None:
                # Slit on front-side thigh (angle around -pi/2 + side*0.58)
                target_a = -math.pi * 0.5 + high_slit_side * 0.60
                da = math.atan2(math.sin(a - target_a), math.cos(a - target_a))
                slit_bump = math.exp(-((da / 0.26) ** 2))
                local_hem = local_hem + (hip_z - 0.14 - local_hem) * slit_bump * 0.92

            if t_all <= 0.65:
                u_l = t_all / 0.65
                z = local_hem + u_l * ((hip_z - 0.03) - local_hem)
                rx = hem_rx * (1 - u_l) + hip_rx * u_l
                ry = hem_ry * (1 - u_l) + hip_ry * u_l
                amp = pleat_amp * (1.0 - u_l * 0.78)
            else:
                u_u = (t_all - 0.65) / 0.35
                z = (hip_z - 0.03) + u_u * (waist_z - (hip_z - 0.03))
                sm = smoothstep(0.0, 1.0, u_u)
                rx = hip_rx * (1 - sm) + waist_rx * sm
                ry = hip_ry * (1 - sm) + waist_ry * sm
                amp = pleat_amp * 0.22 * (1.0 - u_u)

            wave = 1.0 + amp * math.cos(a * pleat_n) if amp != 0.0 else 1.0
            ring.append(bm.verts.new((math.cos(a) * rx * wave, 0.006 + math.sin(a) * ry * wave, z)))
        rings.append(ring)

    for r in range(len(rings) - 1):
        v0, v1 = r / (len(rings) - 1), (r + 1) / (len(rings) - 1)
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[r][s], rings[r][sn], rings[r + 1][sn], rings[r + 1][s]))
            f.loops[0][uv_layer].uv = (s / segs, v0)
            f.loops[1][uv_layer].uv = ((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = ((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = (s / segs, v1)

    obj = create_mesh_obj(name, bm, mat)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.008
    sol.offset = 1.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(obj)
    return obj


def build_sculpted_corset_bodice(name: str, m, mat, trim_mat, plunge_depth=0.048, top_offset=-0.068):
    """
    Form-fitting haute-couture plunging sweetheart bodice contoured to hug & accentuate
    the full glamorous hourglass bust with ZERO skin poke-through!
    """
    hip_z, sh_z = m["hip_z"], m["sh_z"]
    bm = bmesh.new()
    segs = 60
    levels = [
        (hip_z + 0.040,     0.122, 0.102, 0.0,  0.004, 0.000),
        (hip_z + 0.135,     0.102, 0.088, 0.0,  0.002, 0.000),
        (hip_z + 0.235,     0.128, 0.114, 0.0, -0.012, 0.020),
        (sh_z - 0.130,      0.142, 0.136, 0.0, -0.020, 0.040),
        (sh_z + top_offset, 0.132, 0.122, 1.0, -0.014, 0.028),
    ]
    rings = []
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for z, rx, ry, dip_w, y_off, cup_push in levels:
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            da_front = math.atan2(math.sin(a + math.pi * 0.5), math.cos(a + math.pi * 0.5))
            dip = -plunge_depth * math.exp(-((da_front / 0.25) ** 2)) + 0.020 * math.exp(-(((abs(da_front) - 0.52) / 0.34) ** 2))
            if math.sin(a) > 0.0:
                dip -= 0.030 * math.sin(a)
            # Sculpted twin-cup forward couture projection hugging the bust cleanly (ZERO poke-through!)
            cup = cup_push * math.exp(-(((abs(da_front) - 0.44) / 0.40) ** 2))
            px = math.cos(a) * (rx + cup * 0.52)
            py = y_off + math.sin(a) * ry - cup * 1.18
            ring.append(bm.verts.new((px, py, z + dip * dip_w)))
        rings.append(ring)

    for r in range(len(rings) - 1):
        v0, v1 = r / (len(rings) - 1), (r + 1) / (len(rings) - 1)
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[r][s], rings[r][sn], rings[r + 1][sn], rings[r + 1][s]))
            f.loops[0][uv_layer].uv = (s / segs, v0)
            f.loops[1][uv_layer].uv = ((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = ((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = (s / segs, v1)

    bodice = create_mesh_obj(name, bm, mat)
    sol = bodice.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.008
    sol.offset = 1.0
    bpy.context.view_layer.objects.active = bodice
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(bodice)

    # Flush sculpted golden filigree rim hugging the EXACT contoured top curve!
    gbm = bmesh.new()
    top_pts = []
    for s in range(segs + 1):
        a = 2.0 * math.pi * (s % segs) / segs
        da_front = math.atan2(math.sin(a + math.pi * 0.5), math.cos(a + math.pi * 0.5))
        dip = -plunge_depth * math.exp(-((da_front / 0.25) ** 2)) + 0.020 * math.exp(-(((abs(da_front) - 0.52) / 0.34) ** 2))
        if math.sin(a) > 0.0:
            dip -= 0.030 * math.sin(a)
        cup = 0.028 * math.exp(-(((abs(da_front) - 0.44) / 0.40) ** 2))
        px = math.cos(a) * (0.138 + cup * 0.52)
        py = -0.014 + math.sin(a) * 0.128 - cup * 1.18
        top_pts.append(Vector((px, py, sh_z + top_offset + dip)))
    for s in range(segs):
        add_capsule_bm(gbm, top_pts[s], top_pts[s + 1], 0.0058, 0.0058, segs=10, rings=2)
    rim = create_mesh_obj(f"{name}_GoldRim", gbm, trim_mat)
    return [bodice, rim]


# ─────────────────────────────────────────────────────────────────────────────
# 7. High-Resolution Silky Multi-Layered Anime Hair Canopies
# ─────────────────────────────────────────────────────────────────────────────

def build_hair_cap(name: str, hc: Vector, hr: Vector, mat, front_cut_z=0.36):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=34, radius=1.0)
    to_del = []
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        # Delete along a clean latitude ring (ZERO stair-step sawtooth triangles!)
        if (y < -0.25 and z < front_cut_z) or (y < 0.08 and z < -0.18) or (z < -0.46):
            to_del.append(v)
            continue
        # Smoothly drape the hairline lower over the temples while keeping the forehead rim razor-smooth!
        edge_w = smoothstep(front_cut_z + 0.32, front_cut_z, z) if y < 0.0 else 0.0
        z_eff = z - 0.10 * (abs(x) ** 1.5) * edge_w
        vol = 1.056 if z > 0.08 else 1.044
        v.co = Vector((hc.x + x * hr.x * vol, hc.y + y * hr.y * vol + 0.002, hc.z + z_eff * hr.z * vol + 0.004))
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="VERTS")
    uv_l = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for lp in f.loops:
            lp[uv_l].uv = (0.5, 0.12)
    obj = create_mesh_obj(name, bm, mat)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.005
    sol.offset = 1.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(obj)
    return obj


def build_long_glam_hair(hc: Vector, hr: Vector, hair_mat, prefix="Wave", length=0.52,
                         bang_style="center_part"):
    """30 silky 14-segment cascading Hollywood-wave locks + layered face-framing bangs!"""
    objs = [build_hair_cap(f"{prefix}Cap", hc, hr, hair_mat, front_cut_z=0.32)]
    crown = hc + Vector((0, 0.008, hr.z * 1.05))

    N_BACK = 28
    for i in range(N_BACK):
        t = i / (N_BACK - 1)
        ang = -0.15 * math.pi + t * (1.30 * math.pi)
        ca, sa = math.cos(ang), math.sin(ang)
        wave_phase = i * 0.58
        len_i = length * (0.94 + 0.15 * math.sin(t * math.pi))
        pts, ws, ths = [], [], []
        for k in range(14):
            u = k / 13.0
            rad = hr.x * (0.34 + 0.82 * min(1.0, u * 2.5)) + 0.048 * (u ** 1.45)
            wave_r = 0.018 * math.sin(u * math.pi * 2.8 + wave_phase) * u
            wave_side = 0.014 * math.cos(u * math.pi * 2.2 + wave_phase) * u
            x = hc.x + ca * (rad + wave_r) - sa * wave_side
            y = hc.y + 0.012 + sa * (rad + wave_r) + ca * wave_side
            if sa > -0.15 and u > 0.40:
                y = max(y, 0.058 + 0.042 * sa)
            z = crown.z - (u ** 1.15) * (hr.z * 0.85 + len_i)
            pts.append((x, y, z))
            w = 0.022 + 0.028 * math.sin(u * math.pi * 0.85) * (1.0 - 0.78 * (u ** 2.2))
            th = 0.014 + 0.011 * math.sin(u * math.pi * 0.8) * (1.0 - 0.75 * (u ** 2.0))
            ws.append(max(0.004, w))
            ths.append(max(0.0035, th))
        objs.append(build_sculpted_hair_lock(f"{prefix}Back_{i}", pts, ws, ths, hair_mat))

    if bang_style == "center_part":
        for side, suf in ((1.0, "L"), (-1.0, "R")):
            for bi, (spread, drop, flare) in enumerate(((0.46, 0.125, 0.020), (0.78, 0.210, 0.036), (1.02, 0.340, 0.052), (1.16, 0.410, 0.064))):
                pts, ws, ths = [], [], []
                for k in range(12):
                    u = k / 11.0
                    x = hc.x + side * (0.005 + (hr.x * spread + flare * u) * (u ** 0.64))
                    y = hc.y - hr.y * (0.30 + 0.84 * math.sin(u * math.pi * 0.60)) + (0.016 * u * u)
                    z = crown.z - 0.003 - drop * (u ** 1.15)
                    pts.append((x, y, z))
                    ws.append(max(0.004, 0.036 * (1.0 - 0.72 * u * u)))
                    ths.append(max(0.0035, 0.015 * (1.0 - 0.66 * u * u)))
                objs.append(build_sculpted_hair_lock(f"{prefix}Bang_{suf}_{bi}", pts, ws, ths, hair_mat))
        # Delicate wispy center forehead curtain bangs softening the hairline!
        for wi, (wx, wdr) in enumerate(((-0.024, 0.100), (0.004, 0.095), (0.028, 0.104))):
            pts, ws, ths = [], [], []
            for k in range(10):
                u = k / 9.0
                pts.append((hc.x + wx * (0.3 + 0.7 * u), hc.y - hr.y * (0.38 + 0.76 * math.sin(u * math.pi * 0.56)), crown.z - 0.004 - wdr * (u ** 1.12)))
                ws.append(max(0.003, 0.018 * (1.0 - 0.78 * u * u)))
                ths.append(max(0.003, 0.009 * (1.0 - 0.72 * u * u)))
            objs.append(build_sculpted_hair_lock(f"{prefix}Wisp_{wi}", pts, ws, ths, hair_mat))
    elif bang_style == "side_sweep":
        # Glamorous swept-over-shoulder Hollywood bangs cleanly framing eyes & forehead hairline!
        for bi in range(6):
            t = bi / 5.0
            pts, ws, ths = [], [], []
            for k in range(12):
                u = k / 11.0
                x = hc.x - 0.044 + (0.056 + 0.138 * t) * (u ** 0.78)
                y = hc.y - hr.y * (0.32 + 0.84 * math.sin(u * math.pi * 0.60)) + 0.028 * u * u
                z = crown.z - 0.003 - (0.088 + 0.078 * t) * (u ** 1.12)
                pts.append((x, y, z))
                ws.append(max(0.004, 0.030 * (1.0 - 0.72 * u * u)))
                ths.append(max(0.0035, 0.013 * (1.0 - 0.68 * u * u)))
            objs.append(build_sculpted_hair_lock(f"{prefix}Sweep_{bi}", pts, ws, ths, hair_mat))
        # Cascading front-left shoulder curl!
        for ci, (ox, dr) in enumerate(((0.090, 0.34), (0.115, 0.42))):
            pts, ws, ths = [], [], []
            for k in range(13):
                u = k / 12.0
                x = hc.x - 0.032 - ox * (u ** 0.72) + 0.018 * math.sin(u * math.pi * 2.5) * u
                y = hc.y - hr.y * (0.30 + 0.84 * math.sin(u * math.pi * 0.56)) + 0.016 * u * u
                z = crown.z - 0.005 - dr * (u ** 1.14)
                pts.append((x, y, z))
                ws.append(max(0.004, 0.026 * (1.0 - 0.70 * u * u)))
                ths.append(max(0.0035, 0.013 * (1.0 - 0.65 * u * u)))
            objs.append(build_sculpted_hair_lock(f"{prefix}ShoulderCurl_{ci}", pts, ws, ths, hair_mat))
    return objs


def build_sleek_bob_hair(hc: Vector, hr: Vector, hair_mat):
    objs = [build_hair_cap("BobCap", hc, hr, hair_mat, front_cut_z=0.45)]
    crown = hc + Vector((0, 0.008, hr.z * 1.05))
    N = 24
    for i in range(N):
        t = i / (N - 1)
        ang = -0.18 * math.pi + t * (1.36 * math.pi)
        ca, sa = math.cos(ang), math.sin(ang)
        len_i = 0.25 if (abs(sa) < 0.45 and ca > 0.3) else (0.22 if sa < 0.0 else 0.175)
        pts, ws, ths = [], [], []
        for k in range(12):
            u = k / 11.0
            inward = -0.024 * (u ** 2.2)
            rad = hr.x * (0.36 + 0.78 * min(1.0, u * 2.4)) + 0.028 * math.sin(u * math.pi * 0.85) + inward
            x = hc.x + ca * rad
            y = hc.y + 0.008 + sa * rad
            z = crown.z - (u ** 1.12) * (hr.z * 0.82 + len_i)
            pts.append((x, y, z))
            ws.append(max(0.005, 0.027 * (1.0 - 0.68 * u * u)))
            ths.append(max(0.004, 0.013 * (1.0 - 0.62 * u * u)))
        objs.append(build_sculpted_hair_lock(f"BobLock_{i}", pts, ws, ths, hair_mat))

    for bi in range(5):
        t = bi / 4.0
        pts, ws, ths = [], [], []
        for k in range(12):
            u = k / 11.0
            x = hc.x + 0.044 - (0.056 + 0.120 * t) * (u ** 0.82)
            y = hc.y - hr.y * (0.30 + 0.84 * math.sin(u * math.pi * 0.60)) + 0.028 * u * u
            z = crown.z - 0.005 - (0.092 + 0.072 * t) * (u ** 1.15)
            pts.append((x, y, z))
            ws.append(max(0.004, 0.026 * (1.0 - 0.72 * u * u)))
            ths.append(max(0.0035, 0.013 * (1.0 - 0.68 * u * u)))
        objs.append(build_sculpted_hair_lock(f"BobBang_{bi}", pts, ws, ths, hair_mat))
    return objs


def build_geisha_updo_hair(hc: Vector, hr: Vector, hair_mat, gold_mat, crimson_mat):
    objs = [build_hair_cap("UpdoCap", hc, hr, hair_mat, front_cut_z=0.34)]
    crown = hc + Vector((0, 0.008, hr.z * 1.04))

    bbm = bmesh.new()
    add_ellipsoid_bm(bbm, crown + Vector((0, 0.036, 0.038)), Vector((0.076, 0.068, 0.062)))
    for side in (-1.0, 1.0):
        add_ellipsoid_bm(bbm, crown + Vector((side * 0.076, 0.022, 0.016)), Vector((0.050, 0.048, 0.048)))
        # Lush swept temple cushions framing face cleanly!
        add_ellipsoid_bm(bbm, hc + Vector((side * hr.x * 0.96, 0.012, hr.z * 0.28)),
                         Vector((0.028, 0.064, 0.058)), rot_euler=(0.15, 0.0, side * 0.18))
    objs.append(create_mesh_obj("UpdoChignon", bbm, hair_mat))

    # Sultry face-framing princess locks + cascading nape tresses!
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        for bi, (sp, dr) in enumerate(((0.52, 0.112), (0.86, 0.175), (1.08, 0.340))):
            pts, ws, ths = [], [], []
            for k in range(12):
                u = k / 11.0
                x = hc.x + side * (0.008 + hr.x * sp * (u ** 0.72))
                y = hc.y - hr.y * (0.30 + 0.84 * math.sin(u * math.pi * 0.60)) + 0.035 * u * u
                z = crown.z - 0.005 - dr * (u ** 1.15)
                pts.append((x, y, z))
                ws.append(max(0.004, 0.024 * (1.0 - 0.72 * u * u)))
                ths.append(max(0.0035, 0.012 * (1.0 - 0.68 * u * u)))
            objs.append(build_sculpted_hair_lock(f"UpdoLock_{suf}_{bi}", pts, ws, ths, hair_mat))

    # Ornate crossed gold Kanzashi hairpins + crimson pearl finials + hanging gold tassels!
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        pbm = bmesh.new()
        p0 = crown + Vector((-side * 0.025, 0.035, 0.018))
        p1 = crown + Vector((side * 0.165, 0.042, 0.138))
        add_capsule_bm(pbm, p0, p1, 0.0048, 0.0042)
        # Hanging golden tassel from pin tip!
        add_capsule_bm(pbm, p1, p1 + Vector((0, 0, -0.075)), 0.0035, 0.0065)
        objs.append(create_mesh_obj(f"KanzashiPin_{suf}", pbm, gold_mat))
        rbm = bmesh.new()
        add_ellipsoid_bm(rbm, p1, Vector((0.017, 0.017, 0.017)))
        objs.append(create_mesh_obj(f"KanzashiOrb_{suf}", rbm, crimson_mat))

    # Sculpted Golden Butterfly Hair Crown on right temple
    bfm = bmesh.new()
    bc = crown + Vector((-0.090, -0.022, 0.020))
    for w_s in (-1.0, 1.0):
        add_ellipsoid_bm(bfm, bc + Vector((w_s * 0.026, -0.006, 0.014)), Vector((0.028, 0.005, 0.018)),
                         rot_euler=(0.2, w_s * 0.35, -0.35))
        add_ellipsoid_bm(bfm, bc + Vector((w_s * 0.018, -0.004, -0.012)), Vector((0.018, 0.004, 0.014)),
                         rot_euler=(0.2, -w_s * 0.25, -0.35))
    objs.append(create_mesh_obj("GoldButterflyClip", bfm, gold_mat))
    return objs


def build_boss_pompadour_hair(hc: Vector, hr: Vector, hair_mat):
    """Commanding sleek Yakuza Godfather swept-back pompadour + razor-sharp side fades & comma bang (0 龙哥)."""
    objs = [build_hair_cap("BossHairCap", hc, hr, hair_mat, front_cut_z=0.46)]

    # Smooth sculpted pompadour crest volume + sleek swept strands (zero bumpy forehead ridge!)
    pbm = bmesh.new()
    add_ellipsoid_bm(pbm, hc + Vector((0.0, -0.004, hr.z * 0.88)),
                     Vector((hr.x * 0.94, hr.y * 0.98, 0.054)), rot_euler=(-0.18, 0.0, 0.0))
    objs.append(create_mesh_obj("PompVolume", pbm, hair_mat))

    for i in range(-6, 7):
        t = i / 6.0
        pts, ws, ths = [], [], []
        for k in range(12):
            u = k / 11.0
            arch = 0.044 * (1.0 - 0.52 * abs(t)) * math.sin(u * math.pi * 0.88)
            x = hc.x + t * hr.x * (0.84 + 0.14 * u)
            y = hc.y - hr.y * (0.76 - 0.18 * abs(t)) + u * (hr.y * 1.94)
            z = hc.z + hr.z * (0.52 + 0.52 * math.sin(u * math.pi * 0.68)) + arch - (u ** 2.3) * 0.10
            pts.append((x, y, z))
            ws.append(max(0.008, 0.026 * (1.0 - 0.35 * u * u)))
            ths.append(max(0.005, 0.015 * (1.0 - 0.32 * u * u)))
        objs.append(build_sculpted_hair_lock(f"PompRidge_{i}", pts, ws, ths, hair_mat))

    for side, suf in ((1.0, "L"), (-1.0, "R")):
        pts = [
            (hc.x + side * hr.x * 0.98, hc.y - 0.005, hc.z + hr.z * 0.42),
            (hc.x + side * hr.x * 1.00, hc.y - 0.016, hc.z + hr.z * 0.18),
            (hc.x + side * hr.x * 0.96, hc.y - 0.020, hc.z - hr.z * 0.08),
        ]
        objs.append(build_sculpted_hair_lock(f"Sideburn_{suf}", pts, [0.018, 0.013, 0.004], [0.009, 0.007, 0.003], hair_mat))

    pts = [
        (hc.x - 0.008, hc.y - hr.y * 0.80, hc.z + hr.z * 0.86),
        (hc.x - 0.036, hc.y - hr.y * 1.02, hc.z + hr.z * 0.68),
        (hc.x - 0.052, hc.y - hr.y * 1.06, hc.z + hr.z * 0.48),
        (hc.x - 0.030, hc.y - hr.y * 1.04, hc.z + hr.z * 0.34),
    ]
    objs.append(build_sculpted_hair_lock("BossCommaBang", pts, [0.024, 0.022, 0.014, 0.004],
                                         [0.013, 0.011, 0.008, 0.003], hair_mat))
    return objs


def build_ronin_samurai_hair(hc: Vector, hr: Vector, hair_mat, crimson_mat):
    """Fierce sleek anime samurai wolf-cut + dramatic windswept high ponytail (1 刃)."""
    objs = [build_hair_cap("RoninCap", hc, hr, hair_mat, front_cut_z=0.38)]
    crown = hc + Vector((0, 0.008, hr.z * 1.05))

    # Sleek tapered anime wolf-cut locks curving naturally around temples & flaring outward at nape!
    for i in range(22):
        t = i / 21.0
        ang = -0.14 * math.pi + t * (1.28 * math.pi)
        ca, sa = math.cos(ang), math.sin(ang)
        is_side = abs(sa) < 0.38
        len_i = 0.24 if sa > 0.2 else 0.165
        pts, ws, ths = [], [], []
        for k in range(12):
            u = k / 11.0
            # Side locks curve sleekly inward toward jawline; back locks flare dynamically like wind!
            curve_in = -0.028 * (u ** 1.8) if is_side else 0.048 * (u ** 1.45)
            rad = hr.x * (0.36 + 0.74 * min(1.0, u * 2.5)) + 0.018 * math.sin(u * math.pi * 0.85) + curve_in
            x = hc.x + ca * rad
            y = hc.y + 0.010 + sa * rad
            z = crown.z + 0.018 * math.sin(u * math.pi) - (u ** 1.12) * (hr.z * 0.84 + len_i)
            pts.append((x, y, z))
            ws.append(max(0.0035, 0.028 * (1.0 - 0.80 * u * u)))
            ths.append(max(0.0030, 0.013 * (1.0 - 0.74 * u * u)))
        objs.append(build_sculpted_hair_lock(f"RoninBack_{i}", pts, ws, ths, hair_mat))

    # Crimson samurai hair tie + dramatic high swept ponytail flaring out behind head!
    tie_c = hc + Vector((0.0, hr.y * 1.02, hr.z * 0.62))
    tbm = bmesh.new()
    add_ellipsoid_bm(tbm, tie_c, Vector((0.028, 0.024, 0.024)))
    objs.append(create_mesh_obj("SamuraiHairTie", tbm, crimson_mat))
    for pi in range(7):
        ang = (pi / 7.0) * math.tau
        pts, ws, ths = [], [], []
        for k in range(13):
            u = k / 12.0
            x = tie_c.x + math.cos(ang) * (0.012 + 0.062 * u) + 0.055 * u
            y = tie_c.y + 0.02 + 0.21 * (u ** 0.80) + math.sin(ang) * 0.036 * u
            z = tie_c.z + 0.055 * math.sin(u * math.pi * 0.72) - 0.36 * (u ** 1.42)
            pts.append((x, y, z))
            ws.append(max(0.004, 0.030 * (1.0 - 0.78 * u * u)))
            ths.append(max(0.0035, 0.015 * (1.0 - 0.72 * u * u)))
        objs.append(build_sculpted_hair_lock(f"SamuraiTail_{pi}", pts, ws, ths, hair_mat))

    # Sharp fierce anime bangs framing hunter eyes!
    bang_specs = [
        (-0.088, 0.172, -0.016), (-0.052, 0.115, -0.008), (-0.014, 0.128, 0.00),
        ( 0.024, 0.106,  0.008), ( 0.060, 0.148,  0.016), ( 0.092, 0.195, 0.016),
    ]
    for bi, (bx, drop, tilt) in enumerate(bang_specs):
        pts, ws, ths = [], [], []
        for k in range(11):
            u = k / 10.0
            x = hc.x + bx * (0.30 + 0.70 * u) + tilt * u
            y = hc.y - hr.y * (0.34 + 0.80 * math.sin(u * math.pi * 0.58)) + 0.022 * u * u
            z = crown.z - 0.004 - drop * (u ** 1.15)
            pts.append((x, y, z))
            ws.append(max(0.0035, 0.026 * (1.0 - 0.78 * u * u)))
            ths.append(max(0.0030, 0.012 * (1.0 - 0.72 * u * u)))
        objs.append(build_sculpted_hair_lock(f"RoninBang_{bi}", pts, ws, ths, hair_mat))
    return objs


# ─────────────────────────────────────────────────────────────────────────────
# 8. Smooth Armature Skinning
# ─────────────────────────────────────────────────────────────────────────────

def bind_to_armature(mesh_obj, arm_obj, bone_weights_fn):
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    vgroups = {b.name: mesh_obj.vertex_groups.new(name=b.name) for b in arm_obj.data.bones}
    for v in mesh_obj.data.vertices:
        wmap = bone_weights_fn(v.co)
        tot = sum(wmap.values())
        if tot <= 1e-6:
            vgroups["hips"].add([v.index], 1.0, "REPLACE")
        else:
            for bname, w in wmap.items():
                if w > 0.001 and bname in vgroups:
                    vgroups[bname].add([v.index], w / tot, "REPLACE")


def make_torso_garment_weights_fn(m):
    """Weights ONLY torso & legs (ZERO arm bones!) so coats, skirts, bodices & sashes NEVER stretch toward raised hands!"""
    hip_z, neck_z, head_z = m["hip_z"], m["neck_z"], m["head_z"]

    def weights(co: Vector):
        x, y, z = co.x, co.y, co.z
        suf = "L" if x >= 0.0 else "R"
        if z > neck_z - 0.015:
            w_neck = smoothstep(neck_z - 0.015, neck_z + 0.035, z)
            return {"neck": w_neck, "chest": 1.0 - w_neck}
        if z >= hip_z - 0.05:
            w_chest = smoothstep(hip_z + 0.22, hip_z + 0.36, z)
            w_spine = smoothstep(hip_z + 0.04, hip_z + 0.18, z) * (1.0 - w_chest)
            w_hips = max(0.0, 1.0 - w_spine - w_chest)
            return {"hips": w_hips, "spine": w_spine, "chest": w_chest}
        # Skirt / long coat tails smoothly follow hips + subtle thigh follow
        w_hip = smoothstep(hip_z - 0.32, hip_z - 0.02, z)
        return {"hips": 0.65 + 0.35 * w_hip, f"thigh{suf}": 0.35 * (1.0 - w_hip)}
    return weights


def make_body_weights_fn(m, is_f: bool):
    sh_x, sh_z = m["sh_x"], m["sh_z"]
    wr_x, wr_z = m["wr_x"], m["wr_z"]
    hip_z, neck_z, head_z = m["hip_z"], m["neck_z"], m["head_z"]

    def weights(co: Vector):
        x, y, z = co.x, co.y, co.z
        ax = abs(x)
        suf = "L" if x >= 0.0 else "R"

        if z > neck_z - 0.025 and ax < 0.145:
            w_head = smoothstep(head_z - 0.025, head_z + 0.035, z)
            w_neck = smoothstep(neck_z - 0.02, neck_z + 0.03, z) * (1.0 - w_head)
            w_chest = max(0.0, 1.0 - w_head - w_neck)
            return {"head": w_head, "neck": w_neck, "chest": w_chest}

        p_sh = Vector((sh_x if x >= 0 else -sh_x, 0.0, sh_z))
        p_wr = Vector((wr_x if x >= 0 else -wr_x, 0.0, wr_z))
        arm_vec = p_wr - p_sh
        t_arm = (co - p_sh).dot(arm_vec) / max(1e-5, arm_vec.length_squared)
        arm_proj = p_sh + arm_vec * max(0.0, min(1.30, t_arm))
        d_arm = (co - arm_proj).length
        # Clean radial arm-tube separation: hips are always d_arm > 0.115 & ax < 0.175,
        # while EVERY arm/sleeve/thumb/finger vertex has d_arm < 0.088 and gets 100% pure arm weight below shoulder!
        max_d_arm = 0.088 if is_f else 0.105
        is_lower_arm_safe = (t_arm >= 0.20 and ax > (0.168 if is_f else 0.215))
        is_shoulder_zone = (t_arm < 0.20 and ax > sh_x - 0.035)
        if d_arm < max_d_arm and z > wr_z - 0.18 and z < sh_z + 0.085 and (is_lower_arm_safe or is_shoulder_zone):
            w_arm = max(smoothstep(sh_x - 0.035, sh_x + 0.025, ax), smoothstep(0.14, 0.32, t_arm))
            w_hand = smoothstep(0.86, 1.02, t_arm)
            w_el = smoothstep(0.42, 0.62, t_arm) * (1.0 - w_hand)
            w_sh = max(0.0, 1.0 - w_el - w_hand)
            return {
                f"shoulder{suf}": w_arm * w_sh,
                f"elbow{suf}": w_arm * w_el,
                f"hand{suf}": w_arm * w_hand,
                "chest": 1.0 - w_arm,
            }

        if z >= hip_z - 0.04:
            w_chest = smoothstep(hip_z + 0.22, hip_z + 0.36, z)
            w_spine = smoothstep(hip_z + 0.04, hip_z + 0.18, z) * (1.0 - w_chest)
            w_hips = max(0.0, 1.0 - w_spine - w_chest)
            return {"hips": w_hips, "spine": w_spine, "chest": w_chest}

        w_foot = smoothstep(0.14, 0.05, z)
        w_knee = smoothstep(0.55, 0.42, z) * (1.0 - w_foot)
        w_thigh = max(0.0, 1.0 - w_knee - w_foot)
        w_hip = smoothstep(hip_z - 0.14, hip_z - 0.02, z)
        return {
            "hips": w_hip * 0.5,
            f"thigh{suf}": (1.0 - w_hip * 0.5) * w_thigh,
            f"knee{suf}": (1.0 - w_hip * 0.5) * w_knee,
            f"foot{suf}": (1.0 - w_hip * 0.5) * w_foot,
        }
    return weights


def bind_rigid(mesh_obj, arm_obj, bone_name: str):
    bind_to_armature(mesh_obj, arm_obj, lambda _co: {bone_name: 1.0})


def add_wrist_cuffs(all_body_objs, m, is_f: bool, cuff_mat, gold_mat=None, t_pos=0.90, length=0.055):
    sh_x, sh_z, wr_x, wr_z = m["sh_x"], m["sh_z"], m["wr_x"], m["wr_z"]
    for side, suf in ((1.0, "L"), (-1.0, "R")):
        p_sh = Vector((side * sh_x, 0.004, sh_z))
        p_wr = Vector((side * wr_x, -0.008, wr_z))
        d = (p_wr - p_sh).normalized()
        L = (p_wr - p_sh).length
        c0 = p_sh + d * (L * t_pos - length * 0.5)
        c1 = p_sh + d * (L * t_pos + length * 0.5)
        r = 0.029 if is_f else 0.044
        all_body_objs.append(build_limb_sleeve_cuff(f"WristCuff_{suf}", c0, c1, r * 1.06, r * 0.96, cuff_mat, 0.006))
        if gold_mat:
            g0 = c1 - d * 0.014
            all_body_objs.append(build_limb_sleeve_cuff(f"WristGold_{suf}", g0, g0 + d * 0.012, r * 1.09, r * 1.07, gold_mat, 0.005))


# ─────────────────────────────────────────────────────────────────────────────
# 9. Build All 6 High-Craft V5 Characters!
# ─────────────────────────────────────────────────────────────────────────────

def build_hero(hid: int):
    clear_scene()
    is_f = hid in (2, 3, 4, 99)
    arm_obj, m = create_armature(is_f)
    body_w_fn = make_body_weights_fn(m, is_f)
    garment_w_fn = make_torso_garment_weights_fn(m)

    sh_x, sh_z = m["sh_x"], m["sh_z"]
    el_x, el_z = m["el_x"], m["el_z"]
    wr_x, wr_z = m["wr_x"], m["wr_z"]
    hip_z, neck_z, head_z = m["hip_z"], m["neck_z"], m["head_z"]

    gold_mat = make_mat("GoldMetal", "#E8C350", roughness=0.18, metallic=0.94, spec=0.80)
    ruby_mat = make_mat("RubyGem", "#DC143C", roughness=0.12, metallic=0.10, emission_hex="#FF1E44", emission_strength=0.55)
    diamond_mat = make_mat("Diamond", "#F4FBFF", roughness=0.05, metallic=0.10, emission_hex="#E0F4FF", emission_strength=0.90)

    all_body_objs = []      # BodyBase + arm cuffs/sleeves/shoes (gets arm weights)
    all_garment_objs = []   # Jackets, skirts, bodices, belts, katana (ZERO arm weights!)
    all_head_objs = []
    all_hand_objs = []

    if hid == 0:
        # ══ 0 龙哥 — Commanding Macau Syndicate Godfather (Yakuza/Boss Presence!) ══
        skin_hex = "#E2B594"
        skin_tex = paint_body_skin_texture("BodySkin0", skin_hex, is_f=False)
        skin_mat = make_mat("Skin0", "#FFFFFF", roughness=0.72, spec=0.20, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face0", skin_hex, "#E8961E", "#121014", "#9E5E52", is_f=False,
            fierce=True, scar=True, smirk=True, stubble=True, iris_accent_hex="#FFD55A"
        )
        face_mat = make_mat("FaceMat0", "#FFFFFF", roughness=0.68, spec=0.32,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.45)
        hair_tex = paint_hair_gradient("HairTex0", "#0E0C10", "#1E1A22", "#121016")
        hair_mat = make_mat("Hair0", "#FFFFFF", roughness=0.48, sheen=0.38, spec=0.38, image_tex=hair_tex)
        suit_tex = paint_fabric_texture("SuitTex0", "#F5F0E6", "#DDD3BE", pattern="pinstripe", gold_hex="#D4AF37")
        suit_mat = make_mat("Suit0", "#FFFFFF", roughness=0.58, sheen=0.42, image_tex=suit_tex)
        shirt_mat = make_mat("Shirt0", "#141118", roughness=0.64, sheen=0.35)
        pant_mat = make_mat("Pant0", "#19171F", roughness=0.62, sheen=0.28)
        crimson_mat = make_mat("Tie0", "#C41828", roughness=0.38, sheen=0.65)
        shoe_mat = make_mat("Shoe0", "#120F14", roughness=0.22, coat=0.40)

        # Clean muscular bare chest + crisp black silk dress shirt worn INSIDE commanding white Godfather coat!
        body, shoes = build_seamless_body_v5(
            m, False, skin_mat, torso_mat=skin_mat, sleeve_mat=suit_mat,
            pant_mat=pant_mat, shoe_mat=shoe_mat,
            bare_chest=True, sleeve_start_t=-0.12, sleeve_end_t=0.90
        )
        all_body_objs += [body] + shoes
        add_wrist_cuffs(all_body_objs, m, False, suit_mat, gold_mat=gold_mat, t_pos=0.90, length=0.062)

        # Tailored Deep-V Unbuttoned Black Silk Dress Shirt tucked cleanly below belt (ZERO sawtooth, sharp V-neck!)
        sbm = bmesh.new()
        s_segs = 48
        s_levels = [
            (hip_z - 0.065, 0.148, 0.118, 0.0),
            (hip_z + 0.050, 0.144, 0.116, 0.0),
            (hip_z + 0.180, 0.150, 0.120, 0.0),
            (sh_z - 0.130,  0.178, 0.138, 0.35),
            (sh_z + 0.015,  0.166, 0.126, 1.0),
        ]
        s_rings = []
        for z, rx, ry, v_w in s_levels:
            ring = []
            for s in range(s_segs):
                a = 2.0 * math.pi * s / s_segs
                da_front = math.atan2(math.sin(a + math.pi * 0.5), math.cos(a + math.pi * 0.5))
                # Sharp commanding unbuttoned V-neck down to solar plexus!
                v_dip = -0.265 * max(0.0, 1.0 - abs(da_front) / 0.72) ** 1.35
                ring.append(sbm.verts.new((math.cos(a) * rx, 0.004 + math.sin(a) * ry, z + v_dip * v_w)))
            s_rings.append(ring)
        for r in range(len(s_rings) - 1):
            for s in range(s_segs):
                sn = (s + 1) % s_segs
                sbm.faces.new((s_rings[r][s], s_rings[r][sn], s_rings[r + 1][sn], s_rings[r + 1][s]))
        vest_s = create_mesh_obj("BossSilkInnerShirt", sbm, shirt_mat)
        sv = vest_s.modifiers.new("Solidify", "SOLIDIFY")
        sv.thickness = 0.008
        sv.offset = 1.0
        bpy.context.view_layer.objects.active = vest_s
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(vest_s)
        all_garment_objs.append(vest_s)

        # Sculpted Black Leather Godfather Waist Belt hiding shirt-to-trouser seam cleanly!
        belt = build_sculpted_loft("BossLeatherBelt", [
            (hip_z - 0.032, 0.156, 0.126, 0.004, 0.0),
            (hip_z + 0.022, 0.154, 0.124, 0.004, 0.0),
        ], segs=40, mat=shoe_mat)
        sb = belt.modifiers.new("Solidify", "SOLIDIFY")
        sb.thickness = 0.009
        sb.offset = 1.0
        bpy.context.view_layer.objects.active = belt
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(belt)
        all_garment_objs.append(belt)

        # Commanding Long White Pinstripe Godfather Trench-Blazer with Broad Peaked Lapels (cleanly outside shirt!)
        all_garment_objs += build_tailored_open_jacket(
            "BossGodfatherCoat", m, False, suit_mat, trim_mat=suit_mat,
            hem_z=0.56, open_w_top=0.088, open_w_bot=0.095, collar_h=0.068, lapel_w=0.072,
            wrap_shoulders=True, dramatic_flare=0.048
        )

        # Heavy 24K Gold Cuban-Link Boss Necklace encircling neck + Circular Dragon Medallion + Belt Buckle!
        gbm = bmesh.new()
        chain_pts = []
        for k in range(28):
            a = -math.pi * 0.5 + (k / 28.0) * math.tau
            da_front = math.atan2(math.sin(a + math.pi * 0.5), math.cos(a + math.pi * 0.5))
            front_m = math.exp(-((da_front / 0.92) ** 2))
            cx = math.cos(a) * (0.082 + 0.010 * front_m)
            cy = -0.010 + math.sin(a) * (0.082 + 0.062 * front_m)
            cz = neck_z + 0.012 - 0.130 * front_m
            chain_pts.append(Vector((cx, cy, cz)))
        for k in range(28):
            add_capsule_bm(gbm, chain_pts[k], chain_pts[(k + 1) % 28], 0.0086, 0.0086, segs=10, rings=2)
        # Embossed Heavy Gold Coin Medallion hanging cleanly in front of sternum
        add_ellipsoid_bm(gbm, Vector((0.0, -0.154, neck_z - 0.140)), Vector((0.026, 0.007, 0.026)))
        # Double-breasted gold blazer buttons
        for sx in (-1.0, 1.0):
            for bz in (hip_z + 0.06, hip_z + 0.14, hip_z + 0.22):
                add_ellipsoid_bm(gbm, Vector((sx * 0.106, -0.146, bz)), Vector((0.011, 0.008, 0.011)))
        # Rectangular 24K Gold Godfather Belt Buckle
        bmesh.ops.create_cube(gbm, size=1.0, matrix=Matrix.Translation((0.0, -0.132, hip_z - 0.005)) @ Matrix.Diagonal((0.068, 0.016, 0.042, 1.0)))
        all_garment_objs.append(create_mesh_obj("BossGoldChainAndAcc", gbm, gold_mat))

        pbm = bmesh.new()
        add_ellipsoid_bm(pbm, Vector((0.132, -0.138, sh_z - 0.098)), Vector((0.026, 0.008, 0.016)), rot_euler=(0, 0, -0.2))
        all_garment_objs.append(create_mesh_obj("PocketSquare", pbm, crimson_mat))

        # Head + High Commanding Godfather Pompadour + Thick Glowing Cuban Cigar!
        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head0", head_z, False, face_mat, skin_mat, fierce=True
        )
        all_head_objs += [head_obj] + ears + build_boss_pompadour_hair(hc, hr, hair_mat)

        cig_mat = make_mat("CigarBody", "#442410", roughness=0.72)
        ash_mat = make_mat("CigarAsh", "#585250", roughness=0.88)
        emb_mat = make_mat("CigarEmber", "#FF4E0A", roughness=0.30, emission_hex="#FF3D00", emission_strength=3.6)
        cbm = bmesh.new()
        p_c0 = Vector((-0.026, hc.y - hr.y * 0.94, hc.z - 0.074))
        p_c_ash = p_c0 + Vector((-0.048, -0.050, -0.008))
        p_c1 = p_c0 + Vector((-0.058, -0.060, -0.010))
        add_capsule_bm(cbm, p_c0, p_c_ash, 0.0070, 0.0076)
        all_head_objs.append(create_mesh_obj("Cigar", cbm, cig_mat))
        abm = bmesh.new()
        add_capsule_bm(abm, p_c_ash, p_c1, 0.0074, 0.0058)
        all_head_objs.append(create_mesh_obj("CigarAshTip", abm, ash_mat))
        ebm = bmesh.new()
        add_ellipsoid_bm(ebm, p_c_ash + Vector((-0.003, -0.003, -0.001)), Vector((0.0078, 0.0078, 0.0078)))
        all_head_objs.append(create_mesh_obj("CigarEmber", ebm, emb_mat))

    elif hid == 1:
        # ══ 1 刃 — Ripped Irezumi-Tattooed Ronin Swordsman (修罗刺青!) ══
        skin_hex = "#E0B89A"
        skin_tex = paint_body_skin_texture("BodySkin1", skin_hex, is_f=False, irezumi=True)
        skin_mat = make_mat("Skin1", "#FFFFFF", roughness=0.72, spec=0.20, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face1", skin_hex, "#E81830", "#121724", "#9E5D55", is_f=False,
            fierce=True, smirk=True, iris_accent_hex="#FF6A78"
        )
        face_mat = make_mat("FaceMat1", "#FFFFFF", roughness=0.68, spec=0.32,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.45)
        hair_tex = paint_hair_gradient("HairTex1", "#0D121E", "#1A2438", "#0F1624")
        hair_mat = make_mat("Hair1", "#FFFFFF", roughness=0.48, sheen=0.38, spec=0.38, image_tex=hair_tex)
        haori_tex = paint_fabric_texture("HaoriTex1", "#162440", "#325288", pattern="haori", gold_hex="#E2BC4B")
        haori_mat = make_mat("Haori1", "#FFFFFF", roughness=0.60, sheen=0.48, image_tex=haori_tex)
        lapel_mat = make_mat("HaoriLapel1", "#0F182C", roughness=0.56, sheen=0.52)
        obi_tex = paint_fabric_texture("ObiTex1", "#A01424", "#D21E34", pattern="brocade", gold_hex="#E8C350")
        obi_mat = make_mat("Obi1", "#FFFFFF", roughness=0.48, sheen=0.64, image_tex=obi_tex)
        pant_mat = make_mat("Hakama1", "#131620", roughness=0.64, sheen=0.25)
        shoe_mat = make_mat("Tabi1", "#101116", roughness=0.52)
        scar_mat = make_mat("ChestScar1", "#A81620", roughness=0.52)
        crimson_mat = make_mat("CrimsonTie1", "#C4182C", roughness=0.44, sheen=0.60)

        body, shoes = build_seamless_body_v5(
            m, False, skin_mat, torso_mat=skin_mat, sleeve_mat=haori_mat,
            pant_mat=pant_mat, shoe_mat=shoe_mat,
            sleeve_start_t=-0.12, sleeve_end_t=0.86, bare_chest=True
        )
        all_body_objs += [body] + shoes
        add_wrist_cuffs(all_body_objs, m, False, lapel_mat, gold_mat=gold_mat, t_pos=0.86, length=0.072)

        # Flowing Open Samurai Haori showing full ripped chest, triple scar & Irezumi tattoo!
        all_garment_objs += build_tailored_open_jacket(
            "RoninHaori", m, False, haori_mat, trim_mat=lapel_mat,
            hem_z=0.54, open_w_top=0.095, open_w_bot=0.110, collar_h=0.056, lapel_w=0.054,
            wrap_shoulders=True, dramatic_flare=0.055
        )

        # Wide Crimson-and-Gold Brocade Obi + Braided Gold Sageo Cord!
        obi = build_sculpted_loft("CrimsonObi", [
            (hip_z - 0.045, 0.148, 0.120, 0.004, 0.0),
            (hip_z + 0.045, 0.142, 0.116, 0.004, 0.0),
            (hip_z + 0.135, 0.146, 0.118, 0.004, 0.0),
        ], segs=44, mat=obi_mat)
        s_obi = obi.modifiers.new("Solidify", "SOLIDIFY")
        s_obi.thickness = 0.013
        bpy.context.view_layer.objects.active = obi
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(obi)
        all_garment_objs.append(obi)

        # Raised triple claw scar on left pec (complementing Irezumi tattoo on right pec!)
        sbm = bmesh.new()
        for k in (-1, 0, 1):
            off = k * 0.018
            add_capsule_bm(sbm, Vector((0.032 + off, -0.124, sh_z - 0.068)),
                           Vector((0.078 + off, -0.124, sh_z - 0.162)), 0.0038, 0.0028)
        all_garment_objs.append(create_mesh_obj("ChestScars", sbm, scar_mat))

        # Authentic Long Curved Katana at Left Hip (ready for Iaijutsu draw!)
        saya_mat = make_mat("SayaBlack", "#100F16", roughness=0.18, coat=0.55)
        hilt_mat = make_mat("TsukaCrimson", "#B81628", roughness=0.54)
        kbm = bmesh.new()
        p_t = Vector((0.185, -0.055, hip_z + 0.08))
        p_saya_end = Vector((0.235, 0.28, hip_z - 0.46))
        add_capsule_bm(kbm, p_t, p_saya_end, 0.019, 0.015, sx0=0.72, sy0=1.28, sx1=0.68, sy1=1.20)
        all_garment_objs.append(create_mesh_obj("KatanaSaya", kbm, saya_mat))
        hbm = bmesh.new()
        add_capsule_bm(hbm, p_t, p_t + Vector((-0.028, -0.145, 0.225)), 0.017, 0.016, sx0=0.78, sy0=1.20, sx1=0.76, sy1=1.18)
        all_garment_objs.append(create_mesh_obj("KatanaHilt", hbm, hilt_mat))
        gbm = bmesh.new()
        add_ellipsoid_bm(gbm, p_t, Vector((0.042, 0.042, 0.009)), rot_euler=(0.55, -0.15, 0))
        all_garment_objs.append(create_mesh_obj("KatanaTsuba", gbm, gold_mat))

        # Head + Windswept Samurai Hair & High Warrior Ponytail + Gold Ear Cuff!
        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head1", head_z, False, face_mat, skin_mat, fierce=True,
            gold_mat=gold_mat, earring_style="samurai_cuff"
        )
        all_head_objs += [head_obj] + ears + build_ronin_samurai_hair(hc, hr, hair_mat, crimson_mat)

    elif hid == 2:
        # ══ 2 蝶姐 — Alluring Keyhole-Cutout & High-Slit Silk Qipao Femme Fatale ══
        skin_hex = "#F5D2C0"
        skin_tex = paint_body_skin_texture(
            "BodySkin2", skin_hex, is_f=True, stockings=True, garter_hex="#C4142E", stocking_top_v=0.455
        )
        skin_mat = make_mat("Skin2", "#FFFFFF", roughness=0.70, spec=0.22, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face2", skin_hex, "#E81642", "#160E16", "#C81034", is_f=True,
            sultry=True, mole=True, smirk=True, iris_accent_hex="#FF7CA8"
        )
        face_mat = make_mat("FaceMat2", "#FFFFFF", roughness=0.66, spec=0.35,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.42)
        hair_tex = paint_hair_gradient("HairTex2", "#0D0A10", "#1E1622", "#100C14")
        hair_mat = make_mat("Hair2", "#FFFFFF", roughness=0.44, sheen=0.42, spec=0.38, image_tex=hair_tex)
        dress_tex = paint_fabric_texture("QipaoTex2", "#150E18", "#A4122B", pattern="brocade", gold_hex="#E8C350")
        dress_mat = make_mat("Qipao2", "#FFFFFF", roughness=0.46, sheen=0.66, image_tex=dress_tex)
        crimson_mat = make_mat("CrimsonSilk2", "#C0142C", roughness=0.38, sheen=0.72)
        shoe_mat = make_mat("Heel2", "#B81228", roughness=0.18, coat=0.55)

        # Bare sculpted upper chest & legs (with painted lace-top stockings!) under our couture keyhole Qipao & high-slit skirt!
        body, shoes = build_seamless_body_v5(
            m, True, skin_mat, torso_mat=skin_mat, sleeve_mat=skin_mat,
            pant_mat=skin_mat, shoe_mat=shoe_mat,
            bare_chest=True, bust_glam=1.14
        )
        all_body_objs += [body] + shoes

        # Form-fitting Plunging Sweetheart Black-and-Gold Brocade Qipao Bodice!
        all_garment_objs += build_sculpted_corset_bodice("QipaoBodice", m, dress_mat, gold_mat, plunge_depth=0.054, top_offset=-0.068)

        # High Gold-Trimmed Mandarin Qipao Choker Collar + Gold Keyhole Straps framing cleavage!
        col = build_sculpted_loft("MandarinCollar", [
            (neck_z + 0.008, 0.052, 0.050, 0.004, 0.0),
            (neck_z + 0.056, 0.048, 0.048, 0.004, 0.0),
        ], segs=32, mat=dress_mat)
        s_c = col.modifiers.new("Solidify", "SOLIDIFY")
        s_c.thickness = 0.006
        bpy.context.view_layer.objects.active = col
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(col)
        all_garment_objs.append(col)

        gbm = bmesh.new()
        for k in range(22):
            a0, a1 = 2 * math.pi * k / 22, 2 * math.pi * (k + 1) / 22
            add_capsule_bm(gbm, Vector((math.cos(a0) * 0.052, 0.004 + math.sin(a0) * 0.052, neck_z + 0.055)),
                           Vector((math.cos(a1) * 0.052, 0.004 + math.sin(a1) * 0.052, neck_z + 0.055)), 0.0042, 0.0042)
        for side in (-1.0, 1.0):
            add_capsule_bm(gbm, Vector((side * 0.036, -0.048, neck_z + 0.012)),
                           Vector((side * 0.095, -0.112, sh_z - 0.062)), 0.0055, 0.0055)
        all_garment_objs.append(create_mesh_obj("QipaoKeyholeGold", gbm, gold_mat))

        # Detached Sculpted Crimson Silk Flared Bell-Sleeves (bare alluring shoulders!)
        for side, suf in ((1.0, "L"), (-1.0, "R")):
            p_el = Vector((side * el_x, 0.008, el_z))
            p_wr = Vector((side * wr_x, -0.008, wr_z))
            d_arm = (p_wr - p_el).normalized()
            all_body_objs.append(build_limb_sleeve_cuff(f"BellTopGold_{suf}", p_el - d_arm * 0.045, p_el - d_arm * 0.025, 0.039, 0.040, gold_mat, 0.005))
            all_body_objs.append(build_limb_sleeve_cuff(f"BellSleeve_{suf}", p_el - d_arm * 0.035, p_wr + d_arm * 0.01, 0.038, 0.068, crimson_mat, 0.007))
            all_body_objs.append(build_limb_sleeve_cuff(f"BellGold_{suf}", p_wr - d_arm * 0.006, p_wr + d_arm * 0.012, 0.066, 0.072, gold_mat, 0.005))

        # High-Slit Brocade Qipao Skirt revealing lace-top thigh-high stocking + Crimson Sash!
        all_garment_objs.append(build_tailored_skirt(
            "QipaoSlitSkirt", hip_z + 0.085, hip_z, 0.34, 0.106, 0.092, 0.215, 0.185,
            dress_mat, pleat_n=8, pleat_amp=0.018, high_slit_side=1.0
        ))
        sash = build_sculpted_loft("CrimsonWaistSash", [
            (hip_z + 0.035, 0.122, 0.102, 0.004, 0.0),
            (hip_z + 0.105, 0.106, 0.092, 0.004, 0.0),
        ], segs=40, mat=crimson_mat)
        s_s = sash.modifiers.new("Solidify", "SOLIDIFY")
        s_s.thickness = 0.009
        bpy.context.view_layer.objects.active = sash
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(sash)
        all_garment_objs.append(sash)

        # Signature Prop: Sculpted Gilded Crimson-Butterfly Folding Fan in Right Hand!
        fan_p = Vector((-(wr_x + 0.010), -0.048, wr_z - 0.055))
        fbm = bmesh.new()
        fgbm = bmesh.new()
        for fi in range(-4, 5):
            ang = fi * 0.22
            p_end = fan_p + Vector((math.sin(ang) * 0.155, -0.025, math.cos(ang) * 0.155))
            add_capsule_bm(fgbm, fan_p, p_end, 0.0032, 0.0022, segs=8, rings=2)
            if fi < 4:
                ang2 = (fi + 1) * 0.22
                q0 = fan_p + Vector((math.sin(ang) * 0.06, -0.022, math.cos(ang) * 0.06))
                q1 = fan_p + Vector((math.sin(ang2) * 0.06, -0.022, math.cos(ang2) * 0.06))
                q2 = fan_p + Vector((math.sin(ang2) * 0.152, -0.025, math.cos(ang2) * 0.152))
                q3 = fan_p + Vector((math.sin(ang) * 0.152, -0.025, math.cos(ang) * 0.152))
                fbm.faces.new([fbm.verts.new(p) for p in (q0, q1, q2, q3)])
        fan_silk = create_mesh_obj("ButterflyFanSilk", fbm, crimson_mat)
        sf = fan_silk.modifiers.new("Solidify", "SOLIDIFY")
        sf.thickness = 0.004
        bpy.context.view_layer.objects.active = fan_silk
        bpy.ops.object.modifier_apply(modifier="Solidify")
        all_hand_objs.append((fan_silk, "handR"))
        all_hand_objs.append((create_mesh_obj("ButterflyFanRibs", fgbm, gold_mat), "handR"))

        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head2", head_z, True, face_mat, skin_mat, sultry=True,
            gold_mat=gold_mat, earring_style="tassel", gem_mat=ruby_mat
        )
        all_head_objs += [head_obj] + ears + build_geisha_updo_hair(hc, hr, hair_mat, gold_mat, crimson_mat)

    elif hid == 3:
        # ══ 3 红玫 — Ultra-Glamorous Scarlet Rose Dual-Pistol Femme Fatale! ══
        skin_hex = "#F5D4C4"
        skin_tex = paint_body_skin_texture(
            "BodySkin3", skin_hex, is_f=True, stockings=True, garter_hex="#DC143C", stocking_top_v=0.485
        )
        skin_mat = make_mat("Skin3", "#FFFFFF", roughness=0.70, spec=0.22, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face3", skin_hex, "#F2AE1A", "#761220", "#D41234", is_f=True,
            sultry=True, smirk=True, iris_accent_hex="#FFF088"
        )
        face_mat = make_mat("FaceMat3", "#FFFFFF", roughness=0.66, spec=0.35,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.42)
        hair_tex = paint_hair_gradient("HairTex3", "#700F1E", "#B21E34", "#861426")
        hair_mat = make_mat("Hair3", "#FFFFFF", roughness=0.46, sheen=0.42, spec=0.38, image_tex=hair_tex)
        coat_tex = paint_fabric_texture("CoatTex3", "#BA1428", "#880C1C", pattern="pleats", gold_hex="#E8C350")
        coat_mat = make_mat("Coat3", "#FFFFFF", roughness=0.52, sheen=0.55, image_tex=coat_tex)
        bustier_tex = paint_fabric_texture("BustierTex3", "#16121A", "#2C2234", pattern="corset_lace", gold_hex="#E8C350")
        corset_mat = make_mat("Corset3", "#FFFFFF", roughness=0.36, sheen=0.55, image_tex=bustier_tex)
        boot_mat = make_mat("Boot3", "#16121A", roughness=0.24, coat=0.45)
        gun_dark = make_mat("GunGrip3", "#1C1C24", roughness=0.36, metallic=0.60)

        # Bare sculpted décolletage + thighs with painted lace-top stockings + tall black heeled boots below knee!
        body, shoes = build_seamless_body_v5(
            m, True, skin_mat, torso_mat=skin_mat, sleeve_mat=coat_mat,
            pant_mat=boot_mat, shoe_mat=boot_mat, glove_mat=boot_mat,
            bare_chest=True, bust_glam=1.14, pant_cut_z=0.54,
            sleeve_start_t=-0.06, sleeve_end_t=0.86, glove_start_t=0.86, glove_end_t=1.40
        )
        all_body_objs += [body] + shoes
        add_wrist_cuffs(all_body_objs, m, True, boot_mat, gold_mat=gold_mat, t_pos=0.86, length=0.056)

        # Smooth gold-rimmed thigh-high leather boot cuffs capping knee transition cleanly!
        for side, suf in ((1.0, "L"), (-1.0, "R")):
            bx = side * (m["hip_x"] + 0.004)
            all_body_objs.append(build_limb_sleeve_cuff(f"BootTop_{suf}", Vector((bx, -0.004, 0.50)), Vector((bx, -0.004, 0.56)), 0.050, 0.055, boot_mat, 0.006))
            all_body_objs.append(build_limb_sleeve_cuff(f"BootGold_{suf}", Vector((bx, -0.004, 0.545)), Vector((bx, -0.004, 0.565)), 0.056, 0.056, gold_mat, 0.005))

        # Alluring Plunging Sweetheart Black-Leather & Gold Bustier Corset!
        all_garment_objs += build_sculpted_corset_bodice("AssassinBustier", m, corset_mat, gold_mat, plunge_depth=0.056, top_offset=-0.068)

        # Cropped Scarlet Military Bolero Jacket with Sculpted Gold Epaulettes & 3D Rose Corsage!
        all_garment_objs += build_tailored_open_jacket(
            "ScarletBolero", m, True, coat_mat, trim_mat=coat_mat,
            hem_z=hip_z + 0.16, open_w_top=0.088, open_w_bot=0.098, collar_h=0.044, lapel_w=0.036, wrap_shoulders=True
        )

        # Asymmetric High-Low Ruffled Scarlet Mini-Skirt (short front showing stockings, flowing train back!)
        all_garment_objs.append(build_tailored_skirt(
            "RoseHighLowSkirt", hip_z + 0.065, hip_z, 0.42, 0.106, 0.092, 0.285, 0.250,
            coat_mat, pleat_n=22, pleat_amp=0.072, high_low_front=0.22
        ))

        gbm = bmesh.new()
        for side in (-1.0, 1.0):
            add_capsule_bm(gbm, Vector((side * 0.092, 0.004, sh_z + 0.048)),
                           Vector((side * (sh_x + 0.022), 0.004, sh_z + 0.036)), 0.016, 0.022,
                           sx0=1.0, sy0=1.4, sx1=1.0, sy1=1.5)
        add_ellipsoid_bm(gbm, Vector((0, -0.102, hip_z + 0.085)), Vector((0.028, 0.010, 0.022)))
        all_garment_objs.append(create_mesh_obj("RoseGoldAcc", gbm, gold_mat))

        rbm = bmesh.new()
        rc = Vector((0.105, -0.126, sh_z - 0.065))
        add_ellipsoid_bm(rbm, rc, Vector((0.016, 0.012, 0.016)))
        for k in range(6):
            a = 2 * math.pi * k / 6
            add_ellipsoid_bm(rbm, rc + Vector((math.cos(a) * 0.016, -0.004, math.sin(a) * 0.016)),
                             Vector((0.012, 0.007, 0.012)), rot_euler=(0.3, 0, a))
        all_garment_objs.append(create_mesh_obj("RoseCorsage", rbm, ruby_mat))

        # Dual Engraved Gilded Semi-Auto Pistols in Hands!
        for side, suf in ((1.0, "L"), (-1.0, "R")):
            hx, hz = side * (wr_x + 0.012), wr_z - 0.056
            pbm = bmesh.new()
            add_capsule_bm(pbm, Vector((hx, -0.010, hz)), Vector((hx, -0.172, hz - 0.010)),
                           0.014, 0.012, sx0=0.72, sy0=1.20, sx1=0.68, sy1=1.12)
            all_hand_objs.append((create_mesh_obj(f"GoldSlide_{suf}", pbm, gold_mat), f"hand{suf}"))
            dbm = bmesh.new()
            add_capsule_bm(dbm, Vector((hx, -0.024, hz - 0.005)), Vector((hx, 0.004, hz - 0.088)),
                           0.012, 0.011, sx0=0.72, sy0=1.25, sx1=0.70, sy1=1.20)
            all_hand_objs.append((create_mesh_obj(f"GunGrip_{suf}", dbm, gun_dark), f"hand{suf}"))

        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head3", head_z, True, face_mat, skin_mat, sultry=True,
            gold_mat=gold_mat, earring_style="hoop_ruby"
        )
        all_head_objs += [head_obj] + ears + build_sleek_bob_hair(hc, hr, hair_mat)

    elif hid == 4:
        # ══ 4 莉莎 — Glamorous Macau VIP Casino Bunny/Showgirl Dealer! ══
        skin_hex = "#F6D6C6"
        skin_tex = paint_body_skin_texture(
            "BodySkin4", skin_hex, is_f=True, stockings=True, garter_hex="#C8142C", stocking_top_v=0.470
        )
        skin_mat = make_mat("Skin4", "#FFFFFF", roughness=0.70, spec=0.22, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face4", skin_hex, "#14B884", "#642E1C", "#DC264C", is_f=True,
            sultry=False, smirk=True, iris_accent_hex="#88FFD8"
        )
        face_mat = make_mat("FaceMat4", "#FFFFFF", roughness=0.66, spec=0.35,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.42)
        hair_tex = paint_hair_gradient("HairTex4", "#4E2214", "#864226", "#5E2A18")
        hair_mat = make_mat("Hair4", "#FFFFFF", roughness=0.44, sheen=0.44, spec=0.38, image_tex=hair_tex)
        white_mat = make_mat("TuxWhite4", "#FAF7F2", roughness=0.58, sheen=0.40)
        corset_tex = paint_fabric_texture("CasinoCorsetTex4", "#BD122A", "#880B1C", pattern="brocade", gold_hex="#E8C350")
        corset_mat = make_mat("CasinoCorset4", "#FFFFFF", roughness=0.42, sheen=0.68, image_tex=corset_tex)
        skirt_tex = paint_fabric_texture("SkirtTex4", "#15141C", "#24222D", pattern="pleats")
        skirt_mat = make_mat("Skirt4", "#FFFFFF", roughness=0.56, sheen=0.38, image_tex=skirt_tex)
        bow_mat = make_mat("BowTie4", "#D01630", roughness=0.36, sheen=0.68)
        shoe_mat = make_mat("Heel4", "#141218", roughness=0.18, coat=0.55)

        # Bare sculpted shoulders, arms & upper chest + sheer lace-top stockings on legs!
        body, shoes = build_seamless_body_v5(
            m, True, skin_mat, torso_mat=skin_mat, sleeve_mat=skin_mat,
            pant_mat=skin_mat, shoe_mat=shoe_mat,
            bare_chest=True, bust_glam=1.14
        )
        all_body_objs += [body] + shoes

        # Floating Crisp White Tuxedo Collar + Crimson Satin Bow-Tie + White French Wrist Cuffs with Gold Cufflinks!
        col = build_sculpted_loft("TuxCollar", [
            (neck_z + 0.008, 0.050, 0.048, 0.004, 0.0),
            (neck_z + 0.048, 0.048, 0.048, 0.004, 0.0),
        ], segs=32, mat=white_mat)
        s_c = col.modifiers.new("Solidify", "SOLIDIFY")
        s_c.thickness = 0.006
        bpy.context.view_layer.objects.active = col
        bpy.ops.object.modifier_apply(modifier="Solidify")
        set_smooth(col)
        all_garment_objs.append(col)

        bbm = bmesh.new()
        bc = Vector((0, -0.054, neck_z + 0.022))
        add_ellipsoid_bm(bbm, bc, Vector((0.012, 0.009, 0.010)))
        for sx in (-1.0, 1.0):
            add_ellipsoid_bm(bbm, bc + Vector((sx * 0.030, -0.004, 0.0)), Vector((0.028, 0.008, 0.017)),
                             rot_euler=(0, 0, -sx * 0.18))
        all_garment_objs.append(create_mesh_obj("DealerBowTie", bbm, bow_mat))

        # Crisp White French Tuxedo Wrist Cuffs + Gold Cufflinks on bare wrists!
        add_wrist_cuffs(all_body_objs, m, True, white_mat, gold_mat=gold_mat, t_pos=0.92, length=0.058)

        # Glamorous Plunging Sweetheart Royal-Crimson Satin Casino Corset!
        all_garment_objs += build_sculpted_corset_bodice("CasinoSatinCorset", m, corset_mat, gold_mat, plunge_depth=0.052, top_offset=-0.068)

        gbm = bmesh.new()
        for bz in (hip_z + 0.09, hip_z + 0.15, hip_z + 0.21):
            add_ellipsoid_bm(gbm, Vector((0, -0.106, bz)), Vector((0.0095, 0.0065, 0.0095)))
        all_garment_objs.append(create_mesh_obj("CorsetButtons", gbm, gold_mat))

        # Perky Flared Pleated Black Casino Micro-Skirt!
        all_garment_objs.append(build_tailored_skirt(
            "DealerMicroSkirt", hip_z + 0.065, hip_z, 0.58, 0.106, 0.092, 0.268, 0.238,
            skirt_mat, pleat_n=24, pleat_amp=0.072
        ))

        # Fanned Royal Flush of 5 Playing Cards in Right Hand!
        card_w_mat = make_mat("CardFront", "#FBF8F2", roughness=0.32)
        card_r_mat = make_mat("CardBack", "#B81428", roughness=0.35)
        hx, hz = -(wr_x + 0.012), wr_z - 0.058
        for ci in range(-2, 3):
            cbm = bmesh.new()
            bmesh.ops.create_cube(cbm, size=1.0, matrix=Matrix.Diagonal((0.058, 0.004, 0.086, 1.0)))
            cobj = create_mesh_obj(f"CardFan_{ci}", cbm, card_w_mat if ci % 2 == 0 else card_r_mat)
            cobj.location = Vector((hx + ci * 0.016, -0.052 - abs(ci) * 0.004, hz - 0.005))
            cobj.rotation_euler = Euler((0.25, ci * 0.26, 0.12), "XYZ")
            bpy.context.view_layer.objects.active = cobj
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            all_hand_objs.append((cobj, "handR"))

        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head4", head_z, True, face_mat, skin_mat, sultry=False,
            gold_mat=gold_mat, earring_style="pearl_stud"
        )
        all_head_objs += [head_obj] + ears + build_long_glam_hair(hc, hr, hair_mat, "Lisa", length=0.50, bang_style="center_part")

    else:
        # ══ 99 首席荷官 莉莎 — Grand Lisboa Empress Plunging Velvet & Liquid-Gold Gala Gown! ══
        skin_hex = "#F6D5C4"
        skin_tex = paint_body_skin_texture(
            "BodySkin99", skin_hex, is_f=True, stockings=True, garter_hex="#E8C350", stocking_top_v=0.455
        )
        skin_mat = make_mat("Skin99", "#FFFFFF", roughness=0.68, spec=0.22, image_tex=skin_tex)
        face_tex, face_r, face_n = paint_anime_face_texture(
            "Face99", skin_hex, "#DE1646", "#642C1A", "#DC1438", is_f=True,
            sultry=True, smirk=True, iris_accent_hex="#FFD478"
        )
        face_mat = make_mat("FaceMat99", "#FFFFFF", roughness=0.66, spec=0.35,
                            image_tex=face_tex, roughness_tex=face_r, normal_tex=face_n, normal_strength=0.42)
        hair_tex = paint_hair_gradient("HairTex99", "#542414", "#964A28", "#662E18")
        hair_mat = make_mat("Hair99", "#FFFFFF", roughness=0.42, sheen=0.46, spec=0.38, image_tex=hair_tex)
        gown_tex = paint_fabric_texture("GownTex99", "#130F1A", "#2C1828", pattern="velvet_gold", gold_hex="#EBC754")
        gown_mat = make_mat("Gown99", "#FFFFFF", roughness=0.50, sheen=0.78, image_tex=gown_tex)
        glove_mat = make_mat("OperaGlove99", "#16111E", roughness=0.40, sheen=0.74)
        shoe_mat = make_mat("GoldHeel99", "#E2BC4B", roughness=0.18, metallic=0.92)

        body, shoes = build_seamless_body_v5(
            m, True, skin_mat, torso_mat=skin_mat, sleeve_mat=skin_mat,
            pant_mat=skin_mat, shoe_mat=shoe_mat, glove_mat=glove_mat,
            bare_chest=True, bust_glam=1.16, glove_start_t=0.40, glove_end_t=0.92
        )
        all_body_objs += [body] + shoes

        for side, suf in ((1.0, "L"), (-1.0, "R")):
            p_sh = Vector((side * sh_x, 0.004, sh_z))
            p_wr = Vector((side * wr_x, -0.008, wr_z))
            d = (p_wr - p_sh).normalized()
            L = (p_wr - p_sh).length
            all_body_objs.append(build_limb_sleeve_cuff(f"GloveTop_{suf}", p_sh + d * (L * 0.38), p_sh + d * (L * 0.44), 0.036, 0.034, glove_mat, 0.005))
            all_body_objs.append(build_limb_sleeve_cuff(f"GloveTopGold_{suf}", p_sh + d * (L * 0.375), p_sh + d * (L * 0.395), 0.037, 0.037, gold_mat, 0.004))
            all_body_objs.append(build_limb_sleeve_cuff(f"GloveWr_{suf}", p_sh + d * (L * 0.88), p_sh + d * (L * 0.94), 0.026, 0.024, glove_mat, 0.005))
            all_body_objs.append(build_limb_sleeve_cuff(f"GloveWrGold_{suf}", p_sh + d * (L * 0.925), p_sh + d * (L * 0.945), 0.025, 0.025, gold_mat, 0.004))

        # Plunging Sweetheart Velvet & Liquid-Gold Evening Gown Bodice!
        all_garment_objs += build_sculpted_corset_bodice("VelvetSweetheartBodice", m, gown_mat, gold_mat, plunge_depth=0.058, top_offset=-0.068)

        # Gold Art-Deco Waist Belt + Ruby Centerpiece + Diamond Drop Velvet Choker!
        gbm = bmesh.new()
        for k in range(32):
            a0, a1 = 2 * math.pi * k / 32, 2 * math.pi * (k + 1) / 32
            add_capsule_bm(gbm, Vector((math.cos(a0) * 0.114, 0.004 + math.sin(a0) * 0.094, hip_z + 0.078)),
                           Vector((math.cos(a1) * 0.114, 0.004 + math.sin(a1) * 0.094, hip_z + 0.078)), 0.0080, 0.0080)
        all_garment_objs.append(create_mesh_obj("GownGoldBelt", gbm, gold_mat))

        chk = build_sculpted_loft("VelvetChoker", [
            (neck_z + 0.012, 0.046, 0.046, 0.004, 0.0),
            (neck_z + 0.036, 0.045, 0.045, 0.004, 0.0),
        ], segs=30, mat=glove_mat)
        all_garment_objs.append(chk)

        dbm = bmesh.new()
        add_ellipsoid_bm(dbm, Vector((0, -0.050, neck_z + 0.022)), Vector((0.012, 0.008, 0.017)))
        add_ellipsoid_bm(dbm, Vector((0, -0.052, neck_z - 0.004)), Vector((0.007, 0.006, 0.011)))
        all_garment_objs.append(create_mesh_obj("ChokerDiamond", dbm, diamond_mat))

        rbm = bmesh.new()
        add_ellipsoid_bm(rbm, Vector((0, -0.098, hip_z + 0.078)), Vector((0.016, 0.011, 0.019)))
        all_garment_objs.append(create_mesh_obj("BeltRuby", rbm, ruby_mat))

        # High-Slit Sweeping Midnight-Velvet & Gold Gala Evening Gown!
        all_garment_objs.append(build_tailored_skirt(
            "GalaEveningGown", hip_z + 0.082, hip_z, 0.08, 0.108, 0.092, 0.315, 0.275,
            gown_mat, pleat_n=14, pleat_amp=0.042, high_slit_side=-1.0
        ))

        head_obj, ears, hc, hr = build_sculpted_anime_head(
            "Head99", head_z, True, face_mat, skin_mat, sultry=True,
            gold_mat=gold_mat, earring_style="tassel", gem_mat=diamond_mat
        )
        all_head_objs += [head_obj] + ears + build_long_glam_hair(hc, hr, hair_mat, "Chief", length=0.54, bang_style="side_sweep")

        # Radiant Golden Macau Lotus Empress Tiara + Drop Earrings!
        tbm = bmesh.new()
        tc = hc + Vector((0, -0.026, hr.z * 0.94))
        arc_pts = []
        for k in range(-6, 7):
            ang = k * 0.17
            arc_pts.append(tc + Vector((math.sin(ang) * 0.092, (1.0 - math.cos(ang)) * 0.075, -0.018 * (1.0 - math.cos(ang)))))
        for k in range(len(arc_pts) - 1):
            add_capsule_bm(tbm, arc_pts[k], arc_pts[k + 1], 0.0055, 0.0055, segs=10, rings=2)
        for k in range(-3, 4):
            ang = k * 0.26
            h_petal = 0.048 * (1.0 - 0.16 * abs(k))
            p0 = tc + Vector((math.sin(ang) * 0.090, (1.0 - math.cos(ang)) * 0.072, 0.0))
            p1 = p0 + Vector((math.sin(ang) * 0.015, -0.008, h_petal))
            add_capsule_bm(tbm, p0, p1, 0.0068, 0.0020)
        all_head_objs.append(create_mesh_obj("LotusEmpressTiara", tbm, gold_mat))

    # Bind ALL meshes to HeroArmature cleanly (garments NEVER grab arm bone weights!)
    for o in all_body_objs:
        bind_to_armature(o, arm_obj, body_w_fn)
    for o in all_garment_objs:
        bind_to_armature(o, arm_obj, garment_w_fn)
    for o in all_head_objs:
        bind_rigid(o, arm_obj, "head")
    for o, bname in all_hand_objs:
        bind_rigid(o, arm_obj, bname)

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
    sz_kb = os.path.getsize(out_glb) // 1024
    print(f"EXPORTED_V5_HIGHCRAFT: {out_glb} ({sz_kb} KB)")

    render_studio_previews(hid, head_z, arm_obj)


# Alias helper name used in build_hero
build_seamless_body_v5 = build_high_craft_body


def pose_for_preview(arm_obj, hid: int):
    """Applies each character's signature charismatic pose for Blender studio preview inspection!"""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones
    def rot(bname, rx, ry, rz):
        if bname in pb:
            pb[bname].rotation_mode = "XYZ"
            pb[bname].rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    if hid == 0:
        # 龙哥: Dominant Godfather stance (broad chest angled, right hand near lapel/cigar, left on hip!)
        rot("hips", 0, 14, -2)
        rot("chest", -4, -10, 2)
        rot("head", 4, -8, -3)
        rot("shoulderR", -32, 18, -14)
        rot("elbowR", -68, 0, 22)
        rot("shoulderL", 14, -10, 18)
        rot("elbowL", -36, 0, -28)
    elif hid == 1:
        # 刃: Lethal Samurai Iaijutsu draw stance (left hand gripping katana hilt!)
        rot("hips", 4, -16, 2)
        rot("chest", 6, 12, -2)
        rot("head", -4, 10, -4)
        rot("shoulderL", -26, -18, 16)
        rot("elbowL", -48, 0, -24)
        rot("shoulderR", 12, 14, -14)
        rot("elbowR", -28, 0, 14)
    elif hid == 2:
        # 蝶姐: Sultry Butterfly Femme Fatale contrapposto (fan raised near cheek, left hand on curved hip!)
        rot("hips", 0, -16, 7)
        rot("spine", 0, 6, -4)
        rot("chest", -4, 10, -4)
        rot("head", 3, -6, 9)
        rot("shoulderR", -42, 22, -12)
        rot("elbowR", -78, 0, 24)
        rot("shoulderL", 16, -8, 22)
        rot("elbowL", -46, 0, -34)
    elif hid == 3:
        # 红玫: Dangerous Dual-Pistol Gunslinger S-curve (right pistol raised high, left swept low!)
        rot("hips", 0, 18, -7)
        rot("spine", 0, -8, 4)
        rot("chest", -4, -10, 4)
        rot("head", 2, 10, -8)
        rot("shoulderR", -52, 18, -10)
        rot("elbowR", -72, 0, 18)
        rot("shoulderL", -12, -16, -12)
        rot("elbowL", -24, 0, -8)
    elif hid == 4:
        # 莉莎: Charming VIP Showgirl presenting her fanned Royal Flush cards!
        rot("hips", 0, -14, 6)
        rot("spine", 4, 6, -3)
        rot("chest", 4, 8, -3)
        rot("head", -2, -6, 10)
        rot("shoulderR", -38, 18, -8)
        rot("elbowR", -54, 0, 20)
        rot("shoulderL", 14, -10, 22)
        rot("elbowL", -44, 0, -32)
    else:
        # 99 首席荷官: Regal Gala Hostess poise!
        rot("hips", 0, 12, -5)
        rot("spine", 0, -4, 3)
        rot("chest", -2, -6, 3)
        rot("head", 2, 6, -6)
        rot("shoulderR", -28, 14, -8)
        rot("elbowR", -46, 0, 16)
        rot("shoulderL", 12, -8, 16)
        rot("elbowL", -38, 0, -24)
    bpy.ops.object.mode_set(mode="OBJECT")


def render_studio_previews(hid: int, head_z: float, arm_obj):
    pose_for_preview(arm_obj, hid)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 576
    scene.render.resolution_y = 864
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.04, 0.025, 0.042, 1.0)
        bg.inputs["Strength"].default_value = 0.62

    def add_light(lname, ltype, loc, rot, energy, color, size=1.0):
        ld = bpy.data.lights.new(lname, ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(lname, ld)
        lo.location = loc
        lo.rotation_euler = rot
        bpy.context.collection.objects.link(lo)

    add_light("Key", "AREA", (1.35, -2.2, 2.05), Euler((1.15, 0.0, 0.56)), 66.0, (1.0, 0.96, 0.90), 2.0)
    add_light("Fill", "AREA", (-1.5, -1.9, 1.55), Euler((1.35, 0.0, -0.68)), 34.0, (0.85, 0.90, 1.0), 2.4)
    add_light("Rim", "AREA", (0.25, 1.65, 2.15), Euler((-1.15, 0.0, 3.05)), 105.0, (1.0, 0.80, 0.42), 1.4)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 54.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o

    def aim_camera(loc, target):
        cam_o.location = Vector(loc)
        direction = Vector(target) - cam_o.location
        cam_o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # 1. Macro Close-Up Studio Face Portrait Render (verify eyes, 3D lashes, lips, makeup & sculpt!)
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    cam_d.lens = 75.0
    aim_camera((0.14, -0.78, head_z + 0.12), (0.0, 0.0, head_z + 0.115))
    scene.render.filepath = os.path.join(PREVIEW_DIR, f"v6_face_{hid}.png")
    bpy.ops.render.render(write_still=True)

    # 2. Posed 3/4 Full-Body Glamour/Boss Shot (crown -> thighs/stockings!)
    scene.render.resolution_x = 576
    scene.render.resolution_y = 864
    cam_d.lens = 54.0
    aim_camera((0.35, -2.65, 1.18), (0.0, 0.0, 1.08))
    scene.render.filepath = os.path.join(PREVIEW_DIR, f"v5_hero_{hid}.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    for hid in (0, 1, 2, 3, 4, 99):
        build_hero(hid)
    print("ALL_6_V5_HIGHCRAFT_HEROES_OK")
