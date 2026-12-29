#!/usr/bin/env python3
"""
Crook's Bar — Reproducible Blender Character Rigging & Body Upgrade Pipeline.

Transforms the 5 high-detail sculpted PBR bust .glb models into fully rigged,
table-ready seated characters with:
  - Clean normalization (facing +Z in glTF/Godot, centered X=0/Z=0, Y=0.72..top_y)
  - 100% preserved original 2048x2048 PBR albedo textures & materials
  - Cleanly trimmed static hanging arm stubs (no double-arms when posed!)
  - Seamless sculpted seated lower torso/hips (Y=0.44..0.80) in exact color-matched fabric
  - Sculpted articulated tailored suit arms, cuffs, and pawed/gloved/feathered hands
    resting naturally forward over the tabletop (Z ~ +0.31m, Y ~ 0.93m)
  - Standardized 10-bone Armature across all 5 characters:
      Root -> Spine -> Neck -> Head
                   |-> UpperArm_L -> Forearm_L -> Hand_L
                   |-> UpperArm_R -> Forearm_R -> Hand_R
  - Smooth C1-continuous spatial vertex weights (zero tearing!)
  - Actively-posed QA verification render (1440x900) showing all 5 characters

Usage:
  blender --background --python rig_characters.py -- \
    --input-dir /path/to/models \
    --output-dir /path/to/models/rigged \
    --qa-image /path/to/rigged_characters_qa.png
"""

import argparse
import math
import os
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw


# ---------------------------------------------------------------------------
# Coordinate & Color Space Helpers
# glTF/Godot Y-up (facing +Z): (gx, gy, gz)
# Blender Z-up    (facing -Y): (gx, -gz, gy)
# Character facing +Z (glTF) => anatomical Left is +X, anatomical Right is -X.
# ---------------------------------------------------------------------------
def gltf_to_bl(p):
    return Vector((p[0], -p[2], p[1]))


def bl_to_gltf(v):
    return Vector((v.x, v.z, -v.y))


def clamp01(x):
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def smoothstep(edge0, edge1, x):
    if abs(edge1 - edge0) < 1e-6:
        return 1.0 if x >= edge1 else 0.0
    t = clamp01((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def srgb_to_linear_channel(c):
    c = clamp01(c)
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def srgb_to_linear(rgb):
    return (
        srgb_to_linear_channel(rgb[0]),
        srgb_to_linear_channel(rgb[1]),
        srgb_to_linear_channel(rgb[2]),
    )


def _to_u8(rgb):
    return tuple(max(0, min(255, int(round(c * 255)))) for c in rgb)


# ---------------------------------------------------------------------------
# Per-character anatomical, tailoring, and rigging specifications (glTF Y-up meters)
# Colors below are exact sRGB colors calibrated directly against each bust's
# 2048x2048 PBR albedo texture (roughness=0.90 to match original busts!).
# ---------------------------------------------------------------------------
CHARACTER_SPECS = [
    {
        "name": "don-porky",
        "top_y": 1.68,
        "neck_y": 1.24,
        "neck_lo": 1.18,
        "neck_hi": 1.31,
        "neck_z": 0.02,
        "collar_r_inner": 0.16,
        "collar_r_outer": 0.28,
        # Armhole bisect along torso sides (in glTF X, Y)
        "cut_x_top": 0.342,
        "cut_x_bot": 0.312,
        "cut_y_max": 1.20,
        # Lower seated torso (clean tailored silhouette)
        "waist_rx": 0.312,
        "waist_rz": 0.222,
        "waist_cz": -0.045,
        "hip_rx": 0.324,
        "hip_rz": 0.236,
        # Arm skeleton (positive X = Left; mirrored -X = Right)
        "shoulder": (0.330, 1.148, -0.025),
        "elbow": (0.405, 0.895, 0.065),
        "wrist": (0.270, 0.930, 0.305),
        "hand_tip": (0.240, 0.922, 0.410),
        "arm_radii": (0.106, 0.092, 0.080, 0.064),  # shoulder, upper, elbow, wrist
        "hand_scale": 1.18,
        # Calibrated to match don-porky.glb shaded charcoal pinstripe suit
        "lower_style": "pinstripe",
        "suit_color": (0.125, 0.132, 0.145),
        "suit_accent": (0.235, 0.245, 0.265),
        "trouser_color": (0.105, 0.112, 0.124),
        "sleeve_style": "pinstripe",
        "sleeve_color": (0.132, 0.138, 0.152),
        "sleeve_accent": (0.245, 0.255, 0.275),
        "sleeve_roughness": 0.92,
        "has_cuff": True,
        "cuff_color": (0.82, 0.80, 0.76),
        "hand_color": (0.22, 0.17, 0.16),
        "hand_roughness": 0.78,
        "has_ring": True,
        "rolled_forearm": False,
    },
    {
        "name": "clucky",
        "top_y": 1.74,
        "neck_y": 1.23,
        "neck_lo": 1.15,
        "neck_hi": 1.32,
        "neck_z": -0.01,
        "collar_r_inner": 0.10,
        "collar_r_outer": 0.18,
        "cut_x_top": 0.174,
        "cut_x_bot": 0.166,
        "cut_y_max": 1.14,
        "waist_rx": 0.168,
        "waist_rz": 0.124,
        "waist_cz": -0.025,
        "hip_rx": 0.184,
        "hip_rz": 0.142,
        "shoulder": (0.178, 1.092, -0.020),
        "elbow": (0.248, 0.890, 0.065),
        "wrist": (0.175, 0.930, 0.305),
        "hand_tip": (0.155, 0.922, 0.395),
        "arm_radii": (0.068, 0.056, 0.050, 0.041),
        "hand_scale": 0.96,
        # Calibrated to match clucky.glb waistcoat & trousers
        "lower_style": "waistcoat_trousers",
        "suit_color": (0.245, 0.172, 0.112),
        "suit_accent": (0.160, 0.108, 0.068),
        "trouser_color": (0.135, 0.102, 0.078),
        "sleeve_style": "linen",
        "sleeve_color": (0.760, 0.738, 0.680),
        "sleeve_accent": (0.650, 0.625, 0.568),
        "sleeve_roughness": 0.91,
        "has_cuff": True,
        "cuff_color": (0.83, 0.81, 0.75),
        "hand_color": (0.72, 0.50, 0.28),
        "hand_roughness": 0.76,
        "has_ring": False,
        "rolled_forearm": False,
    },
    {
        "name": "madame-foxy",
        "top_y": 1.68,
        "neck_y": 1.25,
        "neck_lo": 1.19,
        "neck_hi": 1.31,
        "neck_z": 0.00,
        "collar_r_inner": 0.11,
        "collar_r_outer": 0.19,
        "cut_x_top": 0.174,
        "cut_x_bot": 0.165,
        "cut_y_max": 1.21,
        "waist_rx": 0.170,
        "waist_rz": 0.118,
        "waist_cz": 0.00,
        "hip_rx": 0.192,
        "hip_rz": 0.138,
        "shoulder": (0.178, 1.175, -0.010),
        "elbow": (0.238, 0.900, 0.065),
        "wrist": (0.165, 0.930, 0.305),
        "hand_tip": (0.145, 0.922, 0.398),
        "arm_radii": (0.062, 0.052, 0.046, 0.037),
        "hand_scale": 0.94,
        # Calibrated to match madame-foxy.glb deep oxblood burgundy velvet
        "lower_style": "velvet",
        "suit_color": (0.165, 0.018, 0.056),
        "suit_accent": (0.105, 0.008, 0.034),
        "trouser_color": (0.130, 0.012, 0.044),
        "sleeve_style": "velvet",
        "sleeve_color": (0.178, 0.018, 0.060),
        "sleeve_accent": (0.115, 0.010, 0.038),
        "sleeve_roughness": 0.90,
        "has_cuff": True,
        "cuff_color": (0.86, 0.81, 0.74),
        "hand_color": (0.11, 0.07, 0.08),
        "hand_roughness": 0.72,
        "has_ring": False,
        "rolled_forearm": False,
    },
    {
        "name": "deadpan-shiba",
        "top_y": 1.68,
        "neck_y": 1.28,
        "neck_lo": 1.22,
        "neck_hi": 1.35,
        "neck_z": 0.02,
        "collar_r_inner": 0.14,
        "collar_r_outer": 0.22,
        "cut_x_top": 0.234,
        "cut_x_bot": 0.222,
        "cut_y_max": 1.22,
        "waist_rx": 0.224,
        "waist_rz": 0.158,
        "waist_cz": 0.02,
        "hip_rx": 0.244,
        "hip_rz": 0.178,
        "shoulder": (0.242, 1.182, 0.010),
        "elbow": (0.308, 0.895, 0.080),
        "wrist": (0.215, 0.930, 0.310),
        "hand_tip": (0.195, 0.922, 0.405),
        "arm_radii": (0.085, 0.073, 0.065, 0.052),
        "hand_scale": 1.04,
        # Calibrated to match deadpan-shiba.glb khaki gabardine trench coat
        "lower_style": "gabardine",
        "suit_color": (0.380, 0.305, 0.205),
        "suit_accent": (0.295, 0.232, 0.152),
        "trouser_color": (0.335, 0.268, 0.180),
        "sleeve_style": "gabardine",
        "sleeve_color": (0.415, 0.338, 0.230),
        "sleeve_accent": (0.325, 0.260, 0.172),
        "sleeve_roughness": 0.91,
        "has_cuff": True,
        "cuff_color": (0.82, 0.80, 0.76),
        "hand_color": (0.68, 0.50, 0.33),
        "hand_roughness": 0.82,
        "has_ring": False,
        "rolled_forearm": False,
    },
    {
        "name": "landlord-owl",
        "top_y": 1.78,
        "neck_y": 1.36,
        "neck_lo": 1.30,
        "neck_hi": 1.42,
        "neck_z": 0.01,
        "collar_r_inner": 0.16,
        "collar_r_outer": 0.24,
        "cut_x_top": 0.240,
        "cut_x_bot": 0.184,
        "cut_y_max": 1.31,
        "waist_rx": 0.198,
        "waist_rz": 0.188,
        "waist_cz": 0.01,
        "hip_rx": 0.220,
        "hip_rz": 0.204,
        "shoulder": (0.246, 1.255, 0.000),
        "elbow": (0.335, 0.960, 0.070),
        "wrist": (0.235, 0.940, 0.310),
        "hand_tip": (0.210, 0.932, 0.410),
        "arm_radii": (0.094, 0.080, 0.072, 0.056),
        "hand_scale": 1.12,
        # Calibrated to match landlord-owl.glb forest-green waistcoat & rolled sleeves
        "lower_style": "waistcoat_trousers",
        "suit_color": (0.125, 0.185, 0.110),
        "suit_accent": (0.078, 0.125, 0.070),
        "trouser_color": (0.095, 0.112, 0.092),
        "sleeve_style": "owl_rolled",
        "sleeve_color": (0.760, 0.740, 0.685),
        "sleeve_accent": (0.145, 0.100, 0.072),
        "sleeve_roughness": 0.91,
        "has_cuff": False,
        "cuff_color": (0.76, 0.74, 0.68),
        "hand_color": (0.26, 0.18, 0.12),
        "hand_roughness": 0.86,
        "has_ring": False,
        "rolled_forearm": True,
        "forearm_color": (0.285, 0.205, 0.145),
        "forearm_accent": (0.145, 0.098, 0.065),
    },
]


# ---------------------------------------------------------------------------
# Procedural Packed PBR Texture Generator (PIL sRGB PNG -> Blender packed Image)
# ---------------------------------------------------------------------------
def make_fabric_material(name, style, base_rgb, accent_rgb, roughness=0.90,
                         trouser_rgb=None, forearm_rgb=None, forearm_accent=None,
                         tmp_dir="/tmp"):
    """Create a Principled BSDF material with a packed sRGB procedural fabric texture."""
    w, h = 256, 256
    bc = _to_u8(base_rgb)
    ac = _to_u8(accent_rgb)
    img = Image.new("RGB", (w, h), bc)
    draw = ImageDraw.Draw(img)

    if style == "pinstripe":
        # Dark charcoal wool grain + fine subtle vertical pinstripes matching Don Porky's jacket
        for y in range(0, h, 2):
            delta = 2 if (y % 4 == 0) else -2
            c = tuple(max(0, min(255, bc[i] + delta)) for i in range(3))
            draw.line([(0, y), (w, y)], fill=c)
        for x in range(8, w, 18):
            draw.line([(x, 0), (x, h)], fill=ac, width=1)
    elif style == "waistcoat_trousers":
        # Top band = waistcoat hem matching bust; lower band = darker trousers
        tc = _to_u8(trouser_rgb or accent_rgb)
        split_y = int(h * 0.30)
        draw.rectangle([(0, 0), (w, split_y)], fill=bc)
        for x in range(0, w, 16):
            draw.line([(x, 0), (x, split_y)], fill=ac, width=1)
        for y in range(0, split_y, 16):
            draw.line([(0, y), (w, y)], fill=ac, width=1)
        belt_c = tuple(max(0, c - 24) for c in tc)
        draw.rectangle([(0, split_y - 3), (w, split_y + 5)], fill=belt_c)
        draw.rectangle([(0, split_y + 5), (w, h)], fill=tc)
        for y in range(split_y + 5, h, 3):
            c = tuple(max(0, min(255, tc[i] + (3 if y % 6 == 0 else -2))) for i in range(3))
            draw.line([(0, y), (w, y)], fill=c)
    elif style == "velvet":
        # Rich deep wine-burgundy velvet with subtle vertical pile variation
        for y in range(0, h, 2):
            v = int(4 * math.sin(y * 0.14))
            c = tuple(max(0, min(255, bc[i] + v)) for i in range(3))
            draw.line([(0, y), (w, y)], fill=c)
        for x in range(0, w, 8):
            c = tuple(max(0, min(255, (bc[i] * 5 + ac[i]) // 6)) for i in range(3))
            draw.line([(x, 0), (x, h)], fill=c)
    elif style == "gabardine":
        # Diagonal khaki gabardine trench twill
        for d in range(-h, w + h, 6):
            c = tuple(max(0, min(255, (bc[i] * 5 + ac[i]) // 6)) for i in range(3))
            draw.line([(d, 0), (d + h, h)], fill=c, width=1)
    elif style == "linen":
        # Crisp off-white woven dress shirt
        for y in range(0, h, 4):
            c = tuple(max(0, min(255, (bc[i] * 6 + ac[i]) // 7)) for i in range(3))
            draw.line([(0, y), (w, y)], fill=c)
        for x in range(0, w, 4):
            c = tuple(max(0, min(255, (bc[i] * 7 + ac[i]) // 8)) for i in range(3))
            draw.line([(x, 0), (x, h)], fill=c)
    elif style == "owl_rolled":
        # UV.v=0 (shoulder, PIL bottom y=h) -> UV.v=1 (wrist, PIL top y=0)
        fc = _to_u8(forearm_rgb or (0.33, 0.24, 0.175))
        fa = _to_u8(forearm_accent or (0.175, 0.12, 0.082))
        shirt_top = int(h * 0.48)
        draw.rectangle([(0, shirt_top), (w, h)], fill=bc)
        for y in range(shirt_top, h, 4):
            c = tuple(max(0, bc[i] - 6) for i in range(3))
            draw.line([(0, y), (w, y)], fill=c)
        # Dark leather bartender sleeve garter band
        garter_y0, garter_y1 = int(h * 0.62), int(h * 0.69)
        draw.rectangle([(0, garter_y0), (w, garter_y1)], fill=ac)
        # Rolled cuff shadow crease
        draw.rectangle([(0, shirt_top - 4), (w, shirt_top + 6)], fill=tuple(max(0, bc[i] - 28) for i in range(3)))
        # Mottled brown owl feathers from elbow to wrist
        draw.rectangle([(0, 0), (w, shirt_top - 4)], fill=fc)
        for row, y in enumerate(range(0, shirt_top - 4, 10)):
            offset = (row % 2) * 10
            for x in range(-10, w + 10, 20):
                draw.arc([(x + offset, y - 4), (x + offset + 18, y + 10)], 0, 180, fill=fa, width=2)

    # Subtle vertical ambient-occlusion darkening at waist seam & seat edge for lower torso
    if "LowerSuit" in name:
        px = img.load()
        for y in range(h):
            # y=0 is top (waist seam under bust), y=h-1 is bottom (chair seat)
            yf = y / float(h - 1)
            ao_top = 0.78 + 0.22 * smoothstep(0.0, 0.26, yf)
            ao_bot = 0.84 + 0.16 * (1.0 - smoothstep(0.75, 1.0, yf))
            ao = ao_top * ao_bot
            for x in range(w):
                r, g, b = px[x, y]
                px[x, y] = (int(r * ao), int(g * ao), int(b * ao))

    png_path = os.path.join(tmp_dir, f"{name}.png")
    img.save(png_path)

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.20

    tex_node = nt.nodes.new("ShaderNodeTexImage")
    bimg = bpy.data.images.load(png_path)
    bimg.colorspace_settings.name = "sRGB"
    bimg.pack()
    tex_node.image = bimg
    nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def make_simple_material(name, srgb, roughness=0.78, metallic=0.0, specular=0.22):
    """Create a Principled BSDF material converting sRGB -> Linear RGB properly."""
    lin = srgb_to_linear(srgb)
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


# ---------------------------------------------------------------------------
# Geometry Builders
# ---------------------------------------------------------------------------
def import_and_normalize_bust(glb_path, top_y):
    """Import bust GLB, normalize facing +Z (glTF) / -Y (Blender), centered X=0/Z=0, Y in [0.72, top_y]."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    new_objs = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in new_objs if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh found in {glb_path}")

    mesh_obj = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = mesh_obj
        bpy.ops.object.join()

    mw = mesh_obj.matrix_world.copy()
    pts = [mw @ v.co for v in mesh_obj.data.vertices]
    min_x = min(p.x for p in pts)
    max_x = max(p.x for p in pts)
    min_y = min(p.y for p in pts)
    max_y = max(p.y for p in pts)
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)

    h = max_z - min_z
    s = (top_y - 0.72) / h
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)

    for v in mesh_obj.data.vertices:
        p = mw @ v.co
        v.co = Vector(((p.x - cx) * s, (p.y - cy) * s, 0.72 + (p.z - min_z) * s))

    mesh_obj.parent = None
    mesh_obj.rotation_mode = "XYZ"
    mesh_obj.matrix_world = Matrix.Identity(4)
    mesh_obj.data.update()

    for o in new_objs:
        if o != mesh_obj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)

    return mesh_obj


def trim_bust_arm_stubs(mesh_obj, spec, cap_mat):
    """
    Cleanly bisect away the static hanging arm stubs outside the torso armhole
    planes so raising the new articulated arms never produces double-arms.
    Preserves 100% of UVs and Material_0 on every surviving bust face.
    """
    cap_slot_idx = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(cap_mat)

    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    cut_y_max = spec["cut_y_max"]
    x_top = spec["cut_x_top"]
    x_bot = spec["cut_x_bot"]
    y_bot = 0.72

    dx = x_top - x_bot
    dz = cut_y_max - y_bot

    for side in (1.0, -1.0):
        p_co = Vector((side * x_bot, 0.0, y_bot))
        p_no = Vector((side, 0.0, -dx / dz)).normalized()

        geom = []
        for f in bm.faces:
            c = f.calc_center_median()
            if c.z < cut_y_max + 0.04 and side * c.x > 0.05:
                geom.append(f)
        geom_edges = set()
        geom_verts = set()
        for f in geom:
            for e in f.edges:
                geom_edges.add(e)
            for v in f.verts:
                geom_verts.add(v)
        all_geom = list(geom) + list(geom_edges) + list(geom_verts)
        if not all_geom:
            continue

        ret = bmesh.ops.bisect_plane(
            bm,
            geom=all_geom,
            plane_co=p_co,
            plane_no=p_no,
            clear_inner=False,
            clear_outer=True,
            dist=1e-4,
        )

        cut_edges = [e for e in ret.get("geom_cut", []) if isinstance(e, bmesh.types.BMEdge) and e.is_valid]
        if cut_edges:
            filled = bmesh.ops.contextual_create(bm, geom=cut_edges)
            cap_faces = filled.get("faces", [])
            for f in cap_faces:
                f.material_index = cap_slot_idx
                f.smooth = True
            if cap_faces:
                bmesh.ops.recalc_face_normals(bm, faces=cap_faces)

    # IMPORTANT: Never run recalc_face_normals on the full Hunyuan3D bust mesh!
    # Its micro-crevices are non-manifold and already outward-facing; global recalc flips patches inside-out.
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()


def build_lower_torso(spec, mat):
    """
    Build a smooth tailored seated lower torso / hips extension from
    Y=0.80m (tucked seamlessly inside the bust waist) down to Y=0.44m (chair seat).
    Subtle forward seated thigh contour without bell-bottom flaring.
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    n_seg = 32
    n_rings = 14
    y_top = 0.80
    y_bot = 0.44

    rings = []
    for ri in range(n_rings + 1):
        t = ri / n_rings  # 0 at top (waist), 1 at bottom (chair seat)
        gy = y_top + (y_bot - y_top) * t
        # Gentle anatomical hip swell peaking around mid-hips, tapering slightly at chair seat
        s_hip = math.sin(min(1.0, t * 1.15) * math.pi * 0.5)
        rx = spec["waist_rx"] * (1.0 - s_hip) + spec["hip_rx"] * s_hip
        rz = spec["waist_rz"] * (1.0 - s_hip) + spec["hip_rz"] * s_hip
        if ri == 0:
            rx *= 0.94
            rz *= 0.94
        elif ri == n_rings:
            rx *= 0.96
            rz *= 0.96

        lap_fwd = 0.048 * smoothstep(0.40, 0.95, t)
        cz = spec["waist_cz"] + lap_fwd * 0.45

        ring_verts = []
        for si in range(n_seg):
            ang = (si / n_seg) * math.tau
            gx = rx * math.cos(ang)
            sin_a = math.sin(ang)
            gz = cz + rz * sin_a + (lap_fwd * max(0.0, sin_a) ** 1.5)
            v = bm.verts.new(gltf_to_bl((gx, gy, gz)))
            ring_verts.append(v)
        rings.append((ring_verts, 1.0 - t))

    for ri in range(n_rings):
        r0, v0 = rings[ri]
        r1, v1 = rings[ri + 1]
        for si in range(n_seg):
            sn = (si + 1) % n_seg
            u0 = si / n_seg
            u1 = (si + 1) / n_seg
            f = bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))
            f.smooth = True
            for loop, uv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
                loop[uv_layer].uv = uv

    f_top = bm.faces.new(rings[0][0])
    f_top.smooth = False
    f_bot = bm.faces.new(list(reversed(rings[-1][0])))
    f_bot.smooth = False

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(f"{spec['name']}_LowerTorso_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)

    obj = bpy.data.objects.new("LowerTorso", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _eval_bezier_quad(p0, p1, p2, t):
    u = 1.0 - t
    return (u * u) * p0 + (2.0 * u * t) * p1 + (t * t) * p2


def _parallel_transport_frames(points, init_up=Vector((0, 0, 1))):
    """Compute smooth twist-free (tangent, normal, binormal) frames along a 3D polyline."""
    n = len(points)
    tangents = []
    for i in range(n):
        if i == 0:
            t = (points[1] - points[0]).normalized()
        elif i == n - 1:
            t = (points[-1] - points[-2]).normalized()
        else:
            t = (points[i + 1] - points[i - 1]).normalized()
        tangents.append(t)

    t0 = tangents[0]
    n0 = init_up - t0 * init_up.dot(t0)
    if n0.length < 1e-4:
        n0 = Vector((1, 0, 0)) - t0 * t0.x
    n0.normalize()
    b0 = t0.cross(n0).normalized()

    frames = [(t0, n0, b0)]
    for i in range(1, n):
        t_prev, n_prev, _ = frames[-1]
        t_cur = tangents[i]
        axis = t_prev.cross(t_cur)
        if axis.length > 1e-6:
            angle = math.acos(max(-1.0, min(1.0, t_prev.dot(t_cur))))
            rot = Matrix.Rotation(angle, 3, axis.normalized())
            n_cur = (rot @ n_prev).normalized()
        else:
            n_cur = n_prev.copy()
        n_cur = (n_cur - t_cur * n_cur.dot(t_cur)).normalized()
        b_cur = t_cur.cross(n_cur).normalized()
        frames.append((t_cur, n_cur, b_cur))
    return frames


def _add_tapered_capsule(bm, uv_layer, p_start, p_end, r_start, r_end,
                         mat_idx=0, n_seg=10, n_rings=4):
    """Add a smooth rounded capsule/phalanx segment between p_start and p_end."""
    axis = p_end - p_start
    length = axis.length
    if length < 1e-5:
        return []
    t_dir = axis / length
    up = Vector((0, 0, 1)) if abs(t_dir.z) < 0.9 else Vector((1, 0, 0))
    n_dir = (up - t_dir * up.dot(t_dir)).normalized()
    b_dir = t_dir.cross(n_dir).normalized()

    created_verts = []
    ring_list = []

    p_tip0 = p_start - t_dir * (r_start * 0.65)
    v_tip0 = bm.verts.new(p_tip0)
    created_verts.append(v_tip0)

    for i in range(n_rings + 1):
        f = i / n_rings
        center = p_start.lerp(p_end, f)
        r = r_start * (1.0 - f) + r_end * f
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            pt = center + (n_dir * math.cos(ang) + b_dir * math.sin(ang)) * r
            v = bm.verts.new(pt)
            ring.append(v)
            created_verts.append(v)
        ring_list.append((ring, f))

    p_tip1 = p_end + t_dir * (r_end * 0.72)
    v_tip1 = bm.verts.new(p_tip1)
    created_verts.append(v_tip1)

    r0 = ring_list[0][0]
    for s in range(n_seg):
        sn = (s + 1) % n_seg
        f = bm.faces.new((v_tip0, r0[sn], r0[s]))
        f.material_index = mat_idx
        f.smooth = True

    for i in range(n_rings):
        ra, va = ring_list[i]
        rb, vb = ring_list[i + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_seg, va), ((s + 1) / n_seg, va), ((s + 1) / n_seg, vb), (s / n_seg, vb)]):
                lp[uv_layer].uv = uv

    rl = ring_list[-1][0]
    for s in range(n_seg):
        sn = (s + 1) % n_seg
        f = bm.faces.new((rl[s], rl[sn], v_tip1))
        f.material_index = mat_idx
        f.smooth = True

    return created_verts


def build_arm_and_hand(spec, side_sign, sleeve_mat, cuff_mat, hand_mat, ring_mat=None):
    """
    Build a smooth articulated tailored arm (full deltoid shoulder dome nested
    inside the tailored armhole -> UpperArm -> Elbow -> Forearm -> White Shirt Cuff
    -> Stylized Sculpted Hand with opposable thumb + 4 curled fingers).
    """
    side_tag = "L" if side_sign > 0 else "R"

    sh_g = Vector((side_sign * spec["shoulder"][0], spec["shoulder"][1], spec["shoulder"][2]))
    el_g = Vector((side_sign * spec["elbow"][0], spec["elbow"][1], spec["elbow"][2]))
    wr_g = Vector((side_sign * spec["wrist"][0], spec["wrist"][1], spec["wrist"][2]))
    ht_g = Vector((side_sign * spec["hand_tip"][0], spec["hand_tip"][1], spec["hand_tip"][2]))

    p_sh = gltf_to_bl(sh_g)
    p_el = gltf_to_bl(el_g)
    p_wr = gltf_to_bl(wr_g)
    p_ht = gltf_to_bl(ht_g)

    r_sh, r_up, r_el, r_wr = spec["arm_radii"]

    # Tuck shoulder socket slightly inward and upward so the tailored deltoid crown
    # merges smoothly into the bust's shoulder line with zero step!
    inward_dir = Vector((-side_sign, 0.0, 0.0))
    p_socket = p_sh + inward_dir * (r_sh * 0.65) + Vector((0.0, 0.0, r_sh * 0.14))

    n_sleeve_rings = 28
    n_seg = 24
    pts = []
    ts = []
    radii = []

    p_pre_el = p_sh.lerp(p_el, 0.68)
    p_post_el = p_el.lerp(p_wr, 0.32)

    for i in range(n_sleeve_rings + 1):
        t = i / n_sleeve_rings
        ts.append(t)
        if t <= 0.34:
            u = t / 0.34
            # Curved shoulder-crown arc from socket -> p_sh -> p_pre_el
            p = _eval_bezier_quad(p_socket, p_sh + Vector((0.0, 0.0, r_sh * 0.08)), p_pre_el, u)
            if t < 0.12:
                cap_u = t / 0.12
                r = r_sh * (0.52 + 0.56 * math.sin(cap_u * math.pi * 0.5))
            else:
                u2 = (t - 0.12) / 0.22
                r = (r_sh * 1.08) * (1.0 - u2) + r_up * u2
        elif t <= 0.66:
            u = (t - 0.34) / 0.32
            p = _eval_bezier_quad(p_pre_el, p_el, p_post_el, u)
            r = r_up * (1.0 - u) + r_el * u
        else:
            u = (t - 0.66) / 0.34
            p = p_post_el.lerp(p_wr, u)
            r = r_el * (1.0 - u) + r_wr * u

        if spec.get("rolled_forearm") and 0.44 <= t <= 0.53:
            bump = math.sin(((t - 0.44) / 0.09) * math.pi)
            r *= (1.0 + 0.15 * bump)

        pts.append(p)
        radii.append(r)

    frames = _parallel_transport_frames(pts, init_up=Vector((0, 0, 1)))

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    w_layer = bm.verts.layers.float.new("arm_param")

    sleeve_rings = []
    v_sh_cap = bm.verts.new(p_socket + inward_dir * (r_sh * 0.18))
    v_sh_cap[w_layer] = 0.0

    for pt, rad, (t_vec, n_vec, b_vec), t_val in zip(pts, radii, frames, ts):
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            rx_local = rad * 1.05
            ry_local = rad * 0.94
            pos = pt + n_vec * (math.cos(ang) * rx_local) + b_vec * (math.sin(ang) * ry_local)
            v = bm.verts.new(pos)
            v[w_layer] = t_val
            ring.append(v)
        sleeve_rings.append((ring, t_val))

    for s in range(n_seg):
        sn = (s + 1) % n_seg
        f = bm.faces.new((v_sh_cap, sleeve_rings[0][0][sn], sleeve_rings[0][0][s]))
        f.material_index = 0
        f.smooth = True

    for i in range(n_sleeve_rings):
        r0, v0 = sleeve_rings[i]
        r1, v1 = sleeve_rings[i + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = 0
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_seg, v0), ((s + 1) / n_seg, v0), ((s + 1) / n_seg, v1), (s / n_seg, v1)]):
                lp[uv_layer].uv = uv

    hand_fwd = (p_ht - p_wr).normalized()
    hand_up = Vector((0, 0, 1))
    hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd)).normalized()
    hand_inward = Vector((-side_sign, 0.0, 0.0))
    hand_inward = (hand_inward - hand_fwd * hand_inward.dot(hand_fwd) - hand_up * hand_inward.dot(hand_up)).normalized()

    if spec["has_cuff"]:
        cuff_len = 0.028
        cuff_r = r_wr * 0.90
        cuff_rings = []
        for cf in (0.0, 0.35, 1.0):
            cp = p_wr + hand_fwd * (-0.008 + cf * cuff_len)
            cr = cuff_r * (1.03 if cf < 0.5 else 0.97)
            cring = []
            for s in range(n_seg):
                ang = (s / n_seg) * math.tau
                pos = cp + hand_up * (math.cos(ang) * cr * 0.86) + hand_inward * (math.sin(ang) * cr * 1.04)
                v = bm.verts.new(pos)
                v[w_layer] = 0.96 + 0.06 * cf
                cring.append(v)
            cuff_rings.append(cring)
        for ci in range(len(cuff_rings) - 1):
            ra, rb = cuff_rings[ci], cuff_rings[ci + 1]
            for s in range(n_seg):
                sn = (s + 1) % n_seg
                f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
                f.material_index = 1
                f.smooth = True
        f_sl_end = bm.faces.new(sleeve_rings[-1][0])
        f_sl_end.material_index = 0
        f_cuff_end = bm.faces.new(cuff_rings[-1])
        f_cuff_end.material_index = 1
        palm_origin = p_wr + hand_fwd * 0.016
    else:
        f_sl_end = bm.faces.new(sleeve_rings[-1][0])
        f_sl_end.material_index = 0
        palm_origin = p_wr + hand_fwd * 0.002

    # Sculpted Hand: Rounded Arched Palm + Opposable Thumb + 4 Curled Fingers
    hs = spec["hand_scale"]
    palm_len = 0.058 * hs
    palm_w = 0.038 * hs
    palm_h = 0.018 * hs

    palm_rings = []
    n_p_seg = 16
    for pi in range(6):
        pf = pi / 5.0
        arch_z = -0.006 * hs * (pf ** 2)
        pc = palm_origin + hand_fwd * (pf * palm_len) + hand_up * arch_z
        w_scale = 0.72 + 0.34 * math.sin(pf * math.pi * 0.72)
        h_scale = 0.94 - 0.16 * pf
        pring = []
        for s in range(n_p_seg):
            ang = (s / n_p_seg) * math.tau
            cu = math.cos(ang)
            si = math.sin(ang)
            if cu < 0:
                cu *= 0.78
            pos = pc + hand_up * (cu * palm_h * h_scale) + hand_inward * (si * palm_w * w_scale)
            v = bm.verts.new(pos)
            v[w_layer] = 1.06 + 0.15 * pf
            pring.append(v)
        palm_rings.append(pring)

    for pi in range(len(palm_rings) - 1):
        ra, rb = palm_rings[pi], palm_rings[pi + 1]
        for s in range(n_p_seg):
            sn = (s + 1) % n_p_seg
            f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
            f.material_index = 2
            f.smooth = True

    f_p0 = bm.faces.new(list(reversed(palm_rings[0])))
    f_p0.material_index = 2
    f_p1 = bm.faces.new(palm_rings[-1])
    f_p1.material_index = 2

    finger_specs = [
        (+0.72, 0.96, 0.0098, 22.0, 44.0),  # Index
        (+0.24, 1.06, 0.0102, 26.0, 48.0),  # Middle
        (-0.24, 0.98, 0.0096, 30.0, 52.0),  # Ring
        (-0.72, 0.80, 0.0086, 34.0, 56.0),  # Pinky
    ]
    knuckle_base = palm_origin + hand_fwd * (palm_len * 0.94) - hand_up * (0.005 * hs)

    for fi, (lat, l_sc, r_f, c1_deg, c2_deg) in enumerate(finger_specs):
        f_rad = r_f * hs
        f_len1 = 0.029 * hs * l_sc
        f_len2 = 0.023 * hs * l_sc
        splay = hand_inward * (lat * 0.08)
        k_pos = knuckle_base + hand_inward * (lat * palm_w * 0.92) + hand_fwd * (0.004 * hs * (1.0 - abs(lat)))

        a1 = math.radians(c1_deg)
        dir1 = (hand_fwd * math.cos(a1) - hand_up * math.sin(a1) + splay).normalized()
        mid_pos = k_pos + dir1 * f_len1

        a2 = math.radians(c2_deg)
        dir2 = (hand_fwd * math.cos(a2) - hand_up * math.sin(a2) + splay * 0.5).normalized()
        tip_pos = mid_pos + dir2 * f_len2

        v1 = _add_tapered_capsule(bm, uv_layer, k_pos, mid_pos, f_rad, f_rad * 0.86, mat_idx=2, n_seg=8, n_rings=3)
        v2 = _add_tapered_capsule(bm, uv_layer, mid_pos, tip_pos, f_rad * 0.84, f_rad * 0.66, mat_idx=2, n_seg=8, n_rings=3)
        for v in v1 + v2:
            v[w_layer] = 1.25

        if spec.get("has_ring") and ring_mat is not None and fi == 2:
            r_pos = k_pos.lerp(mid_pos, 0.35)
            vr = _add_tapered_capsule(
                bm, uv_layer,
                r_pos - dir1 * (0.0035 * hs),
                r_pos + dir1 * (0.0035 * hs),
                f_rad * 1.20, f_rad * 1.20,
                mat_idx=3, n_seg=12, n_rings=2,
            )
            for v in vr:
                v[w_layer] = 1.25

    # Opposable Thumb
    t_rad = 0.0114 * hs
    t_base = palm_origin + hand_fwd * (palm_len * 0.28) + hand_inward * (palm_w * 0.82) - hand_up * (0.004 * hs)
    t_dir1 = (hand_fwd * 0.68 + hand_inward * 0.64 - hand_up * 0.35).normalized()
    t_mid = t_base + t_dir1 * (0.027 * hs)
    t_dir2 = (hand_fwd * 0.82 + hand_inward * 0.36 - hand_up * 0.44).normalized()
    t_tip = t_mid + t_dir2 * (0.023 * hs)

    vt1 = _add_tapered_capsule(bm, uv_layer, t_base, t_mid, t_rad, t_rad * 0.88, mat_idx=2, n_seg=10, n_rings=3)
    vt2 = _add_tapered_capsule(bm, uv_layer, t_mid, t_tip, t_rad * 0.86, t_rad * 0.68, mat_idx=2, n_seg=10, n_rings=3)
    for v in vt1 + vt2:
        v[w_layer] = 1.25

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    param_list = [v[w_layer] for v in bm.verts]

    mesh = bpy.data.meshes.new(f"{spec['name']}_Arm_{side_tag}_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(hand_mat)
    if ring_mat is not None:
        mesh.materials.append(ring_mat)

    obj = bpy.data.objects.new(f"Arm_{side_tag}", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, param_list


# ---------------------------------------------------------------------------
# Armature Construction & Smooth Spatial Weight Painting
# ---------------------------------------------------------------------------
BONE_NAMES = [
    "Root", "Spine", "Neck", "Head",
    "UpperArm_L", "Forearm_L", "Hand_L",
    "UpperArm_R", "Forearm_R", "Hand_R",
]


def build_armature(spec):
    arm_data = bpy.data.armatures.new("Armature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    neck_y = spec["neck_y"]
    head_top_y = min(spec["top_y"] - 0.05, 1.62 if spec["top_y"] <= 1.70 else spec["top_y"] - 0.08)

    def add_bone(name, head_g, tail_g, parent_name=None, connect=False, roll_target=Vector((0, -1, 0))):
        b = eb.new(name)
        b.head = gltf_to_bl(head_g)
        b.tail = gltf_to_bl(tail_g)
        if parent_name:
            b.parent = eb[parent_name]
            b.use_connect = connect
        b.align_roll(roll_target)
        return b

    add_bone("Root", (0.0, 0.44, 0.0), (0.0, 0.62, 0.0), None, False)
    add_bone("Spine", (0.0, 0.62, 0.0), (0.0, 1.06, 0.0), "Root", True)
    add_bone("Neck", (0.0, 1.06, 0.0), (0.0, neck_y, 0.0), "Spine", True)
    add_bone("Head", (0.0, neck_y, 0.0), (0.0, head_top_y, 0.0), "Neck", True)

    for side_sign, tag in ((1.0, "L"), (-1.0, "R")):
        sh = (side_sign * spec["shoulder"][0], spec["shoulder"][1], spec["shoulder"][2])
        el = (side_sign * spec["elbow"][0], spec["elbow"][1], spec["elbow"][2])
        wr = (side_sign * spec["wrist"][0], spec["wrist"][1], spec["wrist"][2])
        ht = (side_sign * spec["hand_tip"][0], spec["hand_tip"][1], spec["hand_tip"][2])

        add_bone(f"UpperArm_{tag}", sh, el, "Spine", False, roll_target=Vector((0, -1, 0)))
        add_bone(f"Forearm_{tag}", el, wr, f"UpperArm_{tag}", True, roll_target=Vector((0, 0, 1)))
        add_bone(f"Hand_{tag}", wr, ht, f"Forearm_{tag}", True, roll_target=Vector((0, 0, 1)))

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.rotation_mode = "XYZ"
    return arm_obj


def attach_to_armature(mesh_obj, arm_obj):
    mesh_obj.parent = arm_obj
    mesh_obj.matrix_parent_inverse = Matrix.Identity(4)
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    for bname in BONE_NAMES:
        if bname not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=bname)


def weight_bust_mesh(bust_obj, spec):
    vg_spine = bust_obj.vertex_groups["Spine"]
    vg_neck = bust_obj.vertex_groups["Neck"]
    vg_head = bust_obj.vertex_groups["Head"]

    neck_lo = spec["neck_lo"]
    neck_hi = spec["neck_hi"]
    neck_z = spec["neck_z"]
    r_in = spec["collar_r_inner"]
    r_out = spec["collar_r_outer"]

    for v in bust_obj.data.vertices:
        g = bl_to_gltf(v.co)
        gy = g.y
        r_xz = math.hypot(g.x, g.z - neck_z)

        u_vert = smoothstep(neck_lo, neck_hi, gy)
        above_collar = smoothstep(neck_hi - 0.04, neck_hi + 0.02, gy)
        radial_core = 1.0 - smoothstep(r_in, r_out, r_xz)
        collar_mask = max(above_collar, radial_core)

        u = u_vert * collar_mask

        w_spine = 1.0 - smoothstep(0.0, 0.62, u)
        w_head = smoothstep(0.38, 1.0, u)
        w_neck = max(0.0, 1.0 - w_spine - w_head)

        total = w_spine + w_neck + w_head
        if total < 1e-6:
            w_spine, w_neck, w_head = 1.0, 0.0, 0.0
        else:
            w_spine /= total
            w_neck /= total
            w_head /= total

        if w_spine > 1e-4:
            vg_spine.add([v.index], w_spine, "REPLACE")
        if w_neck > 1e-4:
            vg_neck.add([v.index], w_neck, "REPLACE")
        if w_head > 1e-4:
            vg_head.add([v.index], w_head, "REPLACE")


def weight_lower_torso_mesh(lower_obj):
    vg_root = lower_obj.vertex_groups["Root"]
    vg_spine = lower_obj.vertex_groups["Spine"]

    for v in lower_obj.data.vertices:
        gy = v.co.z
        w_spine = smoothstep(0.50, 0.68, gy)
        w_root = 1.0 - w_spine
        if w_root > 1e-4:
            vg_root.add([v.index], w_root, "REPLACE")
        if w_spine > 1e-4:
            vg_spine.add([v.index], w_spine, "REPLACE")


def weight_arm_mesh(arm_obj, param_list, side_tag):
    vg_up = arm_obj.vertex_groups[f"UpperArm_{side_tag}"]
    vg_fa = arm_obj.vertex_groups[f"Forearm_{side_tag}"]
    vg_ha = arm_obj.vertex_groups[f"Hand_{side_tag}"]

    for idx, t in enumerate(param_list):
        if t <= 0.40:
            vg_up.add([idx], 1.0, "REPLACE")
        elif t < 0.60:
            w_fa = smoothstep(0.40, 0.60, t)
            w_up = 1.0 - w_fa
            if w_up > 1e-4:
                vg_up.add([idx], w_up, "REPLACE")
            if w_fa > 1e-4:
                vg_fa.add([idx], w_fa, "REPLACE")
        elif t <= 0.92:
            vg_fa.add([idx], 1.0, "REPLACE")
        elif t < 1.02:
            w_ha = smoothstep(0.92, 1.02, t)
            w_fa = 1.0 - w_ha
            if w_fa > 1e-4:
                vg_fa.add([idx], w_fa, "REPLACE")
            if w_ha > 1e-4:
                vg_ha.add([idx], w_ha, "REPLACE")
        else:
            vg_ha.add([idx], 1.0, "REPLACE")


# ---------------------------------------------------------------------------
# Single-Character Build & Export Pipeline
# ---------------------------------------------------------------------------
def process_character(spec, input_dir, output_dir, tmp_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name = spec["name"]
    in_path = os.path.join(input_dir, f"{name}.glb")
    out_path = os.path.join(output_dir, f"{name}.glb")

    bust_obj = import_and_normalize_bust(in_path, spec["top_y"])
    bust_obj.name = "Bust"

    lower_mat = make_fabric_material(
        f"{name}_LowerSuitMat",
        spec["lower_style"],
        spec["suit_color"],
        spec["suit_accent"],
        roughness=spec["sleeve_roughness"],
        trouser_rgb=spec["trouser_color"],
        tmp_dir=tmp_dir,
    )
    cap_mat = make_simple_material(
        f"{name}_ArmholeCapMat",
        spec["suit_color"],
        roughness=spec["sleeve_roughness"],
        specular=0.18,
    )
    sleeve_mat = make_fabric_material(
        f"{name}_SleeveMat",
        spec["sleeve_style"],
        spec["sleeve_color"],
        spec["sleeve_accent"],
        roughness=spec["sleeve_roughness"],
        forearm_rgb=spec.get("forearm_color"),
        forearm_accent=spec.get("forearm_accent"),
        tmp_dir=tmp_dir,
    )
    cuff_mat = make_simple_material(f"{name}_CuffMat", spec["cuff_color"], roughness=0.82, specular=0.18)
    hand_mat = make_simple_material(f"{name}_HandMat", spec["hand_color"], roughness=spec["hand_roughness"], specular=0.22)
    ring_mat = (
        make_simple_material(f"{name}_GoldRingMat", (0.90, 0.72, 0.28), roughness=0.22, metallic=0.92, specular=0.6)
        if spec.get("has_ring")
        else None
    )

    trim_bust_arm_stubs(bust_obj, spec, cap_mat)

    lower_obj = build_lower_torso(spec, lower_mat)
    arm_l_obj, params_l = build_arm_and_hand(spec, +1.0, sleeve_mat, cuff_mat, hand_mat, ring_mat=None)
    arm_r_obj, params_r = build_arm_and_hand(spec, -1.0, sleeve_mat, cuff_mat, hand_mat, ring_mat=ring_mat)

    arm_obj = build_armature(spec)
    for mobj in (bust_obj, lower_obj, arm_l_obj, arm_r_obj):
        attach_to_armature(mobj, arm_obj)

    weight_bust_mesh(bust_obj, spec)
    weight_lower_torso_mesh(lower_obj)
    weight_arm_mesh(arm_l_obj, params_l, "L")
    weight_arm_mesh(arm_r_obj, params_r, "R")

    os.makedirs(output_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (arm_obj, bust_obj, lower_obj, arm_l_obj, arm_r_obj):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_skins=True,
        export_all_influences=False,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_apply=False,
    )

    head_pos = (0.0, spec["neck_y"], 0.0)
    hand_r_pos = (-spec["wrist"][0], spec["wrist"][1], spec["wrist"][2])
    hand_l_pos = (spec["wrist"][0], spec["wrist"][1], spec["wrist"][2])
    size_mb = os.path.getsize(out_path) / (1024 * 1024)
    print(
        f"[OK] {name}.glb ({size_mb:.2f} MB) | bones={len(arm_obj.data.bones)} | "
        f"Head_joint={tuple(round(v, 3) for v in head_pos)} | "
        f"Hand_R={tuple(round(v, 3) for v in hand_r_pos)} | "
        f"Hand_L={tuple(round(v, 3) for v in hand_l_pos)}"
    )


# ---------------------------------------------------------------------------
# Actively-Posed Visual QA Verification Sheet Renderer (1440x900)
# ---------------------------------------------------------------------------
def _aim_pose_bone_in_armature_space(arm_obj, bone_name, target_dir_gltf):
    """
    Rotate `bone_name` in pose mode so its +Y axis points along `target_dir_gltf`
    (given in the character's glTF Y-up coordinate space, facing +Z).
    Guarantees 100% intuitive, axis-exact posing regardless of bone roll!
    """
    bpy.context.view_layer.update()
    pb = arm_obj.pose.bones[bone_name]
    target_bl = gltf_to_bl(target_dir_gltf).normalized()
    # Current bone +Y direction in armature space
    cur_mat = pb.matrix.to_3x3()
    cur_dir = (cur_mat @ Vector((0.0, 1.0, 0.0))).normalized()
    q_delta = cur_dir.rotation_difference(target_bl)
    # Apply q_delta in armature space -> convert to local basis rotation
    # pb.matrix_basis' = rest_to_pose_inv @ q_delta @ rest_to_pose
    # Simpler: set pb.matrix directly preserving head translation
    new_rot = q_delta.to_matrix() @ cur_mat
    new_mat = new_rot.to_4x4()
    new_mat.translation = pb.matrix.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def render_qa_sheet(output_dir, qa_image_path):
    """
    Re-import all 5 exported rigged .glb files from `output_dir`, verify all 10
    exact bone names, pose all 5 characters actively (head turned ~30° sideways +
    right arm raised toward temple / gesturing while left arm rests forward on
    tabletop), and render a crisp unobstructed 1440x900 QA verification sheet!
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg_lin = srgb_to_linear((0.12, 0.09, 0.08))
    bg.inputs[0].default_value = (bg_lin[0], bg_lin[1], bg_lin[2], 1.0)
    bg.inputs[1].default_value = 0.65

    lights = [
        ("KeyLight", (0.0, -5.0, 3.8), 1650.0, (1.0, 0.89, 0.74), 2.8),
        ("FillLight", (-4.8, -3.5, 2.2), 620.0, (0.84, 0.90, 1.0), 3.0),
        ("RimLight", (4.5, 3.2, 3.2), 820.0, (1.0, 0.78, 0.50), 2.2),
    ]
    for lname, loc, energy, color, size in lights:
        ld = bpy.data.lights.new(lname, type="AREA")
        ld.energy = energy
        ld.color = color
        ld.size = size
        lo = bpy.data.objects.new(lname, ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 1.10)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    # Dark speakeasy wood floor at chair-seat height Z=0.44 (no obstructing bar across hands!)
    seat_mat = make_simple_material("QASeatFloor", (0.13, 0.09, 0.07), roughness=0.84, specular=0.18)
    bpy.ops.mesh.primitive_plane_add(size=18.0, location=(0.0, 0.0, 0.44))
    bpy.context.active_object.data.materials.append(seat_mat)

    # Subtle slim brass hairline at Y=0.90 behind the characters to indicate tabletop height without blocking arms
    brass_mat = make_simple_material("QATableLine", (0.72, 0.55, 0.22), roughness=0.35, metallic=0.85, specular=0.5)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.004, depth=6.6, location=(0.0, 0.35, 0.90), rotation=(0.0, math.pi / 2, 0.0))
    bpy.context.active_object.data.materials.append(brass_mat)

    # Per-character active poses (head turn ~30°+, right arm raised toward temple or gesturing!)
    pose_specs = {
        "don-porky": {
            "spine_euler": (5.0, 0.0, 0.0),
            "neck_euler": (0.0, 12.0, 0.0),
            "head_euler": (4.0, 22.0, -5.0),        # +34° head turn
            "upper_r_dir": (-0.65, 0.22, 0.72),     # Right arm raised forward & out
            "forearm_r_dir": (0.48, 0.84, 0.25),    # Forearm bent up toward right temple (revolver pose!)
            "hand_r_dir": (0.75, 0.55, 0.20),
        },
        "clucky": {
            "spine_euler": (7.0, -4.0, 0.0),
            "neck_euler": (0.0, -14.0, 4.0),
            "neck_scale": (1.0, 1.22, 1.0),         # Classic vertical Liar's Bar neck stretch!
            "head_euler": (-5.0, -20.0, 8.0),       # -34° anxious look
            "upper_r_dir": (-0.58, 0.28, 0.76),     # Right arm raised nervously
            "forearm_r_dir": (0.35, 0.88, 0.32),
            "hand_r_dir": (0.55, 0.75, 0.35),
        },
        "madame-foxy": {
            "spine_euler": (-3.0, 4.0, 0.0),
            "neck_euler": (0.0, 10.0, 3.0),
            "head_euler": (4.0, 22.0, 7.0),         # +32° poised sideways glance
            "upper_r_dir": (-0.60, 0.25, 0.76),     # Right arm lifted elegantly toward temple
            "forearm_r_dir": (0.46, 0.85, 0.26),
            "hand_r_dir": (0.70, 0.62, 0.22),
        },
        "deadpan-shiba": {
            "spine_euler": (6.0, 0.0, 0.0),
            "neck_euler": (0.0, -10.0, 0.0),
            "head_euler": (3.0, -22.0, -4.0),       # -32° deadpan stare
            "upper_r_dir": (-0.38, -0.35, 0.85),    # Right arm slamming/reaching forward over table!
            "forearm_r_dir": (0.18, 0.15, 0.96),
            "hand_r_dir": (0.15, -0.10, 0.98),
        },
        "landlord-owl": {
            "spine_euler": (4.0, 0.0, 0.0),
            "neck_euler": (0.0, 22.0, 0.0),
            "head_euler": (0.0, 42.0, 3.0),         # Dramatic 64° owl head swivel!
            "upper_r_dir": (-0.64, 0.24, 0.72),     # Right feathered arm raised toward temple
            "forearm_r_dir": (0.46, 0.84, 0.28),
            "hand_r_dir": (0.72, 0.58, 0.24),
        },
    }

    spacing = 1.08
    for idx, spec in enumerate(CHARACTER_SPECS):
        name = spec["name"]
        glb_path = os.path.join(output_dir, f"{name}.glb")
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=glb_path)
        new_objs = [o for o in bpy.context.scene.objects if o not in before]

        arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
        if arm is None:
            raise RuntimeError(f"Exported {glb_path} missing Armature!")

        imported_bones = set(arm.data.bones.keys())
        missing = set(BONE_NAMES) - imported_bones
        if missing:
            raise RuntimeError(f"Exported {glb_path} missing bones: {missing}")

        x_pos = (idx - 2) * spacing
        arm.location = (x_pos, 0.0, 0.0)
        arm.rotation_mode = "XYZ"
        # Slight alternating 14° angle so you clearly see both depth of resting left arm & raised right arm
        arm.rotation_euler = (0.0, 0.0, math.radians(-14.0 if idx % 2 == 0 else 14.0))

        pcfg = pose_specs[name]
        for bname, key in (("Spine", "spine_euler"), ("Neck", "neck_euler"), ("Head", "head_euler")):
            pb = arm.pose.bones[bname]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = tuple(math.radians(a) for a in pcfg[key])
        if "neck_scale" in pcfg:
            arm.pose.bones["Neck"].scale = pcfg["neck_scale"]

        # Aim right arm cleanly in character glTF space (zero roll ambiguity!)
        _aim_pose_bone_in_armature_space(arm, "UpperArm_R", pcfg["upper_r_dir"])
        _aim_pose_bone_in_armature_space(arm, "Forearm_R", pcfg["forearm_r_dir"])
        _aim_pose_bone_in_armature_space(arm, "Hand_R", pcfg["hand_r_dir"])

    bpy.context.view_layer.update()

    # Wide-framed 40mm camera cleanly framing ALL 5 characters from seat (0.44) to crown (1.82)
    cam_data = bpy.data.cameras.new("QACam")
    cam_data.lens = 42.0
    cam = bpy.data.objects.new("QACam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0.0, -6.55, 1.62)
    cam.rotation_euler = (Vector((0.0, 0.0, 1.06)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    os.makedirs(os.path.dirname(qa_image_path), exist_ok=True)
    scene.render.filepath = qa_image_path
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered QA verification sheet: {qa_image_path}")


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", default="/data/home/work/input")
    parser.add_argument("--output-dir", default="/data/home/work/output/rigged")
    parser.add_argument("--qa-image", default="/data/home/work/output/rigged_characters_qa.png")
    parser.add_argument("--skip-qa", action="store_true")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    with tempfile.TemporaryDirectory(prefix="crooks_rig_") as tmp_dir:
        for spec in CHARACTER_SPECS:
            process_character(spec, args.input_dir, args.output_dir, tmp_dir)
    if not args.skip_qa and args.qa_image:
        render_qa_sheet(args.output_dir, args.qa_image)


if __name__ == "__main__":
    main()
