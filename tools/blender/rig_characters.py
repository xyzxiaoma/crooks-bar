#!/usr/bin/env python3
"""
Crook's Bar — Full-Body Stylized Character Rigging, 7+1 BlendShape Facial/Grip & FP Arm Pipeline (v4).

Ingests Tripo3D full-body A-pose character `.glb` files from `tools/pipeline/raw_glb/characters/{id}.glb`
and outputs Godot 4.3-ready full-body rigged `.glb` characters to `godot/assets/models/rigged/{id}.glb`:
  - Full-body standing origin: feet planted cleanly at Y = 0.0m, centered X = 0, facing +Z (glTF/Godot)
  - Comedic silhouette contrast across all 5 characters (~1.56m–1.78m standing heights)
  - Standardized Full-Body Skeleton3D Bone Hierarchy across all 5 characters:
      Root -> Hips -> Spine -> Chest -> Neck -> Head -> (Jaw, Ear_L/Ear_R or Comb)
                                 |-> Shoulder_L -> UpperArm_L -> ForeArm_L -> Hand_L
                                 |-> Shoulder_R -> UpperArm_R -> ForeArm_R -> Hand_R
              |-> Thigh_L -> Shin_L -> Foot_L
              |-> Thigh_R -> Shin_R -> Foot_R
  - Natural relaxed STANDING rest pose (NOT baked seated; arms relaxed ~16-22 deg from torso,
    legs straight grounded on Y=0.0m) with smooth geodesic/Laplacian leg & arm skin weights
    so characters stand cleanly on the Title Screen AND bend knees cleanly when seated in-match!
  - 8 Standardized glTF Morph Targets (Shape Keys) on every character mesh:
      1. blink      2. shock      3. smirk      4. jaw_open
      5. angry      6. panic      7. dead       8. grip_r
  - Clean matte-stylized packed PBR textures (1024px Alb/Nrm/ORM, ~1.5-4 MB per GLB, glossy eyes,
    Sheen Weight = 0.0 to prevent Blender glTF KHR_materials_sheen washout!)
  - 3 high-resolution Cycles QA contact sheets:
      1. `rig_lineup_qa.png`      (4 playable characters + landlord-owl standing full-body front & back 3/4)
      2. `rig_seated_qa.png`      (4 playable characters posed seated in saloon_chair.glb + tavern_table.glb rim)
      3. `rig_expressions_qa.png` (5 characters x 8 facial expressions closeup grid)

Usage:
  blender --background --python tools/blender/rig_characters.py -- \\
    --input-dir tools/pipeline/raw_glb/characters \\
    --output-dir godot/assets/models/rigged \\
    --qa-dir /tmp/crooks_rig_qa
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
from mathutils import Euler, Matrix, Quaternion, Vector
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter


# ---------------------------------------------------------------------------
# Coordinate & Math Helpers
# glTF/Godot Y-up (facing +Z): (gx, gy, gz)
# Blender Z-up    (facing -Y): (gx, -gz, gy)
# Facing +Z (glTF) => anatomical Left is +X, anatomical Right is -X.
# ---------------------------------------------------------------------------
def gltf_to_bl(p):
    return Vector((float(p[0]), -float(p[2]), float(p[1])))


def bl_to_gltf(v):
    return Vector((float(v[0]), float(v[2]), -float(v[1])))


def clamp01(x):
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def smoothstep(edge0, edge1, x):
    if abs(edge1 - edge0) < 1e-6:
        return 1.0 if x >= edge1 else 0.0
    t = clamp01((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def np_smoothstep(edge0, edge1, x):
    denom = np.asarray(edge1, dtype=np.float32) - np.asarray(edge0, dtype=np.float32)
    safe_denom = np.where(np.abs(denom) < 1e-6, 1e-6, denom)
    t = np.clip((x - edge0) / safe_denom, 0.0, 1.0)
    return (t * t * (3.0 - 2.0 * t)).astype(np.float32)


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


# Exact child mount offset for revolver.glb inside fp_revolver_arm.glb (1.0x native arm space;
# Godot scales both fp_revolver_arm.glb and RevolverNode's revolver.glb by 0.84x identically!)
REVOLVER_GRIP_MOUNT_OFFSET = (0.0, 0.088, 0.125)

# Exact child mount offset for whiskey_glass.glb inside fp_drink_arm.glb (1.0x native arm space)
GLASS_MOUNT_OFFSET = (0.014, -0.044, 0.050)

# Exact child mount offset & axis for lit_cigar.glb inside fp_cigar_arm.glb (1.0x native arm space)
CIGAR_MOUNT_OFFSET = (0.006, 0.024, 0.066)
CIGAR_MOUNT_AXIS_Z = (-0.80, 0.22, 0.56)
CIGAR_MOUNT_UP_REF = (0.40, 0.92, 0.0)

# Exact fingertip marker for fp_point_arm.glb (1.0x native arm space; updated dynamically to dome apex)
POINT_INDEX_TIP_OFFSET = (0.0072, 0.0230, 0.1217)

# Exact coin launch-pad mount for gold_coin.glb inside fp_coin_arm.glb (1.0x native arm space;
# gold_coin.glb is centered at (0,0,0) with thickness 0.006m, so CoinMount sits +0.0032m above the index/thumb cradle!)
COIN_MOUNT_OFFSET = (-0.016, 0.0348, 0.056)

# Standardized Hand_R palm grip pocket offset (in Hand_R bone local glTF coords: +Y fingers, +Z up/thumb, -X inward palm)
HAND_R_GRIP_POCKET_LOCAL = (-0.024, 0.068, -0.004)

SHAPE_KEY_NAMES = [
    "blink",
    "shock",
    "smirk",
    "jaw_open",
    "angry",
    "panic",
    "dead",
    "grip_r",
]

CORE_BONE_NAMES = [
    "Root",
    "Hips",
    "Spine",
    "Chest",
    "Neck",
    "Head",
    "Jaw",
    "Shoulder_L",
    "UpperArm_L",
    "ForeArm_L",
    "Hand_L",
    "Shoulder_R",
    "UpperArm_R",
    "ForeArm_R",
    "Hand_R",
    "Thigh_L",
    "Shin_L",
    "Foot_L",
    "Thigh_R",
    "Shin_R",
    "Foot_R",
]


# ---------------------------------------------------------------------------
# Per-Character Full-Body Standing, Seated Pose & Facial Expression Specs (glTF meters)
# ---------------------------------------------------------------------------
CHARACTER_SPECS = [
    {
        "name": "don-porky",
        "standing_height": 1.58,  # Wide chunky pear-shaped belly, stubby legs
        "hips_frac_prior": 0.31,  # Stubby gangster pig legs (~0.49m)
        "seated_hips_y": 0.52,
        "seat_z_shift": 0.06,
        "neck_frac_prior": 0.58,  # Fraction from hips_y to top_y
        "torso_hw": 0.250,
        "hip_coat_hw": 0.280,
        "max_hand_len": 0.140,
        "stand_arm_target_deg": 24.0,  # Slightly wider natural hang to clear big round belly & jacket
        "stand_elbow_bend_deg": 10.0,
        "has_glasses": True,      # Tiny round dark sunglasses perched on snout
        "extra_bones": ["Ear_L", "Ear_R"],
        "rest_wrist": (0.275, 0.955, 0.255),
        "rest_elbow_hint": (0.380, 0.770, 0.045),
        "yaw_fix_deg": None,      # Auto-detect +Z facing via arm span + toe/snout forward check!
        "suit_cap_rgb": (0.12, 0.13, 0.15),
        "face": {
            "face_top_frac": 0.80,
            "eye_x": 0.32,
            "eye_y": 0.62,
            "brow_y": 0.78,
            "mouth_y": 0.29,
            "jaw_pivot_y": 0.32,
            "jaw_pivot_z_frac": 0.46,
            "jaw_angle_deg": 14.0,
            "shock_jaw_deg": 8.0,
            "jaw_fy_min": 0.06,
            "jaw_fy_max": 0.265,
            "jaw_fx_lo": 0.18,
            "jaw_fx_hi": 0.32,
            "jaw_fz_lo": 0.48,
            "jaw_fz_hi": 0.74,
            "mouth_contact_fy": 0.29,
            "mouth_contact_fx": 0.0,
            "drink_lip_fy": 0.26,
            "mouth_corner_fx": 0.26,
            "scale": 1.25,
        },
    },
    {
        "name": "clucky",
        "standing_height": 1.78,  # Tall skinny neurotic neck + giant floppy red comb
        "hips_frac_prior": 0.43,  # Long skinny rooster stick legs (~0.76m)
        "seated_hips_y": 0.57,
        "seat_z_shift": 0.03,
        "neck_frac_prior": 0.52,
        "torso_hw": 0.115,
        "hip_coat_hw": 0.145,
        "max_hand_len": 0.125,
        "stand_arm_target_deg": 18.0,
        "stand_elbow_bend_deg": 10.0,
        "has_glasses": False,     # Stylized mismatched bug-eyed cartoon eyes (no spectacles!)
        "extra_bones": ["Comb"],
        "rest_wrist": (0.215, 0.942, 0.250),
        "rest_elbow_hint": (0.300, 0.760, 0.045),
        "yaw_fix_deg": None,
        "suit_cap_rgb": (0.20, 0.14, 0.10),
        "face": {
            "face_top_frac": 0.64,  # Giant floppy red comb sits above 0.64
            "eye_x": 0.34,
            "eye_y": 0.56,
            "brow_y": 0.78,
            "mouth_y": 0.28,
            "jaw_pivot_y": 0.31,
            "jaw_pivot_z_frac": 0.46,
            "jaw_angle_deg": 16.0,
            "shock_jaw_deg": 9.0,
            "jaw_fy_min": 0.14,
            "jaw_fy_max": 0.27,
            "jaw_fx_lo": 0.12,
            "jaw_fx_hi": 0.22,
            "jaw_fz_lo": 0.54,
            "jaw_fz_hi": 0.80,
            "mouth_contact_fy": 0.28,
            "mouth_contact_fx": 0.0,
            "drink_lip_fy": 0.25,
            "mouth_corner_fx": 0.20,
            "scale": 1.10,
        },
    },
    {
        "name": "madame-foxy",
        "standing_height": 1.66,  # Sleek slender silhouette + tall fox ears
        "hips_frac_prior": 0.44,  # Long slender legs + boots (~0.73m)
        "seated_hips_y": 0.52,
        "seat_z_shift": 0.04,
        "neck_frac_prior": 0.56,
        "torso_hw": 0.130,
        "hip_coat_hw": 0.175,
        "max_hand_len": 0.125,
        "stand_arm_target_deg": 15.0,
        "stand_elbow_bend_deg": 10.0,
        "has_glasses": False,
        "has_tail": True,         # Exclude rear tail from Thigh/Shin leg weights (pin tail cleanly to Hips!)
        "extra_bones": ["Ear_L", "Ear_R"],
        "rest_wrist": (0.200, 0.942, 0.250),
        "rest_elbow_hint": (0.270, 0.770, 0.045),
        "yaw_fix_deg": None,
        "suit_cap_rgb": (0.16, 0.025, 0.055),
        "face": {
            "face_top_frac": 0.68,  # Tall pointy fox ears sit above 0.68
            "eye_x": 0.36,
            "eye_y": 0.50,
            "brow_y": 0.66,
            "mouth_y": 0.16,
            "jaw_pivot_y": 0.20,
            "jaw_pivot_z_frac": 0.48,
            "jaw_angle_deg": 14.0,
            "shock_jaw_deg": 8.0,
            "jaw_fy_min": 0.03,
            "jaw_fy_max": 0.15,
            "jaw_fx_lo": 0.18,
            "jaw_fx_hi": 0.32,
            "jaw_fz_lo": 0.55,
            "jaw_fz_hi": 0.78,
            "mouth_contact_fy": 0.16,
            "mouth_contact_fx": 0.0,
            "drink_lip_fy": 0.14,
            "mouth_corner_fx": 0.28,
            "scale": 1.00,
        },
    },
    {
        "name": "deadpan-shiba",
        "standing_height": 1.38,  # Compact sturdy chibi detective (balanced head volume vs Porky/Foxy!)
        "hips_frac_prior": 0.30,  # Short sturdy legs under boxy trench coat (~0.47m)
        "seated_hips_y": 0.65,    # Boosted cushion height so shoulders/chin sit cleanly ABOVE 0.909m table rim!
        "seat_z_shift": 0.00,
        "neck_frac_prior": 0.33,  # Exact trench-coat collar line (~0.79m), cleanly BELOW chin (0.83m) & black nose (0.96m)!
        "neck_search_band": 0.035,
        "torso_hw": 0.185,
        "hip_coat_hw": 0.220,
        "max_hand_len": 0.125,
        "stand_arm_target_deg": 21.0,
        "stand_elbow_bend_deg": 10.0,
        "has_glasses": False,
        "long_coat_hem": True,    # Smoothly blend trench coat hem across Hips/Thigh_L/R
        "extra_bones": ["Ear_L", "Ear_R"],
        "rest_wrist": (0.310, 0.942, 0.310),
        "rest_elbow_hint": (0.400, 0.810, 0.060),
        "yaw_fix_deg": None,
        "suit_cap_rgb": (0.34, 0.28, 0.19),
        "face": {
            "face_top_frac": 0.62,  # Smooth dark fedora hat sits above 0.62 (brim ~1.14m, crown 1.38m)
            "eye_x": 0.30,
            "eye_y": 0.66,          # Deadpan half-lidded eyes (~1.04m)
            "brow_y": 0.80,
            "mouth_y": 0.20,        # Cleanly below Shiba's black nose (fy=0.43, y~0.96m)!
            "jaw_pivot_y": 0.24,
            "jaw_pivot_z_frac": 0.48,
            "jaw_angle_deg": 12.0,
            "shock_jaw_deg": 6.0,
            "jaw_fy_min": 0.05,
            "jaw_fy_max": 0.19,
            "jaw_fx_lo": 0.15,
            "jaw_fx_hi": 0.26,
            "jaw_fz_lo": 0.56,
            "jaw_fz_hi": 0.78,
            "mouth_contact_fy": 0.20,
            "mouth_contact_fx": 0.0,
            "drink_lip_fy": 0.17,
            "mouth_corner_fx": 0.25,
            "scale": 1.10,
        },
    },
    {
        "name": "landlord-owl",
        "standing_height": 1.72,  # Plump imposing landlord behind bar
        "hips_frac_prior": 0.29,  # Chunky short boots & trousers (~0.50m)
        "seated_hips_y": 0.52,
        "seat_z_shift": 0.00,
        "neck_frac_prior": 0.48,  # Exact bow-tie / collar line (~1.16m), cleanly BELOW lower beak so 180-deg turn never tears!
        "neck_search_band": 0.04,
        "torso_hw": 0.235,
        "hip_coat_hw": 0.255,
        "max_hand_len": 0.145,
        "stand_arm_target_deg": 23.0,
        "stand_elbow_bend_deg": 10.0,
        "has_glasses": False,
        "extra_bones": ["Ear_L", "Ear_R"],
        "rest_wrist": (0.275, 0.950, 0.265),
        "rest_elbow_hint": (0.365, 0.790, 0.055),
        "yaw_fix_deg": None,
        "suit_cap_rgb": (0.12, 0.17, 0.11),
        "face": {
            "face_top_frac": 0.76,  # Bushy grumpy owl brow/ear tufts above 0.76
            "eye_x": 0.35,
            "eye_y": 0.58,
            "brow_y": 0.74,
            "mouth_y": 0.26,
            "jaw_pivot_y": 0.30,
            "jaw_pivot_z_frac": 0.48,
            "jaw_angle_deg": 14.0,
            "shock_jaw_deg": 8.0,
            "jaw_fy_min": 0.12,
            "jaw_fy_max": 0.24,
            "jaw_fx_lo": 0.12,
            "jaw_fx_hi": 0.22,
            "jaw_fz_lo": 0.58,
            "jaw_fz_hi": 0.80,
            "mouth_contact_fy": 0.26,
            "mouth_contact_fx": 0.0,
            "drink_lip_fy": 0.23,
            "mouth_corner_fx": 0.22,
            "scale": 1.20,
        },
    },
]


# ---------------------------------------------------------------------------
# PBR Texture & Material Helpers
# ---------------------------------------------------------------------------
def height_to_normal_rgb(height: np.ndarray, strength: float = 3.0, tile: bool = True) -> np.ndarray:
    p = np.pad(height, 1, mode="wrap" if tile else "edge")
    gx = (
        -1.0 * p[:-2, :-2] + 1.0 * p[:-2, 2:]
        - 2.0 * p[1:-1, :-2] + 2.0 * p[1:-1, 2:]
        - 1.0 * p[2:, :-2] + 1.0 * p[2:, 2:]
    ) * 0.25
    gy = (
        -1.0 * p[:-2, :-2] - 2.0 * p[:-2, 1:-1] - 1.0 * p[:-2, 2:]
        + 1.0 * p[2:, :-2] + 2.0 * p[2:, 1:-1] + 1.0 * p[2:, 2:]
    ) * 0.25

    nx = -gx * strength
    ny = gy * strength
    nz = np.ones_like(nx, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack([nx * inv_len * 0.5 + 0.5, ny * inv_len * 0.5 + 0.5, nz * inv_len * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _save_and_pack_image(arr_uint8: np.ndarray, name: str, tmp_dir: str, colorspace: str = "sRGB", fmt: str = "PNG", jpeg_q: int = 91):
    ext = "jpg" if fmt.upper() == "JPEG" else "png"
    out_path = os.path.join(tmp_dir, f"{name}.{ext}")
    im = Image.fromarray(arr_uint8)
    if fmt.upper() == "JPEG":
        im.convert("RGB").save(out_path, "JPEG", quality=jpeg_q, optimize=True)
    else:
        im.save(out_path, "PNG", optimize=True)
    bimg = bpy.data.images.load(out_path, check_existing=False)
    bimg.name = name
    bimg.colorspace_settings.name = colorspace
    bimg.pack()
    return bimg


def _extract_pil_from_blender_image(bimg: bpy.types.Image) -> Image.Image:
    if bimg.packed_file is not None and len(bimg.packed_file.data) > 0:
        return Image.open(io.BytesIO(bytes(bimg.packed_file.data))).convert("RGB")
    if bimg.filepath and os.path.exists(bpy.path.abspath(bimg.filepath)):
        return Image.open(bpy.path.abspath(bimg.filepath)).convert("RGB")
    w, h = int(bimg.size[0]), int(bimg.size[1])
    if w <= 0 or h <= 0:
        return Image.new("RGB", (64, 64), (128, 128, 128))
    pix = np.array(bimg.pixels[:], dtype=np.float32).reshape((h, w, 4))[::-1, :, :3]
    return Image.fromarray(np.clip(pix * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def _make_seeded_noise(sz: int, seed: int, blur_r: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = rng.random((sz, sz), dtype=np.float32)
    if blur_r > 0.0:
        im = Image.fromarray((n * 255.0).astype(np.uint8), mode="L").filter(
            ImageFilter.GaussianBlur(radius=blur_r)
        )
        n = np.asarray(im, dtype=np.float32) / 255.0
    return n


def make_simple_material(name, srgb, roughness=0.80, metallic=0.0, specular=0.24):
    lin = srgb_to_linear(srgb)
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    if "Sheen Weight" in bsdf.inputs:
        bsdf.inputs["Sheen Weight"].default_value = 0.0
    return mat


def make_fabric_material(name, style, base_rgb, accent_rgb, roughness=0.84, tmp_dir="/tmp", normal_strength=0.46):
    """512px packed procedural PBR fabric/leather material for FP revolver arm & clean caps."""
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    u = xx / sz
    v = yy / sz
    bc = np.array(base_rgb, dtype=np.float32)
    ac = np.array(accent_rgb, dtype=np.float32)
    seed = abs(hash(name)) % 100000
    fine_n = _make_seeded_noise(sz, seed + 1, blur_r=0.5)
    med_n = _make_seeded_noise(sz, seed + 2, blur_r=3.0)

    albedo = np.ones((sz, sz, 3), dtype=np.float32) * bc[None, None, :]
    height = np.full((sz, sz), 0.5, dtype=np.float32)
    rough_map = np.full((sz, sz), roughness, dtype=np.float32)

    if style == "charcoal_wool":
        twill = 0.5 + 0.5 * np.sin((xx + yy) * (math.tau / 4.5))
        weft = 0.5 + 0.5 * np.sin(yy * (math.tau / 3.0))
        weave = 0.65 * twill + 0.35 * weft
        drape = 0.5 + 0.5 * np.sin(u * math.tau * 5.0 + med_n * 1.8)
        albedo *= (0.91 + 0.14 * weave + 0.08 * (med_n - 0.5) + 0.05 * (drape - 0.5))[:, :, None]
        height = 0.40 + 0.30 * weave + 0.14 * fine_n + 0.16 * drape
        rough_map = roughness - 0.06 * weave + 0.05 * fine_n
        stripe_phase = np.mod(xx + 6.0, 28.0)
        stripe_mask = np.exp(-0.5 * ((stripe_phase - 14.0) / 1.15) ** 2) * 0.68
        stripe_tex = stripe_mask * (0.72 + 0.28 * weft)
        albedo = albedo * (1.0 - stripe_tex[:, :, None]) + ac[None, None, :] * stripe_tex[:, :, None]
        height += 0.10 * stripe_tex
        rough_map -= 0.04 * stripe_tex
    elif style == "linen":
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
    elif style == "leather_glove":
        pebble = _make_seeded_noise(sz, seed + 7, blur_r=1.1)
        grain = 0.55 * pebble + 0.30 * fine_n + 0.15 * med_n
        crease = 0.5 + 0.5 * np.sin(u * math.tau * 3.0 + v * math.tau * 2.0 + med_n * 4.5)
        albedo = (
            bc[None, None, :] * (0.84 + 0.26 * grain + 0.08 * (crease - 0.5))[:, :, None]
            + ac[None, None, :] * (0.14 * (1.0 - grain))[:, :, None]
        )
        height = 0.34 + 0.44 * pebble + 0.14 * crease + 0.08 * fine_n
        rough_map = np.clip(roughness - 0.10 * grain + 0.08 * (1.0 - crease), 0.36, 0.66)

    albedo_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    normal_u8 = height_to_normal_rgb(height.astype(np.float32), strength=3.4, tile=True)
    rough_u8 = np.clip(rough_map * 255.0, 0, 255).astype(np.uint8)

    bimg_alb = _save_and_pack_image(albedo_u8, f"{name}_Alb", tmp_dir, "sRGB", fmt="JPEG", jpeg_q=92)
    bimg_nrm = _save_and_pack_image(normal_u8, f"{name}_Nrm", tmp_dir, "Non-Color", fmt="PNG")
    bimg_rgh = _save_and_pack_image(rough_u8, f"{name}_Rgh", tmp_dir, "Non-Color", fmt="PNG")

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.28 if style != "leather_glove" else 0.44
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


def _find_upstream_image_node(socket):
    """Walk upstream through SeparateColor / NormalMap / Mix nodes to locate the driving TEX_IMAGE node."""
    visited = set()
    stack = list(socket.links)
    while stack:
        lnk = stack.pop()
        node = lnk.from_node
        if node in visited:
            continue
        visited.add(node)
        if node.type == "TEX_IMAGE" and node.image is not None:
            return node
        for inp in node.inputs:
            stack.extend(inp.links)
    return None


def _rasterize_uv_vertex_mask(mesh_obj, vert_vals: np.ndarray, size: int = 1024, dilate: int = 5) -> np.ndarray:
    """
    Rasterize a [0..1] per-vertex 3D anatomical mask into UV texture space (size x size float32)
    so PBR roughness/metallic maps can paint glossy eyes, wet corneas, glass lenses, metallic gold,
    and matte fur/fabric with pinpoint 3D anatomical accuracy!
    """
    mesh = mesh_obj.data
    if not mesh.uv_layers:
        return np.zeros((size, size), dtype=np.float32)
    uv_data = mesh.uv_layers.active.data
    mask_im = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask_im)

    for poly in mesh.polygons:
        v_ids = poly.vertices
        w_face = float(np.mean(vert_vals[list(v_ids)]))
        if w_face < 0.04:
            continue
        val_u8 = int(min(255, max(0, round(w_face * 255.0))))
        pts_2d = []
        for li in poly.loop_indices:
            uv = uv_data[li].uv
            u = float(uv.x) % 1.0 if (uv.x < 0.0 or uv.x > 1.0) else float(uv.x)
            v = float(uv.y) % 1.0 if (uv.y < 0.0 or uv.y > 1.0) else float(uv.y)
            pts_2d.append((u * (size - 1), (1.0 - v) * (size - 1)))
        if len(pts_2d) >= 3:
            draw.polygon(pts_2d, fill=val_u8)

    if dilate >= 3:
        mask_im = mask_im.filter(ImageFilter.MaxFilter(dilate))
    mask_im = mask_im.filter(ImageFilter.GaussianBlur(radius=1.5))
    return np.asarray(mask_im, dtype=np.float32) / 255.0


def _rgb_to_hsv_np(rgb: np.ndarray):
    """Vectorized [0..1] RGB -> (H_deg [0..360], S [0..1], V [0..1])."""
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    delta = cmax - cmin
    h = np.zeros_like(cmax)
    nz = delta > 1e-5
    r_m = nz & (cmax == r)
    g_m = nz & (cmax == g) & (~r_m)
    b_m = nz & (~r_m) & (~g_m)
    h[r_m] = (60.0 * (((g[r_m] - b[r_m]) / delta[r_m]) % 6.0))
    h[g_m] = (60.0 * (((b[g_m] - r[g_m]) / delta[g_m]) + 2.0))
    h[b_m] = (60.0 * (((r[b_m] - g[b_m]) / delta[b_m]) + 4.0))
    s = np.where(cmax > 1e-5, delta / np.maximum(cmax, 1e-5), 0.0)
    return h, s, cmax


def _painterly_bilateral_smooth_rgb(rgb_u8: np.ndarray, radius: int = 4, sigma_color: float = 0.14, passes: int = 2) -> np.ndarray:
    """
    Fast vectorized edge-preserving bilateral/painterly filter for stylized Liar's Bar textures.
    Softens hyper-detailed high-frequency feather/pore grain into cohesive painterly brush clumps
    while keeping bold silhouette boundaries (glasses, comb, beak, vest pattern) razor-clean!
    """
    img = rgb_u8.astype(np.float32) / 255.0
    inv_2sc2 = 1.0 / (2.0 * sigma_color * sigma_color)
    sigma_s = max(1.0, radius * 0.65)
    inv_2ss2 = 1.0 / (2.0 * sigma_s * sigma_s)
    # Use sparse 2-step offsets for wide painterly brush smoothing at fast numpy speed
    offsets = []
    for dy in range(-radius, radius + 1, 2):
        for dx in range(-radius, radius + 1, 2):
            w_s = math.exp(-(dx * dx + dy * dy) * inv_2ss2)
            offsets.append((dy, dx, w_s))
    for _ in range(passes):
        h, w, _ = img.shape
        pad = np.pad(img, ((radius, radius), (radius, radius), (0, 0)), mode="edge")
        acc = np.zeros_like(img)
        wsum = np.zeros((h, w, 1), dtype=np.float32)
        for dy, dx, w_s in offsets:
            neigh = pad[radius + dy : radius + dy + h, radius + dx : radius + dx + w, :]
            diff = neigh - img
            dist2 = diff[:, :, 0] * diff[:, :, 0] + diff[:, :, 1] * diff[:, :, 1] + diff[:, :, 2] * diff[:, :, 2]
            wt = (w_s * np.exp(-dist2 * inv_2sc2))[:, :, None]
            acc += neigh * wt
            wsum += wt
        img = acc / np.maximum(wsum, 1e-6)
    return np.clip(img * 255.0, 0, 255).astype(np.uint8)


def upgrade_tripo_materials(mesh_obj, spec, tmp_dir, info=None):
    """
    4K PBR Character Shading & Multi-Zone Roughness/Metallic Polish for Godot 4 Forward+:
      - Crisp 2048px Base Color albedo (rich noir contrast + micro-detail sharpening)
      - Enhanced 1536px Normal Map blending native Tripo normal + high-pass fur/feather/fabric micro-relief
      - Smart 3D-to-UV Region-Painted Roughness/Metallic (1024px lossless PNG):
          * Eyes / cornea / glass lenses: glossy wet specular (Roughness ~0.08–0.14) to catch pendant light!
          * Gold tusks / brass monocle / gold ring / buttons / brooch: true metallic sheen (Metallic ~0.85, Roughness ~0.22)!
          * Fur / feathers / wool pinstripe / velvet coat / trench coat: rich velvety matte (Roughness ~0.78–0.88, Metallic = 0.0)!
      - Force Sheen Weight = 0.0 & Coat Weight = 0.0 (critical Blender glTF export fix)
    """
    name = spec["name"]
    orm_sz = 1024

    # Precompute 3D-to-UV anatomical region masks if anatomy info is available
    uv_eye_zone = np.zeros((orm_sz, orm_sz), dtype=np.float32)
    uv_glass_zone = np.zeros((orm_sz, orm_sz), dtype=np.float32)
    uv_metal_safe_zone = np.ones((orm_sz, orm_sz), dtype=np.float32)
    uv_tusk_zone = np.zeros((orm_sz, orm_sz), dtype=np.float32)

    if info is not None and len(mesh_obj.data.vertices) > 0:
        pts = _get_verts_gltf_np(mesh_obj)
        fc = spec["face"]
        head_cx = info["head_cx"]
        head_cz = info["head_cz"]
        head_hw = max(0.08, info["head_half_w"])
        head_df = max(0.07, info["head_depth_fwd"])
        face_y_bot = info["face_y_bot"]
        face_y_top = info["face_y_top"]
        face_h = max(0.14, face_y_top - face_y_bot)
        fx = (pts[:, 0] - head_cx) / head_hw
        fy = (pts[:, 1] - face_y_bot) / face_h
        fz = (pts[:, 2] - head_cz) / head_df
        above_neck = np_smoothstep(info["y_neck"] - 0.01, info["y_neck"] + 0.025, pts[:, 1])
        front_eye = np_smoothstep(0.18, 0.45, fz) * above_neck

        ex = float(fc["eye_x"])
        ey = float(fc["eye_y"])
        # Tight anatomical cornea bullseye so wet specular stays strictly on eyeballs (never eyebrow dots/cheeks!)
        eye_v = np.maximum(
            np.exp(-0.5 * (((fx - ex) / 0.15) ** 2 + ((fy - ey) / 0.085) ** 2)),
            np.exp(-0.5 * (((fx + ex) / 0.15) ** 2 + ((fy - ey) / 0.085) ** 2)),
        ).astype(np.float32) * front_eye
        uv_eye_zone = _rasterize_uv_vertex_mask(mesh_obj, eye_v, size=orm_sz, dilate=3)

        glass_v = _compute_glasses_rigid_mask(pts, spec, info)
        if np.any(glass_v > 0.05):
            uv_glass_zone = _rasterize_uv_vertex_mask(mesh_obj, glass_v, size=orm_sz, dilate=5)

        # Restrict color-based gold boosts strictly to real jewelry/tusks/eyewear (never tan coats or plaid vests!)
        if name == "madame-foxy":
            # Gold Art-Deco lapel brooch on upper chest only
            safe_v = (
                (1.0 - above_neck)
                * np_smoothstep(info["y_neck"] - 0.34, info["y_neck"] - 0.24, pts[:, 1])
                * np_smoothstep(0.06, 0.18, pts[:, 2])
            ).astype(np.float32)
            uv_metal_safe_zone = _rasterize_uv_vertex_mask(mesh_obj, safe_v, size=orm_sz, dilate=3)
        elif name == "don-porky":
            # Gold tusks near snout corners + pinky ring on hands + sunglasses frame
            tusk_v = (
                above_neck
                * np_smoothstep(0.16, 0.55, np.abs(fx))
                * (1.0 - np_smoothstep(0.65, 0.88, np.abs(fx)))
                * np_smoothstep(0.10, 0.22, fy)
                * (1.0 - np_smoothstep(0.42, 0.54, fy))
                * np_smoothstep(0.35, 0.65, fz)
            ).astype(np.float32)
            uv_tusk_zone = _rasterize_uv_vertex_mask(mesh_obj, tusk_v, size=orm_sz, dilate=5)
            uv_metal_safe_zone = np.maximum(uv_tusk_zone, uv_glass_zone)
        elif name == "landlord-owl":
            # Brass monocle + waistcoat buttons/watch chain
            uv_metal_safe_zone = uv_glass_zone.copy()
        else:
            # Clucky & Deadpan Shiba: trust Tripo v3.5's native 4K metallic map + glasses rims ONLY (zero cloth false positives!)
            uv_metal_safe_zone = uv_glass_zone.copy()

    for mi, mat in enumerate(mesh_obj.data.materials):
        if mat is None or not mat.use_nodes:
            continue
        if mat.name.endswith("_SeatCapMat"):
            continue
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue

        alb_node = _find_upstream_image_node(bsdf.inputs["Base Color"])
        if alb_node is None or alb_node.image is None:
            continue

        if "Sheen Weight" in bsdf.inputs:
            bsdf.inputs["Sheen Weight"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.36
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.0

        # 1. Clean Stylized 1024px Base Color Albedo (Liar's Bar painterly clarity + bold color blocking, compact GLB ~1.5-4 MB!)
        alb_u8 = None
        alb_1k_f = None
        pil_alb = _extract_pil_from_blender_image(alb_node.image)
        target_alb_dim = 1024
        max_dim = max(pil_alb.size)
        if max_dim > target_alb_dim:
            scale = float(target_alb_dim) / max_dim
            pil_alb = pil_alb.resize((int(round(pil_alb.size[0] * scale)), int(round(pil_alb.size[1] * scale))), Image.LANCZOS)

        raw_u8 = np.asarray(pil_alb, dtype=np.uint8)
        # Gentle edge-preserving painterly smoothing removes noisy Tripo grain while keeping eyes & crisp outlines sharp!
        smooth_u8 = _painterly_bilateral_smooth_rgb(raw_u8, radius=3, sigma_color=0.14, passes=1)
        keep_sharp = np.maximum(uv_eye_zone, uv_glass_zone)
        keep_sharp_u8 = np.clip(keep_sharp * 255.0, 0, 255).astype(np.uint8)
        keep_sharp_alb = np.asarray(
            Image.fromarray(keep_sharp_u8, mode="L").resize((raw_u8.shape[1], raw_u8.shape[0]), Image.BILINEAR),
            dtype=np.float32,
        ) / 255.0
        blend_alb = smooth_u8.astype(np.float32) * (1.0 - keep_sharp_alb[:, :, None]) + raw_u8.astype(np.float32) * keep_sharp_alb[:, :, None]
        pil_alb = Image.fromarray(np.clip(blend_alb, 0, 255).astype(np.uint8), mode="RGB")
        pil_alb = ImageEnhance.Contrast(pil_alb).enhance(1.05)
        pil_alb = ImageEnhance.Color(pil_alb).enhance(1.05)
        alb_u8 = np.asarray(pil_alb, dtype=np.uint8)
        alb_1k_f = np.asarray(pil_alb.resize((orm_sz, orm_sz), Image.LANCZOS), dtype=np.float32) / 255.0
        bimg_alb = _save_and_pack_image(alb_u8, f"{name}_Alb_{mi}", tmp_dir, "sRGB", fmt="JPEG", jpeg_q=91)
        alb_node.image = bimg_alb

        # 2. Clean Matte-Stylized PBR Roughness & Metallic Maps (1024px PNG)
        rgh_node = _find_upstream_image_node(bsdf.inputs["Roughness"])
        met_node = _find_upstream_image_node(bsdf.inputs["Metallic"])

        ao_ch = np.ones((orm_sz, orm_sz), dtype=np.float32)
        r_native = np.full((orm_sz, orm_sz), 0.78, dtype=np.float32)
        m_native = np.zeros((orm_sz, orm_sz), dtype=np.float32)

        is_combined_orm = (
            rgh_node is not None
            and rgh_node.image is not None
            and met_node is not None
            and met_node.image is not None
            and (met_node is rgh_node or met_node.image == rgh_node.image)
        )
        if is_combined_orm:
            pil_r = _extract_pil_from_blender_image(rgh_node.image).resize((orm_sz, orm_sz), Image.LANCZOS)
            arr_r = np.asarray(pil_r, dtype=np.float32) / 255.0
            ao_ch = arr_r[:, :, 0]
            r_native = arr_r[:, :, 1]
            m_native = arr_r[:, :, 2]
        else:
            if rgh_node is not None and rgh_node.image is not None:
                pil_r = _extract_pil_from_blender_image(rgh_node.image).resize((orm_sz, orm_sz), Image.LANCZOS)
                arr_r = np.asarray(pil_r, dtype=np.float32) / 255.0
                r_native = arr_r[:, :, 1]
            if met_node is not None and met_node.image is not None:
                pil_m = _extract_pil_from_blender_image(met_node.image).resize((orm_sz, orm_sz), Image.LANCZOS)
                arr_m = np.asarray(pil_m, dtype=np.float32) / 255.0
                m_native = arr_m[:, :, 2]

        if alb_1k_f is not None:
            lum = 0.299 * alb_1k_f[:, :, 0] + 0.587 * alb_1k_f[:, :, 1] + 0.114 * alb_1k_f[:, :, 2]
            lum_blur = np.asarray(
                Image.fromarray(np.clip(lum * 255.0, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=3.5)),
                dtype=np.float32,
            ) / 255.0
            micro_detail = np.clip(lum - lum_blur, -0.12, 0.12)
            h_deg, sat, val = _rgb_to_hsv_np(alb_1k_f)
        else:
            lum = np.full((orm_sz, orm_sz), 0.5, dtype=np.float32)
            micro_detail = np.zeros((orm_sz, orm_sz), dtype=np.float32)
            h_deg = np.zeros((orm_sz, orm_sz), dtype=np.float32)
            sat = np.zeros((orm_sz, orm_sz), dtype=np.float32)
            val = np.full((orm_sz, orm_sz), 0.5, dtype=np.float32)

        # Zone A: Clean Matte-Stylized Baseline (R = 0.80..0.88, M = 0.0 — zero greasy plastic wash!)
        r_out = np.clip(0.84 + (r_native - 0.65) * 0.10 - micro_detail * 0.18, 0.80, 0.88).astype(np.float32)
        m_out = np.zeros((orm_sz, orm_sz), dtype=np.float32)

        # Zone B: Subtle Metallic Gold Tooth / Sunglasses Frame / Brass Accents (strictly protected from fur/clothes!)
        is_native_metal = m_native > 0.45
        is_gold_tusk = (uv_tusk_zone > 0.35) & (h_deg >= 26.0) & (h_deg <= 58.0) & (sat >= 0.34) & (val >= 0.36)
        is_brass_rim = (uv_glass_zone > 0.30) & (h_deg >= 24.0) & (h_deg <= 56.0) & (sat >= 0.30) & (val >= 0.26)
        metal_w = np.clip(
            np.maximum.reduce([
                np.where(is_native_metal, np.clip((m_native - 0.40) / 0.32, 0.0, 1.0), 0.0),
                np.where(is_gold_tusk, 0.92, 0.0),
                np.where(is_brass_rim, 0.90, 0.0),
            ]),
            0.0,
            1.0,
        ).astype(np.float32)
        r_out = r_out * (1.0 - metal_w) + 0.24 * metal_w
        m_out = np.maximum(m_out, 0.84 * metal_w)

        # Zone C: Crisp Glossy Stylized Eyes & Sunglasses Lenses (R = 0.10..0.15 so cartoon eyes sparkle!)
        eye_cornea_cue = (
            (val < 0.28)
            | ((r_native < 0.36) & (m_native < 0.30))
            | ((name in ("madame-foxy", "landlord-owl", "clucky")) & (sat > 0.35) & (val > 0.25) & (h_deg >= 30.0) & (h_deg <= 165.0))
        )
        eye_gloss_w = np.clip(uv_eye_zone * np.where(eye_cornea_cue, 1.0, 0.0) * (1.0 - metal_w), 0.0, 1.0)
        lens_gloss_w = np.clip(uv_glass_zone * (1.0 - metal_w) * np.where((val < 0.36) | (r_native < 0.38), 1.0, 0.20), 0.0, 1.0)
        optics_w = np.maximum(eye_gloss_w, lens_gloss_w).astype(np.float32)
        r_out = r_out * (1.0 - optics_w) + np.clip(0.10 + 0.04 * (1.0 - optics_w), 0.10, 0.15) * optics_w
        m_out = m_out * (1.0 - optics_w) + 0.02 * optics_w

        # Pack combined glTF ORM image (R=AO, G=Roughness, B=Metallic) and wire cleanly via SeparateColor!
        orm_arr = np.stack([ao_ch, r_out, m_out], axis=-1)
        bimg_orm = _save_and_pack_image(np.clip(orm_arr * 255.0, 0, 255).astype(np.uint8), f"{name}_ORM_{mi}", tmp_dir, "Non-Color", fmt="PNG")

        for sock_name in ("Roughness", "Metallic"):
            for lnk in list(bsdf.inputs[sock_name].links):
                nt.links.remove(lnk)
        for old_n in {rgh_node, met_node}:
            if old_n is not None and old_n != alb_node and old_n.name in nt.nodes:
                if not any(out.is_linked for out in old_n.outputs):
                    nt.nodes.remove(old_n)
        t_orm = nt.nodes.new("ShaderNodeTexImage")
        t_orm.image = bimg_orm
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

        # 3. Clean 1024px Stylized Normal Map (smooth low-sculpt surface without noisy grain!)
        nrm_sz = 1024
        nrm_node = _find_upstream_image_node(bsdf.inputs["Normal"])
        if nrm_node is not None and nrm_node.image is not None:
            pil_nrm = _extract_pil_from_blender_image(nrm_node.image)
            if max(pil_nrm.size) != nrm_sz:
                pil_nrm = pil_nrm.resize((nrm_sz, nrm_sz), Image.LANCZOS)
            pil_nrm = pil_nrm.filter(ImageFilter.GaussianBlur(radius=1.2))
            base_n = np.asarray(pil_nrm, dtype=np.float32) / 255.0
            n1 = base_n * 2.0 - 1.0
            n1[:, :, 0] *= 0.48
            n1[:, :, 1] *= 0.48
            n1[:, :, 2] = np.sqrt(np.maximum(0.08, 1.0 - np.clip(n1[:, :, 0] ** 2 + n1[:, :, 1] ** 2, 0.0, 0.92)))
            nrm_u8 = np.clip((n1 * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
            nrm_node.image = _save_and_pack_image(nrm_u8, f"{name}_Nrm_{mi}", tmp_dir, "Non-Color", fmt="PNG")
            for lnk in list(bsdf.inputs["Normal"].links):
                if lnk.from_node.type == "NORMAL_MAP" and "Strength" in lnk.from_node.inputs:
                    lnk.from_node.inputs["Strength"].default_value = 0.45

        eye_pct = float(np.mean(optics_w > 0.35) * 100.0)
        met_pct = float(np.mean(metal_w > 0.35) * 100.0)
        print(f"  [PBR-Stylized] {name}[mat {mi}]: 1024px Alb + 1024px SmoothNrm + 1024px ORM (glossy_eyes={eye_pct:.1f}%, metallic={met_pct:.1f}%)")


# ---------------------------------------------------------------------------
# Tripo3D A-Pose Ingestion, Auto-Orientation & Seated Normalization
# ---------------------------------------------------------------------------
def _get_verts_gltf_np(mesh_obj) -> np.ndarray:
    """Return N x 3 float32 vertex positions in glTF Y-up coordinates (gx=bx, gy=bz, gz=-by)."""
    n = len(mesh_obj.data.vertices)
    buf = np.empty(n * 3, dtype=np.float32)
    mesh_obj.data.vertices.foreach_get("co", buf)
    bl = buf.reshape((n, 3))
    out = np.empty_like(bl)
    out[:, 0] = bl[:, 0]
    out[:, 1] = bl[:, 2]
    out[:, 2] = -bl[:, 1]
    return out


def _set_verts_gltf_np(mesh_obj, pts_gltf: np.ndarray) -> None:
    bl = np.empty_like(pts_gltf, dtype=np.float32)
    bl[:, 0] = pts_gltf[:, 0]
    bl[:, 1] = -pts_gltf[:, 2]
    bl[:, 2] = pts_gltf[:, 1]
    mesh_obj.data.vertices.foreach_set("co", bl.ravel())
    mesh_obj.data.update()


def _detect_crotch_height(pts: np.ndarray, spec: dict):
    """
    Detect the exact crotch / leg-split height on a full-body standing Tripo mesh
    (already scaled to [0.0, standing_height]).
    Returns `(y_crotch, hips_y, note)`.
    """
    h = float(spec["standing_height"])
    prior_hips = float(spec.get("hips_frac_prior", 0.37)) * h

    # Scan [0.08*H .. 0.48*H] for a clean vertical gap between left (+X) & right (-X) legs near x=0
    torso_band = pts[(pts[:, 1] > 0.45 * h) & (pts[:, 1] < 0.72 * h)]
    if len(torso_band) < 40:
        torso_band = pts
    span_x = float(np.percentile(torso_band[:, 0], 96) - np.percentile(torso_band[:, 0], 4))
    gap_half = max(0.012, min(0.032, 0.04 * span_x))

    leg_split_ys = []
    for f in np.linspace(0.08, 0.48, 32):
        y0 = (f - 0.012) * h
        y1 = (f + 0.012) * h
        sl = pts[(pts[:, 1] >= y0) & (pts[:, 1] <= y1) & (np.abs(pts[:, 0]) < max(0.28, span_x * 0.65))]
        if len(sl) < 16:
            continue
        left_n = int(np.sum(sl[:, 0] > gap_half))
        right_n = int(np.sum(sl[:, 0] < -gap_half))
        mid_n = int(np.sum(np.abs(sl[:, 0]) <= gap_half))
        if left_n >= 8 and right_n >= 8 and mid_n < 0.08 * len(sl):
            leg_split_ys.append(float(f * h))

    if len(leg_split_ys) >= 2:
        y_crotch_det = max(leg_split_ys)
        # Blend gently with prior so long dresses/coats don't push hip joint down to ankles
        y_crotch = max(prior_hips - 0.14, min(prior_hips + 0.04, y_crotch_det))
        hips_y = max(y_crotch + 0.065, prior_hips * 0.90)
        hips_y = min(hips_y, 0.47 * h)
        return y_crotch, hips_y, f"crotch_det={y_crotch_det:.3f}m -> y_crotch={y_crotch:.3f}m, hips_y={hips_y:.3f}m"

    y_crotch = max(0.18 * h, prior_hips - 0.075)
    hips_y = prior_hips
    return y_crotch, hips_y, f"prior_fallback -> y_crotch={y_crotch:.3f}m, hips_y={hips_y:.3f}m"


def import_and_normalize_tripo(glb_path, spec, cap_mat=None):
    """
    Import full-body Tripo3D character `.glb`, bake world transforms, weld UV seams,
    decimate to clean stylized polycount (~15k-20k tris), auto-orient strictly facing +Z (glTF),
    and scale uniformly into full-body standing space: feet planted on Y = 0.0m,
    top of head/ears/comb at `standing_height`, centered at X = 0.0 / Z = 0.0.
    """
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    new_objs = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in new_objs if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh found in {glb_path}")

    for m in meshes:
        mw = m.matrix_world.copy()
        m.parent = None
        m.matrix_world = Matrix.Identity(4)
        m.data.transform(mw)
        m.data.update()

    mesh_obj = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = mesh_obj
        bpy.ops.object.join()

    for o in new_objs:
        if o != mesh_obj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)

    mesh_obj.name = "Character"
    mesh_obj.rotation_mode = "XYZ"
    mesh_obj.matrix_world = Matrix.Identity(4)
    for mod in list(mesh_obj.modifiers):
        mesh_obj.modifiers.remove(mod)
    if mesh_obj.data.shape_keys is not None:
        mesh_obj.shape_key_clear()
    mesh_obj.vertex_groups.clear()

    # Weld split glTF UV-seam vertices (preserves 100% of UVs while preventing morph/skinning cracks!)
    bm_w = bmesh.new()
    bm_w.from_mesh(mesh_obj.data)
    v_before = len(bm_w.verts)
    bmesh.ops.remove_doubles(bm_w, verts=bm_w.verts, dist=1e-5)
    v_after = len(bm_w.verts)
    bm_w.to_mesh(mesh_obj.data)
    bm_w.free()
    mesh_obj.data.update()
    if v_after < v_before:
        print(f"  [Weld] {spec['name']}: welded {v_before - v_after} split UV-seam verts ({v_before} -> {v_after})")

    # Keep clean stylized polycount (~14k-20k tris) for smooth shading & snappy Godot performance
    tri_est = sum(max(1, len(p.vertices) - 2) for p in mesh_obj.data.polygons)
    if tri_est > 21000:
        ratio = 18000.0 / float(tri_est)
        dec = mesh_obj.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = ratio
        bpy.context.view_layer.objects.active = mesh_obj
        mesh_obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=dec.name)
        tri_after = sum(max(1, len(p.vertices) - 2) for p in mesh_obj.data.polygons)
        print(f"  [Decimate] {spec['name']}: {tri_est} -> {tri_after} tris (ratio={ratio:.2f})")
    else:
        print(f"  [Polycount] {spec['name']}: {tri_est} tris (within clean 12k-20k stylized budget)")

    pts = _get_verts_gltf_np(mesh_obj)

    # --- 1. Auto-Orientation (facing +Z in glTF, A-pose arms spanning X, toes/snout pointing +Z) ---
    y_min_raw, y_max_raw = float(pts[:, 1].min()), float(pts[:, 1].max())
    h_raw = max(1e-4, y_max_raw - y_min_raw)
    arm_band = pts[(pts[:, 1] >= y_min_raw + 0.42 * h_raw) & (pts[:, 1] <= y_min_raw + 0.78 * h_raw)]
    if len(arm_band) < 50:
        arm_band = pts
    span_x = float(np.percentile(arm_band[:, 0], 99) - np.percentile(arm_band[:, 0], 1))
    span_z = float(np.percentile(arm_band[:, 2], 99) - np.percentile(arm_band[:, 2], 1))

    def _rot_y(p_arr, deg):
        rad = math.radians(deg)
        c, s = math.cos(rad), math.sin(rad)
        xn = p_arr[:, 0] * c + p_arr[:, 2] * s
        zn = -p_arr[:, 0] * s + p_arr[:, 2] * c
        p_arr[:, 0], p_arr[:, 2] = xn, zn

    if spec.get("yaw_fix_deg") is not None:
        yaw_applied = float(spec["yaw_fix_deg"])
        if abs(yaw_applied) > 1e-3:
            _rot_y(pts, yaw_applied)
        orient_note = f"explicit_yaw={yaw_applied:.0f}"
    else:
        yaw_applied = 0.0
        # Step A: Align arm span along X (Tripo v3.1 exports front facing -X -> -90 deg faces +Z!)
        if span_z > span_x * 1.12:
            _rot_y(pts, -90.0)
            yaw_applied = -90.0
        # Step B: Verify toes & snout protrude toward +Z rather than -Z (flip 180 deg if backwards!)
        feet_pts = pts[pts[:, 1] <= y_min_raw + 0.12 * h_raw]
        ankle_pts = pts[(pts[:, 1] >= y_min_raw + 0.12 * h_raw) & (pts[:, 1] <= y_min_raw + 0.24 * h_raw)]
        head_pts_raw = pts[pts[:, 1] >= y_min_raw + 0.72 * h_raw]
        toe_score = 0.0
        if len(feet_pts) >= 20 and len(ankle_pts) >= 20:
            az = float(np.median(ankle_pts[:, 2]))
            toe_fwd = float(np.percentile(feet_pts[:, 2], 97) - az)
            toe_bwd = float(az - np.percentile(feet_pts[:, 2], 3))
            toe_score = toe_fwd - toe_bwd
        snout_score = 0.0
        if len(head_pts_raw) >= 30:
            hz_med = float(np.median(head_pts_raw[:, 2]))
            snout_fwd = float(np.percentile(head_pts_raw[:, 2], 98) - hz_med)
            snout_bwd = float(hz_med - np.percentile(head_pts_raw[:, 2], 2))
            snout_score = snout_fwd - snout_bwd
        fwd_vote = toe_score * 1.4 + snout_score * 0.8
        if fwd_vote < -0.015 * h_raw:
            _rot_y(pts, 180.0)
            yaw_applied = (yaw_applied + 180.0) % 360.0
        orient_note = f"auto_yaw={yaw_applied:.0f} (span_x={span_x:.2f}, span_z={span_z:.2f}, toe={toe_score:+.3f}, snout={snout_score:+.3f})"
    print(f"  [Orient] {spec['name']}: {orient_note}")

    # --- 2. Full-Body Standing Scale & Grounding (Feet Planted Cleanly on Y = 0.0m!) ---
    y_bot_raw = float(np.percentile(pts[:, 1], 0.15))  # Ignore single stray 1-vert spike, ground soles flat at 0.0
    y_bot_abs = float(pts[:, 1].min())
    y_bot = y_bot_abs if (y_bot_raw - y_bot_abs) < 0.01 * h_raw else y_bot_raw
    y_top_raw = float(pts[:, 1].max())
    full_h_raw = max(1e-4, y_top_raw - y_bot)
    target_h = float(spec["standing_height"])
    scale = target_h / full_h_raw

    # Center X & Z on central torso+pelvis (robust to asymmetric hats/combs/tails)
    torso_mask = (pts[:, 1] >= y_bot + 0.35 * full_h_raw) & (pts[:, 1] <= y_bot + 0.72 * full_h_raw)
    torso_pts = pts[torso_mask] if np.sum(torso_mask) > 50 else pts
    cx_raw = float(np.median(torso_pts[:, 0]))
    cz_raw = float(np.median(torso_pts[:, 2]))

    pts[:, 0] = (pts[:, 0] - cx_raw) * scale
    pts[:, 1] = (pts[:, 1] - y_bot) * scale
    pts[:, 2] = (pts[:, 2] - cz_raw) * scale
    # Clamp any sub-millimeter negative stray vertex strictly to Y >= 0.0m so soles sit flush on floor!
    if float(pts[:, 1].min()) < 0.0:
        pts[:, 1] -= float(pts[:, 1].min())
    _set_verts_gltf_np(mesh_obj, pts)

    print(
        f"  [FullBodyNorm] {spec['name']}: scale={scale:.3f}, "
        f"Y=[{pts[:,1].min():.3f}, {pts[:,1].max():.3f}] (target={target_h:.2f}m), "
        f"X=[{pts[:,0].min():+.3f}, {pts[:,0].max():+.3f}], Z=[{pts[:,2].min():+.3f}, {pts[:,2].max():+.3f}]"
    )

    # Smooth-shade all polygons
    mesh_obj.data.polygons.foreach_set("use_smooth", [True] * len(mesh_obj.data.polygons))
    mesh_obj.data.update()
    return mesh_obj


# ---------------------------------------------------------------------------
# Automatic Anatomical Landmark, Full-Body Leg & A-Pose Arm Centerline Detection
# ---------------------------------------------------------------------------
def _trace_leg_side(pts: np.ndarray, side_sign: float, y_crotch: float, hips_y: float, torso_hw: float, has_tail: bool = False):
    """
    Trace one standing leg (`side_sign = +1` Left, `-1` Right) from hip socket -> knee -> ankle -> toe
    in full-body glTF Y-up space (feet at Y=0.0m). Excludes rear fox tail when `has_tail=True`.
    """
    # Filter to leg column on this side strictly below hips_y (excludes wide A-pose hands & rear tail!)
    leg_max_x = max(0.24, torso_hw * 1.10)
    sx = pts[:, 0] * side_sign
    z_tail_ok = (pts[:, 2] > -0.105) if has_tail else np.ones(len(pts), dtype=bool)
    leg_pts = pts[(sx > 0.008) & (sx < leg_max_x) & (pts[:, 1] <= hips_y + 0.04) & z_tail_ok]
    if len(leg_pts) < 30:
        leg_x = max(0.08, torso_hw * 0.42)
        p_hip = Vector((side_sign * leg_x, hips_y, 0.0))
        p_knee = Vector((side_sign * leg_x, hips_y * 0.52, 0.015))
        p_ank = Vector((side_sign * leg_x, max(0.065, hips_y * 0.13), -0.01))
        p_toe = Vector((side_sign * leg_x, 0.025, 0.10))
        return p_hip, p_knee, p_ank, p_toe, False

    def _slice_med(y_target, band=0.035, fallback_x=0.10, fallback_z=0.0):
        sl = leg_pts[np.abs(leg_pts[:, 1] - y_target) <= band]
        if len(sl) < 8:
            sl = leg_pts[np.abs(leg_pts[:, 1] - y_target) <= band * 2.2]
        if len(sl) >= 4:
            return float(np.median(sl[:, 0])), float(np.median(sl[:, 2]))
        return side_sign * fallback_x, fallback_z

    y_ankle = max(0.062, min(0.115, hips_y * 0.145))
    y_knee = y_ankle + 0.50 * (hips_y - y_ankle)

    # Sample upper thigh slightly below crotch so hip_x tracks the real femur axis!
    thigh_sample_y = max(y_knee + 0.04, min(y_crotch - 0.02, hips_y - 0.04))
    hx, hz = _slice_med(thigh_sample_y, band=0.045, fallback_x=torso_hw * 0.42)
    kx, kz = _slice_med(y_knee, band=0.04, fallback_x=abs(hx))
    ax, az = _slice_med(y_ankle, band=0.032, fallback_x=abs(kx))

    # Clamp hip socket lateral offset inside sensible pelvic bounds
    hx = side_sign * max(0.055, min(torso_hw * 0.72, abs(hx)))

    # Detect actual toe tip forward along the shoe/foot (y < y_ankle)
    foot_sl = leg_pts[leg_pts[:, 1] <= y_ankle + 0.015]
    if len(foot_sl) >= 8:
        toe_z = max(az + 0.085, float(np.percentile(foot_sl[:, 2], 95)))
        toe_x = float(np.median(foot_sl[:, 0]))
    else:
        toe_z = az + 0.105
        toe_x = ax

    p_hip = Vector((hx, hips_y, hz))
    p_knee = Vector((kx, y_knee, kz))
    p_ank = Vector((ax, y_ankle, az))
    p_toe = Vector((toe_x, max(0.022, y_ankle * 0.32), toe_z))
    return p_hip, p_knee, p_ank, p_toe, True


def _trace_arm_side(pts: np.ndarray, side_sign: float, y_neck: float, hips_y: float, torso_hw: float, max_hand_len: float = 0.145):
    """
    Trace the exact 3D centerline of one A-pose arm (`side_sign = +1` Left, `-1` Right)
    from shoulder socket -> elbow -> wrist -> hand tip in glTF Y-up space.
    """
    sx = pts[:, 0] * side_sign  # positive outward along this arm
    upper_pts = pts[pts[:, 1] >= max(0.22, hips_y - 0.18)]
    if len(upper_pts) < 40:
        upper_pts = pts
    max_x = float(np.percentile(upper_pts[:, 0] * side_sign, 99.6))

    # Shoulder joint sits right around the torso outer edge just below the neck
    y_sh_est = y_neck - 0.085
    x_sh = max(torso_hw * 0.88, min(max_x * 0.42, torso_hw * 1.05))

    if max_x < x_sh + 0.14:
        p_sh = Vector((side_sign * torso_hw * 0.92, y_sh_est, -0.01))
        p_el = Vector((side_sign * (torso_hw + 0.13), y_sh_est - 0.21, 0.01))
        p_wr = Vector((side_sign * (torso_hw + 0.21), y_sh_est - 0.40, 0.03))
        p_ht = Vector((side_sign * (torso_hw + 0.25), y_sh_est - 0.48, 0.04))
        return p_sh, p_el, p_wr, p_ht, torso_hw * 0.85, False

    xs = np.linspace(x_sh, max_x, 11)
    arm_pts = []
    prev_y = y_sh_est
    prev_z = 0.0
    for i in range(len(xs) - 1):
        xa, xb = float(xs[i]), float(xs[i + 1])
        y_lo = max(0.22, prev_y - 0.22) if i > 0 else max(hips_y + 0.12, y_neck - 0.24)
        y_hi = min(y_neck + 0.03, prev_y + 0.14) if i > 0 else y_neck + 0.01
        mask = (sx >= xa) & (sx <= xb) & (pts[:, 1] >= y_lo) & (pts[:, 1] <= y_hi)
        sl = pts[mask]
        if len(sl) < 8:
            sl = pts[(sx >= xa) & (sx <= xb) & (pts[:, 1] >= max(0.20, hips_y - 0.18)) & (pts[:, 1] <= y_neck + 0.04)]
        if len(sl) >= 4:
            if i <= 1 and len(sl) > 25:
                y_cut = float(np.percentile(sl[:, 1], 45))
                sl_hi = sl[sl[:, 1] >= y_cut]
                if len(sl_hi) >= 8:
                    sl = sl_hi
            px = float(np.median(sl[:, 0]))
            py = float(np.median(sl[:, 1]))
            pz = float(np.median(sl[:, 2]))
            arm_pts.append(Vector((px, py, pz)))
            prev_y, prev_z = py, pz
        else:
            arm_pts.append(Vector((side_sign * 0.5 * (xa + xb), prev_y - 0.03, prev_z)))

    for _ in range(2):
        sm = [arm_pts[0]]
        for i in range(1, len(arm_pts) - 1):
            sm.append(arm_pts[i - 1] * 0.25 + arm_pts[i] * 0.50 + arm_pts[i + 1] * 0.25)
        sm.append(arm_pts[-1])
        arm_pts = sm

    dists = [0.0]
    for i in range(1, len(arm_pts)):
        dists.append(dists[-1] + (arm_pts[i] - arm_pts[i - 1]).length)
    total_len = max(1e-4, dists[-1])

    def sample_at(frac):
        target_d = frac * total_len
        for i in range(1, len(dists)):
            if dists[i] >= target_d:
                seg_l = max(1e-6, dists[i] - dists[i - 1])
                t = (target_d - dists[i - 1]) / seg_l
                return arm_pts[i - 1].lerp(arm_pts[i], t)
        return arm_pts[-1].copy()

    wr_frac = max(0.76, min(0.86, 1.0 - max_hand_len / max(0.25, total_len)))
    el_frac = wr_frac * 0.54
    p_sh = sample_at(0.02)
    p_el = sample_at(el_frac)
    p_wr = sample_at(wr_frac)
    p_ht = sample_at(1.00)

    if (p_ht - p_wr).length < 0.095:
        fdir = (p_wr - p_el).normalized()
        p_ht = p_wr + fdir * 0.120

    x_armpit = max(torso_hw * 0.80, abs(p_sh.x) - 0.020)
    return p_sh, p_el, p_wr, p_ht, x_armpit, True


def analyze_character_anatomy(mesh_obj, spec):
    """Detect exact full-body legs, hips, torso, neck, head, face, ear/comb, and A-pose arm landmarks."""
    pts = _get_verts_gltf_np(mesh_obj)
    top_y = float(spec["standing_height"])
    y_crotch, hips_y, crotch_note = _detect_crotch_height(pts, spec)
    upper_h = max(0.45, top_y - hips_y)
    print(f"  [Hips] {spec['name']}: {crotch_note}")

    # --- 1. Detect Neck Height (central width local minimum near species prior above hips_y) ---
    prior_y = hips_y + float(spec["neck_frac_prior"]) * upper_h
    neck_band = float(spec.get("neck_search_band", 0.09))
    search_ys = np.linspace(prior_y - neck_band, prior_y + neck_band, 19)
    best_y = prior_y
    best_score = 1e9
    for sy in search_ys:
        sl = pts[(np.abs(pts[:, 1] - sy) < 0.018) & (np.abs(pts[:, 0]) < 0.24)]
        if len(sl) < 15:
            continue
        w = float(np.percentile(sl[:, 0], 92) - np.percentile(sl[:, 0], 8))
        prior_pen = 0.28 * abs(sy - prior_y)
        score = w + prior_pen
        if score < best_score:
            best_score = score
            best_y = float(sy)
    y_neck = best_y

    # --- 2. Auto-refine torso half-width gently from actual chest slice below armpits ---
    torso_hw_prior = float(spec.get("torso_hw", 0.20))
    chest_sl = pts[(pts[:, 1] >= hips_y + 0.12) & (pts[:, 1] <= y_neck - 0.14) & (np.abs(pts[:, 0]) < torso_hw_prior * 1.35)]
    if len(chest_sl) >= 40:
        meas_hw = float(np.percentile(np.abs(chest_sl[:, 0]), 86))
        torso_hw = 0.55 * torso_hw_prior + 0.45 * max(0.11, min(0.30, meas_hw))
    else:
        torso_hw = torso_hw_prior

    # --- 3. Head Bounding Box & Facial Coordinate Frame ---
    head_pts = pts[(pts[:, 1] >= y_neck - 0.01) & (np.abs(pts[:, 0]) <= max(0.32, torso_hw * 1.50))]
    if len(head_pts) < 40:
        head_pts = pts[pts[:, 1] >= y_neck - 0.02]

    head_cx = float(np.median(head_pts[:, 0]))
    head_cz = float(np.median(head_pts[:, 2]))
    head_y_max = float(head_pts[:, 1].max())
    head_h = max(0.18, head_y_max - y_neck)
    face_top_frac = float(spec["face"]["face_top_frac"])
    face_y_bot = y_neck + 0.02
    face_y_top = y_neck + face_top_frac * head_h

    face_core = head_pts[(head_pts[:, 1] >= face_y_bot) & (head_pts[:, 1] <= face_y_top)]
    if len(face_core) < 30:
        face_core = head_pts
    head_half_w = max(0.085, float(np.percentile(np.abs(face_core[:, 0] - head_cx), 93)))
    head_z_front = float(np.percentile(face_core[:, 2], 99))
    head_z_back = float(np.percentile(face_core[:, 2], 2))
    head_depth_fwd = max(0.08, head_z_front - head_cz)

    # --- 4. Trace Left (+X) and Right (-X) Standing Legs ---
    has_tail = bool(spec.get("has_tail", False))
    hip_l, knee_l, ank_l, toe_l, ok_leg_l = _trace_leg_side(pts, +1.0, y_crotch, hips_y, torso_hw, has_tail=has_tail)
    hip_r, knee_r, ank_r, toe_r, ok_leg_r = _trace_leg_side(pts, -1.0, y_crotch, hips_y, torso_hw, has_tail=has_tail)

    def _sym_pair(pl, pr):
        mx = 0.5 * (abs(pl.x) + abs(pr.x))
        my = 0.5 * (pl.y + pr.y)
        mz = 0.5 * (pl.z + pr.z)
        nl = Vector((pl.x * 0.75 + mx * 0.25, pl.y * 0.75 + my * 0.25, pl.z * 0.75 + mz * 0.25))
        nr = Vector((pr.x * 0.75 - mx * 0.25, pr.y * 0.75 + my * 0.25, pr.z * 0.75 + mz * 0.25))
        return nl, nr

    if ok_leg_l and ok_leg_r:
        hip_l, hip_r = _sym_pair(hip_l, hip_r)
        knee_l, knee_r = _sym_pair(knee_l, knee_r)
        ank_l, ank_r = _sym_pair(ank_l, ank_r)
        toe_l, toe_r = _sym_pair(toe_l, toe_r)

    # --- 5. Trace Left (+X) and Right (-X) A-Pose Arms ---
    max_hlen = float(spec.get("max_hand_len", 0.145))
    sh_l, el_l, wr_l, ht_l, armpit_l, ok_l = _trace_arm_side(pts, +1.0, y_neck, hips_y, torso_hw, max_hlen)
    sh_r, el_r, wr_r, ht_r, armpit_r, ok_r = _trace_arm_side(pts, -1.0, y_neck, hips_y, torso_hw, max_hlen)

    if ok_l and ok_r:
        sh_l, sh_r = _sym_pair(sh_l, sh_r)
        el_l, el_r = _sym_pair(el_l, el_r)
        wr_l, wr_r = _sym_pair(wr_l, wr_r)
        ht_l, ht_r = _sym_pair(ht_l, ht_r)

    # --- 6. Detect Ear_L / Ear_R / Comb Peaks ---
    upper_head = head_pts[head_pts[:, 1] >= face_y_top - 0.03]
    ears = {}
    if "Ear_L" in spec["extra_bones"]:
        el_pts = upper_head[upper_head[:, 0] > head_cx + head_half_w * 0.22]
        er_pts = upper_head[upper_head[:, 0] < head_cx - head_half_w * 0.22]
        if len(el_pts) >= 12 and len(er_pts) >= 12:
            ear_l_tip = Vector((float(np.percentile(el_pts[:, 0], 85)), float(np.percentile(el_pts[:, 1], 92)), float(np.median(el_pts[:, 2]))))
            ear_r_tip = Vector((float(np.percentile(er_pts[:, 0], 15)), float(np.percentile(er_pts[:, 1], 92)), float(np.median(er_pts[:, 2]))))
        else:
            ear_l_tip = Vector((head_cx + head_half_w * 0.85, head_y_max - 0.02, head_cz))
            ear_r_tip = Vector((head_cx - head_half_w * 0.85, head_y_max - 0.02, head_cz))
        ear_l_base = Vector((head_cx + head_half_w * 0.55, face_y_top - 0.02, head_cz))
        ear_r_base = Vector((head_cx - head_half_w * 0.55, face_y_top - 0.02, head_cz))
        if (ear_l_tip - ear_l_base).length < 0.05:
            ear_l_tip = ear_l_base + Vector((0.04, 0.08, 0.0))
        if (ear_r_tip - ear_r_base).length < 0.05:
            ear_r_tip = ear_r_base + Vector((-0.04, 0.08, 0.0))
        ears["Ear_L"] = (ear_l_base, ear_l_tip)
        ears["Ear_R"] = (ear_r_base, ear_r_tip)

    if "Comb" in spec["extra_bones"]:
        c_pts = upper_head[np.abs(upper_head[:, 0] - head_cx) < head_half_w * 0.55]
        comb_base = Vector((head_cx, face_y_top - 0.01, head_cz + 0.01))
        if len(c_pts) >= 12:
            comb_tip = Vector((float(np.median(c_pts[:, 0])), float(np.percentile(c_pts[:, 1], 95)), float(np.median(c_pts[:, 2]))))
        else:
            comb_tip = Vector((head_cx, head_y_max - 0.01, head_cz + 0.02))
        if (comb_tip - comb_base).length < 0.05:
            comb_tip = comb_base + Vector((0.0, 0.09, 0.01))
        ears["Comb"] = (comb_base, comb_tip)

    # Jaw pivot & tip
    fc = spec["face"]
    face_h_a = max(0.14, face_y_top - face_y_bot)
    jaw_pivot_y = face_y_bot + float(fc["jaw_pivot_y"]) * face_h_a
    jaw_pivot_z_frac = float(fc.get("jaw_pivot_z_frac", 0.46))
    jaw_pivot = Vector((head_cx, jaw_pivot_y, head_cz + head_depth_fwd * jaw_pivot_z_frac))
    jaw_tip_y = face_y_bot + float(fc.get("jaw_fy_min", 0.08)) * face_h_a + 0.015
    jaw_tip = Vector((head_cx, jaw_tip_y, head_cz + head_depth_fwd * 0.95))

    def _sample_front_surface(target_fx: float, target_fy: float):
        tx = head_cx + target_fx * head_half_w
        ty = face_y_bot + target_fy * face_h_a
        sl = pts[(np.abs(pts[:, 0] - tx) < 0.025) & (np.abs(pts[:, 1] - ty) < 0.014) & (pts[:, 2] > head_cz)]
        if len(sl) < 5:
            sl = pts[(np.abs(pts[:, 0] - tx) < 0.045) & (np.abs(pts[:, 1] - ty) < 0.024) & (pts[:, 2] > head_cz)]
        tz = float(np.percentile(sl[:, 2], 96.0)) if len(sl) >= 3 else (head_cz + head_depth_fwd * 0.92)
        return Vector((tx, ty, tz))

    mouth_center_g = _sample_front_surface(float(fc.get("mouth_contact_fx", 0.0)), float(fc.get("mouth_contact_fy", fc["mouth_y"])))
    drink_lip_g = _sample_front_surface(float(fc.get("mouth_contact_fx", 0.0)), float(fc.get("drink_lip_fy", fc["mouth_y"] - 0.02)))

    info = {
        "y_crotch": y_crotch,
        "hips_y": hips_y,
        "seat_y": hips_y,  # Legacy alias for torso-band calculations
        "top_y": top_y,
        "y_neck": y_neck,
        "torso_hw": torso_hw,
        "head_cx": head_cx,
        "head_cz": head_cz,
        "head_y_max": head_y_max,
        "head_half_w": head_half_w,
        "head_z_front": head_z_front,
        "head_z_back": head_z_back,
        "head_depth_fwd": head_depth_fwd,
        "face_y_bot": face_y_bot,
        "face_y_top": face_y_top,
        "jaw_pivot": jaw_pivot,
        "jaw_tip": jaw_tip,
        "mouth_center_g": mouth_center_g,
        "drink_lip_g": drink_lip_g,
        "leg_L": {"hip": hip_l, "knee": knee_l, "ankle": ank_l, "toe": toe_l, "ok": ok_leg_l},
        "leg_R": {"hip": hip_r, "knee": knee_r, "ankle": ank_r, "toe": toe_r, "ok": ok_leg_r},
        "arm_L": {"sh": sh_l, "el": el_l, "wr": wr_l, "ht": ht_l, "armpit_x": armpit_l, "ok": ok_l},
        "arm_R": {"sh": sh_r, "el": el_r, "wr": wr_r, "ht": ht_r, "armpit_x": armpit_r, "ok": ok_r},
        "ears": ears,
    }
    print(
        f"  [Anatomy] {spec['name']}: hips_y={hips_y:.3f} (crotch={y_crotch:.3f}), y_neck={y_neck:.3f}, "
        f"torso_hw={torso_hw:.3f}, knee_L=({knee_l.x:+.2f},{knee_l.y:.2f}), ank_L=({ank_l.x:+.2f},{ank_l.y:.2f}), "
        f"sh_R=({sh_r.x:+.2f},{sh_r.y:.2f}), wr_R=({wr_r.x:+.2f},{wr_r.y:.2f})"
    )
    return info


# ---------------------------------------------------------------------------
# Standardized Full-Body Skeleton3D Construction
# ---------------------------------------------------------------------------
def build_standard_armature(spec, info):
    """
    Build the exact standardized Full-Body Skeleton3D bone hierarchy in A-pose:
      Root (Y=0) -> Hips (Y=hips_y) -> Spine -> Chest -> Neck -> Head -> (Jaw, Ear_L/Ear_R or Comb)
                                             |-> Shoulder_L -> UpperArm_L -> ForeArm_L -> Hand_L
                                             |-> Shoulder_R -> UpperArm_R -> ForeArm_R -> Hand_R
                    |-> Thigh_L -> Shin_L -> Foot_L
                    |-> Thigh_R -> Shin_R -> Foot_R
    Leg bones are roll-aligned so Bone +X == Skeleton +X (+left):
      - Thigh_L/R: X = -88 deg pitches leg FORWARD (+Z)
      - Shin_L/R:  X = +88 deg bends knee DOWN (-Y)
      - Foot_L/R:  X =   0 deg stays flat & level
    """
    arm_data = bpy.data.armatures.new("Armature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    hips_y = info["hips_y"]
    y_neck = info["y_neck"]
    head_cx = info["head_cx"]
    head_cz = info["head_cz"]
    hip_z = 0.5 * (info["leg_L"]["hip"].z + info["leg_R"]["hip"].z)
    y_chest_top = y_neck - 0.095
    y_spine_top = hips_y + 0.48 * (y_chest_top - hips_y)
    y_hips_top = hips_y + 0.20 * (y_chest_top - hips_y)
    y_head_top = min(info["head_y_max"] - 0.03, info["face_y_top"] + 0.05)
    if y_head_top < y_neck + 0.14:
        y_head_top = y_neck + 0.16

    def add_bone(bname, head_g, tail_g, parent_name=None, connect=False, roll_target=Vector((0, -1, 0))):
        b = eb.new(bname)
        b.head = gltf_to_bl(head_g)
        b.tail = gltf_to_bl(tail_g)
        if (b.tail - b.head).length < 0.01:
            b.tail = b.head + Vector((0.0, 0.0, 0.05))
        if parent_name:
            b.parent = eb[parent_name]
            b.use_connect = connect
        b.align_roll(roll_target)
        return b

    # Root at floor Y = 0.0m; Hips unconnected child at Y = hips_y so Godot can drop Hips cleanly when seated!
    add_bone("Root", (0.0, 0.0, 0.0), (0.0, 0.10, 0.0), None, False, roll_target=Vector((0, -1, 0)))
    add_bone("Hips", (0.0, hips_y, hip_z), (0.0, y_hips_top, hip_z), "Root", False, roll_target=Vector((0, -1, 0)))
    add_bone("Spine", (0.0, y_hips_top, hip_z), (0.0, y_spine_top, hip_z * 0.5), "Hips", True, roll_target=Vector((0, -1, 0)))
    add_bone("Chest", (0.0, y_spine_top, hip_z * 0.5), (0.0, y_chest_top, head_cz * 0.4), "Spine", True, roll_target=Vector((0, -1, 0)))
    add_bone("Neck", (0.0, y_chest_top, head_cz * 0.4), (head_cx * 0.5, y_neck, head_cz * 0.8), "Chest", True, roll_target=Vector((0, -1, 0)))
    add_bone("Head", (head_cx * 0.5, y_neck, head_cz * 0.8), (head_cx, y_head_top, head_cz), "Neck", True, roll_target=Vector((0, -1, 0)))

    # Jaw (child of Head; positive X rotates downward to open mouth!)
    add_bone("Jaw", info["jaw_pivot"], info["jaw_tip"], "Head", False, roll_target=Vector((0, 0, -1)))

    # Optional expressive ears / comb
    for ex_name, (ebase, etip) in info["ears"].items():
        add_bone(ex_name, ebase, etip, "Head", False, roll_target=Vector((0, -1, 0)))

    # Arms (Shoulder -> UpperArm -> ForeArm -> Hand)
    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        arm_info = info[f"arm_{tag}"]
        sh = arm_info["sh"]
        el = arm_info["el"]
        wr = arm_info["wr"]
        ht = arm_info["ht"]
        clav = Vector((side_sign * 0.045, sh.y + 0.015, sh.z * 0.5))

        add_bone(f"Shoulder_{tag}", clav, sh, "Chest", False, roll_target=Vector((0, -1, 0)))
        add_bone(f"UpperArm_{tag}", sh, el, f"Shoulder_{tag}", True, roll_target=Vector((0, -1, 0)))
        add_bone(f"ForeArm_{tag}", el, wr, f"UpperArm_{tag}", True, roll_target=Vector((0, -1, 0)))
        add_bone(f"Hand_{tag}", wr, ht, f"ForeArm_{tag}", True, roll_target=Vector((0, -1, 0)))

    # Legs (Hips -> Thigh -> Shin -> Foot)
    # Roll target Blender +Y (= glTF -Z) for downward Thigh/Shin and Blender -Z (= glTF -Y) for forward Foot
    # guarantees Bone +X == Skeleton +X (+left) on ALL leg bones!
    for tag in ("L", "R"):
        leg_i = info[f"leg_{tag}"]
        add_bone(f"Thigh_{tag}", leg_i["hip"], leg_i["knee"], "Hips", False, roll_target=Vector((0, 1, 0)))
        add_bone(f"Shin_{tag}", leg_i["knee"], leg_i["ankle"], f"Thigh_{tag}", True, roll_target=Vector((0, 1, 0)))
        add_bone(f"Foot_{tag}", leg_i["ankle"], leg_i["toe"], f"Shin_{tag}", True, roll_target=Vector((0, 0, -1)))

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.rotation_mode = "XYZ"
    return arm_obj


# ---------------------------------------------------------------------------
# Clean A-Pose Hybrid Spatial + Topology-Smoothed Skin Weighting
# ---------------------------------------------------------------------------
def _point_to_segment_dist_and_t(pts: np.ndarray, a: np.ndarray, b: np.ndarray):
    ab = b - a
    len_sq = float(np.dot(ab, ab))
    if len_sq < 1e-8:
        d = np.linalg.norm(pts - a[None, :], axis=1)
        return d, np.zeros(len(pts), dtype=np.float32)
    t = np.clip(np.sum((pts - a[None, :]) * ab[None, :], axis=1) / len_sq, 0.0, 1.0)
    proj = a[None, :] + t[:, None] * ab[None, :]
    d = np.linalg.norm(pts - proj, axis=1)
    return d.astype(np.float32), t.astype(np.float32)


def _compute_glasses_rigid_mask(pts: np.ndarray, spec: dict, info: dict) -> np.ndarray:
    """
    Return a [0..1] per-vertex mask identifying rigid eyewear (Clucky's giant round spectacles,
    Don Porky's round sunglasses, Landlord Owl's gold monocle) so eyewear vertices stay 100%
    pinned to `Head` (0.0 weight on `Jaw`) and suffer ZERO warping across ALL facial BlendShapes!
    """
    n_verts = len(pts)
    name = spec["name"]
    if not spec.get("has_glasses", False):
        return np.zeros(n_verts, dtype=np.float32)

    head_cx = info["head_cx"]
    head_cz = info["head_cz"]
    head_hw = max(0.08, info["head_half_w"])
    head_df = max(0.07, info["head_depth_fwd"])
    face_y_bot = info["face_y_bot"]
    face_y_top = info["face_y_top"]
    face_h = max(0.14, face_y_top - face_y_bot)

    fx = (pts[:, 0] - head_cx) / head_hw
    fy = (pts[:, 1] - face_y_bot) / face_h
    fz = (pts[:, 2] - head_cz) / head_df
    above_neck = np_smoothstep(info["y_neck"], info["y_neck"] + 0.03, pts[:, 1])

    if name == "clucky":
        # Clucky's huge round glasses extend down to fy=0.185 and out to |fx|=1.09!
        # Keep the entire left/right lens+rim+temple zone AND nose bridge 100% rigid,
        # leaving ONLY the narrow central beak/lower-mandible/wattles (|fx|<0.18, fy<0.34) free to open!
        rims_and_temples = (
            np_smoothstep(0.14, 0.24, np.abs(fx))
            * (1.0 - np_smoothstep(1.12, 1.28, np.abs(fx)))
            * np_smoothstep(0.10, 0.18, fy)
            * (1.0 - np_smoothstep(0.76, 0.85, fy))
            * np_smoothstep(-0.04, 0.12, fz)
        )
        bridge = (
            (1.0 - np_smoothstep(0.20, 0.30, np.abs(fx)))
            * np_smoothstep(0.42, 0.50, fy)
            * (1.0 - np_smoothstep(0.74, 0.83, fy))
            * np_smoothstep(0.10, 0.26, fz)
        )
        return np.clip(np.maximum(rims_and_temples, bridge) * above_neck, 0.0, 1.0).astype(np.float32)

    if name == "don-porky":
        # Round sunglasses + bridge + wire temple arms (fx in [-0.85,+0.85], fy in [0.40,0.80], fz > 0.12)
        shades = (
            (1.0 - np_smoothstep(0.95, 1.15, np.abs(fx)))
            * np_smoothstep(0.38, 0.45, fy)
            * (1.0 - np_smoothstep(0.78, 0.86, fy))
            * np_smoothstep(0.08, 0.22, fz)
        )
        return np.clip(shades * above_neck, 0.0, 1.0).astype(np.float32)

    # landlord-owl: golden monocle on left eye (fx in [+0.06, +0.94], fy in [0.30, 0.84], fz > 0.16)
    monocle = (
        np_smoothstep(0.04, 0.14, fx)
        * (1.0 - np_smoothstep(0.84, 0.98, fx))
        * np_smoothstep(0.28, 0.36, fy)
        * (1.0 - np_smoothstep(0.76, 0.86, fy))
        * np_smoothstep(0.14, 0.28, fz)
    )
    return np.clip(monocle * above_neck, 0.0, 1.0).astype(np.float32)


def _compute_tight_jaw_mask(pts: np.ndarray, spec: dict, info: dict, glasses_rigid: np.ndarray):
    """
    Compute a surgical, zero-bleed lower-jaw / lower-beak / chin pocket mask AND a hard
    post-smoothing confinement mask so:
      - ZERO weight or morph displacement ever touches upper snout, nostrils, upper lip,
        golden tusks, cheeks/jowls, eyewear, wattles/beard below chin, neck, or shirt collar!
      - Smooth C1 falloff strictly inside the narrow lower-lip/chin pocket.
    """
    fc = spec["face"]
    head_cx = info["head_cx"]
    head_cz = info["head_cz"]
    head_hw = max(0.08, info["head_half_w"])
    head_df = max(0.07, info["head_depth_fwd"])
    face_y_bot = info["face_y_bot"]
    face_y_top = info["face_y_top"]
    face_h = max(0.14, face_y_top - face_y_bot)
    y_neck = info["y_neck"]

    fx = (pts[:, 0] - head_cx) / head_hw
    fy = (pts[:, 1] - face_y_bot) / face_h
    fz = (pts[:, 2] - head_cz) / head_df

    fy_min = float(fc.get("jaw_fy_min", 0.06))
    fy_max = float(fc.get("jaw_fy_max", fc["mouth_y"] - 0.02))
    fx_lo = float(fc.get("jaw_fx_lo", 0.16))
    fx_hi = float(fc.get("jaw_fx_hi", 0.30))
    fz_lo = float(fc.get("jaw_fz_lo", 0.50))
    fz_hi = float(fc.get("jaw_fz_hi", 0.76))

    # Strict vertical window: cleanly above neck/collar/wattles and strictly below upper lip/snout/nose!
    y_neck_guard = np_smoothstep(y_neck + 0.008, y_neck + 0.026, pts[:, 1])
    w_y_lo = np_smoothstep(fy_min - 0.025, fy_min + 0.045, fy)
    w_y_hi = 1.0 - np_smoothstep(fy_max - 0.040, fy_max + 0.015, fy)
    w_x = 1.0 - np_smoothstep(fx_lo, fx_hi, np.abs(fx))
    w_z = np_smoothstep(fz_lo, fz_hi, fz)

    rigid_keep = (1.0 - glasses_rigid).astype(np.float32)
    soft_mask = np.clip(y_neck_guard * w_y_lo * w_y_hi * w_x * w_z * rigid_keep, 0.0, 1.0).astype(np.float32)

    # Hard anatomical confinement applied AFTER Laplacian weight smoothing so Jaw weight
    # NEVER bleeds onto tusks, upper lip, snout, cheeks, glasses, neck, or collar!
    hard_bound = (
        np_smoothstep(y_neck + 0.006, y_neck + 0.018, pts[:, 1])
        * np_smoothstep(fy_min - 0.035, fy_min + 0.010, fy)
        * (1.0 - np_smoothstep(fy_max - 0.010, fy_max + 0.022, fy))
        * (1.0 - np_smoothstep(fx_hi - 0.02, fx_hi + 0.04, np.abs(fx)))
        * np_smoothstep(fz_lo - 0.06, fz_lo + 0.06, fz)
        * (glasses_rigid < 0.05).astype(np.float32)
    ).astype(np.float32)
    return soft_mask, hard_bound


def paint_clean_weights(mesh_obj, arm_obj, spec, info):
    """
    Compute clean, zero-bleed analytical skin weights in A-pose, run 3 iterations of
    topology-aware Laplacian edge smoothing (preserving torso/arm separation),
    enforce max-4 bone influences per vertex, and normalize cleanly to 1.0.
    """
    mesh_obj.parent = arm_obj
    mesh_obj.matrix_parent_inverse = Matrix.Identity(4)
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    bone_names = [b.name for b in arm_obj.data.bones]
    b_idx = {bn: i for i, bn in enumerate(bone_names)}
    for bn in bone_names:
        if bn not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=bn)

    pts = _get_verts_gltf_np(mesh_obj)
    n_verts = len(pts)
    n_bones = len(bone_names)
    W = np.zeros((n_verts, n_bones), dtype=np.float32)

    gx = pts[:, 0]
    gy = pts[:, 1]
    gz = pts[:, 2]

    hips_y = info["hips_y"]
    y_crotch = info["y_crotch"]
    y_neck = info["y_neck"]
    y_chest_top = y_neck - 0.095
    y_spine_top = hips_y + 0.48 * (y_chest_top - hips_y)
    y_hips_top = hips_y + 0.20 * (y_chest_top - hips_y)
    head_cx = info["head_cx"]
    head_cz = info["head_cz"]
    head_hw = info["head_half_w"]
    face_y_bot = info["face_y_bot"]
    face_y_top = info["face_y_top"]

    # --- 1. Base Torso / Spine / Neck / Head / Jaw / Ear Weights ---
    # IMPORTANT: Root stays at 0.0 skin weight so translating Hips (e.g. sitting on a chair)
    # moves the entire pelvis + legs cleanly with ZERO vertices pinned to floor!
    u_spine = np_smoothstep(y_hips_top - 0.03, y_spine_top + 0.04, gy)
    u_chest = np_smoothstep(y_spine_top - 0.04, y_spine_top + 0.10, gy)

    w_hips = 1.0 - u_spine
    w_spine = u_spine * (1.0 - u_chest)
    w_chest = u_chest

    # Neck & Head transition (forward face/snout shield protects snouts & jowls from collar shear!)
    dz_rear = np.minimum(gz - head_cz, 0.0)
    r_neck = np.hypot(gx - head_cx, dz_rear)
    above_collar = np_smoothstep(y_neck - 0.015, y_neck + 0.032, gy)
    radial_neck = 1.0 - np_smoothstep(head_hw * 0.92, head_hw * 1.62, r_neck)
    fwd_face_mask = np_smoothstep(head_cz + 0.02, head_cz + 0.09, gz) * np_smoothstep(y_neck - 0.030, y_neck + 0.010, gy)
    collar_mask = np.maximum(np.maximum(above_collar, radial_neck), fwd_face_mask)
    if spec["name"] in ("don-porky", "deadpan-shiba", "landlord-owl"):
        u_head_zone = np_smoothstep(y_chest_top - 0.01, y_neck + 0.022, gy) * collar_mask
        w_head = np.maximum(np_smoothstep(0.38, 0.88, u_head_zone), fwd_face_mask)
    else:
        u_head_zone = np_smoothstep(y_chest_top - 0.02, y_neck + 0.04, gy) * collar_mask
        w_head = np_smoothstep(0.42, 0.96, u_head_zone)
    w_neck = np.clip(u_head_zone - w_head, 0.0, 1.0)
    torso_keep = np.clip(1.0 - w_head - w_neck, 0.0, 1.0)

    W[:, b_idx["Root"]] = 0.0
    W[:, b_idx["Hips"]] = w_hips * torso_keep
    W[:, b_idx["Spine"]] = w_spine * torso_keep
    W[:, b_idx["Chest"]] = w_chest * torso_keep
    W[:, b_idx["Neck"]] = w_neck
    W[:, b_idx["Head"]] = w_head

    # Tight anatomical Jaw bone skinning strictly on clean lower jaw / lower beak / chin pocket
    glasses_rigid = _compute_glasses_rigid_mask(pts, spec, info)
    fx = (gx - head_cx) / max(0.06, head_hw)
    jaw_soft, jaw_hard_bound = _compute_tight_jaw_mask(pts, spec, info, glasses_rigid)
    jaw_mask = jaw_soft * w_head
    W[:, b_idx["Jaw"]] = jaw_mask * 0.78
    W[:, b_idx["Head"]] *= (1.0 - jaw_mask * 0.78)

    # Optional Ear_L / Ear_R / Comb soft tip weights
    for ex_name, (ebase, etip) in info["ears"].items():
        if ex_name not in b_idx:
            continue
        a_np = np.array([ebase.x, ebase.y, ebase.z], dtype=np.float32)
        b_np = np.array([etip.x, etip.y, etip.z], dtype=np.float32)
        d_ear, t_ear = _point_to_segment_dist_and_t(pts, a_np, b_np)
        ear_rad = max(0.055, (etip - ebase).length * 0.85)
        e_mask = (
            np_smoothstep(face_y_top - 0.03, face_y_top + 0.03, gy)
            * (1.0 - np_smoothstep(ear_rad * 0.55, ear_rad * 1.25, d_ear))
            * np_smoothstep(0.05, 0.65, t_ear)
            * w_head
        )
        if ex_name == "Ear_L":
            e_mask *= np_smoothstep(0.0, 0.25, fx)
        elif ex_name == "Ear_R":
            e_mask *= np_smoothstep(0.0, 0.25, -fx)
        W[:, b_idx[ex_name]] = e_mask * 0.85
        W[:, b_idx["Head"]] *= (1.0 - e_mask * 0.85)

    # --- 2. Full-Body Left & Right Leg Segmentation & Weighting (Thigh -> Shin -> Foot) ---
    # Smooth hip-crease blend above crotch; strict L/R isolation below crotch so knees/ankles bend cleanly!
    # Exclude Madame Foxy's rear tail (pinned cleanly to Hips!), and use wider smooth blend for Deadpan Shiba's trench coat hem!
    hip_coat_hw = float(spec.get("hip_coat_hw", info["torso_hw"] + 0.05))
    # Below crotch, widen lateral leg column generously so Clucky's giant webbed orange feet are 100% covered!
    leg_hw_eff = np.where(gy < y_crotch - 0.08, max(hip_coat_hw, 0.28), hip_coat_hw)
    leg_col_mask = 1.0 - np_smoothstep(leg_hw_eff + 0.04, leg_hw_eff + 0.12, np.abs(gx))
    if spec.get("long_coat_hem", False):
        # Smooth gradual coat-hem transition from lower hem up to pelvis so seated knee bend drapes cleanly
        leg_y_mask = 1.0 - np_smoothstep(y_crotch - 0.045, hips_y + 0.070, gy)
    else:
        leg_y_mask = 1.0 - np_smoothstep(y_crotch - 0.015, hips_y + 0.055, gy)
    tail_guard = np.ones(n_verts, dtype=np.float32)
    if spec.get("has_tail", False):
        # Madame Foxy's stylized tail sits behind her legs (gz < -0.09m) -> keep 100% pinned to Hips!
        tail_guard = np_smoothstep(-0.115, -0.065, gz)
    leg_zone_all = np.clip(leg_col_mask * leg_y_mask * tail_guard, 0.0, 1.0)

    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        leg_i = info[f"leg_{tag}"]
        p_hp = np.array([leg_i["hip"].x, leg_i["hip"].y, leg_i["hip"].z], dtype=np.float32)
        p_kn = np.array([leg_i["knee"].x, leg_i["knee"].y, leg_i["knee"].z], dtype=np.float32)
        p_an = np.array([leg_i["ankle"].x, leg_i["ankle"].y, leg_i["ankle"].z], dtype=np.float32)
        p_to = np.array([leg_i["toe"].x, leg_i["toe"].y, leg_i["toe"].z], dtype=np.float32)

        d_th, t_th = _point_to_segment_dist_and_t(pts, p_hp, p_kn)
        d_sh, t_sh = _point_to_segment_dist_and_t(pts, p_kn, p_an)
        d_ft, t_ft = _point_to_segment_dist_and_t(pts, p_an, p_to)

        sx = gx * side_sign
        # Strict side isolation below crotch (sx >= 0 is THIS side's leg for BOTH L and R!), gentle centerline fade at hip crease
        side_w_low = (sx >= 0.0).astype(np.float32) if side_sign > 0 else (sx > 0.0).astype(np.float32)
        side_w_hi = np_smoothstep(-0.012, 0.022, sx)
        below_crotch = 1.0 - np_smoothstep(y_crotch - 0.02, y_crotch + 0.02, gy)
        side_w = side_w_low * below_crotch + side_w_hi * (1.0 - below_crotch)
        leg_mask = np.clip(leg_zone_all * side_w, 0.0, 1.0)

        # Continuous 0..3 parameter: 0..1 Thigh, 1..2 Shin, 2..3 Foot
        seg_choice = np.argmin(np.stack([d_th, d_sh, d_ft], axis=1), axis=1)
        s_leg = np.where(seg_choice == 0, t_th, np.where(seg_choice == 1, 1.0 + t_sh, 2.0 + t_ft))
        # Ensure sole/shoe vertices below ankle_y cleanly favor Foot
        foot_boost = 1.0 - np_smoothstep(p_an[1] - 0.022, p_an[1] + 0.025, gy)

        w_th = (1.0 - np_smoothstep(0.76, 1.24, s_leg)) * (1.0 - foot_boost * 0.8) * leg_mask
        w_sh = np_smoothstep(0.76, 1.24, s_leg) * (1.0 - np_smoothstep(1.80, 2.12, s_leg)) * (1.0 - foot_boost * 0.7) * leg_mask
        w_ft = np.maximum(np_smoothstep(1.80, 2.12, s_leg), foot_boost) * leg_mask
        # Normalize local leg triplet to match leg_mask
        leg_tri = np.maximum(w_th + w_sh + w_ft, 1e-6)
        w_th = w_th / leg_tri * leg_mask
        w_sh = w_sh / leg_tri * leg_mask
        w_ft = w_ft / leg_tri * leg_mask

        W[:, b_idx["Hips"]] *= (1.0 - leg_mask)
        W[:, b_idx["Spine"]] *= (1.0 - leg_mask)
        W[:, b_idx[f"Thigh_{tag}"]] += w_th
        W[:, b_idx[f"Shin_{tag}"]] += w_sh
        W[:, b_idx[f"Foot_{tag}"]] += w_ft

    # --- 3. Clean Left & Right Arm Segmentation & Weighting (in A-pose!) ---
    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        arm_i = info[f"arm_{tag}"]
        p_sh = np.array([arm_i["sh"].x, arm_i["sh"].y, arm_i["sh"].z], dtype=np.float32)
        p_el = np.array([arm_i["el"].x, arm_i["el"].y, arm_i["el"].z], dtype=np.float32)
        p_wr = np.array([arm_i["wr"].x, arm_i["wr"].y, arm_i["wr"].z], dtype=np.float32)
        p_ht = np.array([arm_i["ht"].x, arm_i["ht"].y, arm_i["ht"].z], dtype=np.float32)
        x_armpit = float(arm_i["armpit_x"])

        d_u, t_u = _point_to_segment_dist_and_t(pts, p_sh, p_el)
        d_f, t_f = _point_to_segment_dist_and_t(pts, p_el, p_wr)
        d_h, t_h = _point_to_segment_dist_and_t(pts, p_wr, p_ht)

        sx = gx * side_sign
        t_down = np.clip((p_sh[1] - gy) / max(0.15, p_sh[1] - hips_y), 0.0, 1.0)
        x_sep = x_armpit * (1.0 - t_down) + hip_coat_hw * t_down
        lat_mask = np_smoothstep(x_sep - 0.020, x_sep + 0.025, sx)
        below_head = 1.0 - np_smoothstep(y_neck - 0.015, y_neck + 0.035, gy)
        # Strict geometric arm-height & 3D tube-distance guards so wide feet (Clucky),
        # boots (Landlord Owl), or rear tails (Madame Foxy) NEVER get pulled by Hand_L/R!
        y_arm_min = min(float(p_sh[1]), float(p_el[1]), float(p_wr[1]), float(p_ht[1])) - 0.18
        above_arm_floor = np_smoothstep(y_arm_min - 0.06, y_arm_min + 0.03, gy)

        arm_y_at_sx = np.interp(
            sx,
            [abs(p_sh[0]), abs(p_el[0]), abs(p_wr[0]), abs(p_ht[0])],
            [p_sh[1], p_el[1], p_wr[1], p_ht[1]],
        )
        coat_hem_guard = np.where(
            sx < hip_coat_hw + 0.075,
            np_smoothstep(arm_y_at_sx - 0.13, arm_y_at_sx - 0.045, gy),
            1.0,
        )
        d_arm_min = np.minimum(d_u, np.minimum(d_f, d_h))
        arm_dist_global = 1.0 - np_smoothstep(0.24, 0.35, d_arm_min)
        tube_guard = np.where(
            sx < hip_coat_hw + 0.065,
            1.0 - np_smoothstep(0.145, 0.215, d_arm_min),
            1.0,
        )
        arm_mask = np.clip(lat_mask * below_head * above_arm_floor * arm_dist_global * coat_hem_guard * tube_guard, 0.0, 1.0)

        seg_choice = np.argmin(np.stack([d_u, d_f, d_h], axis=1), axis=1)
        s_param = np.where(seg_choice == 0, t_u, np.where(seg_choice == 1, 1.0 + t_f, 2.0 + t_h))

        w_sh_b = (1.0 - np_smoothstep(0.0, 0.24, s_param)) * arm_mask
        w_up_b = np_smoothstep(0.0, 0.24, s_param) * (1.0 - np_smoothstep(0.76, 1.24, s_param)) * arm_mask
        w_fa_b = np_smoothstep(0.76, 1.24, s_param) * (1.0 - np_smoothstep(1.82, 2.12, s_param)) * arm_mask
        w_ha_b = np_smoothstep(1.82, 2.12, s_param) * arm_mask

        W *= (1.0 - arm_mask)[:, None]
        W[:, b_idx[f"Shoulder_{tag}"]] += w_sh_b
        W[:, b_idx[f"UpperArm_{tag}"]] += w_up_b
        W[:, b_idx[f"ForeArm_{tag}"]] += w_fa_b
        W[:, b_idx[f"Hand_{tag}"]] += w_ha_b

    # Normalize before smoothing
    row_sum = np.maximum(W.sum(axis=1, keepdims=True), 1e-6)
    W /= row_sum

    # --- 4. 3-Pass Edge-Connected Laplacian Weight Smoothing ---
    edges = np.empty(len(mesh_obj.data.edges) * 2, dtype=np.int32)
    mesh_obj.data.edges.foreach_get("vertices", edges)
    e0 = edges[0::2]
    e1 = edges[1::2]
    deg = np.zeros(n_verts, dtype=np.float32)
    np.add.at(deg, e0, 1.0)
    np.add.at(deg, e1, 1.0)
    deg = np.maximum(deg, 1.0)

    for _ in range(3):
        acc = np.zeros_like(W)
        np.add.at(acc, e0, W[e1])
        np.add.at(acc, e1, W[e0])
        W = 0.62 * W + 0.38 * (acc / deg[:, None])

    # Hard post-smoothing locks:
    #   1) Root stays strictly 0.0 (moving Hips never stretches floor-pinned vertices!)
    #   2) Below crotch, strictly prevent left/right leg cross-bleed!
    #   3) On Madame Foxy, strictly strip any leg weight from rear tail vertices (gz < -0.11m -> Hips)!
    #   4) Eyewear stays 100% pinned to Head & Jaw stays strictly confined inside jaw_hard_bound!
    W[:, b_idx["Root"]] = 0.0
    below_cr_hard = gy < (y_crotch - 0.02)
    l_leg_cols = [b_idx["Thigh_L"], b_idx["Shin_L"], b_idx["Foot_L"]]
    r_leg_cols = [b_idx["Thigh_R"], b_idx["Shin_R"], b_idx["Foot_R"]]
    mask_right_leg = below_cr_hard & (gx < -0.005)
    mask_left_leg = below_cr_hard & (gx > 0.005)
    for ci in l_leg_cols:
        W[mask_right_leg, ci] = 0.0
    for ci in r_leg_cols:
        W[mask_left_leg, ci] = 0.0
    if spec.get("has_tail", False):
        tail_hard = (gz < -0.105) & (gy < hips_y + 0.08)
        for ci in l_leg_cols + r_leg_cols:
            stripped_t = W[tail_hard, ci].copy()
            W[tail_hard, ci] = 0.0
            W[tail_hard, b_idx["Hips"]] += stripped_t

    if "Jaw" in b_idx:
        keep_jaw = jaw_hard_bound * (1.0 - glasses_rigid)
        kept = W[:, b_idx["Jaw"]] * keep_jaw
        stripped = W[:, b_idx["Jaw"]] - kept
        W[:, b_idx["Jaw"]] = kept
        W[:, b_idx["Head"]] += stripped

    # 5) Cohesive Head Lock: above y_neck + 0.032m, strictly strip ALL Chest/Neck/Shoulder/Arm
    #    weight bleed so snouts, noses, cheeks, beaks, and hats NEVER stretch sideways on Head yaw/pitch!
    head_lock = gy >= (y_neck + 0.032)
    for leak_bn in ("Chest", "Neck", "Spine", "Hips", "Shoulder_L", "UpperArm_L", "Shoulder_R", "UpperArm_R"):
        if leak_bn in b_idx:
            li = b_idx[leak_bn]
            leaked = W[head_lock, li].copy()
            W[head_lock, li] = 0.0
            W[head_lock, b_idx["Head"]] += leaked

    # --- 5. Keep Top-4 Influences per Vertex & Normalize to Exact 1.0 ---
    if n_bones > 4:
        top4_idx = np.argpartition(W, -4, axis=1)[:, -4:]
        W_clean = np.zeros_like(W)
        rows = np.arange(n_verts)[:, None]
        W_clean[rows, top4_idx] = W[rows, top4_idx]
        W = W_clean
    W[W < 0.005] = 0.0
    s = W.sum(axis=1, keepdims=True)
    zero_mask = (s[:, 0] < 1e-5)
    if np.any(zero_mask):
        W[zero_mask, b_idx["Hips"]] = 1.0
        s = W.sum(axis=1, keepdims=True)
    W /= s

    vgs = [mesh_obj.vertex_groups[bn] for bn in bone_names]
    for bi in range(n_bones):
        col = W[:, bi]
        nz = np.nonzero(col > 1e-4)[0]
        vg = vgs[bi]
        for vi in nz:
            vg.add([int(vi)], float(col[vi]), "REPLACE")


# ---------------------------------------------------------------------------
# Analytical 2-Bone Arm IK & Seated Tabletop Rest-Pose Baker
# ---------------------------------------------------------------------------
def _aim_pose_bone_world(arm_obj, bone_name, target_dir_gltf, blend=1.0):
    bpy.context.view_layer.update()
    pb = arm_obj.pose.bones[bone_name]
    target_bl = gltf_to_bl(target_dir_gltf).normalized()
    cur_mat = pb.matrix.to_3x3()
    cur_dir = (cur_mat @ Vector((0.0, 1.0, 0.0))).normalized()
    q_delta = cur_dir.rotation_difference(target_bl)
    if blend < 1.0:
        q_delta = Quaternion().slerp(q_delta, blend)
    new_rot = q_delta.to_matrix() @ cur_mat
    new_mat = new_rot.to_4x4()
    new_mat.translation = pb.matrix.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def _solve_arm_ik_pose(arm_obj, tag: str, target_wrist_gltf: Vector, elbow_pole_gltf: Vector, hand_dir_gltf: Vector):
    """Exact 2-bone analytical IK in Blender pose mode for Shoulder/UpperArm/ForeArm/Hand."""
    bpy.context.view_layer.update()
    pb_u = arm_obj.pose.bones[f"UpperArm_{tag}"]
    pb_f = arm_obj.pose.bones[f"ForeArm_{tag}"]
    pb_h = arm_obj.pose.bones[f"Hand_{tag}"]

    p_sh = bl_to_gltf(pb_u.head)
    p_el = bl_to_gltf(pb_f.head)
    p_wr = bl_to_gltf(pb_h.head)

    l1 = max(0.05, (p_el - p_sh).length)
    l2 = max(0.05, (p_wr - p_el).length)

    to_t = target_wrist_gltf - p_sh
    dist = max(abs(l1 - l2) + 0.02, min((l1 + l2) * 0.96, to_t.length))
    dir_t = to_t.normalized()

    pole = (elbow_pole_gltf - p_sh)
    ortho = pole - dir_t * pole.dot(dir_t)
    if ortho.length < 1e-4:
        ortho = Vector((1.0 if tag == "L" else -1.0, -0.5, 0.0))
    ortho.normalize()

    cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)))
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))
    solved_el = p_sh + dir_t * (l1 * cos_a) + ortho * (l1 * sin_a)
    solved_wr = p_sh + dir_t * dist

    _aim_pose_bone_world(arm_obj, f"UpperArm_{tag}", solved_el - p_sh)
    _aim_pose_bone_world(arm_obj, f"ForeArm_{tag}", solved_wr - solved_el)
    _aim_pose_bone_world(arm_obj, f"Hand_{tag}", hand_dir_gltf)


def _get_hand_local_basis(arm_obj, bone_name: str):
    """
    Return (origin_g, ax_g, ay_g, az_g, bone_len) in glTF Y-up meters for `bone_name`.
    After standardization:
      +Y = wrist -> fingertips
      +Z = UP toward thumb
      +X = outward (dorsal on Hand_R, palm on Hand_L)
      -X = inward  (palm on Hand_R, dorsal on Hand_L)
    """
    b = arm_obj.data.bones[bone_name]
    origin_g = bl_to_gltf(b.head_local)
    tail_g = bl_to_gltf(b.tail_local)
    bm3 = b.matrix_local.to_3x3()
    ax_g = bl_to_gltf(bm3 @ Vector((1.0, 0.0, 0.0))).normalized()
    ay_g = bl_to_gltf(bm3 @ Vector((0.0, 1.0, 0.0))).normalized()
    az_g = bl_to_gltf(bm3 @ Vector((0.0, 0.0, 1.0))).normalized()
    return origin_g, ax_g, ay_g, az_g, max(0.08, (tail_g - origin_g).length)


def _compute_hand_curl_deltas(mesh_obj, arm_obj, bone_name: str, side_sign: float, curl_strength: float, include_thumb: bool = True):
    """
    Compute volume-preserving anatomical finger curl deltas (in glTF space) for `Hand_R` (side_sign=-1)
    or `Hand_L` (side_sign=+1) in the bone's standardized local frame:
      +Y = wrist -> fingertips, +Z = up/thumb, palm_dir = -side_sign * (+X) (so -X on Hand_R, +X on Hand_L).
    curl_strength: 0.28 for natural relaxed resting curve; 1.00 for full tight pistol/glass/cigar grip fist!
    """
    vg = mesh_obj.vertex_groups.get(bone_name)
    if vg is None:
        return np.zeros((len(mesh_obj.data.vertices), 3), dtype=np.float32)

    vg_idx = vg.index
    n_verts = len(mesh_obj.data.vertices)
    w_hand = np.zeros(n_verts, dtype=np.float32)
    for vi, v in enumerate(mesh_obj.data.vertices):
        for g in v.groups:
            if g.group == vg_idx:
                w_hand[vi] = g.weight
                break

    pts = _get_verts_gltf_np(mesh_obj)
    deltas = np.zeros((n_verts, 3), dtype=np.float32)
    mask = w_hand > 0.05
    if np.sum(mask) < 15:
        return deltas

    origin_g, ax_g, ay_g, az_g, _ = _get_hand_local_basis(arm_obj, bone_name)
    orig_np = np.array([origin_g.x, origin_g.y, origin_g.z], dtype=np.float32)
    ax_np = np.array([ax_g.x, ax_g.y, ax_g.z], dtype=np.float32)
    ay_np = np.array([ay_g.x, ay_g.y, ay_g.z], dtype=np.float32)
    az_np = np.array([az_g.x, az_g.y, az_g.z], dtype=np.float32)

    # Transform hand vertices into standardized bone local coords (lx, ly, lz)
    # Define inward palm axis `p_ax` = +1 toward palm (-X on Hand_R, +X on Hand_L)
    # So curling fingers rotates from +Y toward +p_ax!
    p_sign = -float(side_sign)  # +1 for Hand_R (-X is palm -> flip sign so lp > 0 means into palm!)
    rel = pts - orig_np[None, :]
    lx = (rel @ ax_np).astype(np.float32)
    ly = (rel @ ay_np).astype(np.float32)
    lz = (rel @ az_np).astype(np.float32)
    lp = lx * (-p_sign)  # lp > 0 is INWARD toward palm; lp < 0 is OUTWARD dorsal back-of-hand!

    # Measure real hand span from strongly-weighted hand vertices
    strong = w_hand > 0.45
    if np.sum(strong) < 10:
        strong = mask
    ly_max = max(0.095, float(np.percentile(ly[strong], 98.5)))
    lz_min = float(np.percentile(lz[strong], 4.0))
    lz_max = float(np.percentile(lz[strong], 96.0))
    lz_span = max(0.04, lz_max - lz_min)
    lp_palm = float(np.percentile(lp[strong], 85.0))
    lp_back = float(np.percentile(lp[strong], 15.0))
    lp_mid = 0.5 * (lp_palm + lp_back)

    # Thumb lives on the upper (+Z) edge of the hand (top ~30% of lz span)
    lz_thumb_cut = lz_min + 0.68 * lz_span
    is_thumb = np_smoothstep(lz_thumb_cut - 0.008, lz_thumb_cut + 0.012, lz)
    is_fingers = 1.0 - is_thumb

    # 2-stage circular arc curl in the (lp, ly) plane for the 4 fingers!
    # Stage 1 (MCP knuckle hinge at ly_k1 = 0.46 * ly_max): curls fingers inward toward palm (+lp)
    ly_k1 = 0.46 * ly_max
    lp_k1 = lp_mid + 0.008
    u1 = np_smoothstep(0.36 * ly_max, 0.74 * ly_max, ly)
    ang1 = u1 * math.radians(74.0 * curl_strength)

    # Stage 2 (PIP mid-finger hinge at ly_k2 = 0.68 * ly_max): tightens fingertip curl around grip!
    ly_k2 = 0.68 * ly_max
    u2 = np_smoothstep(0.58 * ly_max, 0.96 * ly_max, ly)
    ang2 = u2 * math.radians(72.0 * curl_strength)

    # Apply Stage 1 rotation around (lp_k1, ly_k1): rotates +ly toward +lp!
    # dy' = dy*cos(a) - dp*sin(a), dp' = dy*sin(a) + dp*cos(a)
    dp1 = lp - lp_k1
    dy1 = ly - ly_k1
    c1, s1 = np.cos(ang1), np.sin(ang1)
    lp_s1 = lp_k1 + dy1 * s1 + dp1 * c1
    ly_s1 = ly_k1 + dy1 * c1 - dp1 * s1

    # Compute moved PIP hinge position after Stage 1
    ang1_at_k2 = float(smoothstep(0.36 * ly_max, 0.74 * ly_max, ly_k2)) * math.radians(74.0 * curl_strength)
    dy_h2 = ly_k2 - ly_k1
    lp_k2_moved = lp_k1 + dy_h2 * math.sin(ang1_at_k2)
    ly_k2_moved = ly_k1 + dy_h2 * math.cos(ang1_at_k2)

    # Apply Stage 2 rotation around (lp_k2_moved, ly_k2_moved)
    dp2 = lp_s1 - lp_k2_moved
    dy2 = ly_s1 - ly_k2_moved
    c2, s2 = np.cos(ang2), np.sin(ang2)
    lp_f = lp_k2_moved + dy2 * s2 + dp2 * c2
    ly_f = ly_k2_moved + dy2 * c2 - dp2 * s2

    # Slightly pull splayed fingers closer together vertically (tightens fist silhouette!)
    lz_f_target = lz_min + 0.36 * lz_span
    lz_f = lz + (lz_f_target - lz) * (0.20 * curl_strength * u1)

    # Thumb opposable wrap (for full grip_r; gentle relaxation for rest pose)
    u_th = np_smoothstep(0.24 * ly_max, 0.78 * ly_max, ly)
    if include_thumb:
        ang_th = u_th * math.radians(62.0 * curl_strength)
        lp_th_piv = lp_palm + 0.006
        ly_th_piv = 0.30 * ly_max
        dpt = lp - lp_th_piv
        dyt = ly - ly_th_piv
        ct, st = np.cos(ang_th), np.sin(ang_th)
        lp_th = lp_th_piv + dyt * st + dpt * ct
        ly_th = ly_th_piv + dyt * ct - dpt * st
        # Pull thumb gently down (-Z) to oppose curled fingers across grip/recoil shield!
        lz_th = lz - (0.022 * curl_strength * u_th)
    else:
        lp_th, ly_th, lz_th = lp, ly, lz

    # Blend fingers vs thumb, gated by smooth Hand weight & distal-from-wrist gate (protects shirt cuff!)
    wrist_gate = np_smoothstep(0.22 * ly_max, 0.42 * ly_max, ly)
    gate = np.clip(w_hand * wrist_gate, 0.0, 1.0)

    new_lp = lp + ((lp_f - lp) * is_fingers + (lp_th - lp) * is_thumb) * gate
    new_ly = ly + ((ly_f - ly) * is_fingers + (ly_th - ly) * is_thumb) * gate
    new_lz = lz + ((lz_f - lz) * is_fingers + (lz_th - lz) * is_thumb) * gate

    d_lx = (new_lp - lp) * (-p_sign)
    d_ly = new_ly - ly
    d_lz = new_lz - lz

    deltas = (
        d_lx[:, None] * ax_np[None, :]
        + d_ly[:, None] * ay_np[None, :]
        + d_lz[:, None] * az_np[None, :]
    ).astype(np.float32)

    # 1 gentle Laplacian pass strictly within hand vertices to keep knuckle skin silky smooth
    edges = np.empty(len(mesh_obj.data.edges) * 2, dtype=np.int32)
    mesh_obj.data.edges.foreach_get("vertices", edges)
    e0, e1 = edges[0::2], edges[1::2]
    deg = np.zeros(n_verts, dtype=np.float32)
    np.add.at(deg, e0, 1.0)
    np.add.at(deg, e1, 1.0)
    deg = np.maximum(deg, 1.0)
    deltas = _smooth_deltas(deltas, e0, e1, deg, iters=1)
    deltas *= (w_hand > 0.02)[:, None]
    return deltas


def bake_standing_rest_pose(mesh_obj, arm_obj, spec, info):
    """
    Bake a natural, relaxed STANDING rest pose from the A-pose Tripo mesh:
      - Legs stay straight and cleanly grounded on Y = 0.0m!
      - Arms relax smoothly down from A-pose (~35-45 deg) to a natural standing hang
        (`stand_arm_target_deg` ~16-23 deg from vertical torso) with a subtle ~10 deg forward elbow bend
        so silhouettes read like Liar's Bar lobby lineup (never stiff T-pose or seated)!
      - Standardized Hand_R / Hand_L bone roll (+Y wrist->fingertips, +Z forward/thumb, -X inward palm on Hand_R!)
      - Gentle 24% relaxed natural finger curve baked into Basis mesh.
    """
    arm_deg = float(spec.get("stand_arm_target_deg", 18.0))
    el_bend = float(spec.get("stand_elbow_bend_deg", 10.0))

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        # UpperArm aims downward & slightly outward (`arm_deg` from -Y) with tiny backward ease (-0.04 Z)
        a_rad = math.radians(arm_deg)
        u_dir = Vector((side_sign * math.sin(a_rad), -math.cos(a_rad), -0.04)).normalized()
        _aim_pose_bone_world(arm_obj, f"UpperArm_{tag}", u_dir)

        # ForeArm hangs downward with subtle natural forward bend (`el_bend` deg) & slightly closer to hip
        fa_rad = math.radians(max(10.0, arm_deg - 4.0))
        fb_rad = math.radians(el_bend)
        f_dir = Vector((side_sign * math.sin(fa_rad), -math.cos(fa_rad) * math.cos(fb_rad), math.sin(fb_rad))).normalized()
        _aim_pose_bone_world(arm_obj, f"ForeArm_{tag}", f_dir)

        # Hand continues smoothly along forearm, gently relaxed inward
        h_dir = Vector((side_sign * math.sin(max(6.0, fa_rad - 0.06)), -math.cos(fb_rad), math.sin(fb_rad) * 0.85)).normalized()
        _aim_pose_bone_world(arm_obj, f"Hand_{tag}", h_dir)

    bpy.context.view_layer.update()

    # Evaluate deformed standing mesh via depsgraph and write back into base mesh
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = mesh_obj.evaluated_get(depsgraph)
    eval_mesh = eval_obj.to_mesh()
    n = len(mesh_obj.data.vertices)
    buf = np.empty(n * 3, dtype=np.float32)
    eval_mesh.vertices.foreach_get("co", buf)
    mesh_obj.data.vertices.foreach_set("co", buf)
    eval_obj.to_mesh_clear()
    mesh_obj.data.update()

    # Bake current natural standing pose as the new Rest Pose on the Armature!
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)

    # Standardize Hand_R & Hand_L bone roll & exact hand tail length in EDIT mode!
    # In relaxed downward standing pose, thumb points FORWARD (+Z glTF = Blender -Y)!
    # Aligning roll to Blender -Y (= glTF +Z) guarantees:
    #   Hand_R +Y = wrist->fingertips, Hand_R +Z = forward/thumb-up, Hand_R -X = inward palm, Hand_R +X = outward dorsal!
    # Re-align leg rolls cleanly as well so Bone +X == Skeleton +X (+left) is guaranteed.
    bpy.ops.object.mode_set(mode="EDIT")
    max_hlen = float(spec.get("max_hand_len", 0.140))
    for tag in ("L", "R"):
        hb = arm_obj.data.edit_bones[f"Hand_{tag}"]
        hdir = (hb.tail - hb.head).normalized()
        hb.tail = hb.head + hdir * max_hlen
        hb.align_roll(Vector((0.0, -1.0, 0.0)))
        arm_obj.data.edit_bones[f"Thigh_{tag}"].align_roll(Vector((0.0, 1.0, 0.0)))
        arm_obj.data.edit_bones[f"Shin_{tag}"].align_roll(Vector((0.0, 1.0, 0.0)))
        arm_obj.data.edit_bones[f"Foot_{tag}"].align_roll(Vector((0.0, 0.0, -1.0)))
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()

    # Bake a gentle, natural relaxed finger curve (~24% curl) into BOTH standing hands
    pts = _get_verts_gltf_np(mesh_obj)
    d_relax_r = _compute_hand_curl_deltas(mesh_obj, arm_obj, "Hand_R", -1.0, curl_strength=0.24, include_thumb=True)
    d_relax_l = _compute_hand_curl_deltas(mesh_obj, arm_obj, "Hand_L", +1.0, curl_strength=0.24, include_thumb=True)
    pts = pts + d_relax_r + d_relax_l
    # Re-verify feet sit cleanly on Y = 0.0m (no drift)
    y_min_post = float(pts[:, 1].min())
    if abs(y_min_post) > 1e-4:
        pts[:, 1] -= y_min_post
    _set_verts_gltf_np(mesh_obj, pts)

    wr_r = bl_to_gltf(arm_obj.data.bones["Hand_R"].head_local)
    hips_g = bl_to_gltf(arm_obj.data.bones["Hips"].head_local)
    _, ax_r, ay_r, az_r, hl_r = _get_hand_local_basis(arm_obj, "Hand_R")
    print(
        f"  [StandingRest] {spec['name']}: Y=[{pts[:,1].min():.3f},{pts[:,1].max():.3f}] | "
        f"Hips_Y={hips_g.y:.3f}m | Hand_R=({wr_r.x:+.3f},{wr_r.y:.3f},{wr_r.z:+.3f}) len={hl_r:.3f}m | "
        f"Hand_R +X=({ax_r.x:+.2f},{ax_r.y:+.2f},{ax_r.z:+.2f}) +Y=({ay_r.x:+.2f},{ay_r.y:+.2f},{ay_r.z:+.2f}) +Z=({az_r.x:+.2f},{az_r.y:+.2f},{az_r.z:+.2f})"
    )


# ---------------------------------------------------------------------------
# 7 Standardized glTF Facial Morph Targets (Shape Keys)
# ---------------------------------------------------------------------------
def _smooth_deltas(deltas: np.ndarray, e0: np.ndarray, e1: np.ndarray, deg: np.ndarray, iters: int = 2) -> np.ndarray:
    d = deltas.copy()
    for _ in range(iters):
        acc = np.zeros_like(d)
        np.add.at(acc, e0, d[e1])
        np.add.at(acc, e1, d[e0])
        d = 0.55 * d + 0.45 * (acc / deg[:, None])
    return d


def _gauss2(dx, dy, sx, sy):
    return np.exp(-0.5 * ((dx / sx) ** 2 + (dy / sy) ** 2)).astype(np.float32)


def _rotate_around_x(pts: np.ndarray, pivot: np.ndarray, angle_rad: float) -> np.ndarray:
    """Rotate N x 3 glTF points around +X axis passing through `pivot` (positive angle pitches snout DOWN!)."""
    rel = pts - pivot[None, :]
    c, s = math.cos(angle_rad), math.sin(angle_rad)
    # In glTF Y-up (+Z forward, +X left): rotating +Z toward -Y is positive X rotation:
    # y' = y*c - z*s, z' = y*s + z*c
    y_new = rel[:, 1] * c - rel[:, 2] * s
    z_new = rel[:, 1] * s + rel[:, 2] * c
    out = np.empty_like(rel)
    out[:, 0] = rel[:, 0]
    out[:, 1] = y_new
    out[:, 2] = z_new
    return (out + pivot[None, :]) - pts


def build_facial_shape_keys(mesh_obj, arm_obj, spec, info):
    """
    Create Basis + 8 standardized glTF Morph Targets on `mesh_obj`:
      blink, shock, smirk, jaw_open, angry, panic, dead, grip_r
    Facial expressions operate strictly on head/face/ear region (with glasses protection on
    Don Porky & Clucky so spectacles/sunglasses NEVER warp!). `grip_r` curls right-hand fingers
    cleanly around the palm into a tight pistol/whiskey-glass/cigar grip fist!
    """
    mesh_obj.shape_key_clear()
    mesh_obj.shape_key_add(name="Basis", from_mix=False)

    pts = _get_verts_gltf_np(mesh_obj)
    n_verts = len(pts)

    # Precompute mesh edge adjacency for silky-smooth morph deltas
    edges = np.empty(len(mesh_obj.data.edges) * 2, dtype=np.int32)
    mesh_obj.data.edges.foreach_get("vertices", edges)
    e0, e1 = edges[0::2], edges[1::2]
    deg = np.zeros(n_verts, dtype=np.float32)
    np.add.at(deg, e0, 1.0)
    np.add.at(deg, e1, 1.0)
    deg = np.maximum(deg, 1.0)

    fc = spec["face"]
    sc = float(fc.get("scale", 1.0))
    head_cx = info["head_cx"]
    head_cz = info["head_cz"]
    head_hw = max(0.08, info["head_half_w"])
    head_df = max(0.07, info["head_depth_fwd"])
    face_y_bot = info["face_y_bot"]
    face_y_top = info["face_y_top"]
    face_h = max(0.14, face_y_top - face_y_bot)
    y_neck = info["y_neck"]

    # Normalized facial coordinates:
    # fx: -1 (right) .. +1 (left), fy: 0 (chin) .. 1 (forehead top), >1 (ears/comb), fz: 0 (center) .. +1 (snout tip)
    fx = (pts[:, 0] - head_cx) / head_hw
    fy = (pts[:, 1] - face_y_bot) / face_h
    fz = (pts[:, 2] - head_cz) / head_df

    # Master head & front-face gates (protects neck, collar, and back of head!)
    above_neck = np_smoothstep(y_neck - 0.005, y_neck + 0.035, pts[:, 1])
    in_head_x = 1.0 - np_smoothstep(1.25, 1.85, np.abs(fx))
    front_face = np_smoothstep(-0.10, 0.35, fz) * above_neck * in_head_x
    front_strong = np_smoothstep(0.10, 0.50, fz) * above_neck * in_head_x
    top_crown = np_smoothstep(0.86, 1.08, fy) * above_neck * in_head_x

    ex = float(fc["eye_x"])
    ey = float(fc["eye_y"])
    by = float(fc["brow_y"])
    my = float(fc["mouth_y"])
    m_cfx = float(fc.get("mouth_corner_fx", 0.28))

    # Convenient bilateral & unilateral facial region masks
    eye_L = _gauss2(fx - ex, fy - ey, 0.28, 0.14) * front_strong
    eye_R = _gauss2(fx + ex, fy - ey, 0.28, 0.14) * front_strong

    upper_lid_L = _gauss2(fx - ex, fy - (ey + 0.07), 0.28, 0.095) * front_strong
    upper_lid_R = _gauss2(fx + ex, fy - (ey + 0.07), 0.28, 0.095) * front_strong
    lower_lid_L = _gauss2(fx - ex, fy - (ey - 0.08), 0.26, 0.090) * front_strong
    lower_lid_R = _gauss2(fx + ex, fy - (ey - 0.08), 0.26, 0.090) * front_strong

    brow_L = _gauss2(fx - ex, fy - by, 0.34, 0.12) * front_face
    brow_R = _gauss2(fx + ex, fy - by, 0.34, 0.12) * front_face
    brow_inner = _gauss2(fx, fy - by, 0.28, 0.13) * front_face
    brow_outer = np.maximum(
        _gauss2(fx - (ex + 0.22), fy - (by - 0.02), 0.24, 0.13),
        _gauss2(fx + (ex + 0.22), fy - (by - 0.02), 0.24, 0.13),
    ) * front_face

    # Keep mouth corner & upper-lip masks strictly narrow (protects tusks on Don Porky & nose on Foxy/Shiba!)
    mouth_L = _gauss2(fx - m_cfx, fy - my, 0.20, 0.11) * front_strong
    mouth_R = _gauss2(fx + m_cfx, fy - my, 0.20, 0.11) * front_strong
    mouth_center_upper = _gauss2(fx, fy - (my + 0.045), 0.22, 0.065) * front_strong * (1.0 - np_smoothstep(0.24, 0.36, np.abs(fx)))
    cheek_L = _gauss2(fx - 0.56, fy - (ey - 0.18), 0.28, 0.16) * front_face
    cheek_R = _gauss2(fx + 0.56, fy - (ey - 0.18), 0.28, 0.16) * front_face

    # Rigid eyewear protection mask (Clucky spectacles, Don Porky sunglasses, Owl monocle -> 0.0 displacement!)
    glasses_rigid = _compute_glasses_rigid_mask(pts, spec, info)
    rigid_keep = (1.0 - glasses_rigid).astype(np.float32)

    # Surgical lower-jaw hinged mask (shared with Jaw bone weights -> ZERO tusk/snout/cheek/neck ripping!)
    jaw_pivot_np = np.array([info["jaw_pivot"].x, info["jaw_pivot"].y, info["jaw_pivot"].z], dtype=np.float32)
    jaw_mask, _ = _compute_tight_jaw_mask(pts, spec, info, glasses_rigid)

    def add_key(kname: str, delta_gltf: np.ndarray, smooth_iters: int = 1, gate_head: bool = True, max_disp_override: float = 0.0):
        # Analytical Gaussian deformations are already C-infinity smooth; 1 gentle pass on welded mesh
        d = _smooth_deltas(delta_gltf, e0, e1, deg, iters=smooth_iters) if smooth_iters > 0 else delta_gltf.copy()
        if gate_head:
            # Re-gate strictly above neck AND zero out 100% of rigid eyewear vertices AFTER smoothing!
            d *= (above_neck * rigid_keep)[:, None]
        mag = np.linalg.norm(d, axis=1, keepdims=True)
        max_disp = max_disp_override if max_disp_override > 0.0 else (0.030 * sc)
        d = np.where(mag > max_disp, d * (max_disp / np.maximum(mag, 1e-6)), d)

        sk = mesh_obj.shape_key_add(name=kname, from_mix=False)
        sk.value = 0.0
        deformed_gltf = pts + d
        bl = np.empty_like(deformed_gltf, dtype=np.float32)
        bl[:, 0] = deformed_gltf[:, 0]
        bl[:, 1] = -deformed_gltf[:, 2]
        bl[:, 2] = deformed_gltf[:, 1]
        sk.data.foreach_set("co", bl.ravel())

    has_glasses = bool(spec.get("has_glasses", False))
    glasses_guard = rigid_keep if has_glasses else np.ones(n_verts, dtype=np.float32)

    # 1. BLINK: upper eyelids drop cleanly, lower lids rise slightly, brows relax
    d_blink = np.zeros((n_verts, 3), dtype=np.float32)
    blink_lid_s = 0.55 if has_glasses else 1.0
    d_blink[:, 1] += (-0.020 * blink_lid_s * (upper_lid_L + upper_lid_R) + 0.009 * blink_lid_s * (lower_lid_L + lower_lid_R) - 0.006 * (brow_L + brow_R)) * sc
    d_blink[:, 2] += (-0.004 * blink_lid_s * (upper_lid_L + upper_lid_R)) * sc
    add_key("blink", d_blink, max_disp_override=0.024 * sc)

    # 2. SHOCK: Clean, bounded comedic Liar's Bar surprise!
    #    - High arched brows strictly above eyewear
    #    - Wide alert eyes (glasses-safe!) + slight startled cheek lift
    #    - Clean MODEST mouth-open gasp pocket (7-9 deg, capped <= 1.6cm — ZERO vertical melt/tendrils
    #      even if combined with Jaw bone rotation!)
    #    - Perked ears / comb bounce!
    d_shock = np.zeros((n_verts, 3), dtype=np.float32)
    d_shock[:, 1] += (0.028 * (brow_L + brow_R) * glasses_guard) * sc
    d_shock[:, 2] += (-0.004 * (brow_L + brow_R) * glasses_guard) * sc
    if not has_glasses:
        d_shock[:, 1] += (0.011 * (upper_lid_L + upper_lid_R) - 0.004 * (lower_lid_L + lower_lid_R)) * sc
        d_shock[:, 2] += (0.005 * (eye_L + eye_R)) * sc
    # Slight startled cheek lift & inward gasp pull (never pulls downward!)
    d_shock[:, 1] += (0.006 * (cheek_L + cheek_R) * glasses_guard) * sc
    d_shock[:, 0] += (-0.007 * (cheek_L - cheek_R) * glasses_guard) * sc
    # Clean bounded lower-jaw gasp pocket (strictly clamped <= 1.6cm!)
    shock_jaw_deg = float(fc.get("shock_jaw_deg", 8.0))
    jaw_rot_shock = _rotate_around_x(pts, jaw_pivot_np, math.radians(shock_jaw_deg)) * jaw_mask[:, None]
    jaw_s_mag = np.linalg.norm(jaw_rot_shock, axis=1, keepdims=True)
    jaw_rot_shock = np.where(jaw_s_mag > 0.016 * sc, jaw_rot_shock * ((0.016 * sc) / np.maximum(jaw_s_mag, 1e-6)), jaw_rot_shock)
    d_shock += jaw_rot_shock
    # Subtle central upper-lip surprise lift (strictly narrow inside tusks!)
    d_shock[:, 1] += (0.005 * mouth_center_upper) * sc
    # Perked ears / comb exclamation bounce!
    d_shock[:, 1] += (0.024 * top_crown) * sc
    d_shock[:, 2] += (0.009 * top_crown) * sc
    add_key("shock", d_shock, max_disp_override=0.030 * sc)

    # 3. SMIRK: cheeky asymmetrical upturned left mouth corner + puffed left cheek + raised left brow + sly right squint!
    d_smirk = np.zeros((n_verts, 3), dtype=np.float32)
    d_smirk[:, 0] += (0.012 * mouth_L - 0.003 * mouth_R + 0.006 * cheek_L) * sc
    d_smirk[:, 1] += (0.018 * mouth_L - 0.004 * mouth_R + 0.010 * cheek_L) * sc
    d_smirk[:, 2] += (-0.010 * mouth_L + 0.008 * cheek_L) * sc
    # Left brow arches slyly up; right eye squints mischievously
    d_smirk[:, 1] += (0.022 * brow_L - 0.009 * brow_R - 0.013 * upper_lid_R + 0.008 * lower_lid_R) * sc
    d_smirk[:, 2] += (0.005 * brow_L) * sc
    add_key("smirk", d_smirk, max_disp_override=0.026 * sc)

    # 4. JAW_OPEN: clean, bounded hinged jaw drop for talking/laughing/gasping (ZERO tusk/snout/chin tear!)
    jaw_angle = math.radians(float(fc.get("jaw_angle_deg", 14.0)))
    d_jaw = _rotate_around_x(pts, jaw_pivot_np, jaw_angle) * jaw_mask[:, None]
    jaw_mag = np.linalg.norm(d_jaw, axis=1, keepdims=True)
    d_jaw = np.where(jaw_mag > 0.022 * sc, d_jaw * ((0.022 * sc) / np.maximum(jaw_mag, 1e-6)), d_jaw)
    # Subtle narrow upper-lip lift so open mouth reads crisply without moving nostrils/tusks
    d_jaw[:, 1] += (0.006 * mouth_center_upper) * sc
    d_jaw[:, 2] += (0.003 * mouth_center_upper) * sc
    add_key("jaw_open", d_jaw, max_disp_override=0.024 * sc)

    # 5. ANGRY: heavy V-shaped furrowed brow, glinting narrowed eyes, snarling upper lip, flattened ears/comb!
    d_angry = np.zeros((n_verts, 3), dtype=np.float32)
    # Sharp V-brow: inner brow slams down & forward, outer brow flares up
    d_angry[:, 1] += (-0.024 * brow_inner + 0.015 * brow_outer) * glasses_guard * sc
    d_angry[:, 2] += (0.014 * brow_inner) * glasses_guard * sc
    d_angry[:, 0] += (-0.010 * np.sign(fx) * brow_inner) * glasses_guard * sc
    # Narrowed glaring eyes
    if not has_glasses:
        d_angry[:, 1] += (-0.012 * (upper_lid_L + upper_lid_R) + 0.012 * (lower_lid_L + lower_lid_R)) * sc
    # Snarling upper lip & scowling corners (narrow & bounded so tusks stay clean!)
    d_angry[:, 1] += (0.010 * mouth_center_upper - 0.010 * (mouth_L + mouth_R)) * sc
    d_angry[:, 2] += (0.008 * mouth_center_upper - 0.006 * (mouth_L + mouth_R)) * sc
    # Ears / comb pin back aggressively
    d_angry[:, 2] += (-0.022 * top_crown) * sc
    d_angry[:, 1] += (-0.014 * top_crown) * sc
    add_key("angry", d_angry, max_disp_override=0.028 * sc)

    # 6. PANIC: terrified inverted-V brows, wide uneven manic eyes (glasses-safe!), tense grimace, nervous ears!
    d_panic = np.zeros((n_verts, 3), dtype=np.float32)
    # Inverted-V worried brow: inner brows shoot up, outer brows droop down!
    d_panic[:, 1] += (0.024 * brow_inner - 0.016 * brow_outer) * glasses_guard * sc
    d_panic[:, 2] += (-0.006 * brow_inner) * glasses_guard * sc
    # Uneven manic wide eyes (only on non-glasses characters so spectacles stay crisp!)
    if not has_glasses:
        d_panic[:, 1] += (0.016 * upper_lid_L - 0.009 * lower_lid_L + 0.009 * upper_lid_R - 0.006 * lower_lid_R) * sc
        d_panic[:, 2] += (0.010 * eye_L + 0.005 * eye_R) * sc
    # Tense pulled-back grimace + tiny bounded nervous jaw drop (<= 1.0cm!)
    d_panic[:, 0] += (0.014 * mouth_L - 0.014 * mouth_R) * sc
    d_panic[:, 1] += (-0.008 * (mouth_L + mouth_R)) * sc
    d_panic[:, 2] += (-0.010 * (mouth_L + mouth_R)) * sc
    jaw_rot_panic = _rotate_around_x(pts, jaw_pivot_np, math.radians(6.0)) * jaw_mask[:, None]
    jp_mag = np.linalg.norm(jaw_rot_panic, axis=1, keepdims=True)
    jaw_rot_panic = np.where(jp_mag > 0.010 * sc, jaw_rot_panic * ((0.010 * sc) / np.maximum(jp_mag, 1e-6)), jaw_rot_panic)
    d_panic += jaw_rot_panic
    # Ears flatten outward & down nervously
    d_panic[:, 0] += (0.015 * np.sign(fx) * top_crown) * sc
    d_panic[:, 1] += (-0.015 * top_crown) * sc
    add_key("panic", d_panic, max_disp_override=0.028 * sc)

    # 7. DEAD: droopy shut eyes, slack crooked jaw (bounded <= 1.8cm!), limp cheeks & flopped ears/comb!
    d_dead = np.zeros((n_verts, 3), dtype=np.float32)
    # Heavily drooped shut eyelids & sagging outer brows
    d_dead[:, 1] += (
        -0.022 * (0.45 if has_glasses else 1.0) * (upper_lid_L + upper_lid_R)
        - 0.013 * (brow_L + brow_R) * glasses_guard
        - 0.011 * brow_outer * glasses_guard
        - 0.009 * (cheek_L + cheek_R)
    ) * sc
    # Slack crooked hanging jaw (bounded <= 1.8cm drop + subtle sideways slump!)
    jaw_rot_dead = _rotate_around_x(pts, jaw_pivot_np, math.radians(12.0)) * jaw_mask[:, None]
    jd_mag = np.linalg.norm(jaw_rot_dead, axis=1, keepdims=True)
    jaw_rot_dead = np.where(jd_mag > 0.018 * sc, jaw_rot_dead * ((0.018 * sc) / np.maximum(jd_mag, 1e-6)), jaw_rot_dead)
    d_dead += jaw_rot_dead
    d_dead[:, 0] += (0.008 * jaw_mask) * sc
    # Limp flopped ears / comb drooping heavily sideways & down
    d_dead[:, 1] += (-0.028 * top_crown) * sc
    d_dead[:, 0] += (0.020 * top_crown) * sc
    d_dead[:, 2] += (0.010 * top_crown) * sc
    add_key("dead", d_dead, max_disp_override=0.030 * sc)

    # 8. GRIP_R: Curled Right-Hand Grip Fist (wraps fingers & thumb cleanly around revolver/glass/cigar!)
    # Basis already has a gentle 26% relaxed rest curl, so add 0.92 additional anatomical curl -> tight ~135 deg fist!
    d_grip_r = _compute_hand_curl_deltas(mesh_obj, arm_obj, "Hand_R", -1.0, curl_strength=0.92, include_thumb=True)
    add_key("grip_r", d_grip_r, smooth_iters=0, gate_head=False, max_disp_override=0.140)

    mesh_obj.data.update()
    created = [kb.name for kb in mesh_obj.data.shape_keys.key_blocks[1:]]
    assert created == SHAPE_KEY_NAMES, f"Shape key mismatch: {created}"
    print(f"  [ShapeKeys] {spec['name']}: built {len(created)} morph targets {created}")


# ---------------------------------------------------------------------------
# Upgraded First-Person Revolver Arm (`fp_revolver_arm.glb`)
# ---------------------------------------------------------------------------
def _eval_bezier_quad(p0, p1, p2, t):
    u = 1.0 - t
    return (u * u) * p0 + (2.0 * u * t) * p1 + (t * t) * p2


def _parallel_transport_frames(points, init_up=Vector((0, 0, 1))):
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


def _bm_add_cyl_local(bm, r, depth, center_bl, axis_bl, mat_idx=0, segs=16, bevel=0.0):
    temp = bmesh.new()
    bmesh.ops.create_cone(temp, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=depth)
    if bevel > 0.0:
        cap_edges = [e for e in temp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4]
        if cap_edges:
            bmesh.ops.bevel(temp, geom=cap_edges, offset=bevel, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    q = Vector((0, 0, 1)).rotation_difference(axis_bl.normalized())
    bmesh.ops.transform(temp, matrix=Matrix.Translation(Vector(center_bl)) @ q.to_matrix().to_4x4(), verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        try:
            nf = bm.faces.new([vmap[v.index] for v in f.verts])
            nf.material_index = mat_idx
            nf.smooth = True
        except ValueError:
            pass
    temp.free()


def _add_finger_chain(bm, uv_layer, pts_gltf, radii, mat_idx=2, n_seg=12):
    pts_bl = [gltf_to_bl(p) for p in pts_gltf]
    dense_pts, dense_r = [], []
    for i in range(len(pts_bl) - 1):
        sub = 4
        for k in range(sub):
            t = k / sub
            r = radii[i] * (1.0 - t) + radii[i + 1] * t
            if i > 0 and k == 0:
                r *= 1.07
            dense_pts.append(pts_bl[i].lerp(pts_bl[i + 1], t))
            dense_r.append(r)
    dense_pts.append(pts_bl[-1])
    dense_r.append(radii[-1])

    frames = _parallel_transport_frames(dense_pts, init_up=Vector((0, 0, 1)))
    rings = []
    for idx, (pt, rad, (t_vec, n_vec, b_vec)) in enumerate(zip(dense_pts, dense_r, frames)):
        v_coord = idx / max(1, len(dense_pts) - 1)
        ring = [bm.verts.new(pt + (n_vec * math.cos(s / n_seg * math.tau) + b_vec * math.sin(s / n_seg * math.tau)) * rad) for s in range(n_seg)]
        rings.append((ring, v_coord))

    v_cap0 = bm.verts.new(dense_pts[0] - frames[0][0] * (dense_r[0] * 0.55))

    # Smooth 3-ring hemispherical fingertip dome (eliminates pointed pyramid tips!)
    t_end, n_end, b_end = frames[-1]
    pt_end = dense_pts[-1]
    r_end = dense_r[-1]
    for ang_deg in (30.0, 62.0):
        ar = math.radians(ang_deg)
        c_d, s_d = math.cos(ar), math.sin(ar)
        p_d = pt_end + t_end * (r_end * s_d * 0.92)
        r_d = r_end * c_d
        ring_d = [bm.verts.new(p_d + (n_end * math.cos(s / n_seg * math.tau) + b_end * math.sin(s / n_seg * math.tau)) * r_d) for s in range(n_seg)]
        rings.append((ring_d, 1.0))
    v_cap1 = bm.verts.new(pt_end + t_end * (r_end * 0.96))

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
    Build stylized noir gangster/detective sleeved right forearm & vintage leather
    driving glove gripping `revolver.glb` cleanly around origin (0, 0, 0).
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)

    sleeve_mat = make_fabric_material("FP_SuitSleeveMat", "charcoal_wool", (0.11, 0.115, 0.13), (0.26, 0.27, 0.29), roughness=0.84, tmp_dir=tmp_dir, normal_strength=0.52)
    cuff_mat = make_fabric_material("FP_ShirtCuffMat", "linen", (0.88, 0.85, 0.79), (0.74, 0.71, 0.65), roughness=0.82, tmp_dir=tmp_dir, normal_strength=0.38)
    glove_mat = make_fabric_material("FP_LeatherGloveMat", "leather_glove", (0.145, 0.068, 0.036), (0.070, 0.030, 0.015), roughness=0.44, tmp_dir=tmp_dir, normal_strength=0.50)
    brass_mat = make_simple_material("FP_AntiqueBrassMat", (0.88, 0.68, 0.26), roughness=0.20, metallic=0.94, specular=0.68)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 1. Tailored Charcoal Pinstripe Wool Suit Sleeve (extended all the way to Z=-0.78m so it NEVER cuts off on screen!)
    n_sl, n_seg = 42, 36
    sl_p0 = gltf_to_bl((-0.115, -0.155, -0.78))
    sl_p1 = gltf_to_bl((-0.058, -0.078, -0.40))
    sl_p2 = gltf_to_bl((-0.022, -0.018, -0.118))
    sl_pts = [_eval_bezier_quad(sl_p0, sl_p1, sl_p2, i / n_sl) for i in range(n_sl + 1)]
    sl_frames = _parallel_transport_frames(sl_pts, init_up=Vector((0, 0, 1)))

    sl_rings = []
    for i, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(sl_pts, sl_frames)):
        t = i / n_sl
        rad = 0.088 * (1.0 - t) + 0.053 * t
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            gather = 0.030 * math.sin(t * math.pi) * math.sin(6.0 * ang + t * 5.0)
            cuff_lip = 0.026 * smoothstep(0.90, 1.0, t)
            pos = pt + n_vec * (ca * rad * (0.94 + gather + cuff_lip)) + b_vec * (sa * rad * (1.06 + gather + cuff_lip))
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
    bm.faces.new(list(reversed(sl_rings[0][0]))).material_index = 0
    bm.faces.new(sl_rings[-1][0]).material_index = 0

    # 3 Antique Brass Jacket Sleeve Buttons
    for gx, gy, gz in [(-0.074, -0.042, -0.140), (-0.077, -0.047, -0.164), (-0.080, -0.052, -0.188)]:
        _bm_add_cyl_local(bm, 0.0072, 0.0044, gltf_to_bl((gx, gy, gz)), gltf_to_bl((-0.90, -0.42, 0.0)), mat_idx=3, segs=14, bevel=0.0014)

    # 2. Crisp Ivory French Shirt Cuff + Octagonal Brass Cufflink
    cuff_pts = [gltf_to_bl((-0.022, -0.018, -0.126)), gltf_to_bl((-0.020, -0.014, -0.104)), gltf_to_bl((-0.019, -0.011, -0.082))]
    cuff_frames = _parallel_transport_frames(cuff_pts, init_up=Vector((0, 0, 1)))
    cuff_rings = []
    for ci, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(cuff_pts, cuff_frames)):
        r_c = 0.0468 if ci < 2 else 0.0446
        ring = [bm.verts.new(pt + n_vec * (math.cos(s / n_seg * math.tau) * r_c * 0.88) + b_vec * (math.sin(s / n_seg * math.tau) * r_c * 1.04)) for s in range(n_seg)]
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
    bm.faces.new(cuff_rings[-1][0]).material_index = 1
    _bm_add_cyl_local(bm, 0.0102, 0.0064, gltf_to_bl((-0.064, -0.018, -0.100)), gltf_to_bl((-0.96, -0.24, 0.0)), mat_idx=3, segs=8, bevel=0.0018)

    # 3. Sleek Sculpted Vintage Leather Driving Glove Palm Hugging Revolver Rosewood Grip
    #    Revolver (1.0x) at REVOLVER_GRIP_MOUNT_OFFSET=(0, 0.088, 0.125):
    #      Grip: X=[-0.026,+0.026], Y=[-0.057,+0.075], Z_back=-0.039..-0.004, Z_front=+0.032..+0.038
    #      Trigger blade center: (0.0, +0.041, +0.115) | Trigger guard bottom: Y=+0.012, Z=[+0.080,+0.160]
    #      Hammer: Y=[+0.112,+0.163], Z=[+0.026,+0.071] | Left recoil shield: X=+0.028..+0.035, Y=[+0.078,+0.115], Z=[+0.010,+0.085]
    palm_stations = [
        ((-0.020, -0.010, -0.092), 0.034, 0.036),
        ((-0.025, -0.006, -0.066), 0.031, 0.044),
        ((-0.031, -0.002, -0.042), 0.024, 0.050),
        ((-0.035, -0.002, -0.016), 0.018, 0.050),
        ((-0.037, -0.004, +0.008), 0.015, 0.046),
        ((-0.036, -0.008, +0.024), 0.012, 0.040),
    ]
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Flatten inner (+X) palm face cleanly against the right rosewood grip scale (-0.026)
            dx = ca * rx_w * (0.52 if (si >= 2 and ca > 0) else 1.0)
            dy = sa * ry_h
            dz = 0.004 * max(0.0, -ca) * math.sin(tf * math.pi)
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
    bm.faces.new(list(reversed(p_rings[0][0]))).material_index = 2
    bm.faces.new(p_rings[-1][0]).material_index = 2

    # Smooth contoured thenar web saddle wrapping snugly around the backstrap tang (below Hammer!)
    _add_finger_chain(
        bm, uv_layer,
        [(-0.024, 0.018, -0.058), (-0.020, 0.044, -0.044), (-0.008, 0.064, -0.032), (0.012, 0.072, -0.020)],
        [0.022, 0.020, 0.0175, 0.0155],
        mat_idx=2, n_seg=14,
    )
    # Subtle flush dorsal driving-glove pintuck stitching seams
    for dy_p in (-0.020, 0.0, +0.020):
        _add_finger_chain(
            bm, uv_layer,
            [(-0.047, -0.006 + dy_p * 0.72, -0.054), (-0.051, -0.004 + dy_p, -0.018), (-0.048, -0.007 + dy_p, +0.012)],
            [0.0022, 0.0024, 0.0020],
            mat_idx=2, n_seg=8,
        )
    _bm_add_cyl_local(bm, 0.0062, 0.0038, gltf_to_bl((-0.020, -0.050, -0.072)), gltf_to_bl((0.0, -1.0, 0.0)), mat_idx=3, segs=12, bevel=0.0012)

    # 4. Precision-Sculpted Gloved Fingers Wrapping Checkered Rosewood Grip (ZERO gaps, ZERO trigger-guard clip!)
    # Middle finger: tightly below trigger-guard rear curve (Y=+0.005), hugging frontstrap Z=+0.035..+0.042
    _add_finger_chain(
        bm, uv_layer,
        [(-0.038, +0.008, +0.016), (-0.032, +0.006, +0.040), (0.000, +0.004, +0.046), (+0.033, +0.005, +0.032), (+0.036, +0.007, -0.002)],
        [0.0138, 0.0130, 0.0124, 0.0114, 0.0102],
        mat_idx=2, n_seg=14,
    )
    # Ring finger: snug middle rosewood grip wrap (Y=-0.018)
    _add_finger_chain(
        bm, uv_layer,
        [(-0.039, -0.016, +0.010), (-0.032, -0.018, +0.036), (0.000, -0.020, +0.043), (+0.033, -0.019, +0.028), (+0.036, -0.016, -0.006)],
        [0.0132, 0.0124, 0.0118, 0.0108, 0.0098],
        mat_idx=2, n_seg=14,
    )
    # Pinky finger: snug lower rosewood grip wrap ABOVE butt cap Y=-0.057 (Y=-0.041)
    _add_finger_chain(
        bm, uv_layer,
        [(-0.037, -0.038, +0.004), (-0.030, -0.041, +0.030), (0.000, -0.043, +0.037), (+0.031, -0.042, +0.022), (+0.033, -0.039, -0.010)],
        [0.0120, 0.0112, 0.0106, 0.0098, 0.0088],
        mat_idx=2, n_seg=14,
    )
    # Index finger: runs cleanly along right frame well ABOVE trigger guard bottom (Y=+0.012),
    # then curls cleanly INSIDE the trigger guard opening right onto steel Trigger blade (0.0, +0.041, +0.115)!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.037, +0.036, +0.018), (-0.034, +0.043, +0.062), (-0.025, +0.044, +0.104), (-0.009, +0.042, +0.117), (+0.005, +0.040, +0.114)],
        [0.0128, 0.0116, 0.0104, 0.0094, 0.0086],
        mat_idx=2, n_seg=14,
    )
    # Thumb: wraps smoothly over backstrap onto left recoil shield (+X=+0.036..+0.039) right near Hammer!
    _add_finger_chain(
        bm, uv_layer,
        [(+0.012, +0.072, -0.020), (+0.034, +0.082, +0.004), (+0.039, +0.088, +0.036), (+0.037, +0.085, +0.066)],
        [0.0155, 0.0142, 0.0130, 0.0112],
        mat_idx=2, n_seg=14,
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
        export_image_format="AUTO",
    )
    print(f"[OK] fp_revolver_arm.glb ({os.path.getsize(out_path)/1024.0:.1f} KB) | RevolverMount={REVOLVER_GRIP_MOUNT_OFFSET}")


def _make_fp_arm_materials(tmp_dir):
    """Exact matching luxury gangster/detective PBR materials shared across all 3 First-Person arms."""
    sleeve_mat = make_fabric_material("FP_SuitSleeveMat", "charcoal_wool", (0.11, 0.115, 0.13), (0.26, 0.27, 0.29), roughness=0.84, tmp_dir=tmp_dir, normal_strength=0.52)
    cuff_mat = make_fabric_material("FP_ShirtCuffMat", "linen", (0.88, 0.85, 0.79), (0.74, 0.71, 0.65), roughness=0.82, tmp_dir=tmp_dir, normal_strength=0.38)
    glove_mat = make_fabric_material("FP_LeatherGloveMat", "leather_glove", (0.145, 0.068, 0.036), (0.070, 0.030, 0.015), roughness=0.44, tmp_dir=tmp_dir, normal_strength=0.50)
    brass_mat = make_simple_material("FP_AntiqueBrassMat", (0.88, 0.68, 0.26), roughness=0.20, metallic=0.94, specular=0.68)
    return sleeve_mat, cuff_mat, glove_mat, brass_mat


def _add_fp_sleeve_and_cuff(bm, uv_layer):
    """
    Build the exact tailored charcoal pinstripe wool suit sleeve (extending cleanly back to Z=-0.78m),
    3 antique brass sleeve buttons, crisp ivory French shirt cuff, and octagonal antique brass cufflink
    matching `fp_revolver_arm.glb` 1:1.
    """
    n_sl, n_seg = 42, 36
    sl_p0 = gltf_to_bl((-0.115, -0.155, -0.78))
    sl_p1 = gltf_to_bl((-0.058, -0.078, -0.40))
    sl_p2 = gltf_to_bl((-0.022, -0.018, -0.118))
    sl_pts = [_eval_bezier_quad(sl_p0, sl_p1, sl_p2, i / n_sl) for i in range(n_sl + 1)]
    sl_frames = _parallel_transport_frames(sl_pts, init_up=Vector((0, 0, 1)))

    sl_rings = []
    for i, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(sl_pts, sl_frames)):
        t = i / n_sl
        rad = 0.088 * (1.0 - t) + 0.053 * t
        ring = []
        for s in range(n_seg):
            ang = (s / n_seg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            gather = 0.030 * math.sin(t * math.pi) * math.sin(6.0 * ang + t * 5.0)
            cuff_lip = 0.026 * smoothstep(0.90, 1.0, t)
            pos = pt + n_vec * (ca * rad * (0.94 + gather + cuff_lip)) + b_vec * (sa * rad * (1.06 + gather + cuff_lip))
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
    bm.faces.new(list(reversed(sl_rings[0][0]))).material_index = 0
    bm.faces.new(sl_rings[-1][0]).material_index = 0

    for gx, gy, gz in [(-0.074, -0.042, -0.140), (-0.077, -0.047, -0.164), (-0.080, -0.052, -0.188)]:
        _bm_add_cyl_local(bm, 0.0072, 0.0044, gltf_to_bl((gx, gy, gz)), gltf_to_bl((-0.90, -0.42, 0.0)), mat_idx=3, segs=14, bevel=0.0014)

    cuff_pts = [gltf_to_bl((-0.022, -0.018, -0.126)), gltf_to_bl((-0.020, -0.014, -0.104)), gltf_to_bl((-0.019, -0.011, -0.082))]
    cuff_frames = _parallel_transport_frames(cuff_pts, init_up=Vector((0, 0, 1)))
    cuff_rings = []
    for ci, (pt, (t_vec, n_vec, b_vec)) in enumerate(zip(cuff_pts, cuff_frames)):
        r_c = 0.0468 if ci < 2 else 0.0446
        ring = [bm.verts.new(pt + n_vec * (math.cos(s / n_seg * math.tau) * r_c * 0.88) + b_vec * (math.sin(s / n_seg * math.tau) * r_c * 1.04)) for s in range(n_seg)]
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
    bm.faces.new(cuff_rings[-1][0]).material_index = 1
    _bm_add_cyl_local(bm, 0.0102, 0.0064, gltf_to_bl((-0.064, -0.018, -0.100)), gltf_to_bl((-0.96, -0.24, 0.0)), mat_idx=3, segs=8, bevel=0.0018)


def _tumbler_outer_radius_at_y(y_glass: float) -> float:
    """Exact outer radius (including diamond facet tips) of diamond-cut whiskey_glass.glb at height y_glass."""
    if y_glass <= 0.014:
        return 0.0386
    if y_glass <= 0.068:
        t = (y_glass - 0.014) / (0.068 - 0.014)
        return 0.0412 + 0.0032 * t  # includes +0.0022m diamond apex peaks!
    t = clamp01((y_glass - 0.068) / (0.115 - 0.068))
    return 0.0428 + 0.0018 * t


def build_fp_drink_arm(out_path, tmp_dir):
    """
    Luxury matching First-Person Drink Arm (`fp_drink_arm.glb`):
      - Exact same pinstripe suit sleeve (Z=-0.78m), ivory French cuff, gold cufflink & stitched espresso
        leather driving glove as `fp_revolver_arm.glb`!
      - Gloved right hand sculpted ergonomically around the cut-crystal rocks tumbler with zero gap
        and zero crystal clipping!
      - Child Empty `GlassMount` at exact `GLASS_MOUNT_OFFSET` where `whiskey_glass.glb` sits snugly!
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sleeve_mat, cuff_mat, glove_mat, brass_mat = _make_fp_arm_materials(tmp_dir)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    _add_fp_sleeve_and_cuff(bm, uv_layer)

    gx0, gy0, gz0 = GLASS_MOUNT_OFFSET  # (0.014, -0.044, 0.050)

    # 1. Sculpted Concave Espresso Leather Driving-Glove Palm curving along outer-right (-X/-Z) side of tumbler!
    #    Every inner (+X) palm vertex is pushed strictly outside the crystal wall radius (r_glass + 0.002m) -> zero clip!
    palm_stations = [
        ((-0.020, -0.010, -0.092), 0.034, 0.036),
        ((-0.026, -0.006, -0.064), 0.032, 0.043),
        ((-0.033, -0.002, -0.036), 0.026, 0.048),
        ((-0.040, +0.002, -0.006), 0.020, 0.050),
        ((-0.044, +0.004, +0.022), 0.016, 0.048),
        ((-0.043, +0.004, +0.044), 0.012, 0.044),
    ]
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            px = cx + ca * rx_w * (0.62 if (si >= 2 and ca > 0) else 1.0)
            py = cy + sa * ry_h
            pz = cz + 0.004 * max(0.0, -ca) * math.sin(tf * math.pi)
            # Enforce strict concave glass clearance on inner palm face
            if pz > gz0 - 0.055:
                dx_g = px - gx0
                dz_g = pz - gz0
                d_xz = math.hypot(dx_g, dz_g)
                r_min = _tumbler_outer_radius_at_y(py - gy0) + 0.0025
                if d_xz < r_min and d_xz > 1e-4:
                    px = gx0 + dx_g * (r_min / d_xz)
                    pz = gz0 + dz_g * (r_min / d_xz)
            ring.append(bm.verts.new(gltf_to_bl((px, py, pz))))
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
    bm.faces.new(list(reversed(p_rings[0][0]))).material_index = 2
    bm.faces.new(p_rings[-1][0]).material_index = 2

    # Contoured thenar thumb-web saddle leading smoothly behind the tumbler toward the inner (+X) thumb!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.022, +0.014, -0.056), (-0.010, +0.024, -0.032), (+0.008, +0.030, -0.014), (+0.032, +0.034, -0.004)],
        [0.021, 0.019, 0.0165, 0.0145],
        mat_idx=2, n_seg=14,
    )
    # Flush dorsal driving-glove pintuck stitching seams + wrist brass snap
    for dy_p in (-0.020, 0.0, +0.020):
        _add_finger_chain(
            bm, uv_layer,
            [(-0.052, -0.004 + dy_p * 0.72, -0.050), (-0.059, +0.002 + dy_p, -0.008), (-0.056, +0.004 + dy_p, +0.032)],
            [0.0022, 0.0024, 0.0020],
            mat_idx=2, n_seg=8,
        )
    _bm_add_cyl_local(bm, 0.0062, 0.0038, gltf_to_bl((-0.020, -0.050, -0.072)), gltf_to_bl((0.0, -1.0, 0.0)), mat_idx=3, segs=12, bevel=0.0012)

    # 2. Mathematically Tangent Gloved Fingers Wrapping Cut-Crystal Tumbler (ZERO gap, ZERO glass clip!)
    def _wrap_arc_finger(y_base, y_tip, deg_list, r_list):
        pts = []
        n_k = len(deg_list)
        for ki, (deg, rf) in enumerate(zip(deg_list, r_list)):
            tk = ki / max(1, n_k - 1)
            yk = y_base * (1.0 - tk) + y_tip * tk
            # Exact radial tangent: tumbler outer radius at this height + finger radius - 0.8mm leather kiss!
            r_arc = _tumbler_outer_radius_at_y(yk - gy0) + rf - 0.0008
            rad = math.radians(deg)
            pts.append((gx0 + r_arc * math.cos(rad), yk, gz0 + r_arc * math.sin(rad)))
        # Bridge smoothly back into knuckle edge on palm for the first point
        _add_finger_chain(bm, uv_layer, pts, r_list, mat_idx=2, n_seg=14)

    # Index finger (upper glass band y_glass = 0.088m, well below 0.115m rim!)
    _wrap_arc_finger(+0.042, +0.045, [196.0, 152.0, 108.0, 64.0, 26.0], [0.0114, 0.0108, 0.0102, 0.0096, 0.0088])
    # Middle finger (mid-upper diamond shoulder y_glass = 0.064m)
    _wrap_arc_finger(+0.019, +0.021, [196.0, 150.0, 104.0, 56.0, 16.0], [0.0116, 0.0110, 0.0104, 0.0096, 0.0088])
    # Ring finger (mid-lower diamond zone y_glass = 0.040m)
    _wrap_arc_finger(-0.004, -0.003, [196.0, 152.0, 108.0, 62.0, 22.0], [0.0110, 0.0104, 0.0098, 0.0091, 0.0084])
    # Pinky finger (lower base zone y_glass = 0.020m — cleanly above BrassCoaster rim y_glass = 0.0085m!)
    _wrap_arc_finger(-0.023, -0.022, [196.0, 154.0, 114.0, 74.0, 38.0], [0.0098, 0.0093, 0.0088, 0.0082, 0.0076])

    # Thumb: wraps smoothly from thenar web across rear-left (-Z/+X) onto +X side opposing fingertips!
    thumb_degs = [-72.0, -40.0, -10.0, +16.0]
    thumb_r = [0.0145, 0.0132, 0.0120, 0.0106]
    thumb_y = [+0.034, +0.037, +0.040, +0.041]
    thumb_pts = []
    for deg, rf, yk in zip(thumb_degs, thumb_r, thumb_y):
        r_arc = _tumbler_outer_radius_at_y(yk - gy0) + rf - 0.0008
        rad = math.radians(deg)
        thumb_pts.append((gx0 + r_arc * math.cos(rad), yk, gz0 + r_arc * math.sin(rad)))
    _add_finger_chain(bm, uv_layer, thumb_pts, thumb_r, mat_idx=2, n_seg=14)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("FP_DrinkArm_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(glove_mat)
    mesh.materials.append(brass_mat)

    arm_obj = bpy.data.objects.new("FP_DrinkArm", mesh)
    bpy.context.scene.collection.objects.link(arm_obj)

    mount_empty = bpy.data.objects.new("GlassMount", None)
    mount_empty.empty_display_type = "PLAIN_AXES"
    mount_empty.empty_display_size = 0.05
    mount_empty.location = gltf_to_bl(GLASS_MOUNT_OFFSET)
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
        export_image_format="AUTO",
    )
    print(f"[OK] fp_drink_arm.glb ({os.path.getsize(out_path)/1024.0:.1f} KB) | GlassMount={GLASS_MOUNT_OFFSET}")


def _compute_cigar_mount_basis_gltf():
    """Return orthonormal glTF basis (x_c, y_c, z_c) for `CigarMount` inside `fp_cigar_arm.glb`."""
    z_c = Vector(CIGAR_MOUNT_AXIS_Z).normalized()
    up_ref = Vector(CIGAR_MOUNT_UP_REF).normalized()
    x_c = up_ref.cross(z_c).normalized()
    y_c = z_c.cross(x_c).normalized()
    return x_c, y_c, z_c


def build_fp_cigar_arm(out_path, tmp_dir):
    """
    Luxury matching First-Person Smoke Arm (`fp_cigar_arm.glb`):
      - Exact same pinstripe suit sleeve (Z=-0.78m), ivory French cuff, gold cufflink & stitched espresso
        leather driving glove as `fp_revolver_arm.glb`!
      - Sculpted gloved right hand in a classy relaxed mafia V-pinch: index & middle fingers extend
        cleanly around the Maduro cigar shaft, ring & pinky curl naturally, thumb rests relaxed!
      - Child Empty `CigarMount` placed at the EXACT position & orientation where `lit_cigar.glb`
        sits squarely between the index and middle fingers (zero gap, zero clipping)!
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sleeve_mat, cuff_mat, glove_mat, brass_mat = _make_fp_arm_materials(tmp_dir)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    _add_fp_sleeve_and_cuff(bm, uv_layer)

    p_c = Vector(CIGAR_MOUNT_OFFSET)
    x_c, y_c, z_c = _compute_cigar_mount_basis_gltf()

    # 1. Canted Suave Leather Driving-Glove Palm (natural ~22 deg mafia poise, smoothly rounded knuckle ridge!)
    palm_stations = [
        ((-0.020, -0.010, -0.092), 0.034, 0.035),
        ((-0.022, -0.004, -0.064), 0.032, 0.042),
        ((-0.024, +0.002, -0.036), 0.026, 0.046),
        ((-0.026, +0.004, -0.010), 0.021, 0.047),
        ((-0.026, +0.004, +0.012), 0.017, 0.044),
        ((-0.025, +0.003, +0.024), 0.013, 0.037),
        ((-0.024, +0.002, +0.031), 0.007, 0.026),
        ((-0.023, +0.002, +0.034), 0.002, 0.012),
    ]
    roll_rad = math.radians(-22.0)
    cr, sr = math.cos(roll_rad), math.sin(roll_rad)
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            lx = ca * rx_w * (0.68 if (si >= 2 and ca > 0) else 1.0)
            ly = sa * ry_h
            dx = lx * cr - ly * sr
            dy = lx * sr + ly * cr
            dz = 0.003 * max(0.0, -ca) * math.sin(tf * math.pi)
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
    bm.faces.new(list(reversed(p_rings[0][0]))).material_index = 2
    bm.faces.new(p_rings[-1][0]).material_index = 2

    # Flush dorsal driving-glove pintuck stitching seams rotated cleanly by roll_rad so they hug the leather surface!
    for dy_p in (-0.017, 0.0, +0.017):
        seam_pts = []
        for (cx, cy, cz), rx_w, ry_h, sc_y in [
            ((-0.023, -0.001, -0.050), 0.029, 0.044, 0.72),
            ((-0.026, +0.004, -0.010), 0.021, 0.047, 1.00),
            ((-0.026, +0.004, +0.014), 0.017, 0.043, 0.92),
        ]:
            ly = dy_p * sc_y
            lx = -rx_w * math.sqrt(max(0.15, 1.0 - (ly / max(0.01, ry_h)) ** 2)) - 0.0008
            seam_pts.append((cx + lx * cr - ly * sr, cy + lx * sr + ly * cr, cz))
        _add_finger_chain(bm, uv_layer, seam_pts, [0.0018, 0.0020, 0.0016], mat_idx=2, n_seg=8)
    _bm_add_cyl_local(bm, 0.0062, 0.0038, gltf_to_bl((-0.020, -0.050, -0.072)), gltf_to_bl((0.0, -1.0, 0.0)), mat_idx=3, segs=12, bevel=0.0012)

    # 2. Mafia V-Pinch Index & Middle Fingers Tangent-Locked to `lit_cigar.glb` (r_cigar = 0.0096m at pinch)!
    r_cig = 0.0096
    r_idx_p = 0.0094
    r_mid_p = 0.0096
    # Exact contact centers perpendicular to cigar shaft (0.7mm snug leather contact -> ZERO gap, ZERO clip!)
    p_idx_pinch = p_c + y_c * (r_cig + r_idx_p - 0.0007)
    p_mid_pinch = p_c - y_c * (r_cig + r_mid_p - 0.0007)

    # Index finger: rooted smoothly inside rounded knuckle ridge -> extends along upper V-jaw of cigar pinch
    idx_knuckle = Vector((-0.014, +0.034, +0.006))
    idx_mid = idx_knuckle.lerp(p_idx_pinch, 0.52) + Vector((0.0, +0.003, 0.0))
    idx_tip = p_idx_pinch + Vector((+0.008, -0.003, +0.034))
    _add_finger_chain(
        bm, uv_layer,
        [tuple(idx_knuckle), tuple(idx_mid), tuple(p_idx_pinch), tuple(idx_tip)],
        [0.0124, 0.0106, r_idx_p, 0.0078],
        mat_idx=2, n_seg=14,
    )

    # Middle finger: rooted smoothly inside rounded knuckle ridge -> extends along lower V-jaw of cigar pinch
    mid_knuckle = Vector((-0.024, +0.011, +0.006))
    mid_mid = mid_knuckle.lerp(p_mid_pinch, 0.52) + Vector((0.0, -0.002, 0.0))
    mid_tip = p_mid_pinch + Vector((+0.006, -0.004, +0.038))
    _add_finger_chain(
        bm, uv_layer,
        [tuple(mid_knuckle), tuple(mid_mid), tuple(p_mid_pinch), tuple(mid_tip)],
        [0.0126, 0.0108, r_mid_p, 0.0080],
        mat_idx=2, n_seg=14,
    )

    # 3. Ring & Pinky Fingers: Rooted cleanly inside palm, curled gracefully beneath palm (clear of cigar mouthpiece!)
    _add_finger_chain(
        bm, uv_layer,
        [(-0.029, -0.011, +0.004), (-0.025, -0.019, +0.035), (-0.005, -0.021, +0.038), (+0.011, -0.016, +0.018)],
        [0.0116, 0.0100, 0.0092, 0.0080],
        mat_idx=2, n_seg=14,
    )
    _add_finger_chain(
        bm, uv_layer,
        [(-0.031, -0.030, -0.002), (-0.026, -0.039, +0.027), (-0.008, -0.039, +0.030), (+0.006, -0.033, +0.012)],
        [0.0104, 0.0089, 0.0082, 0.0072],
        mat_idx=2, n_seg=14,
    )

    # 4. Relaxed Thumb: rests smoothly along inner-lower palm (clean 2.4cm clearance below cigar band & mouthpiece!)
    _add_finger_chain(
        bm, uv_layer,
        [(-0.014, +0.014, -0.054), (+0.002, +0.012, -0.028), (+0.016, +0.002, -0.004), (+0.021, -0.005, +0.020), (+0.015, -0.008, +0.038)],
        [0.0195, 0.0165, 0.0135, 0.0118, 0.0102],
        mat_idx=2, n_seg=14,
    )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("FP_CigarArm_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(glove_mat)
    mesh.materials.append(brass_mat)

    arm_obj = bpy.data.objects.new("FP_CigarArm", mesh)
    bpy.context.scene.collection.objects.link(arm_obj)

    # Convert glTF mount basis (x_c, y_c, z_c) into Blender Z-up rotation matrix so glTF export preserves it identically!
    R_bl_from_gltf = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    R_gltf = Matrix((x_c, y_c, z_c)).transposed()  # columns are x_c, y_c, z_c
    R_bl = R_bl_from_gltf @ R_gltf @ R_bl_from_gltf.transposed()

    mount_empty = bpy.data.objects.new("CigarMount", None)
    mount_empty.empty_display_type = "PLAIN_AXES"
    mount_empty.empty_display_size = 0.05
    mount_empty.location = gltf_to_bl(CIGAR_MOUNT_OFFSET)
    mount_empty.rotation_mode = "QUATERNION"
    mount_empty.rotation_quaternion = R_bl.to_quaternion()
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
        export_image_format="AUTO",
    )
    print(f"[OK] fp_cigar_arm.glb ({os.path.getsize(out_path)/1024.0:.1f} KB) | CigarMount={CIGAR_MOUNT_OFFSET} axis={CIGAR_MOUNT_AXIS_Z}")


def build_fp_point_arm(out_path, tmp_dir):
    """
    Luxury matching First-Person Accusatory Point & Table-Slam Arm (`fp_point_arm.glb`):
      - Exact same charcoal pinstripe wool sleeve (to Z=-0.78m), 3 brass sleeve buttons, ivory French cuff,
        octagonal antique brass cufflink & stitched espresso leather driving glove as `fp_revolver_arm.glb`!
      - Right gloved hand sculpted in an unmistakable accusatory pointing gesture:
          * Index finger fully extended forward (+Z) with crisp anatomical knuckle/phalanx taper.
          * Middle, ring & pinky fingers curled tightly inward into a solid, assertive fist base
            (also reads cleanly when rotated palm-down/fist-down for [3] table slam or [4] mocking laugh slap!).
          * Thumb tucked snugly against the lateral flank of the curled middle finger.
      - Exports child Empty `IndexTip` at the exact fingertip dome apex (oriented along pointing tangent).
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sleeve_mat, cuff_mat, glove_mat, brass_mat = _make_fp_arm_materials(tmp_dir)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    _add_fp_sleeve_and_cuff(bm, uv_layer)

    # 1. Sculpted Espresso Leather Palm with Smooth Progressive Pronation (0 deg at cuff -> -50 deg at knuckles)
    #    At -50 deg pronation: back of hand tilts up-right, palm down-left, index on inner-upper ridge!
    palm_stations = [
        ((-0.019, -0.011, -0.092), 0.034, 0.036,   0.0),
        ((-0.020, -0.008, -0.066), 0.032, 0.042, -14.0),
        ((-0.020, -0.004, -0.038), 0.027, 0.047, -30.0),
        ((-0.019, -0.001, -0.012), 0.023, 0.049, -44.0),
        ((-0.018, +0.001, +0.012), 0.019, 0.047, -50.0),
        ((-0.017, +0.001, +0.026), 0.014, 0.040, -50.0),
        ((-0.017, +0.001, +0.032), 0.006, 0.024, -50.0),
    ]
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h, roll_deg) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        rr = math.radians(roll_deg)
        cr, sr = math.cos(rr), math.sin(rr)
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            lx = ca * rx_w * (0.72 if (si >= 2 and ca > 0) else 1.0)
            ly = sa * ry_h
            dx = lx * cr - ly * sr
            dy = lx * sr + ly * cr
            dz = 0.003 * max(0.0, -ca) * math.sin(tf * math.pi)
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
    bm.faces.new(list(reversed(p_rings[0][0]))).material_index = 2
    bm.faces.new(p_rings[-1][0]).material_index = 2

    # 3 Flush Dorsal Driving-Glove Pintuck Stitching Seams following progressive pronation
    for dy_p in (-0.017, 0.0, +0.017):
        seam_pts = []
        for (cx, cy, cz), rx_w, ry_h, roll_deg, sc_y in [
            ((-0.020, -0.006, -0.052), 0.029, 0.044, -22.0, 0.74),
            ((-0.019, -0.001, -0.012), 0.023, 0.049, -44.0, 1.00),
            ((-0.018, +0.001, +0.014), 0.019, 0.046, -50.0, 0.90),
        ]:
            rr = math.radians(roll_deg)
            cr, sr = math.cos(rr), math.sin(rr)
            ly = dy_p * sc_y
            lx = -rx_w * math.sqrt(max(0.15, 1.0 - (ly / max(0.01, ry_h)) ** 2)) - 0.0008
            seam_pts.append((cx + lx * cr - ly * sr, cy + lx * sr + ly * cr, cz))
        _add_finger_chain(bm, uv_layer, seam_pts, [0.0018, 0.0020, 0.0016], mat_idx=2, n_seg=8)
    _bm_add_cyl_local(bm, 0.0062, 0.0038, gltf_to_bl((-0.020, -0.050, -0.072)), gltf_to_bl((0.0, -1.0, 0.0)), mat_idx=3, segs=12, bevel=0.0012)

    # 2. Extended Accusatory Index Finger (rooted deeply inside metacarpal -> seamless glove flow!)
    idx_pts = [
        (+0.0040, +0.0220, -0.006),
        (+0.0055, +0.0245, +0.018),
        (+0.0065, +0.0255, +0.052),
        (+0.0070, +0.0248, +0.086),
        (+0.0072, +0.0230, +0.115),
    ]
    idx_radii = [0.0138, 0.0124, 0.0108, 0.0094, 0.0079]
    _add_finger_chain(bm, uv_layer, idx_pts, idx_radii, mat_idx=2, n_seg=14)

    # Compute exact IndexTip dome apex in glTF coordinates matching _add_finger_chain hemisphere cap
    idx_dir_gltf = (Vector(idx_pts[-1]) - Vector(idx_pts[-2])).normalized()
    index_tip_gltf = Vector(idx_pts[-1]) + idx_dir_gltf * (idx_radii[-1] * 0.96)

    # 3. Tightly Curled Middle, Ring & Pinky Fingers (rooted deeply inside palm -> zero dorsal step!)
    # Middle finger: tight fist curl right beneath extended index
    _add_finger_chain(
        bm, uv_layer,
        [(-0.011, +0.008, -0.006), (-0.011, +0.009, +0.018), (-0.009, +0.008, +0.047), (+0.005, -0.009, +0.044), (+0.012, -0.021, +0.022), (+0.004, -0.016, +0.002)],
        [0.0134, 0.0124, 0.0112, 0.0103, 0.0094, 0.0084],
        mat_idx=2, n_seg=14,
    )
    # Ring finger: tucked snugly alongside middle finger
    _add_finger_chain(
        bm, uv_layer,
        [(-0.028, -0.006, -0.006), (-0.029, -0.006, +0.016), (-0.027, -0.007, +0.043), (-0.013, -0.024, +0.040), (-0.005, -0.033, +0.019), (-0.010, -0.028, +0.000)],
        [0.0126, 0.0116, 0.0105, 0.0096, 0.0088, 0.0078],
        mat_idx=2, n_seg=14,
    )
    # Pinky finger: compact outer fist curl
    _add_finger_chain(
        bm, uv_layer,
        [(-0.043, -0.018, -0.008), (-0.044, -0.018, +0.012), (-0.042, -0.019, +0.034), (-0.028, -0.033, +0.032), (-0.021, -0.039, +0.013), (-0.024, -0.034, -0.003)],
        [0.0112, 0.0104, 0.0094, 0.0086, 0.0078, 0.0070],
        mat_idx=2, n_seg=14,
    )

    # 4. Thumb: smoothly blended thenar muscle flowing from glove palm & locking cleanly over curled middle finger!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.016, -0.002, -0.056), (+0.003, -0.002, -0.024), (+0.019, -0.007, +0.008), (+0.019, -0.014, +0.035), (+0.007, -0.021, +0.049)],
        [0.0205, 0.0168, 0.0134, 0.0115, 0.0100],
        mat_idx=2, n_seg=14,
    )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("FP_PointArm_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(glove_mat)
    mesh.materials.append(brass_mat)

    arm_obj = bpy.data.objects.new("FP_PointArm", mesh)
    bpy.context.scene.collection.objects.link(arm_obj)

    # Orient IndexTip Empty with +Z along exact pointing finger tangent
    z_p = idx_dir_gltf
    up_ref = Vector((0.0, 1.0, 0.0))
    x_p = up_ref.cross(z_p).normalized()
    y_p = z_p.cross(x_p).normalized()
    R_bl_from_gltf = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    R_gltf = Matrix((x_p, y_p, z_p)).transposed()
    R_bl = R_bl_from_gltf @ R_gltf @ R_bl_from_gltf.transposed()

    tip_empty = bpy.data.objects.new("IndexTip", None)
    tip_empty.empty_display_type = "PLAIN_AXES"
    tip_empty.empty_display_size = 0.04
    tip_empty.location = gltf_to_bl(tuple(index_tip_gltf))
    tip_empty.rotation_mode = "QUATERNION"
    tip_empty.rotation_quaternion = R_bl.to_quaternion()
    bpy.context.scene.collection.objects.link(tip_empty)
    tip_empty.parent = arm_obj

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    tip_empty.select_set(True)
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
        export_image_format="AUTO",
    )
    verts_gltf = [bl_to_gltf(v.co) for v in mesh.vertices]
    bmin = [round(min(v[k] for v in verts_gltf), 4) for k in range(3)]
    bmax = [round(max(v[k] for v in verts_gltf), 4) for k in range(3)]
    tip_r = tuple(round(float(c), 4) for c in index_tip_gltf)
    print(f"[OK] fp_point_arm.glb ({os.path.getsize(out_path)/1024.0:.1f} KB) | IndexTip={tip_r} | bounds min={bmin} max={bmax}")
    return {"IndexTip": tip_r, "bounds_min": bmin, "bounds_max": bmax}


def build_fp_coin_arm(out_path, tmp_dir):
    """
    Luxury matching First-Person Coin-Flick & Open-Palm Catch Arm (`fp_coin_arm.glb`):
      - Exact same charcoal pinstripe wool sleeve (to Z=-0.78m), 3 brass sleeve buttons, ivory French cuff,
        octagonal antique brass cufflink & stitched espresso leather driving glove as `fp_revolver_arm.glb`!
      - Right gloved hand smoothly supinated (+62 deg) into a cupped palm-up/sideways coin-flick posture:
          * Index finger curled into a crisp horizontal launch cradle right under `CoinMount`.
          * Thumb cocked neatly underneath the curved index finger, poised to flick the coin straight up!
          * Middle, ring & pinky fingers gracefully half-curled forming an open cupped catch basket.
      - Exports child Empty `CoinMount` sitting right on the thumb/index launch pad (+0.0032m above leather
        surface so `gold_coin.glb` of thickness 0.006m rests flush on the gloved fingers with ZERO clip/gap!).
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sleeve_mat, cuff_mat, glove_mat, brass_mat = _make_fp_arm_materials(tmp_dir)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    _add_fp_sleeve_and_cuff(bm, uv_layer)

    # 1. Cupped Espresso Leather Palm with Smooth Progressive Supination (0 deg at cuff -> +62 deg palm-up!)
    palm_stations = [
        ((-0.019, -0.011, -0.092), 0.034, 0.036,   0.0),
        ((-0.018, -0.010, -0.064), 0.031, 0.041, +18.0),
        ((-0.016, -0.008, -0.036), 0.025, 0.046, +38.0),
        ((-0.014, -0.007, -0.010), 0.020, 0.048, +54.0),
        ((-0.012, -0.007, +0.014), 0.016, 0.046, +62.0),
        ((-0.011, -0.007, +0.026), 0.011, 0.038, +62.0),
        ((-0.011, -0.007, +0.031), 0.005, 0.022, +62.0),
    ]
    n_pseg = 24
    p_rings = []
    for si, (ctr, rx_w, ry_h, roll_deg) in enumerate(palm_stations):
        tf = si / (len(palm_stations) - 1)
        cx, cy, cz = ctr
        rr = math.radians(roll_deg)
        cr, sr = math.cos(rr), math.sin(rr)
        ring = []
        for j in range(n_pseg):
            ang = (j / n_pseg) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Subtle concave cupping of inner (+X local) palm hollow for catching the gold coin
            cup = -0.0045 * (ca ** 2) * smoothstep(0.25, 0.85, tf) if (ca > 0 and abs(sa) < 0.72) else 0.0
            lx = ca * rx_w * (0.70 if (si >= 2 and ca > 0) else 1.0) + cup
            ly = sa * ry_h
            dx = lx * cr - ly * sr
            dy = lx * sr + ly * cr
            dz = 0.003 * max(0.0, -ca) * math.sin(tf * math.pi)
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
    bm.faces.new(list(reversed(p_rings[0][0]))).material_index = 2
    bm.faces.new(p_rings[-1][0]).material_index = 2

    # 3 Flush Dorsal Driving-Glove Pintuck Seams along rotated underside + antique brass wrist snap
    for dy_p in (-0.017, 0.0, +0.017):
        seam_pts = []
        for (cx, cy, cz), rx_w, ry_h, roll_deg, sc_y in [
            ((-0.017, -0.009, -0.050), 0.028, 0.043, +28.0, 0.74),
            ((-0.014, -0.007, -0.010), 0.020, 0.048, +54.0, 1.00),
            ((-0.012, -0.007, +0.014), 0.016, 0.045, +62.0, 0.90),
        ]:
            rr = math.radians(roll_deg)
            cr, sr = math.cos(rr), math.sin(rr)
            ly = dy_p * sc_y
            lx = -rx_w * math.sqrt(max(0.15, 1.0 - (ly / max(0.01, ry_h)) ** 2)) - 0.0008
            seam_pts.append((cx + lx * cr - ly * sr, cy + lx * sr + ly * cr, cz))
        _add_finger_chain(bm, uv_layer, seam_pts, [0.0018, 0.0020, 0.0016], mat_idx=2, n_seg=8)
    _bm_add_cyl_local(bm, 0.0062, 0.0038, gltf_to_bl((-0.020, -0.050, -0.072)), gltf_to_bl((0.0, -1.0, 0.0)), mat_idx=3, segs=12, bevel=0.0012)

    # 2. Index Finger: Rooted deeply inside palm -> seamless launch cradle right underneath CoinMount!
    #    Peak leather surface reaches Y = +0.0316m right under CoinMount bottom (Y = +0.0318m) -> flush kiss!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.038, +0.006, -0.006), (-0.041, +0.011, +0.018), (-0.040, +0.018, +0.047), (-0.024, +0.022, +0.068), (-0.004, +0.020, +0.065), (+0.008, +0.015, +0.050)],
        [0.0128, 0.0118, 0.0106, 0.0096, 0.0086, 0.0078],
        mat_idx=2, n_seg=14,
    )

    # 3. Cocked Thumb: Sculpted thenar web smoothly emerging from palm edge, curled underneath index arch!
    #    Thumbtip top reaches Y = +0.0307m, right beneath coin center-bottom (Y = +0.0318m)!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.024, -0.005, -0.050), (-0.041, +0.006, -0.018), (-0.044, +0.009, +0.012), (-0.028, +0.011, +0.036), (-0.012, +0.0205, +0.048)],
        [0.0195, 0.0160, 0.0132, 0.0114, 0.0102],
        mat_idx=2, n_seg=14,
    )

    # 4. Middle, Ring & Pinky Fingers: Rooted deeply inside palm core -> seamless organic cupped catch basket!
    _add_finger_chain(
        bm, uv_layer,
        [(-0.022, -0.006, -0.006), (-0.023, -0.005, +0.018), (-0.020, -0.007, +0.052), (-0.008, -0.001, +0.076), (+0.004, +0.009, +0.082)],
        [0.0126, 0.0118, 0.0106, 0.0093, 0.0082],
        mat_idx=2, n_seg=14,
    )
    _add_finger_chain(
        bm, uv_layer,
        [(-0.003, -0.015, -0.006), (-0.001, -0.016, +0.016), (+0.004, -0.017, +0.048), (+0.014, -0.009, +0.070), (+0.024, +0.002, +0.074)],
        [0.0118, 0.0110, 0.0098, 0.0087, 0.0078],
        mat_idx=2, n_seg=14,
    )
    _add_finger_chain(
        bm, uv_layer,
        [(+0.015, -0.021, -0.008), (+0.019, -0.021, +0.010), (+0.026, -0.021, +0.039), (+0.034, -0.012, +0.057), (+0.040, -0.002, +0.060)],
        [0.0106, 0.0098, 0.0087, 0.0078, 0.0070],
        mat_idx=2, n_seg=14,
    )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("FP_CoinArm_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(sleeve_mat)
    mesh.materials.append(cuff_mat)
    mesh.materials.append(glove_mat)
    mesh.materials.append(brass_mat)

    arm_obj = bpy.data.objects.new("FP_CoinArm", mesh)
    bpy.context.scene.collection.objects.link(arm_obj)

    mount_empty = bpy.data.objects.new("CoinMount", None)
    mount_empty.empty_display_type = "PLAIN_AXES"
    mount_empty.empty_display_size = 0.045
    mount_empty.location = gltf_to_bl(COIN_MOUNT_OFFSET)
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
        export_image_format="AUTO",
    )
    verts_gltf = [bl_to_gltf(v.co) for v in mesh.vertices]
    bmin = [round(min(v[k] for v in verts_gltf), 4) for k in range(3)]
    bmax = [round(max(v[k] for v in verts_gltf), 4) for k in range(3)]
    print(f"[OK] fp_coin_arm.glb ({os.path.getsize(out_path)/1024.0:.1f} KB) | CoinMount={COIN_MOUNT_OFFSET} | bounds min={bmin} max={bmax}")
    return {"CoinMount": COIN_MOUNT_OFFSET, "bounds_min": bmin, "bounds_max": bmax}


# ---------------------------------------------------------------------------
# GLB Inspection & Character Processing Entrypoint
# ---------------------------------------------------------------------------
def inspect_glb_contract(glb_path):
    """Verify exported GLB contains expected bones, morph targets, and materials."""
    with open(glb_path, "rb") as f:
        magic, _ver, _length = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF":
            raise RuntimeError(f"Invalid GLB magic in {glb_path}")
        chunk_len, _chunk_type = struct.unpack("<I4s", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    node_names = [n.get("name", "") for n in gltf.get("nodes", [])]
    morph_names = []
    morph_weights = []
    for m in gltf.get("meshes", []):
        tn = m.get("extras", {}).get("targetNames", [])
        if tn:
            morph_names = tn
            morph_weights = m.get("weights", [])
            break
    has_sheen = any("KHR_materials_sheen" in m.get("extensions", {}) for m in gltf.get("materials", []))
    return {
        "bones_found": [b for b in CORE_BONE_NAMES if b in node_names],
        "extra_bones_found": [b for b in ("Ear_L", "Ear_R", "Comb") if b in node_names],
        "morph_names": morph_names,
        "morph_weights": morph_weights,
        "has_sheen": has_sheen,
        "size_mb": os.path.getsize(glb_path) / (1024 * 1024),
    }


def process_character(spec, input_dir, output_dir, tmp_dir, fallback_input_dir=""):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name = spec["name"]
    in_path = os.path.join(input_dir, f"{name}.glb")
    if not os.path.exists(in_path) and fallback_input_dir:
        fb_path = os.path.join(fallback_input_dir, f"{name}.glb")
        if os.path.exists(fb_path):
            print(f"  [Fallback] {name}: not in {input_dir}, using {fb_path}")
            in_path = fb_path
    out_path = os.path.join(output_dir, f"{name}.glb")
    if not os.path.exists(in_path):
        raise FileNotFoundError(f"Missing raw Tripo GLB: {in_path}")

    print(f"\n=== Rigging {name} ({in_path}) ===")
    mesh_obj = import_and_normalize_tripo(in_path, spec)
    info = analyze_character_anatomy(mesh_obj, spec)
    # Apply gentle 1-pass eyewear-protected Laplacian surface smoothing to give clean Liar's Bar stylized smoothness
    pts_c = _get_verts_gltf_np(mesh_obj)
    n_vc = len(pts_c)
    glasses_c = _compute_glasses_rigid_mask(pts_c, spec, info)
    keep_c = (1.0 - glasses_c).astype(np.float32)
    edges_c = np.empty(len(mesh_obj.data.edges) * 2, dtype=np.int32)
    mesh_obj.data.edges.foreach_get("vertices", edges_c)
    ec0, ec1 = edges_c[0::2], edges_c[1::2]
    deg_c = np.zeros(n_vc, dtype=np.float32)
    np.add.at(deg_c, ec0, 1.0)
    np.add.at(deg_c, ec1, 1.0)
    deg_c = np.maximum(deg_c, 1.0)
    acc_c = np.zeros_like(pts_c)
    np.add.at(acc_c, ec0, pts_c[ec1])
    np.add.at(acc_c, ec1, pts_c[ec0])
    avg_c = acc_c / deg_c[:, None]
    sm_pts = pts_c + (avg_c - pts_c) * (0.20 * keep_c[:, None])
    # Keep feet cleanly grounded at Y = 0.0m after smoothing
    y_min_sm = float(sm_pts[:, 1].min())
    if abs(y_min_sm) > 1e-4:
        sm_pts[:, 1] -= y_min_sm
    _set_verts_gltf_np(mesh_obj, sm_pts)
    upgrade_tripo_materials(mesh_obj, spec, tmp_dir, info=info)
    arm_obj = build_standard_armature(spec, info)
    paint_clean_weights(mesh_obj, arm_obj, spec, info)
    bake_standing_rest_pose(mesh_obj, arm_obj, spec, info)
    build_facial_shape_keys(mesh_obj, arm_obj, spec, info)

    # Compute exact Head-bone-local mouth contact coordinates & export lightweight `MouthContact` marker!
    head_b = arm_obj.data.bones["Head"]
    head_orig_g = bl_to_gltf(head_b.head_local)
    bm3 = head_b.matrix_local.to_3x3()
    hx_g = bl_to_gltf(bm3 @ Vector((1.0, 0.0, 0.0))).normalized()
    hy_g = bl_to_gltf(bm3 @ Vector((0.0, 1.0, 0.0))).normalized()
    hz_g = bl_to_gltf(bm3 @ Vector((0.0, 0.0, 1.0))).normalized()

    def _to_head_local(pt_g: Vector):
        rel = pt_g - head_orig_g
        return Vector((rel.dot(hx_g), rel.dot(hy_g), rel.dot(hz_g)))

    mouth_g = info["mouth_center_g"]
    drink_g = info["drink_lip_g"]
    mouth_hl = _to_head_local(mouth_g)
    drink_hl = _to_head_local(drink_g)

    # Export lightweight Empty `MouthContact` directly under `Armature` at rest-pose mouth surface position
    # (auto-read by Godot `tavern_world.gd` -> converted to Head-local via `h_grest.affine_inverse() * m_pos_in_skel`!)
    mouth_empty = bpy.data.objects.new("MouthContact", None)
    mouth_empty.empty_display_type = "PLAIN_AXES"
    mouth_empty.empty_display_size = 0.03
    mouth_empty.location = gltf_to_bl(mouth_g)
    bpy.context.scene.collection.objects.link(mouth_empty)
    mouth_empty.parent = arm_obj
    mouth_empty.matrix_parent_inverse = Matrix.Identity(4)

    print(
        f"  [MouthContact] {name}: "
        f"head_local=({mouth_hl.x:+.4f}, {mouth_hl.y:+.4f}, {mouth_hl.z:+.4f}) | "
        f"drink_lip_hl=({drink_hl.x:+.4f}, {drink_hl.y:+.4f}, {drink_hl.z:+.4f}) | "
        f"rest_root=({mouth_g.x:+.4f}, {mouth_g.y:+.4f}, {mouth_g.z:+.4f})"
    )

    os.makedirs(output_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    mouth_empty.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_skins=True,
        export_all_influences=False,
        export_morph=True,
        export_morph_normal=True,
        export_morph_tangent=False,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_apply=False,
        export_image_format="AUTO",
    )

    rep = inspect_glb_contract(out_path)
    hips_rest_y = round(float(bl_to_gltf(arm_obj.data.bones["Hips"].head_local).y), 4)
    seated_hips_y = float(spec.get("seated_hips_y", 0.51))
    rep["standing_height"] = round(float(spec["standing_height"]), 3)
    rep["hips_y"] = hips_rest_y
    rep["seated_hips_y"] = seated_hips_y
    rep["recommended_seat_drop_y"] = round(seated_hips_y - hips_rest_y, 4)
    rep["seat_z_shift"] = float(spec.get("seat_z_shift", 0.04))
    rep["tris"] = sum(max(1, len(p.vertices) - 2) for p in mesh_obj.data.polygons)
    rep["mouth_contact"] = {
        "head_local": [round(mouth_hl.x, 4), round(mouth_hl.y, 4), round(mouth_hl.z, 4)],
        "drink_lip_head_local": [round(drink_hl.x, 4), round(drink_hl.y, 4), round(drink_hl.z, 4)],
        "rest_root": [round(mouth_g.x, 4), round(mouth_g.y, 4), round(mouth_g.z, 4)],
        "head_bone_rest_origin": [round(head_orig_g.x, 4), round(head_orig_g.y, 4), round(head_orig_g.z, 4)],
    }
    missing_bones = set(CORE_BONE_NAMES) - set(rep["bones_found"])
    if missing_bones:
        raise RuntimeError(f"{name}.glb missing required bones: {missing_bones}")
    if rep["morph_names"] != SHAPE_KEY_NAMES:
        raise RuntimeError(f"{name}.glb morph targets mismatch: {rep['morph_names']}")
    if any(abs(float(w)) > 1e-4 for w in rep.get("morph_weights", [])):
        raise RuntimeError(f"{name}.glb non-zero default morph weights: {rep['morph_weights']}")
    if rep["has_sheen"]:
        print(f"  [WARN] {name}.glb still has KHR_materials_sheen!")

    print(
        f"[OK] {name}.glb ({rep['size_mb']:.2f} MB) | "
        f"bones={len(rep['bones_found'])}+{rep['extra_bones_found']} | "
        f"morphs={len(rep['morph_names'])} | sheen={rep['has_sheen']}"
    )
    return rep


# ---------------------------------------------------------------------------
# 3-Sheet Cycles Visual QA Verification Suite
# ---------------------------------------------------------------------------
def _setup_qa_scene(res_x, res_y, samples=20):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transmission_bounces = 2
    scene.cycles.volume_bounces = 0
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg_lin = srgb_to_linear((0.11, 0.082, 0.070))
    bg.inputs[0].default_value = (bg_lin[0], bg_lin[1], bg_lin[2], 1.0)
    bg.inputs[1].default_value = 0.65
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


def _import_rigged(glb_path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    new_objs = [o for o in bpy.context.scene.objects if o not in before]
    arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
    meshes = [o for o in new_objs if o.type == "MESH"]
    return arm, meshes


def _set_shape_keys(meshes, weights: dict):
    for m in meshes:
        if m.data.shape_keys is None:
            continue
        for kb in m.data.shape_keys.key_blocks[1:]:
            kb.value = float(weights.get(kb.name, 0.0))


def _set_shape_key(meshes, expr_name: str):
    _set_shape_keys(meshes, {expr_name: 1.0} if expr_name else {})


def _import_prop_roots(glb_path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    return [o for o in bpy.context.scene.objects if o not in before and o.parent is None]


def _pose_character_seated(arm, sp):
    """
    Pose a full-body standing rigged character into the exact Rig Contract SEATED pose:
      - Drop Hips vertically by `seated_hips_y - hips_rest_y` and forward by `seat_z_shift`
      - Pitch Thigh_L/R forward (-88 deg X, ±6 deg Y outward knee splay)
      - Bend Shin_L/R straight down (+88 deg X)
      - Keep Foot_L/R flat (0 deg)
      - Place Hand_L/R cleanly above table rim (y > 0.92m) via 2-bone analytical arm IK
    """
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.context.view_layer.update()

    hips_rest_y = float(bl_to_gltf(arm.data.bones["Hips"].head_local).y)
    seated_hips_y = float(sp.get("seated_hips_y", 0.51))
    seat_drop_y = seated_hips_y - hips_rest_y
    seat_z = float(sp.get("seat_z_shift", 0.04))

    pb_hips = arm.pose.bones["Hips"]
    pb_hips.location = Vector((0.0, seat_drop_y, seat_z))

    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        if f"Thigh_{tag}" in arm.pose.bones:
            pb_th = arm.pose.bones[f"Thigh_{tag}"]
            pb_th.rotation_mode = "XYZ"
            pb_th.rotation_euler = (math.radians(-88.0), 0.0, side_sign * math.radians(5.0))
        if f"Shin_{tag}" in arm.pose.bones:
            pb_sh = arm.pose.bones[f"Shin_{tag}"]
            pb_sh.rotation_mode = "XYZ"
            pb_sh.rotation_euler = (math.radians(+88.0), 0.0, 0.0)
        if f"Foot_{tag}" in arm.pose.bones:
            pb_ft = arm.pose.bones[f"Foot_{tag}"]
            pb_ft.rotation_mode = "XYZ"
            pb_ft.rotation_euler = (0.0, 0.0, 0.0)

    bpy.context.view_layer.update()

    # Pose arms cleanly onto the table rim via 2-bone IK
    rx, ry, rz = sp["rest_wrist"]
    ex, ey, ez = sp["rest_elbow_hint"]
    for side_sign, tag in ((+1.0, "L"), (-1.0, "R")):
        targ_wr = Vector((side_sign * rx, ry, rz))
        pole_el = Vector((side_sign * ex, ey, ez))
        hand_dir = Vector((-side_sign * 0.28, -0.14, 0.95)).normalized()
        _solve_arm_ik_pose(arm, tag, targ_wr, pole_el, hand_dir)

    # Stress-test Deadpan Shiba's Head yaw (-28 deg) & pitch (+14 deg) seated to verify ZERO snout/nose stretching!
    if sp["name"] == "deadpan-shiba" and "Head" in arm.pose.bones:
        pb_hd = arm.pose.bones["Head"]
        pb_hd.rotation_mode = "XYZ"
        pb_hd.rotation_euler = (math.radians(14.0), math.radians(-28.0), 0.0)

    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def render_qa_sheets(output_dir, revolver_glb, chair_glb, table_glb, fp_arm_glb, qa_dir, tmp_dir, specs):
    os.makedirs(qa_dir, exist_ok=True)
    gold = (224, 180, 86)
    seated_specs = [sp for sp in specs if sp["name"] != "landlord-owl"][:4]

    # =======================================================================
    # SHEET 1: FULL-BODY STANDING LINEUP QA (`rig_lineup_qa.png`)
    #          Row 1 = All 4 Playable Characters + Landlord Owl Standing Front (Y=0.0m Floor!)
    #          Row 2 = Back 3/4 Standing View (verifying full-body backs, silhouettes & grounded soles)
    # =======================================================================
    p_stand_front = os.path.join(tmp_dir, "qa_stand_front.png")
    p_stand_back = os.path.join(tmp_dir, "qa_stand_back.png")

    for view_tag, out_p, rot_z_deg in (("front", p_stand_front, 0.0), ("back", p_stand_back, 155.0)):
        scene = _setup_qa_scene(1920, 680, samples=24)
        _add_area_light(scene, "Key", (0.8, -5.2, 3.6), (0, 0, 0.95), 2200.0, (1.0, 0.91, 0.78), 3.0)
        _add_area_light(scene, "Fill", (-5.0, -3.0, 2.2), (0, 0, 0.95), 880.0, (0.82, 0.90, 1.0), 3.4)
        _add_area_light(scene, "Rim", (4.5, 3.4, 2.8), (0, 0, 1.10), 1150.0, (1.0, 0.78, 0.48), 2.6)

        # Ground floor plank stage at exact Y = 0.0m (Blender Z = 0.0m) + height ruler bars at 0.5/1.0/1.5/1.8m
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, -0.02))
        floor = bpy.context.active_object
        floor.scale = (7.2, 3.2, 0.04)
        floor.data.materials.append(make_simple_material("QAFloorWood", (0.14, 0.09, 0.06), 0.72, 0.0))

        ruler_mat = make_simple_material("QARulerGold", (0.68, 0.52, 0.24), 0.55, 0.2)
        for h_m in (0.50, 1.00, 1.50, 1.80):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.85, h_m))
            bar = bpy.context.active_object
            bar.scale = (6.4, 0.015, 0.008)
            bar.data.materials.append(ruler_mat)

        spacing = 1.02
        for idx, sp in enumerate(specs):
            glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
            if not os.path.exists(glb_p):
                continue
            x_off = (idx - (len(specs) - 1) * 0.5) * spacing
            if sp["name"] == "landlord-owl":
                x_off += 0.16  # Subtle visual separation between 4 playable lineup & landlord-owl
            arm, _ = _import_rigged(glb_p)
            arm.location = Vector((x_off, 0.0, 0.0))
            arm.rotation_mode = "XYZ"
            arm.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))

        bpy.context.view_layer.update()
        _add_camera(scene, f"CamLineup_{view_tag}", (0.0, -6.9, 1.04), (0.0, 0.0, 0.88), lens=38.0)
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)

    s_lineup = Image.new("RGB", (1920, 1360), (14, 11, 10))
    s_lineup.paste(Image.open(p_stand_front).convert("RGB"), (0, 0))
    s_lineup.paste(Image.open(p_stand_back).convert("RGB"), (0, 680))
    dl = ImageDraw.Draw(s_lineup)
    dl.line([(0, 680), (1920, 680)], fill=gold, width=3)
    dl.rectangle([(10, 8), (1380, 32)], fill=(18, 14, 12))
    dl.text((16, 13), "FULL-BODY STANDING LINEUP (Y=0.0m FLOOR | RULERS: 0.5m / 1.0m / 1.5m / 1.8m) — DON-PORKY (1.58m) | CLUCKY (1.78m) | MADAME-FOXY (1.66m) | DEADPAN-SHIBA (1.56m)  ||  LANDLORD-OWL (1.72m)", fill=gold)
    dl.rectangle([(10, 688), (620, 712)], fill=(18, 14, 12))
    dl.text((16, 693), "BACK 3/4 FULL-BODY CHECK (Clean Silhouettes, Grounded Shoes, Zero Artifacts)", fill=gold)
    lineup_path = os.path.join(qa_dir, "rig_lineup_qa.png")
    s_lineup.save(lineup_path, "PNG")
    print(f"[OK] Saved {lineup_path}")

    # =======================================================================
    # SHEET 2: SEATED TABLETOP CHECK (`rig_seated_qa.png`)
    #          All 4 Playable Characters Posed SEATED via Rig Contract (Thigh -88, Shin +88, Arm IK)
    #          inside saloon_chair.glb + tavern_table.glb Rim (y=0.909m)
    #          Row 1 = Front 3/4 Tabletop View | Row 2 = Side Profile Knee/Chair/Rim Cutaway!
    # =======================================================================
    p_chair_front = os.path.join(tmp_dir, "qa_chair_front.png")

    scene = _setup_qa_scene(1920, 620, samples=24)
    _add_area_light(scene, "Key", (0.5, -4.4, 3.4), (0, 0, 1.0), 1700.0, (1.0, 0.89, 0.74), 2.4)
    _add_area_light(scene, "Fill", (-4.4, -2.6, 2.0), (0, 0, 1.0), 680.0, (0.82, 0.90, 1.0), 3.0)
    _add_area_light(scene, "Rim", (4.0, 3.0, 2.8), (0, 0, 1.1), 850.0, (1.0, 0.76, 0.46), 2.2)

    spacing = 1.14
    for idx, sp in enumerate(seated_specs):
        glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
        if not os.path.exists(glb_p):
            continue
        x_off = (idx - (len(seated_specs) - 1) * 0.5) * spacing
        if chair_glb and os.path.exists(chair_glb):
            for co in _import_prop_roots(chair_glb):
                co.rotation_mode = "XYZ"
                co.rotation_euler = (0.0, 0.0, -math.pi * 0.5)
                if sp["name"] == "don-porky":
                    co.location = Vector((x_off, 0.095, -0.035))
                    co.scale = Vector((1.14, 1.10, 1.02))
                elif sp["name"] == "deadpan-shiba":
                    co.location = Vector((x_off, 0.065, -0.035))
                    co.scale = Vector((1.06, 1.04, 1.00))
                else:
                    co.location = Vector((x_off, 0.04, -0.035))
        arm, _ = _import_rigged(glb_p)
        arm.location = Vector((x_off, 0.0, 0.0))
        _pose_character_seated(arm, sp)

    # Reference table rim bar at z=+0.288m (Bl y=-0.288), y_local=0.874m (world 0.909m - 0.035m)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.348, 0.854))
    rim_bar = bpy.context.active_object
    rim_bar.scale = (5.2, 0.12, 0.040)
    rim_bar.data.materials.append(make_simple_material("QATableRim", (0.28, 0.12, 0.07), 0.45, 0.05))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.68, 0.855))
    felt_bar = bpy.context.active_object
    felt_bar.scale = (5.2, 0.56, 0.020)
    felt_bar.data.materials.append(make_simple_material("QATableFelt", (0.04, 0.22, 0.12), 0.94, 0.0))

    bpy.context.view_layer.update()
    _add_camera(scene, "CamChairF", (0.0, -5.0, 1.52), (0.0, 0.0, 0.92), lens=44.0)
    scene.render.filepath = p_chair_front
    bpy.ops.render.render(write_still=True)

    # Row 2: 4 Side-Profile Cutaway Tiles showing full knee bend + saloon_chair + actual tavern_table.glb!
    tile_w, tile_h = 480, 560
    side_strip = Image.new("RGB", (tile_w * len(seated_specs), tile_h), (14, 11, 10))
    for idx, sp in enumerate(seated_specs):
        glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
        if not os.path.exists(glb_p):
            continue
        scene = _setup_qa_scene(tile_w, tile_h, samples=22)
        _add_area_light(scene, "Key", (-2.6, -1.6, 2.5), (0, -0.1, 0.85), 760.0, (1.0, 0.89, 0.74), 1.8)
        _add_area_light(scene, "Fill", (-2.0, 2.2, 1.8), (0, 0.0, 0.85), 340.0, (0.82, 0.90, 1.0), 2.0)
        if chair_glb and os.path.exists(chair_glb):
            for co in _import_prop_roots(chair_glb):
                co.rotation_mode = "XYZ"
                co.rotation_euler = (0.0, 0.0, -math.pi * 0.5)
                if sp["name"] == "don-porky":
                    co.location = Vector((0.0, 0.095, -0.035))
                    co.scale = Vector((1.14, 1.10, 1.02))
                elif sp["name"] == "deadpan-shiba":
                    co.location = Vector((0.0, 0.065, -0.035))
                    co.scale = Vector((1.06, 1.04, 1.00))
                else:
                    co.location = Vector((0.0, 0.04, -0.035))
        if table_glb and os.path.exists(table_glb):
            for to in _import_prop_roots(table_glb):
                to.location = Vector((0.0, -1.548, -0.035))
        arm, _ = _import_rigged(glb_p)
        arm.location = Vector((0.0, 0.0, 0.0))
        _pose_character_seated(arm, sp)
        bpy.context.view_layer.update()
        _add_camera(scene, "CamSide", (-2.50, -0.35, 0.95), (0.0, -0.10, 0.78), lens=46.0)
        tp = os.path.join(tmp_dir, f"qa_side_{idx}.png")
        scene.render.filepath = tp
        bpy.ops.render.render(write_still=True)
        side_strip.paste(Image.open(tp).convert("RGB"), (idx * tile_w, 0))

    s1 = Image.new("RGB", (1920, 620 + tile_h), (14, 11, 10))
    s1.paste(Image.open(p_chair_front).convert("RGB"), (0, 0))
    s1.paste(side_strip, (0, 620))
    d1 = ImageDraw.Draw(s1)
    d1.line([(0, 620), (1920, 620)], fill=gold, width=3)
    d1.rectangle([(10, 8), (1240, 30)], fill=(18, 14, 12))
    d1.text((16, 12), "SEATED CHECK (Thigh=-88 deg, Shin=+88 deg, Arm IK y>0.92m) IN SALOON_CHAIR + TAVERN_TABLE RIM (y=0.909m) | CLEAN KNEE BEND & ZERO CLIPPING", fill=gold)
    for idx, sp in enumerate(seated_specs):
        lx = idx * tile_w
        if idx > 0:
            d1.line([(lx, 620), (lx, 620 + tile_h)], fill=gold, width=2)
        d1.rectangle([(lx + 8, 628), (lx + 260, 650)], fill=(18, 14, 12))
        d1.text((lx + 14, 632), f"SIDE KNEE CUTAWAY: {sp['name']}", fill=gold)
    seated_path = os.path.join(qa_dir, "rig_seated_qa.png")
    s1.save(seated_path, "PNG")
    print(f"[OK] Saved {seated_path}")

    # =======================================================================
    # SHEET 3: 5 Characters x 8 Facial Expressions (`rig_expressions_qa.png`)
    # =======================================================================
    expr_cols = ["neutral", "blink", "shock", "smirk", "jaw_open", "angry", "panic", "dead"]
    n_cols = len(expr_cols)
    et_w, et_h = 260, 280
    row_w = et_w * n_cols
    s2 = Image.new("RGB", (row_w, et_h * len(specs)), (14, 11, 10))
    d2 = ImageDraw.Draw(s2)

    for r_idx, sp in enumerate(specs):
        glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
        if not os.path.exists(glb_p):
            continue
        scene = _setup_qa_scene(row_w, et_h, samples=18)
        spacing_x = 0.64
        hz = 1.36
        for c_idx, ename in enumerate(expr_cols):
            arm, meshes = _import_rigged(glb_p)
            arm.location = ((c_idx - (n_cols - 1) * 0.5) * spacing_x, 0.0, 0.0)
            arm.rotation_mode = "XYZ"
            arm.rotation_euler = (0.0, 0.0, math.radians(-12.0))
            _set_shape_key(meshes, "" if ename == "neutral" else ename)
            if c_idx == 0:
                hb = arm.data.bones.get("Head")
                if hb:
                    hz = hb.head_local.z + 0.42 * (sp["standing_height"] - hb.head_local.z)

        _add_area_light(scene, "Key", (0.4, -2.6, hz + 0.9), (0, 0, hz), 920.0, (1.0, 0.90, 0.76), 3.6)
        _add_area_light(scene, "Fill", (-3.2, -1.8, hz + 0.2), (0, 0, hz), 360.0, (0.82, 0.90, 1.0), 3.8)
        _add_area_light(scene, "Rim", (0.0, 2.4, hz + 0.8), (0, 0, hz), 620.0, (1.0, 0.78, 0.48), 3.6)

        cd = bpy.data.cameras.new("CamExprRow")
        cd.type = "ORTHO"
        cd.ortho_scale = spacing_x * n_cols
        co = bpy.data.objects.new("CamExprRow", cd)
        scene.collection.objects.link(co)
        co.location = (0.0, -2.5, hz)
        co.rotation_euler = (math.radians(90.0), 0.0, 0.0)
        scene.camera = co

        bpy.context.view_layer.update()
        row_p = os.path.join(tmp_dir, f"expr_row_{r_idx}.png")
        scene.render.filepath = row_p
        bpy.ops.render.render(write_still=True)
        s2.paste(Image.open(row_p).convert("RGB"), (0, r_idx * et_h))

        for c_idx, ename in enumerate(expr_cols):
            lx = c_idx * et_w
            ly = r_idx * et_h
            d2.rectangle([(lx + 4, ly + 4), (lx + 185, ly + 22)], fill=(16, 12, 10))
            d2.text((lx + 8, ly + 7), f"{sp['name']} | {ename}", fill=gold)
            if c_idx > 0:
                d2.line([(lx, ly), (lx, ly + et_h)], fill=(60, 48, 30), width=1)
        if r_idx > 0:
            d2.line([(0, r_idx * et_h), (row_w, r_idx * et_h)], fill=gold, width=2)

    expr_path = os.path.join(qa_dir, "rig_expressions_qa.png")
    s2.save(expr_path, "PNG")
    print(f"[OK] Saved {expr_path}")

    if not (fp_arm_glb and os.path.exists(fp_arm_glb)):
        return

    # =======================================================================
    # SHEET 3: Right-Hand `grip_r=1.0` Holding `revolver.glb` (0.84x) at Temple
    #          Row 1 = 4 Players Temple Aim | Row 2 = Right-Hand Fist Closeups!
    # =======================================================================
    gt_w, gt_h = 480, 520
    s3 = Image.new("RGB", (gt_w * len(seated_specs), gt_h * 2), (14, 11, 10))
    d3 = ImageDraw.Draw(s3)

    for idx, sp in enumerate(seated_specs):
        glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
        if not os.path.exists(glb_p):
            continue
        scene = _setup_qa_scene(gt_w, gt_h, samples=24)
        arm, meshes = _import_rigged(glb_p)
        _set_shape_keys(meshes, {"panic": 0.85, "grip_r": 1.0})

        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="POSE")
        head_g = bl_to_gltf(arm.data.bones["Head"].head_local)
        pb_h = arm.pose.bones["Head"]
        pb_h.rotation_mode = "XYZ"
        pb_h.rotation_euler = (math.radians(-4.0), math.radians(14.0), math.radians(-10.0))

        # Per-character temple wrist & aim vector with generous tusk/glasses/snout clearance!
        # Note: revolver barrel sits ~0.074m above grip center and muzzle extends ~0.25m from wrist along Hand_R +Y!
        if sp["name"] == "don-porky":
            wr_t = Vector((-0.46, head_g.y + 0.02, 0.25))
            el_p = Vector((-0.60, head_g.y - 0.18, 0.14))
            aim_t = Vector((-0.14, head_g.y + 0.14, 0.06))
        elif sp["name"] == "deadpan-shiba":
            wr_t = Vector((-0.40, head_g.y + 0.01, 0.24))
            el_p = Vector((-0.54, head_g.y - 0.18, 0.14))
            aim_t = Vector((-0.13, head_g.y + 0.12, 0.05))
        else:
            wr_t = Vector((-0.37, head_g.y + 0.01, 0.23))
            el_p = Vector((-0.50, head_g.y - 0.18, 0.14))
            aim_t = Vector((-0.12, head_g.y + 0.12, 0.05))

        hand_aim = (aim_t - wr_t).normalized()
        _solve_arm_ik_pose(arm, "R", wr_t, el_p, hand_aim)
        # Align Hand_R roll so its +Z (thumb/barrel-up) stays cleanly UP!
        bpy.context.view_layer.update()
        pb_hr = arm.pose.bones["Hand_R"]
        cur_y = (pb_hr.matrix.to_3x3() @ Vector((0, 1, 0))).normalized()
        up_bl = Vector((0, 0, 1))
        z_goal = (up_bl - cur_y * up_bl.dot(cur_y)).normalized()
        x_goal = cur_y.cross(z_goal).normalized()
        m_goal = Matrix((x_goal, cur_y, z_goal)).transposed().to_4x4()
        m_goal.translation = pb_hr.matrix.translation
        pb_hr.matrix = m_goal
        bpy.context.view_layer.update()
        bpy.ops.object.mode_set(mode="OBJECT")

        # Mount revolver.glb (0.84x scale) directly into Hand_R's standardized palm grip pocket!
        # In Hand_R local frame (+Y fingers, +Z up/thumb, -X inward palm):
        #   Revolver +Z (barrel) -> Hand_R +Y, Revolver +Y (up) -> Hand_R +Z, Revolver +X (left) -> Hand_R -X
        #   Grip center of revolver (0.84x) is at (0, -0.074, -0.105) -> shift revolver by (+0.0, +0.074, +0.105) inside pivot!
        if revolver_glb and os.path.exists(revolver_glb):
            pb_mat_world = arm.matrix_world @ arm.pose.bones["Hand_R"].matrix
            # In Blender bone space: X=bone+X, Y=bone+Y, Z=bone+Z!
            pocket_bl_bone = Vector((HAND_R_GRIP_POCKET_LOCAL[0], HAND_R_GRIP_POCKET_LOCAL[1], HAND_R_GRIP_POCKET_LOCAL[2]))
            pivot_world = pb_mat_world @ pocket_bl_bone
            # Map glTF revolver (imported into Blender as Bl +X=glTF+X, Bl -Y=glTF+Z, Bl +Z=glTF+Y):
            # Desired world basis of revolver object in Blender:
            #   Rev Bl +X (=glTF+X left)  -> Bone -X
            #   Rev Bl -Y (=glTF+Z fwd)   -> Bone +Y  =>  Rev Bl +Y -> Bone -Y
            #   Rev Bl +Z (=glTF+Y up)    -> Bone +Z
            bx = (pb_mat_world.to_3x3() @ Vector((1, 0, 0))).normalized()
            by = (pb_mat_world.to_3x3() @ Vector((0, 1, 0))).normalized()
            bz = (pb_mat_world.to_3x3() @ Vector((0, 0, 1))).normalized()
            rev_rot_bl = Matrix((-bx, -by, bz)).transposed().to_4x4()
            # Offset revolver in its own local Blender coords so rosewood grip sits inside palm pocket!
            rev_grip_off_bl = gltf_to_bl((0.0, 0.088 * 0.84, 0.125 * 0.84))
            rev_mat = Matrix.Translation(pivot_world) @ rev_rot_bl @ Matrix.Translation(rev_grip_off_bl) @ Matrix.Scale(0.84, 4)
            for ro in _import_prop_roots(revolver_glb):
                ro.matrix_world = rev_mat @ ro.matrix_world

        bpy.context.view_layer.update()
        # Lighting centered around head & right hand
        hz = head_g.y + 0.05
        _add_area_light(scene, "Key", (-1.6, -2.0, hz + 0.9), (0, 0, hz), 540.0, (1.0, 0.89, 0.74), 1.4)
        _add_area_light(scene, "Fill", (1.6, -1.6, hz + 0.4), (0, 0, hz), 240.0, (0.82, 0.90, 1.0), 1.6)
        _add_area_light(scene, "Rim", (0.2, 2.0, hz + 0.8), (0, 0, hz), 380.0, (1.0, 0.76, 0.46), 1.4)

        # Row 1: Front-right 3/4 Temple Aim shot (shows full revolver profile + curled fist + clear temple gap!)
        _add_camera(scene, "CamTemple", (-0.32, -1.55, hz + 0.14), (-0.12, -0.06, hz + 0.05), lens=44.0)
        p_t = os.path.join(tmp_dir, f"qa_temple_{idx}.png")
        scene.render.filepath = p_t
        bpy.ops.render.render(write_still=True)
        s3.paste(Image.open(p_t).convert("RGB"), (idx * gt_w, 0))

        # Row 2: Front-side 3/4 closeup on Right-Hand `grip_r=1.0` fist wrapping rosewood grip + barrel aimed at temple!
        hand_w = (arm.matrix_world @ arm.pose.bones["Hand_R"].matrix) @ Vector((0.0, 0.06, 0.03))
        _add_camera(scene, "CamHandCU", hand_w + Vector((0.06, -0.58, 0.08)), hand_w + Vector((0.05, 0.02, 0.04)), lens=52.0)
        p_c = os.path.join(tmp_dir, f"qa_handcu_{idx}.png")
        scene.render.filepath = p_c
        bpy.ops.render.render(write_still=True)
        s3.paste(Image.open(p_c).convert("RGB"), (idx * gt_w, gt_h))

        lx = idx * gt_w
        if idx > 0:
            d3.line([(lx, 0), (lx, gt_h * 2)], fill=gold, width=2)
        d3.rectangle([(lx + 8, 8), (lx + 340, 30)], fill=(18, 14, 12))
        d3.text((lx + 14, 12), f"TEMPLE AIM + grip_r=1.0: {sp['name']}", fill=gold)
        d3.rectangle([(lx + 8, gt_h + 8), (lx + 340, gt_h + 30)], fill=(18, 14, 12))
        d3.text((lx + 14, gt_h + 12), f"HAND GRIP CLOSEUP: {sp['name']}", fill=gold)
    d3.line([(0, gt_h), (gt_w * len(seated_specs), gt_h)], fill=gold, width=3)
    grip_path = os.path.join(qa_dir, "qa_grip_revolver_temple.png")
    s3.save(grip_path, "PNG")
    print(f"[OK] Saved {grip_path}")

    # =======================================================================
    # SHEET 4: `fp_revolver_arm.glb` + `revolver.glb` (0.84x) 3-Angle Closeup!
    #          Left = Trigger Finger Side | Center = Thumb/Fingers Side | Right = FP POV!
    # =======================================================================
    fp_w, fp_h = 640, 560
    s4 = Image.new("RGB", (fp_w * 3, fp_h), (14, 11, 10))
    d4 = ImageDraw.Draw(s4)

    scene = _setup_qa_scene(fp_w, fp_h, samples=32)
    _add_area_light(scene, "Key", (-0.80, -0.70, 0.90), (0, -0.05, 0.04), 120.0, (1.0, 0.89, 0.74), 0.75)
    _add_area_light(scene, "Fill", (0.85, -0.60, 0.50), (0, -0.05, 0.04), 65.0, (0.82, 0.90, 1.0), 0.95)
    _add_area_light(scene, "Rim", (0.15, 0.90, 0.75), (0, -0.05, 0.04), 95.0, (1.0, 0.76, 0.45), 0.65)

    fp_scale = 0.84
    if os.path.exists(fp_arm_glb):
        for ao in _import_prop_roots(fp_arm_glb):
            ao.scale = Vector((fp_scale, fp_scale, fp_scale))
    if revolver_glb and os.path.exists(revolver_glb):
        mount_bl = gltf_to_bl(REVOLVER_GRIP_MOUNT_OFFSET) * fp_scale
        for ro in _import_prop_roots(revolver_glb):
            ro.scale = Vector((fp_scale, fp_scale, fp_scale))
            ro.location = ro.location * fp_scale + mount_bl
    bpy.context.view_layer.update()

    fp_views = [
        ("1. RIGHT SIDE (Trigger Finger Inside Guard)", (-0.44, -0.04, 0.04), (0.0, -0.05, 0.03), 55.0),
        ("2. LEFT SIDE (Thumb on Recoil Shield + Grip Wrap)", (0.44, -0.04, 0.05), (0.0, -0.05, 0.03), 55.0),
        ("3. FIRST-PERSON POV (Sleeve Extends Off-Camera)", (0.18, 0.36, 0.14), (-0.02, -0.10, 0.02), 36.0),
    ]
    for vi, (label, cloc, ctgt, clens) in enumerate(fp_views):
        _add_camera(scene, f"CamFP_{vi}", cloc, ctgt, lens=clens)
        vp = os.path.join(tmp_dir, f"qa_fp_{vi}.png")
        scene.render.filepath = vp
        bpy.ops.render.render(write_still=True)
        s4.paste(Image.open(vp).convert("RGB"), (vi * fp_w, 0))
        lx = vi * fp_w
        if vi > 0:
            d4.line([(lx, 0), (lx, fp_h)], fill=gold, width=3)
        d4.rectangle([(lx + 10, 10), (lx + 460, 32)], fill=(18, 14, 12))
        d4.text((lx + 16, 14), label, fill=gold)

    fp_path = os.path.join(qa_dir, "qa_fp_revolver_arm.png")
    s4.save(fp_path, "PNG")
    print(f"[OK] Saved {fp_path}")


def _find_imported_node_by_prefix(objs, prefix):
    for o in objs:
        if o.name == prefix or o.name.startswith(prefix + "."):
            return o
    return None


def render_fp_social_qa(output_dir, whiskey_glb, cigar_glb, qa_dir, tmp_dir):
    """
    Render high-res Cycles verification sheets for:
      (1) `qa_fp_drink_crystal.png`: standalone diamond-cut crystal whiskey_glass.glb +
          fp_drink_arm.glb gripping it (closeup + First-Person POV)
      (2) `qa_fp_cigar_vpinch.png`: standalone hero lit_cigar.glb +
          fp_cigar_arm.glb mafia V-pinch gripping it (closeup + First-Person POV)
    """
    os.makedirs(qa_dir, exist_ok=True)
    gold = (224, 180, 86)
    pw, ph = 640, 560

    # --- Sheet A: Crystal Whiskey Glass + FP Drink Arm ---
    fp_drink_glb = os.path.join(output_dir, "fp_drink_arm.glb")
    if whiskey_glb and os.path.exists(whiskey_glb):
        sheet_d = Image.new("RGB", (pw * 3, ph), (14, 11, 10))
        dd = ImageDraw.Draw(sheet_d)

        # Panel 1: Standalone Diamond-Cut Crystal Whiskey Glass Hero Closeup
        scene = _setup_qa_scene(pw, ph, samples=40)
        scene.cycles.transmission_bounces = 8
        scene.cycles.transparent_max_bounces = 8
        _add_area_light(scene, "Key", (-0.35, -0.45, 0.55), (0, 0, 0.055), 42.0, (1.0, 0.90, 0.74), 0.35)
        _add_area_light(scene, "Fill", (0.45, -0.35, 0.30), (0, 0, 0.055), 22.0, (0.82, 0.91, 1.0), 0.45)
        _add_area_light(scene, "Rim", (0.10, 0.45, 0.35), (0, 0, 0.055), 55.0, (1.0, 0.78, 0.44), 0.30)
        # Emerald felt tabletop pedestal underneath coaster
        bpy.ops.mesh.primitive_cylinder_add(radius=0.35, depth=0.02, location=(0, 0, -0.01))
        ped = bpy.context.active_object
        ped.data.materials.append(make_simple_material("QAFeltPad", (0.04, 0.16, 0.10), 0.92, 0.0))
        _import_prop_roots(whiskey_glb)
        bpy.context.view_layer.update()
        _add_camera(scene, "CamGlassHero", (0.14, -0.24, 0.155), (0.0, 0.0, 0.055), lens=55.0)
        p1 = os.path.join(tmp_dir, "qa_glass_hero.png")
        scene.render.filepath = p1
        bpy.ops.render.render(write_still=True)
        sheet_d.paste(Image.open(p1).convert("RGB"), (0, 0))

        # Panels 2 & 3: fp_drink_arm.glb gripping whiskey_glass.glb via ACTUAL exported GlassMount!
        if os.path.exists(fp_drink_glb):
            scene = _setup_qa_scene(pw, ph, samples=36)
            scene.cycles.transmission_bounces = 8
            scene.cycles.transparent_max_bounces = 8
            _add_area_light(scene, "Key", (-0.65, -0.65, 0.80), (0.01, -0.05, 0.02), 105.0, (1.0, 0.89, 0.74), 0.65)
            _add_area_light(scene, "Fill", (0.75, -0.55, 0.45), (0.01, -0.05, 0.02), 55.0, (0.82, 0.90, 1.0), 0.85)
            _add_area_light(scene, "Rim", (0.12, 0.80, 0.65), (0.01, -0.05, 0.02), 95.0, (1.0, 0.76, 0.46), 0.55)

            before = set(bpy.context.scene.objects)
            bpy.ops.import_scene.gltf(filepath=fp_drink_glb)
            arm_objs = [o for o in bpy.context.scene.objects if o not in before]
            mount = _find_imported_node_by_prefix(arm_objs, "GlassMount")
            bpy.context.view_layer.update()
            mount_mat = mount.matrix_world.copy() if mount else Matrix.Translation(gltf_to_bl(GLASS_MOUNT_OFFSET))

            for go in _import_prop_roots(whiskey_glb):
                go.matrix_world = mount_mat @ go.matrix_world
            bpy.context.view_layer.update()

            # Panel 2: Front-Left Closeup showing gloved fingers & thumb hugging crystal facets (zero clip!)
            _add_camera(scene, "CamDrinkCU", (0.28, -0.26, 0.14), (0.01, -0.05, 0.015), lens=55.0)
            p2 = os.path.join(tmp_dir, "qa_drink_cu.png")
            scene.render.filepath = p2
            bpy.ops.render.render(write_still=True)
            sheet_d.paste(Image.open(p2).convert("RGB"), (pw, 0))

            # Panel 3: First-Person POV (looking from player eye behind-left toward raised crystal glass + sleeve!)
            _add_camera(scene, "CamDrinkPOV", (0.16, 0.34, 0.17), (-0.01, -0.07, 0.01), lens=36.0)
            p3 = os.path.join(tmp_dir, "qa_drink_pov.png")
            scene.render.filepath = p3
            bpy.ops.render.render(write_still=True)
            sheet_d.paste(Image.open(p3).convert("RGB"), (pw * 2, 0))

        labels_d = [
            "1. CRYSTAL WHISKEY GLASS (Diamond Facets + Bourbon + Ice + Brass Coaster)",
            "2. FP_DRINK_ARM GRIP CLOSEUP (Gloved Fingers & Thumb via GlassMount)",
            "3. FIRST-PERSON DRINK POV (Crystal Glass + Glove + Cuff + Pinstripe Sleeve)",
        ]
        for vi, lbl in enumerate(labels_d):
            lx = vi * pw
            if vi > 0:
                dd.line([(lx, 0), (lx, ph)], fill=gold, width=3)
            dd.rectangle([(lx + 8, 8), (lx + 610, 30)], fill=(18, 14, 12))
            dd.text((lx + 14, 12), lbl, fill=gold)
        drink_qa_path = os.path.join(qa_dir, "qa_fp_drink_crystal.png")
        sheet_d.save(drink_qa_path, "PNG")
        print(f"[OK] Saved {drink_qa_path}")

    # --- Sheet B: Hero Lit Cigar + FP Cigar Arm V-Pinch ---
    fp_cigar_glb = os.path.join(output_dir, "fp_cigar_arm.glb")
    if cigar_glb and os.path.exists(cigar_glb):
        sheet_c = Image.new("RGB", (pw * 3, ph), (14, 11, 10))
        dc = ImageDraw.Draw(sheet_c)

        # Panel 1: Standalone Hero Lit Cigar Closeup (Maduro wrapper, Art-Deco band, jagged ash, glowing EmberTip!)
        scene = _setup_qa_scene(pw, ph, samples=40)
        _add_area_light(scene, "Key", (-0.28, -0.32, 0.42), (0, -0.01, 0.0), 34.0, (1.0, 0.90, 0.74), 0.30)
        _add_area_light(scene, "Fill", (0.35, -0.25, 0.22), (0, -0.01, 0.0), 16.0, (0.82, 0.90, 1.0), 0.40)
        _add_area_light(scene, "Rim", (0.05, 0.38, 0.28), (0, -0.01, 0.0), 32.0, (1.0, 0.76, 0.44), 0.28)
        _import_prop_roots(cigar_glb)
        bpy.context.view_layer.update()
        _add_camera(scene, "CamCigarHero", (-0.19, -0.11, 0.095), (0.0, -0.010, 0.0), lens=58.0)
        c1 = os.path.join(tmp_dir, "qa_cigar_hero.png")
        scene.render.filepath = c1
        bpy.ops.render.render(write_still=True)
        sheet_c.paste(Image.open(c1).convert("RGB"), (0, 0))

        # Panels 2 & 3: fp_cigar_arm.glb gripping lit_cigar.glb via ACTUAL exported CigarMount!
        if os.path.exists(fp_cigar_glb):
            scene = _setup_qa_scene(pw, ph, samples=36)
            _add_area_light(scene, "Key", (-0.65, -0.65, 0.80), (0.0, -0.06, 0.02), 100.0, (1.0, 0.89, 0.74), 0.65)
            _add_area_light(scene, "Fill", (0.75, -0.55, 0.45), (0.0, -0.06, 0.02), 52.0, (0.82, 0.90, 1.0), 0.85)
            _add_area_light(scene, "Rim", (0.12, 0.80, 0.65), (0.0, -0.06, 0.02), 88.0, (1.0, 0.76, 0.46), 0.55)

            before = set(bpy.context.scene.objects)
            bpy.ops.import_scene.gltf(filepath=fp_cigar_glb)
            arm_objs = [o for o in bpy.context.scene.objects if o not in before]
            mount = _find_imported_node_by_prefix(arm_objs, "CigarMount")
            bpy.context.view_layer.update()
            mount_mat = mount.matrix_world.copy()
            for co in _import_prop_roots(cigar_glb):
                co.matrix_world = mount_mat @ co.matrix_world
            bpy.context.view_layer.update()

            # Panel 2: Closeup on Mafia V-Pinch (index & middle fingers cradling cigar shaft cleanly!)
            _add_camera(scene, "CamCigarCU", (-0.28, -0.26, 0.14), (0.0, -0.06, 0.02), lens=55.0)
            c2 = os.path.join(tmp_dir, "qa_cigar_cu.png")
            scene.render.filepath = c2
            bpy.ops.render.render(write_still=True)
            sheet_c.paste(Image.open(c2).convert("RGB"), (pw, 0))

            # Panel 3: First-Person Smoke POV (looking from player eye toward gloved V-pinch + glowing ember!)
            _add_camera(scene, "CamCigarPOV", (0.16, 0.34, 0.15), (-0.01, -0.07, 0.02), lens=36.0)
            c3 = os.path.join(tmp_dir, "qa_cigar_pov.png")
            scene.render.filepath = c3
            bpy.ops.render.render(write_still=True)
            sheet_c.paste(Image.open(c3).convert("RGB"), (pw * 2, 0))

        labels_c = [
            "1. HERO LIT CIGAR (Maduro Wrapper + Art-Deco Band + Ash + Glowing EmberTip)",
            "2. FP_CIGAR_ARM V-PINCH CLOSEUP (Index/Middle Pinch via CigarMount)",
            "3. FIRST-PERSON SMOKE POV (Mafia V-Pinch + Ember + Cuff + Pinstripe Sleeve)",
        ]
        for vi, lbl in enumerate(labels_c):
            lx = vi * pw
            if vi > 0:
                dc.line([(lx, 0), (lx, ph)], fill=gold, width=3)
            dc.rectangle([(lx + 8, 8), (lx + 620, 30)], fill=(18, 14, 12))
            dc.text((lx + 14, 12), lbl, fill=gold)
        cigar_qa_path = os.path.join(qa_dir, "qa_fp_cigar_vpinch.png")
        sheet_c.save(cigar_qa_path, "PNG")
        print(f"[OK] Saved {cigar_qa_path}")


def render_fp_emote_qa(output_dir, coin_glb, qa_dir, tmp_dir):
    """
    Render a 3x2 Cycles verification contact sheet (`qa_fp_emote_arms.png`) verifying:
      Row 1: `fp_point_arm.glb` (3/4 Hero Point + IndexTip | Side Fist-Slam Profile | First-Person Point POV)
      Row 2: `gold_coin.glb` Macro Closeup | `fp_coin_arm.glb` + ACTUAL `gold_coin.glb` on `CoinMount` | FP Coin-Flip POV
    """
    os.makedirs(qa_dir, exist_ok=True)
    gold = (224, 180, 86)
    pw, ph = 640, 480
    sheet = Image.new("RGB", (pw * 3, ph * 2), (14, 11, 10))
    draw = ImageDraw.Draw(sheet)

    fp_point_glb = os.path.join(output_dir, "fp_point_arm.glb")
    fp_coin_glb = os.path.join(output_dir, "fp_coin_arm.glb")

    # --- Row 1: fp_point_arm.glb ---
    if os.path.exists(fp_point_glb):
        scene = _setup_qa_scene(pw, ph, samples=32)
        _add_area_light(scene, "Key", (-0.65, -0.65, 0.80), (0.0, -0.04, 0.02), 105.0, (1.0, 0.89, 0.74), 0.65)
        _add_area_light(scene, "Fill", (0.75, -0.55, 0.45), (0.0, -0.04, 0.02), 55.0, (0.82, 0.90, 1.0), 0.85)
        _add_area_light(scene, "Rim", (0.12, 0.80, 0.65), (0.0, -0.04, 0.02), 92.0, (1.0, 0.76, 0.46), 0.55)

        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=fp_point_glb)
        arm_objs = [o for o in bpy.context.scene.objects if o not in before]
        tip_node = _find_imported_node_by_prefix(arm_objs, "IndexTip")
        bpy.context.view_layer.update()
        # Small glowing gold marker sphere right at IndexTip to verify fingertip alignment visually
        if tip_node is not None:
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.0045, location=tip_node.matrix_world.translation)
            dot = bpy.context.active_object
            dot.data.materials.append(make_simple_material("QATipMarker", (1.0, 0.82, 0.22), 0.15, 0.90))

        # Panel 1: Hero 3/4 Closeup of Accusatory Point
        _add_camera(scene, "CamPtHero", (0.28, -0.26, 0.14), (0.0, -0.04, 0.01), lens=52.0)
        p1 = os.path.join(tmp_dir, "qa_pt_hero.png")
        scene.render.filepath = p1
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(p1).convert("RGB"), (0, 0))

        # Panel 2: Side/Underside Fist Profile (verifying clean fist base for table slam)
        _add_camera(scene, "CamPtSide", (-0.34, -0.08, 0.04), (0.0, -0.03, 0.00), lens=52.0)
        p2 = os.path.join(tmp_dir, "qa_pt_side.png")
        scene.render.filepath = p2
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(p2).convert("RGB"), (pw, 0))

        # Panel 3: First-Person POV looking down pointing arm & sleeve
        _add_camera(scene, "CamPtPOV", (0.16, 0.34, 0.16), (-0.01, -0.07, 0.01), lens=36.0)
        p3 = os.path.join(tmp_dir, "qa_pt_pov.png")
        scene.render.filepath = p3
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(p3).convert("RGB"), (pw * 2, 0))

    # --- Row 2 Panel 1: Standalone gold_coin.glb Macro Closeup (flat + tilted edge) ---
    if coin_glb and os.path.exists(coin_glb):
        scene = _setup_qa_scene(pw, ph, samples=36)
        _add_area_light(scene, "Key", (-0.18, -0.22, 0.34), (0, 0, 0.01), 24.0, (1.0, 0.90, 0.72), 0.24)
        _add_area_light(scene, "Fill", (0.24, -0.18, 0.18), (0, 0, 0.01), 12.0, (0.82, 0.90, 1.0), 0.28)
        _add_area_light(scene, "Rim", (0.04, 0.26, 0.22), (0, 0, 0.01), 28.0, (1.0, 0.78, 0.42), 0.22)
        # Emerald felt base pad
        bpy.ops.mesh.primitive_cylinder_add(radius=0.14, depth=0.01, location=(0, 0, -0.005))
        pad = bpy.context.active_object
        pad.data.materials.append(make_simple_material("QACoinFelt", (0.035, 0.15, 0.09), 0.92, 0.0))
        # Left coin resting flat (showing obverse 8-point star + beaded ring)
        for co in _import_prop_roots(coin_glb):
            co.location = (-0.025, 0.0, 0.0032)
        # Right coin tilted 55 deg (showing 64-reed milled rim + reverse star!)
        for co in _import_prop_roots(coin_glb):
            co.location = (+0.025, 0.0, 0.0215)
            co.rotation_mode = "XYZ"
            co.rotation_euler = (math.radians(62.0), math.radians(-18.0), math.radians(24.0))
        bpy.context.view_layer.update()
        _add_camera(scene, "CamCoinMacro", (0.0, -0.115, 0.075), (0.0, 0.0, 0.012), lens=58.0)
        c1 = os.path.join(tmp_dir, "qa_coin_macro.png")
        scene.render.filepath = c1
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(c1).convert("RGB"), (0, ph))

    # --- Row 2 Panels 2 & 3: fp_coin_arm.glb + ACTUAL gold_coin.glb mounted on CoinMount ---
    if os.path.exists(fp_coin_glb):
        scene = _setup_qa_scene(pw, ph, samples=34)
        _add_area_light(scene, "Key", (-0.65, -0.65, 0.80), (-0.01, -0.05, 0.02), 105.0, (1.0, 0.89, 0.74), 0.65)
        _add_area_light(scene, "Fill", (0.75, -0.55, 0.45), (-0.01, -0.05, 0.02), 55.0, (0.82, 0.90, 1.0), 0.85)
        _add_area_light(scene, "Rim", (0.12, 0.80, 0.65), (-0.01, -0.05, 0.02), 95.0, (1.0, 0.76, 0.46), 0.55)

        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=fp_coin_glb)
        arm_objs = [o for o in bpy.context.scene.objects if o not in before]
        mount = _find_imported_node_by_prefix(arm_objs, "CoinMount")
        bpy.context.view_layer.update()
        mount_mat = mount.matrix_world.copy() if mount else Matrix.Translation(gltf_to_bl(COIN_MOUNT_OFFSET))
        if coin_glb and os.path.exists(coin_glb):
            for co in _import_prop_roots(coin_glb):
                co.matrix_world = mount_mat @ co.matrix_world
        bpy.context.view_layer.update()

        # Panel 5: Closeup showing coin resting flush on gloved thumb/index launch pad (zero clip/gap!)
        _add_camera(scene, "CamCoinCU", (0.24, -0.24, 0.14), (-0.01, -0.05, 0.02), lens=56.0)
        c2 = os.path.join(tmp_dir, "qa_coin_cu.png")
        scene.render.filepath = c2
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(c2).convert("RGB"), (pw, ph))

        # Panel 6: First-Person Coin-Flip POV
        _add_camera(scene, "CamCoinPOV", (0.16, 0.34, 0.16), (-0.01, -0.06, 0.015), lens=36.0)
        c3 = os.path.join(tmp_dir, "qa_coin_pov.png")
        scene.render.filepath = c3
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(c3).convert("RGB"), (pw * 2, ph))

    labels = [
        ("1. FP_POINT_ARM HERO 3/4 (IndexTip Gold Dot + Tight Fist)", 0, 0),
        ("2. FP_POINT_ARM SIDE FIST PROFILE (Clean Slam Base)", pw, 0),
        ("3. FP_POINT_ARM FIRST-PERSON POV (Sleeve + Cuff + Point)", pw * 2, 0),
        ("4. GOLD_COIN.GLB MACRO (44mm x 6mm, Milled Rim + Star)", 0, ph),
        ("5. FP_COIN_ARM + GOLD_COIN ON CoinMount (Zero Clip/Gap)", pw, ph),
        ("6. FP_COIN_ARM FIRST-PERSON POV (Cupped Palm + Coin)", pw * 2, ph),
    ]
    for lbl, lx, ly in labels:
        draw.rectangle([(lx + 8, ly + 8), (lx + 622, ly + 30)], fill=(18, 14, 12))
        draw.text((lx + 14, ly + 12), lbl, fill=gold)
    draw.line([(pw, 0), (pw, ph * 2)], fill=gold, width=3)
    draw.line([(pw * 2, 0), (pw * 2, ph * 2)], fill=gold, width=3)
    draw.line([(0, ph), (pw * 3, ph)], fill=gold, width=3)

    out_qa = os.path.join(qa_dir, "qa_fp_emote_arms.png")
    sheet.save(out_qa, "PNG")
    print(f"[OK] Saved {out_qa}")


def render_v35_closeup_qa(output_dir, qa_dir, tmp_dir, specs):
    """
    Render high-resolution 5-character closeup face & upper-torso PBR showcase
    under overhead warm speakeasy pendant lighting to verify:
      - Glossy eye catchlights / wet cornea & lens specular
      - True metallic gold tusks / brass monocle / buttons / brooch sheen
      - Velvety matte fur / feathers / wool pinstripe / velvet / trench coat detail!
    """
    os.makedirs(qa_dir, exist_ok=True)
    gold = (224, 180, 86)
    tw, th = 420, 520
    sheet = Image.new("RGB", (tw * len(specs), th), (14, 11, 10))
    draw = ImageDraw.Draw(sheet)

    for idx, sp in enumerate(specs):
        glb_p = os.path.join(output_dir, f"{sp['name']}.glb")
        if not os.path.exists(glb_p):
            continue
        scene = _setup_qa_scene(tw, th, samples=36)
        arm, _ = _import_rigged(glb_p)
        arm.rotation_mode = "XYZ"
        arm.rotation_euler = (0.0, 0.0, math.radians(-14.0))
        bpy.context.view_layer.update()

        hb = arm.data.bones.get("Head")
        hz = 0.5 * (hb.head_local.z + sp["standing_height"]) if hb else (sp["standing_height"] - 0.18)

        # Warm overhead tavern pendant key light (balanced moody exposure showing rich velvety PBR + crisp eye catchlights!)
        _add_area_light(scene, "PendantKey", (0.28, -1.15, hz + 0.62), (0.0, 0.0, hz), 82.0, (1.0, 0.88, 0.70), 0.42)
        _add_area_light(scene, "CoolFill", (-1.40, -0.95, hz + 0.12), (0.0, 0.0, hz), 26.0, (0.78, 0.88, 1.0), 1.20)
        _add_area_light(scene, "AmberRim", (0.95, 1.15, hz + 0.48), (0.0, 0.0, hz), 78.0, (1.0, 0.72, 0.36), 0.75)

        _add_camera(scene, "CamFaceCU", (0.14, -1.05, hz + 0.04), (0.0, 0.0, hz - 0.03), lens=64.0)
        tp = os.path.join(tmp_dir, f"qa_v35_cu_{idx}.png")
        scene.render.filepath = tp
        bpy.ops.render.render(write_still=True)
        sheet.paste(Image.open(tp).convert("RGB"), (idx * tw, 0))

        lx = idx * tw
        if idx > 0:
            draw.line([(lx, 0), (lx, th)], fill=gold, width=3)
        draw.rectangle([(lx + 8, 8), (lx + 380, 30)], fill=(18, 14, 12))
        draw.text((lx + 14, 12), f"v3.5 4K PBR CLOSEUP: {sp['name']}", fill=gold)

    out_p = os.path.join(qa_dir, "qa_v35_characters_closeup.png")
    sheet.save(out_p, "PNG")
    print(f"[OK] Saved {out_p}")


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------
def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-dir", default="tools/pipeline/raw_glb/characters")
    p.add_argument("--fallback-input-dir", default="")
    p.add_argument("--output-dir", default="godot/assets/models/rigged")
    p.add_argument("--revolver-glb", default="godot/assets/models/props/revolver.glb")
    p.add_argument("--whiskey-glb", default="godot/assets/models/props/whiskey_glass.glb")
    p.add_argument("--cigar-glb", default="godot/assets/models/props/lit_cigar.glb")
    p.add_argument("--coin-glb", default="godot/assets/models/props/gold_coin.glb")
    p.add_argument("--chair-glb", default="godot/assets/models/props/saloon_chair.glb")
    p.add_argument("--table-glb", default="godot/assets/models/props/tavern_table.glb")
    p.add_argument("--fp-arm-out", default="")
    p.add_argument("--qa-dir", default="/tmp/crooks_rig_qa")
    p.add_argument("--only", default="", help="Comma-separated character ids to process")
    p.add_argument("--yaw-deg", type=float, default=None, help="Override global yaw degrees for all Tripo inputs")
    p.add_argument("--skip-fp-arm", action="store_true", help="Skip rebuilding fp_revolver_arm.glb")
    p.add_argument("--build-fp-social", action="store_true", help="Build fp_drink_arm.glb & fp_cigar_arm.glb")
    p.add_argument("--only-fp-social", action="store_true", help="Only build fp_drink_arm.glb, fp_cigar_arm.glb & social QA")
    p.add_argument("--build-fp-emotes", action="store_true", help="Build fp_point_arm.glb & fp_coin_arm.glb")
    p.add_argument("--only-fp-emotes", action="store_true", help="Only build fp_point_arm.glb, fp_coin_arm.glb & emote QA")
    p.add_argument("--skip-qa", action="store_true")
    p.add_argument("--fast-qa", action="store_true", help="Render only closeup PBR + FP Drink/Cigar QA sheets")
    return p.parse_args(argv)


def main():
    args = parse_args()
    fp_arm_out = args.fp_arm_out or os.path.join(args.output_dir, "fp_revolver_arm.glb")
    fp_drink_out = os.path.join(args.output_dir, "fp_drink_arm.glb")
    fp_cigar_out = os.path.join(args.output_dir, "fp_cigar_arm.glb")
    fp_point_out = os.path.join(args.output_dir, "fp_point_arm.glb")
    fp_coin_out = os.path.join(args.output_dir, "fp_coin_arm.glb")

    specs = CHARACTER_SPECS
    if args.only.strip():
        wanted = {x.strip() for x in args.only.split(",") if x.strip()}
        specs = [s for s in CHARACTER_SPECS if s["name"] in wanted]
    if args.yaw_deg is not None:
        for sp in specs:
            if sp.get("yaw_fix_deg") is None:
                sp["yaw_fix_deg"] = float(args.yaw_deg)

    with tempfile.TemporaryDirectory(prefix="crooks_rig_v35_") as tmp_dir:
        report = {}
        only_fp_mode = args.only_fp_social or args.only_fp_emotes
        if not only_fp_mode:
            for sp in specs:
                report[sp["name"]] = process_character(sp, args.input_dir, args.output_dir, tmp_dir, fallback_input_dir=args.fallback_input_dir)
            if not args.skip_fp_arm:
                build_fp_revolver_arm(fp_arm_out, tmp_dir)

        if args.build_fp_social or args.only_fp_social:
            build_fp_drink_arm(fp_drink_out, tmp_dir)
            build_fp_cigar_arm(fp_cigar_out, tmp_dir)

        if args.build_fp_emotes or args.only_fp_emotes:
            report["fp_point_arm"] = build_fp_point_arm(fp_point_out, tmp_dir)
            report["fp_coin_arm"] = build_fp_coin_arm(fp_coin_out, tmp_dir)

        if not args.skip_qa and args.qa_dir:
            if args.build_fp_social or args.only_fp_social:
                render_fp_social_qa(args.output_dir, args.whiskey_glb, args.cigar_glb, args.qa_dir, tmp_dir)
            if args.build_fp_emotes or args.only_fp_emotes:
                render_fp_emote_qa(args.output_dir, args.coin_glb, args.qa_dir, tmp_dir)
            if not only_fp_mode:
                render_v35_closeup_qa(args.output_dir, args.qa_dir, tmp_dir, specs)
                if not args.fast_qa:
                    render_qa_sheets(
                        args.output_dir,
                        args.revolver_glb,
                        args.chair_glb,
                        args.table_glb,
                        fp_arm_out,
                        args.qa_dir,
                        tmp_dir,
                        specs,
                    )

        rep_path = os.path.join(args.qa_dir, "rig_report.json")
        os.makedirs(args.qa_dir, exist_ok=True)
        with open(rep_path, "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2)
        print(f"\n[DONE] Rigging pipeline complete. Report saved to {rep_path}")


if __name__ == "__main__":
    main()
