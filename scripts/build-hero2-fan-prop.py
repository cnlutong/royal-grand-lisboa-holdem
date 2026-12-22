"""
Royal Grand Lisboa Hold'em — Detached Signature Prop Builder:
Hero 2 (蝶姐) — Gilded Crimson Blood-Butterfly Folding Fan (鎏金血蝶红绸折扇)

Runs headless in Blender 5.3:
  /opt/homebrew/bin/blender --background --python scripts/build-hero2-fan-prop.py

Exports: client-godot/assets/models/prop_butterfly_fan.glb
Designed to attach directly onto Hero 2's RightHand BoneAttachment3D in Godot,
with pivot at the bottom golden rivet (local origin 0,0,0) so opening/closing
and graceful wrist flourishes feel natural and crisp!
"""

import bpy
import bmesh
import math
import os
import numpy as np
from mathutils import Vector, Matrix, Euler

OUT_GLB = "/Users/tong/Documents/Projects/dp/client-godot/assets/models/prop_butterfly_fan.glb"
PREVIEW_PNG = "/Users/tong/.gemini/antigravity/brain/52b67f2b-b8aa-48e2-9fba-8a5b064b0d9e/scratch/hero2_step1/prop_butterfly_fan.png"
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
os.makedirs(os.path.dirname(PREVIEW_PNG), exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def hex_to_linear(hex_str: str):
    h = hex_str.lstrip("#")
    r, g, b = int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_lin(r), to_lin(g), to_lin(b), 1.0)


def paint_butterfly_fan_silk():
    """Paints a 1024x512 luxury obsidian-crimson silk fan texture with gold filigree & blood butterflies."""
    W, H = 1024, 512
    u = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]

    # Deep crimson-to-obsidian radial gradient (v=0 inner arch -> v=1 outer gold rim)
    r = 0.08 + 0.64 * (v ** 0.85) * (0.78 + 0.22 * np.sin(u * math.pi))
    g = 0.02 + 0.07 * (v ** 1.3)
    b = 0.05 + 0.11 * (v ** 1.1)

    # Subtle silk pleat shading (12 folds)
    pleat = 0.88 + 0.12 * np.cos(u * math.pi * 24.0)
    img = np.ones((H, W, 4), dtype=np.float32)
    img[..., 0] = np.clip(r * pleat, 0, 1)
    img[..., 1] = np.clip(g * pleat, 0, 1)
    img[..., 2] = np.clip(b * pleat, 0, 1)

    def blend(mask, cr, cg, cb, alpha=1.0):
        a = np.clip(mask, 0.0, 1.0) * alpha
        img[..., 0] = img[..., 0] * (1.0 - a) + cr * a
        img[..., 1] = img[..., 1] * (1.0 - a) + cg * a
        img[..., 2] = img[..., 2] * (1.0 - a) + cb * a

    # Outer & inner gilded silk border ribbons
    outer_rim = np.clip((v - 0.925) * 40.0, 0.0, 1.0)
    inner_rim = np.clip((0.065 - v) * 40.0, 0.0, 1.0)
    thin_line = np.clip((0.012 - np.abs(v - 0.875)) * 120.0, 0.0, 1.0)
    blend(np.maximum(outer_rim, np.maximum(inner_rim, thin_line)), 0.96, 0.78, 0.30, 0.95)

    # Fine golden spider-lily radial rays near center-right
    lx, ly = 0.68, 0.38
    dx = (u - lx) * 2.0
    dy = (v - ly)
    ang = np.arctan2(dy, dx)
    rad = np.sqrt(dx ** 2 + dy ** 2)
    rays = np.clip((np.cos(ang * 14.0) - 0.78) * 6.0, 0.0, 1.0) * np.exp(-((rad - 0.18) / 0.14) ** 2)
    blend(rays, 0.98, 0.82, 0.36, 0.72)

    # Three stylized crimson-gold Blood Butterflies soaring across the fan!
    butterflies = [
        (0.32, 0.56, 0.105, -0.22),
        (0.56, 0.64, 0.078,  0.18),
        (0.75, 0.50, 0.064, -0.35),
    ]
    for bx, by, bsc, rot in butterflies:
        du = (u - bx) * 2.0
        dv = (v - by)
        ca, sa = math.cos(rot), math.sin(rot)
        rx = (du * ca + dv * sa) / bsc
        ry = (-du * sa + dv * ca) / bsc
        ax = np.abs(rx)
        # Upper & lower butterfly wing lobes
        up_w = np.exp(-(((ax - 0.58) / 0.48) ** 2 + ((ry - 0.28) / 0.38) ** 2))
        lo_w = np.exp(-(((ax - 0.42) / 0.34) ** 2 + ((ry + 0.34) / 0.30) ** 2))
        wing = np.clip((np.maximum(up_w, lo_w) - 0.38) * 6.0, 0.0, 1.0)
        edge = np.clip((np.maximum(up_w, lo_w) - 0.30) * 6.0, 0.0, 1.0) * (1.0 - wing)
        # Glowing ruby-scarlet wing interior + 24K gold outline!
        blend(wing, 0.94, 0.12, 0.24, 0.92)
        blend(edge, 1.0, 0.84, 0.36, 0.96)
        # Golden body
        body = np.exp(-((ax / 0.08) ** 2 + (ry / 0.48) ** 2))
        blend(body, 1.0, 0.85, 0.38, 0.95)

    bimg = bpy.data.images.new("ButterflyFanSilk", width=W, height=H, alpha=True)
    bimg.pixels.foreach_set(img.ravel())
    bimg.pack()
    return bimg


def make_mat(name, color_hex, roughness=0.4, metallic=0.0, image_tex=None, emission_hex=None, emission_strength=0.0):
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
    if emission_hex and emission_strength > 0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def build_fan():
    clear_scene()
    root = bpy.data.objects.new("ButterflyFanRoot", None)
    bpy.context.collection.objects.link(root)

    silk_tex = paint_butterfly_fan_silk()
    mat_gold = make_mat("FanGold", "#E8BE4A", roughness=0.22, metallic=0.90)
    mat_lacquer = make_mat("FanLacquer", "#180A10", roughness=0.28, metallic=0.25)
    mat_silk = make_mat("FanSilk", "#C8102E", roughness=0.46, metallic=0.08, image_tex=silk_tex)
    mat_tassel = make_mat("FanTassel", "#D0102E", roughness=0.55, metallic=0.05)

    # Fan geometry: pivot at golden rivet (0,0,0), fans upward along +Z, spread across X, thin along Y!
    # Refined elegant Chinese silk folding fan scale (~0.245m radius) proportioned cleanly to Hero 2's hand.
    N_RIBS = 13
    SPAN_DEG = 122.0
    R_IN = 0.102
    R_OUT = 0.245

    # 1. Gilded & Black Lacquer Fan Ribs
    bm_ribs = bmesh.new()
    for i in range(N_RIBS):
        t = i / (N_RIBS - 1)
        ang = math.radians(-SPAN_DEG * 0.5 + t * SPAN_DEG)
        is_guard = (i == 0 or i == N_RIBS - 1)
        w = 0.011 if is_guard else 0.0055
        thick = 0.0036 if is_guard else 0.0018
        r_len = R_OUT + (0.004 if is_guard else -0.004)
        y_off = (i - N_RIBS * 0.5) * 0.00045

        # Tapered stick from r=-0.012 to r=r_len
        pts_l = [
            Vector((-w * 0.6, -thick * 0.5, -0.012)),
            Vector(( w * 0.6, -thick * 0.5, -0.012)),
            Vector(( w * 0.4, -thick * 0.5, r_len)),
            Vector((-w * 0.4, -thick * 0.5, r_len)),
            Vector((-w * 0.6,  thick * 0.5, -0.012)),
            Vector(( w * 0.6,  thick * 0.5, -0.012)),
            Vector(( w * 0.4,  thick * 0.5, r_len)),
            Vector((-w * 0.4,  thick * 0.5, r_len)),
        ]
        rot_m = Matrix.Rotation(ang, 4, "Y")
        vs = [bm_ribs.verts.new((rot_m @ p) + Vector((0, y_off, 0))) for p in pts_l]
        for f in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            bm_ribs.faces.new([vs[k] for k in f])

    m_ribs = bpy.data.meshes.new("FanRibs")
    bm_ribs.normal_update()
    bm_ribs.to_mesh(m_ribs)
    bm_ribs.free()
    o_ribs = bpy.data.objects.new("FanRibs", m_ribs)
    o_ribs.data.materials.append(mat_gold)
    o_ribs.parent = root
    bpy.context.collection.objects.link(o_ribs)

    # 2. Pleated Silk Fan Leaf (double-sided zig-zag pleats with exact polar UVs!)
    bm_leaf = bmesh.new()
    uv_layer = bm_leaf.loops.layers.uv.new("UVMap")
    SEGS = (N_RIBS - 1) * 2
    RINGS = 6
    grid = []
    for j in range(RINGS + 1):
        v_t = j / RINGS
        r = R_IN + (R_OUT - R_IN) * v_t
        row = []
        for i in range(SEGS + 1):
            u_t = i / SEGS
            ang = math.radians(-SPAN_DEG * 0.5 + u_t * SPAN_DEG)
            pleat_y = (0.0042 if (i % 2 == 0) else -0.0042) * (0.55 + 0.45 * v_t)
            x = math.sin(ang) * r
            z = math.cos(ang) * r
            row.append(bm_leaf.verts.new(Vector((x, pleat_y, z))))
        grid.append(row)

    for j in range(RINGS):
        v0, v1 = j / RINGS, (j + 1) / RINGS
        for i in range(SEGS):
            u0, u1 = i / SEGS, (i + 1) / SEGS
            f = bm_leaf.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            f.loops[0][uv_layer].uv = (u0, v0)
            f.loops[1][uv_layer].uv = (u1, v0)
            f.loops[2][uv_layer].uv = (u1, v1)
            f.loops[3][uv_layer].uv = (u0, v1)

    m_leaf = bpy.data.meshes.new("FanSilkLeaf")
    bm_leaf.normal_update()
    bm_leaf.to_mesh(m_leaf)
    bm_leaf.free()
    o_leaf = bpy.data.objects.new("FanSilkLeaf", m_leaf)
    o_leaf.data.materials.append(mat_silk)
    o_leaf.data.polygons.foreach_set("use_smooth", [True] * len(o_leaf.data.polygons))
    # Give silk leaf slight thickness so both sides render crisply with backface culling!
    sol = o_leaf.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0014
    bpy.context.collection.objects.link(o_leaf)
    bpy.context.view_layer.objects.active = o_leaf
    bpy.ops.object.modifier_apply(modifier="Solidify")
    o_leaf.parent = root

    # 3. Golden Rivet Ring + Hanging Crimson Silk Tassel below pivot!
    bm_tas = bmesh.new()
    bmesh.ops.create_uvsphere(bm_tas, u_segments=14, v_segments=10, radius=0.0075, matrix=Matrix.Translation((0, 0, -0.014)))
    bmesh.ops.create_cone(
        bm_tas,
        cap_ends=True,
        segments=16,
        radius1=0.011,
        radius2=0.004,
        depth=0.068,
        matrix=Matrix.Translation((0, 0, -0.056)),
    )
    m_tas = bpy.data.meshes.new("FanTassel")
    bm_tas.normal_update()
    bm_tas.to_mesh(m_tas)
    bm_tas.free()
    o_tas = bpy.data.objects.new("FanTassel", m_tas)
    o_tas.data.materials.append(mat_tassel)
    o_tas.data.polygons.foreach_set("use_smooth", [True] * len(o_tas.data.polygons))
    o_tas.parent = root
    bpy.context.collection.objects.link(o_tas)

    # Export GLB
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"EXPORTED PROP: {OUT_GLB} ({os.path.getsize(OUT_GLB)/1024:.1f} KB)")

    # Quick studio preview render
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("W"); scene.world = w
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.06, 0.03, 0.05, 1.0)
    bg.inputs["Strength"].default_value = 0.9
    ld = bpy.data.lights.new("L", "AREA"); ld.energy = 18; ld.size = 0.8
    lo = bpy.data.objects.new("L", ld); lo.location = (0.3, -0.7, 0.5); lo.rotation_euler = Euler((1.1, 0, 0.4))
    bpy.context.collection.objects.link(lo)
    cd = bpy.data.cameras.new("C"); cd.lens = 55
    co = bpy.data.objects.new("C", cd); co.location = Vector((0.08, -0.68, 0.14))
    co.rotation_euler = (Vector((0, 0, 0.12)) - co.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(co); scene.camera = co
    scene.render.resolution_x = 480; scene.render.resolution_y = 480
    scene.render.filepath = PREVIEW_PNG
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    build_fan()
