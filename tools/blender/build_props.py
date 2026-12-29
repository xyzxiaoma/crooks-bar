#!/usr/bin/env python3
"""
Crook's Bar — Hard-Surface Speakeasy Props & Tavern Modeler (Blender 4.x / 5.x)

Generates 11 high-craft, beveled, smooth-shaded, PBR-materialized .glb assets
in Y-up glTF 2.0 standard (meters), plus a 1440x900 multi-panel Cycles visual
verification contact sheet (`props_showcase.png`).

Usage:
    blender -b --python tools/blender/build_props.py -- \
        --out-dir godot/assets/models/props \
        --showcase-out props_showcase.png
"""

import argparse
import json
import math
import os
import random
import struct
import sys
import tempfile

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter, ImageFont

# ---------------------------------------------------------------------------
# Coordinate Convention Helpers
# ---------------------------------------------------------------------------
# Blender is Z-up; glTF 2.0 / Godot 4 is Y-up (+X right, +Y up, +Z forward).
# Blender's glTF exporter (export_yup=True) maps:
#   Blender (bx, by, bz) -> glTF (bx, bz, -by)
# Therefore, to author cleanly in glTF/Godot coordinates (gx, gy, gz):
#   to_bl(gx, gy, gz) = Vector((gx, -gz, gy))


def to_bl(x: float, y: float, z: float) -> Vector:
    return Vector((x, -z, y))


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_collection(name: str):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def link_obj(obj, parent=None) -> bpy.types.Object:
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def set_smooth(obj: bpy.types.Object) -> None:
    if obj.type != "MESH":
        return
    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def add_weighted_bevel(obj: bpy.types.Object, width: float = 0.003, segments: int = 2, angle_deg: float = 35.0) -> None:
    if obj.type != "MESH":
        return
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle_deg)
    mod.harden_normals = False
    mod.use_clamp_overlap = True


def apply_all_modifiers(obj: bpy.types.Object) -> None:
    if obj.type != "MESH" or not obj.modifiers:
        return
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for mod in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            pass
    obj.select_set(False)


def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mat=None, parent=None, smooth: bool = True) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, parent=parent)
    if mat is not None:
        if len(mesh.materials) == 0:
            mesh.materials.append(mat)
        else:
            mesh.materials[0] = mat
    if smooth:
        set_smooth(obj)
    return obj


def create_empty(name: str, gltf_loc=(0.0, 0.0, 0.0), parent=None) -> bpy.types.Object:
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.08
    empty.location = to_bl(*gltf_loc)
    link_obj(empty, parent=parent)
    return empty


def bm_add_lathe(
    bm: bmesh.types.BMesh,
    profile_rz: list,
    segments: int = 48,
    center_gltf=(0.0, 0.0, 0.0),
    axis: str = "Y",
    cap_bottom: bool = True,
    cap_top: bool = True,
    flute_count: int = 0,
    flute_amp: float = 0.0,
    flute_y_range=None,
    uv_cylindrical: bool = False,
):
    """
    Revolve a list of (radius, height) pairs around an axis ('Y' = glTF up, 'Z' = glTF forward).
    Optionally modulates radius with sinusoidal flutes within flute_y_range.
    """
    cx, cy, cz = center_gltf
    rings = []
    uv_layer = bm.loops.layers.uv.verify() if uv_cylindrical else None
    y_min = min(h for _, h in profile_rz)
    y_max = max(h for _, h in profile_rz)
    y_span = max(1e-6, y_max - y_min)

    for r_base, h in profile_rz:
        ring = []
        in_flute = (
            flute_count > 0
            and flute_amp != 0.0
            and (flute_y_range is None or (flute_y_range[0] <= h <= flute_y_range[1]))
        )
        # Smooth flute taper near ends of range
        flute_weight = 1.0
        if in_flute and flute_y_range is not None:
            lo, hi = flute_y_range
            span = max(1e-5, hi - lo)
            t = (h - lo) / span
            flute_weight = math.sin(max(0.0, min(1.0, t)) * math.pi) ** 0.45

        for i in range(segments):
            ang = (i / segments) * math.tau
            r = r_base
            if in_flute:
                r += flute_amp * flute_weight * math.cos(ang * flute_count)
            ca, sa = math.cos(ang), math.sin(ang)
            if axis == "Y":
                pt = to_bl(cx + r * ca, cy + h, cz + r * sa)
            elif axis == "Z":
                pt = to_bl(cx + r * ca, cy + r * sa, cz + h)
            else:  # X
                pt = to_bl(cx + h, cy + r * ca, cz + r * sa)
            ring.append(bm.verts.new(pt))
        rings.append((ring, h))

    for ri in range(len(rings) - 1):
        r0, h0 = rings[ri]
        r1, h1 = rings[ri + 1]
        v0 = (h0 - y_min) / y_span
        v1 = (h1 - y_min) / y_span
        for i in range(segments):
            ni = (i + 1) % segments
            try:
                f = bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
                if uv_layer is not None:
                    u0 = i / segments
                    u1 = (i + 1) / segments
                    f.loops[0][uv_layer].uv = (u0, v0)
                    f.loops[1][uv_layer].uv = (u1, v0)
                    f.loops[2][uv_layer].uv = (u1, v1)
                    f.loops[3][uv_layer].uv = (u0, v1)
            except ValueError:
                pass

    if cap_bottom and profile_rz[0][0] > 1e-5:
        try:
            bm.faces.new(list(reversed(rings[0][0])))
        except ValueError:
            pass
    if cap_top and profile_rz[-1][0] > 1e-5:
        try:
            bm.faces.new(rings[-1][0])
        except ValueError:
            pass
    return rings


def bm_add_box_gltf(bm: bmesh.types.BMesh, size_gltf, center_gltf=(0.0, 0.0, 0.0), rot_euler_gltf=(0.0, 0.0, 0.0), bevel: float = 0.0, bevel_segs: int = 2):
    """Add a box in glTF coordinates (sx, sy, sz) at center_gltf with optional bevel."""
    sx, sy, sz = size_gltf
    # In Blender space: X=sx, Y=sz, Z=sy
    temp = bmesh.new()
    bmesh.ops.create_cube(temp, size=1.0)
    bmesh.ops.scale(temp, vec=Vector((sx, sz, sy)), verts=temp.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            temp,
            geom=list(temp.edges),
            offset=bevel,
            segments=bevel_segs,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    # Apply glTF euler rotation mapped into Blender space
    # glTF rot (rx, ry, rz) -> Blender rot (rx, -rz, ry) for small/axis rotations via basis conversion
    R_bl_from_gltf = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    R_gltf = Euler(rot_euler_gltf, "XYZ").to_matrix()
    R_bl = (R_bl_from_gltf @ R_gltf @ R_bl_from_gltf.transposed()).to_4x4()
    M = Matrix.Translation(to_bl(*center_gltf)) @ R_bl
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)

    # Copy into target bmesh
    vert_map = {}
    for v in temp.verts:
        vert_map[v.index] = bm.verts.new(v.co)
    temp.verts.ensure_lookup_table()
    for f in temp.faces:
        try:
            bm.faces.new([vert_map[v.index] for v in f.verts])
        except ValueError:
            pass
    temp.free()


def bm_add_cylinder_gltf(
    bm: bmesh.types.BMesh,
    r_bottom: float,
    r_top: float,
    height: float,
    center_gltf=(0.0, 0.0, 0.0),
    rot_euler_gltf=(0.0, 0.0, 0.0),
    segments: int = 24,
    bevel_caps: float = 0.0,
):
    """Add a cylinder aligned with glTF +Y (before rot_euler_gltf)."""
    temp = bmesh.new()
    bmesh.ops.create_cone(
        temp,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=r_bottom,
        radius2=r_top,
        depth=height,
    )
    if bevel_caps > 0.0:
        cap_edges = [e for e in temp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4]
        if cap_edges:
            bmesh.ops.bevel(
                temp,
                geom=cap_edges,
                offset=bevel_caps,
                segments=2,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
    R_bl_from_gltf = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    R_gltf = Euler(rot_euler_gltf, "XYZ").to_matrix()
    R_bl = (R_bl_from_gltf @ R_gltf @ R_bl_from_gltf.transposed()).to_4x4()
    M = Matrix.Translation(to_bl(*center_gltf)) @ R_bl
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)

    vert_map = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        try:
            bm.faces.new([vert_map[v.index] for v in f.verts])
        except ValueError:
            pass
    temp.free()


def bm_add_sphere_gltf(bm: bmesh.types.BMesh, radius: float, center_gltf=(0.0, 0.0, 0.0), scale_gltf=(1.0, 1.0, 1.0), segs: int = 16, rings: int = 10):
    temp = bmesh.new()
    bmesh.ops.create_uvsphere(temp, u_segments=segs, v_segments=rings, radius=radius)
    sx, sy, sz = scale_gltf
    bmesh.ops.scale(temp, vec=Vector((sx, sz, sy)), verts=temp.verts)
    bmesh.ops.translate(temp, vec=to_bl(*center_gltf), verts=temp.verts)
    vert_map = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        try:
            bm.faces.new([vert_map[v.index] for v in f.verts])
        except ValueError:
            pass
    temp.free()


def bm_add_tube_along_points(bm: bmesh.types.BMesh, pts_gltf: list, radii: list, segments: int = 14, closed: bool = False, cap_ends: bool = True):
    """Sweep a circular (or tapered) tube along 3D glTF points."""
    pts = [to_bl(*p) for p in pts_gltf]
    n = len(pts)
    if n < 2:
        return
    rings = []
    prev_nrm = None
    for i, p in enumerate(pts):
        if closed:
            t = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        elif i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        if t.length < 1e-6:
            t = Vector((0, 0, 1))
        if prev_nrm is None:
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 1, 0))
            nrm = t.cross(ref).normalized()
        else:
            # Parallel transport to prevent twisting
            nrm = (prev_nrm - t * prev_nrm.dot(t))
            if nrm.length < 1e-6:
                ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 1, 0))
                nrm = t.cross(ref).normalized()
            else:
                nrm.normalize()
        binrm = t.cross(nrm).normalized()
        prev_nrm = nrm
        r = radii[i] if isinstance(radii, (list, tuple)) else radii
        ring = []
        for s in range(segments):
            ang = (s / segments) * math.tau
            offset = nrm * (math.cos(ang) * r) + binrm * (math.sin(ang) * r)
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    ring_pairs = [(i, (i + 1) % n) for i in range(n)] if closed else [(i, i + 1) for i in range(n - 1)]
    for i0, i1 in ring_pairs:
        r0, r1 = rings[i0], rings[i1]
        for s in range(segments):
            ns = (s + 1) % segments
            try:
                bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))
            except ValueError:
                pass
    if not closed and cap_ends:
        try:
            bm.faces.new(list(reversed(rings[0])))
        except ValueError:
            pass
        try:
            bm.faces.new(rings[-1])
        except ValueError:
            pass


# ---------------------------------------------------------------------------
# Procedural High-Res Texture Generators (PIL -> Packed Blender Images)
# ---------------------------------------------------------------------------

def _load_serif_font(size: int, bold: bool = False):
    candidates = (
        [
            "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        ]
        if bold
        else [
            "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ]
    )
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def pil_to_blender_image(pil_img: Image.Image, name: str, tmp_dir: str) -> bpy.types.Image:
    path = os.path.join(tmp_dir, f"{name}.png")
    pil_img.save(path, "PNG")
    img = bpy.data.images.load(path, check_existing=False)
    img.name = name
    img.pack()
    return img


def load_cached_image(name: str, tmp_dir: str):
    path = os.path.join(tmp_dir, f"{name}.png")
    if os.path.exists(path):
        img = bpy.data.images.load(path, check_existing=False)
        img.name = name
        img.pack()
        return img
    return None


def gen_felt_texture(tmp_dir: str) -> bpy.types.Image:
    """2048x2048 rich emerald casino baize felt with Art Deco gold ring markings."""
    cached = load_cached_image("table_felt_artdeco", tmp_dir)
    if cached is not None:
        return cached
    sz = 2048
    cx = cy = sz // 2
    img = Image.new("RGB", (sz, sz), (12, 58, 38))
    draw = ImageDraw.Draw(img)

    # Radial velvet lighting gradient (brighter center, rich deep emerald rim)
    for r in range(sz // 2, 0, -6):
        t = r / (sz / 2)
        g_val = int(78 - 34 * (t ** 1.45))
        r_val = int(17 - 9 * (t ** 1.45))
        b_val = int(50 - 24 * (t ** 1.45))
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(r_val, g_val, b_val))

    # Subtle woven baize fiber texture
    rng = random.Random(1924)
    grain = Image.new("RGB", (sz // 2, sz // 2), (0, 0, 0))
    gpix = grain.load()
    for y in range(0, sz // 2, 2):
        for x in range(0, sz // 2, 2):
            v = rng.randint(-7, 7)
            c = max(0, min(255, 128 + v))
            gpix[x, y] = (c, c, c)
            gpix[x + 1, y] = (c, c, c)
            gpix[x, y + 1] = (c, c, c)
            gpix[x + 1, y + 1] = (c, c, c)
    grain = grain.resize((sz, sz), Image.BILINEAR)
    # Blend subtle fiber noise
    from PIL import ImageChops
    img = ImageChops.blend(img, ImageChops.overlay(img, grain), 0.22)
    draw = ImageDraw.Draw(img)

    gold = (212, 168, 72)
    gold_dim = (158, 120, 46)
    gold_hi = (238, 202, 110)

    def circle(rad_frac: float, width: int, col=gold):
        r = int(rad_frac * (sz // 2))
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=col, width=width)

    # Outer Art Deco double track rings
    circle(0.945, 7, gold)
    circle(0.922, 3, gold_dim)
    circle(0.845, 5, gold)
    circle(0.830, 2, gold_dim)

    # Art Deco perimeter repeating diamond & chevron border between r=0.855..0.915
    n_ticks = 64
    for i in range(n_ticks):
        ang = (i / n_ticks) * math.tau
        r1 = 0.852 * (sz // 2)
        r2 = 0.914 * (sz // 2)
        rm = 0.883 * (sz // 2)
        ca, sa = math.cos(ang), math.sin(ang)
        if i % 2 == 0:
            # Diamond lozenge
            da = (0.35 / n_ticks) * math.tau
            pts = [
                (cx + r1 * ca, cy + r1 * sa),
                (cx + rm * math.cos(ang + da), cy + rm * math.sin(ang + da)),
                (cx + r2 * ca, cy + r2 * sa),
                (cx + rm * math.cos(ang - da), cy + rm * math.sin(ang - da)),
            ]
            draw.polygon(pts, outline=gold, fill=(175, 136, 52) if i % 4 == 0 else None)
        else:
            draw.line((cx + r1 * ca, cy + r1 * sa, cx + r2 * ca, cy + r2 * sa), fill=gold_dim, width=2)

    # 4 Cardinal Seat Art Deco Fan Arcs (for 4 player seats!)
    for seat_deg in (0, 90, 180, 270):
        base_a = math.radians(seat_deg)
        for ray in range(-4, 5):
            a = base_a + math.radians(ray * 4.5)
            r_in = 0.56 * (sz // 2)
            r_out = (0.81 - abs(ray) * 0.022) * (sz // 2)
            draw.line(
                (cx + r_in * math.cos(a), cy + r_in * math.sin(a), cx + r_out * math.cos(a), cy + r_out * math.sin(a)),
                fill=gold_dim if ray % 2 else gold,
                width=3 if ray == 0 else 2,
            )
        # Decorative arch bracket at r=0.56
        bbox_r = int(0.56 * (sz // 2))
        draw.arc(
            (cx - bbox_r, cy - bbox_r, cx + bbox_r, cy + bbox_r),
            start=seat_deg - 22,
            end=seat_deg + 22,
            fill=gold,
            width=4,
        )

    # Inner Mystery Box Stage Medallion (r = 0.36..0.41)
    circle(0.415, 6, gold)
    circle(0.395, 2, gold_hi)
    circle(0.340, 4, gold_dim)
    # 16-point Art Deco compass sunburst inside center medallion
    for i in range(16):
        ang = (i / 16) * math.tau
        r_tip = (0.335 if i % 2 == 0 else 0.255) * (sz // 2)
        r_mid = 0.11 * (sz // 2)
        da = math.tau / 64
        pts = [
            (cx, cy),
            (cx + r_mid * math.cos(ang - da), cy + r_mid * math.sin(ang - da)),
            (cx + r_tip * math.cos(ang), cy + r_tip * math.sin(ang)),
            (cx + r_mid * math.cos(ang + da), cy + r_mid * math.sin(ang + da)),
        ]
        draw.polygon(pts, fill=(28, 72, 48) if i % 2 == 0 else (18, 56, 36), outline=gold_dim)
    circle(0.105, 5, gold)
    circle(0.085, 2, gold_hi)

    # Subtle vignette polish
    return pil_to_blender_image(img, "table_felt_artdeco", tmp_dir)


def gen_wood_texture(tmp_dir: str, name: str = "mahogany_wood", base_rgb=(88, 36, 20), dark_rgb=(44, 16, 9)) -> bpy.types.Image:
    """512x512 rich mahogany wood grain texture (cached per run)."""
    cached = load_cached_image(name, tmp_dir)
    if cached is not None:
        return cached
    sz = 512
    img = Image.new("RGB", (sz, sz), base_rgb)
    pix = img.load()
    rng = random.Random(hash(name) & 0xFFFF)
    phase = rng.uniform(0, 6.28)
    for y in range(sz):
        yn = y / sz
        for x in range(sz):
            xn = x / sz
            # Elongated wood grain wave + fine pores
            w = math.sin((xn * 18.0 + math.sin(yn * 6.28 + phase) * 0.55) * math.pi)
            w2 = math.sin((xn * 48.0 + yn * 4.0) * math.pi) * 0.35
            fine = math.sin(xn * 220.0 + math.sin(yn * 18.0) * 1.4) * 0.15
            t = max(0.0, min(1.0, 0.5 + 0.36 * w + 0.18 * w2 + fine))
            r = int(dark_rgb[0] + (base_rgb[0] - dark_rgb[0]) * t)
            g = int(dark_rgb[1] + (base_rgb[1] - dark_rgb[1]) * t)
            b = int(dark_rgb[2] + (base_rgb[2] - dark_rgb[2]) * t)
            pix[x, y] = (r, g, b)
    img = img.filter(ImageFilter.GaussianBlur(radius=0.6))
    return pil_to_blender_image(img, name, tmp_dir)


def gen_checkered_rosewood_texture(tmp_dir: str) -> bpy.types.Image:
    """512x512 diamond-checkered rosewood grip texture."""
    cached = load_cached_image("rosewood_checkered", tmp_dir)
    if cached is not None:
        return cached
    sz = 512
    img = Image.new("RGB", (sz, sz), (82, 34, 18))
    draw = ImageDraw.Draw(img)
    # Warm rosewood grain stripes
    for y in range(sz):
        t = 0.5 + 0.5 * math.sin(y * 0.09 + math.sin(y * 0.02) * 2.0)
        c = (int(66 + 34 * t), int(25 + 16 * t), int(12 + 10 * t))
        draw.line((0, y, sz, y), fill=c)
    # Diamond checkering grooves inside central grip area
    step = 18
    for offset in range(-sz, sz * 2, step):
        draw.line((offset, 0, offset + sz, sz), fill=(36, 13, 7), width=3)
        draw.line((offset + 2, 0, offset + sz + 2, sz), fill=(112, 52, 28), width=1)
        draw.line((offset, 0, offset - sz, sz), fill=(36, 13, 7), width=3)
        draw.line((offset + 2, 0, offset - sz + 2, sz), fill=(112, 52, 28), width=1)
    # Smooth border frame around grip perimeter
    draw.rectangle((0, 0, sz - 1, sz - 1), outline=(92, 40, 20), width=34)
    draw.rectangle((34, 34, sz - 35, sz - 35), outline=(42, 16, 8), width=4)
    return pil_to_blender_image(img, "rosewood_checkered", tmp_dir)


def gen_coaster_texture(tmp_dir: str) -> bpy.types.Image:
    """512x512 engraved antique brass coaster pattern."""
    cached = load_cached_image("coaster_engraved", tmp_dir)
    if cached is not None:
        return cached
    sz = 512
    cx = cy = sz // 2
    img = Image.new("RGB", (sz, sz), (192, 144, 54))
    draw = ImageDraw.Draw(img)
    dark = (88, 60, 20)
    hi = (224, 182, 86)
    for r, w, col in [(242, 6, dark), (226, 3, hi), (206, 5, dark), (140, 4, dark), (90, 3, dark)]:
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=col, width=w)
    for i in range(24):
        a = (i / 24) * math.tau
        draw.line(
            (cx + 144 * math.cos(a), cy + 144 * math.sin(a), cx + 202 * math.cos(a), cy + 202 * math.sin(a)),
            fill=dark,
            width=3,
        )
    for i in range(8):
        a = (i / 8) * math.tau
        draw.line((cx, cy, cx + 86 * math.cos(a), cy + 86 * math.sin(a)), fill=dark, width=3)
    return pil_to_blender_image(img, "coaster_engraved", tmp_dir)


def gen_bottle_label(tmp_dir: str, kind: str) -> bpy.types.Image:
    """Generate crisp vintage 1920s cream parchment bottle labels."""
    cached = load_cached_image(f"label_{kind}", tmp_dir)
    if cached is not None:
        return cached
    w, h = 640, 480
    if kind == "whiskey":
        bg = (236, 220, 186)
        border = (52, 26, 12)
        accent = (176, 126, 38)
        title = "OLD CROOK"
        sub1 = "KENTUCKY BOURBON"
        sub2 = "AGED 12 YEARS · 1924"
    elif kind == "absinthe":
        bg = (226, 232, 206)
        border = (20, 68, 42)
        accent = (164, 134, 48)
        title = "LA FÉE VERTE"
        sub1 = "ABSINTHE SUPÉRIEURE"
        sub2 = "68% VOL · PARIS · 1922"
    else:  # wine
        bg = (240, 229, 205)
        border = (108, 22, 28)
        accent = (178, 136, 54)
        title = "CHÂTEAU ROUGE"
        sub1 = "GRAND VIN DE BORDEAUX"
        sub2 = "MIS EN BOUTEILLE · 1921"

    img = Image.new("RGB", (w, h), bg)
    draw = ImageDraw.Draw(img)

    # Subtle aged paper vignette
    for pad in range(18):
        shade = tuple(max(0, c - (18 - pad) * 2) for c in bg)
        draw.rectangle((pad, pad, w - 1 - pad, h - 1 - pad), outline=shade)

    # Ornate Art Deco double border
    draw.rectangle((24, 24, w - 25, h - 25), outline=border, width=7)
    draw.rectangle((38, 38, w - 39, h - 39), outline=accent, width=3)
    draw.rectangle((48, 48, w - 49, h - 49), outline=border, width=2)

    # Corner squares
    for sx in (24, w - 58):
        for sy in (24, h - 58):
            draw.rectangle((sx, sy, sx + 34, sy + 34), fill=accent, outline=border, width=2)

    # Decorative emblem bar
    draw.line((100, 132, w - 100, 132), fill=accent, width=4)
    draw.line((130, 344, w - 130, 344), fill=accent, width=3)

    # Central crest diamond
    draw.polygon([(w // 2, 74), (w // 2 + 24, 98), (w // 2, 122), (w // 2 - 24, 98)], fill=border, outline=accent)

    f_title = _load_serif_font(56, bold=True)
    f_sub1 = _load_serif_font(28, bold=True)
    f_sub2 = _load_serif_font(22, bold=False)

    for text, font, y_pos, col in [
        (title, f_title, 200, border),
        (sub1, f_sub1, 285, accent if kind == "whiskey" else border),
        (sub2, f_sub2, 382, border),
    ]:
        bbox = draw.textbbox((0, 0), text, font=font)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
        draw.text(((w - tw) / 2, y_pos - th / 2), text, fill=col, font=font)

    return pil_to_blender_image(img, f"label_{kind}", tmp_dir)


# ---------------------------------------------------------------------------
# PBR Material Library
# ---------------------------------------------------------------------------

def make_pbr_mat(
    name: str,
    color=(0.5, 0.5, 0.5, 1.0),
    roughness: float = 0.5,
    metallic: float = 0.0,
    image: bpy.types.Image = None,
    emission_color=None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
    coat_weight: float = 0.0,
    coat_roughness: float = 0.2,
    sheen_weight: float = 0.0,
    ior: float = 1.45,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    if image is not None:
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = image
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)

    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "IOR" in bsdf.inputs:
        bsdf.inputs["IOR"].default_value = ior
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.20 if roughness > 0.8 else 0.50
    if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if "Sheen Weight" in bsdf.inputs and sheen_weight > 0.0:
        bsdf.inputs["Sheen Weight"].default_value = sheen_weight
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission_color[0], emission_color[1], emission_color[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_materials(tmp_dir: str) -> dict:
    wood_img = gen_wood_texture(tmp_dir, "mahogany_wood", base_rgb=(98, 40, 22), dark_rgb=(46, 16, 9))
    dark_wood_img = gen_wood_texture(tmp_dir, "dark_mahogany", base_rgb=(66, 26, 14), dark_rgb=(30, 11, 6))
    felt_img = gen_felt_texture(tmp_dir)
    grip_img = gen_checkered_rosewood_texture(tmp_dir)
    coaster_img = gen_coaster_texture(tmp_dir)

    return {
        "mahogany": make_pbr_mat("Mahogany", roughness=0.40, metallic=0.02, image=wood_img, coat_weight=0.28, coat_roughness=0.18),
        "dark_mahogany": make_pbr_mat("DarkMahogany", roughness=0.44, metallic=0.02, image=dark_wood_img, coat_weight=0.22, coat_roughness=0.22),
        "felt": make_pbr_mat("EmeraldBaizeFelt", roughness=0.92, metallic=0.0, image=felt_img, sheen_weight=0.10),
        "brass": make_pbr_mat("AntiqueBrass", color=(0.82, 0.61, 0.22), roughness=0.25, metallic=0.93),
        "dark_brass": make_pbr_mat("AgedBronzeBrass", color=(0.50, 0.36, 0.14), roughness=0.38, metallic=0.88),
        "coaster_brass": make_pbr_mat("EngravedBrassCoaster", roughness=0.28, metallic=0.90, image=coaster_img),
        "iron": make_pbr_mat("WroughtIron", color=(0.13, 0.12, 0.12), roughness=0.46, metallic=0.84),
        "blued_steel": make_pbr_mat("BluedSteel", color=(0.12, 0.14, 0.19), roughness=0.22, metallic=0.95),
        "satin_steel": make_pbr_mat("SatinSteel", color=(0.44, 0.47, 0.52), roughness=0.22, metallic=0.95),
        "bore_dark": make_pbr_mat("ChamberBoreDark", color=(0.025, 0.025, 0.03), roughness=0.88, metallic=0.25),
        "primer_copper": make_pbr_mat("PrimerCopper", color=(0.76, 0.42, 0.24), roughness=0.25, metallic=0.92),
        "rosewood_grip": make_pbr_mat("CheckeredRosewood", roughness=0.44, metallic=0.02, image=grip_img, coat_weight=0.18),
        "burgundy_leather": make_pbr_mat("BurgundyLeather", color=(0.17, 0.022, 0.028), roughness=0.42, metallic=0.02, coat_weight=0.10, coat_roughness=0.32, sheen_weight=0.06),
        "crimson_velvet": make_pbr_mat("CrimsonVelvet", color=(0.26, 0.018, 0.028), roughness=0.95, metallic=0.0, sheen_weight=0.12),
        "emerald_enamel": make_pbr_mat("EmeraldEnamel", color=(0.03, 0.18, 0.095), roughness=0.16, metallic=0.24, coat_weight=0.80, coat_roughness=0.07),
        "cream_enamel": make_pbr_mat("CreamReflectorEnamel", color=(0.94, 0.88, 0.74), roughness=0.22, metallic=0.05, emission_color=(1.0, 0.86, 0.58), emission_strength=0.35),
        "edison_glass": make_pbr_mat("EdisonBulbGlass", color=(1.0, 0.84, 0.52), roughness=0.06, metallic=0.05, alpha=0.34, emission_color=(1.0, 0.74, 0.30), emission_strength=1.1),
        "edison_filament": make_pbr_mat("EdisonFilament", color=(1.0, 0.88, 0.50), roughness=0.2, metallic=0.2, emission_color=(1.0, 0.72, 0.24), emission_strength=18.0),
        "amber_globe": make_pbr_mat("FrostedAmberGlobe", color=(0.94, 0.58, 0.18), roughness=0.34, metallic=0.0, alpha=0.86, emission_color=(1.0, 0.58, 0.16), emission_strength=0.95),
        "crystal_glass": make_pbr_mat("CutCrystalGlass", color=(0.86, 0.93, 0.99), roughness=0.03, metallic=0.06, alpha=0.22, coat_weight=0.75, coat_roughness=0.03, ior=1.55),
        "bourbon_liquid": make_pbr_mat("AmberBourbon", color=(0.56, 0.18, 0.015), roughness=0.06, metallic=0.02, alpha=0.92, emission_color=(0.62, 0.20, 0.02), emission_strength=0.45),
        "ice_cube": make_pbr_mat("IceCube", color=(0.88, 0.95, 1.0), roughness=0.12, metallic=0.02, alpha=0.48, coat_weight=0.5),
        "cigar_tobacco": make_pbr_mat("CigarTobacco", color=(0.22, 0.10, 0.042), roughness=0.86, metallic=0.0),
        "cigar_band": make_pbr_mat("CigarBandRedGold", color=(0.68, 0.07, 0.07), roughness=0.32, metallic=0.35),
        "cigar_ash": make_pbr_mat("CigarAsh", color=(0.54, 0.52, 0.50), roughness=0.95, metallic=0.0),
        "cigar_ember": make_pbr_mat("CigarEmber", color=(1.0, 0.30, 0.04), roughness=0.4, emission_color=(1.0, 0.28, 0.03), emission_strength=7.0),
        "bottle_amber": make_pbr_mat("BottleAmberGlass", color=(0.26, 0.075, 0.008), roughness=0.06, metallic=0.04, alpha=0.90, coat_weight=0.85, coat_roughness=0.04, emission_color=(0.30, 0.09, 0.01), emission_strength=0.06),
        "bottle_emerald": make_pbr_mat("BottleEmeraldGlass", color=(0.012, 0.135, 0.045), roughness=0.06, metallic=0.04, alpha=0.92, coat_weight=0.85, coat_roughness=0.04, emission_color=(0.01, 0.10, 0.03), emission_strength=0.05),
        "bottle_ruby": make_pbr_mat("BottleRubyGlass", color=(0.13, 0.012, 0.018), roughness=0.06, metallic=0.04, alpha=0.94, coat_weight=0.85, coat_roughness=0.04, emission_color=(0.10, 0.01, 0.015), emission_strength=0.05),
        "cork": make_pbr_mat("NaturalCork", color=(0.58, 0.42, 0.26), roughness=0.88, metallic=0.0),
        "green_wax": make_pbr_mat("DarkEmeraldWax", color=(0.05, 0.18, 0.09), roughness=0.34, metallic=0.04, coat_weight=0.3),
        "gold_foil": make_pbr_mat("GoldFoilCapsule", color=(0.86, 0.67, 0.24), roughness=0.24, metallic=0.90),
        "label_whiskey": make_pbr_mat("LabelWhiskey", roughness=0.68, metallic=0.02, image=gen_bottle_label(tmp_dir, "whiskey")),
        "label_absinthe": make_pbr_mat("LabelAbsinthe", roughness=0.68, metallic=0.02, image=gen_bottle_label(tmp_dir, "absinthe")),
        "label_wine": make_pbr_mat("LabelWine", roughness=0.68, metallic=0.02, image=gen_bottle_label(tmp_dir, "wine")),
    }


def apply_box_uv(obj: bpy.types.Object, scale: float = 2.0) -> None:
    """Assign clean tri-planar box-projected UVs to any mesh so wood textures wrap cleanly."""
    if obj.type != "MESH":
        return
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_data = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_data[li].uv = (co.x * scale, co.y * scale)
            elif ax >= ay and ax >= az:
                uv_data[li].uv = (co.y * scale, co.z * scale)
            else:
                uv_data[li].uv = (co.x * scale, co.z * scale)


# ---------------------------------------------------------------------------
# 1. TAVERN TABLE (radius = 1.26m, tabletop felt at EXACT y = 0.900m)
# ---------------------------------------------------------------------------

def build_tavern_table(mats: dict) -> list:
    objs = []

    # 1a. Molded Mahogany Outer Rim & Under-Apron (r = 1.135..1.260m)
    bm_rim = bmesh.new()
    rim_profile = [
        (0.95, 0.805),
        (1.06, 0.805),
        (1.08, 0.782),   # decorative lower bead
        (1.13, 0.782),
        (1.15, 0.798),
        (1.19, 0.812),   # cove molding
        (1.235, 0.825),
        (1.252, 0.846),
        (1.260, 0.870),  # bullnose outer radius = 1.260m EXACT
        (1.258, 0.892),
        (1.246, 0.905),  # raised padded mahogany armrest lip
        (1.215, 0.909),
        (1.182, 0.906),
        (1.168, 0.897),  # step down into brass inlay track
        (1.135, 0.897),
        (1.135, 0.882),
    ]
    bm_add_lathe(bm_rim, rim_profile, segments=64, cap_bottom=True, cap_top=False)
    # Recessed lower apron drum under tabletop
    apron_profile = [
        (0.98, 0.755),
        (1.00, 0.762),
        (1.00, 0.808),
        (0.96, 0.808),
    ]
    bm_add_lathe(bm_rim, apron_profile, segments=48, cap_bottom=True, cap_top=False)
    o_rim = create_mesh_obj("TableRim", bm_rim, mats["mahogany"])
    apply_box_uv(o_rim, scale=1.2)
    objs.append(o_rim)

    # 1b. Emerald Casino Baize Felt Top (EXACT y = 0.900m, r = 1.138m)
    bm_felt = bmesh.new()
    felt_r = 1.138
    segs = 64
    center_v = bm_felt.verts.new(to_bl(0.0, 0.900, 0.0))
    outer_top = []
    outer_bot = []
    for i in range(segs):
        a = (i / segs) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        outer_top.append(bm_felt.verts.new(to_bl(felt_r * ca, 0.900, felt_r * sa)))
        outer_bot.append(bm_felt.verts.new(to_bl(felt_r * ca, 0.882, felt_r * sa)))
    uv_layer = bm_felt.loops.layers.uv.verify()
    for i in range(segs):
        ni = (i + 1) % segs
        f = bm_felt.faces.new((center_v, outer_top[i], outer_top[ni]))
        # Planar UV centered on disc
        for lp in f.loops:
            # Blender co: (x, -z, y) -> map x, -z to u, v
            co = lp.vert.co
            u = 0.5 + co.x / (2.0 * felt_r)
            v = 0.5 + co.y / (2.0 * felt_r)
            lp[uv_layer].uv = (u, v)
        bm_felt.faces.new((outer_top[i], outer_bot[i], outer_bot[ni], outer_top[ni]))
    o_felt = create_mesh_obj("TableFelt", bm_felt, mats["felt"])
    objs.append(o_felt)

    # 1c. Recessed Brass Inlay Trim Ring + 48 Domed Brass Rivets + Apron Medallions
    bm_brass = bmesh.new()
    inlay_profile = [
        (1.136, 0.896),
        (1.139, 0.9015),
        (1.164, 0.9015),
        (1.168, 0.896),
    ]
    bm_add_lathe(bm_brass, inlay_profile, segments=64, cap_bottom=False, cap_top=False)
    # 48 brass rivets along inlay ring
    for i in range(48):
        a = (i / 48) * math.tau
        bm_add_sphere_gltf(
            bm_brass,
            radius=0.0045,
            center_gltf=(1.1515 * math.cos(a), 0.9015, 1.1515 * math.sin(a)),
            scale_gltf=(1.0, 0.45, 1.0),
            segs=8,
            rings=5,
        )
    # Decorative brass collar rings on pedestal + apron medallions
    collar1 = [(0.182, 0.672), (0.204, 0.680), (0.204, 0.698), (0.182, 0.706)]
    collar2 = [(0.194, 0.245), (0.222, 0.256), (0.222, 0.278), (0.194, 0.288)]
    bm_add_lathe(bm_brass, collar1, segments=36, cap_bottom=False, cap_top=False)
    bm_add_lathe(bm_brass, collar2, segments=36, cap_bottom=False, cap_top=False)
    # 8 brass apron rosette medallions around under-apron
    for i in range(8):
        a = (i / 8) * math.tau + math.pi / 8
        rx, rz = 1.002 * math.cos(a), 1.002 * math.sin(a)
        bm_add_cylinder_gltf(
            bm_brass, 0.022, 0.018, 0.012,
            center_gltf=(rx, 0.785, rz),
            rot_euler_gltf=(math.pi / 2, a - math.pi / 2, 0.0),
            segments=12,
        )
    # 4 Brass Claw / Paw Foot Caps resting cleanly at y = 0.000m
    for k in range(4):
        a = k * (math.pi / 2) + math.pi / 4
        ca, sa = math.cos(a), math.sin(a)
        fx, fz = 0.715 * ca, 0.715 * sa
        # Sculpted brass paw shoe (y = 0.000..0.068)
        bm_add_cylinder_gltf(bm_brass, 0.072, 0.052, 0.064, center_gltf=(fx, 0.032, fz), segments=14, bevel_caps=0.005)
        # 3 front claw toes per foot
        for toe_off in (-0.32, 0.0, 0.32):
            ta = a + toe_off
            tx = fx + 0.055 * math.cos(ta)
            tz = fz + 0.055 * math.sin(ta)
            bm_add_sphere_gltf(bm_brass, 0.023, center_gltf=(tx, 0.018, tz), scale_gltf=(1.1, 0.78, 1.1), segs=10, rings=6)
    o_brass = create_mesh_obj("TableBrassHardware", bm_brass, mats["brass"])
    objs.append(o_brass)

    # 1d. Turned & Fluted Heavy Mahogany Central Pedestal + 4 Cabriole Legs
    bm_ped = bmesh.new()
    ped_profile = [
        (0.08, 0.145),
        (0.17, 0.155),
        (0.230, 0.185),
        (0.242, 0.220),
        (0.205, 0.255),
        (0.195, 0.285),
        (0.250, 0.345),   # fluted urn belly start
        (0.278, 0.420),
        (0.262, 0.500),
        (0.215, 0.575),   # fluted urn belly end
        (0.172, 0.635),
        (0.185, 0.680),
        (0.215, 0.715),
        (0.305, 0.755),
        (0.365, 0.790),   # wide capital supporting tabletop
        (0.365, 0.815),
    ]
    bm_add_lathe(
        bm_ped,
        ped_profile,
        segments=48,
        cap_bottom=True,
        cap_top=True,
        flute_count=16,
        flute_amp=0.014,
        flute_y_range=(0.31, 0.61),
    )

    # 4 Sculpted S-Curved Cabriole Legs radiating from pedestal hub to claw feet
    for k in range(4):
        a = k * (math.pi / 2) + math.pi / 4
        ca, sa = math.cos(a), math.sin(a)
        # Radial S-curve stations: (r, y, half_width, half_height)
        stations = [
            (0.180, 0.280, 0.084, 0.088),
            (0.275, 0.265, 0.078, 0.082),
            (0.395, 0.228, 0.068, 0.072),
            (0.515, 0.170, 0.058, 0.060),
            (0.615, 0.110, 0.050, 0.052),
            (0.688, 0.064, 0.044, 0.042),
            (0.715, 0.040, 0.040, 0.034),
        ]
        rings = []
        # Tangent perpendicular vector in XZ
        tx, tz = -sa, ca
        for r_st, y_st, hw, hh in stations:
            ring = []
            # 12-point beveled octagonal cross-section for sculpted leg look
            for j in range(12):
                phi = (j / 12) * math.tau
                u = math.cos(phi) * hw
                v = math.sin(phi) * hh
                # Slight radial bulge on top knee
                px = r_st * ca + u * tx
                pz = r_st * sa + u * tz
                py = y_st + v
                ring.append(bm_ped.verts.new(to_bl(px, py, pz)))
            rings.append(ring)
        for ri in range(len(rings) - 1):
            r0, r1 = rings[ri], rings[ri + 1]
            for j in range(12):
                nj = (j + 1) % 12
                bm_ped.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
        bm_ped.faces.new(list(reversed(rings[0])))
        bm_ped.faces.new(rings[-1])

    o_ped = create_mesh_obj("TablePedestalAndLegs", bm_ped, mats["dark_mahogany"])
    apply_box_uv(o_ped, scale=1.4)
    objs.append(o_ped)
    return objs


# ---------------------------------------------------------------------------
# 2. SALOON CHAIR (y=0 floor, seat at y=0.48m, backrest top at y=1.38m, +Z)
# ---------------------------------------------------------------------------

def build_saloon_chair(mats: dict) -> list:
    objs = []
    bm_wood = bmesh.new()
    bm_leather = bmesh.new()
    bm_brass = bmesh.new()

    # Turned Front Legs (x = +-0.245, z = +0.235, y = 0..0.44)
    front_leg_prof = [
        (0.020, 0.000), (0.023, 0.045), (0.026, 0.080), (0.021, 0.110),
        (0.030, 0.145), (0.022, 0.180), (0.028, 0.240), (0.031, 0.310),
        (0.024, 0.355), (0.032, 0.385), (0.032, 0.435),
    ]
    for sx in (-1.0, 1.0):
        bm_add_lathe(bm_wood, front_leg_prof, segments=20, center_gltf=(sx * 0.245, 0.0, 0.235))
        # Brass leg ferrule at bottom
        bm_add_lathe(bm_brass, [(0.0215, 0.000), (0.0245, 0.045)], segments=20, center_gltf=(sx * 0.245, 0.0, 0.235))

    # Rear Continuous Stiles (slight graceful backward rake from z=-0.24 at floor to z=-0.30 at top)
    for sx in (-1.0, 1.0):
        rear_pts = [
            (sx * 0.255, 0.002, -0.245),
            (sx * 0.255, 0.22, -0.248),
            (sx * 0.255, 0.43, -0.250),
            (sx * 0.262, 0.72, -0.268),
            (sx * 0.268, 1.02, -0.285),
            (sx * 0.272, 1.28, -0.300),
            (sx * 0.272, 1.32, -0.302),
        ]
        rear_rads = [0.021, 0.027, 0.030, 0.027, 0.028, 0.026, 0.022]
        bm_add_tube_along_points(bm_wood, rear_pts, rear_rads, segments=18)
        # Turned top finial knob on each stile
        bm_add_sphere_gltf(bm_wood, 0.028, center_gltf=(sx * 0.272, 1.335, -0.302), scale_gltf=(1.0, 1.15, 1.0), segs=14, rings=10)
        bm_add_lathe(bm_brass, [(0.022, 0.000), (0.025, 0.042)], segments=18, center_gltf=(sx * 0.255, 0.0, -0.245))

    # Turned H-Stretchers connecting legs (y = 0.155)
    for sx in (-1.0, 1.0):
        bm_add_tube_along_points(
            bm_wood,
            [(sx * 0.245, 0.155, 0.235), (sx * 0.250, 0.155, 0.0), (sx * 0.255, 0.155, -0.245)],
            [0.015, 0.020, 0.015],
            segments=12,
        )
    bm_add_tube_along_points(
        bm_wood,
        [(-0.248, 0.155, 0.0), (0.0, 0.155, 0.0), (0.248, 0.155, 0.0)],
        [0.015, 0.022, 0.015],
        segments=12,
    )
    # Front crossbar stretcher
    bm_add_tube_along_points(
        bm_wood,
        [(-0.245, 0.145, 0.235), (0.0, 0.145, 0.235), (0.245, 0.145, 0.235)],
        [0.014, 0.020, 0.014],
        segments=12,
    )

    # Molded Seat Frame Apron Rails (y = 0.38..0.435)
    bm_add_box_gltf(bm_wood, (0.51, 0.062, 0.042), center_gltf=(0.0, 0.405, 0.235), bevel=0.006)
    bm_add_box_gltf(bm_wood, (0.52, 0.062, 0.042), center_gltf=(0.0, 0.405, -0.248), bevel=0.006)
    for sx in (-1.0, 1.0):
        bm_add_box_gltf(bm_wood, (0.042, 0.062, 0.49), center_gltf=(sx * 0.248, 0.405, -0.006), bevel=0.006)

    # Curved Arched Mahogany Top Crest Rail (peaking at EXACT y = 1.380m!)
    arch_pts = []
    arch_rads = []
    n_arch = 17
    for i in range(n_arch):
        t = (i / (n_arch - 1)) * 2.0 - 1.0  # -1..+1
        x = t * 0.285
        # Graceful Victorian arch peaking at y=1.352 center (+ radius 0.028 -> top = 1.380m!)
        y = 1.290 + 0.058 * (1.0 - t * t) + 0.010 * math.cos(t * math.pi)
        z = -0.300 + 0.022 * (1.0 - t * t)
        arch_pts.append((x, y, z))
        arch_rads.append(0.026 + 0.009 * (1.0 - t * t))
    bm_add_tube_along_points(bm_wood, arch_pts, arch_rads, segments=16)

    # Central Brass Crest Emblem on Arch
    bm_add_sphere_gltf(bm_brass, 0.024, center_gltf=(0.0, 1.350, -0.252), scale_gltf=(1.4, 0.85, 0.45), segs=14, rings=8)

    # Lower Back Wooden Rail & Decorative Turned Side Spindles
    bm_add_box_gltf(bm_wood, (0.53, 0.044, 0.036), center_gltf=(0.0, 0.625, -0.264), bevel=0.005)
    # 2 decorative turned side spindles flanking leather backrest cushion
    for sx in (-1.0, 1.0):
        sp_pts = [
            (sx * 0.222, 0.635, -0.264),
            (sx * 0.224, 0.78, -0.273),
            (sx * 0.226, 0.96, -0.282),
            (sx * 0.228, 1.14, -0.292),
            (sx * 0.230, 1.295, -0.299),
        ]
        sp_rads = [0.011, 0.017, 0.013, 0.017, 0.011]
        bm_add_tube_along_points(bm_wood, sp_pts, sp_rads, segments=12)

    # Plush Tufted Deep Burgundy Leather Seat Cushion (top at y = 0.480m!)
    # Sculpted grid cushion with soft crown + 5 button tuft dimples
    tuft_seat_pts = [(-0.12, -0.10), (0.12, -0.10), (0.0, 0.0), (-0.12, 0.10), (0.12, 0.10)]
    nx, nz = 20, 20
    hw, hd = 0.262, 0.242
    top_grid = []
    bot_grid = []
    for iz in range(nz + 1):
        vz = (iz / nz) * 2.0 - 1.0
        row_t = []
        row_b = []
        for ix in range(nx + 1):
            vx = (ix / nx) * 2.0 - 1.0
            # Soft rounded squircle outline
            r_sq = (vx ** 4 + vz ** 4) ** 0.25
            shrink = 1.0 / max(1.0, r_sq)
            px = vx * hw * (0.94 + 0.06 * shrink)
            pz = vz * hd * (0.94 + 0.06 * shrink) - 0.005
            edge_dist = max(0.0, 1.0 - max(abs(vx), abs(vz)) ** 3.2)
            # Crown height reaching y = 0.484 at puffs, average top y = 0.480
            dimple = 0.0
            for tx, tz in tuft_seat_pts:
                d2 = (px - tx) ** 2 + (pz - tz) ** 2
                dimple += 0.015 * math.exp(-d2 / 0.0032)
            py_top = 0.434 + 0.050 * (edge_dist ** 0.42) - dimple
            py_bot = 0.422
            row_t.append(bm_leather.verts.new(to_bl(px, py_top, pz)))
            row_b.append(bm_leather.verts.new(to_bl(px, py_bot, pz)))
        top_grid.append(row_t)
        bot_grid.append(row_b)

    for iz in range(nz):
        for ix in range(nx):
            bm_leather.faces.new((top_grid[iz][ix], top_grid[iz + 1][ix], top_grid[iz + 1][ix + 1], top_grid[iz][ix + 1]))
            bm_leather.faces.new((bot_grid[iz][ix], bot_grid[iz][ix + 1], bot_grid[iz + 1][ix + 1], bot_grid[iz + 1][ix]))
    # Stitch cushion perimeter walls
    for ix in range(nx):
        bm_leather.faces.new((top_grid[0][ix], top_grid[0][ix + 1], bot_grid[0][ix + 1], bot_grid[0][ix]))
        bm_leather.faces.new((top_grid[nz][ix + 1], top_grid[nz][ix], bot_grid[nz][ix], bot_grid[nz][ix + 1]))
    for iz in range(nz):
        bm_leather.faces.new((top_grid[iz + 1][0], top_grid[iz][0], bot_grid[iz][0], bot_grid[iz + 1][0]))
        bm_leather.faces.new((top_grid[iz][nx], top_grid[iz + 1][nx], bot_grid[iz + 1][nx], bot_grid[iz][nx]))

    # Seat tuft buttons + perimeter brass upholstery studs
    for tx, tz in tuft_seat_pts:
        bm_add_sphere_gltf(bm_brass, 0.009, center_gltf=(tx, 0.470, tz), scale_gltf=(1.0, 0.48, 1.0), segs=10, rings=6)
    for i in range(13):
        t = (i / 12) * 2.0 - 1.0
        bm_add_sphere_gltf(bm_brass, 0.0055, center_gltf=(t * 0.24, 0.432, 0.242), scale_gltf=(1.0, 1.0, 0.6), segs=8, rings=5)
    for sx in (-1.0, 1.0):
        for i in range(11):
            t = (i / 10) * 2.0 - 1.0
            bm_add_sphere_gltf(bm_brass, 0.0055, center_gltf=(sx * 0.264, 0.432, t * 0.215), scale_gltf=(0.6, 1.0, 1.0), segs=8, rings=5)

    # Plush Tufted Burgundy Leather Backrest Cushion (y = 0.66..1.28m, angled with stiles)
    tuft_back_pts = [(-0.085, 0.80), (0.085, 0.80), (0.0, 0.96), (-0.085, 1.12), (0.085, 1.12)]
    bnx, bny = 16, 20
    bhw, bhh = 0.196, 0.295
    b_cy = 0.965
    f_grid, b_grid = [], []
    for iy in range(bny + 1):
        vy = (iy / bny) * 2.0 - 1.0
        row_f, row_b = [], []
        for ix in range(bnx + 1):
            vx = (ix / bnx) * 2.0 - 1.0
            px = vx * bhw
            # Subtle arched top matching top rail
            arch_lift = 0.032 * (1.0 - vx * vx) * max(0.0, vy)
            py = b_cy + vy * bhh + arch_lift
            # Follow backrest rake
            z_base = -0.264 - (py - 0.62) * 0.056
            edge_dist = max(0.0, 1.0 - max(abs(vx), abs(vy)) ** 3.2)
            dimple = 0.0
            for tx, ty in tuft_back_pts:
                d2 = (px - tx) ** 2 + (py - ty) ** 2
                dimple += 0.016 * math.exp(-d2 / 0.0032)
            pz_front = z_base + 0.012 + 0.052 * (edge_dist ** 0.45) - dimple
            pz_back = z_base - 0.018
            row_f.append(bm_leather.verts.new(to_bl(px, py, pz_front)))
            row_b.append(bm_leather.verts.new(to_bl(px, py, pz_back)))
        f_grid.append(row_f)
        b_grid.append(row_b)

    for iy in range(bny):
        for ix in range(bnx):
            bm_leather.faces.new((f_grid[iy][ix], f_grid[iy][ix + 1], f_grid[iy + 1][ix + 1], f_grid[iy + 1][ix]))
            bm_leather.faces.new((b_grid[iy][ix], b_grid[iy + 1][ix], b_grid[iy + 1][ix + 1], b_grid[iy][ix + 1]))
    for ix in range(bnx):
        bm_leather.faces.new((f_grid[0][ix + 1], f_grid[0][ix], b_grid[0][ix], b_grid[0][ix + 1]))
        bm_leather.faces.new((f_grid[bny][ix], f_grid[bny][ix + 1], b_grid[bny][ix + 1], b_grid[bny][ix]))
    for iy in range(bny):
        bm_leather.faces.new((f_grid[iy][0], f_grid[iy + 1][0], b_grid[iy + 1][0], b_grid[iy][0]))
        bm_leather.faces.new((f_grid[iy + 1][bnx], f_grid[iy][bnx], b_grid[iy][bnx], b_grid[iy + 1][bnx]))

    # Backrest tuft buttons & edge brass upholstery studs
    for tx, ty in tuft_back_pts:
        z_base = -0.264 - (ty - 0.62) * 0.056
        bm_add_sphere_gltf(bm_brass, 0.0085, center_gltf=(tx, ty, z_base + 0.048), scale_gltf=(1.0, 1.0, 0.5), segs=10, rings=6)
    for sx in (-1.0, 1.0):
        for i in range(11):
            ty = 0.70 + i * 0.054
            z_base = -0.264 - (ty - 0.62) * 0.056
            bm_add_sphere_gltf(bm_brass, 0.005, center_gltf=(sx * 0.186, ty, z_base + 0.032), scale_gltf=(1.0, 1.0, 0.6), segs=8, rings=5)

    o_wood = create_mesh_obj("ChairFrame", bm_wood, mats["mahogany"])
    apply_box_uv(o_wood, scale=2.0)
    o_leather = create_mesh_obj("ChairLeatherCushions", bm_leather, mats["burgundy_leather"])
    o_brass = create_mesh_obj("ChairBrassStuds", bm_brass, mats["brass"])
    objs.extend([o_wood, o_leather, o_brass])
    return objs


# ---------------------------------------------------------------------------
# 3. MYSTERY BOX (0.44m W x 0.33m D x ~0.235m H, HOLLOW, LidPivot @ y=0.185, z=-0.165)
# ---------------------------------------------------------------------------

def build_mystery_box(mats: dict) -> list:
    objs = []
    W, D, H = 0.44, 0.33, 0.185  # lower chest wall top at y=0.185
    t = 0.022  # wall thickness -> spacious 0.396 x 0.286 hollow interior!

    # --- LOWER CHEST WOOD (genuinely hollow!) ---
    bm_wood = bmesh.new()
    # Stepped base plinth bottom board (y = 0.012..0.036)
    bm_add_box_gltf(bm_wood, (W + 0.016, 0.018, D + 0.016), center_gltf=(0.0, 0.019, 0.0), bevel=0.004)
    bm_add_box_gltf(bm_wood, (W, 0.022, D), center_gltf=(0.0, 0.030, 0.0), bevel=0.003)

    # 4 separate walls forming genuine open hollow cavity (y = 0.036..0.185)
    wall_h = H - 0.032
    wall_cy = 0.032 + wall_h * 0.5
    # Front wall (+Z) & Back wall (-Z)
    bm_add_box_gltf(bm_wood, (W, wall_h, t), center_gltf=(0.0, wall_cy, D * 0.5 - t * 0.5), bevel=0.003)
    bm_add_box_gltf(bm_wood, (W, wall_h, t), center_gltf=(0.0, wall_cy, -D * 0.5 + t * 0.5), bevel=0.003)
    # Left wall (-X) & Right wall (+X)
    bm_add_box_gltf(bm_wood, (t, wall_h, D - 2 * t + 0.004), center_gltf=(-W * 0.5 + t * 0.5, wall_cy, 0.0), bevel=0.003)
    bm_add_box_gltf(bm_wood, (t, wall_h, D - 2 * t + 0.004), center_gltf=(W * 0.5 - t * 0.5, wall_cy, 0.0), bevel=0.003)

    # Beveled raised wood decorative panels on front, back, left & right exterior walls
    bm_add_box_gltf(bm_wood, (W - 0.11, wall_h - 0.048, 0.008), center_gltf=(0.0, wall_cy, D * 0.5 + 0.003), bevel=0.003)
    bm_add_box_gltf(bm_wood, (W - 0.11, wall_h - 0.048, 0.008), center_gltf=(0.0, wall_cy, -D * 0.5 - 0.003), bevel=0.003)
    for sx in (-1.0, 1.0):
        bm_add_box_gltf(bm_wood, (0.008, wall_h - 0.048, D - 0.10), center_gltf=(sx * (W * 0.5 + 0.003), wall_cy, 0.0), bevel=0.003)

    o_chest_wood = create_mesh_obj("ChestBaseWood", bm_wood, mats["mahogany"])
    apply_box_uv(o_chest_wood, scale=3.0)
    objs.append(o_chest_wood)

    # --- RECESSED CRIMSON VELVET INTERIOR CUSHION (y ~ 0.045) & INNER LINING ---
    bm_velvet = bmesh.new()
    in_w = W - 2 * t - 0.002
    in_d = D - 2 * t - 0.002
    # Slightly domed plush velvet bottom cushion peaking at y = 0.047 (edge 0.042)
    nx, nz = 12, 10
    vgrid = []
    for iz in range(nz + 1):
        vz = (iz / nz) * 2.0 - 1.0
        row = []
        for ix in range(nx + 1):
            vx = (ix / nx) * 2.0 - 1.0
            puff = (1.0 - vx * vx) * (1.0 - vz * vz)
            py = 0.041 + 0.007 * (puff ** 0.55)
            row.append(bm_velvet.verts.new(to_bl(vx * in_w * 0.5, py, vz * in_d * 0.5)))
        vgrid.append(row)
    for iz in range(nz):
        for ix in range(nx):
            bm_velvet.faces.new((vgrid[iz][ix], vgrid[iz + 1][ix], vgrid[iz + 1][ix + 1], vgrid[iz][ix + 1]))
    # Thin crimson velvet lining strips along inner walls (up to y=0.176)
    lin_h = 0.132
    lin_cy = 0.042 + lin_h * 0.5
    bm_add_box_gltf(bm_velvet, (in_w, lin_h, 0.004), center_gltf=(0.0, lin_cy, in_d * 0.5 - 0.002))
    bm_add_box_gltf(bm_velvet, (in_w, lin_h, 0.004), center_gltf=(0.0, lin_cy, -in_d * 0.5 + 0.002))
    bm_add_box_gltf(bm_velvet, (0.004, lin_h, in_d), center_gltf=(-in_w * 0.5 + 0.002, lin_cy, 0.0))
    bm_add_box_gltf(bm_velvet, (0.004, lin_h, in_d), center_gltf=(in_w * 0.5 - 0.002, lin_cy, 0.0))
    o_velvet = create_mesh_obj("ChestInteriorVelvet", bm_velvet, mats["crimson_velvet"])
    objs.append(o_velvet)

    # --- LOWER CHEST BRASS HARDWARE (4 corner L-brackets, feet, bail handles, front keyhole) ---
    bm_brass = bmesh.new()
    # 4 Brass Bun/Bracket Feet touching EXACT y = 0.000m
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            bm_add_cylinder_gltf(
                bm_brass, 0.020, 0.026, 0.013,
                center_gltf=(sx * (W * 0.5 - 0.025), 0.0065, sz * (D * 0.5 - 0.025)),
                segments=14, bevel_caps=0.002,
            )
            # 4 Brass Corner Filigree L-Brackets hugging vertical corners
            cx_c = sx * (W * 0.5 + 0.001)
            cz_c = sz * (D * 0.5 + 0.001)
            # Vertical L wings
            bm_add_box_gltf(bm_brass, (0.036, wall_h + 0.004, 0.007), center_gltf=(sx * (W * 0.5 - 0.015), wall_cy, cz_c + sz * 0.002), bevel=0.0015)
            bm_add_box_gltf(bm_brass, (0.007, wall_h + 0.004, 0.036), center_gltf=(cx_c + sx * 0.002, wall_cy, sz * (D * 0.5 - 0.015)), bevel=0.0015)
            # Corner top & bottom filigree ear tabs + brass rivets
            for ry in (0.048, 0.110, 0.170):
                bm_add_sphere_gltf(bm_brass, 0.0038, center_gltf=(sx * (W * 0.5 - 0.024), ry, cz_c + sz * 0.0055), segs=8, rings=5)
                bm_add_sphere_gltf(bm_brass, 0.0038, center_gltf=(cx_c + sx * 0.0055, ry, sz * (D * 0.5 - 0.024)), segs=8, rings=5)

    # Lower brass lip trim ring around top opening of base
    bm_add_box_gltf(bm_brass, (W + 0.010, 0.010, 0.006), center_gltf=(0.0, H - 0.005, D * 0.5 + 0.002), bevel=0.001)
    bm_add_box_gltf(bm_brass, (W + 0.010, 0.010, 0.006), center_gltf=(0.0, H - 0.005, -D * 0.5 - 0.002), bevel=0.001)
    for sx in (-1.0, 1.0):
        bm_add_box_gltf(bm_brass, (0.006, 0.010, D + 0.010), center_gltf=(sx * (W * 0.5 + 0.002), H - 0.005, 0.0), bevel=0.001)

    # Ornate Front Brass Keyhole Escutcheon Plate (+Z face)
    bm_add_box_gltf(bm_brass, (0.088, 0.068, 0.010), center_gltf=(0.0, 0.145, D * 0.5 + 0.007), bevel=0.003)
    bm_add_cylinder_gltf(bm_brass, 0.032, 0.030, 0.011, center_gltf=(0.0, 0.120, D * 0.5 + 0.007), rot_euler_gltf=(math.pi / 2, 0, 0), segments=16, bevel_caps=0.002)
    # 4 escutcheon rivets
    for rx in (-0.034, 0.034):
        for ry in (0.122, 0.168):
            bm_add_sphere_gltf(bm_brass, 0.0035, center_gltf=(rx, ry, D * 0.5 + 0.0125), segs=8, rings=5)

    # Brass Side Bail Handles (on -X and +X sides)
    for sx in (-1.0, 1.0):
        px = sx * (W * 0.5 + 0.007)
        # Backplate
        bm_add_box_gltf(bm_brass, (0.008, 0.044, 0.105), center_gltf=(px, 0.118, 0.0), bevel=0.002)
        # 2 Pivot Lugs
        for sz in (-0.034, 0.034):
            bm_add_cylinder_gltf(bm_brass, 0.009, 0.008, 0.016, center_gltf=(px + sx * 0.006, 0.122, sz), rot_euler_gltf=(0, 0, math.pi / 2), segments=10)
        # Hanging curved U-bail handle
        bail_pts = [
            (px + sx * 0.011, 0.122, -0.034),
            (px + sx * 0.016, 0.105, -0.040),
            (px + sx * 0.018, 0.082, -0.026),
            (px + sx * 0.018, 0.075, 0.0),
            (px + sx * 0.018, 0.082, 0.026),
            (px + sx * 0.016, 0.105, 0.040),
            (px + sx * 0.011, 0.122, 0.034),
        ]
        bm_add_tube_along_points(bm_brass, bail_pts, [0.0052] * len(bail_pts), segments=10)

    # Rear barrel hinge knuckles on base (z = -D/2)
    for hx in (-0.135, 0.135):
        bm_add_cylinder_gltf(
            bm_brass, 0.009, 0.009, 0.042,
            center_gltf=(hx, H, -D * 0.5 - 0.005),
            rot_euler_gltf=(0.0, 0.0, math.pi / 2),
            segments=12,
        )

    o_chest_brass = create_mesh_obj("ChestBaseBrass", bm_brass, mats["brass"])
    objs.append(o_chest_brass)

    # Dark keyhole slot recessed on front escutcheon
    bm_kh = bmesh.new()
    bm_add_cylinder_gltf(bm_kh, 0.007, 0.007, 0.006, center_gltf=(0.0, 0.146, D * 0.5 + 0.011), rot_euler_gltf=(math.pi / 2, 0, 0), segments=12)
    bm_add_box_gltf(bm_kh, (0.007, 0.018, 0.006), center_gltf=(0.0, 0.134, D * 0.5 + 0.011))
    o_kh = create_mesh_obj("ChestKeyholeSlot", bm_kh, mats["bore_dark"])
    objs.append(o_kh)

    # --- CRITICAL HIERARCHY: LidPivot at EXACT glTF (0.0, 0.185, -0.165) ---
    lid_pivot = create_empty("LidPivot", gltf_loc=(0.0, H, -D * 0.5))
    objs.append(lid_pivot)

    # All lid geometry is authored in LidPivot's LOCAL glTF frame:
    # Hinge is at local (0, 0, 0); front edge is at local z = +D (+0.33m).
    bm_lid_wood = bmesh.new()
    # Stepped beveled mahogany lid lower skirt (hollow underside!)
    lid_w = W + 0.010
    lid_d = D + 0.010
    lid_cz = D * 0.5  # +0.165m forward from rear hinge
    # Lid perimeter skirt walls (local y = 0.0..0.028)
    bm_add_box_gltf(bm_lid_wood, (lid_w, 0.028, 0.022), center_gltf=(0.0, 0.014, lid_cz + lid_d * 0.5 - 0.011), bevel=0.003)
    bm_add_box_gltf(bm_lid_wood, (lid_w, 0.028, 0.022), center_gltf=(0.0, 0.014, lid_cz - lid_d * 0.5 + 0.011), bevel=0.003)
    bm_add_box_gltf(bm_lid_wood, (0.022, 0.028, lid_d - 0.04), center_gltf=(-lid_w * 0.5 + 0.011, 0.014, lid_cz), bevel=0.003)
    bm_add_box_gltf(bm_lid_wood, (0.022, 0.028, lid_d - 0.04), center_gltf=(lid_w * 0.5 - 0.011, 0.014, lid_cz), bevel=0.003)
    # Upper beveled stepped lid cap & raised center plaque (local y = 0.024..0.052 -> closed world y = 0.237m)
    bm_add_box_gltf(bm_lid_wood, (lid_w - 0.012, 0.020, lid_d - 0.012), center_gltf=(0.0, 0.032, lid_cz), bevel=0.006)
    bm_add_box_gltf(bm_lid_wood, (lid_w - 0.068, 0.016, lid_d - 0.068), center_gltf=(0.0, 0.045, lid_cz), bevel=0.005)
    o_lid_wood = create_mesh_obj("LidWood", bm_lid_wood, mats["mahogany"], parent=lid_pivot)
    apply_box_uv(o_lid_wood, scale=3.0)
    objs.append(o_lid_wood)

    # Crimson velvet inner ceiling liner inside lid
    bm_lid_velvet = bmesh.new()
    bm_add_box_gltf(bm_lid_velvet, (in_w, 0.006, in_d), center_gltf=(0.0, 0.021, lid_cz))
    o_lid_velvet = create_mesh_obj("LidInteriorVelvet", bm_lid_velvet, mats["crimson_velvet"], parent=lid_pivot)
    objs.append(o_lid_velvet)

    # Lid Brass Filigree Straps, Perimeter Rim Trim, Corner Caps & Front Clasp Hasp
    bm_lid_brass = bmesh.new()
    # Continuous brass trim rim around lower lid edge
    bm_add_box_gltf(bm_lid_brass, (lid_w + 0.008, 0.011, 0.008), center_gltf=(0.0, 0.006, lid_cz + lid_d * 0.5 + 0.002), bevel=0.002)
    bm_add_box_gltf(bm_lid_brass, (lid_w + 0.008, 0.011, 0.008), center_gltf=(0.0, 0.006, lid_cz - lid_d * 0.5 - 0.002), bevel=0.002)
    for sx in (-1.0, 1.0):
        bm_add_box_gltf(bm_lid_brass, (0.008, 0.011, lid_d + 0.008), center_gltf=(sx * (lid_w * 0.5 + 0.002), 0.006, lid_cz), bevel=0.002)

    # 2 Brass Filigree Straps running over the stepped lid top
    for sx in (-0.135, 0.135):
        bm_add_box_gltf(bm_lid_brass, (0.030, 0.009, lid_d + 0.004), center_gltf=(sx, 0.044, lid_cz), bevel=0.002)
        bm_add_box_gltf(bm_lid_brass, (0.030, 0.014, lid_d - 0.062), center_gltf=(sx, 0.051, lid_cz), bevel=0.002)
        # Front & back downward strap wrap + rivets
        bm_add_box_gltf(bm_lid_brass, (0.030, 0.040, 0.008), center_gltf=(sx, 0.022, lid_cz + lid_d * 0.5 + 0.002), bevel=0.002)
        bm_add_box_gltf(bm_lid_brass, (0.030, 0.040, 0.008), center_gltf=(sx, 0.022, lid_cz - lid_d * 0.5 - 0.002), bevel=0.002)
        for rz in (0.055, 0.165, 0.275):
            bm_add_sphere_gltf(bm_lid_brass, 0.004, center_gltf=(sx, 0.057, rz), segs=8, rings=5)

    # Central ornamental brass plaque on top of lid
    bm_add_box_gltf(bm_lid_brass, (0.125, 0.007, 0.072), center_gltf=(0.0, 0.055, lid_cz), bevel=0.002)
    # Front clasp tongue hasp overhanging onto keyhole escutcheon
    bm_add_box_gltf(bm_lid_brass, (0.034, 0.046, 0.010), center_gltf=(0.0, -0.004, lid_cz + lid_d * 0.5 + 0.007), bevel=0.003)
    bm_add_sphere_gltf(bm_lid_brass, 0.006, center_gltf=(0.0, -0.018, lid_cz + lid_d * 0.5 + 0.012), segs=8, rings=5)

    o_lid_brass = create_mesh_obj("LidBrassStraps", bm_lid_brass, mats["brass"], parent=lid_pivot)
    objs.append(o_lid_brass)

    return objs


# ---------------------------------------------------------------------------
# 4. REVOLVER (length ~0.50m, barrel +Z, origin at frame/cylinder center,
#              child nodes: Cylinder & Hammer)
# ---------------------------------------------------------------------------

def build_revolver(mats: dict) -> list:
    objs = []
    # Overall Z span: grip rear ~ -0.155m to muzzle +0.350m => total length = 0.505m!
    # Origin (0,0,0) right at center of frame/cylinder for effortless gripping.

    # --- A. SCULPTED STEEL FRAME, OCTAGONAL BARREL, EJECTOR ROD, TRIGGER GUARD ---
    bm_blued = bmesh.new()
    bm_satin = bmesh.new()
    bm_brass = bmesh.new()
    bm_bore = bmesh.new()

    # 1. Octagonal Barrel (z = +0.080..+0.350, y = +0.048, radius 0.0235 -> 0.0215)
    # Built as 8-sided beveled octagonal tube along +Z!
    barrel_r0, barrel_r1 = 0.0245, 0.0220
    z_b0, z_b1 = 0.080, 0.350
    b_rings = []
    for z_pos, rad in [(z_b0, barrel_r0), (z_b0 + 0.012, barrel_r0), (z_b1 - 0.006, barrel_r1), (z_b1, barrel_r1 - 0.003)]:
        ring = []
        for i in range(8):
            a = (i / 8) * math.tau + math.pi / 8  # flat top, bottom, left, right faces!
            ring.append(bm_blued.verts.new(to_bl(rad * math.cos(a), 0.048 + rad * math.sin(a), z_pos)))
        b_rings.append(ring)
    for ri in range(len(b_rings) - 1):
        r0, r1 = b_rings[ri], b_rings[ri + 1]
        for i in range(8):
            ni = (i + 1) % 8
            bm_blued.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm_blued.faces.new(list(reversed(b_rings[0])))
    bm_blued.faces.new(b_rings[-1])

    # Dark recessed muzzle bore opening at z = +0.350
    bm_add_cylinder_gltf(bm_bore, 0.0115, 0.0115, 0.014, center_gltf=(0.0, 0.048, 0.345), rot_euler_gltf=(math.pi / 2, 0, 0), segments=16)

    # Top Sight Rib along octagonal barrel (y = +0.072) + Ventilated Rib Posts
    bm_add_box_gltf(bm_blued, (0.014, 0.009, 0.256), center_gltf=(0.0, 0.076, 0.212), bevel=0.0018)
    for zp in (0.108, 0.160, 0.212, 0.264, 0.312):
        bm_add_box_gltf(bm_blued, (0.012, 0.010, 0.018), center_gltf=(0.0, 0.070, zp), bevel=0.0012)

    # Brass Front Blade Sight near muzzle + Rear Notch Sight
    bm_add_box_gltf(bm_brass, (0.007, 0.022, 0.032), center_gltf=(0.0, 0.088, 0.326), bevel=0.0015)
    bm_add_box_gltf(bm_blued, (0.022, 0.012, 0.018), center_gltf=(0.0, 0.083, -0.058), bevel=0.0015)

    # Under-Barrel Ejector Rod Housing & Concentric Steel Ejector Rod
    bm_add_cylinder_gltf(bm_blued, 0.0135, 0.0125, 0.195, center_gltf=(0.0, 0.017, 0.182), rot_euler_gltf=(math.pi / 2, 0, 0), segments=14, bevel_caps=0.002)
    bm_add_box_gltf(bm_blued, (0.018, 0.020, 0.185), center_gltf=(0.0, 0.030, 0.178), bevel=0.002)
    # Satin steel ejector rod & knurled brass front tip
    bm_add_cylinder_gltf(bm_satin, 0.0065, 0.0065, 0.220, center_gltf=(0.0, 0.016, 0.195), rot_euler_gltf=(math.pi / 2, 0, 0), segments=12)
    bm_add_cylinder_gltf(bm_brass, 0.0095, 0.0095, 0.016, center_gltf=(0.0, 0.016, 0.305), rot_euler_gltf=(math.pi / 2, 0, 0), segments=12, bevel_caps=0.002)

    # 2. Sculpted Steel Frame (with open cylinder window z = -0.048..+0.074!)
    # Top strap over cylinder
    bm_add_box_gltf(bm_satin, (0.036, 0.016, 0.165), center_gltf=(0.0, 0.075, 0.012), bevel=0.003)
    # Front crane / yoke pillar connecting top strap to under-frame
    bm_add_box_gltf(bm_satin, (0.040, 0.105, 0.034), center_gltf=(0.0, 0.022, 0.085), bevel=0.004)
    # Lower frame bridge beneath cylinder
    bm_add_box_gltf(bm_satin, (0.042, 0.034, 0.165), center_gltf=(0.0, -0.032, 0.005), bevel=0.004)
    # Rear standing breech / recoil shield behind cylinder
    bm_add_cylinder_gltf(bm_satin, 0.048, 0.048, 0.032, center_gltf=(0.0, 0.024, -0.064), rot_euler_gltf=(math.pi / 2, 0, 0), segments=24, bevel_caps=0.003)
    # Rear lockwork frame body
    bm_add_box_gltf(bm_satin, (0.042, 0.095, 0.076), center_gltf=(0.0, 0.005, -0.078), bevel=0.005)
    # Brass sideplate screws & cylinder release thumb latch
    for sx in (-1.0, 1.0):
        for sy, sz in [(0.008, -0.056), (-0.020, -0.075), (-0.028, 0.038)]:
            bm_add_cylinder_gltf(bm_brass, 0.005, 0.005, 0.005, center_gltf=(sx * 0.022, sy, sz), rot_euler_gltf=(0, 0, math.pi / 2), segments=10)
    bm_add_box_gltf(bm_blued, (0.010, 0.018, 0.028), center_gltf=(-0.024, 0.025, -0.075), bevel=0.002)

    # 3. Curved Trigger Guard Loop & Trigger Blade
    guard_pts = [
        (0.0, -0.045, 0.058),
        (0.0, -0.078, 0.048),
        (0.0, -0.098, 0.018),
        (0.0, -0.100, -0.022),
        (0.0, -0.085, -0.056),
        (0.0, -0.046, -0.068),
    ]
    bm_add_tube_along_points(bm_blued, guard_pts, [0.0068] * len(guard_pts), segments=10)
    # Curved Trigger
    trig_pts = [
        (0.0, -0.036, -0.008),
        (0.0, -0.058, -0.004),
        (0.0, -0.076, 0.004),
        (0.0, -0.084, 0.012),
    ]
    bm_add_tube_along_points(bm_brass, trig_pts, [0.0052, 0.0048, 0.0042, 0.0036], segments=8)

    # 4. Swept Backstrap & Ergonomic Checkered Rosewood Grip Panels + Brass Medallions
    # Steel grip tang / backstrap spine
    grip_spine = [
        (0.0, 0.015, -0.098),
        (0.0, -0.028, -0.112),
        (0.0, -0.082, -0.128),
        (0.0, -0.138, -0.148),
        (0.0, -0.175, -0.156),
    ]
    bm_add_tube_along_points(bm_satin, grip_spine, [0.020, 0.021, 0.023, 0.025, 0.026], segments=14)
    # Brass grip buttcap
    bm_add_box_gltf(bm_brass, (0.046, 0.014, 0.088), center_gltf=(0.0, -0.178, -0.122), rot_euler_gltf=(-0.28, 0, 0), bevel=0.004)

    # Left & Right Ergonomic Checkered Rosewood Grip Scales (contoured loft!)
    bm_grip = bmesh.new()
    grip_stations = [
        # (y, z_back, z_front, half_thick)
        (-0.005, -0.104, -0.056, 0.023),
        (-0.045, -0.118, -0.060, 0.025),
        (-0.095, -0.135, -0.068, 0.0265),
        (-0.145, -0.152, -0.076, 0.0275),
        (-0.174, -0.160, -0.082, 0.026),
    ]
    g_rings = []
    uv_g = bm_grip.loops.layers.uv.verify()
    for si, (gy, zb, zf, ht) in enumerate(grip_stations):
        ring = []
        zc = 0.5 * (zb + zf)
        hz = 0.5 * (zf - zb)
        for j in range(14):
            phi = (j / 14) * math.tau
            gx = math.cos(phi) * ht
            gz = zc + math.sin(phi) * hz
            ring.append((bm_grip.verts.new(to_bl(gx, gy, gz)), j / 14, si / (len(grip_stations) - 1)))
        g_rings.append(ring)
    for ri in range(len(g_rings) - 1):
        r0, r1 = g_rings[ri], g_rings[ri + 1]
        for j in range(14):
            nj = (j + 1) % 14
            f = bm_grip.faces.new((r0[j][0], r0[nj][0], r1[nj][0], r1[j][0]))
            f.loops[0][uv_g].uv = (r0[j][1] * 2.0, r0[j][2])
            f.loops[1][uv_g].uv = (r0[nj][1] * 2.0, r0[nj][2])
            f.loops[2][uv_g].uv = (r1[nj][1] * 2.0, r1[nj][2])
            f.loops[3][uv_g].uv = (r1[j][1] * 2.0, r1[j][2])
    bm_grip.faces.new(list(reversed([v for v, _, _ in g_rings[0]])))
    bm_grip.faces.new([v for v, _, _ in g_rings[-1]])

    # Brass Grip Medallions on both sides of the rosewood panels
    for sx in (-1.0, 1.0):
        bm_add_cylinder_gltf(
            bm_brass, 0.012, 0.012, 0.005,
            center_gltf=(sx * 0.0255, -0.072, -0.098),
            rot_euler_gltf=(0.0, 0.0, math.pi / 2),
            segments=16, bevel_caps=0.0012,
        )

    objs.append(create_mesh_obj("RevolverBarrelAndGuard", bm_blued, mats["blued_steel"]))
    objs.append(create_mesh_obj("RevolverFrame", bm_satin, mats["satin_steel"]))
    objs.append(create_mesh_obj("RevolverBrassAccents", bm_brass, mats["brass"]))
    objs.append(create_mesh_obj("RevolverMuzzleBore", bm_bore, mats["bore_dark"]))
    objs.append(create_mesh_obj("RevolverGrip", bm_grip, mats["rosewood_grip"]))

    # --- B. CRITICAL CHILD NODE: Cylinder (fluted 6-chamber drum, local Z spin axis) ---
    cyl_node = create_empty("Cylinder", gltf_loc=(0.0, 0.024, 0.012))
    objs.append(cyl_node)

    # Fluted outer drum built in Cylinder local coordinates (axis = glTF Z)
    bm_drum = bmesh.new()
    cyl_r = 0.0475
    cyl_len = 0.114
    half_l = cyl_len * 0.5
    drum_profile = [
        (cyl_r - 0.004, -half_l),
        (cyl_r, -half_l + 0.004),
        (cyl_r, -half_l + 0.016),
        (cyl_r, -half_l + 0.024),
        (cyl_r, 0.0),
        (cyl_r, half_l - 0.022),
        (cyl_r, half_l - 0.012),
        (cyl_r - 0.004, half_l),
    ]
    # 6 crisp sculpted flutes between chamber angles (shifted 30° from the 6 chambers!)
    # Custom polar profile so flutes sit cleanly BETWEEN the 6 chambers
    segs = 72
    rings = []
    for r_base, hz in drum_profile:
        flute_w = 0.0
        if -half_l + 0.016 <= hz <= half_l - 0.012:
            t = (hz - (-half_l + 0.016)) / ((half_l - 0.012) - (-half_l + 0.016))
            flute_w = math.sin(t * math.pi) ** 0.35
        ring = []
        for i in range(segs):
            ang = (i / segs) * math.tau
            # Chambers at 0, 60, 120, 180, 240, 300 deg -> flutes peak at 30, 90, 150... deg
            flute_groove = max(0.0, -math.cos(ang * 6.0)) ** 1.6
            r = r_base - 0.0068 * flute_w * flute_groove
            ring.append(bm_drum.verts.new(to_bl(r * math.cos(ang), r * math.sin(ang), hz)))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm_drum.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm_drum.faces.new(list(reversed(rings[0])))
    bm_drum.faces.new(rings[-1])
    # Central steel axis rod & rear ratchet star
    bm_add_cylinder_gltf(bm_drum, 0.011, 0.011, cyl_len + 0.016, center_gltf=(0, 0, 0), rot_euler_gltf=(math.pi / 2, 0, 0), segments=14)
    objs.append(create_mesh_obj("CylinderDrum", bm_drum, mats["blued_steel"], parent=cyl_node))

    # 6 Bored Chambers (front recessed bores) & 6 Visible Brass Shell Rims + Copper Primers at rear!
    bm_chambers = bmesh.new()
    bm_shells = bmesh.new()
    bm_primers = bmesh.new()
    chamber_orbit = 0.0285
    for i in range(6):
        ang = (i / 6.0) * math.tau
        cx_c = chamber_orbit * math.cos(ang)
        cy_c = chamber_orbit * math.sin(ang)
        # Front bored chamber recess (dark steel bore + bright beveled mouth ring)
        bm_add_cylinder_gltf(
            bm_chambers, 0.0115, 0.0115, 0.012,
            center_gltf=(cx_c, cy_c, half_l - 0.002),
            rot_euler_gltf=(math.pi / 2, 0, 0),
            segments=16,
        )
        # Rear visible brass cartridge rim & case head
        bm_add_cylinder_gltf(
            bm_shells, 0.0126, 0.0126, 0.007,
            center_gltf=(cx_c, cy_c, -half_l - 0.0025),
            rot_euler_gltf=(math.pi / 2, 0, 0),
            segments=16, bevel_caps=0.001,
        )
        # Center copper primer cap
        bm_add_cylinder_gltf(
            bm_primers, 0.0042, 0.0042, 0.003,
            center_gltf=(cx_c, cy_c, -half_l - 0.0055),
            rot_euler_gltf=(math.pi / 2, 0, 0),
            segments=10,
        )
    objs.append(create_mesh_obj("CylinderChambers", bm_chambers, mats["bore_dark"], parent=cyl_node))
    objs.append(create_mesh_obj("CylinderShellRims", bm_shells, mats["brass"], parent=cyl_node))
    objs.append(create_mesh_obj("CylinderPrimers", bm_primers, mats["primer_copper"], parent=cyl_node))

    # --- C. CRITICAL CHILD NODE: Hammer (pivoted at lower hinge for Hammer.rotation.x) ---
    hammer_node = create_empty("Hammer", gltf_loc=(0.0, 0.018, -0.095))
    objs.append(hammer_node)

    bm_ham = bmesh.new()
    # Sculpted curved hammer body rising from hinge (0, 0, 0) up and curving back into thumb spur
    bm_add_cylinder_gltf(bm_ham, 0.013, 0.013, 0.014, center_gltf=(0.0, 0.0, 0.0), rot_euler_gltf=(0.0, 0.0, math.pi / 2), segments=14)
    # Main vertical hammer neck
    bm_add_box_gltf(bm_ham, (0.013, 0.056, 0.022), center_gltf=(0.0, 0.028, 0.004), rot_euler_gltf=(-0.18, 0, 0), bevel=0.0025)
    # Forward firing nose pointing toward recoil shield (+Z)
    bm_add_box_gltf(bm_ham, (0.011, 0.018, 0.022), center_gltf=(0.0, 0.048, 0.018), rot_euler_gltf=(0.25, 0, 0), bevel=0.002)
    # Swept curved thumb spur (-Z)
    spur_pts = [
        (0.0, 0.052, 0.002),
        (0.0, 0.064, -0.014),
        (0.0, 0.066, -0.032),
        (0.0, 0.062, -0.045),
    ]
    bm_add_tube_along_points(bm_ham, spur_pts, [0.0072, 0.0068, 0.0062, 0.0050], segments=10)
    objs.append(create_mesh_obj("HammerMesh", bm_ham, mats["brass"], parent=hammer_node))

    return objs


# ---------------------------------------------------------------------------
# 5. PENDANT LAMP (ceiling mount at y=0, hanging down to y=-1.52m)
# ---------------------------------------------------------------------------

def build_pendant_lamp(mats: dict) -> list:
    objs = []
    bm_brass = bmesh.new()
    bm_iron = bmesh.new()
    bm_shade_out = bmesh.new()
    bm_shade_in = bmesh.new()
    bm_glass = bmesh.new()
    bm_fil = bmesh.new()

    # 1. Stepped Brass Ceiling Canopy (y = 0.000 down to -0.105m)
    canopy_prof = [
        (0.115, 0.000), (0.115, -0.016), (0.098, -0.024), (0.092, -0.042),
        (0.068, -0.058), (0.046, -0.072), (0.030, -0.090), (0.020, -0.105),
    ]
    bm_add_lathe(bm_brass, canopy_prof, segments=36)

    # 2. Braided Chain & Central Suspension Rod (y = -0.105 down to -1.16m)
    # Central slender braided cord/rod
    bm_add_cylinder_gltf(bm_iron, 0.0055, 0.0055, 1.06, center_gltf=(0.0, -0.635, 0.0), segments=10)
    # Interlocking antique brass chain links along the rod
    n_links = 22
    y_start, y_end = -0.115, -1.145
    dy = (y_end - y_start) / n_links
    for i in range(n_links):
        yc = y_start + (i + 0.5) * dy
        rot_y = (math.pi / 2) if (i % 2 == 1) else 0.0
        # Elliptical chain link loop
        link_pts = []
        for s in range(12):
            a = (s / 12) * math.tau
            lx = 0.014 * math.cos(a)
            ly = yc + 0.028 * math.sin(a)
            if rot_y == 0.0:
                link_pts.append((lx, ly, 0.0))
            else:
                link_pts.append((0.0, ly, lx))
        bm_add_tube_along_points(bm_brass, link_pts, [0.0038] * len(link_pts), segments=8, closed=True)

    # 3. Stepped Brass Socket Housing & Finned Heat Vent (y = -1.14 down to -1.27m)
    housing_prof = [
        (0.024, -1.140), (0.036, -1.158), (0.048, -1.178), (0.042, -1.190),
        (0.056, -1.210), (0.062, -1.235), (0.088, -1.255), (0.092, -1.272),
    ]
    bm_add_lathe(bm_brass, housing_prof, segments=32)

    # 4. Fluted Dark-Emerald Enamel Metal Shade (y = -1.255 down to -1.455m, r = 0.085..0.340m)
    shade_prof = [
        (0.085, -1.255),
        (0.145, -1.280),
        (0.225, -1.325),
        (0.295, -1.385),
        (0.338, -1.445),
        (0.344, -1.456),
    ]
    bm_add_lathe(
        bm_shade_out,
        shade_prof,
        segments=72,
        cap_bottom=False,
        cap_top=False,
        flute_count=24,
        flute_amp=0.0065,
        flute_y_range=(-1.445, -1.275),
    )
    # Warm Cream Reflective Inner Shade Surface (offset slightly inward)
    shade_in_prof = [(max(0.04, r - 0.008), y - 0.005) for r, y in reversed(shade_prof)]
    bm_add_lathe(bm_shade_in, shade_in_prof, segments=48, cap_bottom=False, cap_top=True)

    # Spun Brass Rolled Shade Rim
    rim_prof = [
        (0.336, -1.452), (0.346, -1.450), (0.352, -1.458), (0.344, -1.466), (0.332, -1.460),
    ]
    bm_add_lathe(bm_brass, rim_prof, segments=64, cap_bottom=False, cap_top=False)

    # 5. Decorative Brass Wire Bulb Cage (reaching EXACT y = -1.520m!)
    # Lower horizontal brass ring + bottom finial at y = -1.520m
    bm_add_lathe(bm_brass, [(0.098, -1.498), (0.104, -1.498), (0.104, -1.504), (0.098, -1.504)], segments=32, cap_bottom=False, cap_top=False)
    bm_add_sphere_gltf(bm_brass, 0.012, center_gltf=(0.0, -1.508, 0.0), segs=12, rings=8)
    # 6 arched brass wire ribs curving from upper collar down to bottom finial at y=-1.520
    for i in range(6):
        a = (i / 6) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        rib_pts = [
            (0.075 * ca, -1.295, 0.075 * sa),
            (0.118 * ca, -1.365, 0.118 * sa),
            (0.122 * ca, -1.435, 0.122 * sa),
            (0.098 * ca, -1.492, 0.098 * sa),
            (0.036 * ca, -1.516, 0.036 * sa),
            (0.0, -1.520, 0.0),
        ]
        bm_add_tube_along_points(bm_brass, rib_pts, [0.0032] * len(rib_pts), segments=8)

    # 6. Vintage ST64 Edison Glass Bulb + Glowing Tungsten Filament
    bm_add_cylinder_gltf(bm_brass, 0.022, 0.022, 0.038, center_gltf=(0.0, -1.305, 0.0), segments=18)
    bulb_prof = [
        (0.002, -1.482), (0.024, -1.476), (0.044, -1.454), (0.052, -1.422),
        (0.046, -1.385), (0.030, -1.348), (0.021, -1.320),
    ]
    bm_add_lathe(bm_glass, bulb_prof, segments=28, cap_bottom=True, cap_top=False)
    # Glowing hairpin tungsten filament inside bulb
    for i in range(3):
        a = (i / 3) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        fil_pts = [
            (0.004 * ca, -1.345, 0.004 * sa),
            (0.015 * ca, -1.395, 0.015 * sa),
            (0.016 * ca, -1.448, 0.016 * sa),
            (0.0, -1.458, 0.0),
        ]
        bm_add_tube_along_points(bm_fil, fil_pts, [0.0024] * len(fil_pts), segments=6)

    objs.append(create_mesh_obj("LampBrassHardware", bm_brass, mats["brass"]))
    objs.append(create_mesh_obj("LampCord", bm_iron, mats["iron"]))
    objs.append(create_mesh_obj("LampShadeOuter", bm_shade_out, mats["emerald_enamel"]))
    objs.append(create_mesh_obj("LampShadeInner", bm_shade_in, mats["cream_enamel"]))
    objs.append(create_mesh_obj("LampEdisonBulb", bm_glass, mats["edison_glass"]))
    objs.append(create_mesh_obj("LampFilament", bm_fil, mats["edison_filament"]))
    return objs


# ---------------------------------------------------------------------------
# 6. WALL SCONCE (wall backplate at z=0, extending toward +Z)
# ---------------------------------------------------------------------------

def build_wall_sconce(mats: dict) -> list:
    objs = []
    bm_brass = bmesh.new()
    bm_globe = bmesh.new()

    # 1. Ornate Cast-Brass Scalloped Wall Rosette Backplate (z = 0.000..0.034)
    rosette_prof = [
        (0.086, 0.000), (0.086, 0.010), (0.076, 0.016), (0.068, 0.022),
        (0.048, 0.026), (0.034, 0.034), (0.022, 0.038),
    ]
    bm_add_lathe(
        bm_brass,
        rosette_prof,
        segments=48,
        axis="Z",
        flute_count=12,
        flute_amp=0.0045,
        flute_y_range=(0.000, 0.020),
    )
    # Top & bottom brass wall mounting screws
    for sy in (-0.064, 0.064):
        bm_add_sphere_gltf(bm_brass, 0.006, center_gltf=(0.0, sy, 0.016), segs=8, rings=5)

    # 2. Graceful S-Curved Tubular Brass Arm extending from z=0.030 out to z=0.205
    arm_pts = [
        (0.0, 0.000, 0.030),
        (0.0, -0.022, 0.065),
        (0.0, -0.052, 0.105),
        (0.0, -0.060, 0.148),
        (0.0, -0.040, 0.186),
        (0.0, -0.005, 0.205),
        (0.0, 0.022, 0.205),
    ]
    arm_rads = [0.014, 0.012, 0.011, 0.011, 0.011, 0.012, 0.013]
    bm_add_tube_along_points(bm_brass, arm_pts, arm_rads, segments=14)
    # Decorative mid-arm brass collar ball
    bm_add_sphere_gltf(bm_brass, 0.017, center_gltf=(0.0, -0.058, 0.132), segs=12, rings=8)

    # 3. Brass Socket Cup & Turned Lower Acorn Finial (at z = 0.205)
    cup_prof = [
        (0.001, -0.068), (0.014, -0.056), (0.016, -0.038), (0.009, -0.024),
        (0.022, -0.014), (0.028, 0.008), (0.044, 0.032), (0.054, 0.052), (0.046, 0.058),
    ]
    bm_add_lathe(bm_brass, cup_prof, segments=28, center_gltf=(0.0, 0.0, 0.205))
    # Small top decorative brass crown ring above tulip rim
    bm_add_lathe(bm_brass, [(0.044, 0.048), (0.056, 0.054), (0.050, 0.064)], segments=28, center_gltf=(0.0, 0.0, 0.205), cap_bottom=False, cap_top=False)

    # 4. Fluted Frosted Amber Glass Tulip Globe (y = 0.052..0.245, z = 0.205)
    tulip_prof = [
        (0.044, 0.052),
        (0.064, 0.075),
        (0.084, 0.115),
        (0.088, 0.155),
        (0.078, 0.195),
        (0.084, 0.225),
        (0.095, 0.245),  # flared wavy tulip petal rim
        (0.088, 0.245),
        (0.074, 0.200),
    ]
    bm_add_lathe(
        bm_globe,
        tulip_prof,
        segments=48,
        center_gltf=(0.0, 0.0, 0.205),
        cap_bottom=False,
        cap_top=False,
        flute_count=12,
        flute_amp=0.0055,
        flute_y_range=(0.065, 0.245),
    )

    objs.append(create_mesh_obj("SconceBrass", bm_brass, mats["brass"]))
    objs.append(create_mesh_obj("SconceAmberGlobe", bm_globe, mats["amber_globe"]))
    return objs


# ---------------------------------------------------------------------------
# 7. WHISKEY GLASS (bottom at y=0, height ~0.115m, coaster + faceted crystal + bourbon + 2 ice cubes)
# ---------------------------------------------------------------------------

def build_whiskey_glass(mats: dict) -> list:
    objs = []

    # 1. Engraved Antique Brass Coaster (y = 0.000..0.009m, r = 0.064m)
    bm_coaster = bmesh.new()
    coaster_prof = [
        (0.062, 0.000), (0.064, 0.002), (0.064, 0.008), (0.059, 0.009), (0.055, 0.006),
    ]
    bm_add_lathe(bm_coaster, coaster_prof, segments=36, cap_bottom=True, cap_top=False)
    # Planar UV-mapped engraved top medallion disc at y = 0.0065
    segs = 36
    r_disc = 0.056
    cv = bm_coaster.verts.new(to_bl(0.0, 0.0065, 0.0))
    ring = [bm_coaster.verts.new(to_bl(r_disc * math.cos(i / segs * math.tau), 0.0065, r_disc * math.sin(i / segs * math.tau))) for i in range(segs)]
    uv_l = bm_coaster.loops.layers.uv.verify()
    for i in range(segs):
        ni = (i + 1) % segs
        f = bm_coaster.faces.new((cv, ring[i], ring[ni]))
        for lp in f.loops:
            co = lp.vert.co
            lp[uv_l].uv = (0.5 + co.x / (2 * r_disc), 0.5 + co.y / (2 * r_disc))
    objs.append(create_mesh_obj("BrassCoaster", bm_coaster, mats["coaster_brass"]))

    # 2. Cut-Crystal Faceted Rocks Tumbler (y = 0.0065..0.115m)
    # 12 crisp cut-crystal facets around lower 2/3, smooth circular rim at top, hollow interior!
    bm_glass = bmesh.new()
    # Outer + inner profile loop (closed solid glass shell with thick crystal base!)
    glass_prof = [
        (0.036, 0.0065),
        (0.039, 0.009),
        (0.041, 0.028),
        (0.043, 0.058),
        (0.0445, 0.088),
        (0.0460, 0.113),
        (0.0445, 0.115),  # rounded top drinking lip (exact height = 0.115m)
        (0.0422, 0.113),
        (0.0405, 0.086),
        (0.0385, 0.055),
        (0.0355, 0.025),  # thick 1.85cm crystal base!
    ]
    bm_add_lathe(
        bm_glass,
        glass_prof,
        segments=24,
        cap_bottom=True,
        cap_top=True,
        flute_count=12,
        flute_amp=0.0018,
        flute_y_range=(0.012, 0.082),
    )
    objs.append(create_mesh_obj("CrystalTumbler", bm_glass, mats["crystal_glass"]))

    # 3. Glowing Amber Bourbon inside glass (y = 0.025..0.068m) with meniscus
    bm_liq = bmesh.new()
    liq_prof = [
        (0.0345, 0.026),
        (0.0372, 0.050),
        (0.0388, 0.067),
        (0.0360, 0.065),  # subtle concave meniscus
    ]
    bm_add_lathe(bm_liq, liq_prof, segments=28, cap_bottom=True, cap_top=True)
    objs.append(create_mesh_obj("BourbonLiquid", bm_liq, mats["bourbon_liquid"]))

    # 4. Two Tilted Beveled Ice Cubes floating in the bourbon!
    bm_ice = bmesh.new()
    bm_add_box_gltf(bm_ice, (0.025, 0.025, 0.025), center_gltf=(-0.010, 0.058, -0.008), rot_euler_gltf=(0.32, 0.48, 0.22), bevel=0.0045, bevel_segs=2)
    bm_add_box_gltf(bm_ice, (0.023, 0.023, 0.023), center_gltf=(0.013, 0.062, 0.010), rot_euler_gltf=(-0.28, -0.62, 0.40), bevel=0.0045, bevel_segs=2)
    objs.append(create_mesh_obj("IceCubes", bm_ice, mats["ice_cube"]))
    return objs


# ---------------------------------------------------------------------------
# 8. ASHTRAY (bottom at y=0, diameter ~0.16m, ribbed cast brass + 4 notches + banded cigar)
# ---------------------------------------------------------------------------

def build_ashtray(mats: dict) -> list:
    objs = []

    # 1. Heavy Cast-Brass Ribbed Saloon Ashtray with 4 genuine U-shaped cigar rest notches!
    bm_tray = bmesh.new()
    segs = 96
    # Cross-section profile (r, y_base, notch_weight, rib_weight)
    # notch_weight > 0 drops y downward smoothly at the 4 notch angles (0, 90, 180, 270 deg)
    tray_stations = [
        (0.066, 0.000, 0.0, 0.0),   # flat base edge
        (0.076, 0.004, 0.0, 0.2),   # stepped lower foot
        (0.080, 0.014, 0.0, 1.0),   # ribbed outer belly (diameter = 0.160m!)
        (0.080, 0.027, 0.15, 1.0),  # upper outer wall
        (0.077, 0.032, 1.0, 0.2),   # outer top rim lip
        (0.067, 0.032, 1.0, 0.0),   # inner top rim lip
        (0.061, 0.025, 0.25, 0.0),  # inner wall taper
        (0.055, 0.010, 0.0, 0.0),   # dished hollow basin floor
    ]
    rings = []
    for r_base, y_base, n_w, rib_w in tray_stations:
        ring = []
        for i in range(segs):
            ang = (i / segs) * math.tau
            # 24 vertical ribs on outer rim
            r = r_base + 0.0018 * rib_w * math.cos(ang * 24.0)
            # 4 smooth U-notches at 0, pi/2, pi, 3pi/2
            notch_drop = 0.0
            if n_w > 0.0:
                for na in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5):
                    da = abs((ang - na + math.pi) % math.tau - math.pi)
                    if da < 0.19:
                        notch_drop = max(notch_drop, math.cos((da / 0.19) * (math.pi * 0.5)) ** 1.4)
            y = y_base - 0.011 * n_w * notch_drop
            ring.append(bm_tray.verts.new(to_bl(r * math.cos(ang), y, r * math.sin(ang))))
        rings.append(ring)

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm_tray.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm_tray.faces.new(list(reversed(rings[0])))
    bm_tray.faces.new(rings[-1])
    # Subtle concentric raised brass ring embossed in the bottom of the basin
    bm_add_lathe(bm_tray, [(0.022, 0.010), (0.025, 0.0125), (0.028, 0.010)], segments=32, cap_bottom=False, cap_top=False)
    objs.append(create_mesh_obj("BrassAshtray", bm_tray, mats["brass"]))

    # 2. Detailed Band-Wrapped Cigar resting cleanly in the +X (0 deg) notch!
    # Cigar sits angled from outer mouthpiece (x=+0.110, y=0.035) through notch (x=+0.072, y=0.029)
    # down into the dished basin (x=-0.012, y=0.019)
    cigar_p0 = Vector((0.115, 0.036, 0.0))    # mouthpiece end (outside rim)
    cigar_p1 = Vector((-0.016, 0.018, 0.0))   # burning tip inside basin
    c_dir = (cigar_p1 - cigar_p0).normalized()

    def c_pt(t_frac: float):
        p = cigar_p0.lerp(cigar_p1, t_frac)
        return (p.x, p.y, p.z)

    # Rolled tobacco body (t = 0.00..0.82)
    bm_cig = bmesh.new()
    tob_ts = [0.00, 0.02, 0.06, 0.20, 0.50, 0.78, 0.83]
    tob_rs = [0.003, 0.0075, 0.0094, 0.0096, 0.0095, 0.0092, 0.0086]
    bm_add_tube_along_points(bm_cig, [c_pt(t) for t in tob_ts], tob_rs, segments=16)
    objs.append(create_mesh_obj("CigarBody", bm_cig, mats["cigar_tobacco"]))

    # Ornate Red & Gold Cigar Band (t = 0.22..0.33)
    bm_band = bmesh.new()
    bm_add_tube_along_points(bm_band, [c_pt(0.22), c_pt(0.275), c_pt(0.33)], [0.0101, 0.0102, 0.0101], segments=16)
    objs.append(create_mesh_obj("CigarBand", bm_band, mats["cigar_band"]))
    bm_band_gold = bmesh.new()
    bm_add_tube_along_points(bm_band_gold, [c_pt(0.215), c_pt(0.226)], [0.0103, 0.0103], segments=16)
    bm_add_tube_along_points(bm_band_gold, [c_pt(0.324), c_pt(0.335)], [0.0103, 0.0103], segments=16)
    objs.append(create_mesh_obj("CigarBandGoldTrim", bm_band_gold, mats["brass"]))

    # Glowing Orange Ember Ring (t = 0.82..0.87)
    bm_ember = bmesh.new()
    bm_add_tube_along_points(bm_ember, [c_pt(0.815), c_pt(0.845), c_pt(0.875)], [0.0089, 0.0086, 0.0080], segments=14)
    objs.append(create_mesh_obj("CigarEmber", bm_ember, mats["cigar_ember"]))

    # Tapered Grey Ash Tip (t = 0.87..1.00)
    bm_ash = bmesh.new()
    bm_add_tube_along_points(bm_ash, [c_pt(0.870), c_pt(0.935), c_pt(0.985), c_pt(1.00)], [0.0081, 0.0074, 0.0052, 0.0020], segments=12)
    objs.append(create_mesh_obj("CigarAsh", bm_ash, mats["cigar_ash"]))

    return objs


# ---------------------------------------------------------------------------
# 9-11. THREE DISTINCT VINTAGE BAR BOTTLES (Whiskey, Absinthe, Wine)
# ---------------------------------------------------------------------------

def add_curved_bottle_label(name: str, radius: float, y_bot: float, y_top: float, arc_rad: float, mat, square_blend: float = 0.0) -> bpy.types.Object:
    """Create a clean UV-mapped curved paper label wrapping around the +Z front of a bottle."""
    bm = bmesh.new()
    nx, ny = 20, 6
    grid = []
    uv_l = bm.loops.layers.uv.verify()
    for iy in range(ny + 1):
        v = iy / ny
        y = y_bot + (y_top - y_bot) * v
        row = []
        for ix in range(nx + 1):
            u = ix / nx
            ang = math.pi * 0.5 + (0.5 - u) * arc_rad  # centered on +Z (ang = pi/2)
            ca, sa = math.cos(ang), math.sin(ang)
            if square_blend > 0.0:
                # Blend circular to rounded-square (squircle) profile for whiskey bottle
                r_sq = radius / ((abs(ca) ** 4.0 + abs(sa) ** 4.0) ** 0.25)
                r = radius * (1.0 - square_blend) + r_sq * square_blend
            else:
                r = radius
            row.append((bm.verts.new(to_bl(r * ca, y, r * sa)), u, v))
        grid.append(row)

    for iy in range(ny):
        for ix in range(nx):
            f = bm.faces.new((grid[iy][ix][0], grid[iy][ix + 1][0], grid[iy + 1][ix + 1][0], grid[iy + 1][ix][0]))
            f.loops[0][uv_l].uv = (grid[iy][ix][1], grid[iy][ix][2])
            f.loops[1][uv_l].uv = (grid[iy][ix + 1][1], grid[iy][ix + 1][2])
            f.loops[2][uv_l].uv = (grid[iy + 1][ix + 1][1], grid[iy + 1][ix + 1][2])
            f.loops[3][uv_l].uv = (grid[iy + 1][ix][1], grid[iy + 1][ix][2])
    return create_mesh_obj(name, bm, mat)


def build_bottle_whiskey(mats: dict) -> list:
    """Squat square-shouldered amber bourbon bottle (height ~ 0.305m, bottom at y=0)."""
    objs = []
    bm_glass = bmesh.new()
    # Custom squircle-to-round loft for authentic square-shouldered bourbon bottle!
    # (y, radius, sq_blend)
    stations = [
        (0.000, 0.044, 0.90),
        (0.006, 0.048, 0.92),
        (0.025, 0.049, 0.92),
        (0.172, 0.049, 0.92),
        (0.188, 0.047, 0.85),
        (0.204, 0.036, 0.50),
        (0.218, 0.021, 0.10),
        (0.228, 0.0175, 0.0),
        (0.264, 0.0175, 0.0),
        (0.270, 0.0215, 0.0),  # thick glass lip ring
        (0.278, 0.0210, 0.0),
        (0.282, 0.0170, 0.0),
    ]
    segs = 48
    rings = []
    for y, r_base, sq_b in stations:
        ring = []
        for i in range(segs):
            ang = (i / segs) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            r_sq = r_base / ((abs(ca) ** 4.0 + abs(sa) ** 4.0) ** 0.25)
            r = r_base * (1.0 - sq_b) + r_sq * sq_b
            ring.append(bm_glass.verts.new(to_bl(r * ca, y, r * sa)))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm_glass.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm_glass.faces.new(list(reversed(rings[0])))
    bm_glass.faces.new(rings[-1])
    objs.append(create_mesh_obj("WhiskeyBottleGlass", bm_glass, mats["bottle_amber"]))

    # Glowing amber bourbon fill inside bottle
    bm_fill = bmesh.new()
    bm_add_box_gltf(bm_fill, (0.084, 0.148, 0.084), center_gltf=(0.0, 0.095, 0.0), bevel=0.014, bevel_segs=3)
    objs.append(create_mesh_obj("WhiskeyFill", bm_fill, mats["bourbon_liquid"]))

    # Heavy Mahogany & Brass T-Top Cork Stopper (y = 0.275..0.308m)
    bm_cork = bmesh.new()
    bm_add_cylinder_gltf(bm_cork, 0.0135, 0.0145, 0.024, center_gltf=(0.0, 0.276, 0.0), segments=18)
    objs.append(create_mesh_obj("WhiskeyCork", bm_cork, mats["cork"]))

    bm_cap = bmesh.new()
    bm_add_lathe(bm_cap, [(0.022, 0.284), (0.024, 0.288), (0.024, 0.304), (0.020, 0.308)], segments=24)
    o_cap = create_mesh_obj("WhiskeyWoodTop", bm_cap, mats["dark_mahogany"])
    apply_box_uv(o_cap, scale=4.0)
    objs.append(o_cap)

    bm_ring = bmesh.new()
    bm_add_lathe(bm_ring, [(0.0225, 0.282), (0.0245, 0.286), (0.0225, 0.290)], segments=24, cap_bottom=False, cap_top=False)
    objs.append(create_mesh_obj("WhiskeyBrassBand", bm_ring, mats["brass"]))

    # Vintage Cream Paper Label on front face
    objs.append(add_curved_bottle_label("WhiskeyLabel", radius=0.0504, y_bot=0.048, y_top=0.148, arc_rad=1.22, mat=mats["label_whiskey"], square_blend=0.92))
    return objs


def build_bottle_absinthe(mats: dict) -> list:
    """Tall curvaceous dark-emerald Belle Epoque absinthe bottle (height ~ 0.355m)."""
    objs = []
    bm_glass = bmesh.new()
    prof = [
        (0.040, 0.000), (0.044, 0.008), (0.042, 0.022), (0.044, 0.055),
        (0.0465, 0.125), (0.0460, 0.178), (0.042, 0.205), (0.032, 0.228),
        (0.021, 0.246), (0.025, 0.258), (0.0185, 0.270),  # signature absinthe neck bulb!
        (0.0155, 0.315), (0.0185, 0.330), (0.0150, 0.336),
    ]
    bm_add_lathe(bm_glass, prof, segments=40)
    objs.append(create_mesh_obj("AbsintheBottleGlass", bm_glass, mats["bottle_emerald"]))

    # Wax-dipped cork stopper (y = 0.320..0.356m)
    bm_wax = bmesh.new()
    wax_prof = [
        (0.0165, 0.312), (0.0195, 0.328), (0.0192, 0.348), (0.0165, 0.356),
    ]
    bm_add_lathe(bm_wax, wax_prof, segments=28)
    objs.append(create_mesh_obj("AbsintheWaxTop", bm_wax, mats["green_wax"]))

    # Brass neck medallion seal
    bm_seal = bmesh.new()
    bm_add_sphere_gltf(bm_seal, 0.008, center_gltf=(0.0, 0.258, 0.024), scale_gltf=(1.0, 1.0, 0.45), segs=12, rings=6)
    objs.append(create_mesh_obj("AbsintheBrassSeal", bm_seal, mats["brass"]))

    # Vintage Art Nouveau Cream/Sage Label
    objs.append(add_curved_bottle_label("AbsintheLabel", radius=0.0472, y_bot=0.068, y_top=0.168, arc_rad=1.65, mat=mats["label_absinthe"]))
    return objs


def build_bottle_wine(mats: dict) -> list:
    """Classic ruby Bordeaux wine bottle with gold foil capsule & parchment label (height ~ 0.340m)."""
    objs = []
    bm_glass = bmesh.new()
    prof = [
        (0.038, 0.000), (0.0425, 0.006), (0.0430, 0.024), (0.0430, 0.195),
        (0.0410, 0.214), (0.0335, 0.232), (0.0220, 0.248), (0.0162, 0.264),
        (0.0158, 0.322), (0.0185, 0.329), (0.0185, 0.336), (0.0155, 0.340),
    ]
    bm_add_lathe(bm_glass, prof, segments=40)
    objs.append(create_mesh_obj("WineBottleGlass", bm_glass, mats["bottle_ruby"]))

    # Crimped Gold Foil Capsule over upper neck (y = 0.275..0.341m)
    bm_foil = bmesh.new()
    foil_prof = [
        (0.0166, 0.276), (0.0166, 0.322), (0.0193, 0.329), (0.0193, 0.338), (0.0155, 0.3415),
    ]
    bm_add_lathe(bm_foil, foil_prof, segments=32)
    objs.append(create_mesh_obj("WineGoldFoil", bm_foil, mats["gold_foil"]))

    # Vintage Bordeaux Cream Château Label
    objs.append(add_curved_bottle_label("WineLabel", radius=0.0438, y_bot=0.068, y_top=0.168, arc_rad=1.70, mat=mats["label_wine"]))
    return objs


# ---------------------------------------------------------------------------
# Export & GLB Verification
# ---------------------------------------------------------------------------

PROP_BUILDERS = [
    ("tavern_table", build_tavern_table),
    ("saloon_chair", build_saloon_chair),
    ("mystery_box", build_mystery_box),
    ("revolver", build_revolver),
    ("pendant_lamp", build_pendant_lamp),
    ("wall_sconce", build_wall_sconce),
    ("whiskey_glass", build_whiskey_glass),
    ("ashtray", build_ashtray),
    ("bottle_whiskey", build_bottle_whiskey),
    ("bottle_absinthe", build_bottle_absinthe),
    ("bottle_wine", build_bottle_wine),
]


def export_glb(filepath: str) -> None:
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_apply=True,
        use_selection=False,
    )


def inspect_glb(filepath: str) -> dict:
    """Parse binary GLB JSON header to confirm node names, transforms, bounds & embedded images."""
    with open(filepath, "rb") as f:
        magic, version, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", f"Invalid GLB magic in {filepath}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    nodes = gltf.get("nodes", [])
    node_info = {}
    for n in nodes:
        name = n.get("name", "")
        if name:
            node_info[name] = {
                "translation": n.get("translation", [0.0, 0.0, 0.0]),
                "rotation": n.get("rotation", [0.0, 0.0, 0.0, 1.0]),
                "children": [nodes[c].get("name", f"#{c}") for c in n.get("children", [])],
            }

    # Compute approximate world bounds from POSITION accessors + node translations
    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    gmin = [1e9, 1e9, 1e9]
    gmax = [-1e9, -1e9, -1e9]

    parent_map = {}
    for idx, n in enumerate(nodes):
        for c in n.get("children", []):
            parent_map[c] = idx

    def world_t(idx):
        tx, ty, tz = nodes[idx].get("translation", [0.0, 0.0, 0.0])
        if idx in parent_map:
            px, py, pz = world_t(parent_map[idx])
            return [tx + px, ty + py, tz + pz]
        return [tx, ty, tz]

    for idx, n in enumerate(nodes):
        if "mesh" in n:
            wt = world_t(idx)
            mesh = meshes[n["mesh"]]
            for prim in mesh.get("primitives", []):
                pos_acc = accessors[prim["attributes"]["POSITION"]]
                if "min" in pos_acc and "max" in pos_acc:
                    for k in range(3):
                        gmin[k] = min(gmin[k], pos_acc["min"][k] + wt[k])
                        gmax[k] = max(gmax[k], pos_acc["max"][k] + wt[k])

    return {
        "file": os.path.basename(filepath),
        "bytes": os.path.getsize(filepath),
        "images": len(gltf.get("images", [])),
        "nodes": node_info,
        "bounds_min": [round(v, 4) for v in gmin],
        "bounds_max": [round(v, 4) for v in gmax],
    }


# ---------------------------------------------------------------------------
# 1440x900 Multi-Panel Cycles Studio Contact Sheet (`props_showcase.png`)
# ---------------------------------------------------------------------------

def setup_studio_render(tile_w: int, tile_h: int, samples: int = 36) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 4
    scene.cycles.transmission_bounces = 6
    scene.cycles.transparent_max_bounces = 6
    scene.render.resolution_x = tile_w
    scene.render.resolution_y = tile_h
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = 0.25

    # Warm moody speakeasy studio world background
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.045, 0.032, 0.024, 1.0)
        bg.inputs["Strength"].default_value = 0.75


def add_studio_lights_and_floor(target_gltf, radius: float, include_floor: bool = True, floor_y: float = 0.0, include_back_wall: bool = False):
    tx, ty, tz = target_gltf

    # Warm key area light (front-right-above)
    def add_area(name, loc_gltf, energy, size, color):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        bpy.context.scene.collection.objects.link(lo)
        lo.location = to_bl(*loc_gltf)
        direction = to_bl(tx, ty, tz) - lo.location
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return lo

    s = max(0.25, radius)
    add_area("KeyLight", (tx + s * 1.9, ty + s * 2.0, tz + s * 1.8), energy=140.0 * (s ** 2), size=s * 1.3, color=(1.0, 0.86, 0.66))
    add_area("FillLight", (tx - s * 2.1, ty + s * 1.1, tz + s * 1.5), energy=55.0 * (s ** 2), size=s * 1.8, color=(0.82, 0.88, 1.0))
    add_area("RimLight", (tx - s * 0.8, ty + s * 1.9, tz - s * 2.2), energy=95.0 * (s ** 2), size=s * 1.2, color=(1.0, 0.76, 0.44))

    if include_floor:
        bm_fl = bmesh.new()
        fl_r = s * 5.0
        bm_add_box_gltf(bm_fl, (fl_r * 2, 0.02, fl_r * 2), center_gltf=(tx, floor_y - 0.01, tz))
        fl_mat = make_pbr_mat("StudioFloor", color=(0.075, 0.052, 0.038), roughness=0.58, metallic=0.05)
        create_mesh_obj("StudioFloor", bm_fl, fl_mat)

    if include_back_wall:
        bm_w = bmesh.new()
        bm_add_box_gltf(bm_w, (s * 4.5, s * 4.5, 0.04), center_gltf=(tx, ty, -0.02))
        w_mat = make_pbr_mat("StudioWall", color=(0.11, 0.065, 0.048), roughness=0.78, metallic=0.02)
        create_mesh_obj("StudioWall", bm_w, w_mat)


def set_camera_look_at(cam_gltf, target_gltf, lens_mm: float = 52.0):
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = lens_mm
    cam_data.clip_start = 0.01
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    cam_obj.location = to_bl(*cam_gltf)
    direction = to_bl(*target_gltf) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj
    return cam_obj


def render_showcase_contact_sheet(out_dir: str, showcase_out: str, tmp_dir: str) -> None:
    """Render a crisp 3x3 (1440x900) Cycles studio contact sheet verifying every prop + 1:1 ensemble."""
    tile_w, tile_h = 480, 300
    panels = [
        ("1. TAVERN TABLE (R=1.26m, Y=0.90m)", "tavern_table"),
        ("2. SALOON CHAIR (Tufted Leather)", "saloon_chair"),
        ("3. MYSTERY BOX (Open LidPivot)", "mystery_box"),
        ("4. 6-SHOT REVOLVER (Cylinder + Hammer)", "revolver"),
        ("5. PENDANT LAMP (Emerald + Edison)", "pendant_lamp"),
        ("6. WALL SCONCE (Brass + Amber Globe)", "wall_sconce"),
        ("7. WHISKEY GLASS & BRASS ASHTRAY", "tabletop_small"),
        ("8. BAR BOTTLES (Bourbon / Absinthe / Wine)", "bottles"),
        ("9. 1:1 SPEAKEASY TABLETOP ENSEMBLE", "ensemble"),
    ]

    sheet = Image.new("RGB", (1440, 900), (18, 12, 9))
    draw = ImageDraw.Draw(sheet)
    caption_font = _load_serif_font(15, bold=True)

    for idx, (label, mode) in enumerate(panels):
        clear_scene()
        setup_studio_render(tile_w, tile_h, samples=32)
        mats = make_materials(tmp_dir)

        if mode == "tavern_table":
            build_tavern_table(mats)
            add_studio_lights_and_floor((0, 0.50, 0), radius=1.55)
            set_camera_look_at((2.15, 1.85, 2.55), (0.0, 0.46, 0.0), lens_mm=42.0)

        elif mode == "saloon_chair":
            build_saloon_chair(mats)
            add_studio_lights_and_floor((0, 0.68, 0), radius=1.05)
            set_camera_look_at((1.32, 1.22, 2.10), (0.0, 0.68, -0.04), lens_mm=40.0)

        elif mode == "mystery_box":
            build_mystery_box(mats)
            # Open LidPivot by -1.25 rad around X to verify hollow crimson velvet interior & hinge!
            lp = bpy.data.objects.get("LidPivot")
            if lp:
                lp.rotation_euler = Euler((-1.25, 0.0, 0.0), "XYZ")
            add_studio_lights_and_floor((0, 0.16, 0), radius=0.46)
            set_camera_look_at((0.52, 0.46, 0.72), (0.0, 0.18, -0.02), lens_mm=44.0)

        elif mode == "revolver":
            build_revolver(mats)
            # Slightly cock Hammer to show pivot cleanly
            hm = bpy.data.objects.get("Hammer")
            if hm:
                hm.rotation_euler = Euler((-0.38, 0.0, 0.0), "XYZ")
            add_studio_lights_and_floor((0.0, -0.04, 0.08), radius=0.44, include_floor=True, floor_y=-0.20)
            set_camera_look_at((0.76, 0.18, -0.20), (0.0, -0.03, 0.08), lens_mm=48.0)

        elif mode == "pendant_lamp":
            build_pendant_lamp(mats)
            add_studio_lights_and_floor((0.0, -0.82, 0.0), radius=1.25, include_floor=False)
            set_camera_look_at((1.45, -1.05, 2.25), (0.0, -0.86, 0.0), lens_mm=34.0)

        elif mode == "wall_sconce":
            build_wall_sconce(mats)
            add_studio_lights_and_floor((0.0, 0.08, 0.12), radius=0.38, include_floor=False, include_back_wall=True)
            set_camera_look_at((0.52, 0.18, 0.56), (0.0, 0.09, 0.12), lens_mm=44.0)

        elif mode == "tabletop_small":
            wg_objs = build_whiskey_glass(mats)
            for o in wg_objs:
                if o.parent is None:
                    o.location += to_bl(-0.105, 0.0, 0.01)
            at_objs = build_ashtray(mats)
            for o in at_objs:
                if o.parent is None:
                    o.location += to_bl(0.085, 0.0, -0.01)
            add_studio_lights_and_floor((0.0, 0.05, 0.0), radius=0.28)
            set_camera_look_at((0.04, 0.25, 0.44), (0.0, 0.052, 0.0), lens_mm=48.0)

        elif mode == "bottles":
            for b_fn, bx in [(build_bottle_whiskey, -0.145), (build_bottle_absinthe, 0.0), (build_bottle_wine, 0.145)]:
                b_objs = b_fn(mats)
                for o in b_objs:
                    if o.parent is None:
                        o.location += to_bl(bx, 0.0, 0.0)
            add_studio_lights_and_floor((0.0, 0.175, 0.0), radius=0.38)
            set_camera_look_at((0.02, 0.24, 0.72), (0.0, 0.178, 0.0), lens_mm=48.0)

        elif mode == "ensemble":
            # Full 1:1 true-scale speakeasy tabletop ensemble!
            build_tavern_table(mats)
            for cx, cz, rot_y in [(-1.42, -0.18, math.pi * 0.44), (1.42, -0.18, -math.pi * 0.44), (0.0, -1.48, 0.0)]:
                ch_root = create_empty(f"ChairRoot_{cx}", gltf_loc=(cx, 0.0, cz))
                ch_root.rotation_euler = Euler((0.0, 0.0, rot_y), "XYZ")
                for o in build_saloon_chair(mats):
                    if o.parent is None:
                        o.parent = ch_root

            # Mystery box slightly peeked on tabletop at EXACT y = 0.900m
            mb_root = create_empty("BoxRoot", gltf_loc=(0.0, 0.900, -0.08))
            for o in build_mystery_box(mats):
                if o.parent is None:
                    o.parent = mb_root
            lp = bpy.data.objects.get("LidPivot")
            if lp:
                lp.rotation_euler = Euler((-0.55, 0.0, 0.0), "XYZ")

            # Revolver resting on tabletop beside box
            rv_root = create_empty("RevRoot", gltf_loc=(0.42, 0.945, 0.34))
            rv_root.rotation_euler = Euler((0.0, math.pi * 0.5, -0.65), "XYZ")
            for o in build_revolver(mats):
                if o.parent is None:
                    o.parent = rv_root

            # Whiskey glass, ashtray & bottles on tabletop at y = 0.900m
            for fn, pos in [
                (build_whiskey_glass, (-0.52, 0.900, 0.42)),
                (build_whiskey_glass, (0.62, 0.900, -0.32)),
                (build_ashtray, (-0.36, 0.900, 0.24)),
                (build_bottle_whiskey, (-0.55, 0.900, -0.45)),
                (build_bottle_absinthe, (-0.38, 0.900, -0.52)),
                (build_bottle_wine, (0.56, 0.900, -0.48)),
            ]:
                r = create_empty(f"Prop_{fn.__name__}_{pos[0]}", gltf_loc=pos)
                for o in fn(mats):
                    if o.parent is None:
                        o.parent = r

            # Pendant lamp hanging above table
            lp_root = create_empty("LampRoot", gltf_loc=(0.0, 3.05, 0.0))
            for o in build_pendant_lamp(mats):
                if o.parent is None:
                    o.parent = lp_root

            add_studio_lights_and_floor((0.0, 0.95, 0.0), radius=2.1)
            set_camera_look_at((1.75, 1.98, 2.45), (0.0, 0.98, -0.10), lens_mm=36.0)

        tile_path = os.path.join(tmp_dir, f"tile_{idx}.png")
        bpy.context.scene.render.filepath = tile_path
        bpy.ops.render.render(write_still=True)

        tile_img = Image.open(tile_path).convert("RGB")
        col_i = idx % 3
        row_i = idx // 3
        x0, y0 = col_i * tile_w, row_i * tile_h
        sheet.paste(tile_img, (x0, y0))

        # Subtle dark translucent caption bar + gold border around tile
        bar = Image.new("RGBA", (tile_w, 28), (12, 8, 6, 200))
        sheet.paste(bar.convert("RGB"), (x0, y0 + tile_h - 28))
        draw.rectangle((x0, y0, x0 + tile_w - 1, y0 + tile_h - 1), outline=(146, 108, 44), width=1)
        draw.text((x0 + 10, y0 + tile_h - 23), label, fill=(240, 206, 130), font=caption_font)

    os.makedirs(os.path.dirname(os.path.abspath(showcase_out)), exist_ok=True)
    sheet.save(showcase_out, "PNG")
    print(f"[SHOWCASE] Saved 1440x900 contact sheet to {showcase_out}")


# ---------------------------------------------------------------------------
# Main Entry Point
# ---------------------------------------------------------------------------

def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Build Crook's Bar 3D GLB Props")
    parser.add_argument("--out-dir", required=True, help="Output directory for .glb files")
    parser.add_argument("--showcase-out", default="", help="Optional path for 1440x900 props_showcase.png")
    parser.add_argument("--skip-showcase", action="store_true", help="Skip rendering showcase PNG")
    return parser.parse_args(argv)


def main() -> None:
    args = parse_args()
    os.makedirs(args.out_dir, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="crooks_props_") as tmp_dir:
        report = []
        for prop_name, builder_fn in PROP_BUILDERS:
            clear_scene()
            mats = make_materials(tmp_dir)
            builder_fn(mats)
            out_path = os.path.join(args.out_dir, f"{prop_name}.glb")
            export_glb(out_path)
            info = inspect_glb(out_path)
            report.append(info)
            print(
                f"[GLB] {info['file']:20s} | {info['bytes']:8d} B | imgs={info['images']} | "
                f"min={info['bounds_min']} max={info['bounds_max']}"
            )
            if prop_name == "mystery_box":
                assert "LidPivot" in info["nodes"], "MISSING LidPivot in mystery_box.glb!"
                print(f"      -> LidPivot: {info['nodes']['LidPivot']}")
            if prop_name == "revolver":
                assert "Cylinder" in info["nodes"], "MISSING Cylinder in revolver.glb!"
                assert "Hammer" in info["nodes"], "MISSING Hammer in revolver.glb!"
                print(f"      -> Cylinder: {info['nodes']['Cylinder']}")
                print(f"      -> Hammer:   {info['nodes']['Hammer']}")

        report_path = os.path.join(args.out_dir, "_build_report.json")
        with open(report_path, "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2)

        if args.showcase_out and not args.skip_showcase:
            render_showcase_contact_sheet(args.out_dir, args.showcase_out, tmp_dir)


if __name__ == "__main__":
    main()
