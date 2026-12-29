#!/usr/bin/env python3
"""
Crook's Bar — Studio-Craft Character Rigging, PBR Upgrade & First-Person Revolver Arm Pipeline (v2).

Transforms the 5 Hunyuan3D sculpted bust .glb models into studio-craft,
table-ready seated characters + builds a dedicated first-person gripping
forearm & gloved hand (`fp_revolver_arm.glb`):
  - Clean normalization (facing +Z in glTF/Godot, centered X=0/Z=0, Y=0.72..top_y)
  - Fixed Hunyuan3D Bust PBR materials (Metallic=0.04, Roughness=0.78, Specular=0.25)
    + enhanced 2048px albedo (rich contrast & micro-sharpen)
    + derived 1024px tangent-space Sobel Normal Map (Strength=0.35) for fur/feather/wool relief
    + gentle curvature-gated corrective Laplacian smooth (strictly preserving outward normals!)
  - Cleanly trimmed static hanging arm stubs (no double-arms when posed)
  - High-res 512px procedural packed PBR fabrics (Albedo + Normal Map + Roughness Map)
  - Sculpted tailored clothing: shoulder seam gathers, 3-4 diagonal inner-elbow
    compression creases, forearm wrist gathers, brass cufflinks & sleeve buttons,
    and Landlord Owl's back-of-body hero waistcoat cinch-belt + antique brass buckle
  - Refined 3-phalanx articulated hands (driving gloves w/ pintuck seams on Madame Foxy,
    gold pinky signet ring on Don Porky, warm feathered cuffs on Clucky & Owl)
  - Standardized 10-bone Armature across all 5 characters:
      Root -> Spine -> Neck -> Head
                   |-> UpperArm_L -> Forearm_L -> Hand_L
                   |-> UpperArm_R -> Forearm_R -> Hand_R
  - Dedicated `fp_revolver_arm.glb` with origin (0, 0, 0) at exact revolver grip center
    (mount `revolver.glb` at child offset `(0.0, +0.095, +0.102)` for millimeter-accurate grip!)
  - Multi-panel Cycles QA verification contact sheet (`rigged_characters_v2_qa.png`)

Usage:
  blender --background --python rig_characters.py -- \
    --input-dir /path/to/models \
    --output-dir /path/to/models/rigged \
    --qa-image /path/to/rigged_characters_v2_qa.png
"""

import argparse
import io
import json
import math
import os
import struct
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter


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


# Exact child mount offset so revolver.glb's rosewood grip sits centered at (0, 0, 0)
# Derived directly from tools/blender/build_props.py::build_revolver grip stations.
REVOLVER_GRIP_MOUNT_OFFSET = (0.0, 0.095, 0.102)


# ---------------------------------------------------------------------------
# Per-character anatomical, tailoring, and rigging specifications (glTF Y-up meters)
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
        "cut_x_top": 0.342,
        "cut_x_bot": 0.312,
        "cut_y_max": 1.20,
        "waist_rx": 0.312,
        "waist_rz": 0.222,
        "waist_cz": -0.045,
        "hip_rx": 0.324,
        "hip_rz": 0.236,
        "shoulder": (0.330, 1.148, -0.025),
        "elbow": (0.405, 0.895, 0.065),
        "wrist": (0.270, 0.930, 0.305),
        "hand_tip": (0.240, 0.922, 0.410),
        "arm_radii": (0.106, 0.092, 0.080, 0.064),
        "hand_scale": 1.18,
        "lower_style": "pinstripe",
        "suit_color": (0.125, 0.132, 0.145),
        "suit_accent": (0.245, 0.255, 0.275),
        "trouser_color": (0.105, 0.112, 0.124),
        "sleeve_style": "pinstripe",
        "sleeve_color": (0.132, 0.138, 0.152),
        "sleeve_accent": (0.255, 0.265, 0.285),
        "sleeve_roughness": 0.86,
        "has_cuff": True,
        "has_cufflinks": True,
        "cuff_color": (0.86, 0.84, 0.79),
        "hand_color": (0.24, 0.18, 0.17),
        "hand_roughness": 0.74,
        "hand_style": "skin",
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
        "lower_style": "waistcoat_trousers",
        "suit_color": (0.245, 0.172, 0.112),
        "suit_accent": (0.160, 0.108, 0.068),
        "trouser_color": (0.135, 0.102, 0.078),
        "sleeve_style": "linen",
        "sleeve_color": (0.770, 0.746, 0.688),
        "sleeve_accent": (0.640, 0.612, 0.552),
        "sleeve_roughness": 0.86,
        "has_cuff": True,
        "has_cufflinks": False,
        "cuff_color": (0.84, 0.82, 0.76),
        "hand_color": (0.74, 0.52, 0.29),
        "hand_roughness": 0.72,
        "hand_style": "avian",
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
        "lower_style": "velvet",
        "suit_color": (0.172, 0.019, 0.058),
        "suit_accent": (0.105, 0.008, 0.034),
        "trouser_color": (0.132, 0.012, 0.044),
        "sleeve_style": "velvet",
        "sleeve_color": (0.184, 0.020, 0.062),
        "sleeve_accent": (0.115, 0.010, 0.038),
        "sleeve_roughness": 0.84,
        "has_cuff": True,
        "has_cufflinks": True,
        "cuff_color": (0.87, 0.82, 0.75),
        "hand_color": (0.085, 0.052, 0.060),
        "hand_roughness": 0.52,
        "hand_style": "glove",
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
        "lower_style": "gabardine",
        "suit_color": (0.382, 0.308, 0.208),
        "suit_accent": (0.292, 0.228, 0.150),
        "trouser_color": (0.335, 0.268, 0.180),
        "sleeve_style": "gabardine",
        "sleeve_color": (0.415, 0.338, 0.230),
        "sleeve_accent": (0.320, 0.255, 0.168),
        "sleeve_roughness": 0.85,
        "has_cuff": True,
        "has_cufflinks": True,
        "cuff_color": (0.84, 0.82, 0.77),
        "hand_color": (0.70, 0.52, 0.34),
        "hand_roughness": 0.78,
        "hand_style": "fur",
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
        "lower_style": "waistcoat_trousers",
        "suit_color": (0.125, 0.188, 0.112),
        "suit_accent": (0.076, 0.122, 0.068),
        "trouser_color": (0.095, 0.114, 0.092),
        "sleeve_style": "owl_rolled",
        "sleeve_color": (0.775, 0.752, 0.695),
        "sleeve_accent": (0.160, 0.098, 0.062),
        "sleeve_roughness": 0.86,
        "has_cuff": False,
        "has_cufflinks": False,
        "cuff_color": (0.76, 0.74, 0.68),
        "hand_color": (0.27, 0.19, 0.125),
        "hand_roughness": 0.80,
        "hand_style": "avian",
        "has_ring": False,
        "rolled_forearm": True,
        "forearm_color": (0.295, 0.212, 0.148),
        "forearm_accent": (0.140, 0.092, 0.060),
    },
]


# ---------------------------------------------------------------------------
# High-Res Packed PBR Texture Synthesis (NumPy + PIL -> Blender Packed Images)
# ---------------------------------------------------------------------------
def height_to_normal_rgb(height: np.ndarray, strength: float = 3.0, tile: bool = True) -> np.ndarray:
    """Convert a 2D float32 heightfield [0, 1] into an OpenGL/glTF tangent-space RGB normal map (uint8)."""
    if tile:
        p = np.pad(height, 1, mode="wrap")
    else:
        p = np.pad(height, 1, mode="edge")

    gx = (
        -1.0 * p[:-2, :-2] + 1.0 * p[:-2, 2:]
        - 2.0 * p[1:-1, :-2] + 2.0 * p[1:-1, 2:]
        - 1.0 * p[2:, :-2] + 1.0 * p[2:, 2:]
    ) * 0.25
    gy = (
        -1.0 * p[:-2, :-2] - 2.0 * p[:-2, 1:-1] - 1.0 * p[:-2, 2:]
        + 1.0 * p[2:, :-2] + 2.0 * p[2:, 1:-1] + 1.0 * p[2:, 2:]
    ) * 0.25

    # OpenGL / glTF +Y up convention: image Y increases downward, so +gy = -dH/dV
    nx = -gx * strength
    ny = gy * strength
    nz = np.ones_like(nx, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len

    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _save_and_pack_image(arr_uint8: np.ndarray, name: str, tmp_dir: str, colorspace: str = "sRGB"):
    png_path = os.path.join(tmp_dir, f"{name}.png")
    Image.fromarray(arr_uint8).save(png_path, "PNG")
    bimg = bpy.data.images.load(png_path, check_existing=False)
    bimg.name = name
    bimg.colorspace_settings.name = colorspace
    bimg.pack()
    return bimg


def _make_seeded_noise(sz: int, seed: int, blur_r: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = rng.random((sz, sz), dtype=np.float32)
    if blur_r > 0.0:
        im = Image.fromarray((n * 255.0).astype(np.uint8), mode="L").filter(
            ImageFilter.GaussianBlur(radius=blur_r)
        )
        n = np.asarray(im, dtype=np.float32) / 255.0
    return n


def make_fabric_material(
    name,
    style,
    base_rgb,
    accent_rgb,
    roughness=0.86,
    trouser_rgb=None,
    forearm_rgb=None,
    forearm_accent=None,
    tmp_dir="/tmp",
    normal_strength=0.45,
):
    """Create a studio-craft Principled BSDF with 512px packed Albedo + Normal + Roughness maps."""
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    u = xx / sz
    v = yy / sz  # 0 at top of PIL image (UV.v=1), 1 at bottom of PIL image (UV.v=0)

    bc = np.array(base_rgb, dtype=np.float32)
    ac = np.array(accent_rgb, dtype=np.float32)
    seed = abs(hash(name)) % 100000

    fine_n = _make_seeded_noise(sz, seed + 1, blur_r=0.5)
    med_n = _make_seeded_noise(sz, seed + 2, blur_r=3.2)

    albedo = np.ones((sz, sz, 3), dtype=np.float32) * bc[None, None, :]
    height = np.full((sz, sz), 0.5, dtype=np.float32)
    rough_map = np.full((sz, sz), roughness, dtype=np.float32)
    sheen = 0.14

    if style in ("pinstripe", "charcoal_wool"):
        # Authentic 2x2 diagonal wool twill weave + chalk pinstripes + subtle drape ripples
        twill = 0.5 + 0.5 * np.sin((xx + yy) * (math.tau / 4.5))
        weft = 0.5 + 0.5 * np.sin(yy * (math.tau / 3.0))
        weave = 0.65 * twill + 0.35 * weft
        drape = 0.5 + 0.5 * np.sin(u * math.tau * 5.0 + med_n * 1.8)

        albedo *= (0.91 + 0.14 * weave + 0.08 * (med_n - 0.5) + 0.05 * (drape - 0.5))[:, :, None]
        height = 0.40 + 0.30 * weave + 0.14 * fine_n + 0.16 * drape
        rough_map = roughness - 0.06 * weave + 0.05 * fine_n

        # Crisp woven chalk pinstripes (spaced every 28px with soft wool bleed)
        stripe_phase = np.mod(xx + 6.0, 28.0)
        stripe_mask = np.exp(-0.5 * ((stripe_phase - 14.0) / 1.15) ** 2)
        if style == "charcoal_wool":
            stripe_mask *= 0.62  # subtler luxury suit pinstripe for FP sleeve
        stripe_tex = stripe_mask * (0.72 + 0.28 * weft)
        albedo = albedo * (1.0 - stripe_tex[:, :, None]) + ac[None, None, :] * stripe_tex[:, :, None]
        height += 0.10 * stripe_tex
        rough_map -= 0.04 * stripe_tex
        sheen = 0.20

    elif style == "waistcoat_trousers":
        tc = np.array(trouser_rgb or accent_rgb, dtype=np.float32)
        split_v = 0.32
        # Upper waistcoat herringbone tweed weave
        zig = np.where(np.mod(np.floor(xx / 10.0), 2.0) < 1.0, xx + yy, -xx + yy)
        herring = 0.5 + 0.5 * np.sin(zig * (math.tau / 5.0))
        vest_albedo = bc[None, None, :] * (0.88 + 0.18 * herring + 0.10 * (med_n - 0.5))[:, :, None]
        vest_h = 0.42 + 0.34 * herring + 0.14 * fine_n
        vest_r = roughness - 0.05 * herring + 0.04 * fine_n

        # Lower worsted trousers with subtle vertical weave & pressed pleats
        tr_weave = 0.5 + 0.5 * np.sin(xx * (math.tau / 3.5)) * np.sin(yy * (math.tau / 5.0))
        pleat = 0.5 + 0.5 * np.sin(u * math.tau * 8.0 + med_n * 0.9)
        tr_albedo = tc[None, None, :] * (0.90 + 0.12 * tr_weave + 0.09 * (pleat - 0.5))[:, :, None]
        tr_h = 0.42 + 0.22 * tr_weave + 0.20 * pleat + 0.10 * fine_n
        tr_r = (roughness + 0.02) - 0.04 * tr_weave + 0.04 * fine_n

        is_vest = (v < split_v)[:, :, None]
        albedo = np.where(is_vest, vest_albedo, tr_albedo)
        height = np.where(v < split_v, vest_h, tr_h)
        rough_map = np.where(v < split_v, vest_r, tr_r)

        # Dark leather/tailored waistband seam between waistcoat & trousers
        band = np.exp(-0.5 * ((v - split_v) / 0.015) ** 2)
        belt_col = np.clip(tc * 0.52, 0.02, 1.0)
        albedo = albedo * (1.0 - band[:, :, None] * 0.85) + belt_col[None, None, :] * (band[:, :, None] * 0.85)
        height += 0.22 * band
        rough_map = rough_map * (1.0 - band * 0.45) + 0.45 * (band * 0.45)
        sheen = 0.18

    elif style == "velvet":
        # Rich deep wine-burgundy crushed velvet with organic plush nap & soft vertical drape (no horizontal bands!)
        plush = 0.55 * fine_n + 0.45 * med_n
        drape = 0.5 + 0.5 * np.sin(u * math.tau * 7.0 + med_n * 3.2)
        cloud = 0.5 + 0.5 * np.sin(u * math.tau * 2.0 + v * math.tau * 1.5 + med_n * 5.0)
        albedo = (
            bc[None, None, :] * (0.84 + 0.24 * cloud + 0.10 * (drape - 0.5))[:, :, None]
            + ac[None, None, :] * (0.14 * (1.0 - cloud))[:, :, None]
        )
        height = 0.38 + 0.30 * plush + 0.18 * drape + 0.14 * cloud
        rough_map = np.clip(roughness - 0.10 * cloud + 0.07 * fine_n, 0.66, 0.94)
        sheen = 0.0

    elif style == "gabardine":
        # Crisp 45-degree trench gabardine twill ribs + subtle trench weave
        twill = 0.5 + 0.5 * np.sin((xx * 1.15 + yy) * (math.tau / 6.0))
        cross = 0.5 + 0.5 * np.sin((xx - yy) * (math.tau / 14.0))
        drape = 0.5 + 0.5 * np.sin(u * math.tau * 6.0 + med_n * 1.6)
        albedo = (
            bc[None, None, :] * (0.88 + 0.16 * twill + 0.07 * (drape - 0.5))[:, :, None]
            + ac[None, None, :] * (0.14 * (1.0 - twill))[:, :, None]
        )
        height = 0.36 + 0.38 * twill + 0.10 * cross + 0.12 * fine_n + 0.10 * drape
        rough_map = np.clip(roughness - 0.07 * twill + 0.05 * fine_n, 0.72, 0.94)
        sheen = 0.16

    elif style == "linen":
        # Crisp off-white woven dress shirt warp/weft basket weave
        warp = 0.5 + 0.5 * np.sin(xx * (math.tau / 4.2))
        weft = 0.5 + 0.5 * np.sin(yy * (math.tau / 4.2))
        basket = 0.5 * warp + 0.5 * weft
        wrinkle = 0.5 + 0.5 * np.sin(v * math.tau * 4.5 + u * math.tau * 2.0 + med_n * 3.5)
        albedo = (
            bc[None, None, :] * (0.93 + 0.09 * basket + 0.05 * (wrinkle - 0.5))[:, :, None]
            + ac[None, None, :] * (0.07 * (1.0 - basket))[:, :, None]
        )
        height = 0.40 + 0.30 * basket + 0.18 * wrinkle + 0.12 * fine_n
        rough_map = np.clip(roughness - 0.05 * basket + 0.05 * fine_n, 0.74, 0.94)
        sheen = 0.15

    elif style == "owl_rolled":
        # UV.v=0 (shoulder, PIL bottom v=1.0) -> UV.v=1 (wrist, PIL top v=0.0)
        fc = np.array(forearm_rgb or (0.30, 0.21, 0.15), dtype=np.float32)
        fa = np.array(forearm_accent or (0.14, 0.095, 0.06), dtype=np.float32)
        cuff_v = 0.48  # v > 0.48 is upper linen shirt; v < 0.48 is owl feathered forearm

        # Linen upper shirt
        warp = 0.5 + 0.5 * np.sin(xx * (math.tau / 4.2))
        weft = 0.5 + 0.5 * np.sin(yy * (math.tau / 4.2))
        basket = 0.5 * warp + 0.5 * weft
        shirt_col = bc[None, None, :] * (0.91 + 0.11 * basket + 0.06 * (med_n - 0.5))[:, :, None]
        shirt_h = 0.44 + 0.28 * basket + 0.14 * fine_n
        shirt_r = np.full((sz, sz), 0.85, dtype=np.float32) - 0.04 * basket

        # Scalloped overlapping owl plumage feathers on forearm (v < cuff_v)
        f_cols = 12.0
        f_rows = 18.0
        row_idx = np.floor(v * f_rows)
        u_shift = np.mod(u * f_cols + 0.5 * np.mod(row_idx, 2.0), 1.0) - 0.5
        v_cell = np.mod(v * f_rows, 1.0)
        # Feather vane shape & micro-barbs
        dist = np.sqrt((u_shift * 1.9) ** 2 + (v_cell * 1.15) ** 2)
        scallop = np.clip(1.0 - dist, 0.0, 1.0)
        barb = 0.5 + 0.5 * np.sin((abs(u_shift) * 24.0 + v_cell * 14.0) * math.pi)
        rim = np.exp(-((dist - 0.86) / 0.10) ** 2)

        feath_col = (
            fc[None, None, :] * (0.78 + 0.34 * scallop + 0.12 * barb)[:, :, None]
            + fa[None, None, :] * (0.48 * rim + 0.22 * (1.0 - scallop))[:, :, None]
        )
        feath_h = 0.30 + 0.42 * scallop + 0.18 * barb - 0.14 * rim + 0.08 * fine_n
        feath_r = np.clip(0.84 - 0.12 * scallop + 0.06 * fine_n, 0.68, 0.94)

        is_shirt = v >= cuff_v
        albedo = np.where(is_shirt[:, :, None], shirt_col, feath_col)
        height = np.where(is_shirt, shirt_h, feath_h)
        rough_map = np.where(is_shirt, shirt_r, feath_r)

        # Rolled double cuff fold shadow crease right around cuff_v
        cuff_band = np.exp(-0.5 * ((v - cuff_v) / 0.018) ** 2)
        albedo *= (1.0 - 0.30 * cuff_band)[:, :, None]
        height += 0.28 * np.exp(-0.5 * ((v - (cuff_v + 0.022)) / 0.022) ** 2) - 0.25 * cuff_band

        # Dark stitched leather bartender sleeve garter at v in [0.62, 0.69]
        garter_mask = ((v >= 0.62) & (v <= 0.69)).astype(np.float32)
        garter_edge = (
            np.exp(-0.5 * ((v - 0.625) / 0.004) ** 2) + np.exp(-0.5 * ((v - 0.685) / 0.004) ** 2)
        )
        stitch = (0.5 + 0.5 * np.sin(xx * (math.tau / 10.0))) * garter_edge
        garter_col = ac[None, None, :] * (0.85 + 0.22 * fine_n)[:, :, None] + np.array([0.16, 0.12, 0.06])[None, None, :] * (stitch * 0.6)[:, :, None]
        albedo = albedo * (1.0 - garter_mask[:, :, None]) + garter_col * garter_mask[:, :, None]
        height = height * (1.0 - garter_mask) + (0.78 + 0.10 * fine_n + 0.08 * stitch) * garter_mask
        rough_map = rough_map * (1.0 - garter_mask) + (0.44 + 0.08 * fine_n) * garter_mask
        sheen = 0.22

    elif style == "leather_glove":
        # Vintage pebbled driving-glove leather with subtle crease sheen
        pebble = _make_seeded_noise(sz, seed + 7, blur_r=1.1)
        grain = 0.55 * pebble + 0.30 * fine_n + 0.15 * med_n
        crease = 0.5 + 0.5 * np.sin(u * math.tau * 3.0 + v * math.tau * 2.0 + med_n * 4.5)
        albedo = (
            bc[None, None, :] * (0.84 + 0.26 * grain + 0.08 * (crease - 0.5))[:, :, None]
            + ac[None, None, :] * (0.14 * (1.0 - grain))[:, :, None]
        )
        height = 0.34 + 0.44 * pebble + 0.14 * crease + 0.08 * fine_n
        rough_map = np.clip(roughness - 0.10 * grain + 0.08 * (1.0 - crease), 0.38, 0.68)
        sheen = 0.10

    # Subtle ambient-occlusion darkening at waist seam & seat edge for lower torso
    if "LowerSuit" in name:
        ao_top = 0.78 + 0.22 * np.clip(v / 0.24, 0.0, 1.0)
        ao_bot = 0.85 + 0.15 * (1.0 - np.clip((v - 0.76) / 0.24, 0.0, 1.0))
        ao = (ao_top * ao_bot)[:, :, None]
        albedo *= ao

    albedo_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    normal_u8 = height_to_normal_rgb(height.astype(np.float32), strength=3.4, tile=True)
    rough_u8 = np.clip(rough_map * 255.0, 0, 255).astype(np.uint8)

    bimg_alb = _save_and_pack_image(albedo_u8, f"{name}_Alb", tmp_dir, colorspace="sRGB")
    bimg_nrm = _save_and_pack_image(normal_u8, f"{name}_Nrm", tmp_dir, colorspace="Non-Color")
    bimg_rgh = _save_and_pack_image(rough_u8, f"{name}_Rgh", tmp_dir, colorspace="Non-Color")

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.28 if style != "leather_glove" else 0.44
    # CRITICAL: Keep Sheen Weight = 0.0! Blender 5.0's glTF exporter writes KHR_materials_sheen
    # with sheenColorFactor=[1,1,1] for any non-zero sheen, dusting materials in white flour!
    if "Sheen Weight" in bsdf.inputs:
        bsdf.inputs["Sheen Weight"].default_value = 0.0

    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = bimg_alb
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = bimg_nrm
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = normal_strength
    nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = bimg_rgh
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    return mat


def make_hand_material(name, base_rgb, roughness=0.76, hand_style="skin", tmp_dir="/tmp"):
    """Create a tactile hand/glove material with subtle packed micro-grain normal & roughness maps."""
    accent = tuple(max(0.0, c * 0.72) for c in base_rgb)
    if hand_style == "glove":
        return make_fabric_material(
            name,
            "leather_glove",
            base_rgb,
            accent,
            roughness=roughness,
            tmp_dir=tmp_dir,
            normal_strength=0.40,
        )

    sz = 256
    seed = abs(hash(name)) % 100000
    pebble = _make_seeded_noise(sz, seed + 3, blur_r=1.0)
    fine = _make_seeded_noise(sz, seed + 4, blur_r=0.4)
    bc = np.array(base_rgb, dtype=np.float32)

    if hand_style == "avian":
        # Subtle warm pebbled avian skin scale texture
        yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
        scales = 0.5 + 0.5 * np.sin(xx * (math.tau / 9.0)) * np.sin(yy * (math.tau / 7.0))
        h = 0.38 + 0.36 * scales + 0.20 * pebble
        albedo = bc[None, None, :] * (0.90 + 0.16 * scales + 0.08 * (pebble - 0.5))[:, :, None]
        n_str = 0.34
    elif hand_style == "fur":
        yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
        strands = 0.5 + 0.5 * np.sin(xx * (math.tau / 4.5) + pebble * 5.0)
        h = 0.36 + 0.38 * strands + 0.22 * fine
        albedo = bc[None, None, :] * (0.90 + 0.16 * strands + 0.08 * (pebble - 0.5))[:, :, None]
        n_str = 0.36
    else:
        h = 0.40 + 0.38 * pebble + 0.20 * fine
        albedo = bc[None, None, :] * (0.92 + 0.14 * (pebble - 0.5))[:, :, None]
        n_str = 0.28

    rough_map = np.clip(roughness - 0.06 * (h - 0.5), 0.55, 0.92)
    bimg_alb = _save_and_pack_image(np.clip(albedo * 255, 0, 255).astype(np.uint8), f"{name}_Alb", tmp_dir, "sRGB")
    bimg_nrm = _save_and_pack_image(height_to_normal_rgb(h.astype(np.float32), strength=2.8, tile=True), f"{name}_Nrm", tmp_dir, "Non-Color")
    bimg_rgh = _save_and_pack_image(np.clip(rough_map * 255, 0, 255).astype(np.uint8), f"{name}_Rgh", tmp_dir, "Non-Color")

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.28

    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = bimg_alb
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = bimg_nrm
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = n_str
    nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = bimg_rgh
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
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
# Hunyuan3D Bust Surface & PBR Material Upgrader
# ---------------------------------------------------------------------------
def _extract_pil_from_blender_image(bimg: bpy.types.Image) -> Image.Image:
    """Losslessly extract a PIL RGB image from a Blender image (packed or external)."""
    if bimg.packed_file is not None and len(bimg.packed_file.data) > 0:
        return Image.open(io.BytesIO(bytes(bimg.packed_file.data))).convert("RGB")
    if bimg.filepath and os.path.exists(bpy.path.abspath(bimg.filepath)):
        return Image.open(bpy.path.abspath(bimg.filepath)).convert("RGB")
    w, h = bimg.size[0], bimg.size[1]
    pix = np.array(bimg.pixels[:], dtype=np.float32).reshape((h, w, 4))[::-1, :, :3]
    return Image.fromarray(np.clip(pix * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def upgrade_bust_material_and_surface(bust_obj, spec, tmp_dir):
    """
    1. Gentle curvature-gated corrective Laplacian smooth on high-curvature AI-scan
       lump artifacts ONLY (2 iterations, ~0.18 factor, 1.4mm displacement cap),
       STRICTLY WITHOUT running recalc_face_normals on the full Hunyuan3D mesh!
    2. Fix Hunyuan3D Bust PBR material (Metallic=0.04, Roughness=0.78, Specular=0.25),
       enhance the 2048px albedo (rich contrast + warm depth + crisp unsharp mask),
       and generate a derived 1024px tangent-space Sobel Normal Map (Strength=0.35).
    """
    # --- A. Gentle Curvature-Gated Corrective Laplacian Smooth ---
    bm = bmesh.new()
    bm.from_mesh(bust_obj.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    for _it in range(2):
        new_cos = []
        for v in bm.verts:
            if v.is_boundary or len(v.link_edges) < 3:
                new_cos.append(v.co.copy())
                continue
            avg = Vector((0.0, 0.0, 0.0))
            elen_sum = 0.0
            n_nb = 0
            for e in v.link_edges:
                nb = e.other_vert(v)
                avg += nb.co
                elen_sum += (nb.co - v.co).length
                n_nb += 1
            if n_nb == 0:
                new_cos.append(v.co.copy())
                continue
            avg /= float(n_nb)
            mean_elen = elen_sum / float(n_nb)
            delta = avg - v.co
            dlen = delta.length
            # Curvature ratio gates smoothing toward spiky AI-scan artifacts
            ratio = dlen / (mean_elen + 1e-6)
            gate = smoothstep(0.10, 0.38, ratio)
            factor = 0.18 * (0.28 + 0.72 * gate)
            step = delta * factor
            # Hard 1.3mm cap preserves razor-sharp eyes, spectacles, cigars, beaks
            max_step = 0.0013
            if step.length > max_step:
                step = step.normalized() * max_step
            new_cos.append(v.co + step)
        for v, nc in zip(bm.verts, new_cos):
            v.co = nc

    for f in bm.faces:
        f.smooth = True

    # NEVER run bmesh.ops.recalc_face_normals(bm, faces=bm.faces) on Hunyuan3D Bust!
    bm.to_mesh(bust_obj.data)
    bm.free()
    bust_obj.data.update()

    # --- B. Bust PBR Material Fix + Albedo Enhancement + Sobel Normal Map ---
    name = spec["name"]
    for mi, mat in enumerate(bust_obj.data.materials):
        if mat is None or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue

        # Remove any bogus metallic/roughness links from raw Hunyuan3D GLB import
        for inp_name in ("Metallic", "Roughness", "Specular IOR Level", "Normal"):
            if inp_name in bsdf.inputs:
                for lnk in list(bsdf.inputs[inp_name].links):
                    nt.links.remove(lnk)

        bsdf.inputs["Metallic"].default_value = 0.04
        bsdf.inputs["Roughness"].default_value = 0.76
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.25
        # CRITICAL: Keep Sheen Weight = 0.0 so glTF never exports white KHR_materials_sheen washout!
        if "Sheen Weight" in bsdf.inputs:
            bsdf.inputs["Sheen Weight"].default_value = 0.0

        bc_inp = bsdf.inputs["Base Color"]
        tex_node = bc_inp.links[0].from_node if bc_inp.links and bc_inp.links[0].from_node.type == "TEX_IMAGE" else None
        if tex_node is None or tex_node.image is None:
            continue

        pil_orig = _extract_pil_from_blender_image(tex_node.image)

        # Gentle richness & crispness boost without distorting bust/sleeve color match
        pil_enh = ImageEnhance.Contrast(pil_orig).enhance(1.09)
        pil_enh = ImageEnhance.Color(pil_enh).enhance(1.07)
        pil_enh = pil_enh.filter(ImageFilter.UnsharpMask(radius=1.5, percent=85, threshold=3))

        # Subtle warm AO shadow richness curve in float space
        arr = np.asarray(pil_enh, dtype=np.float32) / 255.0
        lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
        # Slightly deepen micro-crevices while preserving warm highlights
        ao_curve = 0.93 + 0.09 * np.clip(lum / 0.35, 0.0, 1.0)
        arr = np.clip(arr * ao_curve[:, :, None], 0.0, 1.0)
        # Tiny warm golden shadow bias (1920s speakeasy film look)
        arr[:, :, 0] = np.clip(arr[:, :, 0] * 1.012, 0.0, 1.0)
        arr[:, :, 2] = np.clip(arr[:, :, 2] * 0.988, 0.0, 1.0)
        alb_u8 = np.clip(arr * 255.0, 0, 255).astype(np.uint8)

        bimg_alb = _save_and_pack_image(alb_u8, f"{name}_BustAlb_{mi}", tmp_dir, colorspace="sRGB")
        tex_node.image = bimg_alb

        # High-frequency 1024px Sobel Normal Map derived from enhanced albedo luminance
        pil_1k = Image.fromarray(alb_u8, mode="RGB").resize((1024, 1024), Image.LANCZOS)
        pil_1k_soft = pil_1k.filter(ImageFilter.GaussianBlur(radius=1.1))
        a1 = np.asarray(pil_1k, dtype=np.float32) / 255.0
        a2 = np.asarray(pil_1k_soft, dtype=np.float32) / 255.0
        lum_fine = 0.299 * a1[:, :, 0] + 0.587 * a1[:, :, 1] + 0.114 * a1[:, :, 2]
        lum_soft = 0.299 * a2[:, :, 0] + 0.587 * a2[:, :, 1] + 0.114 * a2[:, :, 2]
        height_1k = 0.62 * lum_fine + 0.38 * lum_soft

        nrm_u8 = height_to_normal_rgb(height_1k.astype(np.float32), strength=4.2, tile=False)
        bimg_nrm = _save_and_pack_image(nrm_u8, f"{name}_BustNrm_{mi}", tmp_dir, colorspace="Non-Color")

        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = bimg_nrm
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nrm_map.inputs["Strength"].default_value = 0.38
        nt.links.new(t_nrm.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])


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
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()


def build_lower_torso(spec, mat):
    """
    Build a sculpted, tailored seated lower torso / hips extension from
    Y=0.80m (tucked seamlessly inside the bust waist) down to Y=0.44m (chair seat),
    with subtle tailored waist cinch, jacket vent drape, and seated lap folds.
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    n_seg = 48
    n_rings = 22
    y_top = 0.80
    y_bot = 0.44

    rings = []
    for ri in range(n_rings + 1):
        t = ri / n_rings  # 0 at top (waist), 1 at bottom (chair seat)
        gy = y_top + (y_bot - y_top) * t
        # Subtle tailored waist pinch around t=0.22 then anatomical hip contour
        s_hip = math.sin(min(1.0, t * 1.15) * math.pi * 0.5)
        waist_pinch = 1.0 - 0.032 * math.exp(-((t - 0.22) / 0.16) ** 2)
        rx = (spec["waist_rx"] * (1.0 - s_hip) + spec["hip_rx"] * s_hip) * waist_pinch
        rz = (spec["waist_rz"] * (1.0 - s_hip) + spec["hip_rz"] * s_hip) * waist_pinch
        if ri == 0:
            rx *= 0.94
            rz *= 0.94
        elif ri == n_rings:
            rx *= 0.96
            rz *= 0.96

        lap_fwd = 0.050 * smoothstep(0.38, 0.95, t)
        cz = spec["waist_cz"] + lap_fwd * 0.45

        ring_verts = []
        for si in range(n_seg):
            ang = (si / n_seg) * math.tau
            cos_a = math.cos(ang)
            sin_a = math.sin(ang)

            # Subtle organic tailored fabric folds:
            # - Front lap crease fold near seated thigh break
            lap_fold = 0.0045 * math.sin(t * math.pi * 4.0) * smoothstep(0.32, 0.85, t) * max(0.0, sin_a)
            # - Gentle tailored side/back jacket drape pleats
            side_drape = 0.0038 * math.sin(ang * 4.0 + 0.5) * math.sin(t * math.pi)
            # - Subtle center-back seam indent (sin_a ~ -1)
            back_seam = -0.0030 * (max(0.0, -sin_a) ** 10.0) * math.sin(t * math.pi)
            r_mod = 1.0 + (side_drape + back_seam) / max(0.12, rx)

            gx = rx * r_mod * cos_a
            gz = cz + (rz * r_mod + lap_fold) * sin_a + (lap_fwd * max(0.0, sin_a) ** 1.5)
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


def _bm_add_box_local(bm, size_bl, center_bl, rot_mat3=None, mat_idx=0, bevel=0.0):
    """Add a beveled box in Blender coordinates with explicit material index."""
    temp = bmesh.new()
    bmesh.ops.create_cube(temp, size=1.0)
    bmesh.ops.scale(temp, vec=Vector(size_bl), verts=temp.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            temp,
            geom=list(temp.edges),
            offset=bevel,
            segments=2,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    M = Matrix.Translation(Vector(center_bl))
    if rot_mat3 is not None:
        M = M @ rot_mat3.to_4x4()
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    created = list(vmap.values())
    for f in temp.faces:
        try:
            nf = bm.faces.new([vmap[v.index] for v in f.verts])
            nf.material_index = mat_idx
            nf.smooth = True
        except ValueError:
            pass
    temp.free()
    return created


def _bm_add_cyl_local(bm, r, depth, center_bl, axis_bl, mat_idx=0, segs=16, bevel=0.0):
    """Add a small beveled cylinder/button aligned along axis_bl in Blender coordinates."""
    temp = bmesh.new()
    bmesh.ops.create_cone(
        temp,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r,
        radius2=r,
        depth=depth,
    )
    if bevel > 0.0:
        cap_edges = [e for e in temp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4]
        if cap_edges:
            bmesh.ops.bevel(
                temp,
                geom=cap_edges,
                offset=bevel,
                segments=2,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
    q = Vector((0, 0, 1)).rotation_difference(axis_bl.normalized())
    M = Matrix.Translation(Vector(center_bl)) @ q.to_matrix().to_4x4()
    bmesh.ops.transform(temp, matrix=M, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    created = list(vmap.values())
    for f in temp.faces:
        try:
            nf = bm.faces.new([vmap[v.index] for v in f.verts])
            nf.material_index = mat_idx
            nf.smooth = True
        except ValueError:
            pass
    temp.free()
    return created


def build_landlord_owl_back_details(bust_obj, spec, strap_mat, brass_mat):
    """
    Hero back-of-body tailoring upgrade for Landlord Owl (visible to player 90% of match!):
      - Contoured waistcoat back cinch-belt hugging Owl's EXACT back mesh profile (Y ~ 0.855m)
      - Sculpted antique brass rectangular cinch buckle + crossbar + double prong pins + strap tail
      - Center-back double-stitched waistcoat seam welt (Y = 0.77..1.24m)
      - Curved upper-back shoulder yoke seam arc (Y ~ 1.18m)
    """
    bust_g = np.array([[v.co.x, v.co.z, -v.co.y] for v in bust_obj.data.vertices], dtype=np.float32)

    def sample_back_z(gx, gy, fallback_z=-0.180):
        # Measure actual rearmost Z surface of the normalized bust near (gx, gy)
        mask = (np.abs(bust_g[:, 0] - gx) < 0.038) & (np.abs(bust_g[:, 1] - gy) < 0.032) & (bust_g[:, 2] < -0.04)
        pts = bust_g[mask]
        if len(pts) < 3:
            return fallback_z
        return float(np.percentile(pts[:, 2], 2))

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def add_contoured_ribbon(center_pts_g, half_w_vec_fn, half_t, mat_idx):
        """Sweep a beveled 4-corner strap along 3D glTF points hugging the back surface."""
        n = len(center_pts_g)
        rings = []
        for i, p in enumerate(center_pts_g):
            p_bl = gltf_to_bl(p)
            if i == 0:
                tang = (gltf_to_bl(center_pts_g[1]) - p_bl).normalized()
            elif i == n - 1:
                tang = (p_bl - gltf_to_bl(center_pts_g[-2])).normalized()
            else:
                tang = (gltf_to_bl(center_pts_g[i + 1]) - gltf_to_bl(center_pts_g[i - 1])).normalized()
            up_v = half_w_vec_fn(i)
            out_v = tang.cross(up_v)
            if out_v.y < 0:  # In Blender space, back (-Z glTF) is +Y!
                out_v = -out_v
            out_v.normalize()
            up_v = (up_v - tang * up_v.dot(tang)).normalized()

            hw = half_w_vec_fn(i).length
            # 6-point rounded bevel cross section
            prof = [
                (-hw, -half_t * 0.6),
                (-hw * 0.85, half_t),
                (hw * 0.85, half_t),
                (hw, -half_t * 0.6),
                (hw * 0.75, -half_t),
                (-hw * 0.75, -half_t),
            ]
            ring = [bm.verts.new(p_bl + up_v * (a / max(hw, 1e-5) * hw) + out_v * b) for a, b in prof]
            rings.append((ring, i / max(1, n - 1)))

        n_p = len(rings[0][0])
        for i in range(n - 1):
            r0, u0 = rings[i]
            r1, u1 = rings[i + 1]
            for s in range(n_p):
                sn = (s + 1) % n_p
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mat_idx
                f.smooth = True
                for lp, uv in zip(f.loops, [(u0, s / n_p), (u0, (s + 1) / n_p), (u1, (s + 1) / n_p), (u1, s / n_p)]):
                    lp[uv_layer].uv = uv
        f0 = bm.faces.new(list(reversed(rings[0][0])))
        f0.material_index = mat_idx
        f1 = bm.faces.new(rings[-1][0])
        f1.material_index = mat_idx

    # 1. Tailored Waistcoat Back Cinch-Belt (Y = 0.865m, spanning X = -0.155 .. +0.155)
    belt_y = 0.865
    xs = np.linspace(-0.155, 0.155, 19)
    zs = [sample_back_z(float(x), belt_y) - 0.005 for x in xs]
    # Smooth the sampled z-curve slightly so the strap hugs cleanly without scan ripples
    zs_s = [zs[0]] + [0.25 * zs[i - 1] + 0.5 * zs[i] + 0.25 * zs[i + 1] for i in range(1, len(zs) - 1)] + [zs[-1]]
    belt_pts = [Vector((float(x), belt_y, float(z))) for x, z in zip(xs, zs_s)]

    def belt_half_h(i):
        # Slightly wider tapered side-anchor tabs at the ends, crisp 2.6cm cinch strap across center
        t = abs(xs[i]) / 0.155
        hh = 0.0135 + 0.0045 * smoothstep(0.65, 1.0, t)
        return Vector((0.0, 0.0, hh))

    add_contoured_ribbon(belt_pts, belt_half_h, half_t=0.0055, mat_idx=0)

    # Small folded strap keeper loop + tucked cinch tail on right-of-buckle side
    tail_xs = np.linspace(0.012, 0.072, 7)
    tail_pts = [Vector((float(x), belt_y - 0.001, sample_back_z(float(x), belt_y) - 0.0115)) for x in tail_xs]
    add_contoured_ribbon(tail_pts, lambda i: Vector((0.0, 0.0, 0.0115 * (1.0 - 0.18 * (i / 6.0)))), half_t=0.0038, mat_idx=0)

    # 2. Antique Brass Cinch Buckle right at center-back (X = 0, Y = 0.865)
    bz = float(zs_s[len(zs_s) // 2]) - 0.0065
    buckle_c = gltf_to_bl((0.0, belt_y, bz))
    bw, bh, bt = 0.044, 0.036, 0.0075
    bar = 0.0065
    # Top & bottom horizontal bars (Blender X = glTF X, Blender Z = glTF Y, Blender Y = -glTF Z)
    _bm_add_box_local(bm, (bw, bt, bar), buckle_c + Vector((0, 0, bh * 0.5 - bar * 0.5)), mat_idx=1, bevel=0.0016)
    _bm_add_box_local(bm, (bw, bt, bar), buckle_c + Vector((0, 0, -bh * 0.5 + bar * 0.5)), mat_idx=1, bevel=0.0016)
    # Left, right, and center vertical bars
    _bm_add_box_local(bm, (bar, bt, bh), buckle_c + Vector((-bw * 0.5 + bar * 0.5, 0, 0)), mat_idx=1, bevel=0.0016)
    _bm_add_box_local(bm, (bar, bt, bh), buckle_c + Vector((bw * 0.5 - bar * 0.5, 0, 0)), mat_idx=1, bevel=0.0016)
    _bm_add_box_local(bm, (bar * 0.85, bt * 0.9, bh - bar), buckle_c, mat_idx=1, bevel=0.0012)
    # Double antique brass cinch prongs biting into strap
    for pz in (-0.0065, 0.0065):
        _bm_add_box_local(bm, (0.019, 0.0045, 0.0038), buckle_c + Vector((0.009, 0.002, pz)), mat_idx=1, bevel=0.0008)
    # Side brass rivets anchoring the cinch belt into the waistcoat side seams
    for sx in (-1.0, 1.0):
        rx_p = sx * 0.146
        rz_p = sample_back_z(rx_p, belt_y) - 0.007
        _bm_add_cyl_local(
            bm, 0.0065, 0.005,
            gltf_to_bl((rx_p, belt_y, rz_p)),
            Vector((sx * 0.45, 0.89, 0.0)),
            mat_idx=1, segs=12, bevel=0.0012,
        )

    # 3. Subtle Savile-Row Center-Back Tailoring Seam Welt (Y = 0.77 .. 1.24)
    ys_seam = np.linspace(0.77, 1.24, 19)
    zs_seam = [sample_back_z(0.0, float(y)) - 0.0042 for y in ys_seam]
    for _ in range(2):
        zs_seam = [zs_seam[0]] + [0.25 * zs_seam[i - 1] + 0.5 * zs_seam[i] + 0.25 * zs_seam[i + 1] for i in range(1, len(zs_seam) - 1)] + [zs_seam[-1]]
    seam_pts = [Vector((0.0, float(y), float(z))) for y, z in zip(ys_seam, zs_seam)]
    add_contoured_ribbon(seam_pts, lambda i: Vector((0.0032, 0.0, 0.0)), half_t=0.0026, mat_idx=0)

    # 4. Subtle Upper-Back Curved Shoulder Yoke Seam Arc (Y ~ 1.18m, smooth parabolic Z fit so zero dips!)
    xs_yoke = np.linspace(-0.145, 0.145, 19)
    ys_yoke = [1.180 - 0.018 * ((float(x) / 0.145) ** 2) for x in xs_yoke]
    zs_yoke_raw = [sample_back_z(float(x), gy) - 0.0046 for x, gy in zip(xs_yoke, ys_yoke)]
    # Fit smooth symmetric quadratic to sampled Z so seam hugs flush without dipping into scan dimples
    coef = np.polyfit(xs_yoke, zs_yoke_raw, 2)
    zs_yoke = [min(zr, float(np.polyval(coef, x)) - 0.0015) for x, zr in zip(xs_yoke, zs_yoke_raw)]
    for _ in range(2):
        zs_yoke = [zs_yoke[0]] + [0.25 * zs_yoke[i - 1] + 0.5 * zs_yoke[i] + 0.25 * zs_yoke[i + 1] for i in range(1, len(zs_yoke) - 1)] + [zs_yoke[-1]]
    yoke_pts = [Vector((float(x), float(y), float(z))) for x, y, z in zip(xs_yoke, ys_yoke, zs_yoke)]
    add_contoured_ribbon(yoke_pts, lambda i: Vector((0.0, 0.0, 0.0030)), half_t=0.0025, mat_idx=0)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("landlord-owl_BackTailoring_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(strap_mat)
    mesh.materials.append(brass_mat)

    obj = bpy.data.objects.new("OwlBackTailoring", mesh)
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
                         mat_idx=0, n_seg=10, n_rings=4, knuckle_swell=0.0):
    """Add a smooth rounded phalanx segment with optional subtle joint knuckle swell."""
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

    p_tip0 = p_start - t_dir * (r_start * 0.60)
    v_tip0 = bm.verts.new(p_tip0)
    created_verts.append(v_tip0)

    for i in range(n_rings + 1):
        f = i / n_rings
        center = p_start.lerp(p_end, f)
        r = r_start * (1.0 - f) + r_end * f
        if knuckle_swell > 0.0:
            # Slight anatomical joint fullness at ends & subtle waist mid-phalanx
            r *= 1.0 + knuckle_swell * (math.cos(f * math.tau) * 0.5 + 0.5) * 0.5
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            pt = center + (n_dir * math.cos(ang) + b_dir * math.sin(ang)) * r
            v = bm.verts.new(pt)
            ring.append(v)
            created_verts.append(v)
        ring_list.append((ring, f))

    p_tip1 = p_end + t_dir * (r_end * 0.70)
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


def build_arm_and_hand(spec, side_sign, sleeve_mat, cuff_mat, hand_mat, brass_mat):
    """
    Build a studio-craft articulated tailored arm with:
      - Sculpted shoulder seam ridge & armhole fabric gathers
      - 3-4 distinct diagonal inner-elbow compression creases + outer-elbow tautness
      - Soft wrist cuff gathers (or crisp 2-tier rolled bartender cuff + raised garter on Owl)
      - Tailored jacket sleeve buttons & antique brass cufflink on suited characters
      - Refined 3-phalanx articulated hand (gloved pintucks on Foxy, gold pinky ring on Don Porky)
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

    inward_dir = Vector((-side_sign, 0.0, 0.0))
    p_socket = p_sh + inward_dir * (r_sh * 0.78) + Vector((0.0, 0.0, r_sh * 0.14))

    n_sleeve_rings = 40
    n_seg = 32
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

        # Sculpted bartender leather sleeve garter & thick folded rolled linen cuff on Landlord Owl
        if spec.get("rolled_forearm"):
            if 0.30 <= t <= 0.385:
                g_u = (t - 0.30) / 0.085
                r *= 1.0 + 0.06 * math.sin(g_u * math.pi)
            if 0.42 <= t <= 0.54:
                c_u = (t - 0.42) / 0.12
                # Crisp 2-tier double-rolled linen cuff fold overhanging feathered forearm!
                roll = (max(0.0, math.sin(c_u * math.pi)) ** 0.65) + 0.25 * math.sin(c_u * math.tau)
                r *= 1.0 + 0.18 * max(0.0, roll)
            elif 0.54 < t <= 0.60:
                # Subtle tuck right below the rolled cuff into the feathered forearm
                r *= 0.94 + 0.06 * ((t - 0.54) / 0.06)

        pts.append(p)
        radii.append(r)

    frames = _parallel_transport_frames(pts, init_up=Vector((0, 0, 1)))

    # Compute exact inner-elbow bend vector in Blender space for authentic compression folds
    elbow_in_dir = ((p_sh - p_el).normalized() + (p_wr - p_el).normalized()).normalized()

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    w_layer = bm.verts.layers.float.new("arm_param")

    sleeve_rings = []
    v_sh_cap = bm.verts.new(p_socket + inward_dir * (r_sh * 0.18))
    v_sh_cap[w_layer] = 0.0

    for pt, rad, (t_vec, n_vec, b_vec), t_val in zip(pts, radii, frames, ts):
        side_axis = t_vec.cross(elbow_in_dir)
        if side_axis.length > 1e-5:
            side_axis.normalize()
        else:
            side_axis = b_vec

        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            ca = math.cos(ang)
            sa = math.sin(ang)
            r_dir = (n_vec * ca + b_vec * sa).normalized()

            inner_dot = r_dir.dot(elbow_in_dir)
            side_dot = r_dir.dot(side_axis)

            fold_mod = 0.0
            # 1. Deltoid shoulder seam ridge & armhole fabric gather
            if 0.06 <= t_val <= 0.28:
                su = (t_val - 0.06) / 0.22
                s_env = math.sin(su * math.pi)
                seam_ridge = 0.030 * math.exp(-((t_val - 0.13) / 0.025) ** 2)
                gather_sh = 0.024 * s_env * math.sin(5.0 * ang + side_sign * 0.7)
                fold_mod += seam_ridge + gather_sh

            # 2. Inner-elbow diagonal compression creases (3-4 distinct angled folds!)
            if 0.35 <= t_val <= 0.65:
                eu = (t_val - 0.35) / 0.30
                e_env = max(0.0, math.sin(eu * math.pi)) ** 1.25
                in_mask = smoothstep(-0.10, 0.72, inner_dot)
                out_mask = smoothstep(-0.10, 0.72, -inner_dot)
                # Diagonal angled crease wave pinching into the inner crook of the elbow
                phase = (t_val - 0.50) * 38.0 + side_sign * side_dot * 2.4
                inner_creases = -0.082 * e_env * in_mask * (0.42 + 0.58 * math.cos(phase))
                # Subtle taut bony outer-elbow pull
                outer_taut = 0.030 * e_env * out_mask
                fold_mod += inner_creases + outer_taut

            # 3. Soft forearm wrist cuff gather folds
            if 0.74 <= t_val <= 0.97:
                cu = (t_val - 0.74) / 0.23
                c_env = math.sin(cu * math.pi)
                if spec.get("rolled_forearm"):
                    # Subtle feathered contour tapering cleanly into wrist
                    fold_mod += 0.016 * c_env * math.sin(7.0 * ang + t_val * 6.0)
                else:
                    fold_mod += 0.028 * c_env * math.sin(6.0 * ang + t_val * 4.5)
                    # Crisp jacket sleeve hem lip right before the ivory cuff
                    fold_mod += 0.022 * smoothstep(0.92, 0.99, t_val)

            rx_local = rad * (1.05 + fold_mod)
            ry_local = rad * (0.94 + fold_mod)
            pos = pt + n_vec * (ca * rx_local) + b_vec * (sa * ry_local)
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
    hand_outward = -hand_inward

    # Material slots: 0=sleeve, 1=cuff, 2=hand, 3=brass/gold
    if spec["has_cuff"]:
        cuff_len = 0.030
        cuff_r = r_wr * 0.89
        cuff_rings = []
        for cf in (0.0, 0.25, 0.65, 1.0):
            cp = p_wr + hand_fwd * (-0.008 + cf * cuff_len)
            cr = cuff_r * (1.03 if cf < 0.4 else 0.97)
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
        palm_origin = p_wr + hand_fwd * 0.017

        # Brass Cufflink + 2 Jacket Sleeve Buttons on suited characters!
        if spec.get("has_cufflinks"):
            # Cufflink stud on outer edge of ivory shirt cuff
            cl_pos = p_wr + hand_fwd * 0.010 + hand_outward * (cuff_r * 1.06) - hand_up * (cuff_r * 0.14)
            v_cl = _bm_add_cyl_local(bm, 0.0068, 0.0048, cl_pos, hand_outward, mat_idx=3, segs=12, bevel=0.0012)
            for v in v_cl:
                v[w_layer] = 0.99
            # 2 small tailored sleeve buttons along outer-lower jacket wrist edge
            for b_idx, bt_off in enumerate((-0.022, -0.040)):
                b_pos = p_wr + hand_fwd * bt_off + hand_outward * (r_wr * 1.02) - hand_up * (r_wr * 0.28)
                v_btn = _bm_add_cyl_local(bm, 0.0056, 0.0036, b_pos, (hand_outward * 0.85 - hand_up * 0.52).normalized(), mat_idx=3, segs=12, bevel=0.001)
                for v in v_btn:
                    v[w_layer] = 0.88 + 0.03 * (1 - b_idx)
    else:
        f_sl_end = bm.faces.new(sleeve_rings[-1][0])
        f_sl_end.material_index = 0
        palm_origin = p_wr + hand_fwd * 0.002

        # Landlord Owl: small brass bartender sleeve garter clasp on outer upper arm!
        if spec.get("rolled_forearm"):
            g_idx = int(round(0.34 * n_sleeve_rings))
            g_pt = pts[g_idx]
            g_rad = radii[g_idx]
            out_arm = Vector((side_sign, 0.0, 0.0))
            v_clasp = _bm_add_box_local(
                bm, (0.006, 0.018, 0.016),
                g_pt + out_arm * (g_rad * 1.02),
                mat_idx=3, bevel=0.0014,
            )
            for v in v_clasp:
                v[w_layer] = 0.34

    # Refined Sculpted Hand: Contoured Arched Palm (w/ thenar pad & dorsal knuckles) + 3-Phalanx Fingers
    hs = spec["hand_scale"]
    palm_len = 0.060 * hs
    palm_w = 0.039 * hs
    palm_h = 0.019 * hs

    palm_rings = []
    n_p_seg = 20
    for pi in range(8):
        pf = pi / 7.0
        arch_z = -0.0065 * hs * (pf ** 2)
        pc = palm_origin + hand_fwd * (pf * palm_len) + hand_up * arch_z
        w_scale = 0.70 + 0.36 * math.sin(pf * math.pi * 0.74)
        h_scale = 0.96 - 0.16 * pf
        pring = []
        for s in range(n_p_seg):
            ang = (s / n_p_seg) * math.tau
            cu = math.cos(ang)  # +1 dorsal (back of hand), -1 palmar (inside palm)
            si = math.sin(ang)  # +1 thumb/inward side, -1 pinky/outward side
            if cu < 0:
                cu *= 0.76
            # Subtle thenar (thumb-base) fleshy pad on palmar-inward base
            thenar = 0.0055 * hs * smoothstep(0.10, 0.55, pf) * (1.0 - smoothstep(0.55, 0.92, pf)) * max(0.0, si) * max(0.0, -cu)
            # Subtle dorsal knuckle swells near distal palm (pf ~ 0.88)
            knuckle = 0.0032 * hs * smoothstep(0.68, 0.96, pf) * max(0.0, cu) * (0.5 + 0.5 * math.cos(si * math.pi * 3.5))
            pos = (
                pc
                + hand_up * (cu * palm_h * h_scale + knuckle - thenar)
                + hand_inward * (si * palm_w * w_scale + thenar * 0.4)
            )
            v = bm.verts.new(pos)
            v[w_layer] = 1.06 + 0.16 * pf
            pring.append(v)
        palm_rings.append((pring, pf))

    for pi in range(len(palm_rings) - 1):
        ra, va = palm_rings[pi]
        rb, vb = palm_rings[pi + 1]
        for s in range(n_p_seg):
            sn = (s + 1) % n_p_seg
            f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
            f.material_index = 2
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_p_seg, va), ((s + 1) / n_p_seg, va), ((s + 1) / n_p_seg, vb), (s / n_p_seg, vb)]):
                lp[uv_layer].uv = uv

    f_p0 = bm.faces.new(list(reversed(palm_rings[0][0])))
    f_p0.material_index = 2
    f_p1 = bm.faces.new(palm_rings[-1][0])
    f_p1.material_index = 2

    # Madame Foxy vintage dark leather driving gloves: 3 fine stitched dorsal pintuck ridges!
    if spec.get("hand_style") == "glove":
        for lat_p in (-0.34, 0.0, 0.34):
            p0 = palm_origin + hand_fwd * (palm_len * 0.16) + hand_inward * (lat_p * palm_w * 0.72) + hand_up * (palm_h * 0.92)
            p1 = palm_origin + hand_fwd * (palm_len * 0.82) + hand_inward * (lat_p * palm_w * 0.86) + hand_up * (palm_h * 0.74)
            vp = _add_tapered_capsule(bm, uv_layer, p0, p1, 0.0022 * hs, 0.0018 * hs, mat_idx=2, n_seg=6, n_rings=2)
            for v in vp:
                v[w_layer] = 1.16

    # 4 Articulated 3-Phalanx Fingers (proximal -> middle -> distal w/ subtle knuckle swells)
    finger_specs = [
        (+0.72, 0.96, 0.0098, 20.0, 38.0, 56.0),  # Index
        (+0.24, 1.06, 0.0102, 24.0, 44.0, 62.0),  # Middle
        (-0.24, 0.98, 0.0096, 28.0, 48.0, 66.0),  # Ring
        (-0.72, 0.80, 0.0086, 32.0, 52.0, 70.0),  # Pinky
    ]
    knuckle_base = palm_origin + hand_fwd * (palm_len * 0.94) - hand_up * (0.005 * hs)

    for fi, (lat, l_sc, r_f, c1_deg, c2_deg, c3_deg) in enumerate(finger_specs):
        f_rad = r_f * hs
        f_len1 = 0.024 * hs * l_sc
        f_len2 = 0.017 * hs * l_sc
        f_len3 = 0.013 * hs * l_sc
        splay = hand_inward * (lat * 0.075)
        k_pos = knuckle_base + hand_inward * (lat * palm_w * 0.92) + hand_fwd * (0.004 * hs * (1.0 - abs(lat)))

        a1 = math.radians(c1_deg)
        dir1 = (hand_fwd * math.cos(a1) - hand_up * math.sin(a1) + splay).normalized()
        p_j1 = k_pos + dir1 * f_len1

        a2 = math.radians(c2_deg)
        dir2 = (hand_fwd * math.cos(a2) - hand_up * math.sin(a2) + splay * 0.5).normalized()
        p_j2 = p_j1 + dir2 * f_len2

        a3 = math.radians(c3_deg)
        dir3 = (hand_fwd * math.cos(a3) - hand_up * math.sin(a3) + splay * 0.25).normalized()
        p_tip = p_j2 + dir3 * f_len3

        v1 = _add_tapered_capsule(bm, uv_layer, k_pos, p_j1, f_rad, f_rad * 0.88, mat_idx=2, n_seg=10, n_rings=3, knuckle_swell=0.10)
        v2 = _add_tapered_capsule(bm, uv_layer, p_j1, p_j2, f_rad * 0.86, f_rad * 0.76, mat_idx=2, n_seg=10, n_rings=3, knuckle_swell=0.08)
        v3 = _add_tapered_capsule(bm, uv_layer, p_j2, p_tip, f_rad * 0.74, f_rad * 0.58, mat_idx=2, n_seg=10, n_rings=2)
        for v in v1 + v2 + v3:
            v[w_layer] = 1.25

        # Don Porky's chunky mob-boss gold pinky signet ring (fi == 3 on Right hand!)
        if spec.get("has_ring") and side_sign < 0 and fi == 3:
            r_pos = k_pos.lerp(p_j1, 0.36)
            vr = _add_tapered_capsule(
                bm, uv_layer,
                r_pos - dir1 * (0.0038 * hs),
                r_pos + dir1 * (0.0038 * hs),
                f_rad * 1.26, f_rad * 1.26,
                mat_idx=3, n_seg=14, n_rings=2,
            )
            # Flat signet bezel on dorsal face of pinky ring
            v_sig = _bm_add_box_local(
                bm, (0.0075 * hs, 0.0085 * hs, 0.0038 * hs),
                r_pos + hand_up * (f_rad * 1.22),
                mat_idx=3, bevel=0.0008,
            )
            for v in vr + v_sig:
                v[w_layer] = 1.25

    # Opposable Thumb
    t_rad = 0.0114 * hs
    t_base = palm_origin + hand_fwd * (palm_len * 0.28) + hand_inward * (palm_w * 0.82) - hand_up * (0.004 * hs)
    t_dir1 = (hand_fwd * 0.68 + hand_inward * 0.64 - hand_up * 0.35).normalized()
    t_mid = t_base + t_dir1 * (0.027 * hs)
    t_dir2 = (hand_fwd * 0.82 + hand_inward * 0.36 - hand_up * 0.44).normalized()
    t_tip = t_mid + t_dir2 * (0.023 * hs)

    vt1 = _add_tapered_capsule(bm, uv_layer, t_base, t_mid, t_rad, t_rad * 0.88, mat_idx=2, n_seg=10, n_rings=3, knuckle_swell=0.08)
    vt2 = _add_tapered_capsule(bm, uv_layer, t_mid, t_tip, t_rad * 0.86, t_rad * 0.66, mat_idx=2, n_seg=10, n_rings=3)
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
    mesh.materials.append(brass_mat)

    obj = bpy.data.objects.new(f"Arm_{side_tag}", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, param_list


# ---------------------------------------------------------------------------
# Dedicated First-Person Right Forearm & Gloved Revolver Hand (`fp_revolver_arm.glb`)
# ---------------------------------------------------------------------------
def _add_finger_chain(bm, uv_layer, pts_gltf, radii, mat_idx=2, n_seg=12):
    """Build a continuous smooth multi-joint finger wrapped smoothly around 3D glTF points."""
    pts_bl = [gltf_to_bl(p) for p in pts_gltf]
    # Subdivide each bone segment slightly for smooth joint curvature
    dense_pts = []
    dense_r = []
    n_joints = len(pts_bl)
    for i in range(n_joints - 1):
        sub = 4
        for k in range(sub):
            t = k / sub
            p = pts_bl[i].lerp(pts_bl[i + 1], t)
            r = radii[i] * (1.0 - t) + radii[i + 1] * t
            # Slight anatomical knuckle swell right at joints (t near 0)
            if i > 0 and k == 0:
                r *= 1.07
            dense_pts.append(p)
            dense_r.append(r)
    dense_pts.append(pts_bl[-1])
    dense_r.append(radii[-1])

    frames = _parallel_transport_frames(dense_pts, init_up=Vector((0, 0, 1)))
    rings = []
    for idx, (pt, rad, (t_vec, n_vec, b_vec)) in enumerate(zip(dense_pts, dense_r, frames)):
        ring = []
        v_coord = idx / max(1, len(dense_pts) - 1)
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            pos = pt + (n_vec * math.cos(ang) + b_vec * math.sin(ang)) * rad
            ring.append(bm.verts.new(pos))
        rings.append((ring, v_coord))

    # Rounded start & tip caps
    t0 = frames[0][0]
    t1 = frames[-1][0]
    v_cap0 = bm.verts.new(dense_pts[0] - t0 * (dense_r[0] * 0.55))
    v_cap1 = bm.verts.new(dense_pts[-1] + t1 * (dense_r[-1] * 0.72))

    for s in range(n_seg):
        sn = (s + 1) % n_seg
        f = bm.faces.new((v_cap0, rings[0][0][sn], rings[0][0][s]))
        f.material_index = mat_idx
        f.smooth = True

    for i in range(len(rings) - 1):
        ra, va = rings[i]
        rb, vb = rings[i + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_seg, va), ((s + 1) / n_seg, va), ((s + 1) / n_seg, vb), (s / n_seg, vb)]):
                lp[uv_layer].uv = uv

    rl = rings[-1][0]
    for s in range(n_seg):
        sn = (s + 1) % n_seg
        f = bm.faces.new((rl[s], rl[sn], v_cap1))
        f.material_index = mat_idx
        f.smooth = True


def build_fp_revolver_arm(out_path, tmp_dir):
    """
    Build dedicated high-detail first-person RIGHT forearm + vintage leather
    driving glove gripping `revolver.glb` right around origin `(0, 0, 0)`!

    Coordinate convention (glTF Y-up meters):
      - Origin `(0, 0, 0)` = exact center of `revolver.glb`'s rosewood grip!
      - Barrel points along `+Z`, top sights along `+Y`, outer right hand is `-X`.
      - When Godot mounts `revolver.glb` as a child of `fp_revolver_arm.glb`:
            revolver.position = Vector3(0.0, 0.095, 0.102)
            revolver.rotation = Vector3.ZERO
        the rosewood grip sits flush inside the curled leather fingers, the index
        finger rests squarely on the brass trigger inside the trigger guard, and
        the thumb wraps naturally over the upper-left frame below the cylinder!
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)

    sleeve_mat = make_fabric_material(
        "FP_SuitSleeveMat",
        "charcoal_wool",
        (0.115, 0.120, 0.132),
        (0.245, 0.255, 0.275),
        roughness=0.84,
        tmp_dir=tmp_dir,
        normal_strength=0.50,
    )
    cuff_mat = make_fabric_material(
        "FP_ShirtCuffMat",
        "linen",
        (0.875, 0.850, 0.795),
        (0.750, 0.720, 0.665),
        roughness=0.82,
        tmp_dir=tmp_dir,
        normal_strength=0.38,
    )
    glove_mat = make_fabric_material(
        "FP_LeatherGloveMat",
        "leather_glove",
        (0.155, 0.072, 0.036),
        (0.078, 0.034, 0.016),
        roughness=0.46,
        tmp_dir=tmp_dir,
        normal_strength=0.48,
    )
    brass_mat = make_simple_material("FP_AntiqueBrassMat", (0.85, 0.65, 0.24), roughness=0.22, metallic=0.94, specular=0.65)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # --- 1. Tailored Dark Charcoal Wool Suit Sleeve (forearm back to Z = -0.49m) ---
    # Forearm extends backward & slightly downward/outward from wrist (-0.022, -0.022, -0.108)
    n_sl = 32
    n_seg = 36
    sl_p0 = gltf_to_bl((-0.070, -0.105, -0.495))  # rear forearm (near elbow)
    sl_p1 = gltf_to_bl((-0.044, -0.062, -0.285))  # mid forearm
    sl_p2 = gltf_to_bl((-0.020, -0.022, -0.110))  # suit jacket wrist opening

    sl_pts = [_eval_bezier_quad(sl_p0, sl_p1, sl_p2, i / n_sl) for i in range(n_sl + 1)]
    sl_frames = _parallel_transport_frames(sl_pts, init_up=Vector((0, 0, 1)))

    sl_rings = []
    for i, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(sl_pts, sl_frames)):
        t = i / n_sl
        rad = 0.078 * (1.0 - t) + 0.056 * t
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Crisp tailored drapery creases gathering softly toward wrist cuff
            gather = 0.032 * math.sin(t * math.pi) * math.sin(6.0 * ang + t * 5.0)
            cuff_lip = 0.028 * smoothstep(0.90, 1.0, t)
            rx = rad * (0.94 + gather + cuff_lip)  # vertical height in wrist frame
            ry = rad * (1.06 + gather + cuff_lip)  # lateral width
            pos = pt + n_vec * (ca * rx) + b_vec * (sa * ry)
            ring.append(bm.verts.new(pos))
        sl_rings.append((ring, t))

    for i in range(n_sl):
        r0, v0 = sl_rings[i]
        r1, v1 = sl_rings[i + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = 0
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_seg, v0), ((s + 1) / n_seg, v0), ((s + 1) / n_seg, v1), (s / n_seg, v1)]):
                lp[uv_layer].uv = uv

    # Cap sleeve rear & add inner cuff-thickness return lip at sleeve opening
    f_sl_back = bm.faces.new(list(reversed(sl_rings[0][0])))
    f_sl_back.material_index = 0
    f_sl_front = bm.faces.new(sl_rings[-1][0])
    f_sl_front.material_index = 0

    # 3 Tailored Brass/Horn Jacket Sleeve Buttons along outer-lower wrist edge (-X, -Y)
    for b_idx, (gx, gy, gz) in enumerate([
        (-0.077, -0.044, -0.132),
        (-0.080, -0.049, -0.156),
        (-0.083, -0.054, -0.180),
    ]):
        _bm_add_cyl_local(
            bm, 0.0075, 0.0045,
            gltf_to_bl((gx, gy, gz)),
            gltf_to_bl((-0.90, -0.42, 0.0)),
            mat_idx=3, segs=14, bevel=0.0014,
        )

    # --- 2. Crisp Ivory Linen Shirt Cuff + Octagonal Antique Brass Cufflink ---
    cuff_pts = [
        gltf_to_bl((-0.021, -0.022, -0.120)),
        gltf_to_bl((-0.019, -0.019, -0.100)),
        gltf_to_bl((-0.018, -0.016, -0.076)),
    ]
    cuff_frames = _parallel_transport_frames(cuff_pts, init_up=Vector((0, 0, 1)))
    cuff_rings = []
    for ci, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(cuff_pts, cuff_frames)):
        r_c = 0.0485 if ci < 2 else 0.0468
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            pos = pt + n_vec * (ca * r_c * 0.90) + b_vec * (sa * r_c * 1.06)
            ring.append(bm.verts.new(pos))
        cuff_rings.append((ring, ci / 2.0))

    for ci in range(len(cuff_rings) - 1):
        ra, va = cuff_rings[ci]
        rb, vb = cuff_rings[ci + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
            f.material_index = 1
            f.smooth = True
            for lp, uv in zip(f.loops, [(s / n_seg, va), ((s + 1) / n_seg, va), ((s + 1) / n_seg, vb), (s / n_seg, vb)]):
                lp[uv_layer].uv = uv
    f_cf_front = bm.faces.new(cuff_rings[-1][0])
    f_cf_front.material_index = 1

    # Sleek Octagonal Antique Brass Cufflink on outer (-X) cuff edge!
    _bm_add_cyl_local(
        bm, 0.0105, 0.0065,
        gltf_to_bl((-0.068, -0.022, -0.094)),
        gltf_to_bl((-0.96, -0.24, 0.0)),
        mat_idx=3, segs=8, bevel=0.0018,
    )

    # --- 3. Vintage Dark-Brown Leather Driving Glove: Wrist + Sculpted Wrapping Palm ---
    # Glove wrist cuff tucked cleanly inside ivory shirt cuff -> wraps seamlessly around grip backstrap & right side!
    # Remember: revolver grip at origin spans x in [-0.027, +0.027], y in [-0.079, +0.090], z in [-0.055, +0.044].
    # Right hand palm sits on the BACK (-Z) and RIGHT (-X) of the rosewood grip!
    palm_stations = [
        # (center_gltf, rx_x, ry_y, rz_z) — contoured loft from glove wrist -> right metacarpal palm
        ((-0.019, -0.015, -0.088), 0.039, 0.038, 0.000),  # inside ivory cuff
        ((-0.023, -0.012, -0.062), 0.036, 0.043, 0.000),  # glove wrist
        ((-0.028, -0.006, -0.036), 0.027, 0.049, 0.000),  # heel of palm hugging backstrap (-Z)
        ((-0.035, -0.006, -0.010), 0.020, 0.053, 0.000),  # mid right palm hugging right grip panel (-X)
        ((-0.037, -0.010, +0.017), 0.017, 0.049, 0.000),  # knuckle bridge along right grip edge
        ((-0.034, -0.014, +0.032), 0.014, 0.042, 0.000),  # distal knuckle ridge
    ]
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h, _) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Flatten inner palm surface slightly where it presses snugly against the rosewood grip (+X side)
            dx = ca * rx_w
            if si >= 2 and ca > 0:
                dx *= 0.62
            dy = sa * ry_h
            # Slight dorsal arch along back of hand (-X)
            dz = 0.006 * max(0.0, -ca) * math.sin(tf * math.pi)
            ring.append(bm.verts.new(gltf_to_bl((cx + dx, cy + dy, cz + dz))))
        p_rings.append((ring, tf))

    for si in range(len(p_rings) - 1):
        r0, v0 = p_rings[si]
        r1, v1 = p_rings[si + 1]
        for j in range(n_pseg):
            nj = (j + 1) % n_pseg
            f = bm.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
            f.material_index = 2
            f.smooth = True
            for lp, uv in zip(f.loops, [(j / n_pseg, v0), ((j + 1) / n_pseg, v0), ((j + 1) / n_pseg, v1), (j / n_pseg, v1)]):
                lp[uv_layer].uv = uv

    f_g0 = bm.faces.new(list(reversed(p_rings[0][0])))
    f_g0.material_index = 2
    f_g1 = bm.faces.new(p_rings[-1][0])
    f_g1.material_index = 2

    # Thumb-web / high-backstrap leather saddle wrapping neatly behind the revolver tang
    web_pts = [
        (-0.028, +0.022, -0.056),
        (-0.022, +0.044, -0.038),
        (-0.006, +0.056, -0.028),
        (+0.016, +0.058, -0.022),
    ]
    _add_finger_chain(bm, uv_layer, web_pts, [0.024, 0.022, 0.020, 0.018], mat_idx=2, n_seg=12)

    # 3 Vintage Stitched Dorsal Glove Pintuck Ridges along outer right back of glove (-X)
    for dy_p in (-0.022, 0.0, +0.022):
        _add_finger_chain(
            bm, uv_layer,
            [(-0.049, -0.010 + dy_p * 0.7, -0.050), (-0.055, -0.008 + dy_p, -0.012), (-0.052, -0.011 + dy_p, +0.018)],
            [0.0028, 0.0030, 0.0024],
            mat_idx=2, n_seg=8,
        )

    # Small brass snap button on the underside of the leather driving-glove wrist
    _bm_add_cyl_local(
        bm, 0.0065, 0.0040,
        gltf_to_bl((-0.020, -0.054, -0.068)),
        gltf_to_bl((0.0, -1.0, 0.0)),
        mat_idx=3, segs=12, bevel=0.0012,
    )

    # --- 4. Curled Gripping Fingers Wrapped Precisely Around `revolver.glb` Rosewood Grip ---
    # Middle Finger: wraps right below trigger guard (y ~ -0.012), across grip front (z ~ +0.048), onto left grip (+X)
    _add_finger_chain(
        bm, uv_layer,
        [
            (-0.042, -0.006, +0.024),  # knuckle
            (-0.032, -0.014, +0.050),  # outer front wrap
            (+0.002, -0.018, +0.054),  # across frontstrap (clear of trigger guard!)
            (+0.036, -0.017, +0.038),  # left front corner
            (+0.039, -0.014, +0.006),  # fingertip curled firmly onto left rosewood scale!
        ],
        [0.0155, 0.0145, 0.0138, 0.0128, 0.0112],
        mat_idx=2, n_seg=12,
    )

    # Ring Finger: wraps snugly below middle finger (y ~ -0.042)
    _add_finger_chain(
        bm, uv_layer,
        [
            (-0.043, -0.034, +0.015),
            (-0.033, -0.042, +0.042),
            (+0.002, -0.045, +0.046),
            (+0.037, -0.043, +0.029),
            (+0.039, -0.039, -0.002),
        ],
        [0.0148, 0.0140, 0.0132, 0.0122, 0.0108],
        mat_idx=2, n_seg=12,
    )

    # Pinky Finger: wraps snugly around lower grip right above brass buttcap (y ~ -0.068)
    _add_finger_chain(
        bm, uv_layer,
        [
            (-0.040, -0.060, +0.004),
            (-0.030, -0.066, +0.030),
            (+0.002, -0.069, +0.035),
            (+0.035, -0.067, +0.018),
            (+0.036, -0.063, -0.012),
        ],
        [0.0132, 0.0124, 0.0118, 0.0108, 0.0095],
        mat_idx=2, n_seg=12,
    )

    # Index Finger (Trigger Finger!): extends along right side of frame, curves cleanly INSIDE
    # the trigger guard window (y in [+0.014, +0.048]) onto the curved brass trigger blade!
    _add_finger_chain(
        bm, uv_layer,
        [
            (-0.039, +0.035, +0.024),  # index knuckle
            (-0.036, +0.042, +0.066),  # proximal phalanx along right side of frame
            (-0.022, +0.040, +0.104),  # bends cleanly INSIDE trigger guard window above guard bar!
            (+0.004, +0.034, +0.102),  # gloved fingertip poised squarely on curved brass trigger!
        ],
        [0.0142, 0.0128, 0.0114, 0.0100],
        mat_idx=2, n_seg=12,
    )

    # Thumb: arches over high backstrap web & rests forward along left frame just below the cylinder!
    _add_finger_chain(
        bm, uv_layer,
        [
            (+0.014, +0.058, -0.024),  # thumb base exiting web
            (+0.038, +0.066, -0.002),  # thumb MCP wrapping left upper grip
            (+0.043, +0.064, +0.032),  # thumb IP along left frame
            (+0.041, +0.056, +0.062),  # thumb tip poised along left frame below cylinder!
        ],
        [0.0175, 0.0160, 0.0146, 0.0125],
        mat_idx=2, n_seg=12,
    )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("FP_RevolverArm_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(glove_mat)
    mesh.materials.append(brass_mat)

    arm_obj = bpy.data.objects.new("FP_RevolverArm", mesh)
    bpy.context.scene.collection.objects.link(arm_obj)

    # Helper Empty indicating exact child mount point for revolver.glb!
    mount_empty = bpy.data.objects.new("RevolverMount", None)
    mount_empty.empty_display_type = "PLAIN_AXES"
    mount_empty.empty_display_size = 0.05
    mount_empty.location = gltf_to_bl(REVOLVER_GRIP_MOUNT_OFFSET)
    bpy.context.scene.collection.objects.link(mount_empty)
    mount_empty.parent = arm_obj

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mount_empty.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_apply=False,
    )
    size_kb = os.path.getsize(out_path) / 1024.0
    print(f"[OK] fp_revolver_arm.glb ({size_kb:.1f} KB) | RevolverMount={REVOLVER_GRIP_MOUNT_OFFSET}")


# ---------------------------------------------------------------------------
# Armature Construction & Smooth Spatial Weight Painting (EXACT 10-BONE SPEC!)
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


def weight_spine_only_mesh(mesh_obj):
    vg_spine = mesh_obj.vertex_groups["Spine"]
    all_idx = [v.index for v in mesh_obj.data.vertices]
    if all_idx:
        vg_spine.add(all_idx, 1.0, "REPLACE")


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


def inspect_glb_materials(glb_path):
    """Verify exported GLB material metallicFactor / roughnessFactor / normalTexture from binary header."""
    with open(glb_path, "rb") as f:
        magic, _ver, _length = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF":
            return []
        chunk_len, _chunk_type = struct.unpack("<I4s", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))
    summary = []
    for m in gltf.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        summary.append(
            (
                m.get("name", "?"),
                round(pbr.get("metallicFactor", 1.0), 3),
                round(pbr.get("roughnessFactor", 1.0), 3),
                "normalTexture" in m,
            )
        )
    return summary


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

    # Upgrade Bust PBR material (Metallic=0.04, Roughness=0.78, enhanced albedo, Sobel normal map)
    # + gentle curvature-gated Laplacian smooth (WITHOUT recalc_face_normals!)
    upgrade_bust_material_and_surface(bust_obj, spec, tmp_dir)

    lower_mat = make_fabric_material(
        f"{name}_LowerSuitMat",
        spec["lower_style"],
        spec["suit_color"],
        spec["suit_accent"],
        roughness=spec["sleeve_roughness"],
        trouser_rgb=spec["trouser_color"],
        tmp_dir=tmp_dir,
        normal_strength=0.45,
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
        normal_strength=0.48,
    )
    cuff_mat = make_fabric_material(
        f"{name}_CuffMat",
        "linen",
        spec["cuff_color"],
        tuple(max(0.0, c - 0.11) for c in spec["cuff_color"]),
        roughness=0.82,
        tmp_dir=tmp_dir,
        normal_strength=0.34,
    )
    hand_mat = make_hand_material(
        f"{name}_HandMat",
        spec["hand_color"],
        roughness=spec["hand_roughness"],
        hand_style=spec.get("hand_style", "skin"),
        tmp_dir=tmp_dir,
    )
    brass_mat = make_simple_material(
        f"{name}_AntiqueBrassMat",
        (0.86, 0.67, 0.25),
        roughness=0.22,
        metallic=0.93,
        specular=0.62,
    )

    trim_bust_arm_stubs(bust_obj, spec, cap_mat)

    lower_obj = build_lower_torso(spec, lower_mat)
    arm_l_obj, params_l = build_arm_and_hand(spec, +1.0, sleeve_mat, cuff_mat, hand_mat, brass_mat)
    arm_r_obj, params_r = build_arm_and_hand(spec, -1.0, sleeve_mat, cuff_mat, hand_mat, brass_mat)

    extra_objs = []
    if name == "landlord-owl":
        owl_strap_mat = make_fabric_material(
            "landlord-owl_BackStrapMat",
            "gabardine",
            (0.115, 0.172, 0.102),
            (0.072, 0.114, 0.064),
            roughness=0.84,
            tmp_dir=tmp_dir,
            normal_strength=0.42,
        )
        owl_back_obj = build_landlord_owl_back_details(bust_obj, spec, owl_strap_mat, brass_mat)
        extra_objs.append(owl_back_obj)

    arm_obj = build_armature(spec)
    all_meshes = [bust_obj, lower_obj, arm_l_obj, arm_r_obj] + extra_objs
    for mobj in all_meshes:
        attach_to_armature(mobj, arm_obj)

    weight_bust_mesh(bust_obj, spec)
    weight_lower_torso_mesh(lower_obj)
    weight_arm_mesh(arm_l_obj, params_l, "L")
    weight_arm_mesh(arm_r_obj, params_r, "R")
    for eobj in extra_objs:
        weight_spine_only_mesh(eobj)

    os.makedirs(output_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    for mobj in all_meshes:
        mobj.select_set(True)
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

    mats_info = inspect_glb_materials(out_path)
    size_mb = os.path.getsize(out_path) / (1024 * 1024)
    print(
        f"[OK] {name}.glb ({size_mb:.2f} MB) | bones={len(arm_obj.data.bones)} | "
        f"mats={mats_info[:3]}..."
    )


# ---------------------------------------------------------------------------
# Multi-Panel Cycles Visual QA Verification Sheet (1920x1200)
# ---------------------------------------------------------------------------
def _aim_pose_bone_in_armature_space(arm_obj, bone_name, target_dir_gltf):
    bpy.context.view_layer.update()
    pb = arm_obj.pose.bones[bone_name]
    target_bl = gltf_to_bl(target_dir_gltf).normalized()
    cur_mat = pb.matrix.to_3x3()
    cur_dir = (cur_mat @ Vector((0.0, 1.0, 0.0))).normalized()
    q_delta = cur_dir.rotation_difference(target_bl)
    new_rot = q_delta.to_matrix() @ cur_mat
    new_mat = new_rot.to_4x4()
    new_mat.translation = pb.matrix.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def _setup_qa_cycles_scene(res_x, res_y, samples=44):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg_lin = srgb_to_linear((0.10, 0.075, 0.065))
    bg.inputs[0].default_value = (bg_lin[0], bg_lin[1], bg_lin[2], 1.0)
    bg.inputs[1].default_value = 0.55
    return scene


def _add_area_light(scene, name, loc, target, energy, color, size):
    ld = bpy.data.lights.new(name, type="AREA")
    ld.energy = energy
    ld.color = color
    ld.size = size
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return lo


def _add_camera(scene, name, loc, target, lens=45.0):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    co = bpy.data.objects.new(name, cd)
    scene.collection.objects.link(co)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co
    return co


def render_qa_sheet(output_dir, revolver_glb, fp_arm_glb, qa_image_path, tmp_dir):
    """
    Render a 4-panel high-resolution Cycles QA contact sheet (1920x1200):
      1. Top Banner (1920x620): All 5 rigged characters actively posed (front 3/4 view)
      2. Bottom-Left (640x580): Hero Closeup of Don Porky & Madame Foxy (bust relief, elbow folds, gloves/cufflinks)
      3. Bottom-Center (640x580): Landlord Owl Back-of-Body Hero View (cinch belt, brass buckle, rolled sleeves)
      4. Bottom-Right (640x580): First-Person `fp_revolver_arm.glb` gripping `revolver.glb` Closeup
    """
    p1_path = os.path.join(tmp_dir, "qa_p1_lineup.png")
    p2_path = os.path.join(tmp_dir, "qa_p2_closeup.png")
    p3_path = os.path.join(tmp_dir, "qa_p3_owl_back.png")
    p4_path = os.path.join(tmp_dir, "qa_p4_fp_arm.png")

    pose_specs = {
        "don-porky": {
            "spine_euler": (5.0, 0.0, 0.0),
            "neck_euler": (0.0, 10.0, 0.0),
            "head_euler": (4.0, 20.0, -4.0),
            "upper_r_dir": (-0.65, 0.22, 0.72),
            "forearm_r_dir": (0.48, 0.84, 0.25),
            "hand_r_dir": (0.75, 0.55, 0.20),
        },
        "clucky": {
            "spine_euler": (7.0, -4.0, 0.0),
            "neck_euler": (0.0, -14.0, 4.0),
            "neck_scale": (1.0, 1.20, 1.0),
            "head_euler": (-5.0, -18.0, 7.0),
            "upper_r_dir": (-0.58, 0.28, 0.76),
            "forearm_r_dir": (0.35, 0.88, 0.32),
            "hand_r_dir": (0.55, 0.75, 0.35),
        },
        "madame-foxy": {
            "spine_euler": (-3.0, 4.0, 0.0),
            "neck_euler": (0.0, 10.0, 3.0),
            "head_euler": (4.0, 20.0, 6.0),
            "upper_r_dir": (-0.60, 0.25, 0.76),
            "forearm_r_dir": (0.46, 0.85, 0.26),
            "hand_r_dir": (0.70, 0.62, 0.22),
        },
        "deadpan-shiba": {
            "spine_euler": (6.0, 0.0, 0.0),
            "neck_euler": (0.0, -10.0, 0.0),
            "head_euler": (3.0, -20.0, -4.0),
            "upper_r_dir": (-0.38, -0.35, 0.85),
            "forearm_r_dir": (0.18, 0.15, 0.96),
            "hand_r_dir": (0.15, -0.10, 0.98),
        },
        "landlord-owl": {
            "spine_euler": (4.0, 0.0, 0.0),
            "neck_euler": (0.0, 20.0, 0.0),
            "head_euler": (0.0, 38.0, 3.0),
            "upper_r_dir": (-0.64, 0.24, 0.72),
            "forearm_r_dir": (0.46, 0.84, 0.28),
            "hand_r_dir": (0.72, 0.58, 0.24),
        },
    }

    # --- PANEL 1: Full 5-Character Active Lineup (1920x620) ---
    scene = _setup_qa_cycles_scene(1920, 620, samples=44)
    _add_area_light(scene, "Key", (0.2, -4.8, 3.7), (0, 0, 1.08), 1800.0, (1.0, 0.88, 0.72), 2.5)
    _add_area_light(scene, "Fill", (-4.8, -3.2, 2.2), (0, 0, 1.08), 640.0, (0.82, 0.90, 1.0), 3.0)
    _add_area_light(scene, "Rim", (4.5, 3.4, 3.2), (0, 0, 1.15), 960.0, (1.0, 0.76, 0.46), 2.2)

    seat_mat = make_simple_material("QASeatFloor", (0.12, 0.085, 0.068), roughness=0.84, specular=0.18)
    bpy.ops.mesh.primitive_plane_add(size=18.0, location=(0.0, 0.0, 0.44))
    bpy.context.active_object.data.materials.append(seat_mat)

    spacing = 1.06
    imported_arms = {}
    for idx, spec in enumerate(CHARACTER_SPECS):
        name = spec["name"]
        glb_path = os.path.join(output_dir, f"{name}.glb")
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=glb_path)
        new_objs = [o for o in bpy.context.scene.objects if o not in before]
        arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
        if arm is None:
            raise RuntimeError(f"Exported {glb_path} missing Armature!")
        missing = set(BONE_NAMES) - set(arm.data.bones.keys())
        if missing:
            raise RuntimeError(f"Exported {glb_path} missing bones: {missing}")

        arm.location = ((idx - 2) * spacing, 0.0, 0.0)
        arm.rotation_mode = "XYZ"
        arm.rotation_euler = (0.0, 0.0, math.radians(-14.0 if idx % 2 == 0 else 14.0))

        pcfg = pose_specs[name]
        for bname, key in (("Spine", "spine_euler"), ("Neck", "neck_euler"), ("Head", "head_euler")):
            pb = arm.pose.bones[bname]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = tuple(math.radians(a) for a in pcfg[key])
        if "neck_scale" in pcfg:
            arm.pose.bones["Neck"].scale = pcfg["neck_scale"]

        _aim_pose_bone_in_armature_space(arm, "UpperArm_R", pcfg["upper_r_dir"])
        _aim_pose_bone_in_armature_space(arm, "Forearm_R", pcfg["forearm_r_dir"])
        _aim_pose_bone_in_armature_space(arm, "Hand_R", pcfg["hand_r_dir"])
        imported_arms[name] = arm

    bpy.context.view_layer.update()
    _add_camera(scene, "CamLineup", (0.0, -6.55, 1.48), (0.0, 0.0, 1.12), lens=42.0)
    scene.render.filepath = p1_path
    bpy.ops.render.render(write_still=True)

    # --- PANEL 2: Hero Closeup (Don Porky & Madame Foxy, 640x580) ---
    scene = _setup_qa_cycles_scene(640, 580, samples=48)
    _add_area_light(scene, "Key", (0.6, -2.5, 2.3), (0, 0, 1.15), 520.0, (1.0, 0.88, 0.72), 1.4)
    _add_area_light(scene, "Fill", (-2.4, -1.8, 1.5), (0, 0, 1.12), 200.0, (0.82, 0.90, 1.0), 1.8)
    _add_area_light(scene, "Rim", (-0.5, 2.2, 2.4), (0, 0, 1.18), 420.0, (1.0, 0.74, 0.44), 1.3)

    for cx, name, rot_deg in ((-0.46, "don-porky", -20.0), (+0.42, "madame-foxy", 18.0)):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(output_dir, f"{name}.glb"))
        arm = next(o for o in bpy.context.scene.objects if o not in before and o.type == "ARMATURE")
        arm.location = (cx, 0.0, 0.0)
        arm.rotation_mode = "XYZ"
        arm.rotation_euler = (0.0, 0.0, math.radians(rot_deg))
        if name == "don-porky":
            _aim_pose_bone_in_armature_space(arm, "UpperArm_R", (-0.60, 0.10, 0.78))
            _aim_pose_bone_in_armature_space(arm, "Forearm_R", (0.42, 0.76, 0.48))
            _aim_pose_bone_in_armature_space(arm, "Hand_R", (0.62, 0.56, 0.52))
    bpy.context.view_layer.update()
    _add_camera(scene, "CamClose", (0.02, -2.15, 1.32), (0.0, 0.0, 1.18), lens=50.0)
    scene.render.filepath = p2_path
    bpy.ops.render.render(write_still=True)

    # --- PANEL 3: Landlord Owl Back-of-Body Hero View (640x580) ---
    scene = _setup_qa_cycles_scene(640, 580, samples=48)
    _add_area_light(scene, "Key", (0.8, 2.6, 2.5), (0, 0, 1.12), 540.0, (1.0, 0.87, 0.68), 1.5)
    _add_area_light(scene, "Fill", (-2.2, 2.0, 1.5), (0, 0, 1.05), 240.0, (0.84, 0.90, 1.0), 1.8)
    _add_area_light(scene, "Rim", (-0.6, -2.2, 2.3), (0, 0, 1.18), 460.0, (1.0, 0.75, 0.42), 1.4)

    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(output_dir, "landlord-owl.glb"))
    owl_arm = next(o for o in bpy.context.scene.objects if o not in before and o.type == "ARMATURE")
    # Slight 3/4 rear angle + head turned slightly so back cinch-belt, brass buckle, rolled sleeves & garters shine!
    owl_arm.rotation_mode = "XYZ"
    owl_arm.rotation_euler = (0.0, 0.0, math.radians(16.0))
    pb_h = owl_arm.pose.bones["Head"]
    pb_h.rotation_mode = "XYZ"
    pb_h.rotation_euler = (0.0, math.radians(-32.0), 0.0)
    bpy.context.view_layer.update()
    _add_camera(scene, "CamOwlBack", (0.38, 1.98, 1.24), (0.0, 0.0, 1.10), lens=48.0)
    scene.render.filepath = p3_path
    bpy.ops.render.render(write_still=True)

    # --- PANEL 4: First-Person `fp_revolver_arm.glb` holding `revolver.glb` Closeup (640x580) ---
    scene = _setup_qa_cycles_scene(640, 580, samples=52)
    _add_area_light(scene, "Key", (-0.85, -0.75, 0.95), (0, -0.05, 0.04), 110.0, (1.0, 0.89, 0.74), 0.75)
    _add_area_light(scene, "Fill", (0.90, -0.60, 0.45), (0, -0.05, 0.04), 52.0, (0.82, 0.90, 1.0), 0.95)
    _add_area_light(scene, "Rim", (0.25, 0.95, 0.80), (0, -0.05, 0.04), 85.0, (1.0, 0.76, 0.45), 0.65)

    bpy.ops.import_scene.gltf(filepath=fp_arm_glb)
    if revolver_glb and os.path.exists(revolver_glb):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=revolver_glb)
        rev_roots = [o for o in bpy.context.scene.objects if o not in before and o.parent is None]
        mount_bl = gltf_to_bl(REVOLVER_GRIP_MOUNT_OFFSET)
        for ro in rev_roots:
            ro.location = ro.location + mount_bl
    bpy.context.view_layer.update()

    # 3/4 trigger-side closeup showing charcoal wool sleeve, ivory cuff, brass cufflink, espresso glove & revolver!
    _add_camera(scene, "CamFP", (-0.68, -0.44, 0.24), (-0.04, -0.02, -0.01), lens=48.0)
    scene.render.filepath = p4_path
    bpy.ops.render.render(write_still=True)

    # --- Composite into 1920x1200 Contact Sheet with Crisp Gold Labels ---
    canvas = Image.new("RGB", (1920, 1200), (14, 11, 10))
    im1 = Image.open(p1_path).convert("RGB")
    im2 = Image.open(p2_path).convert("RGB")
    im3 = Image.open(p3_path).convert("RGB")
    im4 = Image.open(p4_path).convert("RGB")

    canvas.paste(im1, (0, 0))
    canvas.paste(im2, (0, 620))
    canvas.paste(im3, (640, 620))
    canvas.paste(im4, (1280, 620))

    draw = ImageDraw.Draw(canvas)
    gold = (218, 174, 82)
    draw.line([(0, 620), (1920, 620)], fill=gold, width=3)
    draw.line([(640, 620), (640, 1200)], fill=gold, width=3)
    draw.line([(1280, 620), (1280, 1200)], fill=gold, width=3)

    labels = [
        (16, 14, "1. ALL 5 RIGGED CHARACTERS v2 (Bust PBR Fix + Sobel Normals + Tailored Elbow Folds + 512px Fabrics)"),
        (16, 634, "2. HERO CLOSEUP: Don Porky & Madame Foxy"),
        (656, 634, "3. LANDLORD OWL BACK HERO (Cinch-Belt + Brass Buckle)"),
        (1296, 634, "4. FP REVOLVER ARM + REVOLVER.GLB (Grip/Trigger Fit)"),
    ]
    for lx, ly, txt in labels:
        draw.rectangle([(lx - 6, ly - 4), (lx + len(txt) * 6 + 18, ly + 18)], fill=(18, 14, 12))
        draw.text((lx, ly), txt, fill=gold)

    os.makedirs(os.path.dirname(qa_image_path), exist_ok=True)
    canvas.save(qa_image_path, "PNG")
    print(f"[OK] Rendered 4-panel QA verification sheet: {qa_image_path}")


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", default="/home/ma/work/input")
    parser.add_argument("--output-dir", default="/home/ma/work/output/rigged")
    parser.add_argument("--revolver-glb", default="")
    parser.add_argument("--fp-arm-out", default="")
    parser.add_argument("--qa-image", default="/home/ma/work/output/rigged_characters_v2_qa.png")
    parser.add_argument("--skip-qa", action="store_true")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    fp_arm_out = args.fp_arm_out or os.path.join(args.output_dir, "fp_revolver_arm.glb")
    revolver_glb = args.revolver_glb or os.path.join(args.input_dir, "revolver.glb")

    with tempfile.TemporaryDirectory(prefix="crooks_rig_v2_") as tmp_dir:
        for spec in CHARACTER_SPECS:
            process_character(spec, args.input_dir, args.output_dir, tmp_dir)
        build_fp_revolver_arm(fp_arm_out, tmp_dir)
        if not args.skip_qa and args.qa_image:
            render_qa_sheet(args.output_dir, revolver_glb, fp_arm_out, args.qa_image, tmp_dir)


if __name__ == "__main__":
    main()
