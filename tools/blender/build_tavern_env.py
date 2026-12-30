#!/usr/bin/env python3
"""
Crook's Bar — Tavern Architectural Environment & Dressing Modeler (Blender 4.x / 5.x)

Generates 5 studio-grade, beveled, smooth-shaded/weighted-normal, PBR-textured .glb
architectural & dressing assets in glTF 2.0 Y-up meters matching the exact Godot 4
speakeasy tavern room coordinates, plus a 6-panel 1800x1000 Cycles QA showcase image.

Assets exported:
  1. back_bar_cabinet.glb  — Front carved mahogany bar counter + brass foot rail +
                             back liquor credenza + tiered gallery shelves + arched
                             smoked-glass mirror + hanging wineglass racks + hero
                             bartop cash register, cocktail set & crystal decanter
  2. tavern_wall_bay.glb   — 3.0m x 4.2m modular seamless brick & raised-panel
                             mahogany wainscoting wall bay w/ fluted pilasters & dentils
  3. ceiling_beams.glb     — Coffered rustic dark-oak rafters w/ wrought-iron strap
                             brackets & central octagonal medallion lamp rose
  4. wall_frame_art.glb    — Ornate gilded mahogany frame w/ chiaroscuro oil painting
  5. oak_barrels.glb       — Stacked iron-hooped oak whiskey barrels on oak chocks
                             w/ brass spigots + antique brass saloon floor spittoon

Usage:
    blender -b --python tools/blender/build_tavern_env.py -- \
        --out-dir godot/assets/models/env \
        --showcase-out tavern_env_qa.png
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
import numpy as np
from mathutils import Euler, Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter, ImageFont


# ---------------------------------------------------------------------------
# Coordinate Convention Helpers (glTF 2.0 Y-up <-> Blender Z-up)
# ---------------------------------------------------------------------------
# Blender glTF export (export_yup=True) maps Blender (bx, by, bz) -> glTF (bx, bz, -by)
# So glTF (gx, gy, gz) -> Blender (gx, -gz, gy)

def to_bl(x: float, y: float, z: float) -> Vector:
    return Vector((x, -z, y))


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link_obj(obj, parent=None) -> bpy.types.Object:
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def set_smooth_weighted(obj: bpy.types.Object, smooth: bool = True, weighted: bool = True) -> None:
    if obj.type != "MESH":
        return
    mesh = obj.data
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    else:
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
    mesh.update()
    if smooth and weighted:
        mod = obj.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
        mod.mode = "FACE_AREA"
        mod.weight = 60
        mod.keep_sharp = False


def create_mesh_obj(
    name: str,
    bm: bmesh.types.BMesh,
    mat=None,
    parent=None,
    smooth: bool = True,
    weighted: bool = True,
) -> bpy.types.Object:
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
    set_smooth_weighted(obj, smooth=smooth, weighted=weighted)
    return obj


def create_empty(name: str, gltf_loc=(0.0, 0.0, 0.0), parent=None) -> bpy.types.Object:
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.08
    empty.location = to_bl(*gltf_loc)
    link_obj(empty, parent=parent)
    return empty


def apply_box_uv(obj: bpy.types.Object, scale_u: float = 1.0, scale_v: float = 1.0, swap_uv: bool = False) -> None:
    """Tri-planar box-projected UVs in glTF meter coordinates."""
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
            # Blender co: (gx, -gz, gy)
            if az >= ax and az >= ay:
                u, v = co.x * scale_u, co.y * scale_v
            elif ax >= ay and ax >= az:
                u, v = co.y * scale_u, co.z * scale_v
            else:
                u, v = co.x * scale_u, co.z * scale_v
            if swap_uv:
                u, v = v, u
            uv_data[li].uv = (u, v)


# ---------------------------------------------------------------------------
# BMesh Modeling Primitives (All authored in glTF Y-up meters!)
# ---------------------------------------------------------------------------

def _gltf_rot_to_bl_matrix(rot_euler_gltf) -> Matrix:
    r_bl_from_gltf = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    r_gltf = Euler(rot_euler_gltf, "XYZ").to_matrix()
    return (r_bl_from_gltf @ r_gltf @ r_bl_from_gltf.transposed()).to_4x4()


def _copy_temp_bm(dst: bmesh.types.BMesh, temp: bmesh.types.BMesh) -> None:
    temp.verts.ensure_lookup_table()
    vmap = {v.index: dst.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        try:
            dst.faces.new([vmap[v.index] for v in f.verts])
        except ValueError:
            pass


def bm_add_box(
    bm: bmesh.types.BMesh,
    size_gltf,
    center_gltf=(0.0, 0.0, 0.0),
    rot_euler_gltf=(0.0, 0.0, 0.0),
    bevel: float = 0.0,
    bevel_segs: int = 1,
) -> None:
    sx, sy, sz = size_gltf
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
    M = Matrix.Translation(to_bl(*center_gltf)) @ _gltf_rot_to_bl_matrix(rot_euler_gltf)
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)
    _copy_temp_bm(bm, temp)
    temp.free()


def bm_add_cylinder(
    bm: bmesh.types.BMesh,
    r_bottom: float,
    r_top: float,
    height: float,
    center_gltf=(0.0, 0.0, 0.0),
    rot_euler_gltf=(0.0, 0.0, 0.0),
    segments: int = 24,
    bevel_caps: float = 0.0,
) -> None:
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
    M = Matrix.Translation(to_bl(*center_gltf)) @ _gltf_rot_to_bl_matrix(rot_euler_gltf)
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)
    _copy_temp_bm(bm, temp)
    temp.free()


def bm_add_sphere(
    bm: bmesh.types.BMesh,
    radius: float,
    center_gltf=(0.0, 0.0, 0.0),
    scale_gltf=(1.0, 1.0, 1.0),
    segs: int = 16,
    rings: int = 10,
) -> None:
    temp = bmesh.new()
    bmesh.ops.create_uvsphere(temp, u_segments=segs, v_segments=rings, radius=radius)
    sx, sy, sz = scale_gltf
    bmesh.ops.scale(temp, vec=Vector((sx, sz, sy)), verts=temp.verts)
    bmesh.ops.translate(temp, vec=to_bl(*center_gltf), verts=temp.verts)
    _copy_temp_bm(bm, temp)
    temp.free()


def bm_add_lathe(
    bm: bmesh.types.BMesh,
    profile_rz: list,
    segments: int = 36,
    center_gltf=(0.0, 0.0, 0.0),
    rot_euler_gltf=(0.0, 0.0, 0.0),
    cap_bottom: bool = True,
    cap_top: bool = True,
    uv_cylindrical: bool = False,
) -> None:
    """Revolve (radius, y_local) profile around local Y, then transform to center_gltf + rot_euler_gltf."""
    temp = bmesh.new()
    uv_layer = temp.loops.layers.uv.verify() if uv_cylindrical else None
    y_min = min(h for _, h in profile_rz)
    y_max = max(h for _, h in profile_rz)
    y_span = max(1e-6, y_max - y_min)

    rings = []
    for r, h in profile_rz:
        ring = []
        for i in range(segments):
            ang = (i / segments) * math.tau
            pt = to_bl(r * math.cos(ang), h, r * math.sin(ang))
            ring.append(temp.verts.new(pt))
        rings.append((ring, h))

    for ri in range(len(rings) - 1):
        r0, h0 = rings[ri]
        r1, h1 = rings[ri + 1]
        v0 = (h0 - y_min) / y_span
        v1 = (h1 - y_min) / y_span
        for i in range(segments):
            ni = (i + 1) % segments
            try:
                f = temp.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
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
            temp.faces.new(list(reversed(rings[0][0])))
        except ValueError:
            pass
    if cap_top and profile_rz[-1][0] > 1e-5:
        try:
            temp.faces.new(rings[-1][0])
        except ValueError:
            pass

    M = Matrix.Translation(to_bl(*center_gltf)) @ _gltf_rot_to_bl_matrix(rot_euler_gltf)
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)

    dst_uv = bm.loops.layers.uv.verify() if uv_cylindrical else None
    temp.verts.ensure_lookup_table()
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        try:
            nf = bm.faces.new([vmap[v.index] for v in f.verts])
            if uv_cylindrical and dst_uv is not None and uv_layer is not None:
                for sl, dl in zip(f.loops, nf.loops):
                    dl[dst_uv].uv = sl[uv_layer].uv
        except ValueError:
            pass
    temp.free()


def bm_add_tube(
    bm: bmesh.types.BMesh,
    pts_gltf: list,
    radii,
    segments: int = 14,
    closed: bool = False,
    cap_ends: bool = True,
) -> None:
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
            nrm = prev_nrm - t * prev_nrm.dot(t)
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
            ring.append(bm.verts.new(p + nrm * (math.cos(ang) * r) + binrm * (math.sin(ang) * r)))
        rings.append(ring)

    pairs = [(i, (i + 1) % n) for i in range(n)] if closed else [(i, i + 1) for i in range(n - 1)]
    for i0, i1 in pairs:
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


def bm_add_extruded_profile_x(
    bm: bmesh.types.BMesh,
    profile_yz: list,
    x_min: float,
    x_max: float,
    cap_ends: bool = True,
) -> None:
    """Extrude a closed 2D (y, z) molding profile along glTF X from x_min to x_max."""
    n = len(profile_yz)
    v_left = [bm.verts.new(to_bl(x_min, y, z)) for y, z in profile_yz]
    v_right = [bm.verts.new(to_bl(x_max, y, z)) for y, z in profile_yz]
    for i in range(n):
        ni = (i + 1) % n
        try:
            bm.faces.new((v_left[i], v_right[i], v_right[ni], v_left[ni]))
        except ValueError:
            pass
    if cap_ends:
        try:
            bm.faces.new(list(reversed(v_left)))
        except ValueError:
            pass
        try:
            bm.faces.new(v_right)
        except ValueError:
            pass


def bm_add_recessed_panel(
    bm_wood: bmesh.types.BMesh,
    bm_trim: bmesh.types.BMesh,
    cx: float,
    cy: float,
    z_front: float,
    w: float,
    h: float,
    frame_w: float = 0.055,
    depth: float = 0.028,
    add_corner_pins: bool = False,
) -> None:
    """Add a classic raised-bevel mahogany cabinet/wainscot picture-frame panel facing +Z."""
    # Outer bolection frame rails (top, bottom, left, right)
    bm_add_box(bm_wood, (w, frame_w, depth), (cx, cy + h * 0.5 - frame_w * 0.5, z_front + depth * 0.5), bevel=0.006, bevel_segs=2)
    bm_add_box(bm_wood, (w, frame_w, depth), (cx, cy - h * 0.5 + frame_w * 0.5, z_front + depth * 0.5), bevel=0.006, bevel_segs=2)
    inner_h = max(0.05, h - 2.0 * frame_w)
    bm_add_box(bm_wood, (frame_w, inner_h, depth), (cx - w * 0.5 + frame_w * 0.5, cy, z_front + depth * 0.5), bevel=0.006, bevel_segs=2)
    bm_add_box(bm_wood, (frame_w, inner_h, depth), (cx + w * 0.5 - frame_w * 0.5, cy, z_front + depth * 0.5), bevel=0.006, bevel_segs=2)

    # Inner stepped raised bevel cushion panel
    inner_w = max(0.05, w - 2.0 * frame_w - 0.032)
    cush_h = max(0.05, h - 2.0 * frame_w - 0.032)
    bm_add_box(
        bm_wood,
        (inner_w, cush_h, depth * 0.72),
        (cx, cy, z_front + depth * 0.36),
        bevel=0.012,
        bevel_segs=2,
    )
    if add_corner_pins and bm_trim is not None:
        ox = w * 0.5 - frame_w * 0.5
        oy = h * 0.5 - frame_w * 0.5
        for sx in (-1, 1):
            for sy in (-1, 1):
                bm_add_sphere(
                    bm_trim,
                    radius=0.007,
                    center_gltf=(cx + sx * ox, cy + sy * oy, z_front + depth + 0.002),
                    scale_gltf=(1.0, 1.0, 0.5),
                    segs=10,
                    rings=6,
                )


def bm_add_fluted_pilaster(
    bm_wood: bmesh.types.BMesh,
    bm_brass: bmesh.types.BMesh,
    cx: float,
    y_bot: float,
    y_top: float,
    z_back: float,
    width: float = 0.13,
    depth: float = 0.085,
    flutes: int = 3,
    with_brass_ring: bool = True,
) -> None:
    """Classical fluted mahogany architectural pilaster with stepped plinth base & capital."""
    h = y_top - y_bot
    base_h = min(0.18, h * 0.14)
    cap_h = min(0.15, h * 0.12)
    shaft_bot = y_bot + base_h
    shaft_top = y_top - cap_h
    shaft_h = max(0.10, shaft_top - shaft_bot)

    # Stepped plinth base
    bm_add_box(bm_wood, (width + 0.032, base_h * 0.58, depth + 0.024), (cx, y_bot + base_h * 0.29, z_back + (depth + 0.024) * 0.5), bevel=0.005)
    bm_add_box(bm_wood, (width + 0.016, base_h * 0.42, depth + 0.012), (cx, y_bot + base_h * 0.79, z_back + (depth + 0.012) * 0.5), bevel=0.004)

    # Recessed back shaft core
    core_d = depth * 0.78
    bm_add_box(bm_wood, (width, shaft_h, core_d), (cx, (shaft_bot + shaft_top) * 0.5, z_back + core_d * 0.5), bevel=0.003)

    # Raised vertical flute ribs (creating deep carved shadow flutes between ribs!)
    rib_count = flutes + 1
    rib_w = (width / (flutes * 2.15 + 1.0))
    rib_d = depth - core_d
    for i in range(rib_count):
        t = (i / max(1, rib_count - 1)) - 0.5
        rx = cx + t * (width - rib_w)
        bm_add_box(
            bm_wood,
            (rib_w, shaft_h - 0.04, rib_d + 0.006),
            (rx, (shaft_bot + shaft_top) * 0.5, z_back + core_d + rib_d * 0.5 - 0.002),
            bevel=0.003,
            bevel_segs=2,
        )

    # Stepped carved capital + optional antique brass necking collar
    bm_add_box(bm_wood, (width + 0.016, cap_h * 0.36, depth + 0.012), (cx, shaft_top + cap_h * 0.18, z_back + (depth + 0.012) * 0.5), bevel=0.004)
    bm_add_box(bm_wood, (width + 0.036, cap_h * 0.42, depth + 0.028), (cx, shaft_top + cap_h * 0.58, z_back + (depth + 0.028) * 0.5), bevel=0.005)
    bm_add_box(bm_wood, (width + 0.048, cap_h * 0.24, depth + 0.038), (cx, shaft_top + cap_h * 0.88, z_back + (depth + 0.038) * 0.5), bevel=0.004)

    if with_brass_ring and bm_brass is not None:
        bm_add_box(
            bm_brass,
            (width + 0.022, 0.016, depth + 0.018),
            (cx, shaft_top + 0.006, z_back + (depth + 0.018) * 0.5),
            bevel=0.003,
        )
        bm_add_box(
            bm_brass,
            (width + 0.022, 0.014, depth + 0.018),
            (cx, shaft_bot - 0.004, z_back + (depth + 0.018) * 0.5),
            bevel=0.003,
        )


# ---------------------------------------------------------------------------
# Fast NumPy + PIL Procedural PBR Texture Suite (Albedo + Normal + Roughness)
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
            "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ]
    )
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def _height_to_normal_rgb(height: np.ndarray, strength: float = 3.5) -> np.ndarray:
    """Convert a 2D [0..1] tileable heightmap into an OpenGL tangent-space RGB normal map (uint8)."""
    # Periodic Sobel-like gradient for seamless tiling
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    # In image coords y increases downward, OpenGL normal +G is up -> +dy
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len
    rgb = np.stack([(nx * 0.5 + 0.5), (ny * 0.5 + 0.5), (nz * 0.5 + 0.5)], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _fbm_tileable(h: int, w: int, seed: int, octaves=((4, 0.55), (8, 0.28), (16, 0.14), (32, 0.08))) -> np.ndarray:
    """Fast seamless periodic multi-octave value noise via FFT/bilinear harmonics."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), dtype=np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    yn = yy / h
    xn = xx / w
    for freq, amp in octaves:
        grid = rng.random((freq, freq), dtype=np.float32)
        gx = (xn * freq) % freq
        gy = (yn * freq) % freq
        x0 = np.floor(gx).astype(np.int32)
        y0 = np.floor(gy).astype(np.int32)
        x1 = (x0 + 1) % freq
        y1 = (y0 + 1) % freq
        fx = gx - x0
        fy = gy - y0
        # Smoothstep
        fx = fx * fx * (3.0 - 2.0 * fx)
        fy = fy * fy * (3.0 - 2.0 * fy)
        v00 = grid[y0, x0]
        v10 = grid[y0, x1]
        v01 = grid[y1, x0]
        v11 = grid[y1, x1]
        v = (v00 * (1 - fx) + v10 * fx) * (1 - fy) + (v01 * (1 - fx) + v11 * fx) * fy
        out += v * amp
    out = (out - out.min()) / max(1e-6, (out.max() - out.min()))
    return out


def _save_and_load_image(pil_img: Image.Image, name: str, tmp_dir: str, is_color: bool = True) -> bpy.types.Image:
    path = os.path.join(tmp_dir, f"{name}.png")
    if not os.path.exists(path):
        pil_img.save(path, "PNG")
    img = bpy.data.images.load(path, check_existing=False)
    img.name = name
    img.colorspace_settings.name = "sRGB" if is_color else "Non-Color"
    img.pack()
    return img


def _load_cached(name: str, tmp_dir: str, is_color: bool = True):
    path = os.path.join(tmp_dir, f"{name}.png")
    if os.path.exists(path):
        img = bpy.data.images.load(path, check_existing=False)
        img.name = name
        img.colorspace_settings.name = "sRGB" if is_color else "Non-Color"
        img.pack()
        return img
    return None


def gen_wood_pbr_set(
    tmp_dir: str,
    prefix: str,
    light_rgb=(104, 42, 22),
    dark_rgb=(36, 13, 7),
    rough_range=(0.28, 0.54),
    seed: int = 1924,
    normal_strength: float = 1.9,
) -> dict:
    """Generate 1024px Albedo + 512px Normal + 512px Roughness rich seamless wood grain."""
    c_alb = _load_cached(f"{prefix}_alb", tmp_dir, True)
    c_nrm = _load_cached(f"{prefix}_nrm", tmp_dir, False)
    c_rgh = _load_cached(f"{prefix}_rgh", tmp_dir, False)
    if c_alb and c_nrm and c_rgh:
        return {"albedo": c_alb, "normal": c_nrm, "roughness": c_rgh}

    sz = 1024
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    xn = xx / sz
    yn = yy / sz

    noise_lo = _fbm_tileable(sz, sz, seed, octaves=((4, 0.6), (8, 0.3), (16, 0.1)))
    noise_hi = _fbm_tileable(sz, sz, seed + 77, octaves=((32, 0.55), (64, 0.45)))

    # Straight, realistic 1920s hand-rubbed wood grain running along X (swap_uv for vertical!)
    warp = (noise_lo - 0.5) * 0.13 + np.sin(xn * math.tau) * 0.025
    rings = np.sin((yn * 11.0 + warp * 5.2) * math.tau) * 0.5 + 0.5
    rings2 = np.sin((yn * 30.0 + warp * 8.0 + xn * 1.0) * math.tau) * 0.5 + 0.5
    # Fine longitudinal open wood fibers
    fibers = _fbm_tileable(sz, sz, seed + 131, octaves=((8, 0.3), (32, 0.4), (64, 0.3)))
    pores = np.sin((yn * 165.0 + noise_hi * 3.0) * math.tau) * 0.5 + 0.5
    streaks = np.clip((pores ** 5.0) * (0.35 + 0.65 * fibers), 0.0, 1.0)

    # Subtle plank board variation + underground speakeasy patina & micro-scuffing
    plank_id = np.floor(yn * 4.0) / 4.0
    plank_tint = 0.90 + 0.16 * np.sin(plank_id * 19.3 + seed)
    # Gritty edge/patina grime pockets (authentic 1920s pub wear)
    grime = _fbm_tileable(sz, sz, seed + 303, octaves=((3, 0.55), (9, 0.30), (24, 0.15)))
    patina_darken = 0.82 + 0.24 * grime
    scuffs = np.clip((noise_hi - 0.72) * 3.5, 0.0, 1.0) * (1.0 - rings)

    t = np.clip((0.34 * rings + 0.24 * rings2 + 0.42 * noise_lo - 0.18 * streaks) * plank_tint * patina_darken + 0.06 * scuffs, 0.0, 1.0)
    light = np.array(light_rgb, dtype=np.float32)
    dark = np.array(dark_rgb, dtype=np.float32)
    alb = dark[None, None, :] + (light - dark)[None, None, :] * t[:, :, None]
    alb = np.clip(alb, 0, 255).astype(np.uint8)
    alb_img = Image.fromarray(alb, "RGB")

    # Height for normal map (pores + ring relief + micro-scuffs)
    h_map = np.clip(0.55 + 0.18 * rings - 0.38 * streaks + 0.12 * fibers - 0.14 * scuffs, 0.0, 1.0)
    h_small = np.array(Image.fromarray((h_map * 255).astype(np.uint8)).resize((512, 512), Image.BILINEAR), dtype=np.float32) / 255.0
    nrm_img = Image.fromarray(_height_to_normal_rgb(h_small, strength=normal_strength), "RGB")

    # Roughness: hand-rubbed satin ridges, rougher open pores & worn scuffs
    r_lo, r_hi = rough_range
    r_map = r_lo + (r_hi - r_lo) * np.clip(0.62 - 0.32 * rings + 0.44 * streaks + 0.22 * scuffs + 0.18 * (1.0 - grime), 0.0, 1.0)
    r_small = Image.fromarray(np.clip(r_map * 255, 0, 255).astype(np.uint8), "L").resize((512, 512), Image.BILINEAR)

    return {
        "albedo": _save_and_load_image(alb_img, f"{prefix}_alb", tmp_dir, True),
        "normal": _save_and_load_image(nrm_img, f"{prefix}_nrm", tmp_dir, False),
        "roughness": _save_and_load_image(r_small, f"{prefix}_rgh", tmp_dir, False),
    }


def gen_brick_pbr_set(tmp_dir: str) -> dict:
    """1024px seamless weathered 1920s speakeasy crimson-brown brick Albedo + 1024px Normal + 512px Roughness."""
    c_alb = _load_cached("brick_alb", tmp_dir, True)
    c_nrm = _load_cached("brick_nrm", tmp_dir, False)
    c_rgh = _load_cached("brick_rgh", tmp_dir, False)
    if c_alb and c_nrm and c_rgh:
        return {"albedo": c_alb, "normal": c_nrm, "roughness": c_rgh}

    sz = 1024
    rows = 16
    cols = 6
    row_h = sz / rows
    col_w = sz / cols
    mortar_y = 0.135  # fraction of row height
    mortar_x = 0.048  # fraction of brick width

    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    noise_m = _fbm_tileable(sz, sz, 1928, octaves=((6, 0.45), (14, 0.30), (32, 0.18), (64, 0.12)))
    noise_s = _fbm_tileable(sz, sz, 1931, octaves=((16, 0.5), (48, 0.5)))

    # Slight mortar wobble so bricks feel handmade 1920s masonry
    yw = (yy + (noise_m - 0.5) * 4.5) % sz
    row_idx = np.floor(yw / row_h).astype(np.int32) % rows
    row_f = (yw / row_h) % 1.0

    # Running bond half-brick stagger on odd rows
    stagger = (row_idx % 2) * (col_w * 0.5)
    xw = (xx + stagger + (noise_s - 0.5) * 4.0) % sz
    col_idx = np.floor(xw / col_w).astype(np.int32) % cols
    col_f = (xw / col_w) % 1.0

    # Distance inside brick from edges (for beveled brick face + recessed mortar)
    dy_in = np.minimum(row_f, 1.0 - row_f)
    dx_in = np.minimum(col_f, 1.0 - col_f)

    # Smooth edge transition
    bevel_y = np.clip((dy_in - mortar_y * 0.5) / 0.085, 0.0, 1.0)
    bevel_x = np.clip((dx_in - mortar_x * 0.5) / 0.032, 0.0, 1.0)
    brick_mask = bevel_x * bevel_y
    brick_mask = brick_mask * brick_mask * (3.0 - 2.0 * brick_mask)

    # Per-brick deterministic color variation (smoky noir crimson, burnt umber, soot-charred clinker)
    rng = np.random.default_rng(192405)
    palette = np.array(
        [
            [104, 38, 25],   # smoky crimson brick
            [84, 31, 22],    # aged dark red
            [118, 48, 29],   # warm terracotta accent
            [68, 27, 20],    # burnt umber
            [46, 21, 18],    # soot-charred clinker brick
            [94, 41, 28],    # weathered pub brick
        ],
        dtype=np.float32,
    )
    b_pick = rng.integers(0, len(palette), size=(rows, cols))
    b_jitter = rng.uniform(0.80, 1.16, size=(rows, cols, 1)).astype(np.float32)
    b_height_off = rng.uniform(0.74, 1.00, size=(rows, cols)).astype(np.float32)

    brick_col = palette[b_pick[row_idx, col_idx]] * b_jitter[row_idx, col_idx]
    # Add kiln scorch, cigar-smoke soot mottling & gritty cellar masonry wear
    soot_patch = _fbm_tileable(sz, sz, 1933, octaves=((3, 0.55), (8, 0.30), (20, 0.15)))
    grit = 0.70 + 0.42 * noise_m[:, :, None] - 0.18 * (1.0 - noise_s[:, :, None])
    brick_col = np.clip(brick_col * grit * (0.74 + 0.34 * soot_patch[:, :, None]), 10, 195)

    # Darkened sandy soot-aged mortar
    mortar_base = np.array([42, 34, 28], dtype=np.float32)
    mortar_col = mortar_base[None, None, :] * (0.70 + 0.48 * noise_s[:, :, None])

    alb = mortar_col * (1.0 - brick_mask[:, :, None]) + brick_col * brick_mask[:, :, None]
    # Moody cellar smoke staining across wall
    smoke = 0.78 + 0.28 * noise_m[:, :, None]
    alb = np.clip(alb * smoke, 8, 215).astype(np.uint8)
    alb_img = Image.fromarray(alb, "RGB")

    # Deep recessed mortar + chipped brick surface heightmap -> crisp 1024px tangent normal map!
    b_h = b_height_off[row_idx, col_idx]
    chip_mask = np.clip((noise_s - 0.76) * 3.0, 0.0, 1.0)
    face_h = b_h * (0.78 + 0.24 * noise_m + 0.12 * (noise_s - 0.5) - 0.20 * chip_mask)
    mortar_h = 0.05 + 0.08 * noise_s
    height = mortar_h * (1.0 - brick_mask) + face_h * brick_mask
    nrm_img = Image.fromarray(_height_to_normal_rgb(height, strength=8.4), "RGB")

    # Roughness: mortar matte (~0.97), bricks gritty (~0.76..0.93)
    r_map = 0.97 * (1.0 - brick_mask) + (0.76 + 0.18 * (1.0 - noise_m)) * brick_mask
    r_small = Image.fromarray(np.clip(r_map * 255, 0, 255).astype(np.uint8), "L").resize((512, 512), Image.BILINEAR)

    return {
        "albedo": _save_and_load_image(alb_img, "brick_alb", tmp_dir, True),
        "normal": _save_and_load_image(nrm_img, "brick_nrm", tmp_dir, False),
        "roughness": _save_and_load_image(r_small, "brick_rgh", tmp_dir, False),
    }


def gen_brass_pbr_set(tmp_dir: str) -> dict:
    """512px brushed antique brass Albedo + Normal + Roughness."""
    c_alb = _load_cached("brass_alb", tmp_dir, True)
    c_nrm = _load_cached("brass_nrm", tmp_dir, False)
    c_rgh = _load_cached("brass_rgh", tmp_dir, False)
    if c_alb and c_nrm and c_rgh:
        return {"albedo": c_alb, "normal": c_nrm, "roughness": c_rgh}

    sz = 512
    patina = _fbm_tileable(sz, sz, 1929, octaves=((4, 0.5), (12, 0.35), (28, 0.15)))
    hammer = _fbm_tileable(sz, sz, 192911, octaves=((18, 0.55), (36, 0.45)))
    # Anisotropic horizontal brushed metal lines + subtle hammered antique brass warmth
    rng = np.random.default_rng(192901)
    row_lines = rng.normal(0.0, 1.0, size=(sz, 1)).astype(np.float32)
    fine = _fbm_tileable(sz, sz, 192902, octaves=((32, 0.5), (64, 0.5)))
    brush = np.clip(0.5 + 0.14 * row_lines + 0.18 * (fine - 0.5), 0.0, 1.0)

    gold_hi = np.array([228, 170, 68], dtype=np.float32)
    gold_patina = np.array([112, 78, 28], dtype=np.float32)
    t = np.clip(0.28 + 0.62 * patina + 0.14 * (brush - 0.5) + 0.08 * (hammer - 0.5), 0.0, 1.0)
    alb = gold_patina[None, None, :] + (gold_hi - gold_patina)[None, None, :] * t[:, :, None]
    alb_img = Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB")

    nrm_img = Image.fromarray(_height_to_normal_rgb(brush * 0.35 + patina * 0.25 + hammer * 0.28, strength=1.8), "RGB")
    r_map = np.clip(0.20 + 0.28 * (1.0 - patina) + 0.10 * (brush - 0.5), 0.16, 0.52)
    r_img = Image.fromarray(np.clip(r_map * 255, 0, 255).astype(np.uint8), "L")

    return {
        "albedo": _save_and_load_image(alb_img, "brass_alb", tmp_dir, True),
        "normal": _save_and_load_image(nrm_img, "brass_nrm", tmp_dir, False),
        "roughness": _save_and_load_image(r_img, "brass_rgh", tmp_dir, False),
    }


def gen_smoked_mirror_pbr(tmp_dir: str) -> dict:
    """512px antique foxed smoked-glass mirror Albedo + Roughness."""
    c_alb = _load_cached("mirror_alb", tmp_dir, True)
    c_rgh = _load_cached("mirror_rgh", tmp_dir, False)
    if c_alb and c_rgh:
        return {"albedo": c_alb, "roughness": c_rgh}

    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    nx = (xx / sz - 0.5) * 2.0
    ny = (yy / sz - 0.5) * 2.0
    edge_dist = np.clip(np.maximum(np.abs(nx), np.abs(ny)), 0.0, 1.0)
    fox_noise = _fbm_tileable(sz, sz, 1922, octaves=((6, 0.5), (16, 0.35), (32, 0.15)))
    foxing = np.clip((edge_dist ** 2.3) * 0.85 + (fox_noise - 0.55) * 0.55 * (edge_dist ** 0.8), 0.0, 1.0)

    # Warm silvered smoked mercury mirror center -> dark tarnished patina borders
    center_col = np.array([158, 146, 128], dtype=np.float32)
    fox_col = np.array([38, 30, 24], dtype=np.float32)
    alb = center_col[None, None, :] * (1.0 - foxing[:, :, None]) + fox_col[None, None, :] * foxing[:, :, None]
    alb_img = Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB")

    r_map = np.clip(0.05 + 0.38 * foxing + 0.05 * fox_noise, 0.04, 0.55)
    r_img = Image.fromarray(np.clip(r_map * 255, 0, 255).astype(np.uint8), "L")

    return {
        "albedo": _save_and_load_image(alb_img, "mirror_alb", tmp_dir, True),
        "roughness": _save_and_load_image(r_img, "mirror_rgh", tmp_dir, False),
    }


def gen_barrel_stave_pbr(tmp_dir: str) -> dict:
    """1024x512 weathered oak barrel staves Albedo + 512x256 Normal + Roughness."""
    c_alb = _load_cached("barrel_alb", tmp_dir, True)
    c_nrm = _load_cached("barrel_nrm", tmp_dir, False)
    c_rgh = _load_cached("barrel_rgh", tmp_dir, False)
    if c_alb and c_nrm and c_rgh:
        return {"albedo": c_alb, "normal": c_nrm, "roughness": c_rgh}

    w, h = 1024, 512
    staves = 24
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    xn = xx / w
    yn = yy / h

    noise = _fbm_tileable(h, w, 1926, octaves=((6, 0.5), (16, 0.3), (32, 0.2)))
    stave_f = (xn * staves) % 1.0
    stave_idx = np.floor(xn * staves).astype(np.int32)
    seam_dist = np.minimum(stave_f, 1.0 - stave_f)
    seam = np.clip(seam_dist / 0.075, 0.0, 1.0)

    rng = np.random.default_rng(192607)
    stave_tint = rng.uniform(0.76, 1.15, size=(staves,)).astype(np.float32)[stave_idx]
    grain = 0.5 + 0.5 * np.sin((xn * staves * 5.0 + noise * 4.0) * math.tau)

    # Dark bourbon & iron-hoop rust stains near top, bottom, and hoop bands
    hoop_y = np.array([0.08, 0.24, 0.42, 0.58, 0.76, 0.92])
    stain = np.zeros_like(yn)
    for hy in hoop_y:
        stain += np.exp(-((yn - hy) / 0.045) ** 2) * 0.32
    stain = np.clip(stain, 0.0, 0.48)

    oak_hi = np.array([112, 68, 36], dtype=np.float32)
    oak_lo = np.array([34, 18, 9], dtype=np.float32)
    t = np.clip((0.42 + 0.38 * grain + 0.20 * noise) * stave_tint * (0.28 + 0.72 * seam) * (1.0 - stain), 0.0, 1.0)
    alb = oak_lo[None, None, :] + (oak_hi - oak_lo)[None, None, :] * t[:, :, None]
    alb_img = Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB")

    height = np.clip(seam * (0.65 + 0.22 * grain + 0.13 * noise), 0.0, 1.0)
    h_small = np.array(Image.fromarray((height * 255).astype(np.uint8)).resize((512, 256), Image.BILINEAR), dtype=np.float32) / 255.0
    nrm_img = Image.fromarray(_height_to_normal_rgb(h_small, strength=5.0), "RGB")

    r_map = np.clip(0.86 - 0.18 * grain + 0.12 * (1.0 - seam), 0.55, 0.96)
    r_img = Image.fromarray(np.clip(r_map * 255, 0, 255).astype(np.uint8), "L").resize((512, 256), Image.BILINEAR)

    return {
        "albedo": _save_and_load_image(alb_img, "barrel_alb", tmp_dir, True),
        "normal": _save_and_load_image(nrm_img, "barrel_nrm", tmp_dir, False),
        "roughness": _save_and_load_image(r_img, "barrel_rgh", tmp_dir, False),
    }


def gen_barrel_head_tex(tmp_dir: str) -> bpy.types.Image:
    """512x512 circular oak barrel head with vintage 'CROOK'S RESERVE 1924' stencil."""
    cached = _load_cached("barrel_head_alb", tmp_dir, True)
    if cached:
        return cached
    sz = 512
    img = Image.new("RGB", (sz, sz), (62, 34, 17))
    draw = ImageDraw.Draw(img)
    rng = random.Random(192499)
    # 7 horizontal planks across head
    plank_h = sz // 7
    for p in range(7):
        y0 = p * plank_h
        y1 = sz if p == 6 else (p + 1) * plank_h
        shade = rng.uniform(0.82, 1.15)
        c = (int(78 * shade), int(44 * shade), int(22 * shade))
        draw.rectangle((0, y0, sz, y1), fill=c)
        for y in range(y0, y1, 2):
            g = int(10 * math.sin(y * 0.25 + p * 1.7))
            draw.line((0, y, sz, y), fill=(max(10, c[0] + g), max(6, c[1] + g // 2), max(4, c[2] + g // 3)))
        draw.line((0, y0, sz, y0), fill=(24, 12, 6), width=3)

    # Dark charred stencil ring & typography
    cx = cy = sz // 2
    ink = (22, 11, 6)
    gold_ink = (155, 118, 52)
    draw.ellipse((cx - 196, cy - 196, cx + 196, cy + 196), outline=ink, width=8)
    draw.ellipse((cx - 180, cy - 180, cx + 180, cy + 180), outline=gold_ink, width=3)

    f1 = _load_serif_font(44, bold=True)
    f2 = _load_serif_font(26, bold=True)
    f3 = _load_serif_font(22, bold=False)
    for txt, fnt, yy, col in [
        ("CROOK'S", f1, cy - 72, ink),
        ("RESERVE BOURBON", f2, cy - 6, gold_ink),
        ("EST. 1924 · PROOF 104", f3, cy + 48, ink),
    ]:
        bb = draw.textbbox((0, 0), txt, font=fnt)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        draw.text((cx - tw / 2, yy - th / 2), txt, fill=col, font=fnt)

    img = img.filter(ImageFilter.GaussianBlur(radius=0.5))
    return _save_and_load_image(img, "barrel_head_alb", tmp_dir, True)


def gen_noir_painting_pbr(tmp_dir: str) -> dict:
    """1024x1024 vintage 1920s chiaroscuro speakeasy noir oil painting + canvas normal map."""
    c_alb = _load_cached("noir_painting_alb", tmp_dir, True)
    c_nrm = _load_cached("noir_painting_nrm", tmp_dir, False)
    if c_alb and c_nrm:
        return {"albedo": c_alb, "normal": c_nrm}

    w, h = 1024, 1024
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    xn = xx / w
    yn = yy / h

    # Warm Rembrandtesque chiaroscuro radial spotlight from upper-center onto deep noir backdrop
    dx = (xn - 0.50) * 1.15
    dy = (yn - 0.38) * 0.95
    dist = np.sqrt(dx * dx + dy * dy)
    glow = np.exp(-(dist * dist) * 5.2)
    vign = np.clip(1.0 - ((xn - 0.5) ** 2 + (yn - 0.5) ** 2) * 2.3, 0.06, 1.0)
    canvas_n = _fbm_tileable(h, w, 192408, octaves=((8, 0.45), (24, 0.35), (64, 0.20)))

    bg = np.zeros((h, w, 3), dtype=np.float32)
    bg[:, :, 0] = (10 + 105 * glow + 14 * canvas_n) * vign
    bg[:, :, 1] = (6 + 56 * glow + 8 * canvas_n) * vign
    bg[:, :, 2] = (5 + 20 * glow + 4 * canvas_n) * vign

    # Subtle dark mahogany tabletop foreground plane (yn > 0.68)
    table_mask = np.clip((yn - 0.67) / 0.025, 0.0, 1.0)
    table_lit = np.exp(-((xn - 0.50) * 1.8) ** 2) * (1.0 - (yn - 0.67) * 1.6)
    table_col = np.stack(
        [
            26 + 78 * np.clip(table_lit, 0, 1),
            13 + 38 * np.clip(table_lit, 0, 1),
            8 + 16 * np.clip(table_lit, 0, 1),
        ],
        axis=-1,
    )
    bg = bg * (1.0 - table_mask[:, :, None]) + table_col * table_mask[:, :, None]

    img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB")
    draw = ImageDraw.Draw(img, "RGBA")

    # Moody rising amber cigar smoke ribbons behind the still life
    for s_i in range(4):
        pts = []
        base_x = 670 + s_i * 18
        for k in range(28):
            t = k / 27.0
            sx = base_x + math.sin(t * 7.5 + s_i * 1.4) * (24 + t * 56) - t * 90
            sy = 690 - t * 500
            pts.append((sx, sy))
        for k in range(len(pts) - 1):
            alpha = int(max(4, 34 * (1.0 - k / len(pts))))
            draw.line([pts[k], pts[k + 1]], fill=(224, 186, 128, alpha), width=14 - k // 3)

    # Silhouetted Art Deco golden sunburst halo rays behind subject
    cx_h, cy_h = 512, 410
    for i in range(24):
        a = (i / 24) * math.tau
        r1 = 150
        r2 = 340 if i % 2 == 0 else 255
        draw.line(
            (cx_h + r1 * math.cos(a), cy_h + r1 * math.sin(a), cx_h + r2 * math.cos(a), cy_h + r2 * math.sin(a)),
            fill=(196, 148, 66, 26),
            width=3,
        )

    # 1. Cut-Crystal Bourbon Decanter (left-center, chiaroscuro amber glow + rim light)
    dec_poly = [
        (305, 725), (445, 725), (455, 690), (452, 475),
        (415, 435), (402, 355), (412, 342), (338, 342),
        (348, 355), (335, 435), (298, 475), (295, 690),
    ]
    draw.polygon(dec_poly, fill=(28, 12, 7, 255), outline=(176, 118, 42, 220))
    # Glowing amber whiskey interior inside decanter
    draw.polygon([(314, 712), (436, 712), (440, 535), (310, 535)], fill=(158, 64, 14, 215))
    draw.polygon([(334, 704), (402, 704), (406, 548), (330, 548)], fill=(214, 118, 28, 130))
    # Faceted crystal diamond stopper
    draw.polygon([(375, 268), (418, 310), (396, 344), (354, 344), (332, 310)], fill=(182, 146, 86, 210), outline=(246, 224, 168, 230))
    # Crisp vertical specular highlight on glass shoulder
    draw.line([(316, 488), (314, 696)], fill=(248, 218, 148, 160), width=6)
    draw.line([(435, 485), (436, 695)], fill=(198, 128, 44, 110), width=4)

    # 2. Cut-Crystal Whiskey Tumbler (front-right of decanter)
    draw.polygon([(492, 745), (596, 745), (608, 618), (480, 618)], fill=(30, 14, 8, 240), outline=(218, 174, 96, 220))
    draw.polygon([(498, 734), (590, 734), (596, 668), (492, 668)], fill=(188, 86, 18, 220))
    draw.ellipse((480, 608, 608, 630), outline=(240, 206, 132, 210), width=3)
    draw.line([(498, 632), (506, 730)], fill=(252, 230, 176, 170), width=5)

    # 3. Fanned Vintage Poker Hand (Ace of Spades + Ace of Hearts resting on table)
    def draw_card(cx, cy, ang_deg, suit_col, rank, is_spade):
        cw, ch = 128, 184
        card = Image.new("RGBA", (cw + 20, ch + 20), (0, 0, 0, 0))
        cd = ImageDraw.Draw(card)
        cd.rounded_rectangle((10, 10, cw + 10, ch + 10), radius=10, fill=(224, 202, 162, 255), outline=(66, 42, 20, 255), width=4)
        cd.rounded_rectangle((18, 18, cw + 2, ch + 2), radius=6, outline=(172, 134, 62, 220), width=2)
        f_rk = _load_serif_font(34, bold=True)
        cd.text((24, 22), rank, fill=suit_col, font=f_rk)
        # Center pip
        px, py = cw // 2 + 10, ch // 2 + 12
        if is_spade:
            cd.polygon([(px, py - 34), (px + 28, py + 6), (px, py + 24), (px - 28, py + 6)], fill=suit_col)
            cd.polygon([(px, py + 12), (px + 14, py + 38), (px - 14, py + 38)], fill=suit_col)
        else:
            cd.ellipse((px - 26, py - 24, px + 2, py + 4), fill=suit_col)
            cd.ellipse((px - 2, py - 24, px + 26, py + 4), fill=suit_col)
            cd.polygon([(px - 25, py - 4), (px + 25, py - 4), (px, py + 32)], fill=suit_col)
        rot = card.rotate(ang_deg, expand=True, resample=Image.BICUBIC)
        img.paste(rot, (int(cx - rot.width / 2), int(cy - rot.height / 2)), rot)

    draw_card(242, 742, 16, (152, 24, 24, 255), "A", False)
    draw_card(312, 756, -8, (24, 18, 16, 255), "A", True)

    # 4. Classic Snub-Nose Revolver Silhouette resting right-foreground
    rev_pts = [
        (638, 706), (788, 696), (792, 718), (740, 722),
        (734, 748), (682, 752), (656, 804), (620, 796),
        (638, 744), (626, 722),
    ]
    draw.polygon(rev_pts, fill=(22, 20, 22, 255), outline=(186, 152, 88, 180))
    # Fluted brass/steel cylinder highlight
    draw.rounded_rectangle((666, 704, 718, 742), radius=5, fill=(46, 44, 48, 255), outline=(218, 182, 112, 210), width=2)
    draw.line([(722, 702), (786, 698)], fill=(235, 210, 156, 190), width=3)

    # 5. Art Deco Gilded Inner Border & Title Cartouche (1920s Speakeasy Poster Feel)
    gold = (198, 154, 68, 190)
    gold_dim = (138, 98, 38, 150)
    draw.rectangle((42, 42, w - 42, h - 42), outline=gold, width=4)
    draw.rectangle((56, 56, w - 56, h - 56), outline=gold_dim, width=2)
    # Corner stepped Art Deco chevrons
    for sx, sy in [(42, 42), (w - 42, 42), (42, h - 42), (w - 42, h - 42)]:
        dx_s = 1 if sx < w // 2 else -1
        dy_s = 1 if sy < h // 2 else -1
        draw.line([(sx, sy + dy_s * 54), (sx + dx_s * 54, sy + dy_s * 54), (sx + dx_s * 54, sy)], fill=gold, width=3)

    f_hdr = _load_serif_font(42, bold=True)
    f_sub = _load_serif_font(22, bold=False)
    for txt, fnt, yy_t, col in [
        ("LE SALON NOIR", f_hdr, 128, (226, 184, 102, 215)),
        ("CROOK'S SPEAKEASY · MCMXXIV", f_sub, 922, (198, 154, 74, 195)),
    ]:
        bb = draw.textbbox((0, 0), txt, font=fnt)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        draw.text((w / 2 - tw / 2, yy_t - th / 2), txt, fill=col, font=fnt)

    # Oil painting varnish crackle & painterly softness
    img = img.filter(ImageFilter.GaussianBlur(radius=0.6))

    # Canvas weave + subtle impasto normal map (512px)
    c_sz = 512
    cyy, cxx = np.mgrid[0:c_sz, 0:c_sz].astype(np.float32)
    weave = 0.5 + 0.25 * np.sin(cxx * 1.45) * np.sin(cyy * 1.45)
    brush_n = _fbm_tileable(c_sz, c_sz, 192490, octaves=((12, 0.5), (32, 0.5)))
    lum = np.array(img.convert("L").resize((c_sz, c_sz), Image.BILINEAR), dtype=np.float32) / 255.0
    h_paint = np.clip(weave * 0.45 + brush_n * 0.30 + lum * 0.25, 0.0, 1.0)
    nrm_img = Image.fromarray(_height_to_normal_rgb(h_paint, strength=1.8), "RGB")

    return {
        "albedo": _save_and_load_image(img, "noir_painting_alb", tmp_dir, True),
        "normal": _save_and_load_image(nrm_img, "noir_painting_nrm", tmp_dir, False),
    }


# ---------------------------------------------------------------------------
# PBR Material Factory (with Packed Albedo + Normal + Roughness)
# ---------------------------------------------------------------------------

def make_pbr_mat(
    name: str,
    color=(0.5, 0.5, 0.5),
    roughness: float = 0.5,
    metallic: float = 0.0,
    albedo_img=None,
    normal_img=None,
    normal_strength: float = 0.85,
    rough_img=None,
    coat_weight: float = 0.0,
    coat_roughness: float = 0.18,
    alpha: float = 1.0,
    emission_color=None,
    emission_strength: float = 0.0,
    ior: float = 1.45,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    if albedo_img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = albedo_img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)

    bsdf.inputs["Metallic"].default_value = metallic

    if rough_img is not None:
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = rough_img
        nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = roughness

    if normal_img is not None:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = normal_img
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if "IOR" in bsdf.inputs:
        bsdf.inputs["IOR"].default_value = ior
    if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission_color[0], emission_color[1], emission_color[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_materials(tmp_dir: str) -> dict:
    mahog = gen_wood_pbr_set(tmp_dir, "env_mahogany", light_rgb=(92, 36, 19), dark_rgb=(38, 13, 7), rough_range=(0.28, 0.48), seed=1924, normal_strength=1.5)
    dark_oak = gen_wood_pbr_set(tmp_dir, "env_dark_oak", light_rgb=(56, 28, 15), dark_rgb=(20, 9, 5), rough_range=(0.50, 0.78), seed=1925, normal_strength=2.2)
    brick = gen_brick_pbr_set(tmp_dir)
    brass = gen_brass_pbr_set(tmp_dir)
    mirror = gen_smoked_mirror_pbr(tmp_dir)
    barrel = gen_barrel_stave_pbr(tmp_dir)
    barrel_head = gen_barrel_head_tex(tmp_dir)
    painting = gen_noir_painting_pbr(tmp_dir)

    return {
        "mahogany": make_pbr_mat(
            "AgedMahogany",
            metallic=0.02,
            albedo_img=mahog["albedo"],
            normal_img=mahog["normal"],
            normal_strength=0.65,
            rough_img=mahog["roughness"],
            coat_weight=0.28,
            coat_roughness=0.18,
        ),
        "dark_mahogany": make_pbr_mat(
            "DeepMahoganyTrim",
            metallic=0.02,
            albedo_img=dark_oak["albedo"],
            normal_img=dark_oak["normal"],
            normal_strength=0.65,
            rough_img=mahog["roughness"],
            coat_weight=0.20,
            coat_roughness=0.24,
        ),
        "rustic_oak": make_pbr_mat(
            "RusticCeilingOak",
            metallic=0.01,
            albedo_img=dark_oak["albedo"],
            normal_img=dark_oak["normal"],
            normal_strength=0.95,
            rough_img=dark_oak["roughness"],
        ),
        "brick": make_pbr_mat(
            "SpeakeasyBrick",
            metallic=0.0,
            albedo_img=brick["albedo"],
            normal_img=brick["normal"],
            normal_strength=1.25,
            rough_img=brick["roughness"],
        ),
        "brass": make_pbr_mat(
            "BrushedAntiqueBrass",
            metallic=0.92,
            albedo_img=brass["albedo"],
            normal_img=brass["normal"],
            normal_strength=0.55,
            rough_img=brass["roughness"],
        ),
        "gilded_gold": make_pbr_mat(
            "AntiqueGildedGold",
            color=(0.84, 0.62, 0.21),
            roughness=0.26,
            metallic=0.90,
            normal_img=brass["normal"],
            normal_strength=0.45,
        ),
        "dark_bronze": make_pbr_mat(
            "AgedDarkBronze",
            color=(0.30, 0.21, 0.09),
            roughness=0.42,
            metallic=0.86,
        ),
        "wrought_iron": make_pbr_mat(
            "WroughtIronStrap",
            color=(0.042, 0.040, 0.042),
            roughness=0.56,
            metallic=0.78,
            normal_img=brass["normal"],
            normal_strength=0.55,
        ),
        "silver_steel": make_pbr_mat(
            "PolishedChromeShaker",
            color=(0.78, 0.80, 0.82),
            roughness=0.14,
            metallic=0.96,
        ),
        "smoked_mirror": make_pbr_mat(
            "SmokedVintageMirror",
            metallic=0.92,
            albedo_img=mirror["albedo"],
            rough_img=mirror["roughness"],
            coat_weight=0.55,
            coat_roughness=0.05,
        ),
        "crystal_glass": make_pbr_mat(
            "CrystalBarGlass",
            color=(0.76, 0.86, 0.92),
            roughness=0.05,
            metallic=0.12,
            alpha=0.26,
            coat_weight=0.0,
            ior=1.52,
        ),
        "bourbon_amber": make_pbr_mat(
            "DecanterBourbon",
            color=(0.56, 0.18, 0.015),
            roughness=0.08,
            metallic=0.02,
            alpha=0.92,
            emission_color=(0.64, 0.22, 0.02),
            emission_strength=0.35,
        ),
        "ivory_key": make_pbr_mat(
            "RegisterIvoryKey",
            color=(0.90, 0.85, 0.72),
            roughness=0.35,
            metallic=0.02,
        ),
        "shelf_warm_glow": make_pbr_mat(
            "ShelfAccentGlow",
            color=(1.0, 0.76, 0.38),
            roughness=0.30,
            emission_color=(1.0, 0.68, 0.28),
            emission_strength=2.2,
        ),
        "noir_painting": make_pbr_mat(
            "NoirOilPainting",
            roughness=0.38,
            metallic=0.02,
            albedo_img=painting["albedo"],
            normal_img=painting["normal"],
            normal_strength=0.45,
            coat_weight=0.18,
            coat_roughness=0.28,
        ),
        "barrel_oak": make_pbr_mat(
            "WeatheredBarrelOak",
            metallic=0.01,
            albedo_img=barrel["albedo"],
            normal_img=barrel["normal"],
            normal_strength=1.10,
            rough_img=barrel["roughness"],
        ),
        "barrel_head": make_pbr_mat(
            "BarrelHeadStenciled",
            roughness=0.76,
            metallic=0.01,
            albedo_img=barrel_head,
            normal_img=dark_oak["normal"],
            normal_strength=0.75,
        ),
    }


# ---------------------------------------------------------------------------
# ASSET 1: back_bar_cabinet.glb
# Origin (0,0,0) = world (0, 0, -2.72) front bar center; extends to local Z = -1.00m
# ---------------------------------------------------------------------------

def _add_antique_cash_register(bm_brass, bm_wood, bm_ivory, bm_glass, origin_gltf, yaw_rad=0.22):
    """Sculpted 1920s National-style ornate brass cash register on left bar end."""
    ox, oy, oz = origin_gltf
    cy, sy = math.cos(yaw_rad), math.sin(yaw_rad)

    def loc(lx, ly, lz):
        rx = lx * cy + lz * sy
        rz = -lx * sy + lz * cy
        return (ox + rx, oy + ly, oz + rz)

    rot = (0.0, yaw_rad, 0.0)

    # Heavy mahogany cash drawer base (y = 0..0.11m)
    bm_add_box(bm_wood, (0.44, 0.095, 0.36), loc(0.0, 0.048, 0.0), rot, bevel=0.008)
    bm_add_box(bm_brass, (0.46, 0.022, 0.38), loc(0.0, 0.011, 0.0), rot, bevel=0.004)
    # Drawer face & curved brass handle pull
    bm_add_box(bm_brass, (0.38, 0.068, 0.016), loc(0.0, 0.052, 0.184), rot, bevel=0.003)
    bm_add_cylinder(bm_brass, 0.011, 0.011, 0.075, loc(0.0, 0.052, 0.204), (0.0, yaw_rad, math.pi / 2), segments=12)

    # Main ornate brass body chassis (stepped back housing + sloped key bed)
    bm_add_box(bm_brass, (0.40, 0.16, 0.24), loc(0.0, 0.175, -0.04), rot, bevel=0.010)
    bm_add_box(bm_brass, (0.39, 0.11, 0.16), loc(0.0, 0.145, 0.09), rot, bevel=0.008)
    # Curved embossed upper canopy hood
    bm_add_box(bm_brass, (0.42, 0.135, 0.175), loc(0.0, 0.315, -0.055), rot, bevel=0.014, bevel_segs=3)
    bm_add_box(bm_brass, (0.445, 0.028, 0.198), loc(0.0, 0.388, -0.055), rot, bevel=0.006)
    # Decorative side scroll finials
    for sx in (-0.215, 0.215):
        bm_add_sphere(bm_brass, 0.018, loc(sx, 0.395, -0.055), (0.8, 1.2, 0.8), segs=12, rings=8)

    # Dark recessed display bay + glass window + 3 raised price flags inside!
    bm_add_box(bm_wood, (0.34, 0.092, 0.024), loc(0.0, 0.315, 0.008), rot)
    bm_add_box(bm_glass, (0.33, 0.088, 0.008), loc(0.0, 0.315, 0.038), rot)
    bm_add_box(bm_ivory, (0.075, 0.055, 0.006), loc(-0.085, 0.315, 0.024), rot)
    bm_add_box(bm_ivory, (0.075, 0.062, 0.006), loc(0.0, 0.322, 0.024), rot)
    bm_add_box(bm_ivory, (0.075, 0.048, 0.006), loc(0.085, 0.308, 0.024), rot)

    # 3 tiered rows x 6 round vintage price keys on sloped front
    for r_idx in range(3):
        ky = 0.185 + r_idx * 0.026
        kz = 0.145 - r_idx * 0.042
        for k_idx in range(6):
            kx = -0.135 + k_idx * 0.054
            bm_add_cylinder(bm_brass, 0.005, 0.005, 0.024, loc(kx, ky - 0.010, kz), rot, segments=6)
            bm_add_cylinder(bm_ivory, 0.014, 0.014, 0.008, loc(kx, ky + 0.004, kz), rot, segments=10)

    # Right-side hand crank lever & turned wooden handle
    bm_add_cylinder(bm_brass, 0.022, 0.022, 0.026, loc(0.212, 0.21, -0.04), (0.0, yaw_rad, math.pi / 2), segments=14)
    bm_add_box(bm_brass, (0.016, 0.115, 0.020), loc(0.228, 0.258, -0.02), (0.32, yaw_rad, 0.0), bevel=0.003)
    bm_add_cylinder(bm_wood, 0.012, 0.015, 0.068, loc(0.264, 0.305, 0.00), (0.0, yaw_rad, math.pi / 2), segments=12)


def _add_cocktail_station(bm_steel, bm_brass, bm_wood, bm_glass, origin_gltf):
    """Cobbler cocktail shaker + 2 vintage coupe glasses + coaster stack + jigger."""
    ox, oy, oz = origin_gltf

    # 1. Three-piece stainless steel Cobbler cocktail shaker
    shaker_prof = [
        (0.032, 0.000), (0.035, 0.008), (0.046, 0.150), (0.047, 0.160),
        (0.044, 0.168), (0.038, 0.200), (0.024, 0.216), (0.024, 0.242),
        (0.021, 0.248),
    ]
    bm_add_lathe(bm_steel, shaker_prof, segments=28, center_gltf=(ox - 0.07, oy, oz - 0.02))
    # Brass collar ring around shaker shoulder
    bm_add_lathe(bm_brass, [(0.0465, 0.154), (0.0485, 0.158), (0.0485, 0.165), (0.0460, 0.168)], segments=28, center_gltf=(ox - 0.07, oy, oz - 0.02), cap_bottom=False, cap_top=False)

    # 2. Two elegant stemmed coupe glasses
    coupe_prof = [
        (0.036, 0.000), (0.037, 0.004), (0.012, 0.012), (0.005, 0.022),
        (0.0045, 0.082), (0.009, 0.095), (0.032, 0.106), (0.050, 0.128),
        (0.052, 0.145), (0.049, 0.146), (0.046, 0.128), (0.026, 0.110),
        (0.005, 0.104),
    ]
    bm_add_lathe(bm_glass, coupe_prof, segments=24, center_gltf=(ox + 0.06, oy, oz + 0.03), cap_top=False)
    bm_add_lathe(bm_glass, coupe_prof, segments=24, center_gltf=(ox + 0.16, oy, oz - 0.04), cap_top=False)

    # 3. Neat stack of 5 round mahogany & brass coasters
    for ci in range(5):
        cy = oy + 0.004 + ci * 0.0085
        jx = (ci % 2 - 0.5) * 0.004
        jz = ((ci + 1) % 3 - 1) * 0.003
        bm_add_cylinder(bm_wood, 0.046, 0.046, 0.007, (ox - 0.19 + jx, cy, oz + 0.06 + jz), segments=20, bevel_caps=0.001)
        bm_add_cylinder(bm_brass, 0.0475, 0.0475, 0.003, (ox - 0.19 + jx, cy, oz + 0.06 + jz), segments=20)

    # 4. Double-sided antique brass jigger measure
    jigger_prof = [
        (0.020, 0.000), (0.018, 0.032), (0.008, 0.042), (0.022, 0.078), (0.024, 0.082),
    ]
    bm_add_lathe(bm_brass, jigger_prof, segments=20, center_gltf=(ox + 0.01, oy, oz - 0.10))


def _add_decanter_tray_set(bm_brass, bm_glass, bm_bourbon, origin_gltf):
    """Right-side bar hero prop: scalloped brass tray + cut-crystal bourbon decanter + 2 tumblers + bell."""
    ox, oy, oz = origin_gltf

    # Round lipped antique brass serving tray
    tray_prof = [
        (0.001, 0.000), (0.165, 0.000), (0.178, 0.006), (0.184, 0.022),
        (0.178, 0.024), (0.168, 0.010), (0.001, 0.008),
    ]
    bm_add_lathe(bm_brass, tray_prof, segments=36, center_gltf=(ox, oy, oz))

    # Cut-crystal bourbon decanter (8-sided faceted body + crystal stopper)
    dec_prof = [
        (0.056, 0.008), (0.060, 0.018), (0.062, 0.135), (0.054, 0.158),
        (0.026, 0.184), (0.022, 0.228), (0.028, 0.238), (0.022, 0.244),
    ]
    bm_add_lathe(bm_glass, dec_prof, segments=8, center_gltf=(ox - 0.04, oy, oz - 0.02))
    # Stopper
    stop_prof = [
        (0.016, 0.238), (0.014, 0.252), (0.032, 0.272), (0.026, 0.295), (0.002, 0.302),
    ]
    bm_add_lathe(bm_glass, stop_prof, segments=8, center_gltf=(ox - 0.04, oy, oz - 0.02))
    # Glowing amber bourbon inside decanter
    bm_add_lathe(bm_bourbon, [(0.052, 0.018), (0.055, 0.115), (0.001, 0.115)], segments=8, center_gltf=(ox - 0.04, oy, oz - 0.02))

    # 2 lowball crystal tumblers on tray
    for tx, tz in [(0.075, 0.035), (0.068, -0.065)]:
        bm_add_lathe(
            bm_glass,
            [(0.032, 0.008), (0.035, 0.088), (0.031, 0.088), (0.028, 0.022), (0.001, 0.022)],
            segments=16,
            center_gltf=(ox + tx, oy, oz + tz),
            cap_top=False,
        )
        bm_add_lathe(bm_bourbon, [(0.027, 0.023), (0.029, 0.052), (0.001, 0.052)], segments=16, center_gltf=(ox + tx, oy, oz + tz))

    # Small brass tavern service bell beside tray
    bell_prof = [
        (0.044, 0.000), (0.046, 0.008), (0.042, 0.018), (0.038, 0.036),
        (0.022, 0.050), (0.006, 0.054), (0.006, 0.064), (0.012, 0.067), (0.002, 0.070),
    ]
    bm_add_lathe(bm_brass, bell_prof, segments=20, center_gltf=(ox - 0.26, oy, oz + 0.08))


def _add_brass_tap_tower(bm_brass, bm_wood, bm_bronze, origin_gltf):
    """Vintage 1920s twin-pull speakeasy draft tap tower with mahogany handles & brass drip tray."""
    ox, oy, oz = origin_gltf
    # Perforated antique brass bar drip tray flush on counter
    bm_add_box(bm_brass, (0.28, 0.016, 0.14), (ox, oy + 0.008, oz + 0.065), bevel=0.003)
    bm_add_box(bm_bronze, (0.25, 0.006, 0.115), (ox, oy + 0.017, oz + 0.065))
    # Fluted cast-brass pedestal column
    tower_prof = [
        (0.068, 0.000), (0.072, 0.012), (0.056, 0.026), (0.044, 0.055),
        (0.036, 0.165), (0.046, 0.195), (0.048, 0.245), (0.040, 0.270),
        (0.028, 0.282), (0.004, 0.292),
    ]
    bm_add_lathe(bm_brass, tower_prof, segments=20, center_gltf=(ox, oy, oz - 0.02))
    # Horizontal T-manifold crossbar
    bm_add_cylinder(bm_brass, 0.028, 0.028, 0.20, (ox, oy + 0.225, oz - 0.02), (0.0, 0.0, math.pi / 2), segments=16, bevel_caps=0.004)
    # 2 Faucet spouts + turned mahogany tap pull handles
    for sx in (-0.062, 0.062):
        # Brass faucet body + downturned spout
        bm_add_cylinder(bm_brass, 0.014, 0.012, 0.070, (ox + sx, oy + 0.225, oz + 0.025), (math.pi / 2, 0, 0), segments=12)
        bm_add_tube(bm_brass, [(ox + sx, oy + 0.225, oz + 0.055), (ox + sx, oy + 0.210, oz + 0.072), (ox + sx, oy + 0.175, oz + 0.075)], radii=0.009, segments=10)
        # Tilted turned mahogany & brass pull lever handle
        bm_add_cylinder(bm_brass, 0.006, 0.006, 0.040, (ox + sx, oy + 0.255, oz + 0.045), (-0.18, 0, 0), segments=10)
        bm_add_cylinder(bm_wood, 0.010, 0.015, 0.105, (ox + sx, oy + 0.318, oz + 0.056), (-0.18, 0, 0), segments=14, bevel_caps=0.003)
        bm_add_sphere(bm_brass, 0.013, (ox + sx, oy + 0.372, oz + 0.066), segs=10, rings=8)


def build_back_bar_cabinet(mats: dict) -> list:
    """
    Hero Back Bar Counter + Back Liquor Credenza + Arched Smoked Mirror + Bar-Top Props.
    Origin (0, 0, 0) corresponds to world (0, 0, -2.72).
    """
    objs = []
    bm_mahog_h = bmesh.new()   # Horizontal grain mahogany (bartops, rails, shelves)
    bm_mahog_v = bmesh.new()   # Vertical grain mahogany (pilasters, panels, stiles)
    bm_dark_w = bmesh.new()    # Dark espresso plinths, corbels, recessed backs
    bm_brass = bmesh.new()     # Foot rail, shelf gallery rails, capitals, cash register
    bm_bronze = bmesh.new()    # Hardware pulls, bolts, brackets
    bm_mirror = bmesh.new()    # Smoked vintage arched mirror glass
    bm_glass = bmesh.new()     # Hanging wineglasses, coupes, decanter, register glass
    bm_steel = bmesh.new()     # Cocktail shaker
    bm_bourbon = bmesh.new()   # Decanter amber liquid
    bm_ivory = bmesh.new()     # Cash register keys & flags
    bm_glow = bmesh.new()      # Subtle warm shelf under-light accent strips

    # ------------------------------------------------------------------
    # PART A: FRONT SERVING BAR COUNTER (width 5.80m, depth 0.68m, top Y = 1.04m)
    # Centered at local Z = 0.0 (patron front at Z = +0.34, bartender rear at Z = -0.30)
    # ------------------------------------------------------------------
    bar_w = 5.80
    bar_d = 0.62
    # Recessed dark toe-kick plinth (Y = 0.0 .. 0.11m) + riveted antique brass kickplate!
    bm_add_box(bm_dark_w, (bar_w - 0.08, 0.11, bar_d - 0.08), (0.0, 0.055, -0.01), bevel=0.004)
    bm_add_box(bm_brass, (bar_w - 0.10, 0.088, 0.008), (0.0, 0.050, 0.264), bevel=0.002)
    for ri in range(21):
        rx = -2.65 + ri * 0.265
        bm_add_sphere(bm_brass, 0.0055, (rx, 0.082, 0.269), (1.0, 1.0, 0.45), segs=8, rings=5)
    # Stepped base skirt molding around plinth
    bm_add_box(bm_mahog_h, (bar_w + 0.02, 0.055, bar_d + 0.04), (0.0, 0.125, 0.01), bevel=0.006)

    # Main solid mahogany counter carcass (Y = 0.14 .. 0.985m, Z in [-0.30, +0.31])
    bm_add_box(bm_mahog_v, (bar_w - 0.04, 0.845, 0.56), (0.0, 0.562, 0.01), bevel=0.005)
    # Rear bartender recessed under-counter shelf (Z = -0.30..-0.12, Y = 0.48)
    bm_add_box(bm_dark_w, (bar_w - 0.24, 0.032, 0.24), (0.0, 0.50, -0.18), bevel=0.004)
    bm_add_box(bm_dark_w, (bar_w - 0.24, 0.032, 0.24), (0.0, 0.18, -0.18), bevel=0.004)

    # 5 Recessed Mitered Raised Panels on front face (+Z = +0.29) + 6 Fluted Pilasters
    pilaster_xs = [-2.82, -1.69, -0.56, 0.56, 1.69, 2.82]
    for px in pilaster_xs:
        bm_add_fluted_pilaster(
            bm_mahog_v, bm_brass, cx=px, y_bot=0.14, y_top=0.96, z_back=0.285,
            width=0.14, depth=0.075, flutes=3, with_brass_ring=True,
        )
        # Carved wooden corbel bracket supporting overhanging bar lip right above each pilaster
        bm_add_box(bm_dark_w, (0.085, 0.11, 0.095), (px, 0.915, 0.345), bevel=0.012, bevel_segs=2)

    for i in range(5):
        cx = 0.5 * (pilaster_xs[i] + pilaster_xs[i + 1])
        pw = (pilaster_xs[i + 1] - pilaster_xs[i]) - 0.19
        bm_add_recessed_panel(bm_mahog_v, bm_brass, cx=cx, cy=0.555, z_front=0.29, w=pw, h=0.72, frame_w=0.055, depth=0.028, add_corner_pins=True)

    # Side end return panels (X = ±2.88)
    for sx in (-1.0, 1.0):
        bm_add_box(bm_mahog_v, (0.032, 0.68, 0.46), (sx * 2.885, 0.56, 0.01), bevel=0.008)
        bm_add_box(bm_dark_w, (0.024, 0.52, 0.32), (sx * 2.898, 0.56, 0.01), bevel=0.006)

    # Thick Overhanging Bullnose Mahogany Bartop (EXACT top at Y = 1.040m!)
    # Lower stepped cove frieze under bartop (Y = 0.955..0.990) + carved dentil frieze blocks!
    bm_add_box(bm_mahog_h, (bar_w + 0.10, 0.038, 0.69), (0.0, 0.972, 0.025), bevel=0.006)
    for di in range(36):
        dx = -2.80 + di * 0.160
        bm_add_box(bm_dark_w, (0.052, 0.028, 0.026), (dx, 0.960, 0.365), bevel=0.003)
    # Main thick bartop slab (Y = 0.988..1.040, depth 0.72m: Z in [-0.32, +0.40])
    bm_add_box(bm_mahog_h, (bar_w + 0.16, 0.052, 0.72), (0.0, 1.014, 0.04), bevel=0.014, bevel_segs=3)
    # Recessed brass inlay trim rail along front bullnose edge!
    bm_add_box(bm_brass, (bar_w + 0.175, 0.016, 0.018), (0.0, 1.014, 0.400), bevel=0.004)
    # Brass end edge trim strips
    for sx in (-1.0, 1.0):
        bm_add_box(bm_brass, (0.018, 0.016, 0.72), (sx * (bar_w * 0.5 + 0.082), 1.014, 0.04), bevel=0.003)

    # Polished Antique Brass Foot Rail (Y = 0.215m, Z = +0.47m) + 6 Curved Brackets
    rail_y, rail_z = 0.215, 0.475
    bm_add_cylinder(bm_brass, 0.023, 0.023, bar_w + 0.08, (0.0, rail_y, rail_z), (0.0, 0.0, math.pi / 2), segments=20)
    # Turned ball end caps
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_brass, 0.030, (sx * (bar_w * 0.5 + 0.045), rail_y, rail_z), segs=14, rings=10)
    for bx in pilaster_xs:
        # Curved L-bracket from plinth (Z=+0.30, Y=0.14) down to floor flange & up to foot rail
        pts_arm = [
            (bx, 0.14, 0.28),
            (bx, 0.15, 0.36),
            (bx, 0.18, 0.43),
            (bx, rail_y, rail_z),
        ]
        bm_add_tube(bm_brass, pts_arm, radii=0.013, segments=10)
        # Floor support post + domed floor flange at Y = 0.0
        bm_add_cylinder(bm_brass, 0.013, 0.013, rail_y, (bx, rail_y * 0.5, rail_z), segments=12)
        bm_add_cylinder(bm_brass, 0.042, 0.028, 0.018, (bx, 0.009, rail_z), segments=16, bevel_caps=0.003)
        # Ring collar around rail
        bm_add_cylinder(bm_brass, 0.029, 0.029, 0.036, (bx, rail_y, rail_z), (0.0, 0.0, math.pi / 2), segments=16)

    # ------------------------------------------------------------------
    # PART B: BACK LIQUOR CREDENZA & ARCHED DISPLAY SHELVING
    # Positioned at local Z = -1.00 .. -0.66m (world Z = -3.72 .. -3.38m)
    # Keeps walkway Z in [-0.32, -0.74] clean for Landlord Owl at local (0.58, 0.14, -0.40)!
    # Keeps X in [-1.25, +1.25], Y > 2.22 open for CROOK'S BAR neon sign!
    # Keeps (±2.48, 2.28, -0.96) clear for wall sconces!
    # ------------------------------------------------------------------
    cred_w = 5.60
    # Lower sideboard cabinet body (Y = 0.0..1.02m, Z = -1.00..-0.74m)
    bm_add_box(bm_dark_w, (cred_w, 0.10, 0.25), (0.0, 0.05, -0.875), bevel=0.004)
    bm_add_box(bm_mahog_v, (cred_w, 0.92, 0.25), (0.0, 0.56, -0.875), bevel=0.005)
    # Sideboard beveled mahogany counter ledge (Y = 1.02..1.06m, Z = -1.00..-0.71m)
    bm_add_box(bm_mahog_h, (cred_w + 0.08, 0.045, 0.30), (0.0, 1.04, -0.855), bevel=0.008)

    # 6 Lower cabinet doors on sideboard front face (Z = -0.75) with brass drop pulls
    door_w = (cred_w - 0.36) / 6.0
    for di in range(6):
        dx = -cred_w * 0.5 + 0.18 + (di + 0.5) * door_w
        bm_add_recessed_panel(bm_mahog_v, None, cx=dx, cy=0.56, z_front=-0.75, w=door_w - 0.06, h=0.74, frame_w=0.042, depth=0.020)
        # Brass knob pull
        bm_add_sphere(bm_brass, 0.014, (dx + (0.24 if di % 2 == 0 else -0.24), 0.62, -0.718), segs=10, rings=8)
        bm_add_cylinder(bm_bronze, 0.018, 0.018, 0.008, (dx + (0.24 if di % 2 == 0 else -0.24), 0.62, -0.730), (math.pi / 2, 0, 0), segments=12)

    # Back paneled mahogany wainscot backboard behind shelves (Y = 1.06..2.14m, Z = -1.00..-0.97m)
    bm_add_box(bm_dark_w, (cred_w - 0.08, 1.10, 0.032), (0.0, 1.61, -0.984), bevel=0.004)

    # 4 Vertical fluted credenza pilasters framing the mirror & shelf wings (Y = 1.06..2.18m)
    # Placed at X = ±0.92 and X = ±2.72 (well clear of sconces at X = ±2.48, Y = 2.28!)
    for px in (-2.72, -0.92, 0.92, 2.72):
        bm_add_fluted_pilaster(
            bm_mahog_v, bm_brass, cx=px, y_bot=1.06, y_top=2.16, z_back=-0.98,
            width=0.125, depth=0.095, flutes=3, with_brass_ring=True,
        )
        # Antique brass finial orb atop each credenza pilaster
        bm_add_sphere(bm_brass, 0.036, (px, 2.195, -0.93), (1.0, 1.15, 1.0), segs=14, rings=10)

    # Center VICTORIAN ARCHED SMOKED-GLASS BACK MIRROR (X in [-0.88..+0.88], Y in [1.06..2.18])
    # Rectangular base + graceful elliptical arch top (apex Y = 2.18, safely below neon sign Y = 2.205!)
    mirror_z = -0.945
    arch_segs = 28
    # Build arched smoked-glass mirror face
    v_center = bm_mirror.verts.new(to_bl(0.0, 1.56, mirror_z))
    uv_m = bm_mirror.loops.layers.uv.verify()
    ring_pts_m = [(-0.78, 1.12), (0.78, 1.12)]
    for i in range(arch_segs + 1):
        ang = (i / arch_segs) * math.pi  # 0 (right) -> pi (left)
        ax = 0.78 * math.cos(ang)
        ay = 1.72 + 0.36 * math.sin(ang)
        ring_pts_m.append((ax, ay))
    m_verts = [bm_mirror.verts.new(to_bl(x, y, mirror_z)) for x, y in ring_pts_m]
    for i in range(len(m_verts)):
        ni = (i + 1) % len(m_verts)
        try:
            f = bm_mirror.faces.new((v_center, m_verts[i], m_verts[ni]))
            for lp in f.loops:
                # Map X in [-0.78, +0.78] -> U in [0, 1], Y in [1.12, 2.08] -> V in [0, 1]
                co = lp.vert.co
                u = (co.x + 0.78) / 1.56
                v = (co.z - 1.12) / 0.96
                lp[uv_m].uv = (max(0.0, min(1.0, u)), max(0.0, min(1.0, v)))
        except ValueError:
            pass

    # Carved mahogany arched mirror surround frame + inner antique brass bead trim
    # Side stiles & bottom rail of mirror frame
    bm_add_box(bm_mahog_v, (0.09, 0.66, 0.068), (-0.825, 1.42, -0.942), bevel=0.008)
    bm_add_box(bm_mahog_v, (0.09, 0.66, 0.068), (0.825, 1.42, -0.942), bevel=0.008)
    bm_add_box(bm_mahog_h, (1.74, 0.075, 0.072), (0.0, 1.095, -0.940), bevel=0.008)

    # Swept elliptical mahogany arch crown + inner brass bead arch blending smoothly into vertical stiles!
    arch_wood_pts = [(-0.825, 1.66, -0.935)]
    arch_brass_pts = [(-0.775, 1.68, -0.922)]
    for i in range(arch_segs + 1):
        ang = math.pi - (i / arch_segs) * math.pi  # left (pi) -> right (0)
        arch_wood_pts.append((0.825 * math.cos(ang), 1.72 + 0.415 * math.sin(ang), -0.935))
        arch_brass_pts.append((0.775 * math.cos(ang), 1.72 + 0.365 * math.sin(ang), -0.922))
    arch_wood_pts.append((0.825, 1.66, -0.935))
    arch_brass_pts.append((0.775, 1.68, -0.922))
    bm_add_tube(bm_mahog_h, arch_wood_pts, radii=0.048, segments=10, closed=False, cap_ends=True)
    bm_add_tube(bm_brass, arch_brass_pts, radii=0.010, segments=8, closed=False, cap_ends=True)

    # Carved keystone centerpiece at arch apex (0, 2.135, -0.915) + brass rosette & spandrel corner rosettes!
    bm_add_box(bm_mahog_v, (0.14, 0.13, 0.085), (0.0, 2.135, -0.922), bevel=0.010)
    bm_add_cylinder(bm_brass, 0.036, 0.028, 0.024, (0.0, 2.135, -0.878), (math.pi / 2, 0, 0), segments=14)
    for sx in (-0.82, 0.82):
        bm_add_cylinder(bm_brass, 0.026, 0.020, 0.018, (sx, 1.10, -0.900), (math.pi / 2, 0, 0), segments=12)
        bm_add_cylinder(bm_brass, 0.024, 0.018, 0.018, (sx * 0.93, 2.02, -0.938), (math.pi / 2, 0, 0), segments=12)
    # Decorative spandrel corner fill brackets above arch shoulders (staying below Y = 2.16)
    for sx in (-1.0, 1.0):
        bm_add_box(bm_dark_w, (0.20, 0.24, 0.042), (sx * 0.76, 1.99, -0.962), bevel=0.005)

    # Left & Right Tiered Illuminated Bottle Display Shelves
    # Exact heights: Lower shelf centered at Y = 1.54m (top 1.565m -> supports existing bottles at Y=1.57, Z=-3.50!)
    # Upper shelf centered at Y = 2.02m (top 2.045m). X span: [-2.65..-0.98] and [+0.98..+2.65].
    for side in (-1.0, 1.0):
        sx_mid = side * 1.815
        sw = 1.66
        for shelf_y, shelf_d in [(1.54, 0.33), (2.02, 0.30)]:
            sz_mid = -0.99 + shelf_d * 0.5
            sz_front = -0.99 + shelf_d
            # Molded mahogany shelf plank
            bm_add_box(bm_mahog_h, (sw, 0.048, shelf_d), (sx_mid, shelf_y, sz_mid), bevel=0.007, bevel_segs=2)
            # Subtle warm under-shelf accent strip recessed under front lip
            bm_add_box(bm_glow, (sw - 0.14, 0.008, 0.012), (sx_mid, shelf_y - 0.026, sz_front - 0.035))

            # 3 Carved dark-wood corbel brackets underneath each shelf
            for cx_off in (-0.64, 0.0, 0.64):
                cx = sx_mid + cx_off
                bm_add_box(bm_dark_w, (0.044, 0.125, shelf_d * 0.76), (cx, shelf_y - 0.085, -0.99 + shelf_d * 0.38), bevel=0.008)
                bm_add_cylinder(bm_dark_w, 0.024, 0.024, 0.044, (cx, shelf_y - 0.135, -0.99 + shelf_d * 0.52), (0, 0, math.pi / 2), segments=12)

            # Antique Brass Safety Gallery Rail along shelf front edge
            rail_y_s = shelf_y + 0.068
            rail_z_s = sz_front - 0.018
            bm_add_cylinder(bm_brass, 0.006, 0.006, sw - 0.04, (sx_mid, rail_y_s, rail_z_s), (0, 0, math.pi / 2), segments=12)
            for px_off in (-0.78, -0.39, 0.0, 0.39, 0.78):
                px = sx_mid + px_off
                bm_add_cylinder(bm_brass, 0.006, 0.005, 0.056, (px, shelf_y + 0.048, rail_z_s), segments=10)
                bm_add_sphere(bm_brass, 0.0095, (px, rail_y_s, rail_z_s), segs=10, rings=6)

        # Hanging Inverted Wineglass Rack under lower shelf (Y = 1.49m, Z = -0.82m)
        rack_y = 1.495
        for slot in range(4):
            gx = sx_mid + (slot - 1.5) * 0.16
            # Wooden rail sliders holding glass base
            bm_add_box(bm_dark_w, (0.016, 0.018, 0.24), (gx - 0.042, rack_y, -0.83), bevel=0.002)
            bm_add_box(bm_dark_w, (0.016, 0.018, 0.24), (gx + 0.042, rack_y, -0.83), bevel=0.002)
            # Inverted stemmed wineglass hanging cleanly below rail
            inv_prof = [
                (0.032, 0.000), (0.032, -0.004), (0.006, -0.012), (0.004, -0.072),
                (0.010, -0.086), (0.034, -0.112), (0.038, -0.158), (0.033, -0.185),
                (0.030, -0.185), (0.035, -0.158), (0.030, -0.114), (0.006, -0.094),
            ]
            bm_add_lathe(bm_glass, inv_prof, segments=18, center_gltf=(gx, rack_y - 0.006, -0.80), cap_top=False)

    # ------------------------------------------------------------------
    # PART C: HERO BAR-TOP PROPS (Clear of Landlord Owl at X = +0.58, clock at -0.62, oil lamp at +1.52!)
    # ------------------------------------------------------------------
    _add_antique_cash_register(bm_brass, bm_dark_w, bm_ivory, bm_glass, origin_gltf=(-2.15, 1.040, 0.02), yaw_rad=0.22)
    # Dark stitched leather bar mat under cocktail station
    bm_add_box(bm_dark_w, (0.52, 0.008, 0.26), (-1.35, 1.044, 0.04), bevel=0.003)
    bm_add_box(bm_brass, (0.53, 0.005, 0.27), (-1.35, 1.042, 0.04), bevel=0.002)
    _add_cocktail_station(bm_steel, bm_brass, bm_mahog_h, bm_glass, origin_gltf=(-1.35, 1.046, 0.05))
    # Vintage twin-handle brass draft tap tower centered on left-mid serving bar (clear of clock & owl)
    _add_brass_tap_tower(bm_brass, bm_dark_w, bm_bronze, origin_gltf=(-0.08, 1.040, 0.06))
    _add_decanter_tray_set(bm_brass, bm_glass, bm_bourbon, origin_gltf=(2.10, 1.040, 0.03))

    # Convert all BMesh layers into clean objects with proper UVs
    o_mh = create_mesh_obj("BarMahoganyHoriz", bm_mahog_h, mats["mahogany"])
    apply_box_uv(o_mh, scale_u=0.85, scale_v=0.85, swap_uv=False)
    objs.append(o_mh)

    o_mv = create_mesh_obj("BarMahoganyVert", bm_mahog_v, mats["mahogany"])
    apply_box_uv(o_mv, scale_u=0.85, scale_v=0.85, swap_uv=True)
    objs.append(o_mv)

    o_dw = create_mesh_obj("BarDarkWood", bm_dark_w, mats["dark_mahogany"])
    apply_box_uv(o_dw, scale_u=1.0, scale_v=1.0)
    objs.append(o_dw)

    o_br = create_mesh_obj("BarAntiqueBrass", bm_brass, mats["brass"])
    apply_box_uv(o_br, scale_u=2.2, scale_v=2.2)
    objs.append(o_br)

    o_bz = create_mesh_obj("BarDarkBronze", bm_bronze, mats["dark_bronze"])
    objs.append(o_bz)

    o_mir = create_mesh_obj("BarSmokedMirror", bm_mirror, mats["smoked_mirror"], smooth=False, weighted=False)
    objs.append(o_mir)

    o_gl = create_mesh_obj("BarCrystalGlass", bm_glass, mats["crystal_glass"], smooth=True, weighted=False)
    objs.append(o_gl)

    o_st = create_mesh_obj("BarShakerSteel", bm_steel, mats["silver_steel"], smooth=True, weighted=False)
    objs.append(o_st)

    o_bb = create_mesh_obj("BarDecanterBourbon", bm_bourbon, mats["bourbon_amber"], smooth=True, weighted=False)
    objs.append(o_bb)

    o_iv = create_mesh_obj("BarRegisterIvory", bm_ivory, mats["ivory_key"])
    objs.append(o_iv)

    o_gw = create_mesh_obj("BarShelfGlow", bm_glow, mats["shelf_warm_glow"], smooth=False, weighted=False)
    objs.append(o_gw)

    return objs


# ---------------------------------------------------------------------------
# ASSET 2: tavern_wall_bay.glb
# Modular 3.0m wide x 4.2m tall x 0.22m thick wall bay (origin bottom-center at Z=0, faces +Z)
# ---------------------------------------------------------------------------

def build_tavern_wall_bay(mats: dict) -> list:
    objs = []
    bm_brick = bmesh.new()
    bm_mahog_h = bmesh.new()
    bm_mahog_v = bmesh.new()
    bm_dark_w = bmesh.new()
    bm_brass = bmesh.new()

    W = 3.00
    H = 4.20

    # 1. Upper 3D Aged Brick Wall Face (Y = 1.24 .. 4.18m, Z = 0.0 .. 0.08m)
    # Build explicitly with exact seamless UV mapping (u: 0..2 across 3.0m -> 1.5m per tile!)
    bm_add_box(bm_brick, (W, H - 1.22, 0.08), (0.0, 1.22 + (H - 1.22) * 0.5, 0.04))
    o_brick = create_mesh_obj("WallBayBrick", bm_brick, mats["brick"], smooth=False, weighted=False)
    # Exact tileable brick UVs: 1.50m wide x 1.20m tall per tile -> 2.0 exact repeats across 3.0m bay!
    mesh = o_brick.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_data = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            if abs(n.x) > 0.5:
                uv_data[li].uv = (co.y / 1.50, (co.z - 1.22) / 1.20)
            else:
                uv_data[li].uv = ((co.x + 1.50) / 1.50, (co.z - 1.22) / 1.20)
    objs.append(o_brick)

    # 2. Lower Dark-Mahogany Raised-Panel Wainscoting (Y = 0.0 .. 1.25m, Z = 0.0 .. 0.11m)
    bm_add_box(bm_mahog_v, (W, 1.25, 0.105), (0.0, 0.625, 0.0525))

    # Thick stepped molded baseboard along floor (Y = 0.0 .. 0.17m, protruding to Z = 0.15m)
    base_prof = [
        (0.000, 0.080),
        (0.000, 0.152),
        (0.022, 0.152),
        (0.032, 0.144),
        (0.135, 0.144),
        (0.150, 0.130),
        (0.168, 0.115),
        (0.168, 0.080),
    ]
    bm_add_extruded_profile_x(bm_dark_w, base_prof, -W * 0.5, W * 0.5, cap_ends=True)

    # 3 Deeply Recessed Mitered Picture-Frame Wainscoting Panels (X = -0.92, 0.0, +0.92)
    for px in (-0.91, 0.0, 0.91):
        bm_add_recessed_panel(
            bm_mahog_v, bm_brass, cx=px, cy=0.695, z_front=0.105,
            w=0.80, h=0.88, frame_w=0.052, depth=0.028, add_corner_pins=True,
        )

    # Protruding Carved Chair-Rail Cap (Y = 1.19 .. 1.285m, protruding to Z = 0.17m)
    chair_prof = [
        (1.190, 0.080),
        (1.190, 0.132),
        (1.212, 0.142),
        (1.232, 0.168),
        (1.268, 0.172),
        (1.282, 0.158),
        (1.288, 0.080),
    ]
    bm_add_extruded_profile_x(bm_mahog_h, chair_prof, -W * 0.5, W * 0.5, cap_ends=True)
    # Subtle brass picture-rail trim strip along chair-rail nose + antique brass dado medallions
    bm_add_box(bm_brass, (W, 0.010, 0.008), (0.0, 1.250, 0.172), bevel=0.002)
    for mx in (-0.91, 0.0, 0.91):
        bm_add_cylinder(bm_brass, 0.020, 0.016, 0.010, (mx, 1.158, 0.114), (math.pi / 2, 0, 0), segments=12)

    # Upper dark-wood picture rail molding + brass hanging rod at Y = 3.56m
    bm_add_box(bm_dark_w, (W, 0.045, 0.042), (0.0, 3.56, 0.100), bevel=0.006)
    bm_add_cylinder(bm_brass, 0.006, 0.006, W - 0.30, (0.0, 3.525, 0.118), (0.0, 0.0, math.pi / 2), segments=10)

    # 3. Left & Right Heavy Fluted Mahogany Wood Pilasters clamped cleanly inside X in [-1.500, +1.500]!
    # Inset by 0.022m so stepped capitals/plinths terminate EXACTLY at X = ±1.499m (zero overlap when tiled at 3.0m!)
    for px in (-1.402, 1.402):
        bm_add_fluted_pilaster(
            bm_mahog_v, bm_brass, cx=px, y_bot=0.0, y_top=3.86, z_back=0.080,
            width=0.144, depth=0.105, flutes=3, with_brass_ring=True,
        )

    # 4. Thick Stepped Crown Molding Cornice + Dentil Blocks (Y = 3.84 .. 4.18m, Z up to 0.22m)
    crown_prof = [
        (3.840, 0.080),
        (3.840, 0.135),
        (3.875, 0.155),
        (3.920, 0.155),
        (3.955, 0.195),
        (4.020, 0.220),
        (4.085, 0.220),
        (4.115, 0.200),
        (4.200, 0.200),
        (4.200, 0.080),
    ]
    bm_add_extruded_profile_x(bm_mahog_h, crown_prof, -W * 0.5, W * 0.5, cap_ends=True)

    # Carved cornice dentil teeth along Y = 3.90m (24 crisp teeth across 3.0m!)
    for i in range(24):
        dx = -1.4375 + i * 0.125
        bm_add_box(bm_dark_w, (0.055, 0.052, 0.042), (dx, 3.905, 0.172), bevel=0.004)

    o_mh = create_mesh_obj("WallBayMahoganyH", bm_mahog_h, mats["mahogany"])
    apply_box_uv(o_mh, scale_u=0.75, scale_v=0.75, swap_uv=False)
    objs.append(o_mh)

    o_mv = create_mesh_obj("WallBayMahoganyV", bm_mahog_v, mats["mahogany"])
    apply_box_uv(o_mv, scale_u=0.75, scale_v=0.75, swap_uv=True)
    objs.append(o_mv)

    o_dw = create_mesh_obj("WallBayDarkWood", bm_dark_w, mats["dark_mahogany"])
    apply_box_uv(o_dw, scale_u=0.85, scale_v=0.85)
    objs.append(o_dw)

    o_br = create_mesh_obj("WallBayBrass", bm_brass, mats["brass"])
    apply_box_uv(o_br, scale_u=2.0, scale_v=2.0)
    objs.append(o_br)

    return objs


# ---------------------------------------------------------------------------
# ASSET 3: ceiling_beams.glb
# Origin (0,0,0) = world (0, 3.92, 0). Spans X in [-4.5, +4.5], Z in [-3.8, +3.6].
# Frames octagonal ceiling rose at (0, 0, -0.05) where pendant_lamp.glb hangs!
# ---------------------------------------------------------------------------

def build_ceiling_beams(mats: dict) -> list:
    objs = []
    bm_oak_x = bmesh.new()     # Transverse X beams + deck planks
    bm_oak_z = bmesh.new()     # Longitudinal Z beams
    bm_mahog = bmesh.new()     # Central octagonal carved medallion ceiling rose
    bm_iron = bmesh.new()      # Wrought-iron strap brackets & hex bolts
    bm_brass = bmesh.new()     # Central medallion brass rosette boss

    X_SPAN = 9.00   # [-4.50, +4.50]
    Z_MIN, Z_MAX = -3.80, 3.60
    Z_SPAN = Z_MAX - Z_MIN
    Z_MID = (Z_MIN + Z_MAX) * 0.5

    # 1. Dark-stained coffered wood plank ceiling deck sealing the room (Y = +0.05 .. +0.11m)
    bm_add_box(bm_oak_x, (X_SPAN, 0.06, Z_SPAN), (0.0, 0.08, Z_MID))
    # Tongue-and-groove plank soffit battens for authentic cellar pub texture overhead
    for zi in range(-11, 11):
        z_bat = zi * 0.32
        if Z_MIN + 0.18 < z_bat < Z_MAX - 0.18:
            bm_add_box(bm_oak_x, (X_SPAN - 0.12, 0.018, 0.024), (0.0, 0.046, z_bat))

    # Secondary recessed ceiling joists running along X (for subtle plank coffer rhythm)
    for zj in (-3.00, -1.46, 1.42, 2.82):
        bm_add_box(bm_oak_x, (X_SPAN - 0.10, 0.085, 0.11), (0.0, 0.015, zj), bevel=0.008)

    # 2. Heavy Rustic Dark-Oak Main Transverse Beams (along X, Y = -0.20 .. +0.05m)
    beam_zs = [-3.65, -2.18, -0.82, 0.72, 2.18, 3.48]
    for bz in beam_zs:
        bm_add_box(bm_oak_x, (X_SPAN, 0.25, 0.24), (0.0, -0.075, bz), bevel=0.014, bevel_segs=2)
        # Decorative lower chamfered molding ledge along beam bottom
        bm_add_box(bm_oak_x, (X_SPAN, 0.032, 0.27), (0.0, 0.035, bz), bevel=0.005)

    # 3. Heavy Longitudinal Coffer Beams (along Z, Y = -0.17 .. +0.05m)
    beam_xs = [-4.35, -2.55, -0.84, 0.84, 2.55, 4.35]
    for bx in beam_xs:
        bm_add_box(bm_oak_z, (0.20, 0.22, Z_SPAN), (bx, -0.060, Z_MID), bevel=0.012, bevel_segs=2)
        bm_add_box(bm_oak_z, (0.23, 0.028, Z_SPAN), (bx, 0.036, Z_MID), bevel=0.004)

    # 4. Wrought-Iron Strap Brackets & Rivet Bolts at all 16 interior beam intersections!
    for bx in (-2.55, -0.84, 0.84, 2.55):
        for bz in (-2.18, -0.82, 0.72, 2.18):
            # Bottom iron cross-plate wrapping intersection
            bm_add_box(bm_iron, (0.34, 0.016, 0.265), (bx, -0.202, bz), bevel=0.003)
            bm_add_box(bm_iron, (0.225, 0.016, 0.36), (bx, -0.178, bz), bevel=0.003)
            # Side U-strap arms climbing up beam sides
            for sz_s in (-0.128, 0.128):
                bm_add_box(bm_iron, (0.095, 0.21, 0.014), (bx, -0.10, bz + sz_s), bevel=0.002)
                for by_bolt in (-0.155, -0.055):
                    bm_add_cylinder(bm_iron, 0.014, 0.014, 0.020, (bx, by_bolt, bz + sz_s * 1.07), (math.pi / 2, 0, 0), segments=6)
            for sx_s in (-0.108, 0.108):
                bm_add_box(bm_iron, (0.014, 0.19, 0.095), (bx + sx_s, -0.09, bz), bevel=0.002)
                for by_bolt in (-0.145, -0.050):
                    bm_add_cylinder(bm_iron, 0.013, 0.013, 0.020, (bx + sx_s * 1.07, by_bolt, bz), (0, 0, math.pi / 2), segments=6)
            # 4 Hex bolts on underside of iron cross-plate
            for ox in (-0.12, 0.12):
                for oz in (-0.075, 0.075):
                    bm_add_cylinder(bm_iron, 0.014, 0.014, 0.018, (bx + ox, -0.214, bz + oz), segments=6)

    # 5. Central Octagonal Recessed Wooden Medallion Ceiling Rose at (0, 0, -0.05)
    # Exact match for pendant_lamp.glb anchored at world (0, 3.88, -0.05) -> local Y = -0.04m!
    rcx, rcz = 0.0, -0.05
    # Outer octagonal stepped mahogany coffer frame (8 sides)
    bm_add_cylinder(bm_mahog, 0.64, 0.64, 0.085, (rcx, 0.015, rcz), (0, math.pi / 8, 0), segments=8, bevel_caps=0.008)
    bm_add_cylinder(bm_mahog, 0.54, 0.54, 0.070, (rcx, -0.015, rcz), (0, math.pi / 8, 0), segments=8, bevel_caps=0.006)
    bm_add_cylinder(bm_mahog, 0.42, 0.42, 0.045, (rcx, -0.025, rcz), (0, math.pi / 8, 0), segments=8, bevel_caps=0.005)
    # 8 Carved radial ribs + decorative brass medallion ring & central lamp boss at Y = -0.04m
    for i in range(8):
        ang = (i / 8) * math.tau
        mx = rcx + 0.30 * math.cos(ang)
        mz = rcz + 0.30 * math.sin(ang)
        bm_add_box(bm_mahog, (0.42, 0.036, 0.042), (mx, -0.035, mz), (0.0, -ang, 0.0), bevel=0.005)
        # Brass rosette stud on each octagonal vertex
        vx = rcx + 0.49 * math.cos(ang)
        vz = rcz + 0.49 * math.sin(ang)
        bm_add_sphere(bm_brass, 0.022, (vx, -0.048, vz), (1.0, 0.55, 1.0), segs=12, rings=8)

    # Central turned antique brass ceiling rose canopy boss (meets pendant_lamp canopy cleanly at Y = -0.04m!)
    boss_prof = [
        (0.18, 0.000), (0.195, -0.018), (0.165, -0.032),
        (0.115, -0.042), (0.055, -0.048), (0.001, -0.048),
    ]
    bm_add_lathe(bm_brass, boss_prof, segments=24, center_gltf=(rcx, -0.012, rcz))
    # Outer beaded antique brass ring framing the octagonal ceiling medallion
    bm_add_lathe(bm_brass, [(0.34, -0.042), (0.36, -0.052), (0.38, -0.042)], segments=32, center_gltf=(rcx, 0.0, rcz), cap_bottom=False, cap_top=False)

    o_ox = create_mesh_obj("CeilingBeamsX", bm_oak_x, mats["rustic_oak"])
    apply_box_uv(o_ox, scale_u=0.32, scale_v=0.85, swap_uv=False)
    objs.append(o_ox)

    o_oz = create_mesh_obj("CeilingBeamsZ", bm_oak_z, mats["rustic_oak"])
    apply_box_uv(o_oz, scale_u=0.32, scale_v=0.85, swap_uv=True)
    objs.append(o_oz)

    o_mg = create_mesh_obj("CeilingMedallionWood", bm_mahog, mats["mahogany"])
    apply_box_uv(o_mg, scale_u=1.2, scale_v=1.2)
    objs.append(o_mg)

    o_ir = create_mesh_obj("CeilingIronStraps", bm_iron, mats["wrought_iron"])
    apply_box_uv(o_ir, scale_u=2.5, scale_v=2.5)
    objs.append(o_ir)

    o_br = create_mesh_obj("CeilingMedallionBrass", bm_brass, mats["brass"])
    apply_box_uv(o_br, scale_u=2.5, scale_v=2.5)
    objs.append(o_br)

    return objs


# ---------------------------------------------------------------------------
# ASSET 4: wall_frame_art.glb
# Width 0.85m, Height 1.05m, Back at Z = 0, facing +Z, centered at (0, 0, 0)
# ---------------------------------------------------------------------------

def build_wall_frame_art(mats: dict) -> list:
    objs = []
    bm_mahog = bmesh.new()
    bm_gold = bmesh.new()
    bm_canvas = bmesh.new()

    W, H = 0.85, 1.05
    fw = 0.088   # frame molding width
    iw = W - 2.0 * fw
    ih = H - 2.0 * fw

    # Solid wooden backboard (Z = 0.0 .. 0.018m)
    bm_add_box(bm_mahog, (W - 0.02, H - 0.02, 0.018), (0.0, 0.0, 0.009))

    # Outer carved stepped mahogany frame rails (Z = 0.0 .. 0.062m)
    for sy in (-1.0, 1.0):
        bm_add_box(bm_mahog, (W, fw, 0.056), (0.0, sy * (H * 0.5 - fw * 0.5), 0.028), bevel=0.009, bevel_segs=3)
        bm_add_box(bm_gold, (W - 0.036, 0.024, 0.018), (0.0, sy * (H * 0.5 - 0.022), 0.056), bevel=0.005)
        bm_add_box(bm_gold, (iw + 0.044, 0.022, 0.028), (0.0, sy * (ih * 0.5 + 0.011), 0.038), bevel=0.004)
    for sx in (-1.0, 1.0):
        bm_add_box(bm_mahog, (fw, ih + 0.01, 0.056), (sx * (W * 0.5 - fw * 0.5), 0.0, 0.028), bevel=0.009, bevel_segs=3)
        bm_add_box(bm_gold, (0.024, H - 0.036, 0.018), (sx * (W * 0.5 - 0.022), 0.0, 0.056), bevel=0.005)
        bm_add_box(bm_gold, (0.022, ih + 0.044, 0.028), (sx * (iw * 0.5 + 0.011), 0.0, 0.038), bevel=0.004)

    # Ornate sculpted gilded corner acanthus rosettes & scroll bosses
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            cx = sx * (W * 0.5 - fw * 0.48)
            cy = sy * (H * 0.5 - fw * 0.48)
            bm_add_box(bm_gold, (0.088, 0.088, 0.024), (cx, cy, 0.058), bevel=0.008, bevel_segs=2)
            bm_add_sphere(bm_gold, 0.024, (cx, cy, 0.070), (1.0, 1.0, 0.55), segs=12, rings=8)
            # Diagonal inner corner ornament
            bm_add_sphere(bm_gold, 0.014, (cx - sx * 0.032, cy - sy * 0.032, 0.058), (1.0, 1.0, 0.6), segs=10, rings=6)

    # Antique brass gallery nameplate plaque at bottom center of frame
    bm_add_box(bm_gold, (0.20, 0.042, 0.012), (0.0, -H * 0.5 + fw * 0.5, 0.062), bevel=0.003)

    # Classic Antique Brass Gallery Picture-Light arching over top of frame!
    for sx in (-0.11, 0.11):
        bm_add_tube(
            bm_gold,
            [(sx, H * 0.5 - 0.02, 0.035), (sx, H * 0.5 + 0.035, 0.095), (sx, H * 0.5 + 0.020, 0.165)],
            radii=0.007,
            segments=8,
        )
    bm_add_cylinder(bm_gold, 0.018, 0.018, 0.34, (0.0, H * 0.5 + 0.016, 0.172), (0.0, 0.0, math.pi / 2), segments=14, bevel_caps=0.003)

    # Recessed oil painting canvas quad at Z = +0.024m facing +Z with exact 1:1 planar UV!
    v0 = bm_canvas.verts.new(to_bl(-iw * 0.5, -ih * 0.5, 0.024))
    v1 = bm_canvas.verts.new(to_bl(iw * 0.5, -ih * 0.5, 0.024))
    v2 = bm_canvas.verts.new(to_bl(iw * 0.5, ih * 0.5, 0.024))
    v3 = bm_canvas.verts.new(to_bl(-iw * 0.5, ih * 0.5, 0.024))
    f = bm_canvas.faces.new((v0, v1, v2, v3))
    uv_c = bm_canvas.loops.layers.uv.verify()
    f.loops[0][uv_c].uv = (0.0, 0.0)
    f.loops[1][uv_c].uv = (1.0, 0.0)
    f.loops[2][uv_c].uv = (1.0, 1.0)
    f.loops[3][uv_c].uv = (0.0, 1.0)

    o_m = create_mesh_obj("FrameMahogany", bm_mahog, mats["mahogany"])
    apply_box_uv(o_m, scale_u=1.6, scale_v=1.6)
    objs.append(o_m)

    o_g = create_mesh_obj("FrameGildedGold", bm_gold, mats["gilded_gold"])
    apply_box_uv(o_g, scale_u=2.5, scale_v=2.5)
    objs.append(o_g)

    o_p = create_mesh_obj("FrameOilCanvas", bm_canvas, mats["noir_painting"], smooth=False, weighted=False)
    objs.append(o_p)

    return objs


# ---------------------------------------------------------------------------
# ASSET 5: oak_barrels.glb
# Cluster: Upright oak whiskey barrel + tilted barrel on oak chock cradle +
# stacked reserve cask on fitted saddle + antique brass saloon floor spittoon.
# Width ~1.30m, Depth ~0.82m, Height ~1.34m, resting cleanly at Y = 0.0.
# ---------------------------------------------------------------------------

def _add_oak_barrel(
    bm_staves,
    bm_heads,
    bm_iron,
    bm_brass,
    center_gltf,
    rot_euler_gltf=(0.0, 0.0, 0.0),
    height: float = 0.88,
    r_head: float = 0.238,
    r_belly: float = 0.295,
    add_spigot_side: bool = False,
    add_spigot_head: bool = False,
):
    """Add a detailed iron-hooped curved-stave oak whiskey barrel centered at center_gltf."""
    half_h = height * 0.5
    # Curved stave profile from -half_h to +half_h
    n_steps = 12
    prof = []
    for i in range(n_steps + 1):
        t = i / n_steps  # 0..1
        y = -half_h + t * height
        bulge = math.sin(t * math.pi) ** 0.82
        r = r_head + (r_belly - r_head) * bulge
        prof.append((r, y))
    # Add chime rim thickness lip at top & bottom
    full_prof = [(r_head - 0.018, -half_h + 0.022), (r_head - 0.014, -half_h)] + prof + [(r_head - 0.014, half_h), (r_head - 0.018, half_h - 0.022)]
    bm_add_lathe(bm_staves, full_prof, segments=28, center_gltf=center_gltf, rot_euler_gltf=rot_euler_gltf, cap_bottom=False, cap_top=False, uv_cylindrical=True)

    # Recessed stenciled wooden barrel heads (top & bottom) with planar circular UV!
    M = Matrix.Translation(to_bl(*center_gltf)) @ _gltf_rot_to_bl_matrix(rot_euler_gltf)
    uv_h = bm_heads.loops.layers.uv.verify()
    for y_head, flip in [(half_h - 0.022, False), (-half_h + 0.022, True)]:
        segs = 28
        rh = r_head - 0.016
        vc = bm_heads.verts.new(M @ to_bl(0.0, y_head, 0.0))
        ring = []
        for i in range(segs):
            a = (i / segs) * math.tau
            ring.append(bm_heads.verts.new(M @ to_bl(rh * math.cos(a), y_head, rh * math.sin(a))))
        for i in range(segs):
            ni = (i + 1) % segs
            tri = (vc, ring[ni], ring[i]) if flip else (vc, ring[i], ring[ni])
            f = bm_heads.faces.new(tri)
            a0 = (i / segs) * math.tau
            a1 = ((i + 1) / segs) * math.tau
            uvs = [
                (0.5, 0.5),
                (0.5 + 0.48 * math.cos(a1 if flip else a0), 0.5 + 0.48 * math.sin(a1 if flip else a0)),
                (0.5 + 0.48 * math.cos(a0 if flip else a1), 0.5 + 0.48 * math.sin(a0 if flip else a1)),
            ]
            for lp, uv in zip(f.loops, uvs):
                lp[uv_h].uv = uv

    # 6 Riveted Wrought-Iron Hoops tightly conforming to barrel curvature + forged lap rivets
    for t_hoop, hw in [(0.06, 0.036), (0.22, 0.032), (0.40, 0.030), (0.60, 0.030), (0.78, 0.032), (0.94, 0.036)]:
        y0 = -half_h + (t_hoop - hw * 0.5) * height
        y1 = -half_h + (t_hoop + hw * 0.5) * height
        r0 = r_head + (r_belly - r_head) * (math.sin(max(0.01, t_hoop - hw * 0.5) * math.pi) ** 0.82) + 0.0055
        r1 = r_head + (r_belly - r_head) * (math.sin(min(0.99, t_hoop + hw * 0.5) * math.pi) ** 0.82) + 0.0055
        hoop_prof = [(r0 - 0.006, y0), (r0, y0), (r1, y1), (r1 - 0.006, y1)]
        bm_add_lathe(bm_iron, hoop_prof, segments=28, center_gltf=center_gltf, rot_euler_gltf=rot_euler_gltf, cap_bottom=False, cap_top=False)
        # Rivet heads along front & side hoop seams
        ym = 0.5 * (y0 + y1)
        rm = 0.5 * (r0 + r1) + 0.0025
        for ra in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5):
            pt = M @ to_bl(rm * math.cos(ra), ym, rm * math.sin(ra))
            temp_rv = bmesh.new()
            bmesh.ops.create_uvsphere(temp_rv, u_segments=6, v_segments=4, radius=0.006)
            bmesh.ops.translate(temp_rv, vec=pt, verts=temp_rv.verts)
            _copy_temp_bm(bm_iron, temp_rv)
            temp_rv.free()

    # Helper to place brass tap spigot in barrel local coords
    def add_spigot_local(lx, ly, lz, dir_euler):
        temp = bmesh.new()
        # Barrel mounting rosette + horizontal pipe + downturned nozzle + T-handle valve
        bm_add_cylinder(temp, 0.024, 0.016, 0.022, (0, 0, 0.008), (math.pi / 2, 0, 0), segments=14)
        bm_add_cylinder(temp, 0.012, 0.010, 0.095, (0, 0, 0.050), (math.pi / 2, 0, 0), segments=12)
        bm_add_tube(temp, [(0, 0, 0.088), (0, -0.010, 0.105), (0, -0.038, 0.112)], radii=0.0095, segments=10)
        # Valve stem + T-key crossbar
        bm_add_cylinder(temp, 0.007, 0.007, 0.038, (0, 0.024, 0.064), segments=10)
        bm_add_cylinder(temp, 0.006, 0.006, 0.068, (0, 0.044, 0.064), (0, 0, math.pi / 2), segments=10)
        bm_add_sphere(temp, 0.009, (-0.034, 0.044, 0.064), segs=8, rings=6)
        bm_add_sphere(temp, 0.009, (0.034, 0.044, 0.064), segs=8, rings=6)

        M_loc = M @ Matrix.Translation(to_bl(lx, ly, lz)) @ _gltf_rot_to_bl_matrix(dir_euler)
        bmesh.ops.transform(temp, matrix=M_loc, verts=temp.verts)
        _copy_temp_bm(bm_brass, temp)
        temp.free()

    if add_spigot_side:
        # Protruding from lower front bilge (+Z)
        t_s = 0.28
        r_s = r_head + (r_belly - r_head) * (math.sin(t_s * math.pi) ** 0.82)
        add_spigot_local(0.0, -half_h + t_s * height, r_s - 0.005, (0.0, 0.0, 0.0))

    if add_spigot_head:
        # Protruding from top barrel head (which faces +Z when barrel is laid horizontally!)
        add_spigot_local(0.0, half_h - 0.022, -r_head * 0.42, (-math.pi / 2, 0.0, 0.0))


def build_oak_barrels(mats: dict) -> list:
    """Cozy stacked cluster of iron-hooped oak whiskey barrels + oak chocks + brass saloon spittoon."""
    objs = []
    bm_staves = bmesh.new()
    bm_heads = bmesh.new()
    bm_chock = bmesh.new()
    bm_iron = bmesh.new()
    bm_brass = bmesh.new()

    # 1. Large Upright Iron-Hooped Oak Whiskey Barrel (left, resting flat on floor Y = 0.0..0.88m)
    _add_oak_barrel(
        bm_staves, bm_heads, bm_iron, bm_brass,
        center_gltf=(-0.32, 0.44, -0.04),
        rot_euler_gltf=(0.0, 0.25, 0.0),
        height=0.88, r_head=0.236, r_belly=0.292,
        add_spigot_side=True,
    )

    # 2. Stacked Smaller Reserve Whiskey Cask resting on a fitted oak saddle chock atop Barrel 1!
    # Saddle rests directly on Barrel 1's top rim (Y = 0.86..0.96), cask center at Y = 1.11m -> top Y = 1.33m!
    for sz_s in (-0.12, 0.12):
        bm_add_box(bm_chock, (0.36, 0.068, 0.045), (-0.31, 0.905, -0.04 + sz_s), (0.0, 0.18, 0.0), bevel=0.006)
        for sx_w in (-0.14, 0.14):
            bm_add_box(bm_chock, (0.065, 0.075, 0.045), (-0.31 + sx_w, 0.945, -0.04 + sz_s), (0.0, 0.18, 0.0), bevel=0.006)
    bm_add_box(bm_chock, (0.34, 0.028, 0.28), (-0.31, 0.878, -0.04), (0.0, 0.18, 0.0), bevel=0.004)
    _add_oak_barrel(
        bm_staves, bm_heads, bm_iron, bm_brass,
        center_gltf=(-0.31, 1.115, -0.04),
        rot_euler_gltf=(math.pi * 0.5, 0.18, 0.0),
        height=0.52, r_head=0.168, r_belly=0.205,
        add_spigot_head=True,
    )

    # 3. Medium Tilted Horizontal Oak Barrel on Heavy Mortised Oak Floor Chock Cradle (right side!)
    # Cradle legs rest solidly at Y = 0.0; barrel tilted ~8 deg upward toward patron front (+Z)
    cradle_x, cradle_z = 0.29, -0.04
    for cz_off in (-0.18, 0.18):
        # Bottom cross beam touching Y = 0.0
        bm_add_box(bm_chock, (0.48, 0.075, 0.068), (cradle_x, 0.0375, cradle_z + cz_off), (0.0, -0.22, 0.0), bevel=0.007)
        # Left & right notched wedge bolsters cradling the barrel curve
        for sx_w in (-0.185, 0.185):
            wx = cradle_x + sx_w * math.cos(-0.22) - cz_off * math.sin(-0.22)
            wz = cradle_z + sx_w * math.sin(-0.22) + cz_off * math.cos(-0.22)
            bm_add_box(bm_chock, (0.095, 0.145, 0.066), (wx, 0.115, wz), (0.0, -0.22, 0.0), bevel=0.008)
    # Longitudinal stretcher rails joining front & back cradle frames
    for sx_s in (-0.16, 0.16):
        bm_add_box(bm_chock, (0.052, 0.052, 0.42), (cradle_x + sx_s, 0.048, cradle_z), (0.0, -0.22, 0.0), bevel=0.005)

    _add_oak_barrel(
        bm_staves, bm_heads, bm_iron, bm_brass,
        center_gltf=(cradle_x, 0.345, cradle_z),
        rot_euler_gltf=(math.pi * 0.5 - 0.12, -0.22, 0.0),
        height=0.72, r_head=0.206, r_belly=0.252,
        add_spigot_head=True,
    )

    # 4. Gleaming Fluted Antique Brass Saloon Floor Spittoon (front-right corner, Y = 0.0..0.215m!)
    spit_prof = [
        (0.088, 0.000), (0.096, 0.010), (0.092, 0.022), (0.116, 0.068),
        (0.112, 0.108), (0.076, 0.142), (0.070, 0.156), (0.102, 0.195),
        (0.112, 0.212), (0.105, 0.215), (0.068, 0.162), (0.045, 0.135),
    ]
    bm_add_lathe(bm_brass, spit_prof, segments=28, center_gltf=(0.46, 0.0, 0.28), cap_top=False)
    # Small iron-banded oak drip catch bucket resting beneath upright barrel's front tap spigot!
    drip_prof = [
        (0.064, 0.000), (0.076, 0.125), (0.072, 0.128), (0.060, 0.012), (0.001, 0.012),
    ]
    bm_add_lathe(bm_chock, drip_prof, segments=18, center_gltf=(-0.22, 0.0, 0.30), cap_top=False)
    bm_add_lathe(bm_iron, [(0.068, 0.028), (0.070, 0.042)], segments=18, center_gltf=(-0.22, 0.0, 0.30), cap_bottom=False, cap_top=False)
    bm_add_lathe(bm_iron, [(0.074, 0.095), (0.076, 0.110)], segments=18, center_gltf=(-0.22, 0.0, 0.30), cap_bottom=False, cap_top=False)

    o_st = create_mesh_obj("BarrelsOakStaves", bm_staves, mats["barrel_oak"], smooth=True, weighted=False)
    objs.append(o_st)

    o_hd = create_mesh_obj("BarrelsStenciledHeads", bm_heads, mats["barrel_head"], smooth=False, weighted=False)
    objs.append(o_hd)

    o_ch = create_mesh_obj("BarrelsOakChocks", bm_chock, mats["rustic_oak"])
    apply_box_uv(o_ch, scale_u=1.2, scale_v=1.2)
    objs.append(o_ch)

    o_ir = create_mesh_obj("BarrelsIronHoops", bm_iron, mats["wrought_iron"])
    apply_box_uv(o_ir, scale_u=2.0, scale_v=2.0)
    objs.append(o_ir)

    o_br = create_mesh_obj("BarrelsBrassSpigotsAndSpittoon", bm_brass, mats["brass"])
    apply_box_uv(o_br, scale_u=2.5, scale_v=2.5)
    objs.append(o_br)

    return objs


# ---------------------------------------------------------------------------
# Export & GLB Inspection
# ---------------------------------------------------------------------------

ENV_BUILDERS = [
    ("back_bar_cabinet", build_back_bar_cabinet),
    ("tavern_wall_bay", build_tavern_wall_bay),
    ("ceiling_beams", build_ceiling_beams),
    ("wall_frame_art", build_wall_frame_art),
    ("oak_barrels", build_oak_barrels),
]


def export_glb(filepath: str) -> None:
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    kwargs = dict(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=90,
        export_apply=True,
        use_selection=False,
    )
    # Fallback cleanly if export_image_quality is absent on a specific Blender version
    try:
        bpy.ops.export_scene.gltf(**kwargs)
    except TypeError:
        kwargs.pop("export_image_quality", None)
        bpy.ops.export_scene.gltf(**kwargs)


def inspect_glb(filepath: str) -> dict:
    with open(filepath, "rb") as f:
        magic, version, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", f"Invalid GLB magic in {filepath}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    nodes = gltf.get("nodes", [])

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

    gmin = [1e9, 1e9, 1e9]
    gmax = [-1e9, -1e9, -1e9]
    total_tris = 0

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
                if "indices" in prim:
                    total_tris += accessors[prim["indices"]]["count"] // 3
                else:
                    total_tris += pos_acc["count"] // 3

    return {
        "file": os.path.basename(filepath),
        "bytes": os.path.getsize(filepath),
        "tris": total_tris,
        "images": len(gltf.get("images", [])),
        "materials": len(gltf.get("materials", [])),
        "bounds_min": [round(v, 4) for v in gmin],
        "bounds_max": [round(v, 4) for v in gmax],
        "size": [round(gmax[k] - gmin[k], 4) for k in range(3)],
    }


# ---------------------------------------------------------------------------
# 6-Panel 1800x1000 Cycles Multi-Angle QA Showcase (`tavern_env_qa.png`)
# ---------------------------------------------------------------------------

def setup_cycles(tile_w: int, tile_h: int, samples: int = 36) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 4
    scene.cycles.transmission_bounces = 5
    scene.cycles.transparent_max_bounces = 5
    scene.render.resolution_x = tile_w
    scene.render.resolution_y = tile_h
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    transforms = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in transforms else "Filmic"
    scene.view_settings.exposure = 0.35

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.045, 0.030, 0.020, 1.0)
        bg.inputs["Strength"].default_value = 0.75


def add_area_light(name, loc_gltf, target_gltf, energy, size, color):
    ld = bpy.data.lights.new(name, type="AREA")
    ld.energy = energy
    ld.size = size
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(lo)
    lo.location = to_bl(*loc_gltf)
    lo.rotation_euler = (to_bl(*target_gltf) - lo.location).to_track_quat("-Z", "Y").to_euler()
    return lo


def add_point_light(name, loc_gltf, energy, radius, color):
    ld = bpy.data.lights.new(name, type="POINT")
    ld.energy = energy
    ld.shadow_soft_size = radius
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(lo)
    lo.location = to_bl(*loc_gltf)
    return lo


def add_qa_floor(cx, cz, size=14.0, y=0.0):
    bm = bmesh.new()
    bm_add_box(bm, (size, 0.04, size), (cx, y - 0.02, cz))
    mat = make_pbr_mat("QAFloor", color=(0.08, 0.045, 0.028), roughness=0.62, metallic=0.04)
    create_mesh_obj("QAFloor", bm, mat, smooth=False, weighted=False)


def set_camera(cam_gltf, target_gltf, lens_mm: float = 36.0):
    cam_data = bpy.data.cameras.new("QACam")
    cam_data.lens = lens_mm
    cam_data.clip_start = 0.02
    cam_data.clip_end = 80.0
    cam_obj = bpy.data.objects.new("QACam", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    cam_obj.location = to_bl(*cam_gltf)
    cam_obj.rotation_euler = (to_bl(*target_gltf) - cam_obj.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam_obj
    return cam_obj


def attach_group(objs, name, loc_gltf=(0, 0, 0), rot_y=0.0):
    root = create_empty(name, gltf_loc=loc_gltf)
    # In Blender space, glTF Y-up rotation is Blender Z rotation!
    root.rotation_euler = Euler((0.0, 0.0, rot_y), "XYZ")
    for o in objs:
        if o.parent is None:
            o.parent = root
    return root


def render_qa_showcase(showcase_out: str, tmp_dir: str) -> None:
    """Render a 3x2 (1800x1000) Cycles multi-angle QA showcase inspecting all 5 env GLBs + full room."""
    tile_w, tile_h = 600, 500
    panels = [
        ("1. BACK BAR CABINET — Full 3/4 Hero View", "back_bar_hero"),
        ("2. BACK BAR — Cash Register, Shaker & Arched Mirror", "back_bar_closeup"),
        ("3. TAVERN WALL BAY — Seamless Tiled Brick & Wainscoting", "wall_bays"),
        ("4. CEILING BEAMS — Coffered Oak, Iron Straps & Medallion", "ceiling_beams"),
        ("5. WALL FRAME ART & OAK WHISKEY BARRELS + SPITTOON", "art_and_barrels"),
        ("6. FULL 1:1 SPEAKEASY ROOM ASSEMBLY (Exact Godot Coords)", "full_room"),
    ]

    sheet = Image.new("RGB", (1800, 1000), (14, 9, 6))
    draw = ImageDraw.Draw(sheet)
    font = _load_serif_font(17, bold=True)

    for idx, (caption, mode) in enumerate(panels):
        clear_scene()
        setup_cycles(tile_w, tile_h, samples=34)
        mats = make_materials(tmp_dir)

        if mode == "back_bar_hero":
            build_back_bar_cabinet(mats)
            add_qa_floor(0.0, -0.3, size=14.0, y=0.0)
            add_area_light("Key", (2.6, 3.2, 3.2), (0.0, 1.15, -0.3), 850.0, 2.2, (1.0, 0.84, 0.62))
            add_area_light("Fill", (-3.2, 2.4, 2.8), (0.0, 1.05, -0.4), 340.0, 2.6, (0.86, 0.90, 1.0))
            add_point_light("SconceL", (-2.48, 2.28, -0.70), 90.0, 0.25, (1.0, 0.68, 0.30))
            add_point_light("SconceR", (2.48, 2.28, -0.70), 90.0, 0.25, (1.0, 0.68, 0.30))
            set_camera((2.45, 2.05, 4.15), (-0.10, 1.15, -0.35), lens_mm=34.0)

        elif mode == "back_bar_closeup":
            build_back_bar_cabinet(mats)
            add_qa_floor(0.0, -0.3, size=12.0, y=0.0)
            add_area_light("Key", (-0.6, 2.5, 1.8), (-1.5, 1.25, -0.2), 420.0, 1.4, (1.0, 0.85, 0.62))
            add_area_light("Fill", (-3.2, 1.8, 1.5), (-1.6, 1.25, -0.2), 180.0, 1.6, (0.85, 0.90, 1.0))
            add_point_light("WarmMir", (0.0, 2.0, -0.35), 95.0, 0.22, (1.0, 0.70, 0.32))
            set_camera((-1.10, 1.58, 1.68), (-1.52, 1.28, -0.28), lens_mm=40.0)

        elif mode == "wall_bays":
            attach_group(build_tavern_wall_bay(mats), "BayL", loc_gltf=(-1.50, 0.0, 0.0))
            attach_group(build_tavern_wall_bay(mats), "BayR", loc_gltf=(1.50, 0.0, 0.0))
            add_qa_floor(0.0, 1.5, size=14.0, y=0.0)
            # Grazing raking warm light to reveal recessed brick mortar normal map & wainscot depth!
            add_area_light("RakeL", (-3.8, 2.6, 2.2), (0.0, 2.0, 0.1), 920.0, 1.8, (1.0, 0.80, 0.56))
            add_area_light("FillR", (3.6, 2.2, 3.6), (0.0, 1.8, 0.1), 360.0, 2.4, (0.85, 0.90, 1.0))
            set_camera((2.35, 2.05, 5.15), (0.0, 2.05, 0.10), lens_mm=34.0)

        elif mode == "ceiling_beams":
            build_ceiling_beams(mats)
            add_area_light("UpKey", (1.6, -2.6, 2.2), (0.0, -0.05, -0.05), 1100.0, 2.8, (1.0, 0.82, 0.58))
            add_area_light("UpFill", (-2.6, -2.2, -1.6), (0.0, -0.05, -0.05), 480.0, 2.6, (0.84, 0.90, 1.0))
            add_point_light("LampCenter", (0.0, -0.75, -0.05), 180.0, 0.25, (1.0, 0.72, 0.34))
            set_camera((3.2, -2.35, 3.1), (0.0, -0.05, -0.20), lens_mm=28.0)

        elif mode == "art_and_barrels":
            # Hang framed oil painting on a single wall bay behind the full barrel cluster + brass spittoon!
            attach_group(build_tavern_wall_bay(mats), "BackBay", loc_gltf=(0.0, 0.0, -0.65))
            attach_group(build_wall_frame_art(mats), "HeroArt", loc_gltf=(-0.10, 2.26, -0.57))
            attach_group(build_oak_barrels(mats), "HeroBarrels", loc_gltf=(0.02, 0.0, 0.05))
            add_qa_floor(0.0, 0.2, size=10.0, y=0.0)
            add_area_light("Key", (1.8, 2.6, 2.8), (0.0, 1.15, -0.15), 520.0, 1.6, (1.0, 0.85, 0.62))
            add_area_light("Fill", (-2.2, 2.0, 2.5), (0.0, 1.25, -0.15), 220.0, 1.8, (0.86, 0.90, 1.0))
            add_point_light("ArtSpot", (-0.10, 2.95, 0.15), 70.0, 0.22, (1.0, 0.78, 0.45))
            set_camera((1.10, 1.48, 3.65), (0.04, 1.32, -0.10), lens_mm=34.0)

        elif mode == "full_room":
            # Full 1:1 Godot tavern room assembly verifying exact coordinates & zero clipping!
            # Back wall (3 tiled bays at Z = -3.75)
            for bx in (-3.0, 0.0, 3.0):
                attach_group(build_tavern_wall_bay(mats), f"BackWall_{bx}", loc_gltf=(bx, 0.0, -3.75), rot_y=0.0)
            # Left wall (3 tiled bays at X = -4.40, facing +X -> rot_y = +pi/2)
            for bz in (-2.25, 0.75):
                attach_group(build_tavern_wall_bay(mats), f"LeftWall_{bz}", loc_gltf=(-4.40, 0.0, bz), rot_y=math.pi * 0.5)
            # Right wall (at X = +4.40, facing -X -> rot_y = -pi/2)
            for bz in (-2.25, 0.75):
                attach_group(build_tavern_wall_bay(mats), f"RightWall_{bz}", loc_gltf=(4.40, 0.0, bz), rot_y=-math.pi * 0.5)
            # Back bar cabinet at world (0, 0, -2.72)
            attach_group(build_back_bar_cabinet(mats), "BackBar", loc_gltf=(0.0, 0.0, -2.72))
            # Ceiling beams at world (0, 3.92, 0)
            attach_group(build_ceiling_beams(mats), "Ceiling", loc_gltf=(0.0, 3.92, 0.0))
            # Framed paintings on left & right walls
            attach_group(build_wall_frame_art(mats), "ArtL", loc_gltf=(-4.30, 2.28, -1.35), rot_y=math.pi * 0.5)
            attach_group(build_wall_frame_art(mats), "ArtR", loc_gltf=(4.30, 2.28, -1.35), rot_y=-math.pi * 0.5)
            # Oak barrel clusters in left & right back corners
            attach_group(build_oak_barrels(mats), "BarrelsL", loc_gltf=(-3.55, 0.0, -2.95), rot_y=0.55)
            attach_group(build_oak_barrels(mats), "BarrelsR", loc_gltf=(3.55, 0.0, -2.95), rot_y=-0.55)

            # Subtle reference placeholder for Neon Sign zone (0, 2.88, -3.62) & Round Card Table (R=1.26, Y=0.90)
            bm_ref = bmesh.new()
            bm_add_box(bm_ref, (2.36, 1.28, 0.02), (0.0, 2.88, -3.60))
            neon_mat = make_pbr_mat("RefNeon", color=(1.0, 0.42, 0.14), emission_color=(1.0, 0.46, 0.16), emission_strength=3.5)
            create_mesh_obj("RefNeonPlaceholder", bm_ref, neon_mat, smooth=False, weighted=False)

            add_qa_floor(0.0, -0.5, size=14.0, y=0.0)
            # Tavern atmospheric lighting matching Godot scene
            add_point_light("Pendant", (0.0, 2.55, -0.05), 420.0, 0.35, (1.0, 0.78, 0.48))
            add_point_light("NeonGlow", (0.0, 2.65, -3.05), 240.0, 0.45, (1.0, 0.52, 0.22))
            add_point_light("SconceL", (-2.48, 2.38, -3.32), 140.0, 0.28, (1.0, 0.68, 0.32))
            add_point_light("SconceR", (2.48, 2.38, -3.32), 140.0, 0.28, (1.0, 0.68, 0.32))
            add_area_light("RoomFill", (0.0, 2.2, 2.8), (0.0, 1.5, -2.8), 320.0, 2.4, (1.0, 0.86, 0.68))
            set_camera((0.35, 1.72, 2.35), (0.0, 1.78, -3.35), lens_mm=24.0)

        tile_path = os.path.join(tmp_dir, f"qa_tile_{idx}.png")
        bpy.context.scene.render.filepath = tile_path
        bpy.ops.render.render(write_still=True)

        tile = Image.open(tile_path).convert("RGB")
        x0 = (idx % 3) * tile_w
        y0 = (idx // 3) * tile_h
        sheet.paste(tile, (x0, y0))

        bar = Image.new("RGB", (tile_w, 32), (14, 9, 6))
        sheet.paste(bar, (x0, y0 + tile_h - 32))
        draw.rectangle((x0, y0, x0 + tile_w - 1, y0 + tile_h - 1), outline=(156, 114, 48), width=2)
        draw.text((x0 + 12, y0 + tile_h - 26), caption, fill=(242, 208, 134), font=font)

    os.makedirs(os.path.dirname(os.path.abspath(showcase_out)), exist_ok=True)
    sheet.save(showcase_out, "PNG")
    print(f"[QA] Saved 1800x1000 Cycles showcase to {showcase_out}")


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------

def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(description="Build Crook's Bar Tavern Architectural Environment GLBs")
    p.add_argument("--out-dir", required=True, help="Output directory for .glb assets")
    p.add_argument("--showcase-out", default="", help="Output path for 1800x1000 Cycles QA showcase PNG")
    p.add_argument("--skip-showcase", action="store_true")
    return p.parse_args(argv)


def main() -> None:
    args = parse_args()
    os.makedirs(args.out_dir, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="crooks_env_") as tmp_dir:
        report = []
        total_bytes = 0
        for name, fn in ENV_BUILDERS:
            clear_scene()
            mats = make_materials(tmp_dir)
            fn(mats)
            out_path = os.path.join(args.out_dir, f"{name}.glb")
            export_glb(out_path)
            info = inspect_glb(out_path)
            report.append(info)
            total_bytes += info["bytes"]
            print(
                f"[GLB] {info['file']:22s} | {info['bytes']/1024:7.1f} KB | "
                f"tris={info['tris']:6d} | imgs={info['images']:2d} | "
                f"min={info['bounds_min']} max={info['bounds_max']}"
            )
        print(f"[TOTAL] {len(report)} GLBs | {total_bytes / (1024*1024):.2f} MB")

        with open(os.path.join(args.out_dir, "_env_build_report.json"), "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2)

        if args.showcase_out and not args.skip_showcase:
            render_qa_showcase(args.showcase_out, tmp_dir)


if __name__ == "__main__":
    main()
