"""
Royal Grand Lisboa Hold'em — Universal Detached Signature 3D PBR Prop Builder
Generates 7 luxury Macau VIP PBR GLB props for Heroes 0, 1, 3, 4, 5, 6, 7 & 99
(Hero 2 already has prop_butterfly_fan.glb built by build-hero2-fan-prop.py).

Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/build-hero-props.py

Canonical Grip-Local Coordinate System (matches RightHandGrip directly in Godot!):
  - Origin (0, 0, 0) = exact inner palm grip center
  - Blender +Z  ->  Godot +Y  = FORWARD out of closed fist (blade / barrel / nib / cigar / card top)
  - Blender +X  ->  Godot +X  = UPWARD along thumb side on RightHandGrip (flip Y 180° for LeftHandGrip!)
  - Blender -Y  ->  Godot +Z  = INWARD toward palm center
"""

import bpy
import bmesh
import math
import os
import numpy as np
from mathutils import Vector, Matrix, Euler

OUT_DIR = "/Users/tong/Documents/Projects/dp/client-godot/assets/models"
PREVIEW_DIR = "/Users/tong/.gemini/antigravity/brain/52b67f2b-b8aa-48e2-9fba-8a5b064b0d9e/scratch/props_preview"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def hex_to_linear(hex_str: str):
    h = hex_str.lstrip("#")
    r, g, b = int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_lin(r), to_lin(g), to_lin(b), 1.0)


def make_mat(name, color_hex, roughness=0.35, metallic=0.0, image_tex=None, emission_hex=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if image_tex is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = image_tex
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = hex_to_linear(color_hex)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_obj(name, bm, mat, parent, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    if smooth and len(obj.data.polygons) > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.parent = parent
    bpy.context.collection.objects.link(obj)
    return obj


def export_prop(filename: str):
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"  EXPORTED PROP: {filename} ({os.path.getsize(out_path) / 1024:.1f} KB)")


# ---------------------------------------------------------------------------
# 1. Hero 0 (龙哥): Lit Cuban Cigar with 24K Gold Macau Band + Glowing Ember
# ---------------------------------------------------------------------------
def build_cigar():
    clear_scene()
    root = bpy.data.objects.new("CigarRoot", None)
    bpy.context.collection.objects.link(root)

    mat_leaf = make_mat("CigarTobacco", "#4A2714", roughness=0.72, metallic=0.02)
    mat_band = make_mat("CigarGoldBand", "#F2C64B", roughness=0.20, metallic=0.92)
    mat_band_red = make_mat("CigarRedBand", "#B01222", roughness=0.32, metallic=0.20)
    mat_ash = make_mat("CigarAsh", "#8E8A86", roughness=0.92, metallic=0.0)
    mat_ember = make_mat("CigarEmber", "#FF4A12", roughness=0.45, metallic=0.0, emission_hex="#FF5A16", emission_strength=4.5)

    # Cigar body along +Z (gripped around z=0, lit tip at z=+0.145)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, segments=20, radius1=0.0086, radius2=0.0094, depth=0.148,
        matrix=Matrix.Translation((0.0, 0.0, 0.052)),
    )
    # Rounded cap at mouth end (z=-0.022)
    bmesh.ops.create_uvsphere(
        bm, u_segments=16, v_segments=10, radius=0.0086,
        matrix=Matrix.Translation((0.0, 0.0, -0.022)) @ Matrix.Diagonal((1.0, 1.0, 0.7, 1.0)),
    )
    make_obj("CigarBody", bm, mat_leaf, root)

    # Crimson & 24K Gold embossed band near fingers (z=+0.018)
    bm_r = bmesh.new()
    bmesh.ops.create_cone(
        bm_r, cap_ends=False, segments=20, radius1=0.0095, radius2=0.0096, depth=0.018,
        matrix=Matrix.Translation((0.0, 0.0, 0.018)),
    )
    make_obj("CigarBandRed", bm_r, mat_band_red, root)

    bm_g = bmesh.new()
    for z_ring in (0.009, 0.027):
        bmesh.ops.create_cone(
            bm_g, cap_ends=False, segments=20, radius1=0.0099, radius2=0.0099, depth=0.0032,
            matrix=Matrix.Translation((0.0, 0.0, z_ring)),
        )
    # Central gold medallion
    bmesh.ops.create_uvsphere(
        bm_g, u_segments=12, v_segments=8, radius=0.0048,
        matrix=Matrix.Translation((0.0075, 0.0, 0.018)) @ Matrix.Diagonal((0.45, 1.0, 1.2, 1.0)),
    )
    make_obj("CigarBandGold", bm_g, mat_band, root)

    # Ash tip (z=+0.126..+0.146)
    bm_a = bmesh.new()
    bmesh.ops.create_cone(
        bm_a, cap_ends=True, segments=18, radius1=0.0094, radius2=0.0082, depth=0.020,
        matrix=Matrix.Translation((0.0, 0.0, 0.136)),
    )
    make_obj("CigarAshTip", bm_a, mat_ash, root)

    # Glowing ember ring + tip core (z=+0.125 and +0.146)
    bm_e = bmesh.new()
    bmesh.ops.create_cone(
        bm_e, cap_ends=False, segments=18, radius1=0.0096, radius2=0.0096, depth=0.0045,
        matrix=Matrix.Translation((0.0, 0.0, 0.126)),
    )
    bmesh.ops.create_uvsphere(
        bm_e, u_segments=14, v_segments=10, radius=0.0072,
        matrix=Matrix.Translation((0.0, 0.0, 0.145)) @ Matrix.Diagonal((1.0, 1.0, 0.45, 1.0)),
    )
    make_obj("CigarEmberCore", bm_e, mat_ember, root)

    export_prop("prop_cigar_chip.glb")


# ---------------------------------------------------------------------------
# 2. Hero 1 (刃): Obsidian-Crimson Demon Katana
# ---------------------------------------------------------------------------
def build_katana():
    clear_scene()
    root = bpy.data.objects.new("KatanaRoot", None)
    bpy.context.collection.objects.link(root)

    mat_steel = make_mat("KatanaSteel", "#E2E8F2", roughness=0.14, metallic=0.96)
    mat_spine = make_mat("KatanaSpine", "#20242E", roughness=0.28, metallic=0.88)
    mat_edge_glow = make_mat("KatanaCrimsonEdge", "#FF2442", roughness=0.20, metallic=0.55, emission_hex="#FF1E3C", emission_strength=1.8)
    mat_gold = make_mat("KatanaGold", "#E8BE4A", roughness=0.22, metallic=0.92)
    mat_wrap = make_mat("KatanaWrap", "#190C12", roughness=0.68, metallic=0.05)
    mat_crimson_wrap = make_mat("KatanaSamegawa", "#A81228", roughness=0.52, metallic=0.12)

    # 1. Hilt (tsuka): z = -0.19 .. +0.055 (gripped at z=0.0)
    bm_h = bmesh.new()
    bmesh.ops.create_cone(
        bm_h, cap_ends=True, segments=16, radius1=0.0155, radius2=0.0165, depth=0.245,
        matrix=Matrix.Translation((0.0, 0.0, -0.068)) @ Matrix.Diagonal((1.22, 0.80, 1.0, 1.0)),
    )
    make_obj("KatanaHilt", bm_h, mat_wrap, root)

    # Crimson diamond wraps along hilt
    bm_cw = bmesh.new()
    for i in range(9):
        zc = -0.165 + i * 0.023
        bmesh.ops.create_uvsphere(
            bm_cw, u_segments=8, v_segments=6, radius=0.0085,
            matrix=Matrix.Translation((0.0, 0.0, zc)) @ Matrix.Diagonal((1.45, 1.38, 0.55, 1.0)),
        )
    make_obj("KatanaHiltDiamonds", bm_cw, mat_crimson_wrap, root)

    # 2. Gold Kashira pommel, Fuchi collar, Habaki blade collar, & ornate Tsuba guard
    bm_g = bmesh.new()
    # Pommel cap at z=-0.192
    bmesh.ops.create_cone(
        bm_g, cap_ends=True, segments=16, radius1=0.0165, radius2=0.0172, depth=0.020,
        matrix=Matrix.Translation((0.0, 0.0, -0.190)) @ Matrix.Diagonal((1.24, 0.84, 1.0, 1.0)),
    )
    # Tsuba handguard at z=+0.058
    bmesh.ops.create_cone(
        bm_g, cap_ends=True, segments=12, radius1=0.044, radius2=0.044, depth=0.0075,
        matrix=Matrix.Translation((0.002, 0.0, 0.058)) @ Matrix.Diagonal((1.08, 0.86, 1.0, 1.0)),
    )
    # Habaki collar at z=+0.072
    bmesh.ops.create_cone(
        bm_g, cap_ends=True, segments=12, radius1=0.014, radius2=0.0125, depth=0.024,
        matrix=Matrix.Translation((0.0, 0.0, 0.074)) @ Matrix.Diagonal((1.35, 0.55, 1.0, 1.0)),
    )
    make_obj("KatanaGoldFittings", bm_g, mat_gold, root)

    # 3. Gently curved razor-beveled katana blade: z = +0.082 .. +0.76 (slight curve toward -X spine, sharp edge on +X!)
    bm_b = bmesh.new()
    SEGS = 22
    rings = []
    for i in range(SEGS + 1):
        t = i / SEGS
        z = 0.082 + t * 0.678
        # Classic sori curve: gentle sweep backward (-X) toward tip
        x_curve = -0.028 * (t ** 2.1)
        # Blade width tapers smoothly into kissaki tip on final 14%
        tip_k = 1.0 if t < 0.86 else max(0.03, (1.0 - t) / 0.14)
        w_half = (0.0165 - 0.0030 * t) * tip_k
        thick = (0.0044 - 0.0012 * t) * (0.4 + 0.6 * tip_k)
        # Diamond-beveled cross-section: sharp cutting edge (+X), flat spine (-X), mid-ridge
        pts = [
            Vector((x_curve + w_half,        0.0,         z)),  # 0: cutting edge (+X)
            Vector((x_curve - w_half * 0.15, thick,       z)),  # 1: right ridge
            Vector((x_curve - w_half,        thick * 0.7, z)),  # 2: right spine
            Vector((x_curve - w_half,       -thick * 0.7, z)),  # 3: left spine
            Vector((x_curve - w_half * 0.15,-thick,       z)),  # 4: left ridge
        ]
        rings.append([bm_b.verts.new(p) for p in pts])

    for i in range(SEGS):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(5):
            kn = (k + 1) % 5
            bm_b.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
    # Cap tip
    tip_v = bm_b.verts.new(Vector((-0.028, 0.0, 0.768)))
    for k in range(5):
        kn = (k + 1) % 5
        bm_b.faces.new((rings[-1][k], rings[-1][kn], tip_v))
    make_obj("KatanaBlade", bm_b, mat_steel, root, smooth=False)

    # Subtle glowing crimson hamon edge accent ribbon along the cutting edge
    bm_e = bmesh.new()
    e_rings = []
    for i in range(SEGS):
        t = i / SEGS
        z = 0.090 + t * 0.655
        x_curve = -0.028 * (t ** 2.1)
        tip_k = 1.0 if t < 0.86 else max(0.08, (1.0 - t) / 0.14)
        w_half = (0.0165 - 0.0030 * t) * tip_k
        e_rings.append([
            bm_e.verts.new(Vector((x_curve + w_half + 0.0007,  0.0005, z))),
            bm_e.verts.new(Vector((x_curve + w_half - 0.0035,  0.0014, z))),
            bm_e.verts.new(Vector((x_curve + w_half - 0.0035, -0.0014, z))),
            bm_e.verts.new(Vector((x_curve + w_half + 0.0007, -0.0005, z))),
        ])
    for i in range(len(e_rings) - 1):
        r0, r1 = e_rings[i], e_rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm_e.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
    make_obj("KatanaCrimsonHamon", bm_e, mat_edge_glow, root)

    export_prop("prop_katana.glb")


# ---------------------------------------------------------------------------
# 3. Hero 3 (红玫): Chrome & Rose-Gold Engraved Casino Revolver
# ---------------------------------------------------------------------------
def build_revolver():
    clear_scene()
    root = bpy.data.objects.new("RevolverRoot", None)
    bpy.context.collection.objects.link(root)

    mat_chrome = make_mat("RevChrome", "#E8ECF4", roughness=0.14, metallic=0.96)
    mat_rosegold = make_mat("RevRoseGold", "#E8A488", roughness=0.20, metallic=0.92)
    mat_pearl = make_mat("RevPearlGrip", "#F5E9EC", roughness=0.24, metallic=0.06)
    mat_dark = make_mat("RevDarkSteel", "#221C22", roughness=0.35, metallic=0.85)
    mat_ruby = make_mat("RevRubyGem", "#E0143C", roughness=0.12, metallic=0.15, emission_hex="#E8143C", emission_strength=1.2)

    # Canonical orientation: grip at (0,0,0) pointing slightly down (-X,-Z); barrel points straight +Z at x=+0.058!
    # 1. Ergonomic Pearl-Ivory Grip handle centered at (0,0,0)
    bm_gr = bmesh.new()
    m_grip = Matrix.Translation((-0.012, 0.0, -0.008)) @ Matrix.Rotation(math.radians(22), 4, "Y") @ Matrix.Diagonal((0.036, 0.024, 0.095, 1.0))
    bmesh.ops.create_cube(bm_gr, size=1.0, matrix=m_grip)
    bmesh.ops.bevel(bm_gr, geom=bm_gr.edges[:], offset=0.0055, segments=3, affect="EDGES")
    make_obj("RevGrip", bm_gr, mat_pearl, root)

    # Ruby rose inlay medallion on both sides of grip
    bm_rb = bmesh.new()
    for sy in (-1.0, 1.0):
        bmesh.ops.create_uvsphere(
            bm_rb, u_segments=12, v_segments=8, radius=0.0065,
            matrix=Matrix.Translation((-0.012, sy * 0.0115, -0.008)) @ Matrix.Diagonal((1.0, 0.4, 1.0, 1.0)),
        )
    make_obj("RevRubyInlay", bm_rb, mat_ruby, root)

    # 2. Chrome Frame + Sculpted Barrel along +Z (x=+0.058, z=+0.03..+0.215)
    bm_ch = bmesh.new()
    # Receiver frame block
    bmesh.ops.create_cube(
        bm_ch, size=1.0,
        matrix=Matrix.Translation((0.044, 0.0, 0.040)) @ Matrix.Diagonal((0.058, 0.026, 0.092, 1.0)),
    )
    # Main octagonal barrel
    bmesh.ops.create_cone(
        bm_ch, cap_ends=True, segments=8, radius1=0.0145, radius2=0.0132, depth=0.145,
        matrix=Matrix.Translation((0.060, 0.0, 0.148)),
    )
    # Under-barrel ejector lug
    bmesh.ops.create_cone(
        bm_ch, cap_ends=True, segments=10, radius1=0.0075, radius2=0.0068, depth=0.115,
        matrix=Matrix.Translation((0.043, 0.0, 0.136)),
    )
    # Front sight blade (+X top)
    bmesh.ops.create_cube(
        bm_ch, size=1.0,
        matrix=Matrix.Translation((0.078, 0.0, 0.205)) @ Matrix.Diagonal((0.014, 0.004, 0.020, 1.0)),
    )
    make_obj("RevFrameBarrel", bm_ch, mat_chrome, root)

    # 3. Rose-Gold Fluted 6-Shot Cylinder + Top Rib + Trigger Guard + Hammer!
    bm_rg = bmesh.new()
    # Cylinder (x=+0.052, z=+0.046)
    bmesh.ops.create_cone(
        bm_rg, cap_ends=True, segments=18, radius1=0.0215, radius2=0.0215, depth=0.044,
        matrix=Matrix.Translation((0.052, 0.0, 0.046)),
    )
    # Top ventilated rose-gold barrel rib
    bmesh.ops.create_cube(
        bm_rg, size=1.0,
        matrix=Matrix.Translation((0.074, 0.0, 0.145)) @ Matrix.Diagonal((0.008, 0.009, 0.138, 1.0)),
    )
    # Hammer spur
    bmesh.ops.create_cube(
        bm_rg, size=1.0,
        matrix=Matrix.Translation((0.066, 0.0, -0.008)) @ Matrix.Rotation(math.radians(-30), 4, "Y") @ Matrix.Diagonal((0.024, 0.008, 0.014, 1.0)),
    )
    # Trigger guard ring (x=+0.012, z=+0.044)
    for ang_d in range(0, 360, 30):
        a0 = math.radians(ang_d)
        a1 = math.radians(ang_d + 30)
        p0 = Vector((0.010 + math.cos(a0) * 0.019, 0.0, 0.042 + math.sin(a0) * 0.022))
        p1 = Vector((0.010 + math.cos(a1) * 0.019, 0.0, 0.042 + math.sin(a1) * 0.022))
        mid = (p0 + p1) * 0.5
        d = p1 - p0
        rot_q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        bmesh.ops.create_cone(
            bm_rg, cap_ends=True, segments=8, radius1=0.0028, radius2=0.0028, depth=d.length * 1.15,
            matrix=Matrix.Translation(mid) @ rot_q,
        )
    make_obj("RevRoseGoldAccents", bm_rg, mat_rosegold, root)

    # Dark barrel bore cavity at muzzle tip (z=+0.221)
    bm_dk = bmesh.new()
    bmesh.ops.create_cone(
        bm_dk, cap_ends=True, segments=12, radius1=0.0068, radius2=0.0068, depth=0.006,
        matrix=Matrix.Translation((0.060, 0.0, 0.220)),
    )
    make_obj("RevBore", bm_dk, mat_dark, root)

    export_prop("prop_revolver.glb")


# ---------------------------------------------------------------------------
# 4. Hero 4 (莉莎) & Hero 99 (首席荷官): Luxury Royal-Flush 5-Card Fan
# ---------------------------------------------------------------------------
def paint_card_texture(name: str, is_sakura: bool = False):
    W, H = 512, 768
    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    img = np.ones((H, W, 4), dtype=np.float32)

    if is_sakura:
        # Pearl ivory with delicate sakura pink gradient & gold filigree border
        img[..., 0] = 0.99 - 0.03 * (1.0 - v)
        img[..., 1] = 0.93 - 0.08 * (1.0 - v)
        img[..., 2] = 0.95 - 0.04 * (1.0 - v)
    else:
        # Luxury cream-ivory casino stock
        img[..., 0] = 0.98
        img[..., 1] = 0.96
        img[..., 2] = 0.91

    def blend(mask, r, g, b, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + r * a
        img[..., 1] = img[..., 1] * (1.0 - a) + g * a
        img[..., 2] = img[..., 2] * (1.0 - a) + b * a

    # Outer gold border frame
    edge_x = np.minimum(u, 1.0 - u)
    edge_y = np.minimum(v, 1.0 - v)
    frame_outer = ((edge_x < 0.055) | (edge_y < 0.038)).astype(np.float32)
    frame_inner = ((np.abs(edge_x - 0.085) < 0.008) & (edge_y > 0.055)) | ((np.abs(edge_y - 0.062) < 0.006) & (edge_x > 0.078))
    blend(frame_outer, 0.92, 0.72, 0.26, 0.95)
    blend(frame_inner.astype(np.float32), 0.85, 0.64, 0.22, 0.92)

    # Center crimson Heart / Diamond emblem
    dx = (u - 0.5) * 2.4
    dy = (v - 0.5) * 3.0
    if is_sakura:
        # Glowing Sakura Heart + 5-petal blossom halo
        heart = (((dx * dx + (dy - 0.08) ** 2 - 0.22) ** 3) - (dx * dx) * ((dy - 0.08) ** 3)) < 0.0
        ang = np.arctan2(dy, dx)
        rad = np.sqrt(dx * dx + dy * dy)
        petals = np.clip((0.58 + 0.18 * np.cos(ang * 5.0) - rad) * 14.0, 0.0, 1.0)
        blend(petals, 1.0, 0.68, 0.78, 0.55)
        blend(heart.astype(np.float32), 0.88, 0.12, 0.30, 0.96)
    else:
        # Crisp crimson Royal Spade/Diamond medallion + gold crown aura
        diamond = (np.abs(dx) * 1.15 + np.abs(dy) * 0.95) < 0.52
        inner_d = (np.abs(dx) * 1.15 + np.abs(dy) * 0.95) < 0.38
        blend(diamond.astype(np.float32), 0.92, 0.72, 0.26, 0.96)
        blend(inner_d.astype(np.float32), 0.82, 0.08, 0.16, 0.98)

    # Corner suit pips (top-left & bottom-right)
    for cx, cy in ((0.16, 0.86), (0.84, 0.14)):
        cdx = (u - cx) * 7.0
        cdy = (v - cy) * 10.0
        pip = (np.abs(cdx) + np.abs(cdy)) < 0.52
        blend(pip.astype(np.float32), 0.84, 0.10, 0.20, 0.95)

    bimg = bpy.data.images.new(name, width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


def add_uv_card(bm, uv_layer, width, height, thick, mat_xform):
    # Creates a clean front+back UV-mapped rectangular card with thickness
    hw, hh, ht = width * 0.5, height * 0.5, thick * 0.5
    # Local card: X=width, Z=height (from 0 to height!), Y=thickness
    v_f = [
        bm.verts.new(mat_xform @ Vector((-hw, -ht, 0.0))),
        bm.verts.new(mat_xform @ Vector(( hw, -ht, 0.0))),
        bm.verts.new(mat_xform @ Vector(( hw, -ht, height))),
        bm.verts.new(mat_xform @ Vector((-hw, -ht, height))),
    ]
    v_b = [
        bm.verts.new(mat_xform @ Vector((-hw,  ht, 0.0))),
        bm.verts.new(mat_xform @ Vector(( hw,  ht, 0.0))),
        bm.verts.new(mat_xform @ Vector(( hw,  ht, height))),
        bm.verts.new(mat_xform @ Vector((-hw,  ht, height))),
    ]
    uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    f_front = bm.faces.new(v_f)
    for lp, uv in zip(f_front.loops, uvs):
        lp[uv_layer].uv = uv
    f_back = bm.faces.new(list(reversed(v_b)))
    for lp, uv in zip(f_back.loops, list(reversed(uvs))):
        lp[uv_layer].uv = uv
    for k in range(4):
        kn = (k + 1) % 4
        fs = bm.faces.new((v_f[k], v_b[k], v_b[kn], v_f[kn]))
        for lp in fs.loops:
            lp[uv_layer].uv = (0.02, 0.02)


def build_card_fan():
    clear_scene()
    root = bpy.data.objects.new("CardFanRoot", None)
    bpy.context.collection.objects.link(root)

    tex = paint_card_texture("RoyalFlushCardTex", is_sakura=False)
    mat_card = make_mat("RoyalFlushCard", "#FFFFFF", roughness=0.28, metallic=0.14, image_tex=tex)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    # 5 fanned cards spreading gracefully across -30°..+30° around Y axis (spread in X-Z plane!)
    # Bottom pinch right at (0, 0, -0.01), fanning upward along +Z to ~0.125m!
    for i in range(5):
        t = (i - 2) / 2.0  # -1.0 .. +1.0
        ang = math.radians(t * 28.0)
        y_off = (i - 2) * 0.0022
        m = Matrix.Translation((0.0, y_off, -0.012)) @ Matrix.Rotation(ang, 4, "Y")
        add_uv_card(bm, uv_layer, width=0.068, height=0.106, thick=0.0014, mat_xform=m)

    make_obj("RoyalFlushFan", bm, mat_card, root, smooth=False)
    export_prop("prop_card_fan.glb")


# ---------------------------------------------------------------------------
# 5. Hero 5 (白石): Sakura Ace-of-Hearts Lucky Charm Card + Pearl Ribbon
# ---------------------------------------------------------------------------
def build_sakura_card():
    clear_scene()
    root = bpy.data.objects.new("SakuraCardRoot", None)
    bpy.context.collection.objects.link(root)

    tex = paint_card_texture("SakuraCardTex", is_sakura=True)
    mat_card = make_mat("SakuraCardMat", "#FFFFFF", roughness=0.25, metallic=0.16, image_tex=tex, emission_hex="#FFB4C8", emission_strength=0.15)
    mat_pearl = make_mat("SakuraPearl", "#FFF0F4", roughness=0.16, metallic=0.20)
    mat_gold = make_mat("SakuraGold", "#F0C860", roughness=0.20, metallic=0.92)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    # Two gracefully overlapped sakura lucky cards fanned subtly
    for i, ang_d in enumerate((-10.0, 12.0)):
        m = Matrix.Translation((0.0, i * 0.0028, -0.010)) @ Matrix.Rotation(math.radians(ang_d), 4, "Y")
        add_uv_card(bm, uv_layer, width=0.072, height=0.112, thick=0.0015, mat_xform=m)
    make_obj("SakuraCardBody", bm, mat_card, root, smooth=False)

    # Small golden charm clasp & pearl drop at base (z=-0.018)
    bm_g = bmesh.new()
    bmesh.ops.create_uvsphere(bm_g, u_segments=12, v_segments=8, radius=0.0055, matrix=Matrix.Translation((0.0, 0.0, -0.014)))
    make_obj("SakuraGoldClasp", bm_g, mat_gold, root)

    bm_p = bmesh.new()
    bmesh.ops.create_uvsphere(bm_p, u_segments=14, v_segments=10, radius=0.0072, matrix=Matrix.Translation((0.0, 0.0, -0.028)))
    make_obj("SakuraPearlDrop", bm_p, mat_pearl, root)

    export_prop("prop_sakura_card.glb")


# ---------------------------------------------------------------------------
# 6. Hero 6 (浅田美): Crimson-Lacquer & 24K Gold Executive Fountain Pen
# ---------------------------------------------------------------------------
def build_red_pen():
    clear_scene()
    root = bpy.data.objects.new("RedPenRoot", None)
    bpy.context.collection.objects.link(root)

    mat_lacquer = make_mat("PenCrimsonLacquer", "#9E0E24", roughness=0.14, metallic=0.22)
    mat_gold = make_mat("PenGold24K", "#F4CA52", roughness=0.16, metallic=0.95)
    mat_ruby = make_mat("PenRubyFinial", "#FF1844", roughness=0.10, metallic=0.15, emission_hex="#FF1844", emission_strength=1.5)

    # Gripped at z=0, pointing nib forward to z=+0.118, finial tail to z=-0.075
    bm_b = bmesh.new()
    bmesh.ops.create_cone(
        bm_b, cap_ends=True, segments=18, radius1=0.0062, radius2=0.0074, depth=0.145,
        matrix=Matrix.Translation((0.0, 0.0, 0.002)),
    )
    # Tapered grip cone toward nib (z=+0.075..+0.095)
    bmesh.ops.create_cone(
        bm_b, cap_ends=True, segments=18, radius1=0.0074, radius2=0.0044, depth=0.024,
        matrix=Matrix.Translation((0.0, 0.0, 0.086)),
    )
    make_obj("PenBarrel", bm_b, mat_lacquer, root)

    # Gold rings, pocket clip & sculpted 18K fountain nib
    bm_g = bmesh.new()
    for zr, rr in ((-0.068, 0.0066), (0.015, 0.0080), (0.074, 0.0079)):
        bmesh.ops.create_cone(
            bm_g, cap_ends=True, segments=18, radius1=rr, radius2=rr, depth=0.0055,
            matrix=Matrix.Translation((0.0, 0.0, zr)),
        )
    # Elegant pocket clip along +X side
    bmesh.ops.create_cube(
        bm_g, size=1.0,
        matrix=Matrix.Translation((0.0095, 0.0, -0.028)) @ Matrix.Diagonal((0.0032, 0.0048, 0.068, 1.0)),
    )
    # Sculpted triangular fountain nib (z=+0.096..+0.128)
    bmesh.ops.create_cone(
        bm_g, cap_ends=True, segments=12, radius1=0.0046, radius2=0.0007, depth=0.032,
        matrix=Matrix.Translation((0.0, 0.0, 0.112)) @ Matrix.Diagonal((1.35, 0.45, 1.0, 1.0)),
    )
    make_obj("PenGoldTrim", bm_g, mat_gold, root)

    # Glowing ruby cap finial at z=-0.075
    bm_r = bmesh.new()
    bmesh.ops.create_uvsphere(bm_r, u_segments=14, v_segments=10, radius=0.0065, matrix=Matrix.Translation((0.0, 0.0, -0.075)))
    make_obj("PenRubyCap", bm_r, mat_ruby, root)

    export_prop("prop_red_pen.glb")


# ---------------------------------------------------------------------------
# 7. Hero 7 (银成文): Silver Filigree Open-Face Chrono Pocket Watch
# ---------------------------------------------------------------------------
def paint_watch_dial():
    W, H = 512, 512
    u = np.linspace(-1.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(-1.0, 1.0, H, dtype=np.float32)[:, None]
    r = np.sqrt(u * u + v * v)
    ang = np.arctan2(v, u)

    img = np.ones((H, W, 4), dtype=np.float32)
    # Midnight sapphire radial dial
    img[..., 0] = 0.06 + 0.08 * (1.0 - np.clip(r, 0, 1))
    img[..., 1] = 0.11 + 0.14 * (1.0 - np.clip(r, 0, 1))
    img[..., 2] = 0.22 + 0.22 * (1.0 - np.clip(r, 0, 1))

    def blend(mask, cr, cg, cb, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + cr * a
        img[..., 1] = img[..., 1] * (1.0 - a) + cg * a
        img[..., 2] = img[..., 2] * (1.0 - a) + cb * a

    # Silver outer track ring
    ring = (np.abs(r - 0.86) < 0.025).astype(np.float32)
    blend(ring, 0.86, 0.92, 1.0, 0.95)

    # 12 hour tick marks
    ticks = ((np.cos(ang * 12.0) > 0.94) & (r > 0.68) & (r < 0.84)).astype(np.float32)
    blend(ticks, 0.92, 0.96, 1.0, 0.96)

    # Ice-blue glowing watch hands (pointing ~10:10)
    h1 = ((np.abs(u * math.sin(0.55) - v * math.cos(0.55)) < 0.032) & (u * math.cos(0.55) + v * math.sin(0.55) > -0.08) & (r < 0.68)).astype(np.float32)
    h2 = ((np.abs(u * math.sin(2.55) - v * math.cos(2.55)) < 0.038) & (u * math.cos(2.55) + v * math.sin(2.55) > -0.06) & (r < 0.46)).astype(np.float32)
    blend(np.maximum(h1, h2), 0.55, 0.90, 1.0, 0.98)
    blend((r < 0.08).astype(np.float32), 0.95, 0.98, 1.0, 1.0)

    bimg = bpy.data.images.new("WatchDialTex", width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


def build_pocket_watch():
    clear_scene()
    root = bpy.data.objects.new("PocketWatchRoot", None)
    bpy.context.collection.objects.link(root)

    dial_tex = paint_watch_dial()
    mat_silver = make_mat("WatchSilver", "#DCE4F2", roughness=0.14, metallic=0.96)
    mat_dial = make_mat("WatchDial", "#FFFFFF", roughness=0.18, metallic=0.15, image_tex=dial_tex, emission_hex="#68C8FF", emission_strength=0.35)
    mat_blue = make_mat("WatchSapphire", "#4AB4FF", roughness=0.10, metallic=0.20, emission_hex="#5AC8FF", emission_strength=1.8)

    # Crown & ring gripped at (0,0,0), watch body sits at z=+0.052 facing outward (-Y / +Y)
    # 1. Silver case + bezel + crown + bow ring
    bm_s = bmesh.new()
    # Main disc case rotated so flat faces face +/-Y (visible to camera when hand holds it!)
    bmesh.ops.create_cone(
        bm_s, cap_ends=True, segments=28, radius1=0.038, radius2=0.038, depth=0.015,
        matrix=Matrix.Translation((0.0, 0.0, 0.052)) @ Matrix.Rotation(math.radians(90), 4, "X"),
    )
    # Winding crown stem at z=+0.009
    bmesh.ops.create_cone(
        bm_s, cap_ends=True, segments=14, radius1=0.0068, radius2=0.0068, depth=0.014,
        matrix=Matrix.Translation((0.0, 0.0, 0.009)),
    )
    # Bow ring around origin (0,0,0) + trailing chain drop
    for ang_d in range(0, 360, 30):
        a0, a1 = math.radians(ang_d), math.radians(ang_d + 30)
        p0 = Vector((math.cos(a0) * 0.013, 0.0, -0.003 + math.sin(a0) * 0.013))
        p1 = Vector((math.cos(a1) * 0.013, 0.0, -0.003 + math.sin(a1) * 0.013))
        mid = (p0 + p1) * 0.5
        d = p1 - p0
        rot_q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        bmesh.ops.create_cone(
            bm_s, cap_ends=True, segments=8, radius1=0.0024, radius2=0.0024, depth=d.length * 1.15,
            matrix=Matrix.Translation(mid) @ rot_q,
        )
    # Delicate silver fob chain dangling to z=-0.068
    for i in range(6):
        bmesh.ops.create_uvsphere(
            bm_s, u_segments=8, v_segments=6, radius=0.0038,
            matrix=Matrix.Translation((0.004 * math.sin(i * 0.8), 0.0, -0.020 - i * 0.0095)) @ Matrix.Diagonal((0.8, 0.8, 1.4, 1.0)),
        )
    make_obj("WatchCase", bm_s, mat_silver, root)

    # 2. UV-mapped glowing clock dial on BOTH front & back faces so it always gleams!
    bm_d = bmesh.new()
    uv_layer = bm_d.loops.layers.uv.new("UVMap")
    SEGS = 24
    R = 0.032
    for sy in (-1.0, 1.0):
        y_pos = sy * 0.0082
        ring_v = []
        for i in range(SEGS):
            a = 2.0 * math.pi * i / SEGS
            ring_v.append(bm_d.verts.new(Vector((math.cos(a) * R, y_pos, 0.052 + math.sin(a) * R))))
        verts_ord = ring_v if sy < 0 else list(reversed(ring_v))
        f = bm_d.faces.new(verts_ord)
        for lp in f.loops:
            vco = lp.vert.co
            lp[uv_layer].uv = (0.5 + (vco.x / R) * 0.5, 0.5 + ((vco.z - 0.052) / R) * 0.5)
    make_obj("WatchDialFace", bm_d, mat_dial, root, smooth=False)

    # 3. Sapphire gem on crown
    bm_b = bmesh.new()
    bmesh.ops.create_uvsphere(bm_b, u_segments=12, v_segments=8, radius=0.0045, matrix=Matrix.Translation((0.0, 0.0, 0.001)))
    make_obj("WatchSapphireGem", bm_b, mat_blue, root)

    export_prop("prop_pocket_watch.glb")


if __name__ == "__main__":
    print("=== BUILDING 7 SIGNATURE 3D PBR PROPS ===")
    build_cigar()
    build_katana()
    build_revolver()
    build_card_fan()
    build_sakura_card()
    build_red_pen()
    build_pocket_watch()
    print("=== ALL 7 SIGNATURE PROPS EXPORTED ===")
