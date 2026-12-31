class_name TavernWorld
extends Node3D

signal deal_card_launched(card_index: int)
signal deal_card_landed(card_index: int)
signal lineup_prop_sfx(char_id: String, sfx_key: String)
signal lineup_vocal_cue(char_id: String, mood_key: String)

## Native Godot 4 Forward+ Speakeasy World for Crook's Bar:
## - Pure FPS mouse head-look (zero camera tug-of-war!)
## - Exact 2-bone analytical arm IK so ALL 4 rigged characters raise the Revolver, Crystal Glass, and Lit Cigar cleanly
## - Anti-ADHD Grounded Character Acting Architecture: calm 0.25-0.31 Hz breathing, critically-damped gaze springs,
##   one-at-a-time global table choreography with crisp 3-phase Ease-In -> Clean Hold -> Ease-Out beats, ZERO bobblehead jitter!
## - Poly Haven CC0 2K scanned PBR textures + real interior HDRI IBL lighting + Blender Victorian architecture

const TABLE_Y := 0.90
const TABLE_RIM_Y := 0.909
const EXPR_KEYS := ["blink", "shock", "smirk", "jaw_open", "angry", "panic", "dead", "grip_r"]

# Full-Body Character Rig Contract (synced with @model-3d #7):
# Standing rest pose: feet planted at Y=0.0m, centered X=0, facing +Z.
# Seated calibration for saloon_chair.glb (cushion world Y=0.44m, table rim world Y=0.909m).
const CHAR_STANDING_HEIGHTS := {
	"don-porky": 1.58,
	"clucky": 1.78,
	"madame-foxy": 1.66,
	"deadpan-shiba": 1.38,
	"landlord-owl": 1.72,
}
const SEATED_HIP_TARGET_Y := {
	"don-porky": 0.56,
	"clucky": 0.62,
	"madame-foxy": 0.61,
	"deadpan-shiba": 0.66,
}
const SEATED_Z_OFFSET := {
	"don-porky": 0.015,
	"clucky": 0.03,
	"madame-foxy": 0.05,
	"deadpan-shiba": 0.02,
}
# Seated resting wrists in seat-root space (clears 0.909m mahogany rim + forearm thickness cleanly; X is +Left, -Right)
const SEATED_REST_WRIST := {
	"don-porky": Vector3(0.350, 0.992, 0.365),
	"clucky": Vector3(0.270, 0.988, 0.370),
	"madame-foxy": Vector3(0.255, 0.978, 0.375),
	"deadpan-shiba": Vector3(0.325, 0.978, 0.335),
}

enum StagePreset {
	AMBIENT,      # Login screen: warm atmospheric tavern bar & table slow drift, ALL 4 standing lineup models HIDDEN
	HOME_HERO,    # Main Menu (HOME): ONLY the 1 selected hero character stands on right 62% open stage
	TABLE_WIDE,   # Lobby Hub (Room Browser): ALL 4 standing lineup models HIDDEN, elevated wide lit poker table
	ROOM_STAGE,   # Room Waiting Stage: ALL 4 seats visible at LOBBY_SLOT_TRANSFORMS[0..3], middle vertical band
	SEATED_FPS,   # Active match first-person seated at table
}

# Pre-Match 3D Stage Presets & Camera Framing Constants (calibrated for 1600x900 & 1280x720)
const AMBIENT_CAM_POS := Vector3(-1.42, 1.70, 2.38)
const AMBIENT_CAM_TARGET := Vector3(0.08, 1.00, -0.32)
const AMBIENT_CAM_FOV := 48.0

const HOME_HERO_CAM_POS := Vector3(-0.20, 1.10, 3.38)
const HOME_HERO_CAM_TARGET := Vector3(-0.08, 0.80, -0.18)
const HOME_HERO_CAM_FOV := 41.0
const HOME_HERO_CHAR_POS := Vector3(0.62, 0.0, -0.08)
const HOME_HERO_CHAR_ROT_Y := -0.34

const TABLE_WIDE_CAM_POS := Vector3(0.92, 2.18, 2.52)
const TABLE_WIDE_CAM_TARGET := Vector3(-0.04, 0.88, -0.10)
const TABLE_WIDE_CAM_FOV := 50.0

const ROOM_STAGE_CAM_POS := Vector3(0.0, 1.06, 4.18)
const ROOM_STAGE_CAM_TARGET := Vector3(0.0, 0.70, -0.18)
const ROOM_STAGE_CAM_FOV := 43.0

# Legacy aliases retained for backward compatibility
const LINEUP_CAM_POS := ROOM_STAGE_CAM_POS
const LINEUP_CAM_TARGET := ROOM_STAGE_CAM_TARGET
const LINEUP_CAM_FOV := ROOM_STAGE_CAM_FOV
const LINEUP_SLOTS := {
	"don-porky": {"pos": Vector3(-1.66, 0.0, -0.12), "rot_y": 0.20},
	"clucky": {"pos": Vector3(-0.55, 0.0, -0.32), "rot_y": 0.06},
	"madame-foxy": {"pos": Vector3(0.55, 0.0, -0.32), "rot_y": -0.06},
	"deadpan-shiba": {"pos": Vector3(1.66, 0.0, -0.12), "rot_y": -0.20},
}
const LOBBY_SLOT_TRANSFORMS := [
	{"pos": Vector3(-1.66, 0.0, -0.12), "rot_y": 0.20},
	{"pos": Vector3(-0.55, 0.0, -0.32), "rot_y": 0.06},
	{"pos": Vector3(0.55, 0.0, -0.32), "rot_y": -0.06},
	{"pos": Vector3(1.66, 0.0, -0.12), "rot_y": -0.20},
]

# Right-hand palm-grip mount constants (exact specs synced with @rig-polish Hand_R standardized frame:
# +Y = wrist->fingertips, +Z = thumb/barrel-top UP, +X = outward dorsal, -X = inward palm)
const REVOLVER_HAND_LOCAL_POS := Vector3(-0.024, 0.068, -0.004)
const DRINK_HAND_LOCAL_POS := Vector3(-0.098, 0.088, 0.030)
const CIGAR_HAND_LOCAL_POS := Vector3(-0.044, 0.126, 0.026)
const COIN_HAND_LOCAL_POS := Vector3(-0.056, 0.148, 0.068)

# Exact Blender-verified per-character Head-bone-local mouth contact coordinates (synced with @face-rig-fix #120):
# +X = character left, +Y = up along Head bone, +Z = forward out of face.
const CHAR_MOUTH_HEAD_LOCAL := {
	"don-porky": Vector3(0.0011, 0.1037, 0.2458),
	"clucky": Vector3(-0.0086, 0.1072, 0.2184),
	"madame-foxy": Vector3(-0.0015, 0.0632, 0.2207),
	"deadpan-shiba": Vector3(-0.0004, 0.0864, 0.3155),
	"landlord-owl": Vector3(0.0005, 0.1401, 0.3628),
}

# Exact lower-lip / lower-beak drinking rim contact coordinates in Head-bone-local space (synced with @model-3d #36)
const CHAR_DRINK_MOUTH_HEAD_LOCAL := {
	"don-porky": Vector3(0.0011, 0.0966, 0.2464),
	"clucky": Vector3(-0.0089, 0.0985, 0.2182),
	"madame-foxy": Vector3(-0.0016, 0.0579, 0.2184),
	"deadpan-shiba": Vector3(-0.0004, 0.0761, 0.3146),
	"landlord-owl": Vector3(0.0005, 0.1279, 0.3580),
}

const SEATS := [
	{
		"seat": 0,
		"pos": Vector3(0.0, 0.035, 1.58),
		"rot_y": PI,
		"box": Vector3(0.0, TABLE_Y, 0.40),
		"revolver": Vector3(0.0, TABLE_Y + 0.16, 0.84),
		"chips": Vector3(-0.56, TABLE_Y + 0.002, 0.76),
		"glass": Vector3(0.62, TABLE_Y + 0.002, 0.72),
	},
	{
		"seat": 1,
		"pos": Vector3(-1.59, 0.035, -0.16),
		"rot_y": PI * 0.42,
		"box": Vector3(-0.42, TABLE_Y, -0.06),
		"revolver": Vector3(-0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(-0.74, TABLE_Y + 0.002, -0.52),
		"glass": Vector3(-0.84, TABLE_Y + 0.002, 0.46),
	},
	{
		"seat": 2,
		"pos": Vector3(0.0, 0.035, -1.58),
		"rot_y": 0.0,
		"box": Vector3(0.0, TABLE_Y, -0.42),
		"revolver": Vector3(0.0, TABLE_Y + 0.24, -0.88),
		"chips": Vector3(0.52, TABLE_Y + 0.002, -0.74),
		"glass": Vector3(-0.56, TABLE_Y + 0.002, -0.78),
	},
	{
		"seat": 3,
		"pos": Vector3(1.59, 0.035, -0.16),
		"rot_y": -PI * 0.42,
		"box": Vector3(0.42, TABLE_Y, -0.06),
		"revolver": Vector3(0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(0.82, TABLE_Y + 0.002, 0.36),
		"glass": Vector3(0.74, TABLE_Y + 0.002, -0.58),
	},
]

var camera := Camera3D.new()
var fp_roulette_pivot := Node3D.new()
var fp_arm_holder := Node3D.new()
var fp_revolver_mount := Node3D.new()
var _fp_revolver_arm_built := false
var _fp_drink_arm_built := false
var _fp_smoke_arm_built := false
var _fp_point_arm_built := false
var _fp_coin_arm_built := false
var _fp_cards_built := false
var _pbr_mat_cache: Dictionary = {}
var _upgrade_mat_cache: Dictionary = {}
var fp_light := OmniLight3D.new()
var fp_death_smoke := GPUParticles3D.new()
var fp_raise_t := 0.0

# First-person Social Emote rigs (camera-mounted sculpted arms + props, zero duplicate table glasses!)
var fp_drink_pivot := Node3D.new()
var fp_drink_glass: Node3D = null
var fp_drink_arm_has_model := false
var fp_drink_light := OmniLight3D.new()
var fp_smoke_pivot := Node3D.new()
var fp_smoke_arm_has_model := false
var fp_smoke_light := OmniLight3D.new()
var fp_cigar_node: Props3D.LitCigarNode = null
var fp_point_pivot := Node3D.new()
var fp_point_arm_has_model := false
var fp_point_index_tip: Node3D = null
var fp_point_light := OmniLight3D.new()
var fp_coin_pivot := Node3D.new()
var fp_coin_arm_has_model := false
var fp_coin_mount: Node3D = null
var fp_held_coin: Node3D = null
var fp_coin_light := OmniLight3D.new()
var fp_card_pivot := Node3D.new()
var fp_card_peek: Node3D = null
var fp_card_swap: Node3D = null
var fp_card_light := OmniLight3D.new()
var _fp_card_t := 0.0
var _fp_card_dur := 0.62
var _fp_card_active := false
var _fp_social_act := ""      # "" | "drink" | "smoke" | "slam_point" | "laugh" | "coin_flip" | "box_slam" | "box_push"
var _fp_social_t := 0.0
var _fp_social_dur := 3.2
var _fp_social_target_yaw := 0.0
var _fp_smoke_puff1 := false
var _fp_smoke_puff2 := false
var _fp_smoke_puff3 := false
var _fp_smoke_ash_done := false
var _fp_emote_ev1 := false
var _fp_emote_ev2 := false
var _fp_emote_ev3 := false
var _fp_social_pitch := 0.0
var _fp_social_yaw := 0.0
var _fp_social_roll := 0.0
var _fp_social_fwd := 0.0
var local_char_id: String = "deadpan-shiba"
var _fp_drink_pos_cur := Vector3(0.32, -0.44, -0.50)
var _fp_drink_rot_cur := Vector3(0.08, -0.22, 0.10)
var _fp_smoke_pos_cur := Vector3(0.34, -0.44, -0.48)
var _fp_smoke_rot_cur := Vector3(0.14, -0.34, 0.12)
var _fp_point_pos_cur := Vector3(0.30, -0.44, -0.46)
var _fp_point_rot_cur := Vector3(0.14, -0.10, 0.08)
var _fp_coin_pos_cur := Vector3(0.28, -0.44, -0.46)
var _fp_coin_rot_cur := Vector3(0.08, -0.12, 0.06)

# Global Table Choreography Coordinator: at most ONE idle actor performs a deliberate beat at a time!
var _table_beat_owner: String = ""
var _table_beat_cooldown: float = 4.6
var _table_beat_last_pid: String = ""

var seat_glasses: Dictionary = {}      # seat_idx -> Node3D (actual table whiskey glass)
var seat_glass_home: Dictionary = {}   # seat_idx -> Vector3 (exact home pos on felt)
var social_vfx_root := Node3D.new()
var _smoke_puff_list: Array = []       # Active auto-cleaning 3D volumetric smoke wisps
var _smoke_ring_list: Array = []       # Active auto-cleaning 3D curling O-ring smoke rings
var _coin_vfx_list: Array = []         # Active auto-cleaning 3D spinning gold coins for [5] coin_flip
var _smoke_cloud_tex: Texture2D = null
var _smoke_scale_curve_tex: CurveTexture = null
var _smoke_grad_tex: GradientTexture1D = null
var _smoke_ring_torus_mesh: TorusMesh = null
var _smoke_ring_quad_mesh: QuadMesh = null

var lamp_pivot := Node3D.new()
var main_lamp_light := SpotLight3D.new()
var snipe_spotlight := SpotLight3D.new()
var mystery_box := Props3D.MysteryBoxNode.new()
var revolver := Props3D.RevolverNode.new()
var revolver_world_holder := Node3D.new()
var revolver_hand_pivot := Node3D.new()

var table_proj_root := Node3D.new()
var proj_title_lbl := Label3D.new()
var proj_sub_lbl := Label3D.new()
var proj_pointer_pivot := Node3D.new()
var proj_pointer_mesh := MeshInstance3D.new()
var proj_pointer_mat: StandardMaterial3D = null

var landlord_root := Node3D.new()
var landlord_skel: Skeleton3D = null
var landlord_bones: Dictionary = {}
var landlord_blends: Array = []
var landlord_expr_cur: Dictionary = {}
var landlord_expr_tgt: Dictionary = {}
var landlord_expr_override: Dictionary = {}
var landlord_blink_timer := 3.2
var landlord_blink_t := 0.0
var landlord_blink_dur := 0.17
var landlord_light := OmniLight3D.new()
var landlord_rent_mode := false
var landlord_swivel := 0.0
var landlord_lean := 0.0
var _owl_turn_timer := 9.2
var _owl_turn_t := 0.0
var _owl_turn_dur := 0.0
var _owl_turn_dir := 1.0
var _owl_turn_blink_done := false

var wood_tex: Texture2D
var players_root := Node3D.new()
var cards_root := Node3D.new()
var opponent_cards_root := Node3D.new()
var card_vfx_root := Node3D.new()

# Match-only tabletop nodes hidden during Title Screen Standing Lineup mode
var _tavern_table_node: Node3D = null
var _ashtray_node: Node3D = null
var _ashtray_smoke_node: GPUParticles3D = null
var _neon_sign_node: MeshInstance3D = null

# Dedicated Pre-Match Standing Stage (HOME_HERO single showcase & ROOM_STAGE 4-seat stage)
var lineup_stage_root := Node3D.new()
var lineup_rigs: Dictionary = {}            # char_id -> Dictionary
var lineup_overhead_spot := SpotLight3D.new()
var lineup_select_spot := SpotLight3D.new()
var lineup_rim_light := OmniLight3D.new()
var lineup_floor_halo := MeshInstance3D.new()
var _stage_preset: int = StagePreset.AMBIENT
var _title_lineup_mode := false
var _lineup_built := false
var _lineup_selected_id := "deadpan-shiba"
var _lineup_hovered_id := ""
var _hero_switch_t := 1.0
var _lineup_spot_pos_cur := Vector3(0.62, 0.95, -0.08)
var _lineup_halo_pos_cur := Vector3(0.62, 0.006, -0.08)
var _lobby_stage_mode := false
var _lobby_seats: Array = []
var _lobby_seat_char_ids: Array[String] = ["", "", "", ""]
var _lobby_speaker_rms: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _lobby_char_to_seat: Dictionary = {}
var _prev_lobby_seat_chars: Array[String] = ["", "", "", ""]
var _prev_lobby_seat_ready: Array[bool] = [false, false, false, false]
var _transition_layer: CanvasLayer = null
var _transition_curtain: ColorRect = null
var _seat_transition_tw: Tween = null
var _transition_fov_bias := 0.0
var _in_seat_transition_midpoint := false

var char_rigs: Dictionary = {}       # player_id -> Dictionary
var chip_stacks: Dictionary = {}     # player_id -> ChipStackNode
var nameplates_3d: Dictionary = {}   # player_id -> Label3D
var status_stamps_3d: Dictionary = {} # player_id -> Label3D (Rent Night diegetic stamp!)
var table_cards: Array = []          # Array[TableCardNode]
var opponent_table_cards: Dictionary = {} # seat_idx -> Array[TableCardNode]
var _pending_deal_slots: Dictionary = {}  # Seat 0 slot_idx -> true while flying card in air
var _pending_opp_deal_slots: Dictionary = {} # "seat:slot" -> true while opponent card in air
var _last_seat0_cards: Array = []
var _last_seat0_alive := true
var _last_seat0_already_peeked := false
var _last_seat0_draft_swap := false
var _last_opp_card_counts: Dictionary = {}
var _prev_draft_use_swap := false
var _flick_vfx_list: Array = []      # Transient 3D flicking card animations
var _deal_vfx_list: Array = []       # Transient 3D flying card-dealing choreography
var _deal_deck_node: Node3D = null   # Subtle center tarot deck shown while dealing
var _deal_deck_layers: Array[Node3D] = []
var _deal_deck_sink_t := -1.0

var elapsed := 0.0
var screen_shake := 0.0
var is_title_mode := true

# Local visual hitstop (NEVER touches Engine.time_scale!), lamp pendulum sway, table jolt & rotational camera trauma
var _hitstop_timer := 0.0
var _lamp_sway_angle := Vector2.ZERO   # x = pitch (rotation.x), y = roll (rotation.z)
var _lamp_sway_vel := Vector2.ZERO
var _table_jolt_t := 0.0
var _table_jolt_dur := 0.28
var _table_jolt_amp := 0.0
var _cam_trauma := 0.0
var _cam_trauma_pitch := 0.0
var _cam_trauma_roll := 0.0
var _cam_trauma_vel_p := 0.0
var _cam_trauma_vel_r := 0.0
var _prewarm_nodes: Array[Node] = []
var _prewarm_frames := 0
var _local_voice_rms_target := 0.0
var _local_voice_rms_cur := 0.0
var _active_speaker_pid := ""
var _last_blank_relief_stamp := -10.0

# Pure FPS head-look state (100% player controlled — NEVER yanked by AI turns!)
var _mouse_sensitivity := 1.0
var look_yaw := 0.0
var look_pitch := -0.18
var current_yaw := 0.0
var current_pitch := -0.18
var current_fov := 54.0
var cam_base_pos := Vector3(0.0, 1.68, 1.90)
var current_cam_pos := Vector3(0.0, 1.68, 1.90)

# Multiplayer-ready Spectator Camera state (Overview "" or seat POV "p0".."p3")
var spectator_mode := false
var spectator_target_pid: String = ""
var _spectator_yaw_offset := 0.0
var _spectator_pitch_offset := 0.0
var _spectator_seat_names: Dictionary = {}
var _spectator_alive_pids: Array = []

var snipe_highlight_id: String = ""
var _prev_snipe_highlight_id: String = ""
var _active_actor_id: String = ""
var _current_phase: String = "TITLE"
var _merchant_id: String = ""
var _roulette_target_id: String = ""
var _last_asking_price: int = 450
var _human_is_merchant := false
var _human_is_buyer := false
var _human_is_sniper := false
var _human_is_roulette := false
var _human_dead := false
var _any_roulette := false
var _revolver_attached_pid := ""
var _revolver_in_fp := false
var hold_roulette_visuals := false
var _fp_stage := "ready"   # "ready" | "cock" | "temple" | "fire_click" | "fire_bang"
var _fp_stage_t := 0.0
var _fp_recoil := 0.0
var _fp_head_roll := 0.0
var _fp_head_pitch := 0.0
var _fp_head_yaw := 0.0
var _fp_cam_drop := 0.0
var _fp_cam_side := 0.0
var _fp_cam_fwd := 0.0
var _fp_dead_t := 0.0
var _fp_dead_thud_done := false
var _fp_arc_t := 1.0
var _fp_pos_cur := Vector3(0.36, -0.44, -0.48)
var _fp_rot_cur := Vector3(0.35, -0.55, 0.25)
var _fp_rot_q_cur := Quaternion.IDENTITY
var _fp_relief_exhale_t := 0.0

var _proj_title := ""
var _proj_sub := ""
var _proj_color := Color(0.988, 0.886, 0.608)
var _proj_seat_idx := -1
var _proj_custom_yaw := NAN
var _proj_fade := 0.0
var _proj_scale_pop := 1.0
var _proj_pointer_yaw := 0.0
var _proj_x_cur := 0.0
var _proj_z_cur := 0.48

func _ready() -> void:
	wood_tex = ProceduralTextures.make_wood_texture()
	_apply_runtime_render_profile()
	_update_hidpi_3d_scale()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_hidpi_3d_scale):
		vp.size_changed.connect(_update_hidpi_3d_scale)

	_build_environment()
	_build_tavern_room()
	_build_table_projection()
	_build_camera()

	add_child(players_root)
	add_child(cards_root)
	add_child(opponent_cards_root)
	add_child(card_vfx_root)
	add_child(social_vfx_root)
	add_child(revolver_world_holder)

	_build_lineup_stage_lights()
	lineup_stage_root.visible = false
	add_child(lineup_stage_root)

	mystery_box.setup(wood_tex)
	mystery_box.position = Vector3(0.0, TABLE_Y, 0.0)
	mystery_box.target_pos = Vector3(0.0, TABLE_Y, 0.0)
	add_child(mystery_box)

	revolver.setup()
	revolver.visible = false
	revolver_world_holder.add_child(revolver)

	_build_landlord_owl()
	call_deferred("_prewarm_particles")

func _apply_runtime_render_profile() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_2X
		vp.positional_shadow_atlas_size = 2048
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.environment_set_volumetric_fog_volume_size(32, 32)

func _update_hidpi_3d_scale() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var sz: Vector2 = Vector2((vp as Window).size) if (vp is Window) else vp.get_visible_rect().size
	var area: float = maxf(1.0, sz.x) * maxf(1.0, sz.y)
	# Cap 3D render buffer near 1920x1080 (~2.07M px) on Retina/4K displays while keeping 2D UI & fonts native HiDPI!
	const MAX_3D_PIXELS := 2073600.0
	if area > MAX_3D_PIXELS * 1.05:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.fsr_sharpness = 0.2
		vp.scaling_3d_scale = clampf(sqrt(MAX_3D_PIXELS / area), 0.55, 1.0)
	else:
		vp.scaling_3d_scale = 1.0

func _disable_shadow_casting(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_disable_shadow_casting(ch)

func _load_pbr_mat(slot: String, tint := Color(1, 1, 1), uv_scale := Vector3.ONE, rough_scale := 1.0, metal := 0.0, normal_scale := 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%.3f|%.3f|%.3f" % [slot, str(tint), str(uv_scale), rough_scale, metal, normal_scale]
	if _pbr_mat_cache.has(key):
		return _pbr_mat_cache[key] as StandardMaterial3D
	var base := "res://assets/polyhaven/textures/%s/" % slot
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = clampf(rough_scale, 0.05, 1.0)
	m.metallic = metal
	m.uv1_scale = uv_scale
	if ResourceLoader.exists(base + "albedo.jpg"):
		m.albedo_texture = load(base + "albedo.jpg") as Texture2D
	if ResourceLoader.exists(base + "normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "normal.jpg") as Texture2D
		m.normal_scale = normal_scale
	if ResourceLoader.exists(base + "roughness.jpg"):
		m.roughness_texture = load(base + "roughness.jpg") as Texture2D
	_pbr_mat_cache[key] = m
	return m

func _apply_polyhaven_surface_upgrade(node: Node, slot_rules: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				var mname := (mat.resource_name if mat != null else "").to_lower()
				for key in slot_rules.keys():
					if mname.contains(key) or mi.name.to_lower().contains(key):
						var cfg: Dictionary = slot_rules[key]
						if mat is StandardMaterial3D:
							var cache_key := "%d|%s|%s|%s|%.3f|%.3f|%s" % [
								mat.get_instance_id(),
								str(cfg["slot"]),
								str(cfg.get("replace_albedo", true)),
								str(cfg.get("tint", Color.WHITE)),
								float(cfg.get("rough", 0.9)),
								float(cfg.get("normal_scale", 1.0)),
								str(cfg.get("uv_scale", Vector3.ONE)),
							]
							var sm: StandardMaterial3D = _upgrade_mat_cache.get(cache_key, null) as StandardMaterial3D
							if sm == null:
								sm = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
								var base := "res://assets/polyhaven/textures/%s/" % str(cfg["slot"])
								if cfg.get("replace_albedo", true) and ResourceLoader.exists(base + "albedo.jpg"):
									sm.albedo_texture = load(base + "albedo.jpg") as Texture2D
									sm.albedo_color = cfg.get("tint", Color.WHITE)
								if ResourceLoader.exists(base + "normal.jpg"):
									sm.normal_enabled = true
									sm.normal_texture = load(base + "normal.jpg") as Texture2D
									sm.normal_scale = float(cfg.get("normal_scale", 1.0))
								if ResourceLoader.exists(base + "roughness.jpg"):
									sm.roughness_texture = load(base + "roughness.jpg") as Texture2D
									sm.roughness = float(cfg.get("rough", 0.9))
								if cfg.has("uv_scale"):
									sm.uv1_scale = cfg["uv_scale"]
								_upgrade_mat_cache[cache_key] = sm
							mi.set_surface_override_material(s, sm)
						break
	for ch in node.get_children():
		_apply_polyhaven_surface_upgrade(ch, slot_rules)

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()

	# Real Poly Haven CC0 Warm Dim Interior HDRI kept VERY dim for moody noir specular glints (not flat ambient!)
	var hdri_path := "res://assets/polyhaven/hdri/speakeasy.hdr"
	if ResourceLoader.exists(hdri_path):
		var sky := Sky.new()
		var pmat := PanoramaSkyMaterial.new()
		pmat.panorama = load(hdri_path) as Texture2D
		pmat.energy_multiplier = 0.09
		sky.sky_material = pmat
		env.sky = sky
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.015, 0.009, 0.006)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.55
		env.ambient_light_energy = 0.16
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.018, 0.010, 0.007)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.32, 0.20, 0.12)
		env.ambient_light_energy = 0.10

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.ssao_enabled = true
	env.ssao_radius = 0.70
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.015
	env.glow_hdr_threshold = 2.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.018
	env.volumetric_fog_albedo = Color(0.88, 0.64, 0.36)
	env.volumetric_fog_emission = Color(0.010, 0.006, 0.003)
	world_env.environment = env
	add_child(world_env)

func _build_camera() -> void:
	camera.fov = 54.0
	camera.near = 0.05
	camera.far = 30.0
	camera.position = current_cam_pos
	camera.current = true
	add_child(camera)

	fp_roulette_pivot.visible = false
	camera.add_child(fp_roulette_pivot)
	fp_roulette_pivot.add_child(fp_arm_holder)
	fp_roulette_pivot.add_child(fp_revolver_mount)

	# First-Person Social & Cheat Card pivots (3D GLB arm rigs are lazy-loaded on first use to save startup RAM/VRAM!)
	fp_drink_pivot.visible = false
	fp_drink_pivot.position = _fp_drink_pos_cur
	fp_drink_pivot.rotation = _fp_drink_rot_cur
	camera.add_child(fp_drink_pivot)
	fp_drink_light.position = Vector3(-0.14, 0.10, 0.14)
	fp_drink_light.light_color = Color(1.0, 0.68, 0.24)
	fp_drink_light.omni_range = 0.80
	fp_drink_light.light_energy = 0.0
	fp_drink_light.light_volumetric_fog_energy = 0.0
	fp_drink_light.visible = false
	fp_drink_pivot.add_child(fp_drink_light)

	fp_smoke_pivot.visible = false
	fp_smoke_pivot.position = _fp_smoke_pos_cur
	fp_smoke_pivot.rotation = _fp_smoke_rot_cur
	camera.add_child(fp_smoke_pivot)
	fp_smoke_light.position = Vector3(-0.08, 0.06, -0.06)
	fp_smoke_light.light_color = Color(1.0, 0.44, 0.12)
	fp_smoke_light.omni_range = 0.65
	fp_smoke_light.light_energy = 0.0
	fp_smoke_light.light_volumetric_fog_energy = 0.0
	fp_smoke_light.visible = false
	fp_smoke_pivot.add_child(fp_smoke_light)

	fp_point_pivot.visible = false
	fp_point_pivot.position = _fp_point_pos_cur
	fp_point_pivot.rotation = _fp_point_rot_cur
	camera.add_child(fp_point_pivot)
	fp_point_light.position = Vector3(-0.10, 0.12, 0.10)
	fp_point_light.light_color = Color(1.0, 0.80, 0.50)
	fp_point_light.omni_range = 0.72
	fp_point_light.light_energy = 0.0
	fp_point_light.light_volumetric_fog_energy = 0.0
	fp_point_light.visible = false
	fp_point_pivot.add_child(fp_point_light)

	fp_coin_pivot.visible = false
	fp_coin_pivot.position = _fp_coin_pos_cur
	fp_coin_pivot.rotation = _fp_coin_rot_cur
	camera.add_child(fp_coin_pivot)
	fp_coin_light.position = Vector3(-0.08, 0.14, 0.08)
	fp_coin_light.light_color = Color(1.0, 0.84, 0.42)
	fp_coin_light.omni_range = 0.78
	fp_coin_light.light_energy = 0.0
	fp_coin_light.light_volumetric_fog_energy = 0.0
	fp_coin_light.visible = false
	fp_coin_pivot.add_child(fp_coin_light)

	fp_card_pivot.visible = false
	fp_card_pivot.position = Vector3(0.24, -0.34, -0.44)
	camera.add_child(fp_card_pivot)
	fp_card_light.position = Vector3(0.0, 0.04, 0.08)
	fp_card_light.light_color = Color(1.0, 0.84, 0.36)
	fp_card_light.omni_range = 0.65
	fp_card_light.light_energy = 0.0
	fp_card_light.light_volumetric_fog_energy = 0.0
	fp_card_light.visible = false
	fp_card_pivot.add_child(fp_card_light)

	fp_light.position = Vector3(-0.14, 0.18, -0.28)
	fp_light.light_color = Color(1.0, 0.82, 0.56)
	fp_light.light_energy = 0.62
	fp_light.omni_range = 1.6
	fp_light.light_volumetric_fog_energy = 0.0
	fp_light.visible = false
	camera.add_child(fp_light)

	# Lingering wispy gun-smoke rising across the camera lens on first-person live gunshot (texture-driven shader!)
	fp_death_smoke.position = Vector3(0.06, -0.06, -0.45)
	fp_death_smoke.one_shot = true
	fp_death_smoke.emitting = false
	fp_death_smoke.explosiveness = 0.28
	fp_death_smoke.amount = 8
	fp_death_smoke.lifetime = 1.85
	fp_death_smoke.local_coords = false
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fpm.emission_sphere_radius = 0.06
	fpm.direction = Vector3(-0.12, 1.0, 0.05)
	fpm.spread = 24.0
	fpm.initial_velocity_min = 0.08
	fpm.initial_velocity_max = 0.20
	fpm.gravity = Vector3(-0.04, 0.22, 0.0)
	fpm.scale_min = 0.70
	fpm.scale_max = 1.60
	fpm.angle_min = -180.0
	fpm.angle_max = 180.0
	fpm.color = Color(0.80, 0.84, 0.90, 0.88)
	fp_death_smoke.process_material = fpm
	var fp_sq := QuadMesh.new()
	fp_sq.size = Vector2(0.22, 0.22)
	fp_sq.material = Props3D.make_cigar_smoke_material(0, 0.26, 4.1, true)
	fp_death_smoke.draw_pass_1 = fp_sq
	camera.add_child(fp_death_smoke)

func _build_table_projection() -> void:
	# Diegetic light-projected typography lying flat on the emerald baize felt (Liar's Bar refs 12, 21, 22)
	table_proj_root.position = Vector3(0.0, TABLE_Y + 0.005, 0.04)
	table_proj_root.visible = false
	add_child(table_proj_root)

	var game_font := UiAssets.get_game_font()
	proj_title_lbl.font = game_font
	proj_title_lbl.position = Vector3(0.0, 0.0, -0.02)
	proj_title_lbl.rotation.x = -PI * 0.5
	proj_title_lbl.pixel_size = 0.0022
	proj_title_lbl.font_size = 38
	proj_title_lbl.shaded = false
	proj_title_lbl.double_sided = false
	proj_title_lbl.outline_size = 8
	proj_title_lbl.outline_modulate = Color(0.03, 0.02, 0.01, 0.62)
	proj_title_lbl.modulate = Color(0.988, 0.886, 0.608, 0.0)
	table_proj_root.add_child(proj_title_lbl)

	proj_sub_lbl.font = game_font
	proj_sub_lbl.position = Vector3(0.0, 0.0, 0.125)
	proj_sub_lbl.rotation.x = -PI * 0.5
	proj_sub_lbl.pixel_size = 0.0018
	proj_sub_lbl.font_size = 24
	proj_sub_lbl.shaded = false
	proj_sub_lbl.double_sided = false
	proj_sub_lbl.outline_size = 6
	proj_sub_lbl.outline_modulate = Color(0.03, 0.02, 0.01, 0.58)
	proj_sub_lbl.modulate = Color(0.96, 0.90, 0.76, 0.0)
	table_proj_root.add_child(proj_sub_lbl)

	# Sleek glowing dart chevron orbiting the table center to point toward the active seat
	proj_pointer_pivot.position = Vector3(0.0, 0.002, 0.0)
	proj_pointer_pivot.visible = false
	table_proj_root.add_child(proj_pointer_pivot)

	var arr_mesh := ArrayMesh.new()
	var verts := PackedVector3Array([
		Vector3(0.0, 0.0, 0.60),
		Vector3(-0.072, 0.0, 0.48),
		Vector3(0.0, 0.0, 0.515),
		Vector3(0.0, 0.0, 0.60),
		Vector3(0.0, 0.0, 0.515),
		Vector3(0.072, 0.0, 0.48),
	])
	var normals := PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP,
		Vector3.UP, Vector3.UP, Vector3.UP,
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	proj_pointer_mat = StandardMaterial3D.new()
	proj_pointer_mat.albedo_color = Color(0.988, 0.886, 0.608, 0.0)
	proj_pointer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	proj_pointer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	proj_pointer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	proj_pointer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	proj_pointer_mesh.mesh = arr_mesh
	proj_pointer_mesh.material_override = proj_pointer_mat
	proj_pointer_pivot.add_child(proj_pointer_mesh)

func _build_tavern_room() -> void:
	# Floor with real Poly Haven 2K scanned dark oak planks (fallback to procedural wood)
	var floor_mat: StandardMaterial3D
	if ResourceLoader.exists("res://assets/polyhaven/textures/wood_floor/albedo.jpg"):
		floor_mat = _load_pbr_mat("wood_floor", Color(0.55, 0.44, 0.36), Vector3(5, 5, 1), 0.78, 0.02, 1.15)
	else:
		floor_mat = Props3D._make_std_mat(Color(0.20, 0.12, 0.075), 0.76, 0.05, wood_tex)
		floor_mat.uv1_scale = Vector3(6, 6, 1)

	var floor_m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	floor_m.mesh = plane
	floor_m.material_override = floor_mat
	floor_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_m)

	# Card Table: deep matte baize felt + rich satin mahogany rim (no blown-out neon specular ring!)
	var table_glb := Props3D._instantiate_glb("res://assets/models/props/tavern_table.glb")
	_apply_polyhaven_surface_upgrade(table_glb, {
		"felt": {"slot": "felt", "replace_albedo": false, "rough": 0.96, "normal_scale": 0.45},
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.48, 0.32, 0.24), "rough": 0.68, "normal_scale": 0.75},
	})
	add_child(table_glb)
	_tavern_table_node = table_glb

	seat_glasses.clear()
	seat_glass_home.clear()
	for s in SEATS:
		var seat_idx: int = int(s["seat"])
		var gpos: Vector3 = s["glass"]
		var wg := Props3D.build_whiskey_glass()
		wg.position = gpos
		add_child(wg)
		seat_glasses[seat_idx] = wg
		seat_glass_home[seat_idx] = gpos
	var ashtray := Props3D.build_ashtray()
	ashtray.position = Vector3(-0.52, TABLE_Y + 0.002, 0.34)
	add_child(ashtray)
	_ashtray_node = ashtray

	_build_particles()

	var wall_rules := {
		"brick": {"slot": "brick", "replace_albedo": true, "tint": Color(0.52, 0.40, 0.36), "rough": 0.95, "normal_scale": 1.35, "uv_scale": Vector3(2.0, 2.0, 1.0)},
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.42, 0.28, 0.22), "rough": 0.62, "normal_scale": 0.85},
	}

	# Back wall: 3 seamless architectural bays with Poly Haven scanned 2K brick & mahogany
	for bx in [-3.0, 0.0, 3.0]:
		var wb := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wb, wall_rules)
		_disable_shadow_casting(wb)
		wb.position = Vector3(bx, 0.0, -3.75)
		add_child(wb)

	for bz in [-2.25, 0.75, 3.75]:
		var wl := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wl, wall_rules)
		_disable_shadow_casting(wl)
		wl.position = Vector3(-4.40, 0.0, bz)
		wl.rotation.y = PI * 0.5
		add_child(wl)

		var wr := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wr, wall_rules)
		_disable_shadow_casting(wr)
		wr.position = Vector3(4.40, 0.0, bz)
		wr.rotation.y = -PI * 0.5
		add_child(wr)

	var ceiling := Props3D._instantiate_glb("res://assets/models/env/ceiling_beams.glb")
	_apply_polyhaven_surface_upgrade(ceiling, {
		"wood": {"slot": "wood_floor", "replace_albedo": true, "tint": Color(0.45, 0.34, 0.26), "rough": 0.78, "normal_scale": 1.0},
	})
	_disable_shadow_casting(ceiling)
	ceiling.position = Vector3(0.0, 3.92, 0.0)
	add_child(ceiling)

	var back_bar := Props3D._instantiate_glb("res://assets/models/env/back_bar_cabinet.glb")
	_apply_polyhaven_surface_upgrade(back_bar, {
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.62, 0.44, 0.36), "rough": 0.46, "normal_scale": 0.8},
	})
	_disable_shadow_casting(back_bar)
	back_bar.position = Vector3(0.0, 0.0, -2.72)
	add_child(back_bar)

	var art_l := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	_disable_shadow_casting(art_l)
	art_l.position = Vector3(-4.26, 2.24, -1.25)
	art_l.rotation.y = PI * 0.5
	add_child(art_l)

	var art_r := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	_disable_shadow_casting(art_r)
	art_r.position = Vector3(4.26, 2.24, -1.25)
	art_r.rotation.y = -PI * 0.5
	add_child(art_r)

	var barrels_l := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	_disable_shadow_casting(barrels_l)
	barrels_l.position = Vector3(-3.55, 0.0, -2.95)
	barrels_l.rotation.y = 0.55
	add_child(barrels_l)

	var barrels_r := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	_disable_shadow_casting(barrels_r)
	barrels_r.position = Vector3(3.55, 0.0, -2.95)
	barrels_r.rotation.y = -0.55
	add_child(barrels_r)

	# Mount curated Poly Haven CC0 hero props if present
	_mount_polyhaven_hero_props()

	for side in [-1.0, 1.0]:
		for b in range(5):
			var bx: float = side * (1.12 + b * 0.34)
			var bottle := Props3D.build_liquor_bottle(b + (1 if side > 0 else 0))
			_disable_shadow_casting(bottle)
			bottle.position = Vector3(bx, 1.565, -3.52)
			bottle.rotation.y = randf_range(-0.35, 0.35)
			add_child(bottle)
		for b2 in range(4):
			var bx2: float = side * (1.22 + b2 * 0.38)
			var bottle2 := Props3D.build_liquor_bottle(b2 + 2 + (1 if side < 0 else 0))
			_disable_shadow_casting(bottle2)
			bottle2.position = Vector3(bx2, 2.045, -3.52)
			bottle2.rotation.y = randf_range(-0.35, 0.35)
			add_child(bottle2)

		# Rebuilt Tripo Victorian wrought-iron & amber glass wall sconce (fallback to Poly Haven)
		var sc_path := "res://assets/models/props/wall_sconce.glb"
		var sc := Props3D._instantiate_glb(sc_path if ResourceLoader.exists(sc_path) else "res://assets/polyhaven/models/industrial_wall_sconce.glb")
		_disable_shadow_casting(sc)
		sc.position = Vector3(side * 2.48, 2.46, -3.62)
		add_child(sc)
		# Consolidated warm back-bar & sconce accent light (zero volumetric fog cost, replaces 2 overlapping OmniLights per side!)
		var sl := OmniLight3D.new()
		sl.position = Vector3(side * 2.18, 2.24, -3.22)
		sl.light_color = Color(1.0, 0.66, 0.30)
		sl.light_energy = 0.56
		sl.omni_range = 3.2
		sl.light_volumetric_fog_energy = 0.0
		add_child(sl)

	var neon_tex := load("res://assets/branding/logo-neon-tavern.jpg") as Texture2D
	if neon_tex != null:
		var sign_mesh := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.36, 1.33)
		sign_mesh.mesh = quad
		sign_mesh.position = Vector3(0.0, 2.94, -3.56)
		sign_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;
uniform sampler2D neon_tex : source_color;
void fragment() {
	vec3 col = texture(neon_tex, UV).rgb;
	float lum = max(col.r, max(col.g, col.b));
	float mask = smoothstep(0.09, 0.28, lum);
	ALBEDO = col * 1.15 * mask;
	ALPHA = mask;
}
"""
		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.set_shader_parameter("neon_tex", neon_tex)
		sign_mesh.material_override = smat
		add_child(sign_mesh)
		_neon_sign_node = sign_mesh

		var sign_glow := OmniLight3D.new()
		sign_glow.position = Vector3(0.0, 2.82, -3.18)
		sign_glow.light_color = Color(1.0, 0.48, 0.18)
		sign_glow.light_energy = 0.48
		sign_glow.omni_range = 2.8
		sign_glow.light_volumetric_fog_energy = 0.0
		add_child(sign_glow)

	# ONE HERO OVERHEAD PENDANT SPOTLIGHT carving dramatic chiaroscuro onto the poker table & faces!
	lamp_pivot.position = Vector3(0.0, 3.88, -0.05)
	add_child(lamp_pivot)
	var lamp_glb := Props3D._instantiate_glb("res://assets/models/props/pendant_lamp.glb")
	_disable_shadow_casting(lamp_glb)
	lamp_pivot.add_child(lamp_glb)

	main_lamp_light.position = Vector3(0, -1.56, 0)
	main_lamp_light.rotation_degrees = Vector3(-90, 0, 0)
	main_lamp_light.light_color = Color(1.0, 0.80, 0.52)
	main_lamp_light.light_energy = 4.4
	main_lamp_light.light_volumetric_fog_energy = 2.4
	main_lamp_light.spot_range = 6.2
	main_lamp_light.spot_angle = 44.0
	main_lamp_light.spot_angle_attenuation = 1.15
	main_lamp_light.shadow_enabled = true
	main_lamp_light.shadow_bias = 0.04
	lamp_pivot.add_child(main_lamp_light)

	# Dramatic Crimson Overhead Targeting Spotlight for SNIPE_TARGET / Rent Defaulter!
	snipe_spotlight.position = Vector3(0.0, 3.10, 0.0)
	snipe_spotlight.light_color = Color(1.0, 0.22, 0.18)
	snipe_spotlight.light_energy = 7.5
	snipe_spotlight.light_volumetric_fog_energy = 2.8
	snipe_spotlight.spot_range = 6.0
	snipe_spotlight.spot_angle = 20.0
	snipe_spotlight.spot_angle_attenuation = 1.2
	snipe_spotlight.visible = false
	add_child(snipe_spotlight)

func _mount_polyhaven_hero_props() -> void:
	# 1. Classic tall wooden pub barstools lined cleanly along the front of the back bar (Y=0, clear of brass footrail at z=-2.245)
	if ResourceLoader.exists("res://assets/polyhaven/models/bar_chair_round_01.glb"):
		for bx in [-2.30, -1.55, 1.55, 2.30]:
			var stool := Props3D._instantiate_glb("res://assets/polyhaven/models/bar_chair_round_01.glb")
			_disable_shadow_casting(stool)
			stool.position = Vector3(bx, 0.0, -1.92)
			stool.rotation.y = randf_range(-0.4, 0.4)
			add_child(stool)

	# 2. Vintage brass oil lamp glowing softly on the right side of the serving bar counter (Y=1.04)
	if ResourceLoader.exists("res://assets/polyhaven/models/vintage_oil_lamp.glb"):
		var oil := Props3D._instantiate_glb("res://assets/polyhaven/models/vintage_oil_lamp.glb")
		_disable_shadow_casting(oil)
		oil.position = Vector3(1.52, 1.04, -2.62)
		oil.scale = Vector3(0.56, 0.56, 0.56)
		add_child(oil)

	# 3. Antique ornate wooden mantel clock on the left-center bar counter (clear of cash register & Owl!)
	if ResourceLoader.exists("res://assets/polyhaven/models/mantel_clock_01.glb"):
		var clk := Props3D._instantiate_glb("res://assets/polyhaven/models/mantel_clock_01.glb")
		_disable_shadow_casting(clk)
		clk.position = Vector3(-0.62, 1.04, -2.62)
		clk.rotation.y = 0.14
		add_child(clk)

	# 4. Matching rebuilt Victorian wall sconces on the left & right side walls (subtle dim edge glow)
	var side_sc_path := "res://assets/models/props/wall_sconce.glb"
	if not ResourceLoader.exists(side_sc_path):
		side_sc_path = "res://assets/polyhaven/models/industrial_wall_sconce.glb"
	if ResourceLoader.exists(side_sc_path):
		for side in [-1.0, 1.0]:
			var sw := Props3D._instantiate_glb(side_sc_path)
			_disable_shadow_casting(sw)
			sw.position = Vector3(side * 4.26, 2.32, -2.45)
			sw.rotation.y = -side * PI * 0.5
			add_child(sw)
			var swl := OmniLight3D.new()
			swl.position = Vector3(side * 3.92, 2.38, -2.45)
			swl.light_color = Color(1.0, 0.66, 0.30)
			swl.light_energy = 0.30
			swl.omni_range = 2.8
			swl.light_volumetric_fog_energy = 0.0
			add_child(swl)

func _build_particles() -> void:
	var dust := GPUParticles3D.new()
	dust.position = Vector3(0.0, 1.75, -0.3)
	dust.amount = 36
	dust.lifetime = 8.5
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.8, 0.9, 1.8)
	pm.gravity = Vector3(0.0, 0.012, 0.0)
	pm.initial_velocity_min = 0.008
	pm.initial_velocity_max = 0.032
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	dust.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.020, 0.020)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.85, 0.52, 0.36))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	dust.draw_pass_1 = quad
	add_child(dust)

	var smoke := GPUParticles3D.new()
	smoke.position = Vector3(-0.52, TABLE_Y + 0.05, 0.37)
	smoke.amount = 5
	smoke.lifetime = 2.8
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0, 1, 0)
	spm.spread = 9.0
	spm.gravity = Vector3(0.012, 0.038, 0.0)
	spm.initial_velocity_min = 0.045
	spm.initial_velocity_max = 0.085
	spm.scale_min = 0.55
	spm.scale_max = 1.35
	spm.angle_min = -180.0
	spm.angle_max = 180.0
	var sgrad := Gradient.new()
	sgrad.offsets = PackedFloat32Array([0.0, 0.22, 0.72, 1.0])
	sgrad.colors = PackedColorArray([
		Color(0.84, 0.86, 0.90, 0.0),
		Color(0.82, 0.85, 0.90, 0.78),
		Color(0.74, 0.78, 0.86, 0.36),
		Color(0.68, 0.72, 0.80, 0.0),
	])
	var sgtex := GradientTexture1D.new()
	sgtex.gradient = sgrad
	spm.color_ramp = sgtex
	smoke.process_material = spm

	var squad := QuadMesh.new()
	squad.size = Vector2(0.11, 0.14)
	squad.material = Props3D.make_cigar_smoke_material(0, 0.16, 2.3, true)
	smoke.draw_pass_1 = squad
	add_child(smoke)
	_ashtray_smoke_node = smoke

## Pre-warm pooled particle & smoke shaders cleanly on startup so first gunshot / dust burst never hitches in Forward+!
func _prewarm_particles() -> void:
	if not is_inside_tree() or not is_instance_valid(camera):
		return
	var warmup_root := Node3D.new()
	warmup_root.position = Vector3(0.0, 0.0, -1.2)
	warmup_root.scale = Vector3(0.0005, 0.0005, 0.0005)
	camera.add_child(warmup_root)
	_prewarm_nodes.append(warmup_root)

	# 1. Warm up volumetric cigar/gunsmoke/dust shader
	var w_smoke := GPUParticles3D.new()
	w_smoke.one_shot = true
	w_smoke.amount = 1
	w_smoke.lifetime = 0.06
	w_smoke.emitting = true
	var w_spm := ParticleProcessMaterial.new()
	w_smoke.process_material = w_spm
	var w_sq := QuadMesh.new()
	w_sq.size = Vector2(0.05, 0.05)
	w_sq.material = Props3D.make_cigar_smoke_material(0, 0.20, 1.0, true)
	w_smoke.draw_pass_1 = w_sq
	warmup_root.add_child(w_smoke)

	# 2. Warm up additive muzzle spark particle shader
	var w_spark := GPUParticles3D.new()
	w_spark.one_shot = true
	w_spark.amount = 1
	w_spark.lifetime = 0.06
	w_spark.emitting = true
	var w_pm := ParticleProcessMaterial.new()
	w_spark.process_material = w_pm
	var w_q := QuadMesh.new()
	w_q.size = Vector2(0.02, 0.02)
	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.88, 0.44, 1.0))
	w_mat.emission_enabled = true
	w_mat.emission = Color(1.0, 0.65, 0.15)
	w_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	w_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	w_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	w_q.material = w_mat
	w_spark.draw_pass_1 = w_q
	warmup_root.add_child(w_spark)

	# 3. Warm up curling smoke-ring shader modes (1 & 2)
	for mode_i in [1, 2]:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.04, 0.04)
		mi.mesh = qm
		mi.material_override = Props3D.make_cigar_smoke_material(mode_i, 0.1, 1.0, false)
		warmup_root.add_child(mi)

	_prewarm_frames = 3

func _tick_prewarm_particles() -> void:
	if _prewarm_frames <= 0:
		return
	_prewarm_frames -= 1
	if _prewarm_frames <= 0:
		for n in _prewarm_nodes:
			if is_instance_valid(n):
				n.queue_free()
		_prewarm_nodes.clear()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var res := _find_skeleton(ch)
		if res != null:
			return res
	return null

func _cache_bones(skel: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	if skel == null:
		return out
	# Canonical bone names supporting both new @rig-master hierarchy and legacy GLB aliases
	var bone_specs := {
		"Root": ["Root"],
		"Hips": ["Hips", "Pelvis"],
		"Spine": ["Spine"],
		"Chest": ["Chest", "Spine1", "UpperChest"],
		"Neck": ["Neck"],
		"Head": ["Head"],
		"Jaw": ["Jaw", "Mouth", "Beak"],
		"Shoulder_L": ["Shoulder_L", "Clavicle_L"],
		"UpperArm_L": ["UpperArm_L"],
		"ForeArm_L": ["ForeArm_L", "Forearm_L"],
		"Hand_L": ["Hand_L"],
		"Shoulder_R": ["Shoulder_R", "Clavicle_R"],
		"UpperArm_R": ["UpperArm_R"],
		"ForeArm_R": ["ForeArm_R", "Forearm_R"],
		"Hand_R": ["Hand_R"],
		"Thigh_L": ["Thigh_L", "UpperLeg_L", "Leg_L"],
		"Shin_L": ["Shin_L", "LowerLeg_L", "Calf_L"],
		"Foot_L": ["Foot_L"],
		"Thigh_R": ["Thigh_R", "UpperLeg_R", "Leg_R"],
		"Shin_R": ["Shin_R", "LowerLeg_R", "Calf_R"],
		"Foot_R": ["Foot_R"],
		"Ear_L": ["Ear_L"],
		"Ear_R": ["Ear_R"],
		"Comb": ["Comb", "Crest"],
	}
	for canonical in bone_specs.keys():
		var aliases: Array = bone_specs[canonical]
		var idx := -1
		var matched_name := ""
		for cand in aliases:
			idx = skel.find_bone(str(cand))
			if idx >= 0:
				matched_name = str(cand)
				break
		if idx >= 0:
			var rest := skel.get_bone_rest(idx)
			var grest := skel.get_bone_global_rest(idx)
			var parent_idx := skel.get_bone_parent(idx)
			var parent_grest_rot := Quaternion.IDENTITY
			if parent_idx >= 0:
				parent_grest_rot = skel.get_bone_global_rest(parent_idx).basis.get_rotation_quaternion()
			out[canonical] = {
				"idx": idx,
				"raw_name": matched_name,
				"parent_idx": parent_idx,
				"rest_rot": rest.basis.get_rotation_quaternion(),
				"rest_pos": rest.origin,
				"rest_scale": rest.basis.get_scale(),
				"grest_pos": grest.origin,
				"grest_rot": grest.basis.get_rotation_quaternion(),
				"parent_grest_rot": parent_grest_rot,
			}
	return out

func _cache_blend_shapes(node: Node) -> Array:
	var targets: Array = []
	_collect_blend_shape_meshes(node, targets)
	return targets

func _collect_blend_shape_meshes(node: Node, targets: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var cnt := mi.get_blend_shape_count()
		if cnt > 0:
			var bmap: Dictionary = {}
			if mi.mesh is ArrayMesh:
				var am := mi.mesh as ArrayMesh
				for i in range(cnt):
					var bname := String(am.get_blend_shape_name(i)).to_lower()
					bmap[bname] = i
			for k in EXPR_KEYS:
				if not bmap.has(k):
					var idx := mi.find_blend_shape_by_name(StringName(k))
					if idx >= 0:
						bmap[k] = idx
			if not bmap.is_empty():
				targets.append({"mi": mi, "map": bmap})
	for ch in node.get_children():
		_collect_blend_shape_meshes(ch, targets)

func _make_empty_expr_dict() -> Dictionary:
	var d: Dictionary = {}
	for k in EXPR_KEYS:
		d[k] = 0.0
	return d

func _apply_blend_values(blend_targets: Array, weights: Dictionary) -> void:
	if blend_targets.is_empty():
		return
	for entry in blend_targets:
		var mi: MeshInstance3D = entry["mi"]
		if not is_instance_valid(mi):
			continue
		var bmap: Dictionary = entry["map"]
		for k in EXPR_KEYS:
			if bmap.has(k):
				mi.set_blend_shape_value(int(bmap[k]), clampf(float(weights.get(k, 0.0)), 0.0, 1.0))

func _quat_from_to(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var a := from_v.normalized()
	var b := to_v.normalized()
	var d := a.dot(b)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var axis := Vector3.UP.cross(a)
		if axis.length_squared() < 0.0001:
			axis = Vector3.RIGHT.cross(a)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(a, b)

## 2nd-order damped harmonic spring step for weighty, organic motion & follow-through.
## Returns Vector2(new_value, new_velocity).
func _spring_step(val: float, vel: float, target: float, freq: float, damp: float, dt: float) -> Vector2:
	var h := minf(dt, 0.045)
	var omega := freq * TAU * 0.16
	var f := 1.0 + 2.0 * h * damp * omega
	var oo := omega * omega
	var hoo := h * oo
	var hhoo := h * hoo
	var det_inv := 1.0 / (f + hhoo)
	var new_val := (f * val + h * vel + hhoo * target) * det_inv
	var new_vel := (vel + hoo * (target - val)) * det_inv
	return Vector2(new_val, new_vel)

func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if absf(edge1 - edge0) < 0.00001:
		return 1.0 if x >= edge1 else 0.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _ease_in_out_cubic(u: float) -> float:
	var t := clampf(u, 0.0, 1.0)
	if t < 0.5:
		return 4.0 * t * t * t
	return 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5

func _ease_out_back(u: float, overshoot := 1.35) -> float:
	var t := clampf(u, 0.0, 1.0) - 1.0
	return 1.0 + (overshoot + 1.0) * t * t * t + overshoot * t * t

## 3-phase acting beat envelope: Ease-In -> 100% Flat Clean Hold (ZERO wobble!) -> Ease-Out
func _trapezoid_beat(t: float, ease_in: float, hold: float, ease_out: float) -> float:
	if t <= 0.0:
		return 0.0
	var ei := maxf(0.05, ease_in)
	var eo := maxf(0.05, ease_out)
	var h := maxf(0.0, hold)
	if t < ei:
		return _ease_in_out_cubic(t / ei)
	if t < ei + h:
		return 1.0
	var t_out := t - ei - h
	if t_out < eo:
		return 1.0 - _ease_in_out_cubic(t_out / eo)
	return 0.0

## Exact ergonomic local basis for props mounted rigidly inside standardized Hand_R:
## Hand_R local axes (@rig-polish): +Y = wrist->fingertips, +Z = thumb/barrel-top UP, -X = inward palm.
## Maps prop +X (left) -> -X_hand (palm), prop +Y (up) -> +Z_hand (thumb), prop +Z (forward/barrel) -> +Y_hand (fingers).
func _revolver_hand_local_basis() -> Basis:
	return Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))

func _drink_hand_local_basis() -> Basis:
	return Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))

func _cigar_hand_local_basis() -> Basis:
	# Cigar pinched ergonomically across the V of index/middle fingers (~64 deg from forearm axis),
	# keeping the wrist cleanly outside the right cheek while the filter tip meets the lips directly!
	var base := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))
	return base * Basis(Vector3.UP, -1.12) * Basis(Vector3.RIGHT, 0.10)

## Natural ergonomic thumb-up / 42-deg cupped hand basis for 3rd-person [5] coin_flip (ZERO candy-wrapper wrist twist!):
## Derived directly from zero-twist thumb-up frame (_point_hand_local_basis), where +Y_hand = fingertips, +Z_hand = thumb UP, -X_hand = inward palm.
func _coin_hand_local_basis() -> Basis:
	return Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))

## Palm-down hand basis for Hand_R: prop +Y (UP) -> +X_hand (dorsal), prop +Z -> +Y_hand (fingertips), prop +X (char left) -> +Z_hand (thumb inward)
func _palm_down_hand_local_basis() -> Basis:
	return Basis(Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0))

## Palm-down hand basis for Hand_L (mirrored dorsal -X_hand, fingers +Y_hand, thumb +Z_hand pointing inward toward char right -X):
func _palm_down_hand_l_local_basis() -> Basis:
	return Basis(Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0))

## Pointing hand basis for 3rd-person [3] slam_point Beat 3: prop +Z -> +Y_hand (extended fingertips), prop +Y -> +Z_hand (thumb UP)
func _point_hand_local_basis() -> Basis:
	return Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))

## Orient Hand_L or Hand_R bone so a prop/palm basis aligns cleanly with desired_prop_world_basis.
func _aim_hand_bone_side(skel: Skeleton3D, bones: Dictionary, side: String, prop_local_basis: Basis, desired_prop_world_basis: Basis, blend: float) -> void:
	var h_key := "Hand_" + side
	var f_key := "ForeArm_" + side
	if skel == null or blend <= 0.001 or not (bones.has(h_key) and bones.has(f_key)):
		return
	var hand_info: Dictionary = bones[h_key]
	var forearm_info: Dictionary = bones[f_key]
	var hand_idx: int = int(hand_info["idx"])
	var forearm_idx: int = int(forearm_info["idx"])
	var skel_gbasis := skel.global_transform.basis.orthonormalized()
	var desired_hand_skel_basis := skel_gbasis.inverse() * desired_prop_world_basis.orthonormalized() * prop_local_basis.inverse()
	var forearm_gbasis := skel.get_bone_global_pose(forearm_idx).basis.orthonormalized()
	var hand_goal_local := (forearm_gbasis.inverse() * desired_hand_skel_basis).orthonormalized()
	var rest_q: Quaternion = hand_info["rest_rot"]
	var goal_q := hand_goal_local.get_rotation_quaternion()
	skel.set_bone_pose_rotation(hand_idx, rest_q.slerp(goal_q, clampf(blend, 0.0, 1.0)))

## Orient Hand_R bone itself so a prop rigidly mounted at prop_local_basis aligns seamlessly
## with desired_prop_world_basis — keeping the closed fist and revolver/glass/cigar locked as ONE ergonomic unit!
func _aim_hand_bone_with_prop(skel: Skeleton3D, bones: Dictionary, prop_local_basis: Basis, desired_prop_world_basis: Basis, blend: float) -> void:
	_aim_hand_bone_side(skel, bones, "R", prop_local_basis, desired_prop_world_basis, blend)

## Smoothly quaternion-slerp Hand_L/R between two world/prop basis targets (eliminates 1-frame 90-deg wrist snaps & seated exit pops!).
func _aim_hand_bone_blend_bases(
	skel: Skeleton3D,
	bones: Dictionary,
	side: String,
	prop_basis_a: Basis,
	world_basis_a: Basis,
	prop_basis_b: Basis,
	world_basis_b: Basis,
	ab_t: float,
	blend := 1.0
) -> void:
	var h_key := "Hand_" + side
	var f_key := "ForeArm_" + side
	if skel == null or blend <= 0.001 or not (bones.has(h_key) and bones.has(f_key)):
		return
	var hand_info: Dictionary = bones[h_key]
	var forearm_info: Dictionary = bones[f_key]
	var hand_idx: int = int(hand_info["idx"])
	var forearm_idx: int = int(forearm_info["idx"])
	var skel_gbasis_inv := skel.global_transform.basis.orthonormalized().inverse()
	var forearm_gbasis_inv := skel.get_bone_global_pose(forearm_idx).basis.orthonormalized().inverse()
	var local_a := (forearm_gbasis_inv * (skel_gbasis_inv * world_basis_a.orthonormalized() * prop_basis_a.inverse())).orthonormalized()
	var local_b := (forearm_gbasis_inv * (skel_gbasis_inv * world_basis_b.orthonormalized() * prop_basis_b.inverse())).orthonormalized()
	var q_a := local_a.get_rotation_quaternion()
	var q_b := local_b.get_rotation_quaternion()
	var goal_q := q_a.slerp(q_b, clampf(ab_t, 0.0, 1.0))
	var rest_q: Quaternion = hand_info["rest_rot"]
	skel.set_bone_pose_rotation(hand_idx, rest_q.slerp(goal_q, clampf(blend, 0.0, 1.0)))

func _fix_character_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED
					# Preserve real region-painted PBR metallic/roughness textures (glossy eyes, metallic gold/brass, matte fur/cloth)!
					if sm.metallic_texture == null and sm.roughness_texture == null and sm.metallic > 0.25:
						sm.metallic = 0.04
						sm.roughness = maxf(sm.roughness, 0.78)
					mi.set_surface_override_material(s, sm)
	for ch in node.get_children():
		_fix_character_materials(ch)

func _set_bone_euler(skel: Skeleton3D, bones: Dictionary, bname: String, euler: Vector3, scale_mult := Vector3.ONE, parent_space := false) -> void:
	if skel == null or not bones.has(bname):
		return
	var info: Dictionary = bones[bname]
	var idx: int = info["idx"]
	var base_q: Quaternion = info["rest_rot"]
	var delta_q := Quaternion.from_euler(euler)
	skel.set_bone_pose_rotation(idx, (delta_q * base_q) if parent_space else (base_q * delta_q))
	if scale_mult != Vector3.ONE:
		skel.set_bone_pose_scale(idx, info["rest_scale"] * scale_mult)
	else:
		skel.set_bone_pose_scale(idx, info["rest_scale"])

## Apply an Euler rotation expressed in character/skeleton space (+X pitch, +Y yaw, +Z roll),
## automatically converting into the bone's parent rest frame (critical for Shoulder/UpperArm chains!).
func _set_bone_skeleton_euler(skel: Skeleton3D, bones: Dictionary, bname: String, euler: Vector3) -> void:
	if skel == null or not bones.has(bname):
		return
	var info: Dictionary = bones[bname]
	var idx: int = info["idx"]
	var base_q: Quaternion = info["rest_rot"]
	var p_grot: Quaternion = info["parent_grest_rot"]
	var q_skel := Quaternion.from_euler(euler)
	var delta_local: Quaternion = p_grot.inverse() * q_skel * p_grot
	skel.set_bone_pose_rotation(idx, delta_local * base_q)
	skel.set_bone_pose_scale(idx, info["rest_scale"])

## Exact 2-bone analytical IK for UpperArm_{L,R} -> ForeArm_{L,R} in character/skeleton space!
## Reads the CURRENT posed shoulder position & parent orientation so Spine/Chest/Shoulder tilts
## never pull Hand off its target (millimeter-accurate lip/mouth contact & seated tabletop hands!).
func _solve_arm_ik(skel: Skeleton3D, bones: Dictionary, side: String, target_wrist: Vector3, blend: float, pole_hint := Vector3.ZERO) -> void:
	if skel == null or blend <= 0.001:
		return
	var u_key := "UpperArm_" + side
	var f_key := "ForeArm_" + side
	var h_key := "Hand_" + side
	if not (bones.has(u_key) and bones.has(f_key) and bones.has(h_key)):
		return

	var sh_info: Dictionary = bones[u_key]
	var el_info: Dictionary = bones[f_key]
	var wr_info: Dictionary = bones[h_key]

	var p_sh_rest: Vector3 = sh_info["grest_pos"]
	var p_el_rest: Vector3 = el_info["grest_pos"]
	var p_wr_rest: Vector3 = wr_info["grest_pos"]

	var l1 := p_sh_rest.distance_to(p_el_rest)
	var l2 := p_el_rest.distance_to(p_wr_rest)
	if l1 < 0.01 or l2 < 0.01:
		return

	var sh_idx: int = int(sh_info["idx"])
	var sh_parent_idx: int = int(sh_info["parent_idx"])
	var p_sh: Vector3 = skel.get_bone_global_pose(sh_idx).origin
	var cur_u_parent_grot: Quaternion = (
		skel.get_bone_global_pose(sh_parent_idx).basis.get_rotation_quaternion()
		if sh_parent_idx >= 0
		else Quaternion.IDENTITY
	)

	var to_t := target_wrist - p_sh
	var dist := clampf(to_t.length(), absf(l1 - l2) + 0.015, (l1 + l2) * 0.985)
	var dir_t := to_t.normalized()

	var eff_pole := pole_hint
	if eff_pole.length_squared() < 0.0001:
		eff_pole = Vector3(0.74, -0.56, 0.36) if side == "L" else Vector3(-0.74, -0.56, 0.36)
	var pole := eff_pole.normalized()
	var ortho_v := pole - dir_t * pole.dot(dir_t)
	if ortho_v.length_squared() < 0.0001:
		ortho_v = Vector3.DOWN.cross(dir_t)
	var ortho := ortho_v.normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var solved_el := p_sh + dir_t * (l1 * cos_a) + ortho * (l1 * sin_a)

	# UpperArm: align posed-parent rest arm vector to (solved_el - p_sh)
	var sh_rest_q: Quaternion = sh_info["rest_rot"]
	var sh_grest_q: Quaternion = sh_info["grest_rot"]
	var u_dir_local := (sh_grest_q.inverse() * (p_el_rest - p_sh_rest).normalized()).normalized()
	var cur_u_grot_at_rest: Quaternion = cur_u_parent_grot * sh_rest_q
	var cur_u_rest_dir := (cur_u_grot_at_rest * u_dir_local).normalized()
	var targ_u_dir := (solved_el - p_sh).normalized()
	var q_u_world := _quat_from_to(cur_u_rest_dir, targ_u_dir)
	var q_u_local_delta: Quaternion = cur_u_parent_grot.inverse() * q_u_world * cur_u_parent_grot
	var q_u_goal: Quaternion = q_u_local_delta * sh_rest_q
	var q_u_pose: Quaternion = sh_rest_q.slerp(q_u_goal, blend)
	skel.set_bone_pose_rotation(sh_idx, q_u_pose)

	# ForeArm: align forearm vector after posed UpperArm rotation to (target_wrist - solved_el)
	var el_rest_q: Quaternion = el_info["rest_rot"]
	var el_grest_q: Quaternion = el_info["grest_rot"]
	var f_dir_local := (el_grest_q.inverse() * (p_wr_rest - p_el_rest).normalized()).normalized()
	var f_parent_grot: Quaternion = cur_u_parent_grot * q_u_pose
	var cur_f_dir := ((f_parent_grot * el_rest_q) * f_dir_local).normalized()
	var targ_f_dir := (target_wrist - solved_el).normalized()
	var q_f_world := _quat_from_to(cur_f_dir, targ_f_dir)
	var q_f_local_delta: Quaternion = f_parent_grot.inverse() * q_f_world * f_parent_grot
	var q_f_goal: Quaternion = q_f_local_delta * el_rest_q
	var q_f_pose: Quaternion = el_rest_q.slerp(q_f_goal, blend)
	skel.set_bone_pose_rotation(int(el_info["idx"]), q_f_pose)

func _solve_right_arm_ik(skel: Skeleton3D, bones: Dictionary, target_wrist: Vector3, blend: float, pole_hint := Vector3(-0.74, -0.56, 0.36)) -> void:
	_solve_arm_ik(skel, bones, "R", target_wrist, blend, pole_hint)

## Procedural seated leg posing for full-body standing rigs (synced with @model-3d #7):
## Thigh_L/R: X = -88 deg (-1.536 rad) pitches forward (+Z) with slight ±6 deg outward knee splay.
## Shin_L/R:  X = +88 deg (+1.536 rad) bends knees vertically down (-Y).
## Foot_L/R:  level & flat on tavern floor.
func _apply_seated_legs(skel: Skeleton3D, bones: Dictionary, cid: String, dead_g := 0.0) -> void:
	if skel == null or not (bones.has("Thigh_L") and bones.has("Shin_L")):
		return
	var splay_z := (0.10 if cid == "don-porky" else 0.087) + dead_g * 0.045
	# Keep thighs slightly lifted/level when slumped forward so feet NEVER sink below Y=0.0!
	var thigh_x := -1.536 - dead_g * 0.035
	var shin_x := 1.536 + dead_g * 0.075
	_set_bone_skeleton_euler(skel, bones, "Thigh_L", Vector3(thigh_x, 0.0, splay_z))
	_set_bone_skeleton_euler(skel, bones, "Thigh_R", Vector3(thigh_x, 0.0, -splay_z))
	_set_bone_skeleton_euler(skel, bones, "Shin_L", Vector3(shin_x, 0.0, -splay_z * 0.35))
	_set_bone_skeleton_euler(skel, bones, "Shin_R", Vector3(shin_x, 0.0, splay_z * 0.35))
	_set_bone_skeleton_euler(skel, bones, "Foot_L", Vector3(0.06 * dead_g, 0.0, 0.0))
	_set_bone_skeleton_euler(skel, bones, "Foot_R", Vector3(0.06 * dead_g, 0.0, 0.0))

## Returns seated resting wrist target in Skeleton3D space (above TABLE_RIM_Y = 0.909m).
## Seamlessly supports BOTH new full-body standing rigs AND legacy pre-seated rigs!
func _get_seated_rest_wrist(r: Dictionary, side: String) -> Vector3:
	var bones: Dictionary = r["bones"]
	var h_key := "Hand_" + side
	if not bool(r.get("has_legs", false)):
		if bones.has(h_key):
			return bones[h_key]["grest_pos"]
		return Vector3(0.24 if side == "L" else -0.24, 0.94, 0.25)
	var cid: String = str(r["cid"])
	var root: Node3D = r["root"]
	var seat_off: Vector3 = r.get("seat_base_pos", Vector3.ZERO)
	var wspec: Vector3 = SEATED_REST_WRIST.get(cid, Vector3(0.23, 0.942, 0.252))
	var wx: float = wspec.x if side == "L" else -wspec.x
	var wy_skel: float = wspec.y - root.position.y - seat_off.y
	var wz_skel: float = wspec.z - seat_off.z
	return Vector3(wx, wy_skel, wz_skel)

## Minimum Y coordinate in Skeleton3D space that clears the tabletop rim (world Y = 0.955m incl. palm/forearm thickness).
func _get_rim_min_skel_y(r: Dictionary, world_clearance_y := 0.955) -> float:
	if not bool(r.get("has_legs", false)):
		return world_clearance_y
	var root: Node3D = r["root"]
	var seat_off: Vector3 = r.get("seat_base_pos", Vector3.ZERO)
	return world_clearance_y - root.position.y - seat_off.y

## Dynamic posed mouth/lips/beak coordinate in Skeleton3D space (tracks Head tilt, lean & yaw every frame!).
func _get_character_mouth_skel_pos(r: Dictionary, for_drink := false) -> Vector3:
	var skel: Skeleton3D = r["skel"]
	var bones: Dictionary = r["bones"]
	var cid: String = str(r["cid"])
	var local_off: Vector3
	if for_drink:
		local_off = r.get("drink_mouth_head_local", CHAR_DRINK_MOUTH_HEAD_LOCAL.get(cid, Vector3(0.0, 0.095, 0.275)))
	else:
		local_off = r.get("mouth_head_local", CHAR_MOUTH_HEAD_LOCAL.get(cid, Vector3(0.0, 0.105, 0.275)))
	if skel != null and bones.has("Head"):
		var h_idx: int = int(bones["Head"]["idx"])
		var head_pose: Transform3D = skel.get_bone_global_pose(h_idx)
		return head_pose * local_off
	return Vector3(0.0, 1.26, 0.30)

func _build_landlord_owl() -> void:
	landlord_root.position = Vector3(0.58, 0.36, -3.23)
	landlord_root.rotation.y = PI
	add_child(landlord_root)

	var inst := Props3D._instantiate_glb("res://assets/models/rigged/landlord-owl.glb")
	_fix_character_materials(inst)
	landlord_root.add_child(inst)
	landlord_skel = _find_skeleton(inst)
	landlord_bones = _cache_bones(landlord_skel)
	# Fit Landlord Owl cleanly inside the bartender aisle (z in [-3.43, -3.04]) with belly & arms cleanly above the Y=1.04m bar counter!
	if landlord_bones.has("Thigh_L"):
		landlord_root.position = Vector3(0.58, 0.64, -3.205)
		landlord_root.scale = Vector3(0.76, 0.80, 0.55)
	landlord_blends = _cache_blend_shapes(inst)
	landlord_expr_cur = _make_empty_expr_dict()
	landlord_expr_tgt = _make_empty_expr_dict()
	landlord_swivel = 0.0
	landlord_lean = 0.0

	landlord_light.position = Vector3(0, 1.85, 0.85)
	landlord_light.light_color = Color(1.0, 0.76, 0.36)
	landlord_light.light_energy = 0.42
	landlord_light.omni_range = 2.4
	landlord_light.light_volumetric_fog_energy = 0.0
	landlord_root.add_child(landlord_light)

## ---------- LIAR'S BAR-STYLE STANDING CHARACTER LINEUP STAGE (TITLE SCREEN) ----------
func _build_lineup_stage_lights() -> void:
	# 1. Broad warm overhead tavern wash illuminating all 4 standing full-body silhouettes cleanly
	lineup_overhead_spot.position = Vector3(0.0, 3.65, 0.72)
	lineup_overhead_spot.light_color = Color(1.0, 0.80, 0.56)
	lineup_overhead_spot.light_energy = 5.4
	lineup_overhead_spot.light_volumetric_fog_energy = 1.6
	lineup_overhead_spot.spot_range = 8.5
	lineup_overhead_spot.spot_angle = 54.0
	lineup_overhead_spot.spot_angle_attenuation = 1.15
	lineup_overhead_spot.shadow_enabled = false
	lineup_overhead_spot.visible = false
	add_child(lineup_overhead_spot)
	lineup_overhead_spot.look_at(Vector3(0.0, 0.82, -0.24), Vector3.UP)

	# 2. Tight golden-amber hero spotlight that smoothly tracks the selected character!
	lineup_select_spot.position = Vector3(1.42, 3.35, 1.15)
	lineup_select_spot.light_color = Color(1.0, 0.86, 0.58)
	lineup_select_spot.light_energy = 7.2
	lineup_select_spot.light_volumetric_fog_energy = 2.8
	lineup_select_spot.spot_range = 7.5
	lineup_select_spot.spot_angle = 20.5
	lineup_select_spot.spot_angle_attenuation = 1.35
	lineup_select_spot.shadow_enabled = true
	lineup_select_spot.visible = false
	add_child(lineup_select_spot)

	# 3. Warm brass rim light gliding behind the selected character to carve out their silhouette
	lineup_rim_light.position = Vector3(1.42, 1.65, -0.95)
	lineup_rim_light.light_color = Color(1.0, 0.72, 0.34)
	lineup_rim_light.light_energy = 2.4
	lineup_rim_light.omni_range = 2.8
	lineup_rim_light.light_volumetric_fog_energy = 0.0
	lineup_rim_light.visible = false
	add_child(lineup_rim_light)

	# 4. Subtle warm kerosene spotlight pool on the floorboards under the selected character's feet
	var halo_q := PlaneMesh.new()
	halo_q.size = Vector2(1.22, 1.22)
	lineup_floor_halo.mesh = halo_q
	lineup_floor_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lineup_floor_halo.position = Vector3(1.42, 0.006, -0.14)
	var hsh := Shader.new()
	hsh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.95, 0.72, 0.32, 0.34);
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float core = smoothstep(0.92, 0.08, r);
	float ring = exp(-pow((r - 0.64) / 0.055, 2.0)) * 0.42;
	float a = clamp(core * 0.52 + ring, 0.0, 1.0) * tint.a;
	ALBEDO = tint.rgb * (0.85 + ring * 0.75);
	ALPHA = a;
}
"""
	var hmat := ShaderMaterial.new()
	hmat.shader = hsh
	lineup_floor_halo.material_override = hmat
	lineup_floor_halo.visible = false
	lineup_stage_root.add_child(lineup_floor_halo)

func rebuild_lineup_stage() -> void:
	for k in lineup_rigs.keys():
		var old_root: Node3D = lineup_rigs[k].get("root", null)
		if is_instance_valid(old_root):
			old_root.queue_free()
	lineup_rigs.clear()

	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var slot: Dictionary = LINEUP_SLOTS.get(cid, {"pos": Vector3(-1.42 + float(i) * 0.95, 0.0, -0.24), "rot_y": 0.0})

		var r_root := Node3D.new()
		var base_pos: Vector3 = slot["pos"]
		var base_rot_y: float = float(slot["rot_y"])
		r_root.position = base_pos
		r_root.rotation.y = base_rot_y
		lineup_stage_root.add_child(r_root)

		var char_inst := Props3D._instantiate_glb(prof["model"])
		_fix_character_materials(char_inst)
		r_root.add_child(char_inst)

		var skel := _find_skeleton(char_inst)
		var bones := _cache_bones(skel)
		var blends := _cache_blend_shapes(char_inst)
		var has_legs := bones.has("Thigh_L") and bones.has("Shin_L")

		# Dedicated subtle front/face fill so unselected characters stay warmly readable
		var fill := OmniLight3D.new()
		fill.position = Vector3(0.0, 1.38, 0.95)
		fill.light_color = Color(1.0, 0.82, 0.56)
		fill.light_energy = 0.55 if cid == _lineup_selected_id else 0.24
		fill.omni_range = 2.2
		fill.light_volumetric_fog_energy = 0.0
		r_root.add_child(fill)

		# Signature 3D Hand Prop per character so EVERY standing hero tells an instant visual story!
		var stand_cigar: Props3D.LitCigarNode = null
		var stand_prop: Node3D = null
		if skel != null and bones.has("Hand_R"):
			var h_ba := BoneAttachment3D.new()
			h_ba.bone_name = str(bones["Hand_R"]["raw_name"])
			skel.add_child(h_ba)
			match cid:
				"don-porky":
					# Smoking Havana Cigar with glowing red ember & live rising wisps!
					var cpiv := Node3D.new()
					cpiv.position = CIGAR_HAND_LOCAL_POS + Vector3(-0.018, 0.020, 0.008)
					cpiv.basis = _cigar_hand_local_basis()
					h_ba.add_child(cpiv)
					stand_cigar = Props3D.build_lit_cigar()
					stand_cigar.position = Vector3(0.0, 0.0, 0.038)
					stand_cigar.scale = Vector3(1.42, 1.42, 1.42)
					stand_cigar.set_emitting(cid == _lineup_selected_id)
					cpiv.add_child(stand_cigar)
					stand_prop = stand_cigar
				"clucky":
					# Gleaming 3D "PEEK" Golden Tarot Cheat Card pinched in his right claw!
					var card_piv := Node3D.new()
					card_piv.position = Vector3(-0.018, 0.078, 0.022)
					card_piv.basis = _drink_hand_local_basis() * Basis(Vector3.UP, 0.35)
					h_ba.add_child(card_piv)
					stand_prop = _build_standing_cheat_card("PEEK")
					card_piv.add_child(stand_prop)
				"madame-foxy":
					# Crystal Amber Whiskey Glass held gracefully at chest height!
					var gpiv := Node3D.new()
					gpiv.position = DRINK_HAND_LOCAL_POS + Vector3(0.006, 0.012, 0.010)
					gpiv.basis = _drink_hand_local_basis()
					h_ba.add_child(gpiv)
					var wg := Props3D.build_whiskey_glass()
					Props3D._set_coaster_visible(wg, false)
					wg.position = Vector3(0.0, -0.026, 0.012)
					wg.scale = Vector3(1.12, 1.12, 1.12)
					gpiv.add_child(wg)
					stand_prop = wg
				"deadpan-shiba":
					# Iconic Brass Russian-Roulette Revolver gripped calmly in his right paw!
					var rpiv := Node3D.new()
					rpiv.position = REVOLVER_HAND_LOCAL_POS
					rpiv.basis = _revolver_hand_local_basis()
					h_ba.add_child(rpiv)
					var rev := Props3D._instantiate_glb("res://assets/models/revolver.glb")
					rev.position = Vector3(0.0, 0.074, 0.105)
					rev.scale = Vector3(0.84, 0.84, 0.84)
					rpiv.add_child(rev)
					stand_prop = rev

		lineup_rigs[cid] = {
			"cid": cid,
			"slot_idx": i,
			"root": r_root,
			"char_inst": char_inst,
			"skel": skel,
			"bones": bones,
			"blends": blends,
			"has_legs": has_legs,
			"fill_light": fill,
			"stand_cigar": stand_cigar,
			"stand_prop": stand_prop,
			"base_pos": base_pos,
			"base_rot_y": base_rot_y,
			"cur_step": 1.0 if cid == _lineup_selected_id else 0.0,
			"cur_hover": 0.0,
			"cur_ready": 0.0,
			"react_t": 0.0,
			"react_dur": 0.85,
			"react_kind": "pick",
			"expr_cur": _make_empty_expr_dict(),
			"expr_tgt": _make_empty_expr_dict(),
			"blink_timer": randf_range(1.2, 3.6),
			"blink_t": 0.0,
			"blink_dur": 0.16,
			"double_blink_queued": false,
			"ear_twitch_timer": randf_range(2.2, 5.2),
			"ear_twitch_t": 0.0,
			"ear_twitch_side": 1.0,
			"clucky_saccade_timer": randf_range(1.4, 2.4),
			"clucky_saccade_yaw": 0.0,
			"clucky_saccade_roll": 0.0,
			"clucky_cur_yaw": 0.0,
			"clucky_cur_roll": 0.0,
			"stand_beat": "none",
			"stand_beat_t": 0.0,
			"stand_beat_dur": 2.6,
			"stand_beat_cd": randf_range(1.6, 3.0),
			"stand_beat_idx": 0,
			"stand_hd_y": 0.0,
			"stand_hd_vy": 0.0,
			"stand_hd_p": 0.0,
			"stand_hd_vp": 0.0,
			"stand_hd_r": 0.0,
			"stand_hd_vr": 0.0,
			"stand_comb_p": 0.0,
			"stand_comb_v": 0.0,
			"stand_ear_p": 0.0,
			"stand_ear_v": 0.0,
			"cur_wr_l": Vector3.ZERO,
			"cur_wr_r": Vector3.ZERO,
			"wr_init": false,
			"phase_off": float(i) * 1.65,
			"height": float(CHAR_STANDING_HEIGHTS.get(cid, 1.65)),
		}
	_lineup_built = true
	if lineup_rigs.has(_lineup_selected_id):
		var sp: Vector3 = lineup_rigs[_lineup_selected_id]["base_pos"]
		_lineup_spot_pos_cur = sp + Vector3(0.0, 0.95, 0.24)
		_lineup_halo_pos_cur = sp + Vector3(0.0, 0.006, 0.24)

func _build_standing_cheat_card(ctype: String) -> Node3D:
	# Crisp 2-sided gold-trimmed tarot cheat card prop for Clucky's Home Screen sneak-peek gag!
	var holder := Node3D.new()
	var cw := 0.115
	var ch := 0.172
	var body := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(cw, ch, 0.004)
	body.mesh = bmesh
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.86, 0.68, 0.28)
	rim_mat.metallic = 0.65
	rim_mat.roughness = 0.32
	body.material_override = rim_mat
	body.position = Vector3(0.0, ch * 0.42, 0.0)
	holder.add_child(body)

	var face_tex_path := "res://assets/ui/card-peek.jpg" if ctype == "PEEK" else "res://assets/ui/card-swap.jpg"
	var face_tex := load(face_tex_path) as Texture2D
	var fmat := StandardMaterial3D.new()
	fmat.albedo_texture = face_tex
	fmat.albedo_color = Color(1.0, 0.96, 0.88)
	fmat.roughness = 0.35
	fmat.emission_enabled = true
	fmat.emission = Color(0.22, 0.16, 0.06)
	fmat.emission_energy_multiplier = 0.45
	var fquad := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(cw * 0.92, ch * 0.93)
	fquad.mesh = fq
	fquad.material_override = fmat
	fquad.position = Vector3(0.0, ch * 0.42, 0.0026)
	holder.add_child(fquad)

	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.26, 0.06, 0.09)
	bmat.roughness = 0.42
	bmat.metallic = 0.25
	var bquad := MeshInstance3D.new()
	bquad.mesh = fq
	bquad.material_override = bmat
	bquad.position = Vector3(0.0, ch * 0.42, -0.0026)
	bquad.rotation.y = PI
	holder.add_child(bquad)
	return holder

func _apply_stage_visibility() -> void:
	var standing_on := (_stage_preset == StagePreset.HOME_HERO or _stage_preset == StagePreset.ROOM_STAGE)
	var ambient_table_on := (_stage_preset == StagePreset.AMBIENT or _stage_preset == StagePreset.TABLE_WIDE)
	var match_on := (_stage_preset == StagePreset.SEATED_FPS)
	var table_props_on := match_on or ambient_table_on

	lineup_stage_root.visible = standing_on
	lineup_overhead_spot.visible = standing_on
	lineup_select_spot.visible = standing_on
	lineup_rim_light.visible = standing_on
	lineup_floor_halo.visible = (_stage_preset == StagePreset.HOME_HERO)

	if _lineup_built:
		for cid in lineup_rigs.keys():
			var lr: Dictionary = lineup_rigs[cid]
			var r_root: Node3D = lr["root"]
			if not is_instance_valid(r_root):
				continue
			if _stage_preset == StagePreset.HOME_HERO:
				r_root.visible = (str(cid) == _lineup_selected_id)
			elif _stage_preset == StagePreset.ROOM_STAGE:
				r_root.visible = true
			else:
				r_root.visible = false
			var sc: Props3D.LitCigarNode = lr.get("stand_cigar", null)
			if is_instance_valid(sc):
				sc.set_emitting(standing_on and r_root.visible)

	if is_instance_valid(_tavern_table_node):
		_tavern_table_node.visible = table_props_on
	if is_instance_valid(_ashtray_node):
		_ashtray_node.visible = table_props_on
	if is_instance_valid(_ashtray_smoke_node):
		_ashtray_smoke_node.visible = table_props_on
	if is_instance_valid(_neon_sign_node):
		# Hide 3D back-wall neon logo on pre-match screens so 2D crests/top bars read crisply without overlap
		_neon_sign_node.visible = match_on
	for wg in seat_glasses.values():
		if is_instance_valid(wg):
			wg.visible = table_props_on
	players_root.visible = match_on
	cards_root.visible = match_on
	opponent_cards_root.visible = match_on
	card_vfx_root.visible = match_on
	mystery_box.visible = table_props_on

	if ambient_table_on:
		mystery_box.slide_to(Vector3(-0.16, TABLE_Y, -0.08), 0.28)
		mystery_box.set_lid_mode("closed")
		revolver.visible = true
		revolver.position = Vector3(0.32, TABLE_Y + 0.024, 0.22)
		revolver.rotation = Vector3(0.0, -0.68, PI * 0.5)
		revolver.scale = Vector3.ONE
		table_proj_root.visible = false
		snipe_spotlight.visible = false
	elif standing_on:
		revolver.visible = false
		revolver.position = Vector3.ZERO
		revolver.rotation = Vector3.ZERO
		revolver.scale = Vector3.ONE
		table_proj_root.visible = false
		snipe_spotlight.visible = false

func _compute_stage_camera_goal(preset: int, with_drift := true) -> Dictionary:
	var par_x := clampf(-look_yaw * 0.55, -0.14, 0.14) if with_drift else 0.0
	var par_y := clampf((look_pitch + 0.14) * 0.32, -0.06, 0.06) if with_drift else 0.0
	match preset:
		StagePreset.AMBIENT:
			var drift_pos := Vector3(
				sin(elapsed * 0.14) * 0.14 + par_x * 0.65,
				sin(elapsed * 0.19 + 0.8) * 0.032 + par_y * 0.55,
				cos(elapsed * 0.11) * 0.07
			) if with_drift else Vector3.ZERO
			var drift_tgt := Vector3(
				sin(elapsed * 0.10) * 0.05,
				cos(elapsed * 0.15) * 0.02,
				0.0
			) if with_drift else Vector3.ZERO
			return {
				"pos": AMBIENT_CAM_POS + drift_pos,
				"target": AMBIENT_CAM_TARGET + drift_tgt,
				"fov": AMBIENT_CAM_FOV,
			}
		StagePreset.HOME_HERO:
			var drift_pos := Vector3(
				par_x * 0.75 + sin(elapsed * 0.18) * 0.035,
				par_y * 0.60 + cos(elapsed * 0.22) * 0.015,
				0.0
			) if with_drift else Vector3.ZERO
			return {
				"pos": HOME_HERO_CAM_POS + drift_pos,
				"target": HOME_HERO_CAM_TARGET,
				"fov": HOME_HERO_CAM_FOV,
			}
		StagePreset.TABLE_WIDE:
			var drift_pos := Vector3(
				sin(elapsed * 0.13 + 1.2) * 0.12 + par_x * 0.50,
				cos(elapsed * 0.17) * 0.028 + par_y * 0.45,
				sin(elapsed * 0.10) * 0.06
			) if with_drift else Vector3.ZERO
			var drift_tgt := Vector3(
				cos(elapsed * 0.11) * 0.04,
				sin(elapsed * 0.14) * 0.015,
				0.0
			) if with_drift else Vector3.ZERO
			return {
				"pos": TABLE_WIDE_CAM_POS + drift_pos,
				"target": TABLE_WIDE_CAM_TARGET + drift_tgt,
				"fov": TABLE_WIDE_CAM_FOV,
			}
		StagePreset.ROOM_STAGE:
			var drift_pos := Vector3(
				par_x * 0.45 + sin(elapsed * 0.18) * 0.025,
				par_y * 0.40,
				0.0
			) if with_drift else Vector3.ZERO
			return {
				"pos": ROOM_STAGE_CAM_POS + drift_pos,
				"target": ROOM_STAGE_CAM_TARGET,
				"fov": ROOM_STAGE_CAM_FOV,
			}
		_:
			return {
				"pos": cam_base_pos,
				"target": cam_base_pos + Vector3(0.0, -0.18, -1.0),
				"fov": 54.0,
			}

func _snap_camera_to_stage_preset(preset: int) -> void:
	if preset == StagePreset.SEATED_FPS:
		current_cam_pos = cam_base_pos
		current_yaw = look_yaw
		current_pitch = look_pitch
		current_fov = 54.0
		_fp_head_roll = 0.0
		_fp_head_pitch = 0.0
		_fp_head_yaw = 0.0
		if is_instance_valid(camera):
			camera.position = current_cam_pos
			camera.rotation = Vector3(current_pitch, current_yaw, 0.0)
			camera.fov = current_fov
		return
	var goal := _compute_stage_camera_goal(preset, false)
	var pos: Vector3 = goal["pos"]
	var tgt: Vector3 = goal["target"]
	var d := (tgt - pos).normalized()
	current_cam_pos = pos
	current_yaw = atan2(-d.x, -d.z)
	current_pitch = asin(clampf(d.y, -0.95, 0.95))
	current_fov = float(goal["fov"])
	_fp_head_roll = 0.0
	_fp_head_pitch = 0.0
	_fp_head_yaw = 0.0
	if is_instance_valid(camera):
		camera.position = current_cam_pos
		camera.rotation = Vector3(current_pitch, current_yaw, 0.0)
		camera.fov = current_fov

func _normalize_room_stage_seats(seats: Array) -> void:
	_lobby_seats.clear()
	_lobby_char_to_seat.clear()
	_lobby_seat_char_ids = ["", "", "", ""]
	var used_chars: Dictionary = {}
	var normalized: Array = []
	if seats.is_empty():
		var remaining: Array[String] = []
		for c in GameCore.CHARACTER_ORDER:
			var c_str := str(c)
			if c_str != _lineup_selected_id:
				remaining.append(c_str)
		for i in range(4):
			var cid: String = _lineup_selected_id if i == 0 else remaining[(i - 1) % remaining.size()]
			normalized.append({"seat": i, "char_id": cid, "is_human": (i == 0), "ready": (i == 0), "is_host": (i == 0)})
	else:
		for i in range(4):
			if i < seats.size() and seats[i] is Dictionary:
				var sd: Dictionary = (seats[i] as Dictionary).duplicate(true)
				sd["seat"] = i
				normalized.append(sd)
			else:
				normalized.append({"seat": i, "char_id": str(GameCore.CHARACTER_ORDER[i % 4]), "is_human": false, "ready": false, "is_host": false})
	for i in range(4):
		var s: Dictionary = normalized[i]
		var cid := str(s.get("char_id", ""))
		var has_rig := lineup_rigs.has(cid) if _lineup_built else GameCore.CHARACTERS.has(cid)
		if not has_rig or used_chars.has(cid):
			for fallback_cid in GameCore.CHARACTER_ORDER:
				var fb_str := str(fallback_cid)
				var fb_ok := lineup_rigs.has(fb_str) if _lineup_built else GameCore.CHARACTERS.has(fb_str)
				if fb_ok and not used_chars.has(fb_str):
					cid = fb_str
					break
		s["char_id"] = cid
		used_chars[cid] = true
		_lobby_char_to_seat[cid] = i
		_lobby_seat_char_ids[i] = cid
		var is_ready_now := bool(s.get("ready", false))
		var prev_cid := _prev_lobby_seat_chars[i] if i < _prev_lobby_seat_chars.size() else ""
		var prev_ready := _prev_lobby_seat_ready[i] if i < _prev_lobby_seat_ready.size() else false
		if _lineup_built and lineup_rigs.has(cid):
			var lr: Dictionary = lineup_rigs[cid]
			if prev_cid != "" and prev_cid != cid:
				lr["react_kind"] = "enter"
				lr["react_dur"] = 0.72
				lr["react_t"] = 0.72
			elif is_ready_now and not prev_ready and prev_cid == cid:
				lr["react_kind"] = "ready"
				lr["react_dur"] = 0.85
				lr["react_t"] = 0.85
		_prev_lobby_seat_chars[i] = cid
		_prev_lobby_seat_ready[i] = is_ready_now
	_lobby_seats = normalized

func _snap_lineup_rigs_for_preset(preset: int) -> void:
	if not _lineup_built:
		return
	if preset == StagePreset.HOME_HERO:
		for cid in lineup_rigs.keys():
			var lr: Dictionary = lineup_rigs[cid]
			var r_root: Node3D = lr["root"]
			if not is_instance_valid(r_root):
				continue
			if str(cid) == _lineup_selected_id:
				r_root.visible = true
				r_root.position = HOME_HERO_CHAR_POS
				r_root.rotation.y = HOME_HERO_CHAR_ROT_Y + 0.30
				r_root.scale = Vector3(0.95, 0.95, 0.95)
				var sel_h: float = float(lr.get("height", 1.65))
				_lineup_spot_pos_cur = HOME_HERO_CHAR_POS + Vector3(0.0, sel_h * 0.56, 0.0)
				_lineup_halo_pos_cur = Vector3(HOME_HERO_CHAR_POS.x, 0.006, HOME_HERO_CHAR_POS.z)
			else:
				r_root.visible = false
				r_root.scale = Vector3.ONE
		_hero_switch_t = 0.0
	elif preset == StagePreset.ROOM_STAGE:
		for i in range(4):
			var cid := _lobby_seat_char_ids[i]
			if not lineup_rigs.has(cid):
				continue
			var lr: Dictionary = lineup_rigs[cid]
			var r_root: Node3D = lr["root"]
			if not is_instance_valid(r_root):
				continue
			var lt: Dictionary = LOBBY_SLOT_TRANSFORMS[i]
			var base_pos: Vector3 = lt["pos"]
			var base_rot_y: float = float(lt["rot_y"])
			var ls: Dictionary = _lobby_seats[i] if i < _lobby_seats.size() else {}
			var is_human := bool(ls.get("is_human", false))
			var is_ready := bool(ls.get("ready", false))
			var is_host := bool(ls.get("is_host", false))
			var z_off := 0.18 if (is_human and (is_ready or is_host)) else (0.08 if is_human else -0.08)
			r_root.visible = true
			r_root.position = base_pos + Vector3(0.0, 0.0, z_off)
			r_root.rotation.y = base_rot_y
			r_root.scale = Vector3.ONE

func get_stage_preset() -> int:
	return _stage_preset

func _ensure_fp_revolver_arm() -> void:
	if _fp_revolver_arm_built:
		return
	_fp_revolver_arm_built = true
	var fp_scale := 0.84
	var fp_mount_pos := Vector3(0.0, 0.088 * fp_scale, 0.125 * fp_scale)
	var fp_mount_basis := Basis.IDENTITY
	if ResourceLoader.exists("res://assets/models/rigged/fp_revolver_arm.glb"):
		var fp_arm := Props3D._instantiate_glb("res://assets/models/rigged/fp_revolver_arm.glb")
		fp_arm.scale = Vector3(fp_scale, fp_scale, fp_scale)
		fp_arm_holder.add_child(fp_arm)
		var mount_node := Props3D._find_named_node3d(fp_arm, ["RevolverMount", "GripAnchor", "HandSocket", "WeaponSocket"])
		if mount_node != null:
			var m_xf := Props3D._local_xform_in_ancestor(mount_node, fp_arm)
			fp_mount_pos = m_xf.origin * fp_arm.scale
			fp_mount_basis = m_xf.basis.orthonormalized()
	fp_revolver_mount.position = fp_mount_pos
	fp_revolver_mount.basis = fp_mount_basis

func _ensure_fp_drink_arm() -> void:
	if _fp_drink_arm_built:
		return
	_fp_drink_arm_built = true
	var fp_drink_bundle := Props3D.build_fp_drink_arm()
	var fp_drink_root: Node3D = fp_drink_bundle["root"]
	fp_drink_glass = fp_drink_bundle["glass"] as Node3D
	fp_drink_arm_has_model = bool(fp_drink_bundle["has_arm"])
	fp_drink_pivot.add_child(fp_drink_root)

func _ensure_fp_smoke_arm() -> void:
	if _fp_smoke_arm_built:
		return
	_fp_smoke_arm_built = true
	var fp_cigar_bundle := Props3D.build_fp_cigar_hand()
	var fp_cigar_hand: Node3D = fp_cigar_bundle["root"]
	fp_cigar_node = fp_cigar_bundle["cigar"] as Props3D.LitCigarNode
	fp_smoke_arm_has_model = bool(fp_cigar_bundle["has_arm"])
	fp_cigar_node.set_emitting(false)
	fp_smoke_pivot.add_child(fp_cigar_hand)

func _ensure_fp_point_arm() -> void:
	if _fp_point_arm_built:
		return
	_fp_point_arm_built = true
	var fp_point_bundle := Props3D.build_fp_point_arm()
	fp_point_pivot.add_child(fp_point_bundle["root"])
	fp_point_arm_has_model = bool(fp_point_bundle["has_arm"])
	fp_point_index_tip = fp_point_bundle["index_tip"] as Node3D

func _ensure_fp_coin_arm() -> void:
	if _fp_coin_arm_built:
		return
	_fp_coin_arm_built = true
	var fp_coin_bundle := Props3D.build_fp_coin_arm()
	fp_coin_pivot.add_child(fp_coin_bundle["root"])
	fp_coin_arm_has_model = bool(fp_coin_bundle["has_arm"])
	fp_coin_mount = fp_coin_bundle["coin_mount"] as Node3D
	fp_held_coin = fp_coin_bundle["held_coin"] as Node3D

func _ensure_fp_cheat_cards() -> void:
	if _fp_cards_built:
		return
	_fp_cards_built = true
	fp_card_peek = Props3D.build_fp_cheat_card("PEEK")
	fp_card_swap = Props3D.build_fp_cheat_card("SWAP")
	fp_card_peek.visible = false
	fp_card_swap.visible = false
	fp_card_pivot.add_child(fp_card_peek)
	fp_card_pivot.add_child(fp_card_swap)

func _clear_lineup_stage() -> void:
	for k in lineup_rigs.keys():
		var old_root: Node3D = lineup_rigs[k].get("root", null)
		if is_instance_valid(old_root):
			old_root.queue_free()
	lineup_rigs.clear()
	_lineup_built = false

func _clear_match_players() -> void:
	_detach_revolver_to_world()
	_cancel_fp_social()
	_restore_all_seat_glasses()
	for ch in players_root.get_children():
		ch.queue_free()
	for ch in cards_root.get_children():
		ch.queue_free()
	for ch in opponent_cards_root.get_children():
		ch.queue_free()
	for ch in card_vfx_root.get_children():
		ch.queue_free()
	for ch in social_vfx_root.get_children():
		ch.queue_free()
	char_rigs.clear()
	chip_stacks.clear()
	nameplates_3d.clear()
	status_stamps_3d.clear()
	table_cards.clear()
	opponent_table_cards.clear()
	_pending_deal_slots.clear()
	_pending_opp_deal_slots.clear()
	_last_seat0_cards.clear()
	_last_opp_card_counts.clear()
	_flick_vfx_list.clear()
	_deal_vfx_list.clear()
	_deal_deck_node = null
	_deal_deck_layers.clear()
	_deal_deck_sink_t = -1.0
	_smoke_puff_list.clear()
	_smoke_ring_list.clear()
	_coin_vfx_list.clear()

func set_stage_preset(preset: int, seats: Array = [], instant := false) -> void:
	if preset < StagePreset.AMBIENT or preset > StagePreset.SEATED_FPS:
		preset = StagePreset.AMBIENT
	var prev_preset := _stage_preset
	_stage_preset = preset
	is_title_mode = (preset != StagePreset.SEATED_FPS)
	_title_lineup_mode = (preset == StagePreset.HOME_HERO or preset == StagePreset.ROOM_STAGE)
	_lobby_stage_mode = (preset == StagePreset.ROOM_STAGE)

	if preset != StagePreset.SEATED_FPS:
		_detach_revolver_to_world()
		_cancel_fp_social()
		set_spectator_mode(false)
		landlord_rent_mode = false
		if prev_preset == StagePreset.SEATED_FPS and (not char_rigs.is_empty() or players_root.get_child_count() > 0):
			_clear_match_players()

	match preset:
		StagePreset.HOME_HERO:
			if not _lineup_built:
				rebuild_lineup_stage()
			_lobby_seats.clear()
			_lobby_char_to_seat.clear()
			_lobby_seat_char_ids = ["", "", "", ""]
			_lobby_speaker_rms = [0.0, 0.0, 0.0, 0.0]
			if prev_preset != StagePreset.HOME_HERO or instant:
				_snap_lineup_rigs_for_preset(StagePreset.HOME_HERO)
		StagePreset.ROOM_STAGE:
			if not _lineup_built:
				rebuild_lineup_stage()
			_lineup_hovered_id = ""
			_normalize_room_stage_seats(seats)
			if prev_preset != StagePreset.ROOM_STAGE or instant:
				_snap_lineup_rigs_for_preset(StagePreset.ROOM_STAGE)
		StagePreset.AMBIENT, StagePreset.TABLE_WIDE:
			_lobby_seats.clear()
			_lobby_char_to_seat.clear()
			_lobby_seat_char_ids = ["", "", "", ""]
			_lobby_speaker_rms = [0.0, 0.0, 0.0, 0.0]
			_lineup_hovered_id = ""
		StagePreset.SEATED_FPS:
			if _lineup_built:
				_clear_lineup_stage()
			_lobby_seats.clear()
			_lobby_char_to_seat.clear()
			_lobby_seat_char_ids = ["", "", "", ""]
			_lobby_speaker_rms = [0.0, 0.0, 0.0, 0.0]
			_lineup_hovered_id = ""
			if prev_preset != StagePreset.SEATED_FPS:
				if not _revolver_in_fp and _revolver_attached_pid == "":
					revolver.visible = false
					revolver.position = Vector3.ZERO
					revolver.rotation = Vector3.ZERO
					revolver.scale = Vector3.ONE
				if prev_preset == StagePreset.AMBIENT or prev_preset == StagePreset.TABLE_WIDE:
					mystery_box.slide_to(Vector3(0.0, TABLE_Y, 0.0), 0.0)
					mystery_box.set_lid_mode("closed")

	_apply_stage_visibility()
	if instant or (_in_seat_transition_midpoint and preset == StagePreset.SEATED_FPS):
		_snap_camera_to_stage_preset(preset)

func set_title_mode(enabled: bool, instant := false) -> void:
	set_stage_preset(StagePreset.HOME_HERO if enabled else StagePreset.SEATED_FPS, [], instant)

func set_title_lineup_mode(enabled: bool, instant := false) -> void:
	set_stage_preset(StagePreset.HOME_HERO if enabled else StagePreset.SEATED_FPS, [], instant)

func set_mouse_sensitivity(mult: float) -> void:
	_mouse_sensitivity = clampf(mult, 0.3, 2.5)

func set_lobby_stage_mode(active: bool, seats: Array = []) -> void:
	if active:
		set_stage_preset(StagePreset.ROOM_STAGE, seats, false)
	else:
		if _stage_preset == StagePreset.ROOM_STAGE:
			set_stage_preset(StagePreset.HOME_HERO, [], false)
		else:
			_lobby_stage_mode = false
			_lobby_seats.clear()
			_lobby_char_to_seat.clear()
			_lobby_seat_char_ids = ["", "", "", ""]
			_lobby_speaker_rms = [0.0, 0.0, 0.0, 0.0]

func set_lobby_speaker_rms(seat_index: int, rms: float) -> void:
	if seat_index < 0 or seat_index >= _lobby_speaker_rms.size():
		return
	_lobby_speaker_rms[seat_index] = clampf(rms, 0.0, 1.0)

func _ensure_transition_curtain() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer):
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = 95
	add_child(_transition_layer)
	_transition_curtain = ColorRect.new()
	_transition_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_curtain.color = Color(0.055, 0.035, 0.024, 0.0)
	_transition_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_curtain.visible = false
	_transition_layer.add_child(_transition_curtain)

## Smooth 0.35s camera draw-in + dark velvet curtain handoff from HOME_HERO / ROOM_STAGE to seated match
func begin_seat_transition(on_midpoint: Callable) -> void:
	if not is_inside_tree():
		_in_seat_transition_midpoint = true
		if on_midpoint.is_valid():
			on_midpoint.call()
		_in_seat_transition_midpoint = false
		return
	_ensure_transition_curtain()
	if _seat_transition_tw != null and _seat_transition_tw.is_valid():
		_seat_transition_tw.kill()
	_transition_curtain.visible = true
	_transition_curtain.color.a = 0.0
	_transition_fov_bias = 0.0
	_seat_transition_tw = create_tween()
	_seat_transition_tw.set_parallel(true)
	_seat_transition_tw.tween_property(_transition_curtain, "color:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_seat_transition_tw.tween_property(self, "_transition_fov_bias", -5.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_seat_transition_tw.chain().tween_callback(func() -> void:
		_transition_fov_bias = 0.0
		_in_seat_transition_midpoint = true
		if on_midpoint.is_valid():
			on_midpoint.call()
		_in_seat_transition_midpoint = false
	)
	_seat_transition_tw.tween_property(_transition_curtain, "color:a", 0.0, 0.19).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_seat_transition_tw.chain().tween_callback(func() -> void:
		if is_instance_valid(_transition_curtain):
			_transition_curtain.visible = false
	)

func set_title_selected_character(char_id: String, trigger_reaction := true) -> void:
	set_lineup_selected(char_id, trigger_reaction)

func set_lineup_selected(char_id: String, trigger_reaction := true) -> void:
	if not GameCore.CHARACTERS.has(char_id):
		return
	var changed := (_lineup_selected_id != char_id)
	_lineup_selected_id = char_id
	if not _lineup_built and _title_lineup_mode:
		rebuild_lineup_stage()
	if _stage_preset == StagePreset.HOME_HERO and _lineup_built:
		for cid in lineup_rigs.keys():
			var rig: Dictionary = lineup_rigs[cid]
			var rig_root: Node3D = rig["root"]
			if not is_instance_valid(rig_root):
				continue
			var show_this := (str(cid) == _lineup_selected_id)
			rig_root.visible = show_this
			if show_this and changed:
				rig_root.position = HOME_HERO_CHAR_POS
				rig_root.rotation.y = HOME_HERO_CHAR_ROT_Y + 0.34
				rig_root.scale = Vector3(0.94, 0.94, 0.94)
				_hero_switch_t = 0.0
	if lineup_rigs.has(char_id) and (trigger_reaction or changed):
		var lr: Dictionary = lineup_rigs[char_id]
		lr["react_kind"] = "enter" if changed else "pick"
		lr["react_dur"] = 0.85
		lr["react_t"] = 0.85

func set_lineup_hovered(char_id: String) -> void:
	if char_id != "" and not GameCore.CHARACTERS.has(char_id):
		char_id = ""
	_lineup_hovered_id = char_id

func _project_standing_anchor(base_w: Vector3, cid: String, h: float) -> Dictionary:
	var hw: float = 0.42 if cid == "don-porky" else 0.34
	var foot_w := base_w + Vector3(0.0, 0.0, 0.06)
	var head_w := base_w + Vector3(0.0, h + 0.04, 0.0)
	var behind := camera.is_position_behind(base_w + Vector3(0.0, h * 0.5, 0.0))
	if behind:
		return {
			"visible": false,
			"foot": Vector2.ZERO,
			"head": Vector2.ZERO,
			"rect": Rect2(),
		}
	var foot_2d := camera.unproject_position(foot_w)
	var head_2d := camera.unproject_position(head_w)
	var left_2d := camera.unproject_position(base_w + Vector3(-hw, h * 0.52, 0.0))
	var right_2d := camera.unproject_position(base_w + Vector3(hw, h * 0.52, 0.0))
	var min_x := minf(left_2d.x, right_2d.x)
	var max_x := maxf(left_2d.x, right_2d.x)
	var min_y := minf(head_2d.y, foot_2d.y)
	var max_y := maxf(head_2d.y, foot_2d.y)
	var rect := Rect2(Vector2(min_x, min_y), Vector2(maxf(40.0, max_x - min_x), maxf(80.0, max_y - min_y)))
	return {
		"visible": true,
		"foot": foot_2d,
		"head": head_2d,
		"rect": rect,
	}

## Returns projected 2D screen anchors & bounding rects for currently visible standing characters (keyed by char_id).
func get_lineup_screen_anchors() -> Dictionary:
	var out: Dictionary = {}
	if not _title_lineup_mode or not _lineup_built or not is_inside_tree() or not is_instance_valid(camera):
		return out
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return out
	for cid in GameCore.CHARACTER_ORDER:
		if not lineup_rigs.has(cid):
			continue
		var lr: Dictionary = lineup_rigs[cid]
		var r_root: Node3D = lr["root"]
		if not is_instance_valid(r_root) or not r_root.is_inside_tree():
			continue
		if not r_root.visible:
			out[cid] = {"visible": false, "foot": Vector2.ZERO, "head": Vector2.ZERO, "rect": Rect2()}
			continue
		var h: float = float(lr.get("height", 1.65))
		out[cid] = _project_standing_anchor(r_root.global_position, str(cid), h)
	return out

## Returns projected 2D screen anchors of length 4 indexed STRICTLY by seat_idx (0..3) for ROOM_STAGE!
## Permanently decouples room seat foot-plates from GameCore.CHARACTER_ORDER so seat-label shifts are impossible.
func get_lobby_slot_screen_anchors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var can_project := (_stage_preset == StagePreset.ROOM_STAGE) and is_instance_valid(camera) and is_inside_tree()
	if can_project:
		var vp := get_viewport().get_visible_rect().size
		if vp.x < 10.0 or vp.y < 10.0:
			can_project = false

	for seat_idx in range(4):
		var cid := _lobby_seat_char_ids[seat_idx] if seat_idx < _lobby_seat_char_ids.size() else ""
		if not can_project:
			out.append({
				"visible": false,
				"foot": Vector2.ZERO,
				"head": Vector2.ZERO,
				"rect": Rect2(),
				"seat_idx": seat_idx,
				"char_id": cid,
			})
			continue

		var base_w := Vector3.ZERO
		var h: float = float(CHAR_STANDING_HEIGHTS.get(cid, 1.65))
		if cid != "" and _lineup_built and lineup_rigs.has(cid):
			var lr: Dictionary = lineup_rigs[cid]
			var r_root: Node3D = lr["root"]
			if is_instance_valid(r_root) and r_root.is_inside_tree():
				base_w = r_root.global_position
				h = float(lr.get("height", h))
			else:
				var lt_fb: Dictionary = LOBBY_SLOT_TRANSFORMS[seat_idx]
				var pos_fb: Vector3 = lt_fb["pos"]
				base_w = lineup_stage_root.to_global(pos_fb)
		else:
			var lt: Dictionary = LOBBY_SLOT_TRANSFORMS[seat_idx]
			var pos_slot: Vector3 = lt["pos"]
			base_w = lineup_stage_root.to_global(pos_slot)

		var proj := _project_standing_anchor(base_w, cid, h)
		proj["seat_idx"] = seat_idx
		proj["char_id"] = cid
		out.append(proj)
	return out

## 3D screen-space picking for clicking/hovering directly on any visible standing character!
func pick_lineup_character(screen_pos: Vector2) -> String:
	var anchors := get_lineup_screen_anchors()
	var best_cid := ""
	var best_dist := INF
	for cid in anchors.keys():
		var info: Dictionary = anchors[cid]
		if not bool(info.get("visible", false)):
			continue
		var rect: Rect2 = info["rect"]
		# Slightly generous horizontal/vertical pad for effortless clicking
		var padded := rect.grow_individual(14.0, 12.0, 14.0, 26.0)
		if padded.has_point(screen_pos):
			var center := rect.get_center()
			var d := absf(screen_pos.x - center.x)
			if d < best_dist:
				best_dist = d
				best_cid = str(cid)
	return best_cid

func _tick_lineup_stage(dt: float) -> void:
	if not _lineup_built:
		rebuild_lineup_stage()

	var is_home_hero := (_stage_preset == StagePreset.HOME_HERO)
	var is_room_stage := (_stage_preset == StagePreset.ROOM_STAGE)
	if not is_home_hero and not is_room_stage:
		return

	if is_home_hero:
		_hero_switch_t = minf(1.0, _hero_switch_t + dt * 2.5)

	# Smoothly glide overhead wash, hero spotlight, rim light, and floor pool per preset!
	var light_k := 1.0 - exp(-dt * 6.0)
	var spot_target_cid := _lineup_selected_id if is_home_hero else ""
	var loudest_rms := 0.0
	if is_home_hero:
		lineup_overhead_spot.light_energy = lerpf(lineup_overhead_spot.light_energy, 2.2, light_k)
	elif is_room_stage:
		lineup_overhead_spot.light_energy = lerpf(lineup_overhead_spot.light_energy, 4.8, light_k)
		var speaker_thresh := 0.08
		var loudest_cid := ""
		for i in range(mini(_lobby_seats.size(), 4)):
			if i < _lobby_speaker_rms.size() and _lobby_speaker_rms[i] > speaker_thresh:
				speaker_thresh = _lobby_speaker_rms[i]
				loudest_rms = _lobby_speaker_rms[i]
				loudest_cid = str(_lobby_seats[i].get("char_id", ""))
		if not loudest_cid.is_empty() and lineup_rigs.has(loudest_cid):
			spot_target_cid = loudest_cid
		else:
			# Quiet room stage: balance warm key softly across active human seats (or stage center)
			var human_sum := Vector3.ZERO
			var human_cnt := 0
			for i in range(mini(_lobby_seats.size(), 4)):
				if bool(_lobby_seats[i].get("is_human", false)):
					var hcid := _lobby_seat_char_ids[i] if i < _lobby_seat_char_ids.size() else ""
					if lineup_rigs.has(hcid):
						var hr: Node3D = lineup_rigs[hcid]["root"]
						if is_instance_valid(hr):
							human_sum += hr.global_position
							human_cnt += 1
			var center_focus := Vector3(0.0, 0.94, -0.22)
			if human_cnt > 0:
				var avg_pos := human_sum / float(human_cnt)
				center_focus = Vector3(avg_pos.x * 0.55, 0.94, avg_pos.z)
			var lk_c := 1.0 - exp(-dt * 5.0)
			_lineup_spot_pos_cur = _lineup_spot_pos_cur.lerp(center_focus, lk_c)
			lineup_select_spot.position = lineup_select_spot.position.lerp(
				Vector3(center_focus.x * 0.6, 3.48, 1.48),
				lk_c
			)
			lineup_select_spot.look_at(_lineup_spot_pos_cur, Vector3.UP)
			lineup_select_spot.spot_angle = lerpf(lineup_select_spot.spot_angle, 36.0, lk_c)
			lineup_select_spot.light_energy = lerpf(lineup_select_spot.light_energy, 4.6, lk_c)
			lineup_rim_light.position = lineup_rim_light.position.lerp(Vector3(center_focus.x * 0.5, 1.58, -1.15), lk_c)
			lineup_rim_light.light_energy = lerpf(lineup_rim_light.light_energy, 2.1, lk_c)
			lineup_floor_halo.visible = false

	if not spot_target_cid.is_empty() and lineup_rigs.has(spot_target_cid):
		lineup_floor_halo.visible = true
		var sel_lr: Dictionary = lineup_rigs[spot_target_cid]
		var sel_root: Node3D = sel_lr["root"]
		var sel_h: float = float(sel_lr.get("height", 1.65))
		var target_focus := sel_root.global_position + Vector3(0.0, sel_h * 0.56, 0.0)
		var target_halo := Vector3(sel_root.global_position.x, 0.006, sel_root.global_position.z)
		var lk := 1.0 - exp(-dt * 7.5)
		_lineup_spot_pos_cur = _lineup_spot_pos_cur.lerp(target_focus, lk)
		_lineup_halo_pos_cur = _lineup_halo_pos_cur.lerp(target_halo, lk)
		var spot_pos_goal := (
			Vector3(_lineup_spot_pos_cur.x - 0.14, 3.24, _lineup_spot_pos_cur.z + 1.38)
			if is_home_hero
			else Vector3(_lineup_spot_pos_cur.x * 0.86, 3.32, _lineup_spot_pos_cur.z + 1.28)
		)
		lineup_select_spot.position = lineup_select_spot.position.lerp(spot_pos_goal, lk)
		lineup_select_spot.look_at(_lineup_spot_pos_cur, Vector3.UP)
		lineup_select_spot.spot_angle = lerpf(lineup_select_spot.spot_angle, 22.0 if is_home_hero else 20.5, lk)
		var target_spot_energy := 8.0 if is_home_hero else (7.4 + loudest_rms * 2.4)
		lineup_select_spot.light_energy = lerpf(lineup_select_spot.light_energy, target_spot_energy, lk)
		var rim_pos_goal := (
			Vector3(_lineup_spot_pos_cur.x + 0.34, sel_h * 0.96, _lineup_spot_pos_cur.z - 0.88)
			if is_home_hero
			else Vector3(_lineup_spot_pos_cur.x, sel_h * 0.94, _lineup_spot_pos_cur.z - 0.82)
		)
		lineup_rim_light.position = lineup_rim_light.position.lerp(rim_pos_goal, lk)
		var target_rim_energy := 3.2 if is_home_hero else (2.8 + loudest_rms * 1.2)
		lineup_rim_light.light_energy = lerpf(lineup_rim_light.light_energy, target_rim_energy, lk)
		lineup_floor_halo.position = _lineup_halo_pos_cur
		var halo_pulse := 1.0 + sin(elapsed * 2.2) * 0.04
		lineup_floor_halo.scale = Vector3(halo_pulse, 1.0, halo_pulse)

	for cid in lineup_rigs.keys():
		var lr: Dictionary = lineup_rigs[cid]
		var r_root: Node3D = lr["root"]
		if not is_instance_valid(r_root):
			continue

		if is_home_hero and str(cid) != _lineup_selected_id:
			r_root.visible = false
			continue
		r_root.visible = true

		var is_sel: bool = is_home_hero and (str(cid) == _lineup_selected_id)
		var is_hov: bool = (str(cid) == _lineup_hovered_id and _lineup_hovered_id != "")
		var lobby_seat_idx := int(_lobby_char_to_seat.get(cid, -1)) if is_room_stage else -1
		var lobby_is_human := false
		var lobby_is_ready := false
		var lobby_is_host := false
		var lobby_rms := 0.0
		if is_room_stage and lobby_seat_idx >= 0 and lobby_seat_idx < _lobby_seats.size():
			var ls_dict: Dictionary = _lobby_seats[lobby_seat_idx]
			lobby_is_human = bool(ls_dict.get("is_human", false))
			lobby_is_ready = bool(ls_dict.get("ready", false))
			lobby_is_host = bool(ls_dict.get("is_host", false))
			if lobby_seat_idx < _lobby_speaker_rms.size():
				lobby_rms = _lobby_speaker_rms[lobby_seat_idx]

		var skel: Skeleton3D = lr["skel"]
		var bones: Dictionary = lr["bones"]
		var fill: OmniLight3D = lr["fill_light"]
		var off: float = float(lr["phase_off"])

		# Step forward smoothly for human seats in ROOM_STAGE; AI seats stand slightly recessed
		var step_tgt := 1.0 if is_sel else 0.0
		if is_room_stage:
			step_tgt = 0.72 if (lobby_is_human and (lobby_is_ready or lobby_is_host)) else (0.32 if lobby_is_human else -0.30)
		var hov_tgt := 1.0 if is_hov else 0.0
		var ready_tgt := 1.0 if (is_room_stage and lobby_is_ready) else 0.0
		lr["cur_step"] = lerpf(float(lr["cur_step"]), step_tgt, 1.0 - exp(-dt * 6.5))
		lr["cur_hover"] = lerpf(float(lr["cur_hover"]), hov_tgt, 1.0 - exp(-dt * 8.0))
		lr["cur_ready"] = lerpf(float(lr.get("cur_ready", 0.0)), ready_tgt, 1.0 - exp(-dt * 5.8))
		var step_f: float = float(lr["cur_step"])
		var hov_f: float = float(lr["cur_hover"])
		var ready_f: float = float(lr["cur_ready"])

		var react_t := float(lr.get("react_t", 0.0))
		var react_dur := maxf(0.1, float(lr.get("react_dur", 0.85)))
		var react_kind := str(lr.get("react_kind", "pick"))
		var react_env := 0.0
		var react_u := 0.0
		if react_t > 0.0:
			react_t = maxf(0.0, react_t - dt)
			lr["react_t"] = react_t
			var react_elapsed := react_dur - react_t
			react_u = clampf(react_elapsed / react_dur, 0.0, 1.0)
			react_env = _trapezoid_beat(react_elapsed, react_dur * 0.18, react_dur * 0.44, react_dur * 0.38)

		var hop_y := 0.0
		if cid == "clucky" and react_t > 0.0 and react_u < 0.40:
			hop_y = sin((react_u / 0.40) * PI) * 0.072

		var pos_k := 1.0 - exp(-dt * 8.0)
		if is_home_hero:
			var enter_e := _ease_in_out_cubic(_hero_switch_t)
			var goal_root_pos := HOME_HERO_CHAR_POS + Vector3(0.0, hop_y, hov_f * 0.04)
			var goal_root_rot_y := lerpf(HOME_HERO_CHAR_ROT_Y + 0.34, HOME_HERO_CHAR_ROT_Y, enter_e) + sin(elapsed * 0.28) * 0.022
			var s_val := lerpf(0.94, 1.0, enter_e)
			r_root.position = r_root.position.lerp(goal_root_pos, pos_k)
			r_root.rotation.y = lerp_angle(r_root.rotation.y, goal_root_rot_y, pos_k)
			r_root.scale = r_root.scale.lerp(Vector3(s_val, s_val, s_val), pos_k)
		else:
			# ROOM_STAGE: map strictly onto LOBBY_SLOT_TRANSFORMS[lobby_seat_idx]
			var base_pos: Vector3 = lr["base_pos"]
			var base_rot_y: float = float(lr["base_rot_y"])
			if lobby_seat_idx >= 0 and lobby_seat_idx < LOBBY_SLOT_TRANSFORMS.size():
				var lt: Dictionary = LOBBY_SLOT_TRANSFORMS[lobby_seat_idx]
				base_pos = lt["pos"]
				base_rot_y = float(lt["rot_y"])
			var fwd_z := step_f * 0.25 + hov_f * 0.06
			var enter_spin := sin(clampf(react_u, 0.0, 1.0) * PI) * 0.28 if (react_kind == "enter" and react_t > 0.0) else 0.0
			var goal_root_pos := base_pos + Vector3(0.0, hop_y, fwd_z)
			var turn_blend := clampf(step_f, 0.0, 1.0) * 0.55
			var goal_root_rot_y := lerpf(base_rot_y, base_rot_y * 0.35, turn_blend) + enter_spin
			r_root.position = r_root.position.lerp(goal_root_pos, pos_k)
			r_root.rotation.y = lerp_angle(r_root.rotation.y, goal_root_rot_y, pos_k)
			r_root.scale = r_root.scale.lerp(Vector3.ONE, pos_k)

		# Lighting contrast:
		# - HOME_HERO: warm bright key fill on single hero
		# - ROOM_STAGE: human seats brightly warm-lit (ready pops), AI seats dimmer moody silhouette, hover/voice boost!
		var target_fill := (0.78 + hov_f * 0.20) if is_home_hero else (0.10 + hov_f * 0.24)
		if is_room_stage:
			if lobby_is_human and (lobby_is_ready or lobby_is_host):
				target_fill = 0.80 + lobby_rms * 0.36 + hov_f * 0.16 + react_env * 0.25
			elif lobby_is_human:
				target_fill = 0.54 + lobby_rms * 0.32 + hov_f * 0.18 + react_env * 0.20
			else:
				target_fill = 0.10 + hov_f * 0.20
		fill.light_energy = lerpf(fill.light_energy, target_fill, 1.0 - exp(-dt * 7.0))

		if skel == null:
			continue

		# --- LIVING PERSONALITY STANDING PERFORMANCES (Weight Shift + Bespoke Flourishes + Spring Follow-Through + 2-Bone IK) ---
		var idle_scale := 0.65 if (is_room_stage and not lobby_is_human) else 1.0
		var has_chest := bones.has("Chest")
		var b_hz := 0.48 if cid == "clucky" else (0.28 if cid == "don-porky" else (0.22 if cid == "deadpan-shiba" else 0.26))
		# Multi-harmonic organic breathing & asymmetric weight transfer (kills sterile single-sine robot loop!)
		var breath := (sin(elapsed * b_hz * TAU + off) * 0.72 + sin(elapsed * b_hz * 1.618 * TAU + off + 0.9) * 0.28)
		var breath_lag := (sin(elapsed * b_hz * TAU + off - 0.55) * 0.72 + sin(elapsed * b_hz * 1.618 * TAU + off + 0.35) * 0.28)
		var sway := (sin(elapsed * 0.17 * TAU + off) * 0.75 + sin(elapsed * 0.093 * TAU + off * 1.7) * 0.25) * idle_scale
		var wshift := sin(elapsed * 0.115 * TAU + off * 0.8) * idle_scale

		# Periodic per-character standing comedy beats (clean Pose -> Hold -> Settle timing, ZERO manic sine jitter!)
		var sb_name := str(lr.get("stand_beat", "none"))
		var sb_t := float(lr.get("stand_beat_t", 0.0))
		var sb_dur := maxf(0.5, float(lr.get("stand_beat_dur", 2.8)))
		var sb_u := 0.0
		var sb_env := 0.0
		if react_t > 0.0:
			sb_name = "none"
			lr["stand_beat"] = "none"
			lr["stand_beat_cd"] = randf_range(1.2, 2.0) if is_home_hero else randf_range(2.6, 4.2)
		elif sb_name != "none":
			sb_t += dt
			lr["stand_beat_t"] = sb_t
			if sb_t >= sb_dur:
				sb_name = "none"
				lr["stand_beat"] = "none"
				lr["stand_beat_cd"] = randf_range(1.8, 3.2) if is_home_hero else randf_range(3.2, 5.2)
			else:
				sb_u = clampf(sb_t / sb_dur, 0.0, 1.0)
				sb_env = _trapezoid_beat(sb_t, sb_dur * 0.22, sb_dur * 0.50, sb_dur * 0.28)
				if is_home_hero and not bool(lr.get("stand_beat_sfx_fired", false)):
					if sb_name == "porky_swagger" and sb_u >= 0.06:
						lr["stand_beat_sfx_fired"] = true
						lineup_prop_sfx.emit(cid, "prop_lighter")
					elif sb_name == "clucky_paranoia" and sb_u >= 0.45:
						lr["stand_beat_sfx_fired"] = true
						lineup_prop_sfx.emit(cid, "prop_card_hide")
					elif sb_name == "foxy_claw_admire" and sb_u >= 0.16:
						lr["stand_beat_sfx_fired"] = true
						lineup_prop_sfx.emit(cid, "prop_glass_clink")
					elif sb_name == "shiba_scan" and sb_u >= 0.14:
						lr["stand_beat_sfx_fired"] = true
						lineup_prop_sfx.emit(cid, "prop_revolver_check")
				if is_home_hero and not bool(lr.get("stand_beat_vocal_fired", false)):
					if sb_name == "porky_swagger" and sb_u >= 0.54:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "sigh")
					elif sb_name == "porky_chuckle" and sb_u >= 0.18:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "laugh")
					elif sb_name == "clucky_paranoia" and sb_u >= 0.44:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "shock")
					elif sb_name == "clucky_ruffle" and sb_u >= 0.18:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "cluck")
					elif sb_name == "foxy_claw_admire" and sb_u >= 0.42:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "smug")
					elif sb_name == "foxy_shoulder_turn" and sb_u >= 0.22:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "laugh")
					elif sb_name == "shiba_scan" and sb_u >= 0.42:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "angry")
					elif sb_name == "shiba_sigh" and sb_u >= 0.34:
						lr["stand_beat_vocal_fired"] = true
						lineup_vocal_cue.emit(cid, "sigh")
		else:
			var sb_cd := float(lr.get("stand_beat_cd", 1.3)) - dt
			if sb_cd <= 0.0 and (is_home_hero or lobby_is_human):
				var b_idx := (int(lr.get("stand_beat_idx", 0)) + 1) % 2
				lr["stand_beat_idx"] = b_idx
				match cid:
					"don-porky":
						sb_name = "porky_swagger" if b_idx == 0 else "porky_chuckle"
						sb_dur = 2.8 if b_idx == 0 else 2.6
					"clucky":
						sb_name = "clucky_paranoia" if b_idx == 0 else "clucky_ruffle"
						sb_dur = 2.9 if b_idx == 0 else 2.7
					"madame-foxy":
						sb_name = "foxy_claw_admire" if b_idx == 0 else "foxy_shoulder_turn"
						sb_dur = 3.0 if b_idx == 0 else 2.8
					_:
						sb_name = "shiba_sigh" if b_idx == 0 else "shiba_scan"
						sb_dur = 3.2 if b_idx == 0 else 2.9
				lr["stand_beat"] = sb_name
				lr["stand_beat_t"] = 0.0
				lr["stand_beat_dur"] = sb_dur
				lr["stand_beat_sfx_fired"] = false
				lr["stand_beat_vocal_fired"] = false
			else:
				lr["stand_beat_cd"] = sb_cd

		# Periodic natural ear/comb twitch timer
		var et_t := float(lr.get("ear_twitch_t", 0.0))
		var ear_twitch := 0.0
		var ear_twitch_side := float(lr.get("ear_twitch_side", 1.0))
		if et_t > 0.0:
			et_t = maxf(0.0, et_t - dt)
			lr["ear_twitch_t"] = et_t
			ear_twitch = sin((et_t / 0.24) * PI)
		else:
			var et_cd := float(lr.get("ear_twitch_timer", 3.0)) - dt
			if et_cd <= 0.0:
				lr["ear_twitch_t"] = 0.24
				lr["ear_twitch_side"] = -1.0 if randf() < 0.5 else 1.0
				lr["ear_twitch_timer"] = randf_range(4.2, 7.2) if cid == "deadpan-shiba" else randf_range(1.8, 4.0)
			else:
				lr["ear_twitch_timer"] = et_cd

		# Clucky snappy bird head-cock saccades every 1.4-2.5s
		if cid == "clucky":
			var sac_cd := float(lr.get("clucky_saccade_timer", 1.8)) - dt
			if sac_cd <= 0.0:
				lr["clucky_saccade_timer"] = randf_range(1.4, 2.5)
				if absf(float(lr.get("clucky_saccade_yaw", 0.0))) > 0.10:
					lr["clucky_saccade_yaw"] = 0.0
					lr["clucky_saccade_roll"] = 0.0
				else:
					var sgn := -1.0 if randf() < 0.5 else 1.0
					lr["clucky_saccade_yaw"] = sgn * randf_range(0.26, 0.44) * idle_scale
					lr["clucky_saccade_roll"] = -sgn * randf_range(0.14, 0.24) * idle_scale
			else:
				lr["clucky_saccade_timer"] = sac_cd
			var sac_k := 1.0 - exp(-dt * 20.0)
			lr["clucky_cur_yaw"] = lerpf(float(lr.get("clucky_cur_yaw", 0.0)), float(lr.get("clucky_saccade_yaw", 0.0)), sac_k)
			lr["clucky_cur_roll"] = lerpf(float(lr.get("clucky_cur_roll", 0.0)), float(lr.get("clucky_saccade_roll", 0.0)), sac_k)

		var hips_rot := Vector3.ZERO
		var spine_rot := Vector3(breath * 0.018, 0.0, sway * 0.015)
		var chest_rot := Vector3(breath_lag * 0.020, 0.0, -sway * 0.012)
		var neck_rot := Vector3.ZERO
		var head_rot := Vector3.ZERO
		var neck_stretch := 1.0
		var sh_l_rot := Vector3.ZERO
		var sh_r_rot := Vector3.ZERO
		# Anatomical FK arm targets on top of each GLB's Blender-sculpted relaxed standing rest pose!
		# (-X swings arm/forearm FORWARD naturally; +Z abducts Left outward, -Z abducts Right outward; ZERO chicken-wing IK!)
		var ua_l_rot := Vector3.ZERO
		var fa_l_rot := Vector3.ZERO
		var ha_l_rot := Vector3.ZERO
		var ua_r_rot := Vector3.ZERO
		var fa_r_rot := Vector3.ZERO
		var ha_r_rot := Vector3.ZERO
		var thigh_l_rot := Vector3.ZERO
		var thigh_r_rot := Vector3.ZERO
		var shin_l_rot := Vector3.ZERO
		var shin_r_rot := Vector3.ZERO
		var foot_l_rot := Vector3.ZERO
		var foot_r_rot := Vector3.ZERO

		var tgt: Dictionary = lr["expr_tgt"]
		for k in EXPR_KEYS:
			tgt[k] = 0.0

		var active_step := clampf(step_f, 0.0, 1.0)
		var stand_blink_extra := 0.0
		var stand_cigar: Props3D.LitCigarNode = lr.get("stand_cigar", null)
		if stand_cigar != null:
			stand_cigar.set_emitting(r_root.visible)
			stand_cigar.set_inhale(0.22)
			stand_cigar.tick(dt, elapsed)

		match cid:
			"don-porky":
				# SIGNATURE STORY: Mob Boss smoking a real lit Havana Cigar!
				# - Base: Confidently holds glowing smoking cigar at chest height
				# - Act 1 (porky_swagger): Deep cigar drag (ember flares bright!) -> tilts head back & exhales smoke with boss grin!
				# - Act 2 (porky_chuckle): Holds cigar out to side & roars with a hearty golden-tooth belly laugh!
				var smk_e := sb_env if sb_name == "porky_swagger" else 0.0
				var ch_e := sb_env if sb_name == "porky_chuckle" else 0.0
				var ch_heave := sin(sb_u * TAU * 2.5) * ch_e
				var pick_e := clampf(react_env + ready_f * 0.35, 0.0, 1.0)

				var drag_w := _trapezoid_beat(sb_u, 0.12, 0.22, 0.12) * smk_e if sb_u < 0.48 else 0.0
				var exhale_w := _trapezoid_beat(sb_u - 0.48, 0.10, 0.24, 0.16) * smk_e if sb_u >= 0.48 else 0.0
				if stand_cigar != null:
					stand_cigar.set_inhale(0.24 + 0.76 * drag_w)

				hips_rot = Vector3(-0.02, 0.06 + sway * 0.04, wshift * 0.030)
				spine_rot = Vector3(-0.04 + breath * 0.022 - 0.06 * pick_e - 0.07 * exhale_w - 0.09 * ch_e, -0.04 + sway * 0.03 - 0.08 * smk_e, -wshift * 0.024)
				chest_rot = Vector3(-0.03 + breath_lag * 0.024 - 0.05 * pick_e - 0.06 * exhale_w - 0.06 * ch_e + ch_heave * 0.035, -0.06 * smk_e, 0.0)
				head_rot = Vector3(-0.05 - 0.03 * hov_f + 0.06 * drag_w - 0.20 * exhale_w - 0.14 * ch_e + ch_heave * 0.07, -sway * 0.06 - 0.10 * drag_w + 0.12 * exhale_w, 0.04 * active_step + 0.06 * exhale_w)
				sh_l_rot = Vector3(0.0, 0.0, 0.04 * pick_e + maxf(0.0, ch_heave) * 0.09 + breath * 0.02)
				sh_r_rot = Vector3(0.0, 0.0, -0.04 * pick_e - maxf(0.0, ch_heave) * 0.09 - breath * 0.02)
				var kw := wshift * 0.035
				thigh_l_rot = Vector3(-0.05 - kw, 0.06, 0.08)
				thigh_r_rot = Vector3(0.04 + kw, -0.06, -0.07)
				shin_l_rot = Vector3(0.06 + kw * 1.2, 0.0, -0.03)
				shin_r_rot = Vector3(0.03 - kw, 0.0, 0.03)
				foot_l_rot = Vector3(-0.01, 0.11, 0.0)
				foot_r_rot = Vector3(-0.03, -0.11, 0.0)

				# Right hand ALWAYS holds his burning Havana cigar clearly! Brings to lips on drag_w, flourishes outward on exhale/laugh/pick!
				ua_l_rot = Vector3(-0.04 + breath_lag * 0.02, 0.0, 0.04 + 0.05 * ch_e)
				fa_l_rot = Vector3(-0.14 - 0.16 * ch_e, 0.0, 0.0)
				ha_l_rot = Vector3(0.04, 0.0, 0.0)
				ua_r_rot = Vector3(-0.05 - 0.30 * drag_w - 0.22 * exhale_w - 0.18 * pick_e, 0.0, -0.04 - 0.08 * drag_w - 0.08 * exhale_w - 0.06 * ch_e)
				fa_r_rot = Vector3(-0.16 - 0.78 * drag_w - 0.54 * exhale_w - 0.46 * pick_e, -0.18 * drag_w - 0.16 * exhale_w, 0.0)
				ha_r_rot = Vector3(0.08 + 0.10 * drag_w, 0.0, -0.10 - 0.12 * exhale_w)

				tgt["grip_r"] = 0.42
				tgt["smirk"] = clampf(0.48 + 0.40 * react_env + 0.12 * active_step + 0.38 * drag_w + 0.44 * exhale_w + 0.48 * ch_e, 0.0, 1.0)
				tgt["jaw_open"] = clampf(0.16 * react_env + 0.26 * exhale_w + maxf(0.0, ch_heave) * 0.38, 0.0, 0.48)
				if drag_w > 0.15:
					stand_blink_extra = maxf(stand_blink_extra, 0.62 * drag_w)
				if ch_e > 0.18:
					stand_blink_extra = maxf(stand_blink_extra, (0.48 + 0.22 * maxf(0.0, ch_heave)) * ch_e)
			"clucky":
				# SIGNATURE STORY: Caught Cheating with a Golden Tarot "PEEK" Card!
				# - Base: Sneakily clutching his golden cheat card at front-right while nervously twitching his bird head
				# - Act 1 (clucky_paranoia): Sneaks a gleeful peek at his cheat card -> spots YOU watching (SHOCK!) -> WHIPS the card behind his back & grins innocently!
				# - Act 2 (clucky_ruffle): Shields his cheat card tight while doing sharp left/right bird double-takes!
				var sac_yaw := float(lr.get("clucky_cur_yaw", 0.0))
				var sac_roll := float(lr.get("clucky_cur_roll", 0.0))
				var gag_e := sb_env if sb_name == "clucky_paranoia" else 0.0
				var guard_e := sb_env if sb_name == "clucky_ruffle" else 0.0

				var peek_w := _trapezoid_beat(sb_u, 0.08, 0.18, 0.08) * gag_e if sb_u < 0.36 else 0.0
				var caught_w := _trapezoid_beat(sb_u - 0.34, 0.04, 0.12, 0.06) * gag_e if (sb_u >= 0.34 and sb_u < 0.56) else 0.0
				var hide_w := _trapezoid_beat(sb_u - 0.46, 0.07, 0.32, 0.12) * gag_e if sb_u >= 0.46 else 0.0

				var guard_yaw := 0.0
				if guard_e > 0.01:
					if sb_u < 0.48:
						guard_yaw = -0.50 * _trapezoid_beat(sb_u, 0.08, 0.26, 0.10)
					else:
						guard_yaw = 0.52 * _trapezoid_beat(sb_u - 0.48, 0.08, 0.26, 0.10)

				hips_rot = Vector3(0.03, guard_yaw * 0.14 - 0.12 * hide_w, sway * 0.025)
				spine_rot = Vector3(0.08 + breath * 0.022 - 0.08 * react_env + 0.10 * peek_w - 0.10 * caught_w + 0.05 * guard_e, sac_yaw * 0.16 + guard_yaw * 0.28 - 0.12 * hide_w, 0.02 * sway)
				chest_rot = Vector3(0.05 + breath_lag * 0.020 - 0.06 * react_env + 0.08 * peek_w - 0.08 * caught_w, sac_yaw * 0.12 + guard_yaw * 0.20, 0.0)
				neck_rot = Vector3(0.06 - 0.10 * react_env + 0.14 * peek_w - 0.12 * caught_w, sac_yaw * 0.42 + guard_yaw * 0.42 - 0.14 * peek_w, -sac_roll * 0.36)
				head_rot = Vector3(-0.04 - 0.10 * react_env + 0.20 * peek_w - 0.10 * caught_w, sac_yaw * 0.62 + guard_yaw * 0.60 - 0.22 * peek_w, sac_roll + 0.10 - 0.14 * guard_yaw + 0.14 * hide_w)
				neck_stretch = 1.0 + 0.12 * react_env + 0.04 * absf(sac_yaw) + 0.16 * caught_w
				sh_l_rot = Vector3(0.0, 0.0, 0.06 + 0.10 * react_env + 0.14 * caught_w + 0.10 * hide_w)
				sh_r_rot = Vector3(0.0, 0.0, -0.06 - 0.10 * react_env - 0.14 * caught_w - 0.08 * hide_w)
				var c_shift := sin(elapsed * 0.30 * TAU + off) * 0.024 * idle_scale
				thigh_l_rot = Vector3(-0.10 - c_shift, 0.04, 0.03)
				thigh_r_rot = Vector3(-0.10 + c_shift, -0.04, -0.03)
				shin_l_rot = Vector3(0.20 + c_shift * 1.4, 0.0, 0.0)
				shin_r_rot = Vector3(0.20 - c_shift * 1.4, 0.0, 0.0)
				foot_l_rot = Vector3(-0.10, 0.08, 0.0)
				foot_r_rot = Vector3(-0.10, -0.08, 0.0)

				# Right hand holds the golden PEEK cheat card: lifts to eyes on peek_w, WHIPS BEHIND BACK on hide_w!
				# Left hand raises awkwardly in an "I'm innocent!" wave while hiding the card!
				ua_l_rot = Vector3(-0.06 - 0.26 * hide_w - 0.16 * react_env, 0.0, 0.05 + 0.16 * hide_w + 0.18 * caught_w)
				fa_l_rot = Vector3(-0.22 - 0.88 * hide_w - 0.45 * guard_e, 0.22 * hide_w, 0.0)
				ha_l_rot = Vector3(0.08 + 0.22 * hide_w, 0.0, 0.16 * hide_w)

				ua_r_rot = Vector3(-0.16 - 0.36 * peek_w + 0.72 * hide_w - 0.12 * guard_e, 0.14 * peek_w - 0.16 * hide_w, -0.08 - 0.14 * hide_w)
				fa_r_rot = Vector3(-1.05 - 0.38 * peek_w + 0.48 * hide_w - 0.25 * guard_e, 0.16 + 0.22 * peek_w, 0.0)
				ha_r_rot = Vector3(0.08 + 0.12 * peek_w, 0.0, -0.10)

				tgt["grip_r"] = 0.34
				tgt["panic"] = clampf(0.20 + 0.48 * react_env + 0.72 * caught_w + 0.42 * hide_w + 0.38 * guard_e, 0.0, 1.0)
				tgt["shock"] = clampf(0.42 * react_env + 0.78 * caught_w, 0.0, 0.80)
				tgt["smirk"] = clampf(0.84 * peek_w + 0.72 * hide_w, 0.0, 1.0)
				tgt["jaw_open"] = clampf(0.16 * react_env + 0.14 * hide_w, 0.0, 0.30)
			"madame-foxy":
				# SIGNATURE STORY: Sultry Speakeasy Proprietress holding a gleaming Amber Whiskey Glass!
				# - Base: Graceful S-curve hip poise, gently swirling her whiskey glass at chest height
				# - Act 1 (foxy_claw_admire): Classy CHEERS toast toward camera + slow sultry wink & sly smirk!
				# - Act 2 (foxy_shoulder_turn): Classy sip from the whiskey glass -> coy over-the-shoulder glance!
				var toast_e := sb_env if sb_name == "foxy_claw_admire" else 0.0
				var sip_act := sb_env if sb_name == "foxy_shoulder_turn" else 0.0
				var sip_w := _trapezoid_beat(sb_u, 0.12, 0.22, 0.12) * sip_act if sb_u < 0.48 else 0.0
				var turn_w := _trapezoid_beat(sb_u - 0.48, 0.10, 0.24, 0.14) * sip_act if sb_u >= 0.48 else 0.0
				var hip_wave := sin(elapsed * 0.18 * TAU + off) * 0.032 * idle_scale
				var glass_swirl := sin(elapsed * 0.65 * TAU + off) * 0.06 * (1.0 - maxf(toast_e, sip_w))
				var pick_e := clampf(react_env + ready_f * 0.25, 0.0, 1.0)

				hips_rot = Vector3(-0.02, -0.08 + sway * 0.045 - 0.20 * turn_w, 0.08 + hip_wave + 0.04 * toast_e)
				spine_rot = Vector3(-0.03 + breath * 0.018 - 0.03 * toast_e - 0.04 * sip_w, 0.06 - 0.06 * pick_e - 0.16 * turn_w, -0.06 - hip_wave * 0.8)
				chest_rot = Vector3(-0.025 + breath_lag * 0.020 - 0.03 * sip_w, 0.05 - 0.08 * pick_e - 0.14 * turn_w, -0.03)
				head_rot = Vector3(0.02 + 0.03 * pick_e - 0.03 * hov_f - 0.10 * sip_w, -0.07 + 0.12 * pick_e + 0.36 * turn_w, -0.10 - 0.06 * pick_e - 0.12 * toast_e + 0.10 * turn_w)
				sh_l_rot = Vector3(0.0, 0.0, -0.04 + breath * 0.018)
				sh_r_rot = Vector3(0.0, 0.0, 0.04 + 0.05 * toast_e - breath * 0.018)
				var fw := hip_wave * 0.70
				thigh_r_rot = Vector3(0.03 + fw, -0.04, -0.04)
				shin_r_rot = Vector3(0.02 - fw, 0.0, 0.02)
				foot_r_rot = Vector3(-0.02, -0.06, 0.0)
				thigh_l_rot = Vector3(-0.14 - fw, 0.06, 0.06)
				shin_l_rot = Vector3(0.18 + fw * 1.2, 0.0, -0.03)
				foot_l_rot = Vector3(-0.04, 0.20, 0.0)

				# Right hand holds the amber whiskey glass upright (ua + fa ~= -1.40 rad keeps tumbler perfectly level!)
				var cheers_w := clampf(maxf(toast_e, pick_e * 0.75), 0.0, 1.0)
				ua_l_rot = Vector3(0.04, 0.0, 0.06)
				fa_l_rot = Vector3(-0.20, 0.0, 0.0)
				ha_l_rot = Vector3(0.08, 0.0, -0.10)
				ua_r_rot = Vector3(-0.16 - 0.44 * cheers_w - 0.38 * sip_w, 0.14 * sip_w, -0.06 - 0.04 * cheers_w)
				fa_r_rot = Vector3(-1.24 + 0.30 * cheers_w - 0.24 * sip_w, 0.08 + 0.22 * sip_w, 0.0)
				ha_r_rot = Vector3(0.04 + 0.16 * sip_w, 0.0, glass_swirl)

				tgt["grip_r"] = 0.48
				tgt["smirk"] = clampf(0.56 + 0.36 * react_env + 0.12 * active_step + 0.10 * hov_f + 0.36 * toast_e + 0.34 * turn_w, 0.0, 1.0)
				tgt["jaw_open"] = 0.16 * sip_w
				if toast_e > 0.25 and sb_u >= 0.42 and sb_u <= 0.76:
					stand_blink_extra = maxf(stand_blink_extra, sin(((sb_u - 0.42) / 0.34) * PI) * 0.74)
				elif sip_w > 0.20:
					stand_blink_extra = maxf(stand_blink_extra, 0.56 * sip_w)
			"deadpan-shiba":
				# SIGNATURE STORY: Stoic Noir Detective gripping the Brass Russian-Roulette Revolver!
				# - Base: Stone-still trench-coat poise holding the gleaming revolver safely downward at his side
				# - Act 1 (shiba_sigh): Deep weary detective sigh (gun stays low, shoulders rise then slump in pure exhaustion!)
				# - Act 2 (shiba_scan): Calmly raises revolver across chest to inspect the brass cylinder & chamber, then lowers it with deadpan calm!
				var side_eye := _smoothstep(0.66, 0.92, sin(elapsed * 0.22 + off)) * idle_scale
				var pick_e := clampf(react_env + ready_f * 0.30, 0.0, 1.0)
				var sigh_in := 0.0
				var sigh_slump := 0.0
				if sb_name == "shiba_sigh":
					if sb_u < 0.32:
						sigh_in = _ease_in_out_cubic(sb_u / 0.32)
					elif sb_u < 0.42:
						sigh_in = 1.0
					elif sb_u < 0.80:
						var du := _ease_in_out_cubic((sb_u - 0.42) / 0.38)
						sigh_in = 1.0 - du
						sigh_slump = du
					else:
						sigh_slump = 1.0 - _ease_in_out_cubic((sb_u - 0.80) / 0.20)
				var inspect_e := sb_env if sb_name == "shiba_scan" else 0.0
				var gun_check := clampf(maxf(inspect_e, pick_e * 0.70), 0.0, 1.0)

				hips_rot = Vector3(0.0, 0.12 + wshift * 0.02, -0.015 + wshift * 0.014)
				spine_rot = Vector3(0.02 + breath * 0.012 - 0.055 * sigh_in + 0.08 * sigh_slump, -0.04 + 0.06 * gun_check, 0.01)
				chest_rot = Vector3(0.01 + breath_lag * 0.012 - 0.05 * sigh_in + 0.07 * sigh_slump, -0.04 + 0.06 * gun_check, 0.01)
				head_rot = Vector3(0.03 - 0.06 * sigh_in + 0.11 * sigh_slump + 0.14 * gun_check, -0.05 - 0.16 * side_eye * (1.0 - active_step) - 0.16 * gun_check + 0.04 * hov_f, -0.03 * react_env + 0.05 * gun_check)
				sh_l_rot = Vector3(0.0, 0.0, 0.09 * sigh_in - 0.05 * sigh_slump + breath * 0.014)
				sh_r_rot = Vector3(0.0, 0.0, -0.09 * sigh_in + 0.05 * sigh_slump - breath * 0.014)
				thigh_l_rot = Vector3(-0.04, 0.05, 0.04)
				thigh_r_rot = Vector3(0.04, -0.05, -0.04)
				shin_l_rot = Vector3(0.05, 0.0, 0.0)
				shin_r_rot = Vector3(0.02, 0.0, 0.0)
				foot_l_rot = Vector3(-0.01, 0.10, 0.0)
				foot_r_rot = Vector3(-0.03, -0.09, 0.0)

				# Right paw grips the brass revolver low at his side; raises smoothly to chest level to inspect cylinder on shiba_scan / pick!
				ua_l_rot = Vector3(-0.03, 0.0, 0.09)
				fa_l_rot = Vector3(-0.10, 0.0, 0.0)
				ha_l_rot = Vector3(0.04, 0.0, 0.0)
				ua_r_rot = Vector3(-0.03 - 0.22 * gun_check, 0.0, -0.10 - 0.12 * gun_check)
				fa_r_rot = Vector3(-0.10 - 0.68 * gun_check, 0.0, 0.0)
				ha_r_rot = Vector3(0.04 + 0.08 * gun_check, 0.0, -0.14 * gun_check)

				tgt["grip_r"] = 0.94
				tgt["smirk"] = 0.14 * react_env + 0.08 * hov_f
				tgt["angry"] = 0.24 * gun_check
				if sigh_slump > 0.18:
					stand_blink_extra = maxf(stand_blink_extra, sigh_slump * 0.66)
					tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), sigh_slump * 0.16)

		# Room Stage live voice speaking head-nod & jaw lip-sync feedback
		if is_room_stage and lobby_rms > 0.04:
			var talk_ripple := 0.70 + 0.30 * sin(elapsed * 21.0 + off)
			tgt["jaw_open"] = maxf(float(tgt.get("jaw_open", 0.0)), clampf(lobby_rms * 0.86 * talk_ripple, 0.0, 0.80))
			head_rot.x += sin(elapsed * 10.5 + off) * 0.055 * lobby_rms
			head_rot.z += cos(elapsed * 7.2 + off) * 0.035 * lobby_rms

		# Expressive 2nd-order spring smoothing on standing Head (adds crisp comedic overshoot & inertia!)
		var s_hd_freq := 11.5 if cid == "clucky" else (7.8 if cid == "madame-foxy" else 6.8)
		var s_hd_damp := 0.64 if cid == "clucky" else (0.76 if cid == "madame-foxy" else (0.74 if cid == "don-porky" else 0.86))
		var shy := _spring_step(float(lr.get("stand_hd_y", head_rot.y)), float(lr.get("stand_hd_vy", 0.0)), head_rot.y, s_hd_freq, s_hd_damp, dt)
		var shp := _spring_step(float(lr.get("stand_hd_p", head_rot.x)), float(lr.get("stand_hd_vp", 0.0)), head_rot.x, s_hd_freq, s_hd_damp, dt)
		var shr := _spring_step(float(lr.get("stand_hd_r", head_rot.z)), float(lr.get("stand_hd_vr", 0.0)), head_rot.z, s_hd_freq, s_hd_damp, dt)
		lr["stand_hd_y"] = shy.x; lr["stand_hd_vy"] = shy.y
		lr["stand_hd_p"] = shp.x; lr["stand_hd_vp"] = shp.y
		lr["stand_hd_r"] = shr.x; lr["stand_hd_vr"] = shr.y
		head_rot = Vector3(shp.x, shy.x, shr.x)

		# Apply standing torso, clavicles, head & legs BEFORE solving 2-bone Arm IK so shoulders are posed accurately!
		_set_bone_euler(skel, bones, "Hips", hips_rot)
		if has_chest:
			_set_bone_euler(skel, bones, "Spine", spine_rot)
			_set_bone_euler(skel, bones, "Chest", chest_rot)
		else:
			_set_bone_euler(skel, bones, "Spine", spine_rot + chest_rot)
		_set_bone_euler(skel, bones, "Neck", neck_rot, Vector3(1.0, neck_stretch, 1.0))
		_set_bone_euler(skel, bones, "Head", head_rot)
		_set_bone_skeleton_euler(skel, bones, "Shoulder_L", sh_l_rot)
		_set_bone_skeleton_euler(skel, bones, "Shoulder_R", sh_r_rot)

		if bool(lr.get("has_legs", false)):
			if hop_y > 0.002:
				thigh_l_rot = Vector3(-0.24, 0.04, 0.04)
				thigh_r_rot = Vector3(-0.24, -0.04, -0.04)
				shin_l_rot = Vector3(0.44, 0.0, 0.0)
				shin_r_rot = Vector3(0.44, 0.0, 0.0)
				foot_l_rot = Vector3(0.12, 0.0, 0.0)
				foot_r_rot = Vector3(0.12, 0.0, 0.0)
			_set_bone_skeleton_euler(skel, bones, "Thigh_L", thigh_l_rot)
			_set_bone_skeleton_euler(skel, bones, "Thigh_R", thigh_r_rot)
			_set_bone_skeleton_euler(skel, bones, "Shin_L", shin_l_rot)
			_set_bone_skeleton_euler(skel, bones, "Shin_R", shin_r_rot)
			_set_bone_skeleton_euler(skel, bones, "Foot_L", foot_l_rot)
			_set_bone_skeleton_euler(skel, bones, "Foot_R", foot_r_rot)
			# Dynamic standing foot grounding: keep lowest sole planted flush at Y=0.0m (0 sinking, 0 floating!)
			var ci_stand: Node3D = lr.get("char_inst", null)
			if ci_stand != null and bones.has("Foot_L") and bones.has("Foot_R"):
				var rest_ft_y := minf(float((bones["Foot_L"]["grest_pos"] as Vector3).y), float((bones["Foot_R"]["grest_pos"] as Vector3).y))
				var cur_ft_l_y := skel.get_bone_global_pose(int(bones["Foot_L"]["idx"])).origin.y
				var cur_ft_r_y := skel.get_bone_global_pose(int(bones["Foot_R"]["idx"])).origin.y
				var min_cur_ft_y := minf(cur_ft_l_y, cur_ft_r_y)
				ci_stand.position.y = clampf(rest_ft_y - min_cur_ft_y, -0.06, 0.12)

		# Smooth anatomical FK arm blending (builds cleanly on the sculpted standing rest pose — ZERO chicken-wings, ZERO twisted wrists!)
		var fk_k := 1.0 - exp(-dt * 8.5)
		var sm_ua_l: Vector3 = (lr.get("fk_ua_l", ua_l_rot) as Vector3).lerp(ua_l_rot, fk_k)
		var sm_fa_l: Vector3 = (lr.get("fk_fa_l", fa_l_rot) as Vector3).lerp(fa_l_rot, fk_k)
		var sm_ha_l: Vector3 = (lr.get("fk_ha_l", ha_l_rot) as Vector3).lerp(ha_l_rot, fk_k)
		var sm_ua_r: Vector3 = (lr.get("fk_ua_r", ua_r_rot) as Vector3).lerp(ua_r_rot, fk_k)
		var sm_fa_r: Vector3 = (lr.get("fk_fa_r", fa_r_rot) as Vector3).lerp(fa_r_rot, fk_k)
		var sm_ha_r: Vector3 = (lr.get("fk_ha_r", ha_r_rot) as Vector3).lerp(ha_r_rot, fk_k)
		lr["fk_ua_l"] = sm_ua_l; lr["fk_fa_l"] = sm_fa_l; lr["fk_ha_l"] = sm_ha_l
		lr["fk_ua_r"] = sm_ua_r; lr["fk_fa_r"] = sm_fa_r; lr["fk_ha_r"] = sm_ha_r

		_set_bone_skeleton_euler(skel, bones, "UpperArm_L", sm_ua_l)
		_set_bone_skeleton_euler(skel, bones, "ForeArm_L", sm_fa_l)
		_set_bone_skeleton_euler(skel, bones, "Hand_L", sm_ha_l)
		_set_bone_skeleton_euler(skel, bones, "UpperArm_R", sm_ua_r)
		_set_bone_skeleton_euler(skel, bones, "ForeArm_R", sm_fa_r)
		_set_bone_skeleton_euler(skel, bones, "Hand_R", sm_ha_r)

		# Secondary spring-physics Ear & Comb whip inertia driven by Head angular velocity!
		var comb_drive := clampf(-shy.y * 0.14 - shr.y * 0.16, -0.32, 0.32) + sin(elapsed * 3.8 + off) * 0.04 * idle_scale + ear_twitch * 0.14
		var sc_s := _spring_step(float(lr.get("stand_comb_p", 0.0)), float(lr.get("stand_comb_v", 0.0)), comb_drive, 12.0, 0.42, dt)
		lr["stand_comb_p"] = sc_s.x; lr["stand_comb_v"] = sc_s.y
		var ear_drive := clampf(-shy.y * 0.10 - shp.y * 0.08, -0.22, 0.22)
		var se_s := _spring_step(float(lr.get("stand_ear_p", 0.0)), float(lr.get("stand_ear_v", 0.0)), ear_drive, 11.0, 0.50, dt)
		lr["stand_ear_p"] = se_s.x; lr["stand_ear_v"] = se_s.y
		var ear_perk := float(tgt["shock"]) * 0.28 + float(tgt["smirk"]) * 0.08 + hov_f * 0.08
		var tw_l := ear_twitch * 0.24 if ear_twitch_side > 0.0 else ear_twitch * 0.05
		var tw_r := ear_twitch * 0.24 if ear_twitch_side < 0.0 else ear_twitch * 0.05
		_set_bone_skeleton_euler(skel, bones, "Ear_L", Vector3(-ear_perk * 0.4 - tw_l * 0.35 + se_s.x * 0.5, 0.0, -ear_perk - tw_l + se_s.x))
		_set_bone_skeleton_euler(skel, bones, "Ear_R", Vector3(-ear_perk * 0.4 - tw_r * 0.35 + se_s.x * 0.5, 0.0, ear_perk + tw_r + se_s.x))
		_set_bone_skeleton_euler(skel, bones, "Comb", Vector3(-0.18 * react_env - sc_s.x * 0.45, 0.0, sc_s.x))

		# Natural blink + Clucky faster double-blinks + Deadpan Shiba half-lidded baseline + Madame Foxy coy wink!
		var blink_v := _step_character_blink(lr, dt, float(tgt["shock"]) > 0.45)
		if cid == "deadpan-shiba":
			blink_v = maxf(blink_v, 0.22)
		if cid == "madame-foxy" and react_t > 0.0 and react_u >= 0.22 and react_u <= 0.58:
			blink_v = maxf(blink_v, sin(((react_u - 0.22) / 0.36) * PI) * 0.74)
		tgt["blink"] = maxf(blink_v, stand_blink_extra)

		var cur: Dictionary = lr["expr_cur"]
		for k in EXPR_KEYS:
			var cv := float(cur.get(k, 0.0))
			var tv := clampf(float(tgt.get(k, 0.0)), 0.0, 1.0)
			cur[k] = lerpf(cv, tv, 1.0 - exp(-dt * (14.0 if k == "blink" else 9.0)))
		_apply_blend_values(lr["blends"], cur)
		_set_bone_euler(skel, bones, "Jaw", Vector3(clampf(float(cur.get("jaw_open", 0.0)) * 0.16, 0.0, 0.16), 0.0, 0.0))

func setup_players(players: Array) -> void:
	_detach_revolver_to_world()
	_cancel_fp_social()
	_restore_all_seat_glasses()
	set_spectator_mode(false)
	_human_dead = false
	_fp_cam_drop = 0.0
	_fp_cam_side = 0.0
	_fp_cam_fwd = 0.0
	_fp_dead_t = 0.0
	_fp_dead_thud_done = false
	_fp_head_roll = 0.0
	_fp_head_pitch = 0.0
	_fp_head_yaw = 0.0
	_fp_social_pitch = 0.0
	_fp_social_yaw = 0.0
	_fp_social_roll = 0.0
	_fp_arc_t = 1.0
	_fp_relief_exhale_t = 0.0
	_hitstop_timer = 0.0
	_lamp_sway_angle = Vector2.ZERO
	_lamp_sway_vel = Vector2.ZERO
	_table_jolt_t = 0.0
	_table_jolt_amp = 0.0
	_cam_trauma = 0.0
	_cam_trauma_pitch = 0.0
	_cam_trauma_roll = 0.0
	_cam_trauma_vel_p = 0.0
	_cam_trauma_vel_r = 0.0
	_local_voice_rms_target = 0.0
	_local_voice_rms_cur = 0.0
	_active_speaker_pid = ""
	_prev_snipe_highlight_id = ""
	_prev_draft_use_swap = false
	fp_death_smoke.emitting = false
	for ch in card_vfx_root.get_children():
		ch.queue_free()
	for ch in opponent_cards_root.get_children():
		ch.queue_free()
	opponent_table_cards.clear()
	_pending_deal_slots.clear()
	_pending_opp_deal_slots.clear()
	_last_seat0_cards.clear()
	_last_opp_card_counts.clear()
	_flick_vfx_list.clear()
	_deal_vfx_list.clear()
	_deal_deck_node = null
	_deal_deck_layers.clear()
	_deal_deck_sink_t = -1.0
	for ch in social_vfx_root.get_children():
		ch.queue_free()
	_smoke_puff_list.clear()
	_smoke_ring_list.clear()
	_coin_vfx_list.clear()
	_table_beat_owner = ""
	_table_beat_cooldown = randf_range(4.4, 6.2)
	_table_beat_last_pid = ""
	for ch in players_root.get_children():
		ch.queue_free()
	char_rigs.clear()
	chip_stacks.clear()
	nameplates_3d.clear()
	status_stamps_3d.clear()
	_spectator_seat_names.clear()
	_spectator_alive_pids.clear()

	var crest_tex := load("res://assets/branding/logo-crest-badge.jpg") as Texture2D
	var game_font := UiAssets.get_game_font()
	var chair_rules := {
		"leather": {"slot": "leather", "replace_albedo": true, "tint": Color(0.52, 0.14, 0.15), "rough": 0.56, "normal_scale": 1.1},
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.60, 0.42, 0.34), "rough": 0.48, "normal_scale": 0.8},
	}

	for p in players:
		var seat_i: int = p["seat"]
		var layout: Dictionary = SEATS[seat_i]
		var cid: String = p["character_id"]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		_spectator_seat_names[str(p["id"])] = str(prof.get("name", p.get("name", p["id"])))
		if bool(p.get("alive", true)):
			_spectator_alive_pids.append(str(p["id"]))

		var cs := Props3D.ChipStackNode.new()
		cs.setup(crest_tex)
		cs.position = layout["chips"]
		cs.set_amount(int(p["chips"]))
		players_root.add_child(cs)
		chip_stacks[p["id"]] = cs

		if seat_i == 0:
			set_local_character(cid)
			continue

		var root := Node3D.new()
		root.position = layout["pos"]
		root.rotation.y = layout["rot_y"]
		players_root.add_child(root)

		var chair := Props3D._instantiate_glb("res://assets/models/props/saloon_chair.glb")
		_apply_polyhaven_surface_upgrade(chair, chair_rules)
		# saloon_chair.glb native min_y = 0.027m, seat root.y = 0.035m -> y = -0.062 plants chair legs flush at floor Y=0.0m!
		chair.position = Vector3(0, -0.062, -0.04)
		if cid == "don-porky":
			# Roomier Boss chair & deeper recess so Don Porky's broad pinstripe coat & elbows NEVER clip armrests/backrest
			chair.position = Vector3(0, -0.063, -0.110)
			chair.scale = Vector3(1.26, 1.02, 1.14)
		elif cid == "deadpan-shiba":
			# Slightly roomier chair for Shiba's boxy trench coat so coat edges never clip armrests
			chair.position = Vector3(0, -0.062, -0.090)
			chair.scale = Vector3(1.22, 1.00, 1.10)
		# saloon_chair.glb exports facing +X (backrest at -X); -PI*0.5 aligns backrest cleanly behind character (-Z)!
		chair.rotation.y = -PI * 0.5
		root.add_child(chair)

		var char_inst := Props3D._instantiate_glb(prof["model"])
		_fix_character_materials(char_inst)
		root.add_child(char_inst)
		var skel := _find_skeleton(char_inst)
		var bones := _cache_bones(skel)
		var blends := _cache_blend_shapes(char_inst)
		var has_legs := bones.has("Thigh_L") and bones.has("Shin_L") and bones.has("Thigh_R") and bones.has("Shin_R")
		var seat_base_pos := Vector3.ZERO
		if has_legs and bones.has("Hips"):
			var target_hip_world_y: float = float(SEATED_HIP_TARGET_Y.get(cid, 0.51))
			var hips_rest_y: float = float((bones["Hips"]["grest_pos"] as Vector3).y)
			var drop_y: float = target_hip_world_y - float(layout["pos"].y) - hips_rest_y
			var z_off: float = float(SEATED_Z_OFFSET.get(cid, 0.04))
			seat_base_pos = Vector3(0.0, drop_y, z_off)
			char_inst.position = seat_base_pos
			_apply_seated_legs(skel, bones, cid, 0.0)
		var mouth_head_local: Vector3 = CHAR_MOUTH_HEAD_LOCAL.get(cid, Vector3(0.0, 0.105, 0.275))
		var drink_mouth_head_local: Vector3 = CHAR_DRINK_MOUTH_HEAD_LOCAL.get(cid, mouth_head_local + Vector3(0.0, -0.008, 0.002))
		var mouth_marker := Props3D._find_named_node3d(char_inst, ["MouthContact", "MouthAnchor", "Mouth_Anchor", "MouthMarker", "MouthTip"])
		if mouth_marker != null and skel != null and bones.has("Head"):
			var h_idx: int = int(bones["Head"]["idx"])
			var h_grest: Transform3D = skel.get_bone_global_rest(h_idx)
			var m_pos_in_char := Props3D._local_pos_in_ancestor(mouth_marker, char_inst)
			var skel_xf_in_char := Props3D._local_xform_in_ancestor(skel, char_inst)
			var m_pos_in_skel := skel_xf_in_char.affine_inverse() * m_pos_in_char
			var detected_local := h_grest.affine_inverse() * m_pos_in_skel
			var lip_delta := drink_mouth_head_local - mouth_head_local
			mouth_head_local = detected_local
			drink_mouth_head_local = detected_local + lip_delta

		var hand_attach: BoneAttachment3D = null
		var head_anchor: Node3D = null
		var drink_hand_pivot: Node3D = null
		var cigar_hand_pivot: Node3D = null
		var cigar_node: Props3D.LitCigarNode = null
		var coin_hand_pivot: Node3D = null
		var coin_node: Node3D = null
		if skel != null and bones.has("Head"):
			var head_ba := BoneAttachment3D.new()
			head_ba.bone_name = str(bones["Head"]["raw_name"])
			skel.add_child(head_ba)
			head_anchor = head_ba
		else:
			head_anchor = Node3D.new()
			head_anchor.position = Vector3(0.0, 1.48, 0.08)
			root.add_child(head_anchor)
		if skel != null and bones.has("Hand_R"):
			hand_attach = BoneAttachment3D.new()
			hand_attach.bone_name = str(bones["Hand_R"]["raw_name"])
			skel.add_child(hand_attach)

			drink_hand_pivot = Node3D.new()
			drink_hand_pivot.position = DRINK_HAND_LOCAL_POS + (Vector3(-0.014, 0.014, 0.004) if cid == "don-porky" else Vector3.ZERO)
			drink_hand_pivot.basis = _drink_hand_local_basis()
			hand_attach.add_child(drink_hand_pivot)

			cigar_hand_pivot = Node3D.new()
			cigar_hand_pivot.position = CIGAR_HAND_LOCAL_POS + (Vector3(-0.018, 0.020, 0.008) if cid == "don-porky" else Vector3.ZERO)
			cigar_hand_pivot.basis = _cigar_hand_local_basis()
			hand_attach.add_child(cigar_hand_pivot)

			cigar_node = Props3D.build_lit_cigar()
			# Project cigar barrel + crimson-gold band + ash + EmberTip cleanly OUT beyond fingertips for 3rd-person readability!
			cigar_node.position = Vector3(0.0, 0.0, 0.036)
			cigar_node.scale = Vector3(1.38, 1.38, 1.38)
			cigar_node.visible = false
			cigar_node.set_emitting(false)
			cigar_hand_pivot.add_child(cigar_node)

			# 3rd-person Gold Coin perched cleanly on top of Hand_R thumb/index launch pad (zero mesh clipping!)
			coin_hand_pivot = Node3D.new()
			coin_hand_pivot.position = COIN_HAND_LOCAL_POS + (Vector3(-0.016, 0.018, 0.010) if cid == "don-porky" else Vector3.ZERO)
			coin_hand_pivot.basis = _coin_hand_local_basis()
			hand_attach.add_child(coin_hand_pivot)

			coin_node = Props3D.build_gold_coin(false)
			coin_node.position = Vector3(0.0, 0.008, 0.0)
			coin_node.rotation = Vector3(0.0, 0.0, -0.42)
			coin_node.scale = Vector3(1.28, 1.28, 1.28)
			coin_node.visible = false
			coin_hand_pivot.add_child(coin_node)

		var rim := OmniLight3D.new()
		rim.position = Vector3(0, 1.66, 0.78)
		rim.light_color = Color(1.0, 0.80, 0.54)
		rim.light_energy = 0.58 if seat_i != 2 else 0.42
		rim.omni_range = 2.0
		rim.light_volumetric_fog_energy = 0.0
		root.add_child(rim)

		# Diegetic 3D Status Stamp (used for unmistakable Rent Night payout / defaulter badges!)
		var stamp_lbl := Label3D.new()
		stamp_lbl.font = game_font
		stamp_lbl.position = Vector3(0, 1.76, 0.24)
		stamp_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		stamp_lbl.pixel_size = 0.0022
		stamp_lbl.font_size = 28
		stamp_lbl.outline_modulate = Color(0.02, 0.01, 0.005, 0.98)
		stamp_lbl.outline_size = 13
		stamp_lbl.visible = false
		root.add_child(stamp_lbl)
		status_stamps_3d[p["id"]] = stamp_lbl

		# 3D Floating Speech Caption (cleanly above head, visible ONLY while speaking)
		var speech_lbl := Label3D.new()
		speech_lbl.font = game_font
		speech_lbl.position = Vector3(0, 1.98, 0.14)
		speech_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		speech_lbl.pixel_size = 0.0019
		speech_lbl.font_size = 25
		speech_lbl.modulate = Color(1.0, 0.95, 0.82)
		speech_lbl.outline_modulate = Color(0.02, 0.01, 0.005, 0.96)
		speech_lbl.outline_size = 11
		speech_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		speech_lbl.width = 400.0
		speech_lbl.visible = false
		root.add_child(speech_lbl)

		# Minimal 1-line opponent status positioned cleanly near chest/table edge (never collides with top HUD!)
		var tag_lbl := Label3D.new()
		tag_lbl.font = game_font
		tag_lbl.position = Vector3(0, 1.08, 0.42)
		tag_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_lbl.pixel_size = 0.0014
		tag_lbl.font_size = 21
		tag_lbl.modulate = Color(0.99, 0.90, 0.58)
		tag_lbl.outline_modulate = Color(0.02, 0.01, 0.005, 0.96)
		tag_lbl.outline_size = 10
		tag_lbl.visible = false
		root.add_child(tag_lbl)
		nameplates_3d[p["id"]] = tag_lbl

		var b_hz := 0.25
		var b_amp := 0.016
		match cid:
			"don-porky":
				b_hz = 0.25
				b_amp = 0.017
			"clucky":
				b_hz = 0.31
				b_amp = 0.015
			"madame-foxy":
				b_hz = 0.27
				b_amp = 0.016
			"deadpan-shiba":
				b_hz = 0.25
				b_amp = 0.014

		char_rigs[p["id"]] = {
			"seat": seat_i,
			"cid": cid,
			"root": root,
			"char_inst": char_inst,
			"skel": skel,
			"bones": bones,
			"blends": blends,
			"has_legs": has_legs,
			"seat_base_pos": seat_base_pos,
			"mouth_head_local": mouth_head_local,
			"drink_mouth_head_local": drink_mouth_head_local,
			"expr_cur": _make_empty_expr_dict(),
			"expr_tgt": _make_empty_expr_dict(),
			"expr_override": {},
			"blink_timer": randf_range(1.6, 4.2),
			"blink_t": 0.0,
			"blink_dur": 0.16,
			"double_blink_queued": false,
			"breath_hz": b_hz,
			"breath_amp": b_amp,
			"idle_act": "none",
			"idle_act_t": 0.0,
			"idle_act_in": 0.55,
			"idle_act_hold": 1.80,
			"idle_act_out": 0.65,
			"idle_act_dur": 3.00,
			"idle_act_dir": 1.0,
			"idle_act_blink_done": false,
			"idle_expr_smirk": 0.0,
			"idle_expr_angry": 0.0,
			"idle_expr_panic": 0.0,
			"_micro_act_timer": float(seat_i) * 1.45 + randf_range(2.2, 4.2),
			"_micro_act_kind": "",
			"_micro_act_t": 0.0,
			"_micro_act_dur": 0.0,
			"_micro_act_dir": 1.0 if (seat_i % 2 == 1) else -1.0,
			"_micro_act_last": "",
			"_micro_act_ev1": false,
			"_micro_act_ev2": false,
			"_micro_expr_smirk": 0.0,
			"_micro_expr_angry": 0.0,
			"_micro_expr_panic": 0.0,
			"_micro_expr_jaw": 0.0,
			"_micro_expr_blink": 0.0,
			"_micro_ear_l_extra": Vector3.ZERO,
			"_micro_ear_r_extra": Vector3.ZERO,
			"_micro_comb_extra": Vector3.ZERO,
			"price_react_t": 0.0,
			"price_react_dur": 1.05,
			"price_react_cd": 0.0,
			"price_react_dir": 0.0,
			"hand_attach": hand_attach,
			"head_anchor": head_anchor,
			"drink_hand_pivot": drink_hand_pivot,
			"cigar_hand_pivot": cigar_hand_pivot,
			"cigar_node": cigar_node,
			"coin_hand_pivot": coin_hand_pivot,
			"coin_node": coin_node,
			"social_act": "",
			"social_t": 0.0,
			"social_dur": 3.20,
			"social_target_yaw": 0.0,
			"social_holding_glass": false,
			"social_puff1": false,
			"social_puff2": false,
			"social_ev1": false,
			"social_ev2": false,
			"social_ev3": false,
			"voice_rms_target": 0.0,
			"voice_rms_cur": 0.0,
			"remote_look_active": false,
			"remote_look_yaw": 0.0,
			"remote_look_pitch": -0.18,
			"rim": rim,
			"speech": speech_lbl,
			"speech_timer": 0.0,
			"mood": "idle",
			"mood_timer": 0.0,
			"cur_mood_time": 0.0,
			"roulette_stage": "raise_mid",
			"dead_t": 0.0,
			"dead_delay": 0.0,
			"dead_thud_done": false,
			"relief_t": 0.0,
			"look_target": Vector3(0, 1.18, 0),
			"cur_yaw": 0.0,
			"vel_yaw": 0.0,
			"cur_pitch": 0.0,
			"vel_pitch": 0.0,
			"cur_head_roll": 0.0,
			"vel_head_roll": 0.0,
			"cur_spine_x": 0.0,
			"vel_spine_x": 0.0,
			"cur_spine_y": 0.0,
			"vel_spine_y": 0.0,
			"cur_spine_z": 0.0,
			"vel_spine_z": 0.0,
			"cur_chest_x": 0.0,
			"vel_chest_x": 0.0,
			"cur_chest_y": 0.0,
			"vel_chest_y": 0.0,
			"cur_chest_z": 0.0,
			"vel_chest_z": 0.0,
			"cur_neck_stretch": 1.0,
			"cur_arm_raise": 0.0,
			"cur_arm_slam": 0.0,
			"cur_arm_point": 0.0,
			"cur_shoulder_lift": 0.0,
			"vel_shoulder_lift": 0.0,
			"cur_arm_l": Vector3.ZERO,
			"cur_forearm_l": Vector3.ZERO,
			"cur_arm_r": Vector3.ZERO,
			"cur_forearm_r": Vector3.ZERO,
			"cur_hand_l": Vector3.ZERO,
			"cur_hand_r": Vector3.ZERO,
			"shot_kick": 0.0,
			"shot_snap": 0.0,
			"shot_flinch": 0.0,
			"flinch_dir": 0.0,
			"flinch_delay": 0.0,
			"flinch_amp": 1.0,
			"blank_relief_delay": 0.0,
			"blank_relief_t": 0.0,
			"dead_side_sign": -1.0,
			"dead_gun_dropped": false,
			"last_rw_skel": Vector3(-0.26, 0.98, 0.36),
			"cur_wr_l_skel": Vector3.ZERO,
			"cur_wr_r_skel": Vector3.ZERO,
			"wr_skel_init": false,
			"ear_p": 0.0,
			"ear_v": 0.0,
			"comb_p": 0.0,
			"comb_v": 0.0,
			"micro_glance_cd": randf_range(1.8, 3.8),
			"micro_glance_t": 0.0,
			"micro_glance_yaw": 0.0,
			"chips": int(p.get("chips", 0)),
			"rent_amount": 600,
			"bullet_odds": 1.0 / 6.0,
			"dread_level": 0.0,
			"dread_glance_timer": randf_range(4.2, 7.6),
			"dread_glance_t": 0.0,
			"buyer_glance_t": 0.0,
			"phase_off": float(seat_i) * 1.45,
		}

func _detach_revolver_to_world() -> void:
	if _revolver_attached_pid == "" and not _revolver_in_fp:
		return
	var par := revolver.get_parent()
	if par != null and par != revolver_world_holder:
		par.remove_child(revolver)
		revolver_world_holder.add_child(revolver)
	var hp_par := revolver_hand_pivot.get_parent()
	if hp_par != null:
		hp_par.remove_child(revolver_hand_pivot)
	revolver.position = Vector3.ZERO
	revolver.rotation = Vector3.ZERO
	revolver.scale = Vector3.ONE
	if revolver.has_method("set_table_rest"):
		revolver.call("set_table_rest", false)
	_revolver_attached_pid = ""
	_revolver_in_fp = false
	if not _human_dead:
		_fp_cam_drop = 0.0
		_fp_cam_side = 0.0
	_fp_relief_exhale_t = 0.0
	fp_roulette_pivot.visible = false
	fp_light.visible = false

func _attach_revolver_to_fp() -> void:
	_cancel_fp_social()
	_ensure_fp_revolver_arm()
	if _revolver_in_fp:
		fp_roulette_pivot.visible = true
		fp_light.visible = true
		return
	_detach_revolver_to_world()
	revolver_world_holder.remove_child(revolver)
	fp_revolver_mount.add_child(revolver)
	revolver.position = Vector3.ZERO
	revolver.rotation = Vector3.ZERO
	revolver.scale = Vector3.ONE
	if revolver.has_method("set_table_rest"):
		revolver.call("set_table_rest", false)
	fp_roulette_pivot.visible = true
	fp_light.visible = true
	fp_raise_t = 0.0
	_fp_stage = "ready"
	_fp_stage_t = 0.0
	_fp_recoil = 0.0
	_fp_head_roll = 0.0
	_fp_head_pitch = 0.0
	_fp_head_yaw = 0.0
	_fp_relief_exhale_t = 0.0
	_fp_pos_cur = Vector3(0.34, -0.44, -0.48)
	_fp_rot_cur = Vector3(0.24, -2.72, 0.28)
	_fp_rot_q_cur = Quaternion.from_euler(_fp_rot_cur)
	fp_roulette_pivot.position = _fp_pos_cur
	fp_roulette_pivot.basis = Basis(_fp_rot_q_cur)
	_revolver_in_fp = true

func _attach_revolver_to_hand(pid: String) -> void:
	if not char_rigs.has(pid):
		_detach_revolver_to_world()
		return
	_cancel_ai_social(pid)
	var attach: BoneAttachment3D = char_rigs[pid]["hand_attach"]
	if attach == null:
		_detach_revolver_to_world()
		return
	if _revolver_attached_pid == pid:
		return
	_detach_revolver_to_world()
	# Mount revolver_hand_pivot RIGIDLY inside the curled Hand_R palm so fist + revolver act as ONE natural gripped unit!
	attach.add_child(revolver_hand_pivot)
	revolver_hand_pivot.position = REVOLVER_HAND_LOCAL_POS
	revolver_hand_pivot.basis = _revolver_hand_local_basis()
	revolver_world_holder.remove_child(revolver)
	revolver_hand_pivot.add_child(revolver)
	# Exact grip-to-origin offset matching rebuilt 0.340m revolver (0.84x in RevolverNode -> 0.84 * (0, 0.088, 0.125))
	revolver.position = Vector3(0.0, 0.074, 0.105)
	revolver.rotation = Vector3.ZERO
	revolver.scale = Vector3.ONE
	_revolver_attached_pid = pid

## ---------- SEAT GLASS MANAGEMENT & SOCIAL ACTIONS (DRINK / SMOKE / 3D SMOKE PUFFS) ----------
func _restore_seat_glass(seat_i: int) -> void:
	if not seat_glasses.has(seat_i):
		return
	var wg: Node3D = seat_glasses[seat_i]
	if not is_instance_valid(wg):
		return
	var par := wg.get_parent()
	if par != self:
		if par != null:
			par.remove_child(wg)
		add_child(wg)
	wg.position = seat_glass_home.get(seat_i, SEATS[seat_i]["glass"])
	wg.rotation = Vector3.ZERO
	wg.scale = Vector3.ONE
	wg.visible = true
	Props3D._set_coaster_visible(wg, true)

func _restore_all_seat_glasses() -> void:
	for seat_i in seat_glasses.keys():
		_restore_seat_glass(int(seat_i))

func play_fp_card_flick(ctype: String) -> void:
	if is_title_mode:
		return
	_ensure_fp_cheat_cards()
	_fp_card_active = true
	_fp_card_t = 0.0
	_fp_card_dur = 0.62
	var is_peek := (ctype == "PEEK")
	if fp_card_peek != null:
		fp_card_peek.visible = is_peek
	if fp_card_swap != null:
		fp_card_swap.visible = not is_peek
	fp_card_light.light_color = Color(1.0, 0.86, 0.36) if is_peek else Color(1.0, 0.28, 0.20)
	fp_card_light.visible = true
	fp_card_pivot.position = Vector3(0.24, -0.34, -0.44)
	fp_card_pivot.rotation = Vector3(-0.35, 0.40, -0.22)
	fp_card_pivot.scale = Vector3.ONE
	fp_card_pivot.visible = true

func play_fp_box_push(is_slam: bool = true) -> void:
	if is_title_mode or hold_roulette_visuals:
		return
	if _fp_social_act != "" and _fp_social_act != "box_slam" and _fp_social_act != "box_push":
		return
	_cancel_fp_social()
	_ensure_fp_point_arm()
	_fp_social_act = "box_slam" if is_slam else "box_push"
	_fp_social_t = 0.0
	_fp_social_dur = 0.62 if is_slam else 0.56
	_fp_point_pos_cur = Vector3(0.28, -0.42, -0.44)
	_fp_point_rot_cur = Vector3(0.18, -0.10, 0.06)
	fp_point_pivot.position = _fp_point_pos_cur
	fp_point_pivot.rotation = _fp_point_rot_cur
	fp_point_pivot.visible = true

func set_local_character(char_id: String) -> void:
	var cid := char_id.strip_edges()
	if cid.is_empty():
		return
	if GameCore.CHARACTERS.has(cid):
		local_char_id = cid

func _cancel_fp_social() -> void:
	if _fp_social_act == "drink":
		_restore_seat_glass(0)
	_fp_social_act = ""
	_fp_social_t = 0.0
	_fp_social_target_yaw = 0.0
	_fp_social_pitch = 0.0
	_fp_social_yaw = 0.0
	_fp_social_roll = 0.0
	_fp_social_fwd = 0.0
	_fp_smoke_puff1 = false
	_fp_smoke_puff2 = false
	_fp_smoke_puff3 = false
	_fp_smoke_ash_done = false
	_fp_emote_ev1 = false
	_fp_emote_ev2 = false
	_fp_emote_ev3 = false
	fp_drink_pivot.visible = false
	fp_drink_light.light_energy = 0.0
	fp_drink_light.visible = false
	fp_smoke_pivot.visible = false
	fp_smoke_light.light_energy = 0.0
	fp_smoke_light.visible = false
	fp_point_pivot.visible = false
	fp_point_light.light_energy = 0.0
	fp_point_light.visible = false
	fp_coin_pivot.visible = false
	fp_coin_light.light_energy = 0.0
	fp_coin_light.visible = false
	if fp_held_coin != null:
		fp_held_coin.visible = false
	if fp_cigar_node != null:
		fp_cigar_node.set_inhale(0.0)
		fp_cigar_node.set_emitting(false)

func _cancel_ai_social(pid: String) -> void:
	if not char_rigs.has(pid):
		return
	var r: Dictionary = char_rigs[pid]
	if bool(r.get("social_holding_glass", false)):
		_restore_seat_glass(int(r["seat"]))
		r["social_holding_glass"] = false
	var cn: Props3D.LitCigarNode = r.get("cigar_node", null)
	if cn != null:
		cn.visible = false
		cn.set_inhale(0.0)
		cn.set_emitting(false)
	var coin_n: Node3D = r.get("coin_node", null)
	if coin_n != null:
		coin_n.visible = false
	r["social_act"] = ""
	r["social_t"] = 0.0
	r["social_target_yaw"] = 0.0
	r["social_puff1"] = false
	r["social_puff2"] = false
	r["social_ev1"] = false
	r["social_ev2"] = false
	r["social_ev3"] = false

func is_social_action_busy(pid: String) -> bool:
	if pid == "p0":
		return _human_dead or _revolver_in_fp or _human_is_roulette or _fp_social_act != ""
	if not char_rigs.has(pid):
		return true
	var r: Dictionary = char_rigs[pid]
	if str(r["mood"]) == "dead" or str(r["mood"]) == "roulette" or _revolver_attached_pid == pid:
		return true
	return str(r.get("social_act", "")) != ""

## Unified Viral Friend-Play Emote API:
## emote_id: "drink" | "smoke" | "slam_point" | "laugh" | "coin_flip"
## target_yaw: player look yaw in radians (0.0 = straight across table, + = left, - = right).
func play_social_emote(pid: String, emote_id: String, target_yaw: float = 0.0) -> void:
	var eid := emote_id.strip_edges().to_lower()
	if not (eid in ["drink", "smoke", "slam_point", "laugh", "coin_flip"]):
		return
	if is_social_action_busy(pid):
		return
	if pid == "p0":
		_fp_social_act = eid
		_fp_social_t = 0.0
		_fp_social_target_yaw = clampf(target_yaw, -1.25, 1.25)
		_fp_smoke_puff1 = false
		_fp_smoke_puff2 = false
		_fp_smoke_puff3 = false
		_fp_smoke_ash_done = false
		_fp_emote_ev1 = false
		_fp_emote_ev2 = false
		_fp_emote_ev3 = false
		match eid:
			"drink":
				_ensure_fp_drink_arm()
				_fp_social_dur = 3.20
				_fp_drink_pos_cur = Vector3(0.32, -0.44, -0.50)
				_fp_drink_rot_cur = Vector3(0.08, -0.22, 0.10)
				fp_drink_pivot.position = _fp_drink_pos_cur
				fp_drink_pivot.rotation = _fp_drink_rot_cur
				fp_drink_pivot.visible = true
				fp_drink_light.visible = true
				if seat_glasses.has(0) and is_instance_valid(seat_glasses[0]):
					seat_glasses[0].visible = false
			"smoke":
				_ensure_fp_smoke_arm()
				_fp_social_dur = 4.00
				_fp_smoke_pos_cur = Vector3(0.34, -0.44, -0.48)
				_fp_smoke_rot_cur = Vector3(0.14, -0.34, 0.12)
				fp_smoke_pivot.position = _fp_smoke_pos_cur
				fp_smoke_pivot.rotation = _fp_smoke_rot_cur
				fp_smoke_pivot.visible = true
				fp_smoke_light.visible = true
				if fp_cigar_node != null:
					fp_cigar_node.set_inhale(0.18)
					fp_cigar_node.set_emitting(true)
			"slam_point":
				_ensure_fp_point_arm()
				_fp_social_dur = 2.20
				_fp_point_pos_cur = Vector3(0.30, -0.44, -0.46)
				_fp_point_rot_cur = Vector3(0.14, -0.10, 0.08)
				fp_point_pivot.position = _fp_point_pos_cur
				fp_point_pivot.rotation = _fp_point_rot_cur
				fp_point_pivot.visible = true
				fp_point_light.visible = true
			"laugh":
				_ensure_fp_point_arm()
				_fp_social_dur = 2.55
				_fp_point_pos_cur = Vector3(0.30, -0.44, -0.46)
				_fp_point_rot_cur = Vector3(0.10, -0.14, 0.12)
				fp_point_pivot.position = _fp_point_pos_cur
				fp_point_pivot.rotation = _fp_point_rot_cur
				fp_point_pivot.visible = true
				fp_point_light.visible = true
			"coin_flip":
				_ensure_fp_coin_arm()
				_fp_social_dur = 2.30
				_fp_coin_pos_cur = Vector3(0.28, -0.44, -0.46)
				_fp_coin_rot_cur = Vector3(0.08, -0.12, 0.06)
				fp_coin_pivot.position = _fp_coin_pos_cur
				fp_coin_pivot.rotation = _fp_coin_rot_cur
				fp_coin_pivot.visible = true
				fp_coin_light.visible = true
				if fp_held_coin != null:
					fp_held_coin.visible = true
		return

	if not char_rigs.has(pid):
		return
	var r: Dictionary = char_rigs[pid]
	r["social_act"] = eid
	r["social_t"] = 0.0
	r["social_target_yaw"] = clampf(target_yaw, -1.05, 1.05)
	r["social_holding_glass"] = false
	r["social_puff1"] = false
	r["social_puff2"] = false
	r["social_ev1"] = false
	r["social_ev2"] = false
	r["social_ev3"] = false
	r["idle_act"] = "none"
	r["_micro_act_kind"] = ""
	r["_micro_act_t"] = 0.0
	r["_micro_act_dur"] = 0.0
	if _table_beat_owner == pid:
		_table_beat_owner = ""
	match eid:
		"drink":
			r["social_dur"] = 3.30
			var cur_wr_r: Vector3 = r.get("cur_wr_r_skel", Vector3.ZERO)
			r["drink_start_wr"] = cur_wr_r if cur_wr_r.length_squared() > 0.001 else _get_seated_rest_wrist(r, "R")
			r["drink_attach_t"] = 0.0
			r["drink_attach_pos"] = Vector3(0.0, -0.030, 0.0)
			r["drink_attach_basis"] = Basis.IDENTITY
		"smoke":
			r["social_dur"] = 4.10
			var cn: Props3D.LitCigarNode = r.get("cigar_node", null)
			if cn != null:
				cn.visible = true
				cn.set_inhale(0.18)
				cn.set_emitting(true)
		"slam_point":
			r["social_dur"] = 2.25
		"laugh":
			r["social_dur"] = 2.55
		"coin_flip":
			r["social_dur"] = 2.30
			var coin_n: Node3D = r.get("coin_node", null)
			if coin_n != null:
				coin_n.visible = true

func trigger_drink(pid: String) -> void:
	play_social_emote(pid, "drink", 0.0)

func trigger_smoke(pid: String) -> void:
	play_social_emote(pid, "smoke", 0.0)

## ---------- MULTIPLAYER VOICE LIP-SYNC, REMOTE HEAD-LOOK & SPATIAL AUDIO HEAD ANCHOR ----------
func set_player_voice_level(pid: String, rms: float) -> void:
	if pid == "p0":
		set_local_voice_rms(rms)
		return
	if not char_rigs.has(pid):
		return
	char_rigs[pid]["voice_rms_target"] = clampf(rms, 0.0, 1.0)

## Pipe Seat 0 local mic RMS so idle AI opponents subtly glance toward the human player when speaking!
func set_local_voice_rms(rms: float) -> void:
	_local_voice_rms_target = clampf(rms, 0.0, 1.0)

func set_remote_look(pid: String, yaw: float, pitch: float) -> void:
	if not char_rigs.has(pid):
		return
	var r: Dictionary = char_rigs[pid]
	r["remote_look_active"] = true
	r["remote_look_yaw"] = clampf(yaw, -1.25, 1.25)
	r["remote_look_pitch"] = clampf(pitch, -0.68, 0.42)

func clear_remote_look(pid: String) -> void:
	if not char_rigs.has(pid):
		return
	char_rigs[pid]["remote_look_active"] = false

func get_player_head_node(pid: String) -> Node3D:
	if pid == "p0":
		return camera
	if char_rigs.has(pid):
		var anchor: Node3D = char_rigs[pid].get("head_anchor", null)
		if is_instance_valid(anchor):
			return anchor
		return char_rigs[pid].get("root", null) as Node3D
	return null

## Spawn ultra-fast wispy curling volumetric smoke tendrils using texture-driven cigar_smoke.gdshader
## (cached CurveTexture/GradientTexture1D + strict max-concurrent cap -> ZERO FPS drop on Retina!).
func _ensure_smoke_vfx_caches() -> void:
	if _smoke_scale_curve_tex == null:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.44))
		curve.add_point(Vector2(0.35, 0.96))
		curve.add_point(Vector2(0.78, 1.38))
		curve.add_point(Vector2(1.0, 1.72))
		_smoke_scale_curve_tex = CurveTexture.new()
		_smoke_scale_curve_tex.curve = curve
	if _smoke_grad_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.16, 0.58, 1.0])
		grad.colors = PackedColorArray([
			Color(0.84, 0.86, 0.92, 0.0),
			Color(0.86, 0.88, 0.94, 0.92),
			Color(0.78, 0.82, 0.88, 0.52),
			Color(0.70, 0.74, 0.82, 0.0),
		])
		_smoke_grad_tex = GradientTexture1D.new()
		_smoke_grad_tex.gradient = grad
	if _smoke_ring_torus_mesh == null:
		_smoke_ring_torus_mesh = TorusMesh.new()
		_smoke_ring_torus_mesh.inner_radius = 0.044
		_smoke_ring_torus_mesh.outer_radius = 0.068
		_smoke_ring_torus_mesh.rings = 18
		_smoke_ring_torus_mesh.ring_segments = 8
	if _smoke_ring_quad_mesh == null:
		_smoke_ring_quad_mesh = QuadMesh.new()
		_smoke_ring_quad_mesh.size = Vector2(0.175, 0.175)

func spawn_smoke_puff(origin_world: Vector3, dir_world: Vector3, is_fp := false) -> void:
	_ensure_smoke_vfx_caches()
	while _smoke_puff_list.size() >= 4:
		var oldest: Dictionary = _smoke_puff_list.pop_front()
		var old_n: Node = oldest.get("node", null)
		if is_instance_valid(old_n):
			old_n.queue_free()

	var puff := GPUParticles3D.new()
	puff.position = origin_world
	puff.one_shot = true
	puff.emitting = true
	puff.explosiveness = 0.40
	puff.amount = 6 if is_fp else 5
	puff.lifetime = 2.8
	puff.local_coords = false

	var d := dir_world.normalized()
	if d.length_squared() < 0.01:
		d = Vector3(0.0, 0.20, -1.0).normalized()

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.022 if is_fp else 0.018
	pm.direction = Vector3(d.x, d.y + 0.14, d.z).normalized()
	pm.spread = 19.0 if is_fp else 16.0
	pm.initial_velocity_min = 0.36 if is_fp else 0.30
	pm.initial_velocity_max = 0.68 if is_fp else 0.54
	pm.gravity = Vector3(0.016, 0.135, -0.010)
	pm.damping_min = 0.62
	pm.damping_max = 1.15
	pm.scale_min = 0.62
	pm.scale_max = 1.32
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_curve = _smoke_scale_curve_tex
	pm.color_ramp = _smoke_grad_tex
	puff.process_material = pm

	var q := QuadMesh.new()
	q.size = Vector2(0.135, 0.155) if is_fp else Vector2(0.125, 0.145)
	q.material = Props3D.make_cigar_smoke_material(0, 0.24 if is_fp else 0.26, randf() * 17.0, true)
	puff.draw_pass_1 = q

	social_vfx_root.add_child(puff)
	_smoke_puff_list.append({"node": puff, "t": 0.0, "dur": 3.3})

## Spawn an actual expanding 3D curling smoke O-ring (hybrid volumetric TorusMesh + lacy curl ring quad)
## using cached meshes and capped concurrency for rock-solid 60+ FPS!
func spawn_smoke_ring(origin_world: Vector3, dir_world: Vector3, is_fp := false, ring_scale := 1.0) -> void:
	_ensure_smoke_vfx_caches()
	while _smoke_ring_list.size() >= 3:
		var oldest: Dictionary = _smoke_ring_list.pop_front()
		var old_n: Node = oldest.get("node", null)
		if is_instance_valid(old_n):
			old_n.queue_free()

	var d := dir_world.normalized()
	if d.length_squared() < 0.01:
		d = Vector3(0.0, 0.15, -1.0).normalized()

	var ring_root := Node3D.new()
	ring_root.position = origin_world
	# Orient ring_root so local -Z faces travel direction `d` (XY plane is strictly perpendicular to flight!)
	var up_ref := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	ring_root.basis = Basis.looking_at(d, up_ref)
	social_vfx_root.add_child(ring_root)

	var rng_seed := randf() * 23.0

	# 1. 3D Toroidal Smoke Ring (cached TorusMesh, crisp hollow O-ring silhouette from EVERY 3D camera angle!)
	var torus_mi := MeshInstance3D.new()
	torus_mi.mesh = _smoke_ring_torus_mesh
	torus_mi.rotation.x = PI * 0.5
	var mat_torus := Props3D.make_cigar_smoke_material(2, 0.36 if is_fp else 0.42, rng_seed, false)
	mat_torus.set_shader_parameter("age_progress", 0.06)
	torus_mi.material_override = mat_torus
	ring_root.add_child(torus_mi)

	# 2. Lacy Curling Ring Quad (cached QuadMesh)
	var quad_mi := MeshInstance3D.new()
	quad_mi.mesh = _smoke_ring_quad_mesh
	var mat_quad := Props3D.make_cigar_smoke_material(1, 0.32 if is_fp else 0.36, rng_seed + 4.3, false)
	mat_quad.set_shader_parameter("age_progress", 0.06)
	mat_quad.set_shader_parameter("ring_radius", 0.31)
	mat_quad.set_shader_parameter("ring_thickness", 0.085)
	quad_mi.material_override = mat_quad
	ring_root.add_child(quad_mi)

	var base_s := (0.46 if is_fp else 0.42) * ring_scale
	ring_root.scale = Vector3(base_s, base_s, base_s)

	_smoke_ring_list.append({
		"node": ring_root,
		"mat_torus": mat_torus,
		"mat_quad": mat_quad,
		"dir": d,
		"speed": (0.78 if is_fp else 0.72) * ring_scale,
		"scale_start": base_s,
		"scale_end": (2.25 if is_fp else 2.05) * ring_scale,
		"roll_vel": randf_range(-0.65, 0.65),
		"sway_phase": randf() * TAU,
		"t": 0.0,
		"dur": 2.85,
	})

func _tick_smoke_rings(dt: float) -> void:
	if _smoke_ring_list.is_empty():
		return
	var keep: Array = []
	for item in _smoke_ring_list:
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			continue
		item["t"] = float(item["t"]) + dt
		var t: float = float(item["t"])
		var dur: float = float(item["dur"])
		if t >= dur:
			node.queue_free()
			continue
		var u := clampf(t / dur, 0.0, 1.0)
		var d: Vector3 = item["dir"]
		var spd: float = float(item["speed"]) * exp(-t * 1.10)
		var sway_p: float = float(item["sway_phase"])
		var drift := Vector3(sin(t * 2.1 + sway_p) * 0.05, 0.135 + u * 0.08, cos(t * 1.7 + sway_p) * 0.04)
		node.position += (d * spd + drift) * dt
		# Gently expand ring & tilt slightly upward toward the pendant lantern as it rises
		var sc := lerpf(float(item["scale_start"]), float(item["scale_end"]), 1.0 - pow(1.0 - u, 1.65))
		node.scale = Vector3(sc, sc, sc * lerpf(1.0, 0.75, u))
		node.rotate_object_local(Vector3.FORWARD, float(item["roll_vel"]) * dt)
		node.rotate_object_local(Vector3.RIGHT, 0.18 * dt)
		var mt: ShaderMaterial = item["mat_torus"]
		var mq: ShaderMaterial = item["mat_quad"]
		if mt != null:
			mt.set_shader_parameter("age_progress", u)
		if mq != null:
			mq.set_shader_parameter("age_progress", u)
		keep.append(item)
	_smoke_ring_list = keep

## Synchronous world position of a character's Hand_R coin pad (100% exact inside both live frames & synchronous QA loops!)
func _get_coin_hand_world_pos(r: Dictionary) -> Vector3:
	var skel: Skeleton3D = r.get("skel", null)
	var bones: Dictionary = r.get("bones", {})
	if skel != null and bones.has("Hand_R"):
		var h_idx: int = int(bones["Hand_R"]["idx"])
		var h_xform: Transform3D = skel.global_transform * skel.get_bone_global_pose(h_idx)
		var cid: String = str(r.get("cid", ""))
		var local_p := COIN_HAND_LOCAL_POS + (Vector3(-0.016, 0.018, 0.010) if cid == "don-porky" else Vector3.ZERO) + Vector3(0.0, 0.0, 0.008)
		return h_xform * local_p
	var coin_piv: Node3D = r.get("coin_hand_pivot", null)
	if coin_piv != null and is_instance_valid(coin_piv):
		return coin_piv.global_position
	return (r["root"] as Node3D).global_position + Vector3(0.0, 1.15, 0.42)

## Spawn tactile felt dust burst particles radially across the baize tabletop on [3] slam & [4] laugh slaps!
func spawn_table_dust_puff(impact_world: Vector3, intensity := 1.0) -> void:
	var dust := GPUParticles3D.new()
	dust.position = Vector3(impact_world.x, TABLE_Y + 0.018, impact_world.z)
	dust.one_shot = true
	dust.emitting = true
	dust.explosiveness = 0.90
	dust.preprocess = 0.10
	dust.amount = 18
	dust.lifetime = 0.85
	dust.local_coords = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.012
	pm.emission_ring_radius = 0.055
	pm.emission_ring_inner_radius = 0.018
	pm.direction = Vector3(0.0, 0.42, 0.0)
	pm.spread = 82.0
	pm.initial_velocity_min = 0.28 * intensity
	pm.initial_velocity_max = 0.68 * intensity
	pm.gravity = Vector3(0.0, -0.22, 0.0)
	pm.damping_min = 1.4
	pm.damping_max = 2.4
	pm.scale_min = 0.55
	pm.scale_max = 1.35
	pm.angle_min = -180.0
	pm.angle_max = 180.0

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])
	grad.colors = PackedColorArray([
		Color(0.92, 0.84, 0.66, 0.0),
		Color(0.92, 0.84, 0.66, 0.92),
		Color(0.78, 0.72, 0.58, 0.46),
		Color(0.66, 0.62, 0.52, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	dust.process_material = pm

	var q := QuadMesh.new()
	q.size = Vector2(0.115, 0.115)
	var dmat := Props3D.make_cigar_smoke_material(0, clampf(0.32 * intensity, 0.18, 0.42), randf() * 19.0, true)
	dmat.set_shader_parameter("smoke_color_cool", Color(0.84, 0.78, 0.62))
	dmat.set_shader_parameter("smoke_color_warm", Color(0.98, 0.86, 0.60))
	q.material = dmat
	dust.draw_pass_1 = q

	social_vfx_root.add_child(dust)
	_smoke_puff_list.append({"node": dust, "t": 0.0, "dur": 1.15})

## Spawn spinning gleaming 3D gold coin arc for [5] coin_flip (works in BOTH FP & 3rd-person!)
## Dynamically tracks catch_node or catch_pid so the coin always launches straight from fingers and lands right back into palm!
func spawn_coin_flip_vfx(start_world: Vector3, apex_height := 0.42, dur := 1.18, is_fp := false, catch_node: Node3D = null, mid_drift := Vector3.ZERO, catch_pid := "") -> void:
	var coin := Props3D.build_gold_coin(true)
	coin.position = start_world
	var cscale := 0.94 if is_fp else 1.24
	coin.scale = Vector3(cscale, cscale, cscale)
	social_vfx_root.add_child(coin)
	_coin_vfx_list.append({
		"node": coin,
		"start": start_world,
		"end_fallback": start_world,
		"catch_node": catch_node,
		"catch_pid": catch_pid,
		"apex": apex_height,
		"drift": mid_drift,
		"t": 0.0,
		"dur": dur,
	})

func _tick_coin_vfx(dt: float) -> void:
	if _coin_vfx_list.is_empty():
		return
	var keep: Array = []
	for item in _coin_vfx_list:
		var coin: Node3D = item["node"]
		if not is_instance_valid(coin):
			continue
		item["t"] = float(item["t"]) + dt
		var t: float = float(item["t"])
		var dur: float = float(item["dur"])
		if t >= dur:
			coin.queue_free()
			continue
		var u := clampf(t / dur, 0.0, 1.0)
		var start_p: Vector3 = item["start"]
		var end_p: Vector3 = item["end_fallback"]
		var cpid: String = str(item.get("catch_pid", ""))
		if cpid != "" and char_rigs.has(cpid):
			end_p = _get_coin_hand_world_pos(char_rigs[cpid])
			item["end_fallback"] = end_p
		else:
			var cnode: Node3D = item.get("catch_node", null)
			if cnode != null and is_instance_valid(cnode):
				end_p = cnode.global_position
				item["end_fallback"] = end_p
		var apex_h: float = float(item["apex"])
		var base_p := start_p.lerp(end_p, u)
		var arc_y := 4.0 * u * (1.0 - u) * apex_h
		coin.position = base_p + Vector3(0.0, arc_y, 0.0) + (item["drift"] as Vector3) * sin(u * PI)
		coin.rotation.x += dt * 22.0
		coin.rotation.y += dt * 4.6
		coin.rotation.z += dt * 3.0
		keep.append(item)
	_coin_vfx_list = keep

func _tick_smoke_puffs(dt: float) -> void:
	if _smoke_puff_list.is_empty():
		return
	var keep: Array = []
	for item in _smoke_puff_list:
		var node: GPUParticles3D = item["node"]
		if not is_instance_valid(node):
			continue
		item["t"] = float(item["t"]) + dt
		if float(item["t"]) >= float(item["dur"]):
			node.queue_free()
			continue
		keep.append(item)
	_smoke_puff_list = keep

## ---------- QA POSE HOOKS (for deterministic @scene-qa screenshot capture) ----------
func qa_clear_poses() -> void:
	hold_roulette_visuals = false
	_detach_revolver_to_world()
	_cancel_fp_social()
	_clear_card_deal_vfx()
	for ch in social_vfx_root.get_children():
		ch.queue_free()
	_smoke_puff_list.clear()
	_smoke_ring_list.clear()
	_coin_vfx_list.clear()
	set_spectator_mode(false)
	for pid in char_rigs.keys():
		_cancel_ai_social(pid)
		var r: Dictionary = char_rigs[pid]
		r["voice_rms_target"] = 0.0
		r["voice_rms_cur"] = 0.0
		r["remote_look_active"] = false
		r["_micro_act_kind"] = ""
		r["_micro_act_t"] = 0.0
		r["_micro_act_dur"] = 0.0
		r["_micro_act_timer"] = randf_range(4.5, 7.5)
		if str(r["mood"]) != "dead":
			r["mood"] = "idle"
			r["mood_timer"] = 0.0
			r["cur_arm_raise"] = 0.0
	revolver.visible = false

func qa_pose_gun(pid: String, stage := "aim_temple") -> void:
	hold_roulette_visuals = true
	revolver.visible = true
	if pid == "p0":
		_attach_revolver_to_fp()
		set_fp_roulette_stage(stage)
		_fp_arc_t = 1.0
		var target_tf := _get_fp_gun_stage_pose(stage)
		_fp_pos_cur = target_tf["pos"]
		_fp_rot_cur = target_tf["rot"]
		_fp_rot_q_cur = Quaternion.from_euler(_fp_rot_cur)
		fp_roulette_pivot.position = _fp_pos_cur
		fp_roulette_pivot.basis = Basis(_fp_rot_q_cur)
		return
	if not char_rigs.has(pid):
		return
	_attach_revolver_to_hand(pid)
	var r: Dictionary = char_rigs[pid]
	r["mood"] = "roulette"
	r["mood_timer"] = 12.0
	r["roulette_stage"] = stage
	r["cur_arm_raise"] = 0.56 if stage == "raise_mid" else 1.0
	(r["expr_cur"] as Dictionary)["grip_r"] = 1.0

## Unified deterministic QA pose hook for all 5 social emotes ("drink"|"smoke"|"slam_point"|"laugh"|"coin_flip").
func qa_pose_emote(pid: String, emote_id: String, phase := 0.60, target_yaw := 0.0) -> void:
	var eid := emote_id.strip_edges().to_lower()
	var p := clampf(phase, 0.0, 0.98)
	if pid == "p0":
		_detach_revolver_to_world()
		_cancel_fp_social()
		play_social_emote("p0", eid, target_yaw)
		var target_t := p * _fp_social_dur
		var steps := maxi(20, int(ceil(target_t / 0.04)))
		var step_dt := target_t / float(steps)
		for _i in range(steps):
			_tick_fp_social(step_dt)
			# Sync FP camera pitch/yaw/roll/forward immediately so QA captures match live gameplay 1:1 even with _process off!
			_fp_head_pitch = lerpf(_fp_head_pitch, _fp_social_pitch, 1.0 - exp(-step_dt * 10.0))
			_fp_head_yaw = lerpf(_fp_head_yaw, _fp_social_yaw, 1.0 - exp(-step_dt * 10.0))
			_fp_head_roll = lerpf(_fp_head_roll, _fp_social_roll, 1.0 - exp(-step_dt * 10.0))
			_fp_cam_fwd = lerpf(_fp_cam_fwd, _fp_social_fwd, 1.0 - exp(-step_dt * 10.0))
			camera.position = cam_base_pos + Vector3(0.0, 0.0, _fp_cam_fwd)
			camera.rotation = Vector3(current_pitch + _fp_head_pitch, current_yaw + _fp_head_yaw, _fp_head_roll)
			_tick_smoke_puffs(step_dt)
			_tick_smoke_rings(step_dt)
			_tick_coin_vfx(step_dt)
		if eid == "smoke" and _smoke_ring_list.is_empty() and _smoke_puff_list.is_empty() and p >= 0.45:
			var fwd := -camera.global_transform.basis.z
			if local_char_id == "clucky" or local_char_id == "deadpan-shiba":
				spawn_smoke_puff(camera.global_position + fwd * 0.34 + Vector3(0.0, -0.05, 0.0), fwd + Vector3(0.0, 0.08, 0.0), true)
			else:
				spawn_smoke_ring(camera.global_position + fwd * 0.42 + Vector3(-0.04, -0.02, 0.0), fwd + Vector3(0.0, 0.10, 0.0), true, 1.0)
				spawn_smoke_puff(camera.global_position + fwd * 0.34 + Vector3(0.0, -0.05, 0.0), fwd + Vector3(0.0, 0.12, 0.0), true)
				_tick_smoke_rings(0.42)
		if fp_cigar_node != null and eid == "smoke":
			for _j in range(10):
				fp_cigar_node.tick(0.05, elapsed)
		return

	if not char_rigs.has(pid):
		return
	if _revolver_attached_pid == pid:
		_detach_revolver_to_world()
	_cancel_ai_social(pid)
	play_social_emote(pid, eid, target_yaw)
	var r: Dictionary = char_rigs[pid]
	var target_ai_t := p * float(r["social_dur"])
	var steps_ai := maxi(24, int(ceil(target_ai_t / 0.035)))
	var step_ai_dt := target_ai_t / float(steps_ai)
	for _i in range(steps_ai):
		_tick_character(pid, r, step_ai_dt)
		_tick_smoke_puffs(step_ai_dt)
		_tick_smoke_rings(step_ai_dt)
		_tick_coin_vfx(step_ai_dt)
	# Ensure smoke VFX is clearly visible mid-flight if captured near exhale!
	if eid == "smoke" and _smoke_ring_list.is_empty() and _smoke_puff_list.is_empty() and p >= 0.45:
		var skel: Skeleton3D = r["skel"]
		var root: Node3D = r["root"]
		var r_cid := str(r.get("cid", ""))
		var mouth_w := skel.global_transform * _get_character_mouth_skel_pos(r, false)
		var fdir := (root.global_transform.basis.z + Vector3(0.0, 0.14, 0.0)).normalized()
		if r_cid == "clucky" or r_cid == "deadpan-shiba":
			spawn_smoke_puff(mouth_w + fdir * 0.08, fdir, false)
		else:
			spawn_smoke_ring(mouth_w + fdir * 0.18, fdir, false, 1.0)
			spawn_smoke_puff(mouth_w + fdir * 0.08, fdir, false)
			_tick_smoke_rings(0.35)

func qa_pose_drink(pid: String, progress := 0.50) -> void:
	qa_pose_emote(pid, "drink", progress, 0.0)

func qa_pose_smoke(pid: String, progress := 0.64) -> void:
	qa_pose_emote(pid, "smoke", progress, 0.0)

## Snap one or all seated AI characters cleanly to peak comedic Liar's Bar shock hold for QA inspection.
func qa_pose_shock(pid: String = "") -> void:
	var targets: Array = [pid] if (pid != "" and char_rigs.has(pid)) else char_rigs.keys()
	for tid in targets:
		var r: Dictionary = char_rigs[tid]
		if str(r["mood"]) == "dead":
			continue
		_cancel_ai_social(tid)
		r["mood"] = "shock"
		r["mood_timer"] = 8.0
		r["cur_mood_time"] = 0.36
		r["look_target"] = Vector3(0.0, TABLE_Y + 0.16, 0.0)
	for _i in range(28):
		for tid in targets:
			var r: Dictionary = char_rigs[tid]
			r["cur_mood_time"] = 0.36
			_tick_character(tid, r, 0.04)

## Spawn & freeze physical 3D dealt tarot cards cleanly mid-flight across the green felt for QA capture.
func qa_pose_card_deal(deals: Array = [], progress := 0.45) -> void:
	var dlist := deals
	if dlist.is_empty():
		dlist = [
			{"pid": "p0", "seat": 0, "card_type": "PEEK"},
			{"pid": "p1", "seat": 1, "card_type": "SWAP"},
			{"pid": "p2", "seat": 2, "card_type": "PEEK"},
			{"pid": "p3", "seat": 3, "card_type": "SWAP"},
		]
	play_deal_cards_animation(dlist)
	var total_t := clampf(progress, 0.05, 0.95) * (0.40 + float(maxi(0, dlist.size() - 1)) * 0.14)
	var steps := maxi(1, int(ceil(total_t / 0.02)))
	var step_dt := total_t / float(steps)
	for _i in range(steps):
		_tick_card_deal_vfx(step_dt)

## Snap camera immediately to Spectator Mode ("" / -1 = elevated Overview; "p1".."p3" / 1..3 = seat POV) for QA capture.
func qa_pose_spectator(target_pid = "") -> void:
	_stage_preset = StagePreset.SEATED_FPS
	is_title_mode = false
	_title_lineup_mode = false
	_lobby_stage_mode = false
	set_spectator_mode(true, target_pid)
	var goal := _compute_spectator_camera_goal()
	current_cam_pos = goal["pos"]
	current_yaw = float(goal["yaw"])
	current_pitch = float(goal["pitch"])
	current_fov = float(goal["fov"])
	_fp_head_roll = 0.0
	_fp_head_pitch = 0.0
	_fp_head_yaw = 0.0
	camera.position = current_cam_pos
	camera.rotation = Vector3(current_pitch, current_yaw, 0.0)
	camera.fov = current_fov
	camera.current = true

func show_speech(_actor_id: String, _text: String) -> void:
	# Speech text captions disabled so the table stays clean for upcoming voice acting / voice chat.
	pass

func set_table_projection(title: String, sub: String = "", col: Color = Color(0.988, 0.886, 0.608), seat_idx: int = -1) -> void:
	var changed := (title != _proj_title) or (sub != _proj_sub) or (not col.is_equal_approx(_proj_color))
	_proj_title = title
	_proj_sub = sub
	_proj_color = col
	_proj_seat_idx = seat_idx
	_proj_custom_yaw = NAN
	proj_title_lbl.text = title
	proj_sub_lbl.text = sub
	proj_sub_lbl.visible = sub != ""
	if changed:
		_proj_fade = 0.0
		_proj_scale_pop = 0.88

func set_ai_roulette_stage(pid: String, stage: String) -> void:
	if not char_rigs.has(pid):
		return
	var r: Dictionary = char_rigs[pid]
	if r["mood"] == "dead":
		return
	r["roulette_stage"] = stage
	r["mood"] = "roulette"
	r["mood_timer"] = 8.0

func trigger_nearby_flinch(shooter_pid: String) -> void:
	var shooter_pos := Vector3.ZERO
	if shooter_pid == "p0":
		shooter_pos = SEATS[0]["pos"]
	elif char_rigs.has(shooter_pid):
		shooter_pos = char_rigs[shooter_pid]["root"].global_position
	var idx := 0
	for pid in char_rigs.keys():
		if pid == shooter_pid:
			continue
		var r: Dictionary = char_rigs[pid]
		if r["mood"] == "dead":
			continue
		var local_shot: Vector3 = r["root"].to_local(shooter_pos)
		r["flinch_dir"] = -1.0 if local_shot.x >= 0.0 else 1.0
		var cid: String = str(r["cid"])
		var amp := 0.90
		match cid:
			"clucky": amp = 1.35
			"madame-foxy": amp = 0.95
			"don-porky": amp = 0.85
			"deadpan-shiba": amp = 0.42
		r["flinch_amp"] = amp
		# Stagger reaction 0.03-0.10s per seat so bystanders never jerk identically on the same frame!
		r["flinch_delay"] = clampf(0.03 + float(idx) * 0.028 + randf_range(0.0, 0.014), 0.03, 0.10)
		idx += 1

## Staggered bystander exhale/relief reaction when someone survives a blank click!
func trigger_blank_relief(actor_pid: String) -> void:
	if elapsed - _last_blank_relief_stamp < 0.20:
		return
	_last_blank_relief_stamp = elapsed
	var idx := 0
	for pid in char_rigs.keys():
		if pid == actor_pid:
			continue
		var r: Dictionary = char_rigs[pid]
		if str(r["mood"]) == "dead":
			continue
		r["blank_relief_delay"] = 0.06 + float(idx) * 0.04 + randf_range(0.0, 0.02)
		idx += 1

func trigger_card_flick(card_type: String, actor_pid: String = "p0") -> void:
	var seat_i := _pid_to_seat(actor_pid)
	var spawn_pos := Vector3(0.24, TABLE_Y + 0.015, 0.82)
	var spawn_yaw := -0.22
	var target_pos := Vector3(mystery_box.position.x, TABLE_Y + 0.15, mystery_box.position.z)
	if seat_i == 0:
		for tc in table_cards:
			if tc.card_type == card_type:
				tc.trigger_flick()
				spawn_pos = tc.global_position
				spawn_yaw = tc.rotation.y
				break
	elif seat_i >= 1 and seat_i < SEATS.size():
		var seat_land := _get_deal_seat_landing(seat_i, 0)
		spawn_pos = seat_land["pos"]
		spawn_yaw = float(seat_land["yaw"])
	# Spawn a self-cleaning 3D flick card flourish in card_vfx_root so the animation survives _sync_table_cards()!
	var vfx_card := Props3D.TableCardNode.new()
	vfx_card.setup(card_type, 0)
	vfx_card.click_area.monitoring = false
	vfx_card.click_area.monitorable = false
	vfx_card.position = spawn_pos + Vector3(0.0, 0.015, 0.0)
	vfx_card.base_pos = spawn_pos + Vector3(0.0, 0.015, 0.0)
	vfx_card.rotation.y = spawn_yaw
	vfx_card.usable = true
	vfx_card.armed = (card_type == "SWAP")
	vfx_card.trigger_flick()
	card_vfx_root.add_child(vfx_card)

	var burst_light := OmniLight3D.new()
	burst_light.position = Vector3(0.0, 0.09, 0.0)
	burst_light.light_color = Color(1.0, 0.34, 0.24) if card_type == "SWAP" else Color(1.0, 0.86, 0.42)
	burst_light.omni_range = 1.45
	burst_light.light_energy = 3.2
	vfx_card.add_child(burst_light)

	_flick_vfx_list.append({
		"node": vfx_card,
		"light": burst_light,
		"start_pos": spawn_pos,
		"end_pos": spawn_pos.lerp(target_pos, 0.42),
		"start_yaw": spawn_yaw,
		"t": 0.0,
		"dur": 0.56,
	})

func _pid_to_seat(pid_val) -> int:
	if pid_val is int:
		return clampi(int(pid_val), 0, SEATS.size() - 1)
	var s := str(pid_val)
	if s.begins_with("p") and s.length() >= 2:
		var parsed := s.substr(1).to_int()
		return clampi(parsed, 0, SEATS.size() - 1)
	if char_rigs.has(s):
		return int(char_rigs[s]["seat"])
	return 0

func _get_deal_seat_landing(seat_i: int, slot_idx: int) -> Dictionary:
	match seat_i:
		0:
			var x_off := 0.16 + float(slot_idx) * 0.23
			var z_off := 0.85 - float(slot_idx) * 0.05
			return {
				"pos": Vector3(x_off, TABLE_Y + 0.008, z_off),
				"yaw": -0.14 - float(slot_idx) * 0.14,
				"face_up": true,
				"tuck_dir": Vector3(0.0, 0.0, 0.18),
			}
		1:
			return {
				"pos": Vector3(-0.85 + float(slot_idx) * 0.03, TABLE_Y + 0.008, -0.08 + float(slot_idx) * 0.24),
				"yaw": PI * (0.42 + float(slot_idx) * 0.04),
				"face_up": false,
				"tuck_dir": Vector3(-0.26, 0.0, -0.04),
			}
		2:
			return {
				"pos": Vector3(0.14 - float(slot_idx) * 0.25, TABLE_Y + 0.008, -0.84),
				"yaw": 0.10 - float(slot_idx) * 0.18,
				"face_up": false,
				"tuck_dir": Vector3(0.0, 0.0, -0.26),
			}
		_:
			return {
				"pos": Vector3(0.85 - float(slot_idx) * 0.02, TABLE_Y + 0.008, -0.05 - float(slot_idx) * 0.24),
				"yaw": -PI * (0.42 + float(slot_idx) * 0.04),
				"face_up": false,
				"tuck_dir": Vector3(0.26, 0.0, -0.04),
			}

func _clear_card_deal_vfx() -> void:
	for item in _deal_vfx_list:
		var node: Node = item.get("node", null)
		if is_instance_valid(node):
			node.queue_free()
	_deal_vfx_list.clear()
	_pending_deal_slots.clear()
	_pending_opp_deal_slots.clear()
	if is_instance_valid(_deal_deck_node):
		_deal_deck_node.queue_free()
	_deal_deck_node = null
	_deal_deck_layers.clear()
	_deal_deck_sink_t = -1.0

func _ensure_deal_deck(origin: Vector3, card_count := 5) -> void:
	if is_instance_valid(_deal_deck_node):
		_deal_deck_node.queue_free()
	_deal_deck_layers.clear()
	_deal_deck_sink_t = -1.0
	var deck := Node3D.new()
	deck.position = origin
	var brass := Props3D._make_std_mat(Color(0.72, 0.56, 0.26), 0.36, 0.78)
	var back_tex := load("res://assets/branding/logo-crest-badge.jpg") as Texture2D
	var back_mat := Props3D._make_std_mat(Color(0.38, 0.14, 0.12), 0.50, 0.22, back_tex)
	var layers := clampi(maxi(5, card_count + 2), 5, 10)
	for k in range(layers):
		var layer_root := Node3D.new()
		var y_k := 0.003 + float(k) * 0.0042
		layer_root.position = Vector3(0.0, y_k, 0.0)
		layer_root.rotation.y = float(k - 2) * 0.022
		Props3D._add_box(layer_root, Vector3(0.148, 0.0038, 0.218), Vector3.ZERO, brass)
		var top_p := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(0.138, 0.208)
		top_p.mesh = q
		top_p.position = Vector3(0.0, 0.0022, 0.0)
		top_p.material_override = back_mat
		layer_root.add_child(top_p)
		deck.add_child(layer_root)
		_deal_deck_layers.append(layer_root)
	card_vfx_root.add_child(deck)
	_deal_deck_node = deck

## Tactile 3D Card-Dealing Choreography: launches physical tarot cards from center felt deck
## in staggered spinning arcs (0.40s flight, 0.13s stagger per seat) to every dealt player!
## Tracks _pending_deal_slots so persistent TableCardNodes appear seamlessly upon landing (zero double-card ghosting!).
func play_deal_cards_animation(deals: Array) -> void:
	if deals.is_empty():
		return
	_clear_card_deal_vfx()

	# Place deck cleanly at center felt (offset left slightly if Mystery Box occupies dead-center)
	var box_at_center := (mystery_box.position.x * mystery_box.position.x + mystery_box.position.z * mystery_box.position.z) < 0.09
	var deck_origin := Vector3(-0.34, TABLE_Y + 0.006, 0.04) if box_at_center else Vector3(0.0, TABLE_Y + 0.006, -0.04)
	_ensure_deal_deck(deck_origin, deals.size())

	var existing_s0 := table_cards.size()
	var seat_slot_counts: Dictionary = {}
	for i in range(deals.size()):
		var entry = deals[i]
		var seat_i := 0
		var ctype := "PEEK"
		var explicit_slot := -1
		if entry is Dictionary:
			if entry.has("seat"):
				seat_i = clampi(int(entry["seat"]), 0, SEATS.size() - 1)
			elif entry.has("pid"):
				seat_i = _pid_to_seat(entry["pid"])
			ctype = str(entry.get("card_type", "PEEK"))
			if entry.has("slot_idx"):
				explicit_slot = clampi(int(entry["slot_idx"]), 0, 1)
		else:
			seat_i = _pid_to_seat(entry)

		var local_dealt := int(seat_slot_counts.get(seat_i, 0))
		seat_slot_counts[seat_i] = local_dealt + 1
		var slot_idx := local_dealt
		if explicit_slot >= 0:
			slot_idx = explicit_slot
		elif seat_i == 0:
			# Fix mid-night bonus deal: if player already holds 1 card, land cleanly on slot 1 instead of overwriting slot 0!
			slot_idx = mini(1, existing_s0 + local_dealt)
		else:
			var opp_existing := int(_last_opp_card_counts.get(seat_i, 0))
			slot_idx = mini(1, opp_existing + local_dealt)

		if seat_i == 0:
			_pending_deal_slots[slot_idx] = true
			if slot_idx < table_cards.size() and is_instance_valid(table_cards[slot_idx]):
				table_cards[slot_idx].visible = false
		else:
			_pending_opp_deal_slots["%d:%d" % [seat_i, slot_idx]] = true

		var landing := _get_deal_seat_landing(seat_i, slot_idx)
		var card := Props3D.TableCardNode.new()
		card.setup(ctype, slot_idx)
		card.click_area.monitoring = false
		card.click_area.monitorable = false
		var top_y := 0.0042 * float(maxi(1, _deal_deck_layers.size() - i))
		var start_p := deck_origin + Vector3(0.0, top_y + 0.005, 0.0)
		card.position = start_p
		card.base_pos = start_p
		card.rotation = Vector3(PI, 0.0, 0.0) # starts face-down on deck
		card.visible = false
		card_vfx_root.add_child(card)

		var land_light := OmniLight3D.new()
		land_light.position = Vector3(0.0, 0.08, 0.0)
		land_light.light_color = Color(1.0, 0.86, 0.42) if seat_i == 0 else Color(0.95, 0.72, 0.36)
		land_light.omni_range = 1.15 if seat_i == 0 else 0.65
		land_light.light_energy = 0.0
		card.add_child(land_light)

		_deal_vfx_list.append({
			"node": card,
			"light": land_light,
			"card_index": i,
			"seat": seat_i,
			"slot_idx": slot_idx,
			"card_type": ctype,
			"start_pos": start_p,
			"end_pos": landing["pos"],
			"end_yaw": float(landing["yaw"]),
			"face_up": bool(landing["face_up"]),
			"tuck_dir": landing["tuck_dir"],
			"delay": float(i) * 0.13,
			"t": 0.0,
			"dur": 0.40,
			"hold_dur": 0.18,
			"launched": false,
			"landed": false,
		})

## ---------- MULTIPLAYER-READY SPECTATOR CAMERA SYSTEM ----------
func _normalize_spectator_pid(target_pid) -> String:
	if target_pid == null:
		return ""
	if target_pid is int:
		if int(target_pid) < 0:
			return ""
		return "p%d" % clampi(int(target_pid), 0, SEATS.size() - 1)
	if target_pid is Dictionary:
		return str(target_pid.get("id", ""))
	var s := str(target_pid).strip_edges()
	if s == "" or s == "-1":
		return ""
	return s

func set_spectator_mode(enabled: bool, target_pid = "") -> void:
	if enabled:
		spectator_mode = true
		spectator_target_pid = _normalize_spectator_pid(target_pid)
		_spectator_yaw_offset = 0.0
		_spectator_pitch_offset = 0.0
		_cancel_fp_social()
		if _revolver_in_fp:
			_detach_revolver_to_world()
	else:
		var was_spectating := spectator_mode
		spectator_mode = false
		spectator_target_pid = ""
		_spectator_yaw_offset = 0.0
		_spectator_pitch_offset = 0.0
		if was_spectating:
			look_yaw = 0.0
			look_pitch = -0.18
			current_yaw = 0.0
			current_pitch = -0.18
			current_fov = 54.0
			_fp_cam_drop = 0.0
			_fp_cam_side = 0.0
			_fp_cam_fwd = 0.0
			_fp_dead_t = 0.0
			_fp_dead_thud_done = false
			_fp_head_roll = 0.0
			_fp_head_pitch = 0.0
			_fp_head_yaw = 0.0
			current_cam_pos = cam_base_pos
			camera.position = current_cam_pos
			camera.rotation = Vector3(current_pitch, current_yaw, 0.0)
			camera.fov = current_fov

func cycle_spectator_view(dir: int, alive_pids: Array) -> String:
	var views: Array[String] = [""]
	for item in alive_pids:
		var npid := _normalize_spectator_pid(item)
		if npid != "" and not views.has(npid):
			views.append(npid)
	var cur_idx := views.find(spectator_target_pid)
	if cur_idx < 0:
		cur_idx = 0
	var step := 1 if dir >= 0 else -1
	var next_idx := (cur_idx + step + views.size()) % views.size()
	spectator_mode = true
	spectator_target_pid = views[next_idx]
	_spectator_yaw_offset = 0.0
	_spectator_pitch_offset = 0.0
	return spectator_target_pid

func is_spectator_mode() -> bool:
	return spectator_mode

func get_spectator_target_pid() -> String:
	return spectator_target_pid

func get_spectator_target_seat() -> int:
	if spectator_target_pid == "":
		return -1
	return _pid_to_seat(spectator_target_pid)

func get_spectator_label() -> String:
	if spectator_target_pid == "":
		return L10n.pick("全局赌桌", "Full Table")
	var cname: String = str(_spectator_seat_names.get(spectator_target_pid, spectator_target_pid))
	return L10n.pick("%s 视角", "%s POV", [cname])

func _compute_spectator_camera_goal() -> Dictionary:
	if spectator_target_pid == "":
		# Elevated cinematic full-table 3/4 noir overview (clears overhead pendant shade cleanly!)
		var ov_pos := Vector3(sin(elapsed * 0.14) * 0.14, 2.52, 2.42)
		var look_at_pt := Vector3(0.0, 1.06, -0.10)
		var d := (look_at_pt - ov_pos).normalized()
		var base_yaw := atan2(-d.x, -d.z)
		var base_pitch := asin(clampf(d.y, -0.95, 0.95))
		return {
			"pos": ov_pos,
			"yaw": base_yaw + _spectator_yaw_offset,
			"pitch": clampf(base_pitch + _spectator_pitch_offset, -1.05, 0.20),
			"fov": 52.0,
		}
	var seat_i := _pid_to_seat(spectator_target_pid)
	var layout: Dictionary = SEATS[seat_i]
	var sp: Vector3 = layout["pos"]
	var ry: float = float(layout["rot_y"])
	var fwd := Vector3(sin(ry), 0.0, cos(ry)).normalized()
	var char_left := Vector3(cos(ry), 0.0, -sin(ry)).normalized()
	# Elevated cinematic over-the-left-shoulder seat POV (+2.10m Y, 0.74m back, 0.56m left):
	# frames watched survivor cleanly in the bottom-right corner (~14%) with an unobstructed sightline across the table!
	var pov_pos := sp + Vector3(0.0, 2.10, 0.0) - fwd * 0.74 + char_left * 0.56
	var look_pt := Vector3(0.0, 1.12, 0.0)
	var d2 := (look_pt - pov_pos).normalized()
	var base_yaw2 := atan2(-d2.x, -d2.z)
	var base_pitch2 := asin(clampf(d2.y, -0.95, 0.95))
	return {
		"pos": pov_pos,
		"yaw": base_yaw2 + _spectator_yaw_offset,
		"pitch": clampf(base_pitch2 + _spectator_pitch_offset, -0.78, 0.32),
		"fov": 56.0,
	}

func set_mood(player_id: String, mood: String, dur := 2.2) -> void:
	if char_rigs.has(player_id):
		var r: Dictionary = char_rigs[player_id]
		if r["mood"] == "dead":
			return
		if r["mood"] != mood:
			r["cur_mood_time"] = 0.0
		if mood != "idle":
			r["_micro_act_kind"] = ""
			r["_micro_act_t"] = 0.0
			r["_micro_act_dur"] = 0.0
		r["mood"] = mood
		r["mood_timer"] = 0.0 if (mood == "dead" or mood == "idle") else dur

## Called whenever the human merchant dials the asking price up/down:
## Smooth, unhurried single reaction with a strict 1.2s cooldown so tapping A/D rapidly NEVER causes spastic head-jerking!
func notify_price_adjusted(price: int, delta: int) -> void:
	for pid in char_rigs.keys():
		var r: Dictionary = char_rigs[pid]
		if r["mood"] == "dead":
			continue
		if float(r.get("price_react_cd", 0.0)) > 0.0:
			continue
		r["price_react_t"] = 1.05
		r["price_react_dur"] = 1.05
		r["price_react_cd"] = 1.25
		if price >= 700:
			r["price_react_dir"] = -1.0 # rip-off -> single disapproving lean-back & skeptical head tilt
		elif price <= 350:
			r["price_react_dir"] = 1.0  # bargain -> single approving nod & subtle lean-in
		else:
			r["price_react_dir"] = -0.65 if delta > 0 else 0.65

## Direct expression override hook for visual QA / cutscenes (pid can be "p1".."p3", character_id, or "landlord-owl").
func set_expression_override(pid: String, weights: Dictionary) -> void:
	if pid == "landlord-owl":
		landlord_expr_override = weights.duplicate()
		return
	if char_rigs.has(pid):
		char_rigs[pid]["expr_override"] = weights.duplicate()
		return
	for r in char_rigs.values():
		if str(r["cid"]) == pid:
			r["expr_override"] = weights.duplicate()

func clear_expression_overrides() -> void:
	landlord_expr_override.clear()
	for r in char_rigs.values():
		r["expr_override"] = {}

## Diagnostics helper for headless QA contract verification (bones + blendshapes per loaded character).
func get_rig_diagnostics() -> Dictionary:
	var out: Dictionary = {}
	var owl_bs: Array = []
	for entry in landlord_blends:
		for k in (entry["map"] as Dictionary).keys():
			if not owl_bs.has(k):
				owl_bs.append(k)
	out["landlord-owl"] = {
		"bones": landlord_bones.keys(),
		"blend_shapes": owl_bs,
	}
	for pid in char_rigs.keys():
		var r: Dictionary = char_rigs[pid]
		var bs: Array = []
		for entry in (r["blends"] as Array):
			for k in (entry["map"] as Dictionary).keys():
				if not bs.has(k):
					bs.append(k)
		out[str(r["cid"])] = {
			"pid": pid,
			"bones": (r["bones"] as Dictionary).keys(),
			"blend_shapes": bs,
		}
	return out

func sync_from_core(core: GameCore, draft_use_swap: bool) -> void:
	var prev_phase := _current_phase
	_current_phase = core.phase
	_merchant_id = core.merchant_id
	_roulette_target_id = core.roulette_target_id
	_last_asking_price = int(core.asking_price)
	_human_is_merchant = core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0"
	_human_is_buyer = core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0"
	_human_is_sniper = core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0"
	_human_is_roulette = core.phase == "ROULETTE" and core.roulette_target_id == "p0"
	var h_pl := core.get_player("p0")
	if not h_pl.is_empty() and h_pl.has("character_id"):
		set_local_character(str(h_pl.get("character_id", "")))
	_human_dead = (not is_title_mode) and (not h_pl.is_empty()) and (not bool(h_pl["alive"]))
	_any_roulette = (core.phase == "ROULETTE")

	_active_actor_id = ""
	if core.phase == "MERCHANT_PEEK_AND_PRICE":
		_active_actor_id = core.merchant_id
	elif core.phase == "BUYER_DECISION":
		_active_actor_id = core.current_buyer_id
	elif core.phase == "ROULETTE":
		_active_actor_id = core.roulette_target_id
	elif core.phase == "SNIPE_TARGET":
		_active_actor_id = core.snipe_shooter_id

	_spectator_alive_pids.clear()
	for p in core.players:
		var cid_p := str(p.get("character_id", ""))
		var disp_p := L10n.player_name(p)
		if GameCore.CHARACTERS.has(cid_p) and not bool(p.get("is_human", false)):
			_spectator_seat_names[str(p["id"])] = L10n.char_name(cid_p)
		else:
			_spectator_seat_names[str(p["id"])] = disp_p
		if bool(p.get("alive", false)):
			_spectator_alive_pids.append(str(p["id"]))
		if chip_stacks.has(p["id"]):
			chip_stacks[p["id"]].set_amount(int(p["chips"]))
		if nameplates_3d.has(p["id"]):
			var tag: Label3D = nameplates_3d[p["id"]]
			if not p["alive"]:
				tag.text = L10n.pick("%s · 出局", "%s · OUT", [disp_p])
				tag.modulate = Color(0.62, 0.52, 0.48, 0.80)
			else:
				var odds := GameCore.get_odds_text(p)
				var prefix := "· " if p["id"] == core.merchant_id else ""
				tag.text = "%s%s   $%d   %s" % [prefix, disp_p, int(p["chips"]), odds]
				if p["id"] == snipe_highlight_id:
					tag.modulate = Color(1.0, 0.36, 0.32)
				elif p["id"] == _active_actor_id:
					tag.modulate = Color(1.0, 0.90, 0.52)
				else:
					tag.modulate = Color(0.95, 0.90, 0.80)
		if not p["alive"] and char_rigs.has(p["id"]):
			char_rigs[p["id"]]["mood"] = "dead"
		elif char_rigs.has(p["id"]):
			var rig_p: Dictionary = char_rigs[p["id"]]
			var p_chips := int(p.get("chips", 0))
			var rent_amt := int(core.rent_amount)
			var rem_ch := maxi(1, int(p.get("total_chambers", 6)) - int(p.get("shots_fired", 0)))
			var b_odds := 1.0 / float(rem_ch)
			rig_p["chips"] = p_chips
			rig_p["rent_amount"] = rent_amt
			rig_p["bullet_odds"] = b_odds
			var broke_d := 0.58 if (rent_amt > 0 and p_chips < rent_amt) else (0.24 if (rent_amt > 0 and p_chips < int(float(rent_amt) * 1.25)) else 0.0)
			var odds_d := clampf((b_odds - 0.19) * 1.35, 0.0, 0.78)
			var raw_dread := clampf(maxf(broke_d, odds_d) + (0.22 if (broke_d > 0.30 and odds_d > 0.20) else 0.0), 0.0, 1.0)
			var cid_d := str(rig_p["cid"])
			rig_p["dread_level"] = clampf(raw_dread * (0.48 if cid_d == "deadpan-shiba" else (1.22 if cid_d == "clucky" else 1.0)), 0.0, 1.0)

	# Update diegetic Rent Night 3D stamps directly over each seated opponent!
	for pid in status_stamps_3d.keys():
		status_stamps_3d[pid].visible = false
	if core.phase == "RENT_COLLECTION":
		for o in core.rent_outcomes:
			var oid: String = o["player_id"]
			if status_stamps_3d.has(oid):
				var st: Label3D = status_stamps_3d[oid]
				st.visible = true
				if bool(o["paid"]):
					st.text = L10n.pick("✔  结清 $%d", "✔  PAID $%d", [int(o["amount"])])
					st.modulate = Color(0.55, 0.96, 0.66)
				else:
					st.text = L10n.pick("✕  欠租 · 扣扳机", "✕  SHORT · TRIGGER")
					st.modulate = Color(1.0, 0.34, 0.28)

	_sync_table_cards(core, draft_use_swap)

	# Show "BOMB" inside locally peeked box whenever human merchant arms draft_use_swap + crimson shudder!
	var box_display_item := str(core.box.get("actual_item", "GOLD"))
	var armed_local_swap := _human_is_merchant and draft_use_swap
	if armed_local_swap:
		box_display_item = "BOMB"
	mystery_box.set_item(box_display_item)
	if armed_local_swap and not _prev_draft_use_swap:
		if mystery_box.has_method("trigger_swap_shudder"):
			mystery_box.call("trigger_swap_shudder")
		spawn_table_dust_puff(mystery_box.global_position, 0.50)
	_prev_draft_use_swap = armed_local_swap
	landlord_rent_mode = (core.phase == "RENT_COLLECTION")

	var m_seat := int(core.get_player(core.merchant_id).get("seat", 0))
	var m_layout: Dictionary = SEATS[m_seat]

	# Auto-update diegetic tabletop light-projection for live table state
	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			var mp := core.get_player(core.merchant_id)
			var mname := L10n.player_name(mp)
			set_table_projection(
				L10n.pick("%s 坐庄", "%s DEALS", [mname]),
				L10n.pick("设定报价", "SET PRICE") if _human_is_merchant else L10n.pick("秘窥定价中…", "PEEKING & PRICING…"),
				Color(0.988, 0.886, 0.608), m_seat
			)
		"BUYER_DECISION":
			var bp := core.get_player(core.current_buyer_id)
			var bname := L10n.player_name(bp)
			var b_seat_i := int(bp.get("seat", -1))
			set_table_projection(
				L10n.pick("%s 抉择", "%s'S CALL", [bname]),
				L10n.pick("报价 $%d", "ASK $%d", [int(core.asking_price)]),
				Color(0.988, 0.886, 0.608), b_seat_i
			)
		"BOX_REVEAL":
			var it := str(core.box.get("actual_item", "GOLD"))
			match it:
				"GOLD":
					set_table_projection(L10n.pick("纯金筹码", "SOLID GOLD"), "+$%d" % int(core.box.get("gold_value", 1000)), Color(0.988, 0.886, 0.608), -1)
				"BOMB":
					set_table_projection(L10n.pick("定时炸弹！", "TIME BOMB!"), L10n.pick("触发命运轮盘", "ROULETTE TIME"), Color(0.95, 0.28, 0.24), -1)
				"SNIPE":
					set_table_projection(L10n.pick("借刀杀人！", "HIRED GUN!"), L10n.pick("指定开枪目标", "PICK A TARGET"), Color(0.95, 0.28, 0.24), -1)
				_:
					set_table_projection(L10n.pick("劫富济贫", "ROBIN HOOD"), L10n.pick("筹码大洗牌", "CHIPS SWAPPED"), Color(0.28, 0.90, 0.56), -1)
		"SNIPE_TARGET":
			var tgt_seat := -1
			if snipe_highlight_id != "" and char_rigs.has(snipe_highlight_id):
				tgt_seat = int(char_rigs[snipe_highlight_id]["seat"])
			set_table_projection(L10n.pick("借刀杀人", "HIRED GUN"), L10n.pick("锁定目标", "LOCK TARGET"), Color(0.96, 0.26, 0.22), tgt_seat)
		"ROULETTE":
			var tp := core.get_player(core.roulette_target_id)
			set_table_projection(L10n.pick("命运轮盘", "ROULETTE"), L10n.pick("%s 举枪", "%s AIMS", [L10n.player_name(tp)]), Color(0.96, 0.26, 0.22), int(tp.get("seat", -1)))
		"RENT_COLLECTION":
			set_table_projection(L10n.pick("房东收租", "RENT NIGHT"), L10n.pick("第 %d 夜 · $%d", "NIGHT %d · $%d", [int(core.night), int(core.rent_amount)]), Color(0.988, 0.886, 0.608), -1)
			_proj_custom_yaw = atan2(0.58, -3.12)
		"GAME_OVER":
			var wp := core.get_player(core.winner_id)
			set_table_projection(L10n.pick("牌局终结", "GAME OVER"), L10n.pick("%s 胜出", "%s WINS", [L10n.player_name(wp)]), Color(0.988, 0.886, 0.608), int(wp.get("seat", -1)))
		_:
			set_table_projection("", "", Color(0.988, 0.886, 0.608), -1)

	# While a Roulette trigger-pull animation is playing out, keep the revolver & pose intact!
	if hold_roulette_visuals:
		return

	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(m_layout["box"], m_layout["rot_y"] + PI)
			# Locally cracked open ONLY for the human player; opponents always see a closed box!
			mystery_box.set_lid_mode("peek" if _human_is_merchant else "closed")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.14 if _human_is_merchant else 0.0)
			set_mood(core.merchant_id, "peek", 3.5)
			_focus_heads(m_layout["pos"], core.merchant_id)
			# Active merchant looks down at the box instead of self-targeting own origin!
			if char_rigs.has(core.merchant_id):
				var m_box: Vector3 = m_layout["box"]
				char_rigs[core.merchant_id]["look_target"] = Vector3(m_box.x, TABLE_Y + 0.16, m_box.z)

		"BUYER_DECISION":
			_detach_revolver_to_world()
			revolver.visible = false
			var b_seat := int(core.get_player(core.current_buyer_id).get("seat", 0))
			var b_layout: Dictionary = SEATS[b_seat]
			var human_knows: bool = _human_is_buyer and core.box.get("known_by", []).has("p0")
			mystery_box.slide_to(b_layout["box"], b_layout["rot_y"] + PI)
			# Locally cracked open ONLY when human used PEEK; other players always see a closed box!
			mystery_box.set_lid_mode("peek" if human_knows else "closed")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.14 if human_knows else 0.0)
			if not _human_is_buyer and char_rigs.has(core.current_buyer_id) and char_rigs[core.current_buyer_id]["mood"] == "idle":
				set_mood(core.current_buyer_id, "consider", 2.2)
			_focus_heads(b_layout["pos"], core.current_buyer_id)
			# Active buyer looks at the box (and alternates glances toward merchant in _tick_character!)
			if char_rigs.has(core.current_buyer_id):
				var b_box: Vector3 = b_layout["box"]
				char_rigs[core.current_buyer_id]["look_target"] = Vector3(b_box.x, TABLE_Y + 0.16, b_box.z)

		"BOX_REVEAL":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.02), 0.0)
			mystery_box.set_lid_mode("open")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.0)
			_focus_heads(Vector3(0.0, TABLE_Y + 0.2, 0.0))
			if prev_phase != "BOX_REVEAL":
				var rev_item := str(core.box.get("actual_item", "GOLD"))
				if mystery_box.has_method("trigger_reveal_pop"):
					mystery_box.call("trigger_reveal_pop", rev_item)
				if rev_item == "BOMB":
					trigger_visual_hitstop(0.055)
					trigger_table_jolt(0.85)
					_impulse_lamp_sway(0.34, 0.16)
					add_camera_trauma(0.58, 0.032, -0.024)
					spawn_table_dust_puff(Vector3(0.0, TABLE_Y + 0.02, -0.02), 1.15)
				_trigger_reveal_reactions(core)

		"SNIPE_TARGET":
			_detach_revolver_to_world()
			mystery_box.slide_to(Vector3(-0.42, TABLE_Y, -0.18), 0.45)
			mystery_box.set_lid_mode("closed")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.0)
			revolver.visible = true
			if revolver.has_method("set_table_rest"):
				revolver.call("set_table_rest", true)
				revolver.position = Vector3(0.0, TABLE_Y + 0.026, 0.20)
			else:
				revolver.position = Vector3(0.0, TABLE_Y + 0.045, 0.20)
			revolver.scale = Vector3(1.12, 1.12, 1.12)
			if core.snipe_shooter_id != "" and core.snipe_shooter_id != "p0":
				set_mood(core.snipe_shooter_id, "point", 3.0)
			_update_snipe_gaze()

		"ROULETTE":
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.04), 0.0)
			mystery_box.set_lid_mode("closed")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.0)
			var tid := core.roulette_target_id
			var t_seat := int(core.get_player(tid).get("seat", 0))
			var t_layout: Dictionary = SEATS[t_seat]
			revolver.visible = true
			if t_seat == 0:
				_attach_revolver_to_fp()
				_focus_heads(cam_base_pos, "p0")
			else:
				var newly_attached := (_revolver_attached_pid != tid)
				_attach_revolver_to_hand(tid)
				if newly_attached and char_rigs.has(tid):
					char_rigs[tid]["roulette_stage"] = "raise_mid"
				set_mood(tid, "roulette", 8.0)
				_focus_heads(t_layout["pos"], tid)
				# Shooter eyes their held revolver/table front instead of self-targeting own root!
				if char_rigs.has(tid):
					var t_rev: Vector3 = t_layout["revolver"]
					char_rigs[tid]["look_target"] = Vector3(t_rev.x, TABLE_Y + 0.34, t_rev.z)

		"RENT_COLLECTION":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, 0.0), 0.0)
			mystery_box.set_lid_mode("closed")
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.0)
			_focus_heads(Vector3(0.55, 1.85, -3.0))
			if prev_phase != "RENT_COLLECTION":
				for o in core.rent_outcomes:
					var oid: String = str(o["player_id"])
					if not bool(o["paid"]):
						set_mood(oid, "shock", 3.4)

		"GAME_OVER":
			_detach_revolver_to_world()
			revolver.visible = false
			if mystery_box.has_method("set_peek_tilt"):
				mystery_box.call("set_peek_tilt", 0.0)

func _trigger_reveal_reactions(core: GameCore) -> void:
	var item := str(core.box.get("actual_item", "GOLD"))
	var res: Dictionary = core.last_resolution
	var buyer_id := str(res.get("buyer_id", ""))
	var sold := (buyer_id != "")
	var victim_id := buyer_id if sold else core.merchant_id
	match item:
		"BOMB":
			# Victim explodes in MAX comedic shock; successful swindler gloats!
			if char_rigs.has(victim_id):
				set_mood(victim_id, "shock", 3.2)
			if sold and char_rigs.has(core.merchant_id):
				set_mood(core.merchant_id, "smug", 3.0)
			for pid in char_rigs.keys():
				if pid != victim_id and (not sold or pid != core.merchant_id):
					set_mood(pid, "shock" if char_rigs[pid]["cid"] == "clucky" else "smug", 2.4)
		"GOLD":
			if char_rigs.has(victim_id):
				set_mood(victim_id, "smug", 2.8)
			if sold and char_rigs.has(core.merchant_id):
				# Seller slightly annoyed or smug depending on price vs gold value
				var gval := int(core.box.get("gold_value", 1000))
				if int(core.asking_price) < gval - 250:
					set_mood(core.merchant_id, "shock", 2.2)
		"SNIPE":
			if char_rigs.has(victim_id):
				set_mood(victim_id, "point", 2.8)
			for pid in char_rigs.keys():
				if pid != victim_id:
					set_mood(pid, "shock", 2.4)
		"ROBIN_HOOD":
			for pid in char_rigs.keys():
				set_mood(pid, "shock", 2.5)

func _sync_table_cards(core: GameCore, draft_use_swap: bool) -> void:
	var human := core.get_player("p0")
	_last_seat0_alive = (not human.is_empty()) and bool(human.get("alive", false))
	_last_seat0_cards = (human.get("cheat_cards", []) as Array).duplicate() if _last_seat0_alive else []
	_last_seat0_already_peeked = core.box.get("known_by", []).has("p0")
	_last_seat0_draft_swap = draft_use_swap

	_last_opp_card_counts.clear()
	for p in core.players:
		var seat_i := int(p.get("seat", 0))
		if seat_i <= 0:
			continue
		if not bool(p.get("alive", false)):
			_last_opp_card_counts[seat_i] = 0
		else:
			var cnt := int(p.get("cheat_card_count", (p.get("cheat_cards", []) as Array).size()))
			_last_opp_card_counts[seat_i] = clampi(cnt, 0, 2)

	_rebuild_seat0_table_cards()
	_rebuild_opponent_table_cards()

func _rebuild_seat0_table_cards(landed_slot := -1) -> void:
	for ch in cards_root.get_children():
		ch.queue_free()
	table_cards.clear()

	if not _last_seat0_alive:
		return

	for i in range(_last_seat0_cards.size()):
		# Mask Seat 0 slot while its flying deal card is still in mid-air (eliminates double-card ghosting!)
		if _pending_deal_slots.has(i):
			continue
		var ctype: String = str(_last_seat0_cards[i])
		var node := Props3D.TableCardNode.new()
		node.setup(ctype, i)
		# Neatly fanned in front-right of player, 100% clear of mystery box, chips, ashtray, and whiskey glass (0.72, 0.62)
		var landing0 := _get_deal_seat_landing(0, i)
		node.base_pos = landing0["pos"]
		node.position = node.base_pos
		node.rotation.y = float(landing0["yaw"])
		node.usable = (
			(ctype == "PEEK" and _human_is_buyer and not _last_seat0_already_peeked)
			or (ctype == "SWAP" and (_human_is_merchant or _human_is_buyer))
		)
		node.armed = (ctype == "SWAP" and _human_is_merchant and _last_seat0_draft_swap)
		if i == landed_slot:
			node.trigger_deal_land()
			if node.has_method("trigger_land_settle"):
				node.call("trigger_land_settle")
		cards_root.add_child(node)
		table_cards.append(node)

func _rebuild_opponent_table_cards(landed_seat := -1, landed_slot := -1) -> void:
	for ch in opponent_cards_root.get_children():
		ch.queue_free()
	opponent_table_cards.clear()

	for seat_i in [1, 2, 3]:
		var cnt := clampi(int(_last_opp_card_counts.get(seat_i, 0)), 0, 2)
		var arr: Array = []
		for s_idx in range(cnt):
			if _pending_opp_deal_slots.has("%d:%d" % [seat_i, s_idx]):
				continue
			var landing := _get_deal_seat_landing(seat_i, s_idx)
			var node := Props3D.TableCardNode.new()
			node.setup("PEEK", s_idx)
			node.click_area.monitoring = false
			node.click_area.monitorable = false
			node.base_pos = landing["pos"]
			node.position = landing["pos"]
			node.rotation = Vector3(PI, float(landing["yaw"]), 0.0) # Face-down persistent opponent card on felt!
			node.usable = false
			node.armed = false
			if seat_i == landed_seat and s_idx == landed_slot:
				node.trigger_deal_land()
				if node.has_method("trigger_land_settle"):
					node.call("trigger_land_settle")
			opponent_cards_root.add_child(node)
			arr.append(node)
		opponent_table_cards[seat_i] = arr

func _focus_heads(world_pos: Vector3, exclude_pid := "") -> void:
	var target := Vector3(world_pos.x, maxf(1.22, world_pos.y), world_pos.z)
	for pid in char_rigs.keys():
		if pid == exclude_pid:
			continue
		var r: Dictionary = char_rigs[pid]
		var r_pos: Vector3 = (r["root"] as Node3D).global_position
		if Vector2(r_pos.x - world_pos.x, r_pos.z - world_pos.z).length() < 0.36:
			continue
		r["look_target"] = target

func set_snipe_highlight(pid: String) -> void:
	snipe_highlight_id = pid
	_prev_snipe_highlight_id = pid
	_update_snipe_gaze()

func _update_snipe_gaze() -> void:
	if _current_phase != "SNIPE_TARGET" and snipe_highlight_id == "":
		return
	var sniper_pid := _active_actor_id if _current_phase == "SNIPE_TARGET" else ""
	var sniper_pos := cam_base_pos
	if sniper_pid != "" and sniper_pid != "p0" and char_rigs.has(sniper_pid):
		sniper_pos = (char_rigs[sniper_pid]["root"] as Node3D).global_position + Vector3(0.0, 1.46, 0.0)
	var has_target := snipe_highlight_id != "" and char_rigs.has(snipe_highlight_id)
	var target_pos := Vector3(0.0, TABLE_Y + 0.16, 0.0)
	if has_target:
		target_pos = (char_rigs[snipe_highlight_id]["root"] as Node3D).global_position + Vector3(0.0, 1.44, 0.0)
	var barrel_pos := revolver.global_position if revolver.visible else Vector3(0.0, TABLE_Y + 0.08, 0.20)
	for pid in char_rigs.keys():
		var r: Dictionary = char_rigs[pid]
		if str(r["mood"]) == "dead":
			continue
		if pid == snipe_highlight_id:
			# Targeted victim stares terrified straight at the revolver barrel pointing at them!
			r["look_target"] = Vector3(barrel_pos.x, maxf(TABLE_Y + 0.06, barrel_pos.y), barrel_pos.z)
		elif pid == sniper_pid:
			# AI sniper locks eyes on highlighted victim (or table center)
			r["look_target"] = target_pos
		else:
			# Bystanders turn toward the highlighted victim (or toward sniper if none chosen yet)
			r["look_target"] = target_pos if has_target else sniper_pos

## Local visual hitstop (scales ONLY visual rig/prop dt by 0.08; NEVER modifies Engine.time_scale!)
func trigger_visual_hitstop(duration := 0.055) -> void:
	_hitstop_timer = maxf(_hitstop_timer, clampf(duration, 0.015, 0.12))

func _impulse_lamp_sway(imp_z: float, imp_x := 0.0) -> void:
	_lamp_sway_vel.y += imp_z
	_lamp_sway_vel.x += imp_x

func trigger_table_jolt(strength := 1.0) -> void:
	_table_jolt_amp = maxf(_table_jolt_amp, clampf(strength, 0.1, 1.5))
	_table_jolt_t = _table_jolt_dur

func add_camera_trauma(amount: float, pitch_kick := 0.0, roll_kick := 0.0) -> void:
	_cam_trauma = clampf(_cam_trauma + amount, 0.0, 1.0)
	_cam_trauma_vel_p += pitch_kick * 14.0
	_cam_trauma_vel_r += roll_kick * 14.0

func _tick_lamp_pendulum(dt: float) -> void:
	var h := minf(dt, 0.045)
	# Damped harmonic pendulum (omega = 3.2 rad/s, zeta = 0.18 -> lush ±6 deg chandelier swing!)
	var omega := 3.2
	var zeta := 0.18
	var acc := -omega * omega * _lamp_sway_angle - 2.0 * zeta * omega * _lamp_sway_vel
	_lamp_sway_vel += acc * h
	_lamp_sway_angle += _lamp_sway_vel * h
	_lamp_sway_angle.x = clampf(_lamp_sway_angle.x, -0.14, 0.14)
	_lamp_sway_angle.y = clampf(_lamp_sway_angle.y, -0.16, 0.16)
	lamp_pivot.rotation.z = sin(elapsed * 0.85) * 0.018 + _lamp_sway_angle.y
	lamp_pivot.rotation.x = cos(elapsed * 0.65) * 0.010 + _lamp_sway_angle.x

func _tick_table_jolt(dt: float) -> void:
	if _table_jolt_t <= 0.0:
		return
	_table_jolt_t = maxf(0.0, _table_jolt_t - dt)
	var u := 1.0 - (_table_jolt_t / maxf(0.01, _table_jolt_dur))
	var decay := exp(-u * 4.8) * _table_jolt_amp
	var finished := (_table_jolt_t <= 0.0)
	if finished:
		_table_jolt_amp = 0.0

	for pid in chip_stacks.keys():
		var cs: Node3D = chip_stacks[pid]
		if not is_instance_valid(cs):
			continue
		var s_i := _pid_to_seat(pid)
		var base_p: Vector3 = SEATS[s_i]["chips"]
		if finished:
			cs.position = base_p
		else:
			var hop := absf(sin((u * 2.4 + float(s_i) * 0.18) * PI)) * 0.0065 * decay
			cs.position = base_p + Vector3(0.0, hop, 0.0)

	for seat_i in seat_glasses.keys():
		var wg: Node3D = seat_glasses[seat_i]
		if not is_instance_valid(wg) or wg.get_parent() != self:
			continue
		var g_home: Vector3 = seat_glass_home.get(int(seat_i), SEATS[int(seat_i)]["glass"])
		if finished:
			wg.position = g_home
			wg.rotation = Vector3.ZERO
		else:
			var hop_g := absf(sin((u * 2.2 + float(seat_i) * 0.25) * PI)) * 0.0052 * decay
			var wob := sin((u * 3.8 + float(seat_i) * 0.4) * PI) * 0.036 * decay
			wg.position = g_home + Vector3(0.0, hop_g, 0.0)
			wg.rotation = Vector3(wob * 0.7, 0.0, wob)

func _tick_camera_trauma(dt: float) -> void:
	_cam_trauma = maxf(0.0, _cam_trauma - dt * 1.95)
	var sp_p := _spring_step(_cam_trauma_pitch, _cam_trauma_vel_p, 0.0, 12.0, 0.58, dt)
	_cam_trauma_pitch = sp_p.x
	_cam_trauma_vel_p = sp_p.y
	var sp_r := _spring_step(_cam_trauma_roll, _cam_trauma_vel_r, 0.0, 11.0, 0.55, dt)
	_cam_trauma_roll = sp_r.x
	_cam_trauma_vel_r = sp_r.y

func trigger_slam() -> void:
	screen_shake = maxf(screen_shake, 0.045)
	trigger_table_jolt(0.55)
	_impulse_lamp_sway(0.14 * (-1.0 if randf() < 0.5 else 1.0), 0.08)
	add_camera_trauma(0.32, -0.022, 0.012 * (-1.0 if randf() < 0.5 else 1.0))

func trigger_cock(state := true) -> void:
	revolver.cock_hammer(state)
	if state and revolver.has_method("trigger_hammer_cock"):
		revolver.call("trigger_hammer_cock")
	# Seamless fallback: if an AI holds the gun at raise_mid and cocks, promote smoothly to aim_temple
	if state and _revolver_attached_pid != "" and char_rigs.has(_revolver_attached_pid):
		var r: Dictionary = char_rigs[_revolver_attached_pid]
		if r["mood"] == "roulette" and r.get("roulette_stage", "") == "raise_mid":
			r["roulette_stage"] = "aim_temple"

func set_fp_roulette_stage(stage: String) -> void:
	if stage == "temple" and _fp_stage != "temple":
		_fp_arc_t = 0.0
	_fp_stage = stage
	_fp_stage_t = 0.0
	if stage == "cock":
		revolver.spin()
		revolver.cock_hammer(true)
		if revolver.has_method("trigger_hammer_cock"):
			revolver.call("trigger_hammer_cock")

func trigger_spin() -> void:
	revolver.spin()

func trigger_click() -> void:
	revolver.trigger_click()
	screen_shake = maxf(screen_shake, 0.042)
	add_camera_trauma(0.16, 0.012, -0.008)

func trigger_bang() -> void:
	revolver.trigger_bang()
	screen_shake = maxf(screen_shake, 0.26)
	trigger_visual_hitstop(0.055)
	trigger_table_jolt(1.0)
	_impulse_lamp_sway(0.42 * (-1.0 if randf() < 0.5 else 1.0), 0.22)
	add_camera_trauma(0.88, 0.068, -0.048 * (-1.0 if randf() < 0.5 else 1.0))

func trigger_fp_shot(live: bool) -> void:
	if live:
		_fp_stage = "fire_bang"
		_fp_stage_t = 0.0
		_fp_dead_t = 0.0
		_fp_dead_thud_done = false
		trigger_bang()
		_fp_recoil = 1.0
		_fp_head_roll = -0.34
		_fp_head_pitch = 0.22
		fp_death_smoke.restart()
		fp_death_smoke.emitting = true
	else:
		_fp_stage = "fire_click"
		_fp_stage_t = 0.0
		_fp_relief_exhale_t = 1.25
		trigger_click()
		trigger_blank_relief("p0")
		_fp_recoil = 0.45
		_fp_head_roll = -0.14
		_fp_head_pitch = 0.05

func trigger_ai_shot(pid: String, live: bool) -> void:
	if live:
		trigger_bang()
	else:
		trigger_click()
		trigger_blank_relief(pid)
	if char_rigs.has(pid):
		var r: Dictionary = char_rigs[pid]
		r["shot_kick"] = 1.0 if live else 0.52
		r["shot_flinch"] = 1.0 if not live else 0.0
		if live:
			r["shot_snap"] = 1.0
			r["dead_delay"] = 0.22
			r["dead_delay_dur"] = 0.22
			r["dead_t"] = 0.0
			r["dead_thud_done"] = false
			r["dead_side_sign"] = -1.0 if randf() < 0.5 else 1.0
			r["dead_gun_dropped"] = false
			r["dead_start_rw_skel"] = r.get("last_rw_skel", _get_seated_rest_wrist(r, "R"))
			r["dead_start_lw_skel"] = r.get("cur_wr_l_skel", _get_seated_rest_wrist(r, "L"))
			r["roulette_stage"] = "fire"
			r["mood"] = "dead"
		else:
			r["relief_t"] = 1.50
			r["roulette_stage"] = "relief"
			r["mood"] = "roulette"
			r["mood_timer"] = 1.75

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_title_mode:
			if spectator_mode:
				# Gentle free-look offset while spectating Overview or Seat POV
				var max_y := 0.45 if spectator_target_pid == "" else 0.72
				_spectator_yaw_offset = clampf(_spectator_yaw_offset - mm.relative.x * 0.0020 * _mouse_sensitivity, -max_y, max_y)
				_spectator_pitch_offset = clampf(_spectator_pitch_offset - mm.relative.y * 0.0016 * _mouse_sensitivity, -0.28, 0.24)
			else:
				# Pure buttery-smooth Liar's Bar FPS head-turn!
				look_yaw = clampf(look_yaw - mm.relative.x * 0.0024 * _mouse_sensitivity, -1.22, 1.22)
				look_pitch = clampf(look_pitch - mm.relative.y * 0.0020 * _mouse_sensitivity, -0.68, 0.42)
		elif is_title_mode:
			var vp := get_viewport().get_visible_rect().size
			if vp.x > 1.0 and vp.y > 1.0:
				var nx := (mm.position.x / vp.x) * 2.0 - 1.0
				var ny := (mm.position.y / vp.y) * 2.0 - 1.0
				look_yaw = -nx * 0.12
				look_pitch = -0.14 - ny * 0.07

func _process(dt: float) -> void:
	elapsed += dt
	_tick_prewarm_particles()

	# Local visual hitstop: scales ONLY visual rig/prop dt (NEVER Engine.time_scale!)
	var anim_dt := dt
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - dt)
		anim_dt = dt * 0.08

	# Damped overhead lamp pendulum sway & warm candle flicker
	_tick_lamp_pendulum(dt)
	_tick_table_jolt(dt)
	_tick_camera_trauma(dt)

	var base_lamp := 4.4
	match _stage_preset:
		StagePreset.AMBIENT:
			base_lamp = 3.65
		StagePreset.HOME_HERO:
			base_lamp = 1.05
		StagePreset.TABLE_WIDE:
			base_lamp = 3.35
		StagePreset.ROOM_STAGE:
			base_lamp = 1.15
		_:
			base_lamp = 2.4 if snipe_highlight_id != "" else 4.4
	main_lamp_light.light_energy = lerpf(main_lamp_light.light_energy, base_lamp + sin(elapsed * 4.8) * 0.08, dt * 4.0)

	# Pre-Match 3D Stage Presets: AMBIENT (Login), HOME_HERO (Main Menu), TABLE_WIDE (Lobby Hub), ROOM_STAGE (4-Seat Waiting Stage)
	if _stage_preset != StagePreset.SEATED_FPS:
		snipe_spotlight.visible = false
		table_proj_root.visible = false
		var stage_goal := _compute_stage_camera_goal(_stage_preset, true)
		var goal_pos: Vector3 = stage_goal["pos"]
		var goal_tgt: Vector3 = stage_goal["target"]
		var goal_fov: float = float(stage_goal["fov"]) + _transition_fov_bias
		var d_stage := (goal_tgt - goal_pos).normalized()
		var goal_yaw := atan2(-d_stage.x, -d_stage.z)
		var goal_pitch := asin(clampf(d_stage.y, -0.95, 0.95))
		var ls := 1.0 - exp(-dt * 5.2)
		current_cam_pos = current_cam_pos.lerp(goal_pos, ls)
		current_yaw = lerp_angle(current_yaw, goal_yaw, ls)
		current_pitch = lerpf(current_pitch, goal_pitch, ls)
		current_fov = lerpf(current_fov, goal_fov, ls)
		_fp_head_roll = lerpf(_fp_head_roll, 0.0, ls)
		_fp_head_pitch = lerpf(_fp_head_pitch, 0.0, ls)
		_fp_head_yaw = lerpf(_fp_head_yaw, 0.0, ls)
		camera.position = current_cam_pos
		camera.rotation = Vector3(current_pitch, current_yaw, _fp_head_roll)
		camera.fov = current_fov
		if _stage_preset == StagePreset.HOME_HERO or _stage_preset == StagePreset.ROOM_STAGE:
			_tick_lineup_stage(dt)
		else:
			mystery_box.tick(dt, elapsed)
			revolver.tick(dt)
		_tick_landlord_owl(dt)
		return

	# Track local Seat 0 mic RMS & find loudest active speaker across table for subtle bystander glances
	var lv_spd := 18.0 if _local_voice_rms_target >= _local_voice_rms_cur else 9.0
	_local_voice_rms_cur = lerpf(_local_voice_rms_cur, _local_voice_rms_target, 1.0 - exp(-dt * lv_spd))
	var loudest_pid := ""
	var loudest_rms := 0.075
	if _local_voice_rms_cur > loudest_rms:
		loudest_rms = _local_voice_rms_cur
		loudest_pid = "p0"
	for vpid in char_rigs.keys():
		var vr: Dictionary = char_rigs[vpid]
		if str(vr["mood"]) == "dead":
			continue
		var v_val := float(vr.get("voice_rms_cur", 0.0))
		if v_val > loudest_rms:
			loudest_rms = v_val
			loudest_pid = str(vpid)
	_active_speaker_pid = loudest_pid

	# SNIPE_TARGET: Physically aim the 3D Revolver on the table + Crimson Overhead Spotlight + Live Gaze Tracking!
	if snipe_highlight_id != _prev_snipe_highlight_id:
		_prev_snipe_highlight_id = snipe_highlight_id
		_update_snipe_gaze()
	if snipe_highlight_id != "" and char_rigs.has(snipe_highlight_id):
		var target_pos: Vector3 = char_rigs[snipe_highlight_id]["root"].global_position + Vector3(0, 1.32, 0)
		snipe_spotlight.visible = true
		snipe_spotlight.position = snipe_spotlight.position.lerp(Vector3(target_pos.x * 0.65, 3.05, target_pos.z * 0.65), 1.0 - exp(-dt * 7.0))
		snipe_spotlight.look_at(target_pos, Vector3.UP)
		if revolver.visible and not _revolver_in_fp and _revolver_attached_pid == "":
			var dir_xz := Vector3(target_pos.x - revolver.position.x, 0.0, target_pos.z - revolver.position.z)
			if dir_xz.length_squared() > 0.01:
				var desired_yaw := atan2(dir_xz.x, dir_xz.z)
				revolver.rotation.y = lerp_angle(revolver.rotation.y, desired_yaw, 1.0 - exp(-dt * 11.0))
				revolver.rotation.x = lerpf(revolver.rotation.x, 0.0 if revolver.has_method("set_table_rest") else -0.06, 1.0 - exp(-dt * 8.0))
	else:
		snipe_spotlight.visible = false

	# Tick FP Social Emotes + Volumetric Smoke Wisps + Curling Smoke Rings + Spinning Gold Coins!
	_tick_fp_social(anim_dt)
	_tick_smoke_puffs(anim_dt)
	_tick_smoke_rings(anim_dt)
	_tick_coin_vfx(anim_dt)

	# Rotational camera trauma jitter (quadratic trauma falloff + damped pitch/roll kick!)
	var trauma_sq := _cam_trauma * _cam_trauma
	var trauma_jitter_p := sin(elapsed * 43.0) * 0.028 * trauma_sq + _cam_trauma_pitch
	var trauma_jitter_r := cos(elapsed * 37.0 + 1.1) * 0.034 * trauma_sq + _cam_trauma_roll

	if spectator_mode and not is_title_mode:
		# Smooth cinematic interpolation for Multiplayer Spectator Mode (Overview <-> Alive Seat POVs)
		var sgoal := _compute_spectator_camera_goal()
		var spec_smooth := 1.0 - exp(-dt * 5.6)
		var desired_spec_pos: Vector3 = sgoal["pos"]
		if screen_shake > 0.002:
			desired_spec_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * screen_shake * 0.65
			screen_shake *= exp(-dt * 10.0)
		current_cam_pos = current_cam_pos.lerp(desired_spec_pos, spec_smooth)
		current_yaw = lerp_angle(current_yaw, float(sgoal["yaw"]), spec_smooth)
		current_pitch = lerpf(current_pitch, float(sgoal["pitch"]), spec_smooth)
		_fp_head_roll = lerpf(_fp_head_roll, 0.0, spec_smooth)
		_fp_head_pitch = lerpf(_fp_head_pitch, 0.0, spec_smooth)
		_fp_head_yaw = lerpf(_fp_head_yaw, 0.0, spec_smooth)
		current_fov = lerpf(current_fov, float(sgoal["fov"]), 1.0 - exp(-dt * 4.5))
		camera.position = current_cam_pos
		camera.rotation = Vector3(current_pitch + trauma_jitter_p * 0.65, current_yaw, _fp_head_roll + trauma_jitter_r * 0.65)
		camera.fov = current_fov
	else:
		var target_yaw := (sin(elapsed * 0.20) * 0.10 + look_yaw) if is_title_mode else look_yaw
		var target_pitch := look_pitch
		var cam_smooth := 1.0 - exp(-dt * 11.0)
		current_yaw = lerp_angle(current_yaw, target_yaw, cam_smooth)
		current_pitch = lerpf(current_pitch, target_pitch, cam_smooth)

		# Subtle relief exhale camera nod after surviving a blank click
		var exhale_pitch := 0.0
		var exhale_drop := 0.0
		if _fp_relief_exhale_t > 0.0:
			_fp_relief_exhale_t = maxf(0.0, _fp_relief_exhale_t - dt)
			var ex_u := 1.0 - (_fp_relief_exhale_t / 1.25)
			if ex_u > 0.22:
				var nod_env := sin(clampf((ex_u - 0.22) / 0.78, 0.0, 1.0) * PI)
				exhale_pitch = -0.048 * nod_env
				exhale_drop = -0.016 * nod_env

		var breath_y := 0.0 if _human_dead else sin(elapsed * 0.28 * TAU) * 0.005
		var is_fp_dead := _human_dead or (_revolver_in_fp and _fp_stage == "fire_bang")
		var desired_roll := _fp_social_roll
		var desired_extra_pitch := _fp_social_pitch + exhale_pitch
		var desired_extra_yaw := 0.0 if is_fp_dead else _fp_social_yaw
		var desired_pos := cam_base_pos

		if is_fp_dead:
			# 3-phase first-person death collapse onto the green felt (TABLE_Y=0.90, z=1.06 inside TABLE_FELT_R=1.138):
			# Phase 1 (0.00-0.22s): sharp recoil jolt back/sideways
			# Phase 2 (0.22-0.78s): accelerating gravity drop forward & down onto the baize
			# Phase 3 (0.78s+): damped cheek-on-felt thud bounce + motionless tabletop POV
			_fp_dead_t = minf(1.25, _fp_dead_t + anim_dt)
			var fdt := _fp_dead_t
			var recoil_pos := cam_base_pos + Vector3(-0.045, 0.032, 0.055)
			var table_rest_pos := Vector3(-0.15, TABLE_Y + 0.095, 1.06)
			if fdt < 0.22:
				var p1 := clampf(fdt / 0.22, 0.0, 1.0)
				var kick_env := 1.0 - pow(1.0 - clampf(p1 / 0.45, 0.0, 1.0), 3.0)
				desired_pos = cam_base_pos.lerp(recoil_pos, kick_env)
				desired_roll = lerpf(0.0, -0.34, kick_env)
				desired_extra_pitch = lerpf(0.0, 0.22, kick_env)
				desired_extra_yaw = lerpf(0.0, 0.08, kick_env)
			else:
				var fall_u := clampf((fdt - 0.22) / 0.56, 0.0, 1.0)
				var fall_g := pow(fall_u, 2.30)
				var bounce_y := 0.0
				var bounce_r := 0.0
				if fdt >= 0.78:
					if not _fp_dead_thud_done:
						_fp_dead_thud_done = true
						screen_shake = maxf(screen_shake, 0.055)
						trigger_table_jolt(0.76)
						_impulse_lamp_sway(-0.24, 0.14)
						add_camera_trauma(0.36, -0.022, -0.018)
						spawn_table_dust_puff(Vector3(-0.15, TABLE_Y + 0.015, 1.02), 0.98)
					var bu := clampf((fdt - 0.78) / 0.24, 0.0, 1.0)
					bounce_y = sin(bu * PI) * pow(1.0 - bu, 1.5) * 0.026
					bounce_r = sin(bu * PI) * pow(1.0 - bu, 1.4) * 0.085
				desired_pos = recoil_pos.lerp(table_rest_pos, fall_g) + Vector3(0.0, bounce_y, 0.0)
				desired_roll = lerpf(-0.34, -0.92, fall_g) + bounce_r
				# Smoothly pull dead gaze level across the tabletop regardless of prior look_pitch/look_yaw
				var target_dead_pitch := -0.04
				var target_dead_yaw := 0.24
				desired_extra_pitch = lerpf(0.22, target_dead_pitch - current_pitch, fall_g)
				desired_extra_yaw = lerpf(0.08, target_dead_yaw - current_yaw, fall_g)

			_fp_cam_drop = desired_pos.y - cam_base_pos.y
			_fp_cam_side = desired_pos.x - cam_base_pos.x
			_fp_cam_fwd = desired_pos.z - cam_base_pos.z
			if screen_shake > 0.002:
				desired_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * screen_shake
				screen_shake *= exp(-dt * 10.0)
			current_cam_pos = current_cam_pos.lerp(desired_pos, 1.0 - exp(-dt * 16.0))
			camera.position = current_cam_pos
			_fp_head_roll = lerpf(_fp_head_roll, desired_roll, 1.0 - exp(-dt * 14.0))
			_fp_head_pitch = lerpf(_fp_head_pitch, desired_extra_pitch, 1.0 - exp(-dt * 14.0))
			_fp_head_yaw = lerpf(_fp_head_yaw, desired_extra_yaw, 1.0 - exp(-dt * 12.0))
			camera.rotation = Vector3(current_pitch + _fp_head_pitch + trauma_jitter_p, current_yaw + _fp_head_yaw, _fp_head_roll + trauma_jitter_r)
		else:
			_fp_dead_t = 0.0
			_fp_dead_thud_done = false
			var drop_spd := 7.5
			_fp_cam_drop = lerpf(_fp_cam_drop, exhale_drop, 1.0 - exp(-dt * drop_spd))
			_fp_cam_side = lerpf(_fp_cam_side, 0.0, 1.0 - exp(-dt * drop_spd))
			_fp_cam_fwd = lerpf(_fp_cam_fwd, _fp_social_fwd, 1.0 - exp(-dt * drop_spd))

			desired_pos = cam_base_pos + Vector3(_fp_cam_side, breath_y + _fp_cam_drop, _fp_cam_fwd)
			if screen_shake > 0.002:
				desired_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * screen_shake
				screen_shake *= exp(-dt * 10.0)

			current_cam_pos = current_cam_pos.lerp(desired_pos, cam_smooth)
			camera.position = current_cam_pos

			# Subtle dread head tilt during FP temple aim
			if _revolver_in_fp and _fp_stage == "temple":
				desired_roll = -0.085
				desired_extra_pitch = 0.03
			_fp_head_roll = lerpf(_fp_head_roll, desired_roll, 1.0 - exp(-dt * 7.2))
			_fp_head_pitch = lerpf(_fp_head_pitch, desired_extra_pitch, 1.0 - exp(-dt * 7.2))
			_fp_head_yaw = lerpf(_fp_head_yaw, desired_extra_yaw, 1.0 - exp(-dt * 9.0))
			camera.rotation = Vector3(current_pitch + _fp_head_pitch + trauma_jitter_p, current_yaw + _fp_head_yaw, _fp_head_roll + trauma_jitter_r)

		# Smooth dramatic FOV tighten: 46 ready -> 44 cock -> 40 temple -> 54 normal (smooth exhale release on blank click!)
		var target_fov := 54.0
		if _revolver_in_fp:
			match _fp_stage:
				"cock": target_fov = 44.0
				"temple": target_fov = 40.0
				"fire_bang": target_fov = 38.0
				"fire_click": target_fov = 53.5 if _fp_stage_t >= 0.42 else 46.0
				_: target_fov = 46.0
		elif _any_roulette or hold_roulette_visuals:
			target_fov = 45.0
		elif landlord_rent_mode:
			target_fov = 48.0
		current_fov = lerpf(current_fov, target_fov, 1.0 - exp(-dt * 5.0))
		camera.fov = current_fov

	# First-person Russian Roulette 4-stage ergonomic gangster choreography (Quaternion.slerp -> zero gimbal twist!):
	if _revolver_in_fp:
		_fp_stage_t += anim_dt
		_fp_recoil = lerpf(_fp_recoil, 0.0, 1.0 - exp(-anim_dt * 8.5))
		_fp_arc_t = minf(1.0, _fp_arc_t + anim_dt * 2.1)

		var stage_pose := _get_fp_gun_stage_pose(_fp_stage)
		var goal_pos: Vector3 = stage_pose["pos"]
		var goal_rot: Vector3 = stage_pose["rot"]
		var move_speed: float = float(stage_pose["speed"])
		var tremor_amp: float = float(stage_pose["tremor"])
		var hb_scale: float = float(stage_pose["hb"])

		if _fp_stage == "temple":
			var arc_lift := sin(_fp_arc_t * PI) * 0.036
			var arc_out := sin(_fp_arc_t * PI) * 0.024
			goal_pos += Vector3(arc_out, arc_lift, 0.0)
		elif _fp_stage == "fire_click":
			if _fp_stage_t < 0.38:
				goal_pos += Vector3(0.025, 0.038, -0.020) * _fp_recoil
				goal_rot += Vector3(0.32 * _fp_recoil, -0.14 * _fp_recoil, -0.12 * _fp_recoil)
				move_speed = 18.0
			else:
				# Smoothly lower FP revolver completely out of viewport frame before detach (zero abrupt pop-out!)
				goal_pos = Vector3(0.34, -0.54, -0.46)
				goal_rot = Vector3(0.28, -2.55, 0.28)
				move_speed = 4.6
				tremor_amp = 0.0
				hb_scale = 0.0
		elif _fp_stage == "fire_bang":
			if _fp_stage_t < 0.35:
				goal_pos += Vector3(0.055, 0.072, -0.048) * _fp_recoil
				goal_rot += Vector3(0.64 * _fp_recoil, -0.26 * _fp_recoil, 0.16 * _fp_recoil)
				move_speed = 17.0
			else:
				goal_pos = Vector3(0.38, -0.46, -0.48)
				goal_rot = Vector3(0.45, -1.35, 0.35)
				move_speed = 3.2

		# Calm grounded breathing + subtle suspenseful hand tension during temple aim ONLY
		var fp_breath := Vector3(cos(elapsed * 0.26 * TAU) * 0.0016, sin(elapsed * 0.28 * TAU) * 0.0032, 0.0) * hb_scale
		var hb_phase := fmod(elapsed * 1.05, 1.0)
		var hb_pulse := exp(-pow((hb_phase - 0.12) / 0.07, 2.0)) + 0.55 * exp(-pow((hb_phase - 0.28) / 0.07, 2.0))
		var hb_sway := Vector3(0.0008, -0.0015, 0.0) * hb_pulse * hb_scale
		var tremor := Vector3(sin(elapsed * 7.8), cos(elapsed * 9.2), 0.0) * tremor_amp
		var fp_s := 1.0 - exp(-anim_dt * move_speed)
		_fp_pos_cur = _fp_pos_cur.lerp(goal_pos + fp_breath + hb_sway + tremor, fp_s)
		var goal_q := Quaternion.from_euler(goal_rot)
		_fp_rot_q_cur = _fp_rot_q_cur.slerp(goal_q, fp_s).normalized()
		_fp_rot_cur = _fp_rot_q_cur.get_euler()
		fp_roulette_pivot.position = _fp_pos_cur
		fp_roulette_pivot.basis = Basis(_fp_rot_q_cur)
	else:
		_fp_recoil = 0.0
		_fp_stage = "ready"
		_fp_stage_t = 0.0
		_fp_arc_t = 1.0

	# Diegetic tabletop light-projection animation & active seat pointer tracking
	_tick_table_projection(dt)

	# Transient 3D card flick & dealing VFX updates
	_tick_card_flick_vfx(anim_dt)
	_tick_card_deal_vfx(anim_dt)

	# Minimalist opponent nameplate visibility: hidden at rest, shown ONLY on active actor, Snipe target, or TAB!
	var show_all_tags := Input.is_key_pressed(KEY_TAB)
	for pid in nameplates_3d.keys():
		var tag: Label3D = nameplates_3d[pid]
		tag.visible = (not is_title_mode) and (show_all_tags or pid == _active_actor_id or pid == snipe_highlight_id)

	if mystery_box.visible:
		mystery_box.tick(anim_dt, elapsed)
	if revolver.visible:
		revolver.tick(anim_dt)
	for tc in table_cards:
		if is_instance_valid(tc):
			tc.tick(anim_dt)

	# Landlord Owl dramatic 180-degree owl head-first swivel + menacing bar-counter lean & stern glare on Rent Night!
	_tick_landlord_owl(anim_dt)

	# Global Table Choreography Coordinator: at most ONE idle actor performs a calm deliberate beat at a time!
	_tick_table_choreography(anim_dt)

	for pid in char_rigs.keys():
		_tick_character(pid, char_rigs[pid], anim_dt)

func _get_fp_gun_stage_pose(stage: String) -> Dictionary:
	match stage:
		"ready":
			# Natural ergonomic lower-right foreground entry: canted diagonal wrist pointing forward-left (NOT horizontal across screen!)
			return {
				"pos": Vector3(0.24, -0.20, -0.48),
				"rot": Vector3(0.14, -2.58, 0.22),
				"speed": 6.2,
				"tremor": 0.0,
				"hb": 0.45,
			}
		"cock":
			# Crisp 3/4 canted inspect angle so spinning cylinder & thumb-cocking hammer gleam naturally!
			return {
				"pos": Vector3(0.18, -0.14, -0.44),
				"rot": Vector3(0.08, -2.18, 0.30),
				"speed": 8.5,
				"tremor": 0.0,
				"hb": 0.60,
			}
		"temple":
			# Frustum-verified at fov=40 (z=-0.50): ENTIRE revolver (barrel, cylinder, hammer) + gloved fist cleanly framed aiming toward right temple!
			return {
				"pos": Vector3(0.18, -0.11, -0.50),
				"rot": Vector3(0.06, -0.68, -0.14),
				"speed": 6.5,
				"tremor": 0.0020,
				"hb": 0.90,
			}
		"fire_click":
			return {
				"pos": Vector3(0.18, -0.11, -0.50),
				"rot": Vector3(0.06, -0.68, -0.14),
				"speed": 18.0,
				"tremor": 0.0010,
				"hb": 0.15,
			}
		"fire_bang":
			return {
				"pos": Vector3(0.20, -0.07, -0.48),
				"rot": Vector3(0.24, -0.74, 0.04),
				"speed": 17.0,
				"tremor": 0.0,
				"hb": 0.0,
			}
		_:
			return {
				"pos": Vector3(0.24, -0.20, -0.48),
				"rot": Vector3(0.14, -2.58, 0.22),
				"speed": 6.2,
				"tremor": 0.0,
				"hb": 0.45,
			}

func _tick_fp_social(dt: float) -> void:
	_fp_social_pitch = 0.0
	_fp_social_yaw = 0.0
	_fp_social_roll = 0.0
	_fp_social_fwd = 0.0
	if _fp_card_active:
		_fp_card_t += dt
		var cu := clampf(_fp_card_t / maxf(0.1, _fp_card_dur), 0.0, 1.0)
		var arc := sin(cu * PI)
		fp_card_pivot.position = Vector3(
			lerpf(0.24, 0.0, _ease_in_out_cubic(cu)),
			lerpf(-0.34, -0.10, cu) + arc * 0.08,
			lerpf(-0.42, -0.78, cu * cu)
		)
		fp_card_pivot.rotation = Vector3(-0.32 + cu * 0.95, 0.35 + cu * TAU * 1.25, -0.18 * (1.0 - cu))
		var sc := lerpf(1.0, 0.45, smoothstep(0.55, 1.0, cu))
		fp_card_pivot.scale = Vector3(sc, sc, sc)
		fp_card_light.light_energy = sin(cu * PI) * 1.15
		fp_card_light.visible = fp_card_light.light_energy > 0.005
		if cu >= 1.0:
			_fp_card_active = false
			fp_card_pivot.visible = false
			fp_card_light.light_energy = 0.0
			fp_card_light.visible = false
	if fp_cigar_node != null and fp_smoke_pivot.visible:
		fp_cigar_node.tick(dt, elapsed)

	if _fp_social_act == "":
		var fade_k := 1.0 - exp(-dt * 8.0)
		if fp_drink_light.visible:
			fp_drink_light.light_energy = lerpf(fp_drink_light.light_energy, 0.0, fade_k)
			if fp_drink_light.light_energy <= 0.005:
				fp_drink_light.light_energy = 0.0
				fp_drink_light.visible = false
		if fp_smoke_light.visible:
			fp_smoke_light.light_energy = lerpf(fp_smoke_light.light_energy, 0.0, fade_k)
			if fp_smoke_light.light_energy <= 0.005:
				fp_smoke_light.light_energy = 0.0
				fp_smoke_light.visible = false
		if fp_point_light.visible:
			fp_point_light.light_energy = lerpf(fp_point_light.light_energy, 0.0, fade_k)
			if fp_point_light.light_energy <= 0.005:
				fp_point_light.light_energy = 0.0
				fp_point_light.visible = false
		if fp_coin_light.visible:
			fp_coin_light.light_energy = lerpf(fp_coin_light.light_energy, 0.0, fade_k)
			if fp_coin_light.light_energy <= 0.005:
				fp_coin_light.light_energy = 0.0
				fp_coin_light.visible = false
		return

	_fp_social_t += dt
	var t := clampf(_fp_social_t, 0.0, _fp_social_dur)
	var u := clampf(t / maxf(0.1, _fp_social_dur), 0.0, 1.0)
	var lcid := local_char_id

	if _fp_social_act == "drink":
		fp_drink_pivot.visible = true
		fp_smoke_pivot.visible = false
		fp_point_pivot.visible = false
		fp_coin_pivot.visible = false
		fp_smoke_light.light_energy = 0.0
		fp_point_light.light_energy = 0.0
		fp_coin_light.light_energy = 0.0

		var p_low := Vector3(0.32, -0.44, -0.50)
		var r_low := Vector3(0.06, -0.14, 0.06)
		var g_pos := p_low
		var g_rot := r_low
		var amber_glow := 0.08
		var drink_spd := 15.0

		match lcid:
			"don-porky":
				# Boisterous forward toast -> huge gulping chin-up chug -> heavy table slam -> proud chest puff!
				var p_toast := Vector3(0.05, -0.06, -0.45)
				var r_toast := Vector3(-0.10, -0.04, 0.08)
				var p_sip := Vector3(0.014, -0.104, -0.174)
				var r_sip := Vector3(1.06, -0.02, 0.06)
				var p_slam := Vector3(0.24, -0.35, -0.47)
				var r_slam := Vector3(0.04, -0.12, -0.06)
				if t < 0.42:
					var s := _ease_out_back(t / 0.42, 1.25)
					g_pos = p_low.lerp(p_toast, clampf(s, 0.0, 1.10))
					g_rot = r_low.lerp(r_toast, clampf(t / 0.42, 0.0, 1.0))
					_fp_social_fwd = -0.062 * clampf(t / 0.42, 0.0, 1.0)
					_fp_social_roll = -0.042 * clampf(t / 0.42, 0.0, 1.0)
					amber_glow = lerpf(0.08, 0.34, clampf(t / 0.42, 0.0, 1.0))
				elif t < 0.86:
					var s := _ease_in_out_cubic((t - 0.42) / 0.44)
					var thrust := sin(s * PI)
					g_pos = p_toast + Vector3(-0.036 * thrust, 0.048 * thrust, -0.068 * thrust)
					g_rot = r_toast + Vector3(-0.15 * thrust, 0.05 * thrust, -0.07 * thrust)
					_fp_social_fwd = -0.062 - 0.038 * thrust
					_fp_social_pitch = 0.058 * thrust
					_fp_social_roll = -0.045
					amber_glow = 0.38
				elif t < 1.92:
					var sip_env := _trapezoid_beat(t - 0.86, 0.18, 0.68, 0.20)
					var gulp_bob := sin((t - 0.96) * 3.0 * TAU) * 0.55 * sip_env
					g_pos = p_toast.lerp(p_sip, sip_env) + Vector3(0.0, 0.011 * gulp_bob, 0.0)
					g_rot = r_toast.lerp(r_sip, sip_env) + Vector3(0.11 * gulp_bob, 0.0, 0.0)
					_fp_social_pitch = 0.235 * sip_env + 0.030 * gulp_bob
					_fp_social_roll = -0.048 * sip_env
					_fp_social_fwd = 0.042 * sip_env
					amber_glow = lerpf(0.30, 0.50, sip_env)
				elif t < 2.28:
					var s := pow(clampf((t - 1.92) / 0.36, 0.0, 1.0), 2.3)
					g_pos = p_toast.lerp(p_slam, s) + Vector3(0.02 * sin(s * PI), 0.065 * sin(s * PI), 0.0)
					g_rot = r_toast.lerp(r_slam, s)
					_fp_social_pitch = -0.082 * sin(s * PI)
					_fp_social_fwd = -0.056 * sin(s * PI)
					amber_glow = lerpf(0.28, 0.12, s)
					if t >= 2.18 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.048)
						trigger_table_jolt(0.58)
						_impulse_lamp_sway(0.13, 0.06)
						add_camera_trauma(0.28, -0.024, 0.012)
						var flat_fwd := Vector3(-camera.global_transform.basis.z.x, 0.0, -camera.global_transform.basis.z.z).normalized()
						var flat_right := Vector3(camera.global_transform.basis.x.x, 0.0, camera.global_transform.basis.x.z).normalized()
						spawn_table_dust_puff(Vector3(camera.global_position.x, TABLE_Y + 0.015, camera.global_position.z) + flat_fwd * 0.84 + flat_right * 0.28, 1.05)
				else:
					# Satisfied proud chest puff!
					var st := clampf((t - 2.28) / 0.92, 0.0, 1.0)
					var puff_env := _trapezoid_beat(st, 0.16, 0.46, 0.38)
					g_pos = p_slam.lerp(p_low, _ease_in_out_cubic(st))
					g_rot = r_slam.lerp(r_low, _ease_in_out_cubic(st))
					_fp_social_pitch = 0.102 * puff_env
					_fp_social_fwd = 0.055 * puff_env
					_fp_social_roll = sin(st * TAU) * 0.042 * puff_env
					amber_glow = lerpf(0.12, 0.0, st)
			"clucky":
				# Paranoid quick left-right darting glances -> rapid trembling micro-sips -> sudden comical shudder/head-shake!
				drink_spd = 22.0
				var p_hold := Vector3(0.15, -0.15, -0.36)
				var r_hold := Vector3(0.08, -0.10, 0.08)
				var p_sip := Vector3(0.024, -0.118, -0.186)
				var r_sip := Vector3(0.62, -0.04, 0.06)
				var p_drop := Vector3(0.26, -0.35, -0.46)
				var jitter := Vector3(sin(t * 36.0), cos(t * 42.0), 0.0) * 0.0085
				if t < 0.88:
					var s := _ease_in_out_cubic(clampf(t / 0.28, 0.0, 1.0))
					g_pos = p_low.lerp(p_hold, s) + jitter
					g_rot = r_low.lerp(r_hold, s) + Vector3(0.0, 0.0, sin(t * 30.0) * 0.06)
					# Snappy paranoid left-right darting glances!
					if t < 0.46:
						var gl := _trapezoid_beat(t - 0.10, 0.08, 0.18, 0.08)
						_fp_social_yaw = 0.20 * gl
						_fp_social_roll = 0.035 * gl
					else:
						var gr := _trapezoid_beat(t - 0.46, 0.08, 0.20, 0.10)
						_fp_social_yaw = -0.21 * gr
						_fp_social_roll = -0.035 * gr
					amber_glow = lerpf(0.08, 0.22, s)
				elif t < 1.94:
					# 3 rapid nervous trembling micro-sips!
					var sip_u := clampf((t - 0.88) / 1.06, 0.0, 1.0)
					var env := _trapezoid_beat(t - 0.88, 0.12, 0.80, 0.14)
					var micro := pow(maxf(0.0, sin(sip_u * 3.0 * TAU)), 1.4)
					g_pos = p_hold.lerp(p_sip, env * (0.68 + 0.32 * micro)) + jitter * 1.15
					g_rot = r_hold.lerp(r_sip, env * (0.42 + 0.58 * micro)) + Vector3(0.0, 0.0, sin(t * 34.0) * 0.08)
					_fp_social_pitch = (0.045 + 0.065 * micro) * env
					_fp_social_yaw = sin(t * 14.0) * 0.025 * env
					amber_glow = lerpf(0.22, 0.34, micro)
				elif t < 2.26:
					var s := _ease_in_out_cubic((t - 1.94) / 0.32)
					g_pos = p_sip.lerp(p_drop, s) + jitter * 0.7
					g_rot = r_sip.lerp(r_low, s)
					amber_glow = lerpf(0.24, 0.08, s)
					if t >= 2.18 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.016)
				else:
					# Sudden comical full-head booze shudder / rapid head-shake!
					var st := clampf((t - 2.26) / 0.94, 0.0, 1.0)
					var sh_env := _trapezoid_beat(st, 0.08, 0.50, 0.36)
					g_pos = p_drop.lerp(p_low, _ease_in_out_cubic(st))
					g_rot = r_low
					_fp_social_yaw = sin(st * 6.5 * TAU) * 0.145 * sh_env
					_fp_social_roll = cos(st * 6.5 * TAU) * 0.095 * sh_env
					_fp_social_pitch = -0.055 * sh_env
					if st >= 0.12 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.015)
					amber_glow = lerpf(0.08, 0.0, st)
			"madame-foxy":
				# Slow hypnotic circular glass swirl -> poised elevated cheers -> delicate slow sip with subtle head tilt!
				drink_spd = 11.0
				var p_swirl := Vector3(0.14, -0.15, -0.40)
				var r_swirl := Vector3(0.06, -0.08, 0.04)
				var p_cheers := Vector3(0.08, -0.09, -0.43)
				var r_cheers := Vector3(0.02, -0.04, -0.04)
				var p_sip := Vector3(0.020, -0.118, -0.195)
				var r_sip := Vector3(0.46, -0.02, -0.08)
				if t < 1.24:
					var raise_s := _ease_in_out_cubic(clampf(t / 0.36, 0.0, 1.0))
					var sw_env := _trapezoid_beat(t - 0.24, 0.16, 0.68, 0.16)
					var sw_ang := (t - 0.24) * 2.1 * TAU
					var sw_off := Vector3(cos(sw_ang) * 0.026, sin(sw_ang) * 0.014, sin(sw_ang) * 0.012) * sw_env
					g_pos = p_low.lerp(p_swirl, raise_s) + sw_off
					g_rot = r_low.lerp(r_swirl, raise_s) + Vector3(sin(sw_ang) * 0.05, 0.0, cos(sw_ang) * 0.11) * sw_env
					_fp_social_roll = -0.042 * raise_s + cos(sw_ang) * 0.012 * sw_env
					amber_glow = lerpf(0.08, 0.28, raise_s)
				elif t < 1.72:
					var s := _ease_in_out_cubic((t - 1.24) / 0.48)
					var c_env := sin(s * PI)
					g_pos = p_swirl.lerp(p_cheers, s) + Vector3(0.0, 0.012 * c_env, -0.015 * c_env)
					g_rot = r_swirl.lerp(r_cheers, s)
					_fp_social_pitch = 0.036 * c_env
					_fp_social_roll = lerpf(-0.042, -0.058, s)
					amber_glow = 0.32
				elif t < 2.54:
					# Delicate unhurried sip with aristocratic head tilt (NO loud gulp!)
					var sip_env := _trapezoid_beat(t - 1.72, 0.24, 0.34, 0.24)
					g_pos = p_cheers.lerp(p_sip, sip_env)
					g_rot = r_cheers.lerp(r_sip, sip_env)
					_fp_social_pitch = 0.068 * sip_env
					_fp_social_roll = -0.060 * (0.65 + 0.35 * sip_env)
					amber_glow = lerpf(0.30, 0.38, sip_env)
				else:
					# Quiet graceful set-down (ZERO table slam!)
					var s := _ease_in_out_cubic(clampf((t - 2.54) / 0.66, 0.0, 1.0))
					g_pos = p_cheers.lerp(p_low, s)
					g_rot = r_cheers.lerp(r_low, s)
					_fp_social_roll = -0.040 * (1.0 - s)
					amber_glow = lerpf(0.24, 0.0, s)
			_:
				# deadpan-shiba: Zero-enthusiasm utilitarian straight lift -> flat stoic single gulp -> tired heavy set-down & weary head drop!
				drink_spd = 10.5
				var p_util := Vector3(0.16, -0.18, -0.36)
				var r_util := Vector3(0.04, -0.08, 0.02)
				var p_sip := Vector3(0.022, -0.122, -0.192)
				var r_sip := Vector3(0.56, -0.02, 0.0)
				var p_set := Vector3(0.25, -0.34, -0.47)
				if t < 0.62:
					var s := _ease_in_out_cubic(t / 0.62)
					g_pos = p_low.lerp(p_util, s)
					g_rot = r_low.lerp(r_util, s)
					amber_glow = lerpf(0.06, 0.16, s)
				elif t < 1.82:
					var sip_env := _trapezoid_beat(t - 0.62, 0.24, 0.68, 0.28)
					g_pos = p_util.lerp(p_sip, sip_env)
					g_rot = r_util.lerp(r_sip, sip_env)
					# Flat stoic single gulp — minimal head tilt, zero roll!
					_fp_social_pitch = 0.040 * sip_env
					amber_glow = lerpf(0.16, 0.24, sip_env)
				elif t < 2.28:
					var s := _ease_in_out_cubic((t - 1.82) / 0.46)
					g_pos = p_util.lerp(p_set, s)
					g_rot = r_util.lerp(r_low, s)
					_fp_social_pitch = -0.024 * sin(s * PI)
					amber_glow = lerpf(0.16, 0.06, s)
					if t >= 2.20 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.014)
				else:
					# Deadpan weary head drop!
					var st := clampf((t - 2.28) / 0.92, 0.0, 1.0)
					var drop_env := _trapezoid_beat(st, 0.22, 0.44, 0.34)
					g_pos = p_set.lerp(p_low, _ease_in_out_cubic(st))
					g_rot = r_low
					_fp_social_pitch = -0.088 * drop_env
					_fp_social_fwd = -0.022 * drop_env
					amber_glow = lerpf(0.06, 0.0, st)

		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * drink_spd))
		_fp_drink_pos_cur = _fp_drink_pos_cur.lerp(g_pos, k)
		_fp_drink_rot_cur = _fp_drink_rot_cur.lerp(g_rot, k)
		fp_drink_pivot.position = _fp_drink_pos_cur
		fp_drink_pivot.rotation = _fp_drink_rot_cur
		fp_drink_light.light_energy = lerpf(fp_drink_light.light_energy, amber_glow * 1.55, 1.0 if dt < 0.002 else (1.0 - exp(-dt * 10.0)))

		if u >= 1.0:
			_cancel_fp_social()
			_restore_seat_glass(0)

	elif _fp_social_act == "smoke":
		fp_smoke_pivot.visible = true
		fp_drink_pivot.visible = false
		fp_point_pivot.visible = false
		fp_coin_pivot.visible = false
		fp_drink_light.light_energy = 0.0
		fp_point_light.light_energy = 0.0
		fp_coin_light.light_energy = 0.0

		var p_low := Vector3(0.34, -0.44, -0.48)
		var r_low := Vector3(0.10, -0.18, 0.08)
		var p_drag := Vector3(0.054, -0.112, -0.186)
		var r_drag := Vector3(-0.16, 0.12, -0.44)
		var p_corner := Vector3(0.18, -0.14, -0.35)
		var r_corner := Vector3(0.06, -0.10, -0.06)

		var g_pos := p_low
		var g_rot := r_low
		var ember_flare := 0.18
		var glove_glow := 0.08
		var smoke_spd := 12.0

		match lcid:
			"don-porky":
				# Big greedy mob-boss inhale (bright ember flare) -> dramatic lean-back belly tilt -> blows 2 BIG bold smoke rings proudly!
				var p_boss_corner := Vector3(0.24, -0.12, -0.34)
				var r_boss_corner := Vector3(0.10, -0.22, -0.14)
				if t < 0.50:
					var s := _ease_in_out_cubic(t / 0.50)
					g_pos = p_low.lerp(p_drag, s) + Vector3(-0.014 * sin(s * PI), 0.028 * sin(s * PI), 0.0)
					g_rot = r_low.lerp(r_drag, s)
					ember_flare = lerpf(0.22, 0.65, s)
					glove_glow = lerpf(0.10, 0.42, s)
				elif t < 1.48:
					var drag_env := _trapezoid_beat(t - 0.50, 0.14, 0.70, 0.14)
					g_pos = p_drag + Vector3(-0.006 * drag_env, 0.005 * drag_env, 0.014 * drag_env)
					g_rot = r_drag + Vector3(-0.03 * drag_env, 0.04 * drag_env, 0.0)
					_fp_social_pitch = -0.048 * drag_env
					_fp_social_fwd = 0.024 * drag_env
					ember_flare = lerpf(0.65, 1.0, drag_env)
					glove_glow = lerpf(0.42, 1.0, drag_env)
				elif t < 1.96:
					var s := _ease_in_out_cubic((t - 1.48) / 0.48)
					g_pos = p_drag.lerp(p_boss_corner, s) + Vector3(0.036 * sin(s * PI), -0.008 * sin(s * PI), 0.0)
					g_rot = r_drag.lerp(r_boss_corner, s)
					_fp_social_pitch = lerpf(-0.03, 0.205, s)
					_fp_social_roll = -0.078 * s
					_fp_social_fwd = 0.056 * s
					ember_flare = lerpf(0.96, 0.48, s)
					glove_glow = lerpf(0.78, 0.30, s)
				elif t < 3.28:
					var ex_u := clampf((t - 1.96) / 1.32, 0.0, 1.0)
					var ex_env := 1.0 - _smoothstep(0.66, 1.0, ex_u)
					var puff_pulse := exp(-pow((t - 2.08) / 0.09, 2.0)) + exp(-pow((t - 2.62) / 0.09, 2.0))
					g_pos = p_boss_corner + Vector3(0.015 * ex_env, -0.006 * ex_env, 0.0)
					g_rot = r_boss_corner + Vector3(0.02 * ex_env, -0.08 * ex_env, -0.06 * ex_env)
					_fp_social_pitch = 0.205 * ex_env + 0.026 * puff_pulse
					_fp_social_roll = -0.078 * ex_env
					_fp_social_fwd = 0.056 * ex_env - 0.014 * puff_pulse
					ember_flare = lerpf(0.48, 0.26, ex_u)
					glove_glow = lerpf(0.30, 0.16, ex_u)
					if t >= 2.02 and not _fp_smoke_puff1:
						_fp_smoke_puff1 = true
						var fwd := -camera.global_transform.basis.z
						var mouth_w := camera.global_position + fwd * 0.36 + Vector3(0.0, -0.060, 0.0)
						spawn_smoke_ring(mouth_w + fwd * 0.05, fwd + Vector3(0.0, 0.11, 0.0), true, 1.24)
						spawn_smoke_puff(mouth_w, fwd + Vector3(0.02, 0.12, 0.0), true)
					if t >= 2.56 and not _fp_smoke_puff2:
						_fp_smoke_puff2 = true
						var fwd2 := -camera.global_transform.basis.z
						var mouth_w2 := camera.global_position + fwd2 * 0.38 + Vector3(0.01, -0.052, 0.0)
						spawn_smoke_ring(mouth_w2 + fwd2 * 0.05, fwd2 + Vector3(-0.02, 0.15, 0.0), true, 1.38)
				else:
					var ft := t - 3.28
					if ft < 0.30:
						var flick := sin((ft / 0.30) * PI)
						g_pos = p_boss_corner + Vector3(0.028 * flick, -0.048 * flick, 0.0)
						g_rot = r_boss_corner + Vector3(-0.38 * flick, 0.08 * flick, -0.26 * flick)
						if ft >= 0.12 and not _fp_smoke_ash_done:
							_fp_smoke_ash_done = true
							if fp_cigar_node != null:
								fp_cigar_node.trigger_ash_flick()
					else:
						var s := _ease_in_out_cubic(clampf((ft - 0.30) / 0.42, 0.0, 1.0))
						g_pos = p_boss_corner.lerp(p_low, s)
						g_rot = r_boss_corner.lerp(r_low, s)
					ember_flare = lerpf(0.26, 0.04, clampf(ft / 0.72, 0.0, 1.0))
					glove_glow = lerpf(0.16, 0.0, clampf(ft / 0.72, 0.0, 1.0))
			"clucky":
				# HUGE COMEDY BEAT: Clumsy hasty puff -> IMMEDIATELY CHOKES ON THE SMOKE!
				# Violent comedic coughing spasms, frantic head-shaking, and waving cigar hand wildly in front of face to fan smoke away!
				smoke_spd = 24.0
				var p_fan := Vector3(0.08, -0.10, -0.32)
				var r_fan := Vector3(0.18, 0.16, -0.22)
				if t < 0.40:
					var s := _ease_in_out_cubic(t / 0.40)
					g_pos = p_low.lerp(p_drag, s) + Vector3(sin(t * 28.0) * 0.008, 0.022 * sin(s * PI), 0.0)
					g_rot = r_low.lerp(r_drag, s)
					ember_flare = lerpf(0.22, 0.65, s)
					glove_glow = lerpf(0.10, 0.40, s)
				elif t < 1.04:
					# Clumsy hasty greedy puff!
					var puff_env := _trapezoid_beat(t - 0.40, 0.08, 0.42, 0.14)
					g_pos = p_drag + Vector3(sin(t * 32.0) * 0.007, 0.005 * puff_env, 0.012 * puff_env)
					g_rot = r_drag
					_fp_social_pitch = -0.028 * puff_env
					ember_flare = lerpf(0.60, 0.96, puff_env)
					glove_glow = lerpf(0.38, 0.78, puff_env)
				elif t < 3.46:
					# VIOLENT COMEDIC COUGHING SPASMS + WILD HAND FANNING!
					var ch_t := t - 1.04
					var ch_env := _trapezoid_beat(ch_t, 0.08, 2.02, 0.32)
					var cough1 := exp(-pow((t - 1.20) / 0.085, 2.0))
					var cough2 := exp(-pow((t - 1.66) / 0.085, 2.0))
					var cough3 := exp(-pow((t - 2.16) / 0.095, 2.0))
					var cough4 := exp(-pow((t - 2.68) / 0.105, 2.0))
					var cough := cough1 + cough2 + cough3 + cough4
					var wave := sin(ch_t * 4.8 * TAU) * ch_env
					g_pos = p_fan + Vector3(0.145 * wave, 0.032 * absf(wave) - 0.024 * cough, -0.035 * cough)
					g_rot = r_fan + Vector3(-0.24 * cough, 0.46 * wave, -0.58 * wave)
					_fp_social_pitch = -0.115 * cough - 0.024 * ch_env
					_fp_social_fwd = -0.068 * cough
					_fp_social_yaw = sin(ch_t * 3.8 * TAU) * 0.135 * ch_env
					_fp_social_roll = cos(ch_t * 3.8 * TAU) * 0.088 * ch_env
					ember_flare = lerpf(0.55, 0.22, clampf(ch_t / 2.42, 0.0, 1.0))
					glove_glow = 0.26 * ch_env
					if t >= 1.18 and not _fp_smoke_puff1:
						_fp_smoke_puff1 = true
						screen_shake = maxf(screen_shake, 0.024)
						var fwd := -camera.global_transform.basis.z
						var right := camera.global_transform.basis.x
						var mouth_w := camera.global_position + fwd * 0.34 + Vector3(0.0, -0.05, 0.0)
						spawn_smoke_puff(mouth_w, (fwd + right * 0.22 + Vector3(0.0, 0.06, 0.0)).normalized(), true)
					if t >= 1.66 and not _fp_smoke_puff2:
						_fp_smoke_puff2 = true
						screen_shake = maxf(screen_shake, 0.020)
						var fwd2 := -camera.global_transform.basis.z
						var right2 := camera.global_transform.basis.x
						var mouth_w2 := camera.global_position + fwd2 * 0.34 + Vector3(0.0, -0.06, 0.0)
						spawn_smoke_puff(mouth_w2, (fwd2 - right2 * 0.24 + Vector3(0.0, 0.10, 0.0)).normalized(), true)
				else:
					var s := _ease_in_out_cubic(clampf((t - 3.46) / 0.54, 0.0, 1.0))
					g_pos = p_fan.lerp(p_low, s)
					g_rot = r_fan.lerp(r_low, s)
					_fp_social_pitch = -0.032 * (1.0 - s)
					ember_flare = lerpf(0.22, 0.04, s)
					glove_glow = lerpf(0.14, 0.0, s)
			"madame-foxy":
				# Graceful poised lift -> slow refined drag -> seductive 3/4 side head-turn exhaling 1 smooth deliberate smoke ring sideways!
				smoke_spd = 10.0
				var p_poise := Vector3(0.17, -0.12, -0.34)
				var r_poise := Vector3(0.14, -0.16, -0.16)
				if t < 0.62:
					var s := _ease_in_out_cubic(t / 0.62)
					g_pos = p_low.lerp(p_drag, s) + Vector3(-0.008 * sin(s * PI), 0.020 * sin(s * PI), 0.0)
					g_rot = r_low.lerp(r_drag, s)
					_fp_social_roll = -0.032 * s
					ember_flare = lerpf(0.18, 0.48, s)
					glove_glow = lerpf(0.08, 0.26, s)
				elif t < 1.52:
					var drag_env := _trapezoid_beat(t - 0.62, 0.18, 0.56, 0.16)
					g_pos = p_drag + Vector3(-0.003 * drag_env, 0.003 * drag_env, 0.008 * drag_env)
					g_rot = r_drag
					_fp_social_pitch = -0.018 * drag_env
					_fp_social_roll = -0.036 - 0.016 * drag_env
					ember_flare = lerpf(0.48, 0.84, drag_env)
					glove_glow = lerpf(0.26, 0.58, drag_env)
				elif t < 3.30:
					# Seductive 3/4 side head-turn exhaling ONE smooth deliberate smoke ring sideways!
					var ex_t := t - 1.52
					var turn_env := _trapezoid_beat(ex_t, 0.42, 0.96, 0.40)
					var move_s := _ease_in_out_cubic(clampf(ex_t / 0.48, 0.0, 1.0))
					g_pos = p_drag.lerp(p_poise, move_s)
					g_rot = r_drag.lerp(r_poise, move_s)
					_fp_social_yaw = 0.175 * turn_env
					_fp_social_pitch = 0.082 * turn_env
					_fp_social_roll = -0.070 * turn_env
					ember_flare = lerpf(0.78, 0.26, clampf(ex_t / 1.78, 0.0, 1.0))
					glove_glow = lerpf(0.48, 0.16, clampf(ex_t / 1.78, 0.0, 1.0))
					if t >= 2.08 and not _fp_smoke_puff1:
						_fp_smoke_puff1 = true
						var fwd := -camera.global_transform.basis.z
						var right := camera.global_transform.basis.x
						var side_dir := (fwd * 0.84 - right * 0.54 + Vector3(0.0, 0.11, 0.0)).normalized()
						var mouth_w := camera.global_position + fwd * 0.36 - right * 0.05 + Vector3(0.0, -0.055, 0.0)
						spawn_smoke_ring(mouth_w + side_dir * 0.05, side_dir, true, 1.08)
						spawn_smoke_puff(mouth_w, side_dir, true)
				else:
					var ft := t - 3.30
					if ft < 0.28:
						var flick := sin((ft / 0.28) * PI)
						g_pos = p_poise + Vector3(0.012 * flick, -0.024 * flick, 0.0)
						g_rot = r_poise + Vector3(-0.22 * flick, 0.04 * flick, -0.14 * flick)
						if ft >= 0.12 and not _fp_smoke_ash_done:
							_fp_smoke_ash_done = true
							if fp_cigar_node != null:
								fp_cigar_node.trigger_ash_flick()
					else:
						var s := _ease_in_out_cubic(clampf((ft - 0.28) / 0.42, 0.0, 1.0))
						g_pos = p_poise.lerp(p_low, s)
						g_rot = r_poise.lerp(r_low, s)
					ember_flare = lerpf(0.24, 0.04, clampf(ft / 0.70, 0.0, 1.0))
					glove_glow = lerpf(0.14, 0.0, clampf(ft / 0.70, 0.0, 1.0))
			_:
				# deadpan-shiba: Tired deadpan drag -> flat straight-ahead unbothered exhale (single low drift puff) -> slow indifferent ash tap!
				smoke_spd = 9.5
				var p_flat := Vector3(0.20, -0.20, -0.38)
				var r_flat := Vector3(0.02, -0.10, 0.02)
				if t < 0.65:
					var s := _ease_in_out_cubic(t / 0.65)
					g_pos = p_low.lerp(p_drag, s)
					g_rot = r_low.lerp(r_drag, s)
					ember_flare = lerpf(0.16, 0.42, s)
					glove_glow = lerpf(0.06, 0.22, s)
				elif t < 1.56:
					var drag_env := _trapezoid_beat(t - 0.65, 0.20, 0.52, 0.19)
					g_pos = p_drag
					g_rot = r_drag
					_fp_social_pitch = -0.020 * drag_env
					ember_flare = lerpf(0.42, 0.72, drag_env)
					glove_glow = lerpf(0.22, 0.44, drag_env)
				elif t < 3.18:
					# Flat straight-ahead unbothered exhale (1 single low drift puff, ZERO head-back bliss, ZERO rings!)
					var ex_t := t - 1.56
					var move_s := _ease_in_out_cubic(clampf(ex_t / 0.52, 0.0, 1.0))
					var weary_env := _trapezoid_beat(ex_t, 0.30, 0.85, 0.47)
					g_pos = p_drag.lerp(p_flat, move_s)
					g_rot = r_drag.lerp(r_flat, move_s)
					_fp_social_pitch = -0.030 * weary_env
					ember_flare = lerpf(0.65, 0.20, clampf(ex_t / 1.62, 0.0, 1.0))
					glove_glow = lerpf(0.36, 0.10, clampf(ex_t / 1.62, 0.0, 1.0))
					if t >= 2.12 and not _fp_smoke_puff1:
						_fp_smoke_puff1 = true
						var fwd := -camera.global_transform.basis.z
						var mouth_w := camera.global_position + fwd * 0.38 + Vector3(0.0, -0.075, 0.0)
						spawn_smoke_puff(mouth_w, (fwd + Vector3(0.0, 0.01, 0.0)).normalized(), true)
				else:
					# Slow indifferent ash tap -> flat lower
					var ft := t - 3.18
					if ft < 0.42:
						var tap := sin((ft / 0.42) * PI)
						g_pos = p_flat + Vector3(0.0, -0.022 * tap, 0.0)
						g_rot = r_flat + Vector3(-0.18 * tap, 0.0, -0.08 * tap)
						if ft >= 0.18 and not _fp_smoke_ash_done:
							_fp_smoke_ash_done = true
							if fp_cigar_node != null:
								fp_cigar_node.trigger_ash_flick()
					else:
						var s := _ease_in_out_cubic(clampf((ft - 0.42) / 0.40, 0.0, 1.0))
						g_pos = p_flat.lerp(p_low, s)
						g_rot = r_flat.lerp(r_low, s)
					ember_flare = lerpf(0.20, 0.04, clampf(ft / 0.82, 0.0, 1.0))
					glove_glow = lerpf(0.10, 0.0, clampf(ft / 0.82, 0.0, 1.0))

		if fp_cigar_node != null:
			fp_cigar_node.set_inhale(ember_flare)

		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * smoke_spd))
		_fp_smoke_pos_cur = _fp_smoke_pos_cur.lerp(g_pos, k)
		_fp_smoke_rot_cur = _fp_smoke_rot_cur.lerp(g_rot, k)
		fp_smoke_pivot.position = _fp_smoke_pos_cur
		fp_smoke_pivot.rotation = _fp_smoke_rot_cur
		fp_smoke_light.light_energy = lerpf(fp_smoke_light.light_energy, glove_glow * 1.45, 1.0 if dt < 0.002 else (1.0 - exp(-dt * 10.0)))

		if u >= 1.0:
			_cancel_fp_social()

	elif _fp_social_act == "slam_point":
		fp_point_pivot.visible = true
		fp_coin_pivot.visible = false
		fp_drink_pivot.visible = false
		fp_smoke_pivot.visible = false
		fp_coin_light.light_energy = 0.0

		var aim_yaw := clampf(_fp_social_target_yaw * 0.42, -0.34, 0.34)
		var aim_x := -aim_yaw * 0.14
		var p_low := Vector3(0.30, -0.44, -0.46)
		var r_low := Vector3(0.14, -0.10, 0.04)
		var g_pos := p_low
		var g_rot := r_low
		var hand_glow := 0.20
		var pt_spd := 18.0
		var flat_fwd := Vector3(-camera.global_transform.basis.z.x, 0.0, -camera.global_transform.basis.z.z)
		if flat_fwd.length_squared() < 0.001:
			flat_fwd = Vector3(0.0, 0.0, -1.0)
		flat_fwd = flat_fwd.normalized()
		var flat_right := Vector3(camera.global_transform.basis.x.x, 0.0, camera.global_transform.basis.x.z).normalized()
		var dust_pos := Vector3(camera.global_position.x, TABLE_Y + 0.015, camera.global_position.z) + flat_fwd * 0.88 + flat_right * 0.24

		match lcid:
			"don-porky":
				# Heavy DOUBLE-BEAT fist slam onto table -> wide sweeping mafia boss finger point across the table!
				var p_raise := Vector3(0.22, -0.02, -0.42)
				var p_slam := Vector3(0.17, -0.245, -0.48)
				var p_point := Vector3(0.18 + aim_x, -0.095, -0.44)
				var r_raise := Vector3(0.28, -0.06, -0.14)
				var r_slam := Vector3(-0.62, -0.12, -0.36)
				var r_point := Vector3(0.14, 0.34 + aim_yaw, -0.28)
				if u < 0.12:
					var s := _ease_out_back(u / 0.12, 1.18)
					g_pos = p_low.lerp(p_raise, clampf(s, 0.0, 1.08))
					g_rot = r_low.lerp(r_raise, clampf(u / 0.12, 0.0, 1.0))
					_fp_social_pitch = 0.052 * clampf(u / 0.12, 0.0, 1.0)
					_fp_social_fwd = 0.025 * clampf(u / 0.12, 0.0, 1.0)
				elif u < 0.24:
					# SLAM BEAT #1!
					var sl := pow(clampf((u - 0.12) / 0.055, 0.0, 1.0), 2.2)
					var lift_back := clampf((u - 0.175) / 0.065, 0.0, 1.0)
					g_pos = p_raise.lerp(p_slam, sl).lerp(p_raise + Vector3(0.0, -0.05, 0.0), _ease_in_out_cubic(lift_back))
					g_rot = r_raise.lerp(r_slam, sl).lerp(r_raise, _ease_in_out_cubic(lift_back))
					_fp_social_pitch = -0.068 * sin(sl * PI * 0.65)
					_fp_social_fwd = -0.055 * sl
					if u >= 0.155 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.044)
						trigger_table_jolt(0.45)
						_impulse_lamp_sway(0.10, 0.05)
						add_camera_trauma(0.22, -0.018, 0.010)
						spawn_table_dust_puff(dust_pos, 1.05)
				elif u < 0.40:
					# SLAM BEAT #2 (HEAVIER)!
					var sl2 := pow(clampf((u - 0.24) / 0.065, 0.0, 1.0), 2.4)
					var settle := clampf((u - 0.305) / 0.095, 0.0, 1.0)
					g_pos = (p_raise + Vector3(0.0, -0.05, 0.0)).lerp(p_slam, sl2) + Vector3(0.0, sin(settle * PI) * 0.014, 0.0)
					g_rot = r_raise.lerp(r_slam, sl2)
					_fp_social_pitch = -0.088 * sl2 * (1.0 - settle * 0.5)
					_fp_social_fwd = -0.080 * sl2
					if u >= 0.285 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.056)
						trigger_table_jolt(0.62)
						_impulse_lamp_sway(-0.14, 0.08)
						add_camera_trauma(0.34, -0.026, -0.014)
						spawn_table_dust_puff(dust_pos, 1.35)
				elif u < 0.84:
					# Wide sweeping mafia boss finger point across the table!
					var sw_u := clampf((u - 0.40) / 0.44, 0.0, 1.0)
					var snap_s := _ease_out_back(clampf(sw_u * 4.0, 0.0, 1.0), 1.08)
					var sweep := sin(sw_u * PI * 1.35 - 0.55)
					g_pos = p_slam.lerp(p_point, clampf(snap_s, 0.0, 1.05)) + Vector3(-0.115 * sweep, 0.014 * cos(sw_u * PI), -0.042)
					g_rot = r_slam.lerp(r_point, clampf(sw_u * 4.5, 0.0, 1.0)) + Vector3(-0.04, 0.34 * sweep, -0.08 * sweep)
					_fp_social_fwd = -0.095
					_fp_social_yaw = 0.095 * sweep
					_fp_social_roll = -0.032 * sweep
					hand_glow = 0.28
				else:
					var s := _ease_in_out_cubic((u - 0.84) / 0.16)
					g_pos = p_point.lerp(p_low, s)
					g_rot = r_point.lerp(r_low, s)
					_fp_social_fwd = lerpf(-0.095, 0.0, s)
					hand_glow = lerpf(0.26, 0.0, s)
			"clucky":
				# Quick frantic rim-slap -> stretches forward like fighting rooster -> rapid 4-beat frantic jabbing finger pokes + panicked bobbing!
				pt_spd = 26.0
				var p_slam := Vector3(0.18, -0.22, -0.46)
				var p_point := Vector3(0.18 + aim_x, -0.095, -0.45)
				var r_slam := Vector3(-0.46, -0.08, -0.24)
				var r_point := Vector3(0.10, 0.34 + aim_yaw, -0.26)
				if u < 0.20:
					var sl := pow(clampf(u / 0.14, 0.0, 1.0), 1.8)
					g_pos = p_low.lerp(p_slam, sl)
					g_rot = r_low.lerp(r_slam, sl)
					_fp_social_fwd = -0.06 * sl
					_fp_social_pitch = -0.045 * sl
					if u >= 0.14 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.024)
						spawn_table_dust_puff(dust_pos, 0.72)
				elif u < 0.84:
					# 4 rapid frantic rooster jab pokes + comb/head bobbing!
					var jab := (
						exp(-pow((u - 0.30) / 0.028, 2.0))
						+ exp(-pow((u - 0.44) / 0.028, 2.0))
						+ exp(-pow((u - 0.58) / 0.028, 2.0))
						+ exp(-pow((u - 0.72) / 0.028, 2.0))
					)
					var snap_s := clampf((u - 0.20) / 0.08, 0.0, 1.0)
					g_pos = p_slam.lerp(p_point, snap_s) + Vector3(-0.032 * jab, -0.024 * jab + sin(u * 46.0) * 0.008, -0.072 * jab)
					g_rot = r_slam.lerp(r_point, snap_s) + Vector3(-0.14 * jab, 0.08 * jab, -0.08 * sin(u * 38.0))
					_fp_social_fwd = -0.105 - 0.032 * jab
					_fp_social_pitch = -0.048 * jab + sin(u * 26.0) * 0.018
					_fp_social_roll = sin(u * 22.0) * 0.036
					hand_glow = 0.24 + 0.10 * jab
				else:
					var s := _ease_in_out_cubic((u - 0.84) / 0.16)
					g_pos = p_point.lerp(p_low, s)
					g_rot = r_point.lerp(r_low, s)
					_fp_social_fwd = lerpf(-0.105, 0.0, s)
					hand_glow = lerpf(0.24, 0.0, s)
			"madame-foxy":
				# NO brute fist smash — crisp 2-tap delicate knuckle/finger rap on felt -> slow poised accusing finger extend with seductive tilt!
				pt_spd = 13.0
				var p_hover := Vector3(0.19, -0.195, -0.46)
				var p_point := Vector3(0.185 + aim_x, -0.102, -0.45)
				var r_hover := Vector3(-0.34, -0.06, -0.18)
				var r_point := Vector3(0.14, 0.36 + aim_yaw, -0.22)
				if u < 0.34:
					var rise_s := _ease_in_out_cubic(clampf(u / 0.11, 0.0, 1.0))
					var tap1 := exp(-pow((u - 0.16) / 0.026, 2.0))
					var tap2 := exp(-pow((u - 0.28) / 0.026, 2.0))
					var tap := tap1 + tap2
					g_pos = p_low.lerp(p_hover, rise_s) + Vector3(0.0, -0.038 * tap, -0.010 * tap)
					g_rot = r_low.lerp(r_hover, rise_s) + Vector3(-0.22 * tap, 0.0, 0.0)
					_fp_social_roll = -0.042 * rise_s
					_fp_social_pitch = -0.014 * tap
					if u >= 0.155 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.008)
						spawn_table_dust_puff(dust_pos, 0.38)
					if u >= 0.275 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.008)
				elif u < 0.84:
					# Slow silky poised finger extend with seductive head tilt!
					var ext_s := _ease_in_out_cubic(clampf((u - 0.34) / 0.22, 0.0, 1.0))
					var press := exp(-pow((u - 0.64) / 0.08, 2.0))
					g_pos = p_hover.lerp(p_point, ext_s) + Vector3(-0.012 * press, 0.006 * ext_s, -0.025 * press)
					g_rot = r_hover.lerp(r_point, ext_s) + Vector3(-0.04 * press, 0.04 * press, -0.05)
					_fp_social_roll = lerpf(-0.042, -0.072, ext_s)
					_fp_social_pitch = 0.022 * ext_s
					_fp_social_fwd = -0.045 * ext_s
					hand_glow = 0.24
				else:
					var s := _ease_in_out_cubic((u - 0.84) / 0.16)
					g_pos = p_point.lerp(p_low, s)
					g_rot = r_point.lerp(r_low, s)
					_fp_social_roll = -0.072 * (1.0 - s)
					_fp_social_fwd = lerpf(-0.045, 0.0, s)
					hand_glow = lerpf(0.24, 0.0, s)
			_:
				# deadpan-shiba: Single heavy decisive detective palm/fist plant -> rock-steady MOTIONLESS accusing point (pure ice-cold intimidation!)
				pt_spd = 15.0
				var p_raise := Vector3(0.20, -0.10, -0.44)
				var p_plant := Vector3(0.18, -0.24, -0.48)
				var p_point := Vector3(0.19 + aim_x, -0.112, -0.45)
				var r_raise := Vector3(0.16, -0.08, -0.10)
				var r_plant := Vector3(-0.56, -0.10, -0.32)
				var r_point := Vector3(0.10, 0.34 + aim_yaw, -0.28)
				if u < 0.16:
					var s := _ease_in_out_cubic(u / 0.16)
					g_pos = p_low.lerp(p_raise, s)
					g_rot = r_low.lerp(r_raise, s)
				elif u < 0.34:
					var sl := pow(clampf((u - 0.16) / 0.075, 0.0, 1.0), 2.3)
					g_pos = p_raise.lerp(p_plant, sl)
					g_rot = r_raise.lerp(r_plant, sl)
					_fp_social_pitch = -0.052 * sl
					_fp_social_fwd = -0.055 * sl
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.042)
						trigger_table_jolt(0.48)
						_impulse_lamp_sway(0.10, 0.05)
						add_camera_trauma(0.22, -0.018, 0.0)
						spawn_table_dust_puff(dust_pos, 1.05)
				elif u < 0.84:
					# 100% rock-steady motionless ice-cold detective point (ZERO jabs, ZERO camera jitter!)
					var s := _ease_in_out_cubic(clampf((u - 0.34) / 0.14, 0.0, 1.0))
					g_pos = p_plant.lerp(p_point, s)
					g_rot = r_plant.lerp(r_point, s)
					_fp_social_fwd = lerpf(-0.055, -0.072, s)
					_fp_social_pitch = lerpf(-0.052, 0.0, s)
					hand_glow = 0.20
				else:
					var s := _ease_in_out_cubic((u - 0.84) / 0.16)
					g_pos = p_point.lerp(p_low, s)
					g_rot = r_point.lerp(r_low, s)
					_fp_social_fwd = lerpf(-0.072, 0.0, s)
					hand_glow = lerpf(0.20, 0.0, s)

		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * pt_spd))
		_fp_point_pos_cur = _fp_point_pos_cur.lerp(g_pos, k)
		_fp_point_rot_cur = _fp_point_rot_cur.lerp(g_rot, k)
		fp_point_pivot.position = _fp_point_pos_cur
		fp_point_pivot.rotation = _fp_point_rot_cur
		fp_point_light.light_energy = lerpf(fp_point_light.light_energy, hand_glow * 1.55, 1.0 if dt < 0.002 else (1.0 - exp(-dt * 12.0)))

		if u >= 1.0:
			_cancel_fp_social()

	elif _fp_social_act == "laugh":
		fp_point_pivot.visible = true
		fp_coin_pivot.visible = false
		fp_drink_pivot.visible = false
		fp_smoke_pivot.visible = false
		fp_coin_light.light_energy = 0.0

		var p_low := Vector3(0.30, -0.44, -0.46)
		var r_low := Vector3(0.10, -0.14, 0.04)
		var g_pos := p_low
		var g_rot := r_low
		var hand_glow := 0.20
		var laugh_spd := 16.0
		var flat_fwd := Vector3(-camera.global_transform.basis.z.x, 0.0, -camera.global_transform.basis.z.z).normalized()
		var flat_right := Vector3(camera.global_transform.basis.x.x, 0.0, camera.global_transform.basis.x.z).normalized()
		var slap_dust := Vector3(camera.global_position.x, TABLE_Y + 0.015, camera.global_position.z) + flat_fwd * 0.90 + flat_right * 0.26

		match lcid:
			"don-porky":
				# Punchy anticipation inhale -> 4 booming rhythmic belly-heave guffaws + 3 hearty table slaps + cheeky shades-tip flourish!
				laugh_spd = 19.0
				var env := _trapezoid_beat(t, 0.16, 1.78, 0.61)
				var chuckles := pow(maxf(0.0, sin((t - 0.14) * 2.15 * TAU)), 1.2) * env
				var bounce_p := sin((t - 0.14) * 2.15 * TAU) * env
				var bounce_r := sin((t - 0.14) * 1.08 * TAU) * env
				if u < 0.11:
					var ant := _ease_in_out_cubic(u / 0.11)
					_fp_social_pitch = 0.075 * ant
					_fp_social_fwd = 0.035 * ant
				else:
					_fp_social_pitch = 0.185 * env + chuckles * 0.072
					_fp_social_roll = bounce_r * 0.068
					_fp_social_fwd = 0.065 * env - bounce_p * 0.022
				var p_boss := Vector3(0.18, -0.075, -0.44)
				var r_boss := Vector3(0.26, 0.28, -0.24)
				var p_shades := Vector3(0.12, -0.02, -0.34)
				var r_shades := Vector3(0.42, 0.44, -0.36)
				if u < 0.11:
					var s := _ease_out_back(u / 0.11, 1.15)
					g_pos = p_low.lerp(p_boss, clampf(s, 0.0, 1.08))
					g_rot = r_low.lerp(r_boss, clampf(u / 0.11, 0.0, 1.0))
				elif u < 0.64:
					var slap1 := exp(-pow((u - 0.22) / 0.038, 2.0))
					var slap2 := exp(-pow((u - 0.42) / 0.038, 2.0))
					var slap3 := exp(-pow((u - 0.58) / 0.036, 2.0))
					var slap := slap1 + slap2 + slap3
					g_pos = p_boss + Vector3(0.024 * chuckles, -0.150 * slap + 0.036 * chuckles, -0.042 * slap)
					g_rot = r_boss + Vector3(-0.68 * slap + 0.16 * chuckles, 0.0, -0.24 * slap)
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.030)
						trigger_table_jolt(0.36)
						_impulse_lamp_sway(0.08, 0.04)
						add_camera_trauma(0.16, -0.016, 0.012)
						spawn_table_dust_puff(slap_dust, 1.05)
					if u >= 0.415 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.032)
						trigger_table_jolt(0.38)
						add_camera_trauma(0.18, -0.018, -0.012)
						spawn_table_dust_puff(slap_dust, 1.15)
					if u >= 0.575 and not _fp_emote_ev3:
						_fp_emote_ev3 = true
						screen_shake = maxf(screen_shake, 0.024)
						trigger_table_jolt(0.28)
						add_camera_trauma(0.14, -0.012, 0.010)
				elif u < 0.84:
					# Cheeky boss shades-tip / proud belly-laugh flourish before settle!
					var fl_env := _trapezoid_beat(u - 0.64, 0.06, 0.08, 0.06)
					g_pos = p_boss.lerp(p_shades, fl_env) + Vector3(0.015 * chuckles, 0.022 * chuckles, 0.0)
					g_rot = r_boss.lerp(r_shades, fl_env)
					hand_glow = 0.28
				else:
					var s := _ease_in_out_cubic((u - 0.84) / 0.16)
					g_pos = p_boss.lerp(p_low, s)
					g_rot = r_boss.lerp(r_low, s)
					hand_glow = lerpf(0.26, 0.0, s)
			"clucky":
				# Anticipation crouch -> manic head-thrown-back crow-cackling with 4-5 wild camera laugh-bounces & frantic wing-flap/table slaps!
				laugh_spd = 28.0
				var env := _trapezoid_beat(t, 0.12, 1.90, 0.53)
				var cackle := sin((t - 0.10) * 3.85 * TAU) * env
				var crow_burst := pow(maxf(0.0, sin((t - 0.10) * 2.25 * TAU)), 1.3) * env
				if u < 0.09:
					var ant := _ease_in_out_cubic(u / 0.09)
					_fp_social_pitch = -0.075 * ant
					_fp_social_fwd = -0.035 * ant
				else:
					_fp_social_pitch = 0.115 * env + cackle * 0.112 + crow_burst * 0.045
					_fp_social_roll = cos((t - 0.10) * 3.85 * TAU) * 0.082 * env
					_fp_social_yaw = sin((t - 0.10) * 1.95 * TAU) * 0.068 * env
					_fp_social_fwd = -0.038 * cackle + 0.025 * crow_burst
				var p_tap := Vector3(0.16, -0.11, -0.44)
				var r_tap := Vector3(0.12, 0.26, -0.22)
				if u < 0.10:
					var s := _ease_in_out_cubic(u / 0.10)
					g_pos = p_low.lerp(p_tap, s)
					g_rot = r_low.lerp(r_tap, s)
				elif u < 0.85:
					var fast_flap := pow(maxf(0.0, sin((u - 0.10) * 5.6 * TAU)), 1.35)
					g_pos = p_tap + Vector3(sin(u * 42.0) * 0.032, -0.115 * fast_flap + 0.045 * (1.0 - fast_flap), -0.026 * fast_flap)
					g_rot = r_tap + Vector3(-0.52 * fast_flap + 0.18 * (1.0 - fast_flap), sin(u * 34.0) * 0.22, -0.26 * fast_flap)
					if u >= 0.20 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						screen_shake = maxf(screen_shake, 0.022)
						trigger_table_jolt(0.24)
						add_camera_trauma(0.14, 0.015, 0.014)
						spawn_table_dust_puff(slap_dust, 0.78)
					if u >= 0.48 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.022)
						trigger_table_jolt(0.22)
						add_camera_trauma(0.14, 0.016, -0.014)
						spawn_table_dust_puff(slap_dust, 0.72)
					if u >= 0.72 and not _fp_emote_ev3:
						_fp_emote_ev3 = true
						screen_shake = maxf(screen_shake, 0.016)
				else:
					# Breathless comedic hiccup-dip follow-through!
					var s := _ease_in_out_cubic((u - 0.85) / 0.15)
					g_pos = p_tap.lerp(p_low, s)
					g_rot = r_tap.lerp(r_low, s)
					_fp_social_pitch = -0.055 * sin(s * PI)
					hand_glow = lerpf(0.24, 0.0, s)
			"madame-foxy":
				# Poised anticipation -> gloved hand sweeps up to cover mouth/chin + 4 silky rippling smug chuckles with unmistakable camera bounce!
				laugh_spd = 14.0
				var env := _trapezoid_beat(t, 0.18, 1.72, 0.65)
				var ripple := pow(maxf(0.0, sin((t - 0.16) * 2.75 * TAU)), 1.25) * env
				var sway := cos((t - 0.16) * 1.38 * TAU) * env
				_fp_social_roll = -0.088 * env + sway * 0.036
				_fp_social_pitch = 0.068 * env + ripple * 0.048
				_fp_social_yaw = 0.058 * env
				_fp_social_fwd = 0.022 * env - ripple * 0.012
				var p_cheek := Vector3(0.085, -0.075, -0.32)
				var r_cheek := Vector3(0.36, 0.56, -0.48)
				if u < 0.17:
					var s := _ease_out_back(u / 0.17, 1.08)
					g_pos = p_low.lerp(p_cheek, clampf(s, 0.0, 1.05))
					g_rot = r_low.lerp(r_cheek, clampf(u / 0.17, 0.0, 1.0))
				elif u < 0.82:
					g_pos = p_cheek + Vector3(0.012 * sway, 0.022 * ripple, -0.008 * ripple)
					g_rot = r_cheek + Vector3(0.10 * ripple, 0.08 * sway, -0.08 * ripple)
					hand_glow = 0.26
				else:
					var s := _ease_in_out_cubic((u - 0.82) / 0.18)
					g_pos = p_cheek.lerp(p_low, s)
					g_rot = r_cheek.lerp(r_low, s)
					_fp_social_pitch = -0.024 * sin(s * PI)
					hand_glow = lerpf(0.24, 0.0, s)
			_:
				# deadpan-shiba: Dry anticipation smirk -> 3 sudden crisp rhythmic snort-chuckle nods + 1 decisive flat rim tap -> instant deadpan freeze!
				laugh_spd = 17.0
				var dry_env := _trapezoid_beat(u, 0.08, 0.44, 0.12)
				var snort1 := exp(-pow((u - 0.22) / 0.036, 2.0))
				var snort2 := exp(-pow((u - 0.36) / 0.036, 2.0))
				var snort3 := exp(-pow((u - 0.50) / 0.038, 2.0))
				var snorts := snort1 + snort2 * 1.15 + snort3 * 0.90
				_fp_social_pitch = 0.026 * dry_env - 0.056 * snorts
				_fp_social_roll = (0.038 * snort1 - 0.042 * snort2 + 0.030 * snort3)
				_fp_social_fwd = -0.022 * snorts
				var p_flat := Vector3(0.20, -0.18, -0.45)
				var r_flat := Vector3(-0.14, 0.10, -0.14)
				if u < 0.15:
					var s := _ease_in_out_cubic(u / 0.15)
					g_pos = p_low.lerp(p_flat, s)
					g_rot = r_low.lerp(r_flat, s)
				elif u < 0.58:
					# Sharp flat rim tap on the second snort beat + rhythmic micro-bounces on snort 1 & 3!
					var tap := exp(-pow((u - 0.36) / 0.034, 2.0))
					g_pos = p_flat + Vector3(0.0, -0.068 * tap + 0.018 * (snort1 + snort3), -0.014 * tap)
					g_rot = r_flat + Vector3(-0.34 * tap + 0.10 * snort1, 0.0, -0.08 * tap)
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						add_camera_trauma(0.09, -0.010, 0.008)
					if u >= 0.355 and not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.018)
						trigger_table_jolt(0.22)
						add_camera_trauma(0.14, -0.014, -0.008)
						spawn_table_dust_puff(slap_dust, 0.55)
				elif u < 0.70:
					var s := _ease_in_out_cubic((u - 0.58) / 0.12)
					g_pos = p_flat.lerp(p_low, s)
					g_rot = r_flat.lerp(r_low, s)
					hand_glow = lerpf(0.18, 0.0, s)
				else:
					# Comedic instant snap straight back to stone-faced stillness!
					g_pos = p_low
					g_rot = r_low
					hand_glow = 0.0

		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * laugh_spd))
		_fp_point_pos_cur = _fp_point_pos_cur.lerp(g_pos, k)
		_fp_point_rot_cur = _fp_point_rot_cur.lerp(g_rot, k)
		fp_point_pivot.position = _fp_point_pos_cur
		fp_point_pivot.rotation = _fp_point_rot_cur
		fp_point_light.light_energy = lerpf(fp_point_light.light_energy, hand_glow * 1.55, 1.0 if dt < 0.002 else (1.0 - exp(-dt * 12.0)))

		if u >= 1.0:
			_cancel_fp_social()

	elif _fp_social_act == "coin_flip":
		fp_coin_pivot.visible = true
		fp_point_pivot.visible = false
		fp_drink_pivot.visible = false
		fp_smoke_pivot.visible = false
		fp_point_light.light_energy = 0.0

		var p_low := Vector3(0.28, -0.44, -0.46)
		var r_low := Vector3(0.10, -0.14, 0.04)
		var g_pos := p_low
		var g_rot := r_low
		var coin_glow := 0.18
		var coin_spd := 18.0

		match lcid:
			"don-porky":
				# Flashy high boastful toss -> wide triumphant catch-and-flash palm!
				var p_ready := Vector3(0.16, -0.195, -0.48)
				var p_flick := Vector3(0.12, -0.075, -0.49)
				var p_wait := Vector3(0.15, -0.175, -0.48)
				var p_catch := Vector3(0.20, -0.225, -0.47)
				var p_show := Vector3(0.06, -0.115, -0.40)
				var r_ready := Vector3(0.04, -0.08, 0.04)
				var r_flick := Vector3(0.38, -0.04, 0.10)
				var r_wait := Vector3(0.02, -0.06, 0.08)
				var r_catch := Vector3(-0.22, -0.06, -0.04)
				var r_show := Vector3(0.28, 0.24, 0.22)
				if u < 0.20:
					var s := _ease_in_out_cubic(u / 0.20)
					var crouch := sin(s * PI)
					g_pos = p_low.lerp(p_ready, s) + Vector3(0.0, -0.028 * crouch, 0.014 * crouch)
					g_rot = r_low.lerp(r_ready, s) + Vector3(-0.14 * crouch, 0.0, 0.0)
					_fp_social_pitch = -0.025 * crouch
					if fp_held_coin != null:
						fp_held_coin.visible = true
				elif u < 0.27:
					var s := _ease_out_back((u - 0.20) / 0.07, 1.12)
					g_pos = p_ready.lerp(p_flick, clampf(s, 0.0, 1.08))
					g_rot = r_ready.lerp(r_flick, clampf((u - 0.20) / 0.07, 0.0, 1.0))
					_fp_social_pitch = 0.068 * clampf((u - 0.20) / 0.07, 0.0, 1.0)
					if u >= 0.22 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						_fp_coin_pos_cur = g_pos; _fp_coin_rot_cur = g_rot
						fp_coin_pivot.position = g_pos; fp_coin_pivot.rotation = g_rot
						if fp_held_coin != null:
							fp_held_coin.visible = false
						var toss_origin := fp_coin_mount.global_position if (fp_coin_mount != null and is_instance_valid(fp_coin_mount)) else (camera.global_position - camera.global_transform.basis.z * 0.48 + camera.global_transform.basis.x * 0.12 + Vector3(0.0, -0.08, 0.0))
						var mid_drift := (-camera.global_transform.basis.z) * 0.16 - camera.global_transform.basis.x * 0.09
						spawn_coin_flip_vfx(toss_origin, 0.48, (0.74 - u) * _fp_social_dur, true, fp_coin_mount, mid_drift)
				elif u < 0.74:
					var air_u := (u - 0.27) / 0.47
					var gaze_arc := sin(air_u * PI)
					g_pos = p_flick.lerp(p_wait, _ease_in_out_cubic(clampf(air_u * 2.4, 0.0, 1.0)))
					g_rot = r_flick.lerp(r_wait, _ease_in_out_cubic(clampf(air_u * 2.4, 0.0, 1.0)))
					_fp_social_pitch = 0.155 * gaze_arc
					_fp_social_roll = -0.028 * gaze_arc
					if fp_held_coin != null:
						fp_held_coin.visible = false
				elif u < 0.89:
					if not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.020)
					if fp_held_coin != null:
						fp_held_coin.visible = true
					if u < 0.79:
						var cs := _ease_in_out_cubic((u - 0.74) / 0.05)
						g_pos = p_wait.lerp(p_catch, cs)
						g_rot = r_wait.lerp(r_catch, cs)
						_fp_social_pitch = -0.032 * sin(cs * PI)
					else:
						var ss := _ease_out_back(clampf((u - 0.79) / 0.10, 0.0, 1.0), 1.15)
						g_pos = p_catch.lerp(p_show, clampf(ss, 0.0, 1.05))
						g_rot = r_catch.lerp(r_show, clampf((u - 0.79) / 0.10, 0.0, 1.0))
						_fp_social_pitch = 0.032
						_fp_social_fwd = -0.035
					coin_glow = 0.30
				else:
					var s := _ease_in_out_cubic((u - 0.89) / 0.11)
					g_pos = p_show.lerp(p_low, s)
					g_rot = r_show.lerp(r_low, s)
					coin_glow = lerpf(0.28, 0.0, s)
			"clucky":
				# Panicked crooked high toss -> frantic head-craning tracking left-right -> clumsy last-second desperate grab catch!
				coin_spd = 25.0
				var p_ready := Vector3(0.16, -0.17, -0.47)
				var p_flick := Vector3(0.19, -0.10, -0.48)
				var p_grab := Vector3(0.02, -0.23, -0.44)
				var r_ready := Vector3(0.08, -0.06, -0.08)
				var r_flick := Vector3(0.32, 0.14, -0.26)
				var r_grab := Vector3(-0.26, 0.22, -0.18)
				if u < 0.20:
					var s := _ease_in_out_cubic(u / 0.20)
					g_pos = p_low.lerp(p_ready, s) + Vector3(sin(t * 34.0) * 0.008, 0.0, 0.0)
					g_rot = r_low.lerp(r_ready, s)
					if fp_held_coin != null:
						fp_held_coin.visible = true
				elif u < 0.26:
					var s := _ease_in_out_cubic((u - 0.20) / 0.06)
					g_pos = p_ready.lerp(p_flick, s)
					g_rot = r_ready.lerp(r_flick, s)
					_fp_social_roll = -0.045 * s
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						_fp_coin_pos_cur = g_pos; _fp_coin_rot_cur = g_rot
						fp_coin_pivot.position = g_pos; fp_coin_pivot.rotation = g_rot
						if fp_held_coin != null:
							fp_held_coin.visible = false
						var toss_origin := fp_coin_mount.global_position if (fp_coin_mount != null and is_instance_valid(fp_coin_mount)) else (camera.global_position - camera.global_transform.basis.z * 0.48 + camera.global_transform.basis.x * 0.16)
						var crooked_drift := (-camera.global_transform.basis.z) * 0.16 - camera.global_transform.basis.x * 0.24
						spawn_coin_flip_vfx(toss_origin, 0.44, (0.76 - u) * _fp_social_dur, true, fp_coin_mount, crooked_drift)
				elif u < 0.76:
					var air_u := (u - 0.26) / 0.50
					var gaze_arc := sin(air_u * PI)
					var scramble := sin(air_u * 2.2 * TAU)
					g_pos = Vector3(0.10 - 0.09 * air_u + 0.045 * scramble, -0.175 + 0.025 * cos(air_u * 3.0 * TAU), -0.46)
					g_rot = Vector3(0.06, 0.10 * scramble, -0.16 * scramble)
					_fp_social_pitch = 0.145 * gaze_arc
					_fp_social_yaw = 0.135 * sin(air_u * 1.6 * TAU) * gaze_arc
					_fp_social_roll = -0.070 * sin(air_u * 1.6 * TAU) * gaze_arc
					if fp_held_coin != null:
						fp_held_coin.visible = false
				elif u < 0.89:
					if not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.024)
					if fp_held_coin != null:
						fp_held_coin.visible = true
					var cs := clampf((u - 0.76) / 0.06, 0.0, 1.0)
					g_pos = p_grab + Vector3(0.0, -0.025 * sin(cs * PI), 0.0)
					g_rot = r_grab
					_fp_social_pitch = -0.055 * (1.0 - clampf((u - 0.76) / 0.13, 0.0, 1.0))
					_fp_social_roll = 0.052 * (1.0 - clampf((u - 0.76) / 0.13, 0.0, 1.0))
					coin_glow = 0.24
				else:
					var s := _ease_in_out_cubic((u - 0.89) / 0.11)
					g_pos = p_grab.lerp(p_low, s)
					g_rot = r_grab.lerp(r_low, s)
					coin_glow = lerpf(0.22, 0.0, s)
			"madame-foxy":
				# Effortless minimal wrist flick -> DOESN'T EVEN LOOK UP (cool eyes stay locked on opponents!) -> smooth blind side-palm catch!
				coin_spd = 13.0
				var p_ready := Vector3(0.185, -0.175, -0.47)
				var p_flick := Vector3(0.185, -0.145, -0.47)
				var p_side_catch := Vector3(0.215, -0.185, -0.46)
				var r_ready := Vector3(0.04, -0.08, -0.04)
				var r_flick := Vector3(0.18, -0.06, -0.08)
				var r_catch := Vector3(-0.08, 0.08, -0.14)
				_fp_social_pitch = 0.0  # Cool eyes NEVER look up!
				_fp_social_roll = -0.032 * _trapezoid_beat(u, 0.15, 0.65, 0.20)
				if u < 0.20:
					var s := _ease_in_out_cubic(u / 0.20)
					g_pos = p_low.lerp(p_ready, s)
					g_rot = r_low.lerp(r_ready, s)
					if fp_held_coin != null:
						fp_held_coin.visible = true
				elif u < 0.26:
					var s := _ease_in_out_cubic((u - 0.20) / 0.06)
					g_pos = p_ready.lerp(p_flick, s)
					g_rot = r_ready.lerp(r_flick, s)
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						_fp_coin_pos_cur = g_pos; _fp_coin_rot_cur = g_rot
						fp_coin_pivot.position = g_pos; fp_coin_pivot.rotation = g_rot
						if fp_held_coin != null:
							fp_held_coin.visible = false
						var toss_origin := fp_coin_mount.global_position if (fp_coin_mount != null and is_instance_valid(fp_coin_mount)) else (camera.global_position - camera.global_transform.basis.z * 0.47 + camera.global_transform.basis.x * 0.18)
						var side_drift := (-camera.global_transform.basis.z) * 0.10 + camera.global_transform.basis.x * 0.03
						spawn_coin_flip_vfx(toss_origin, 0.29, (0.72 - u) * _fp_social_dur, true, fp_coin_mount, side_drift)
				elif u < 0.72:
					var s := _ease_in_out_cubic(clampf((u - 0.26) / 0.18, 0.0, 1.0))
					g_pos = p_flick.lerp(p_side_catch, s)
					g_rot = r_flick.lerp(r_ready, s)
					if fp_held_coin != null:
						fp_held_coin.visible = false
				elif u < 0.87:
					if not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.008)
					if fp_held_coin != null:
						fp_held_coin.visible = true
					var cs := sin(clampf((u - 0.72) / 0.10, 0.0, 1.0) * PI)
					g_pos = p_side_catch + Vector3(0.014 * cs, -0.016 * cs, 0.0)
					g_rot = r_ready.lerp(r_catch, cs)
					coin_glow = 0.22
				else:
					var s := _ease_in_out_cubic((u - 0.87) / 0.13)
					g_pos = p_side_catch.lerp(p_low, s)
					g_rot = r_ready.lerp(r_low, s)
					coin_glow = lerpf(0.20, 0.0, s)
			_:
				# deadpan-shiba: Minimalist low half-height micro-flip (tight wrist snap) -> deadpan catch WITHOUT moving camera a millimeter!
				coin_spd = 16.0
				var p_ready := Vector3(0.17, -0.22, -0.48)
				var p_flick := Vector3(0.17, -0.195, -0.48)
				var p_catch := Vector3(0.17, -0.232, -0.48)
				var r_ready := Vector3(0.02, -0.06, 0.02)
				var r_flick := Vector3(0.16, -0.06, 0.02)
				var r_catch := Vector3(-0.08, -0.06, 0.02)
				# ZERO camera movement — pure stone-still deadpan!
				_fp_social_pitch = 0.0
				_fp_social_yaw = 0.0
				_fp_social_roll = 0.0
				if u < 0.20:
					var s := _ease_in_out_cubic(u / 0.20)
					g_pos = p_low.lerp(p_ready, s)
					g_rot = r_low.lerp(r_ready, s)
					if fp_held_coin != null:
						fp_held_coin.visible = true
				elif u < 0.25:
					var s := _ease_in_out_cubic((u - 0.20) / 0.05)
					g_pos = p_ready.lerp(p_flick, s)
					g_rot = r_ready.lerp(r_flick, s)
					if u >= 0.215 and not _fp_emote_ev1:
						_fp_emote_ev1 = true
						_fp_coin_pos_cur = g_pos; _fp_coin_rot_cur = g_rot
						fp_coin_pivot.position = g_pos; fp_coin_pivot.rotation = g_rot
						if fp_held_coin != null:
							fp_held_coin.visible = false
						var toss_origin := fp_coin_mount.global_position if (fp_coin_mount != null and is_instance_valid(fp_coin_mount)) else (camera.global_position - camera.global_transform.basis.z * 0.48 + camera.global_transform.basis.x * 0.16 + Vector3(0.0, -0.14, 0.0))
						var micro_drift := (-camera.global_transform.basis.z) * 0.06
						spawn_coin_flip_vfx(toss_origin, 0.16, (0.62 - u) * _fp_social_dur, true, fp_coin_mount, micro_drift)
				elif u < 0.62:
					var s := _ease_in_out_cubic(clampf((u - 0.25) / 0.12, 0.0, 1.0))
					g_pos = p_flick.lerp(p_ready, s)
					g_rot = r_flick.lerp(r_ready, s)
					if fp_held_coin != null:
						fp_held_coin.visible = false
				elif u < 0.78:
					if not _fp_emote_ev2:
						_fp_emote_ev2 = true
						screen_shake = maxf(screen_shake, 0.008)
					if fp_held_coin != null:
						fp_held_coin.visible = true
					var cs := sin(clampf((u - 0.62) / 0.08, 0.0, 1.0) * PI)
					g_pos = p_ready.lerp(p_catch, cs)
					g_rot = r_ready.lerp(r_catch, cs)
					coin_glow = 0.16
				else:
					var s := _ease_in_out_cubic((u - 0.78) / 0.22)
					g_pos = p_ready.lerp(p_low, s)
					g_rot = r_ready.lerp(r_low, s)
					coin_glow = lerpf(0.16, 0.0, s)

		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * coin_spd))
		_fp_coin_pos_cur = _fp_coin_pos_cur.lerp(g_pos, k)
		_fp_coin_rot_cur = _fp_coin_rot_cur.lerp(g_rot, k)
		fp_coin_pivot.position = _fp_coin_pos_cur
		fp_coin_pivot.rotation = _fp_coin_rot_cur
		fp_coin_light.light_energy = lerpf(fp_coin_light.light_energy, coin_glow * 1.45, 1.0 if dt < 0.002 else (1.0 - exp(-dt * 12.0)))

		if u >= 1.0:
			_cancel_fp_social()

	elif _fp_social_act == "box_slam" or _fp_social_act == "box_push":
		# Tactile First-Person Sculpted Gloved Arm physically slamming or shoving the Mystery Box across the felt!
		fp_point_pivot.visible = true
		fp_coin_pivot.visible = false
		fp_drink_pivot.visible = false
		fp_smoke_pivot.visible = false
		var is_slam := (_fp_social_act == "box_slam")
		var p_start := Vector3(0.26, -0.40, -0.42)
		var p_mid := Vector3(0.10, -0.14, -0.50) if is_slam else Vector3(0.14, -0.22, -0.48)
		var p_hit := Vector3(0.06, -0.26, -0.62) if is_slam else Vector3(0.02, -0.20, -0.66)
		var r_start := Vector3(0.16, -0.10, 0.06)
		var r_mid := Vector3(0.22, 0.08, -0.12) if is_slam else Vector3(0.06, 0.16, -0.14)
		var r_hit := Vector3(-0.48, 0.06, -0.22) if is_slam else Vector3(-0.14, 0.24, -0.20)
		var g_pos := p_start
		var g_rot := r_start
		if u < 0.26:
			var s := _ease_in_out_cubic(u / 0.26)
			g_pos = p_start.lerp(p_mid, s)
			g_rot = r_start.lerp(r_mid, s)
		elif u < 0.56:
			var s := pow(clampf((u - 0.26) / 0.30, 0.0, 1.0), 1.8)
			g_pos = p_mid.lerp(p_hit, s)
			g_rot = r_mid.lerp(r_hit, s)
			_fp_social_fwd = -0.055 * sin(s * PI)
			if is_slam:
				_fp_social_pitch = -0.045 * sin(s * PI)
		else:
			var s := _ease_in_out_cubic((u - 0.56) / 0.44)
			g_pos = p_hit.lerp(p_start, s)
			g_rot = r_hit.lerp(r_start, s)
		var k := 1.0 if dt < 0.002 else (1.0 - exp(-dt * 20.0))
		_fp_point_pos_cur = _fp_point_pos_cur.lerp(g_pos, k)
		_fp_point_rot_cur = _fp_point_rot_cur.lerp(g_rot, k)
		fp_point_pivot.position = _fp_point_pos_cur
		fp_point_pivot.rotation = _fp_point_rot_cur
		fp_point_light.light_energy = lerpf(fp_point_light.light_energy, 0.48 * sin(u * PI), k)
		if u >= 1.0:
			_cancel_fp_social()

func _tick_table_projection(dt: float) -> void:
	if is_title_mode or _proj_title == "":
		table_proj_root.visible = false
		return
	table_proj_root.visible = true

	# Live-track Snipe highlight seat whenever the player cycles targets with A/D
	if snipe_highlight_id != "" and char_rigs.has(snipe_highlight_id):
		_proj_seat_idx = int(char_rigs[snipe_highlight_id]["seat"])
		_proj_custom_yaw = NAN

	# Dynamically position table projection on unobstructed green felt away from MysteryBox & Snipe Revolver!
	# Accounts for BOTH the physical box footprint AND Seat 0 FPS camera perspective occlusion.
	var bp := mystery_box.target_pos
	var bx := bp.x
	var bz := bp.z
	var snipe_rev_on_table := revolver.visible and not _revolver_in_fp and _revolver_attached_pid == ""
	var desired_x := 0.0
	var desired_z := 0.48
	if snipe_rev_on_table or snipe_highlight_id != "":
		# Snipe Revolver sits at (0, 0.20) and Box at (-0.42, -0.18): stay cleanly forward in front of revolver!
		desired_x = 0.0
		desired_z = 0.52
	elif absf(bx) < 0.25 and bz > 0.22:
		# Box sits in front of Seat 0 (0, 0.40): shift cleanly to open back-center felt well above box + peek-lid sightline!
		desired_x = 0.0
		desired_z = -0.60
	elif absf(bx) < 0.25 and bz >= -0.22:
		# Box rests near table center (0, 0 / -0.02 / -0.04): shift cleanly forward toward Seat 0 on open emerald felt!
		desired_x = 0.0
		desired_z = maxf(0.48, bz + 0.48)
	elif bx <= -0.25:
		# Box at Seat 1 (-0.42, -0.06): shift cleanly forward-right away from box & ashtray (-0.52, 0.34)
		desired_x = 0.14
		desired_z = 0.36
	elif bx >= 0.25:
		# Box at Seat 3 (+0.42, -0.06): shift cleanly forward-left away from box
		desired_x = -0.10
		desired_z = 0.36
	else:
		# Box at Seat 2 (0, -0.42): lush unobstructed center-front felt
		desired_x = 0.0
		desired_z = 0.24
	var proj_sm := 1.0 - exp(-dt * 8.0)
	_proj_x_cur = lerpf(_proj_x_cur, desired_x, proj_sm)
	_proj_z_cur = lerpf(_proj_z_cur, desired_z, proj_sm)
	table_proj_root.position = Vector3(_proj_x_cur, TABLE_Y + 0.005, _proj_z_cur)
	# Keep the seat pointer chevron orbiting cleanly around true table center (0, 0) inside the felt!
	proj_pointer_pivot.position = Vector3(-_proj_x_cur, 0.002, -_proj_z_cur)

	_proj_fade = minf(1.0, _proj_fade + dt * 4.5)
	_proj_scale_pop = lerpf(_proj_scale_pop, 1.0, 1.0 - exp(-dt * 10.0))
	var pulse := 0.88 + sin(elapsed * 2.4) * 0.10
	table_proj_root.scale = Vector3(_proj_scale_pop, 1.0, _proj_scale_pop)

	proj_title_lbl.modulate = Color(_proj_color.r, _proj_color.g, _proj_color.b, 0.84 * _proj_fade * pulse)
	if proj_sub_lbl.visible:
		proj_sub_lbl.modulate = Color(0.96, 0.90, 0.76, 0.76 * _proj_fade * pulse)

	var has_seat_ptr := (_proj_seat_idx >= 0 and _proj_seat_idx < SEATS.size())
	var has_custom_ptr := not is_nan(_proj_custom_yaw)
	if has_seat_ptr or has_custom_ptr:
		proj_pointer_pivot.visible = true
		var desired_yaw := _proj_custom_yaw
		if has_seat_ptr:
			var sp: Vector3 = SEATS[_proj_seat_idx]["pos"]
			desired_yaw = atan2(sp.x, sp.z)
		_proj_pointer_yaw = lerp_angle(_proj_pointer_yaw, desired_yaw, 1.0 - exp(-dt * 9.0))
		proj_pointer_pivot.rotation.y = _proj_pointer_yaw
		proj_pointer_mesh.position.z = sin(elapsed * 3.2) * 0.014
		if proj_pointer_mat != null:
			proj_pointer_mat.albedo_color = Color(_proj_color.r, _proj_color.g, _proj_color.b, 0.82 * _proj_fade * pulse)
	else:
		proj_pointer_pivot.visible = false

func _tick_card_flick_vfx(dt: float) -> void:
	if _flick_vfx_list.is_empty():
		return
	var keep: Array = []
	for item in _flick_vfx_list:
		var node: Props3D.TableCardNode = item["node"]
		var light: OmniLight3D = item["light"]
		if not is_instance_valid(node):
			continue
		item["t"] = float(item["t"]) + dt
		var t: float = float(item["t"])
		var dur: float = float(item["dur"])
		if t >= dur:
			node.queue_free()
			continue
		var u := clampf(t / dur, 0.0, 1.0)
		node.tick(dt)
		var base_p: Vector3 = item["start_pos"]
		var end_p: Vector3 = item.get("end_pos", base_p + Vector3(0.0, 0.0, -0.14))
		var u_xz := _ease_in_out_cubic(u)
		node.position = base_p.lerp(end_p, u_xz) + Vector3(0.0, 0.015 + sin(u * PI) * 0.20, 0.0)
		# Crisp 360-degree tarot flip-spin + gleam when played!
		node.rotation.x = u * TAU
		node.rotation.y = float(item.get("start_yaw", 0.0)) + sin(u * PI) * 0.42
		node.rotation.z = sin(u * PI * 2.0) * 0.28
		var sc := 1.0 + sin(u * PI) * 0.22 - pow(u, 3.0) * 0.35
		node.scale = Vector3(sc, sc, sc)
		if is_instance_valid(light):
			light.light_energy = 3.2 * (1.0 - u) * (1.0 - u)
		keep.append(item)
	_flick_vfx_list = keep

func _tick_card_deal_vfx(dt: float) -> void:
	if _deal_vfx_list.is_empty():
		if is_instance_valid(_deal_deck_node):
			if _deal_deck_sink_t < 0.0:
				_deal_deck_sink_t = 0.0
			_deal_deck_sink_t += dt
			var sink_u := clampf(_deal_deck_sink_t / 0.24, 0.0, 1.0)
			var s_deck := lerpf(1.0, 0.02, _ease_in_out_cubic(sink_u))
			_deal_deck_node.scale = Vector3(s_deck, s_deck, s_deck)
			if sink_u >= 1.0:
				_deal_deck_node.queue_free()
				_deal_deck_node = null
				_deal_deck_layers.clear()
				_deal_deck_sink_t = -1.0
		return

	var keep: Array = []
	var all_launched := true
	for item in _deal_vfx_list:
		var node: Props3D.TableCardNode = item["node"]
		var light: OmniLight3D = item["light"]
		if not is_instance_valid(node):
			continue
		item["t"] = float(item["t"]) + dt
		var delay: float = float(item["delay"])
		var t_raw: float = float(item["t"])
		if t_raw < delay:
			all_launched = false
			node.visible = false
			keep.append(item)
			continue

		if not bool(item.get("launched", false)):
			item["launched"] = true
			# Peel off the top visible deck layer smoothly so deck stack thickness visibly decrements!
			for li in range(_deal_deck_layers.size() - 1, -1, -1):
				var layer_n: Node3D = _deal_deck_layers[li]
				if is_instance_valid(layer_n) and layer_n.visible:
					layer_n.visible = false
					break
			deal_card_launched.emit(int(item.get("card_index", 0)))

		node.visible = true
		var t_flight: float = t_raw - delay
		var dur: float = float(item["dur"])
		var start_p: Vector3 = item["start_pos"]
		var end_p: Vector3 = item["end_pos"]
		var end_yaw: float = float(item["end_yaw"])
		var face_up: bool = bool(item["face_up"])
		var seat_i: int = int(item["seat"])
		var slot_idx: int = int(item.get("slot_idx", 0))

		if t_flight < dur:
			var u := clampf(t_flight / dur, 0.0, 1.0)
			# Brief peel-back anticipation in first 8% before parabolic flight
			var peel_back := -sin(clampf(u / 0.08, 0.0, 1.0) * PI) * 0.018 if u < 0.08 else 0.0
			var u_xz := 1.0 - pow(1.0 - u, 2.5)
			var arc_y := sin(u * PI) * 0.165
			var flight_dir := (end_p - start_p).normalized()
			node.position = start_p.lerp(end_p, u_xz) + flight_dir * peel_back + Vector3(0.0, arc_y, 0.0)
			# Crisp horizontal dealing spin landing neatly aligned at each seat!
			node.rotation.y = lerpf(end_yaw - TAU * 1.15, end_yaw, u_xz)
			# Human card flips face-up smoothly in the final 40% of flight; AI cards stay face-down!
			if face_up:
				var flip_u := _ease_in_out_cubic(clampf((u - 0.50) / 0.45, 0.0, 1.0))
				node.rotation.x = lerpf(PI, 0.0, flip_u)
			else:
				node.rotation.x = PI + sin(u * PI) * 0.14
			node.rotation.z = sin(u * PI) * 0.24
			if is_instance_valid(light):
				light.light_energy = (1.6 if seat_i == 0 else 0.7) * sin(u * PI)
			keep.append(item)
		else:
			if not bool(item["landed"]):
				item["landed"] = true
				deal_card_landed.emit(int(item.get("card_index", 0)))
				spawn_table_dust_puff(end_p, 0.32)
				if seat_i == 0:
					_pending_deal_slots.erase(slot_idx)
					_rebuild_seat0_table_cards(slot_idx)
				else:
					_pending_opp_deal_slots.erase("%d:%d" % [seat_i, slot_idx])
					if int(_last_opp_card_counts.get(seat_i, 0)) <= slot_idx:
						_last_opp_card_counts[seat_i] = mini(2, slot_idx + 1)
					_rebuild_opponent_table_cards(seat_i, slot_idx)
			# Instant seamless handoff to the persistent TableCardNode (ZERO double-card ghosting!)
			node.queue_free()
	_deal_vfx_list = keep

	# Once all cards have peeled off the deck, gracefully shrink/sink the leftover deck stack!
	if all_launched and is_instance_valid(_deal_deck_node):
		if _deal_deck_sink_t < 0.0:
			_deal_deck_sink_t = 0.0
		_deal_deck_sink_t += dt
		var sink_u := clampf(_deal_deck_sink_t / 0.26, 0.0, 1.0)
		var s_deck := lerpf(1.0, 0.02, _ease_in_out_cubic(sink_u))
		_deal_deck_node.scale = Vector3(s_deck, s_deck, s_deck)
		if sink_u >= 1.0:
			_deal_deck_node.queue_free()
			_deal_deck_node = null
			_deal_deck_layers.clear()
			_deal_deck_sink_t = -1.0

func _tick_landlord_owl(dt: float) -> void:
	var owl_target := PI if landlord_rent_mode else 0.0
	landlord_swivel = lerpf(landlord_swivel, owl_target, 1.0 - exp(-dt * 2.9))
	var u := clampf(landlord_swivel / PI, 0.0, 1.0)
	var lean_target := 1.0 if (landlord_rent_mode and u > 0.65) else 0.0
	landlord_lean = lerpf(landlord_lean, lean_target, 1.0 - exp(-dt * 3.8))

	# Creepy owl head-first 180-degree turn: Head leads -> Neck follows -> Root body pivots cleanly toward +Z (table)
	# so forward lean pitches OVER the bar counter (+Z) instead of backward through the mirror & brick wall!
	var u_head := clampf(u * 1.42, 0.0, 1.0)
	var u_neck := clampf((u - 0.08) * 1.24, 0.0, 1.0)
	var u_body := clampf((u - 0.18) / 0.82, 0.0, 1.0)

	# Periodic eerie 155-165 deg owl neck-turn micro-action behind the bar while seated in match (every 8-14s)!
	var owl_peek_env := 0.0
	var owl_stare_hold := 0.0
	var owl_can_micro := (not landlord_rent_mode) and (_stage_preset == StagePreset.SEATED_FPS) and (not is_title_mode) and (u < 0.08)
	if owl_can_micro:
		if _owl_turn_dur > 0.0:
			_owl_turn_t += dt
			if _owl_turn_t >= _owl_turn_dur:
				_owl_turn_dur = 0.0
				_owl_turn_t = 0.0
				_owl_turn_timer = randf_range(8.0, 14.0)
			else:
				# 1.45s eerie slow head-turn (~160 deg) -> 1.55s unnerving stare w/ slow blink -> 1.60s smooth turn back!
				owl_peek_env = _trapezoid_beat(_owl_turn_t, 1.45, 1.55, 1.60)
				owl_stare_hold = _trapezoid_beat(_owl_turn_t - 1.35, 0.15, 1.35, 0.25)
				if _owl_turn_t >= 2.08 and not _owl_turn_blink_done:
					_owl_turn_blink_done = true
					landlord_blink_dur = 0.36
					landlord_blink_t = 0.36
					landlord_blink_timer = randf_range(3.8, 6.2)
		else:
			_owl_turn_timer -= dt
			if _owl_turn_timer <= 0.0:
				_owl_turn_dur = 4.60
				_owl_turn_t = 0.0
				_owl_turn_dir = -1.0 if randf() < 0.5 else 1.0
				_owl_turn_blink_done = false
	else:
		_owl_turn_dur = 0.0
		_owl_turn_t = 0.0

	# Smoothly pivot landlord_root.rotation.y from PI (facing mirror -Z) to 0.0 (facing poker table +Z)
	# On the Home Hero screen, let the Owl face the barroom warmly (with a sly judging head-tilt) instead of showing his flat green back!
	var home_facing := (_stage_preset == StagePreset.HOME_HERO or _stage_preset == StagePreset.ROOM_STAGE)
	landlord_root.rotation.y = 0.0 if home_facing else lerpf(PI, 0.0, u_body)
	# Keep total Head+Neck world yaw leading the body turn smoothly (zero backward cabinet clipping!)
	var rem_turn := 0.0 if home_facing else (u_head - u_body) * PI
	var idle_peek := sin(elapsed * 0.14 * TAU) * (0.24 if home_facing else 0.14) * (1.0 - u) * (1.0 - owl_peek_env)
	var owl_tilt := sin(elapsed * 0.22 * TAU) * (0.09 if home_facing else 0.07) * (1.0 if home_facing else landlord_lean)
	owl_tilt += 0.09 * _owl_turn_dir * owl_stare_hold
	var owl_breath := sin(elapsed * 0.24 * TAU) * 0.014
	var has_chest := landlord_bones.has("Chest")

	# Creepy owl neck turn: 160 deg (~2.79 rad) split cleanly across Neck (~1.17 rad) + Head (~1.62 rad) while body stays facing the bar!
	var creepy_neck_yaw := _owl_turn_dir * 1.17 * owl_peek_env
	var creepy_head_yaw := _owl_turn_dir * 1.62 * owl_peek_env
	var neck_yaw := clampf(rem_turn * 0.42, -0.78, 0.78) + creepy_neck_yaw
	var head_yaw := clampf(rem_turn * 0.58 + idle_peek, -1.05, 1.05) + creepy_head_yaw
	var lean_pitch := 0.11 * landlord_lean

	if has_chest:
		_set_bone_euler(landlord_skel, landlord_bones, "Spine", Vector3(owl_breath * 0.5 + lean_pitch * 0.45, 0.0, 0.0))
		_set_bone_euler(landlord_skel, landlord_bones, "Chest", Vector3(owl_breath * 0.6 + lean_pitch * 0.55, 0.0, 0.0))
	else:
		_set_bone_euler(landlord_skel, landlord_bones, "Spine", Vector3(owl_breath + lean_pitch, 0.0, 0.0))

	_set_bone_euler(landlord_skel, landlord_bones, "Neck", Vector3(0.04 * landlord_lean + 0.03 * owl_stare_hold, neck_yaw, owl_tilt * 0.35))
	_set_bone_euler(landlord_skel, landlord_bones, "Head", Vector3(0.08 * landlord_lean + 0.05 * owl_stare_hold, head_yaw, owl_tilt))

	# Keep Landlord Owl's hands cleanly ABOVE the Y=1.04m mahogany bar counter (never plunging into wood cabinet!)
	# Subtle bar-wiping hand sway pauses eerily dead-still while staring over his shoulder at the players!
	var brace := landlord_lean
	var bar_wipe := sin(elapsed * 0.55 * TAU) * 0.045 * (1.0 - u) * (1.0 - owl_peek_env) * (0.0 if home_facing else 1.0)
	_set_bone_skeleton_euler(landlord_skel, landlord_bones, "Shoulder_L", Vector3(0.04 * brace, 0.0, -0.04 * brace))
	_set_bone_skeleton_euler(landlord_skel, landlord_bones, "Shoulder_R", Vector3(0.04 * brace, 0.0, 0.04 * brace))
	if landlord_skel != null and landlord_bones.has("Hand_L") and landlord_bones.has("Hand_R"):
		# In scaled owl-local space (scale.y=0.80, root.y=0.62): world Y=1.14m -> local Y=(1.14-0.62)/0.80 = 0.65m!
		var bar_wr_y := lerpf(0.66, 0.72, brace)
		var bar_wr_z := lerpf(0.08, 0.34, brace)
		_solve_arm_ik(landlord_skel, landlord_bones, "L", Vector3(0.36 + bar_wipe * 0.5, bar_wr_y, bar_wr_z), 1.0, Vector3(0.92, -0.14, 0.14))
		_solve_arm_ik(landlord_skel, landlord_bones, "R", Vector3(-0.36 + bar_wipe, bar_wr_y + absf(bar_wipe) * 0.25, bar_wr_z), 1.0, Vector3(-0.92, -0.14, 0.14))
		_set_bone_euler(landlord_skel, landlord_bones, "Hand_L", Vector3(0.10, 0.0, 0.0))
		_set_bone_euler(landlord_skel, landlord_bones, "Hand_R", Vector3(0.10, 0.0, 0.0))
	else:
		_set_bone_skeleton_euler(landlord_skel, landlord_bones, "UpperArm_L", Vector3(-0.28 * brace + owl_breath * 0.4, 0.0, 0.12 * brace))
		_set_bone_euler(landlord_skel, landlord_bones, "ForeArm_L", Vector3(-0.18 * brace, 0.0, -0.08 * brace))
		_set_bone_skeleton_euler(landlord_skel, landlord_bones, "UpperArm_R", Vector3(-0.28 * brace + owl_breath * 0.4, 0.0, -0.12 * brace))
		_set_bone_euler(landlord_skel, landlord_bones, "ForeArm_R", Vector3(-0.18 * brace, 0.0, 0.08 * brace))

	# Landlord Owl facial expressions (piercing unblinking stern glare during Rent Night + eerie watchful stare during micro-turns!)
	landlord_blink_timer -= dt
	if landlord_blink_t > 0.0:
		landlord_blink_t = maxf(0.0, landlord_blink_t - dt)
	elif landlord_blink_timer <= 0.0:
		if not landlord_rent_mode:
			landlord_blink_dur = 0.16
			landlord_blink_t = 0.16
			landlord_blink_timer = randf_range(4.2, 6.8)
		else:
			landlord_blink_dur = 0.18
			landlord_blink_t = 0.18
			landlord_blink_timer = randf_range(6.0, 9.0)

	var blink_w := sin(clampf(landlord_blink_t / maxf(0.08, landlord_blink_dur), 0.0, 1.0) * PI) if landlord_blink_t > 0.0 else 0.0
	for k in EXPR_KEYS:
		landlord_expr_tgt[k] = 0.0
	landlord_expr_tgt["blink"] = blink_w
	if landlord_rent_mode:
		landlord_expr_tgt["angry"] = 0.85 * u
		landlord_expr_tgt["jaw_open"] = 0.18 * landlord_lean
		landlord_expr_tgt["smirk"] = 0.22 * landlord_lean
	else:
		landlord_expr_tgt["angry"] = lerpf(0.28, 0.56, owl_stare_hold)
		landlord_expr_tgt["smirk"] = 0.18 * owl_stare_hold

	if not landlord_expr_override.is_empty():
		for k in EXPR_KEYS:
			landlord_expr_tgt[k] = float(landlord_expr_override.get(k, 0.0))

	for k in EXPR_KEYS:
		var cur_v := float(landlord_expr_cur.get(k, 0.0))
		var tgt_v := float(landlord_expr_tgt.get(k, 0.0))
		var spd := 15.0 if k == "blink" else (11.0 if tgt_v > cur_v else 6.0)
		landlord_expr_cur[k] = lerpf(cur_v, tgt_v, 1.0 - exp(-dt * spd))
	_apply_blend_values(landlord_blends, landlord_expr_cur)
	_set_bone_euler(landlord_skel, landlord_bones, "Jaw", Vector3(float(landlord_expr_cur.get("jaw_open", 0.0)) * 0.24, 0.0, 0.0))

	var target_owl_light := 3.0 if landlord_rent_mode else lerpf(0.42, 1.38, owl_peek_env)
	landlord_light.light_energy = lerpf(landlord_light.light_energy, target_owl_light, dt * 3.5)

func _trigger_character_blink(r: Dictionary, dur := 0.16) -> void:
	r["blink_t"] = dur
	r["blink_dur"] = dur

func _step_character_blink(r: Dictionary, dt: float, suppress_blink: bool) -> float:
	var cid := str(r["cid"])
	var blink_t := float(r.get("blink_t", 0.0))
	var blink_dur := maxf(0.08, float(r.get("blink_dur", 0.16)))
	if blink_t > 0.0:
		blink_t = maxf(0.0, blink_t - dt)
		r["blink_t"] = blink_t
		if blink_t <= 0.0 and bool(r.get("double_blink_queued", false)):
			r["double_blink_queued"] = false
			r["blink_timer"] = 0.12
		return sin(clampf(blink_t / blink_dur, 0.0, 1.0) * PI)
	if suppress_blink:
		return 0.0
	var btimer := float(r.get("blink_timer", 2.8)) - dt
	if btimer <= 0.0:
		var next_dur := 0.24 if cid == "madame-foxy" else (0.13 if cid == "clucky" else 0.16)
		r["blink_t"] = next_dur
		r["blink_dur"] = next_dur
		match cid:
			"clucky":
				# Crisp watchful blinks (calm cadence, occasional double-blink)
				if not bool(r.get("double_blink_queued", false)) and randf() < 0.22:
					r["double_blink_queued"] = true
				r["blink_timer"] = randf_range(2.6, 4.8)
			"madame-foxy":
				r["blink_timer"] = randf_range(3.8, 6.2)
			"deadpan-shiba":
				r["blink_timer"] = randf_range(5.0, 8.0)
			_:
				r["blink_timer"] = randf_range(3.2, 5.6)
	else:
		r["blink_timer"] = btimer
	return 0.0

## Global Table Choreography Coordinator:
## Ensures 80% grounded calm presence across the table, with AT MOST ONE idle character
## performing a quiet, deliberate 3-phase storytelling beat (Ease-In -> Clean Hold -> Ease-Out) at a time!
func _tick_table_choreography(dt: float) -> void:
	if char_rigs.is_empty():
		_table_beat_owner = ""
		return

	# Check whether the active beat owner is still validly performing its beat
	if _table_beat_owner != "":
		if not char_rigs.has(_table_beat_owner):
			_table_beat_owner = ""
			_table_beat_cooldown = randf_range(2.0, 3.6)
		else:
			var owner_r: Dictionary = char_rigs[_table_beat_owner]
			var owner_busy := (str(owner_r["mood"]) != "idle") or (str(owner_r.get("social_act", "")) != "") or (_table_beat_owner == snipe_highlight_id)
			if owner_busy:
				owner_r["idle_act"] = "none"
				owner_r["idle_act_t"] = 0.0
				_table_beat_owner = ""
				_table_beat_cooldown = randf_range(2.0, 3.6)
			else:
				var act_t := float(owner_r.get("idle_act_t", 0.0)) + dt
				var act_dur := maxf(0.5, float(owner_r.get("idle_act_dur", 3.0)))
				owner_r["idle_act_t"] = act_t
				if act_t >= act_dur:
					owner_r["idle_act"] = "none"
					owner_r["idle_act_t"] = 0.0
					owner_r["idle_expr_smirk"] = 0.0
					owner_r["idle_expr_angry"] = 0.0
					owner_r["idle_expr_panic"] = 0.0
					_table_beat_last_pid = _table_beat_owner
					_table_beat_owner = ""
					_table_beat_cooldown = randf_range(2.0, 3.8)
		return

	# Nobody is performing a beat -> lively natural pause (2.0-3.8s)
	_table_beat_cooldown -= dt
	if _table_beat_cooldown > 0.0:
		return

	# Pause ambient beats during high-tension roulette or snipe lock
	if _any_roulette or hold_roulette_visuals or snipe_highlight_id != "":
		_table_beat_cooldown = 2.5
		return

	var eligible: Array[String] = []
	for pid in char_rigs.keys():
		var r: Dictionary = char_rigs[pid]
		if str(r["mood"]) == "idle" and str(r.get("social_act", "")) == "" and str(r.get("_micro_act_kind", "")) == "":
			eligible.append(str(pid))
	if eligible.is_empty():
		_table_beat_cooldown = 3.0
		return

	# Prefer rotating across seats rather than repeating the same actor twice in a row
	var pool: Array[String] = []
	for pid in eligible:
		if pid != _table_beat_last_pid:
			pool.append(pid)
	if pool.is_empty():
		pool = eligible

	var chosen_pid: String = pool[randi() % pool.size()]
	var cr: Dictionary = char_rigs[chosen_pid]
	var cid: String = str(cr["cid"])
	var act_name := "boss_chin_raise"
	var t_in := 0.58
	var t_hold := 2.00
	var t_out := 0.65

	match cid:
		"don-porky":
			if randf() < 0.55:
				act_name = "boss_chin_raise"
				t_in = 0.58
				t_hold = 2.20
				t_out = 0.65
			else:
				act_name = "boss_lean_box"
				t_in = 0.60
				t_hold = 1.85
				t_out = 0.65
		"clucky":
			if randf() < 0.62:
				act_name = "clucky_double_take"
				t_in = 0.28
				t_hold = 1.45
				t_out = 0.34
			else:
				act_name = "clucky_box_peer"
				t_in = 0.48
				t_hold = 1.60
				t_out = 0.55
		"madame-foxy":
			if randf() < 0.62:
				act_name = "foxy_feline_smirk"
				t_in = 0.62
				t_hold = 2.40
				t_out = 0.68
			else:
				act_name = "foxy_lean_poise"
				t_in = 0.60
				t_hold = 2.00
				t_out = 0.65
		"deadpan-shiba":
			if randf() < 0.65:
				act_name = "shiba_heavy_sigh"
				t_in = 1.10
				t_hold = 0.25
				t_out = 2.10 # 1.40s tired slump + 0.70s return to stone stillness
			else:
				act_name = "shiba_cold_glance"
				t_in = 0.60
				t_hold = 1.80
				t_out = 0.65

	cr["idle_act"] = act_name
	cr["idle_act_t"] = 0.0
	cr["idle_act_in"] = t_in
	cr["idle_act_hold"] = t_hold
	cr["idle_act_out"] = t_out
	cr["idle_act_dur"] = t_in + t_hold + t_out
	cr["idle_act_dir"] = -1.0 if randf() < 0.5 else 1.0
	cr["idle_act_blink_done"] = false
	_table_beat_owner = chosen_pid

## Pick a character-specific autonomous seated micro-action (avoiding immediate repeats).
func _pick_seated_micro_act(cid: String, r: Dictionary) -> Dictionary:
	var last_k := str(r.get("_micro_act_last", ""))
	var choices: Array[Dictionary] = []
	match cid:
		"don-porky":
			choices = [
				{"kind": "shades_peer", "dur": 2.65},
				{"kind": "belly_pat_smug", "dur": 2.90},
				{"kind": "table_finger_drum", "dur": 2.55},
				{"kind": "glint_grin", "dur": 2.40},
			]
			# Prefer glint_grin slightly more often when rich or watching a bid!
			if (int(r.get("chips", 0)) >= int(r.get("rent_amount", 600)) or _current_phase == "BUYER_DECISION") and last_k != "glint_grin" and randf() < 0.36:
				return {"kind": "glint_grin", "dur": 2.40}
		"clucky":
			choices = [
				{"kind": "bird_dart_glance", "dur": 2.25},
				{"kind": "nervous_neck_tuck", "dur": 2.55},
				{"kind": "box_peek_snap", "dur": 2.35},
				{"kind": "comb_twitch_preen", "dur": 2.05},
			]
		"madame-foxy":
			choices = [
				{"kind": "sly_side_eye", "dur": 2.85},
				{"kind": "slow_wink", "dur": 2.45},
				{"kind": "poised_wrist_flourish", "dur": 2.80},
				{"kind": "ear_radar_flick", "dur": 2.25},
			]
		_:
			choices = [
				{"kind": "shiba_head_tilt", "dur": 2.95},
				{"kind": "exasperated_blink", "dur": 2.75},
				{"kind": "hat_brim_adjust", "dur": 2.65},
				{"kind": "suspicious_squint", "dur": 2.60},
			]
	var pool: Array[Dictionary] = []
	for item in choices:
		if str(item["kind"]) != last_k:
			pool.append(item)
	if pool.is_empty():
		pool = choices
	return pool[randi() % pool.size()]

func _tick_character_expressions(pid: String, r: Dictionary, dt: float) -> void:
	var cid := str(r["cid"])
	var mood := str(r["mood"])
	var mt := float(r.get("cur_mood_time", 0.0))
	var rstage := str(r.get("roulette_stage", "aim_temple"))
	var tgt: Dictionary = r["expr_tgt"]
	var cur: Dictionary = r["expr_cur"]

	for k in EXPR_KEYS:
		tgt[k] = 0.0

	var is_dead := (mood == "dead")
	var is_snipe_victim := (pid == snipe_highlight_id and snipe_highlight_id != "")
	var is_watching_roulette := ((_any_roulette or hold_roulette_visuals) and pid != _roulette_target_id and not is_dead)
	var is_shiba := (cid == "deadpan-shiba")
	var social_blink_override := 0.0

	if is_dead:
		var d_delay := float(r.get("dead_delay", 0.0))
		var d_t := float(r.get("dead_t", 0.0))
		if d_delay > 0.0:
			# Phase 1: sharp gunshot shock expression (NEVER double-stack jaw_open on top of shock!)
			tgt["shock"] = 0.68 if is_shiba else 0.85
			tgt["jaw_open"] = 0.0
		else:
			# Phase 2 -> 3: shock drains rapidly into lifeless X-eyes & slack jaw as body slumps onto felt
			var fade_shock := clampf(1.0 - d_t / 0.35, 0.0, 1.0)
			tgt["shock"] = (0.52 if is_shiba else 0.65) * fade_shock
			tgt["dead"] = clampf(0.35 + d_t * 1.15, 0.0, 1.0)
			tgt["jaw_open"] = (0.20 if is_shiba else 0.30) * clampf(d_t * 1.6, 0.0, 1.0)
	else:
		# 1. Grounded Character Personality Baselines (calm, composed, unmistakable character!)
		match cid:
			"don-porky":
				tgt["smirk"] = 0.26
				tgt["angry"] = 0.14
			"clucky":
				tgt["panic"] = 0.16
			"madame-foxy":
				tgt["smirk"] = 0.40
			"deadpan-shiba":
				# Stone-cold deadpan baseline makes rare reactions 10x funnier!
				pass

		# Apply subtle facial storytelling from active choreographed idle beat OR per-seat micro-life state machine
		if mood == "idle" and str(r.get("social_act", "")) == "":
			if str(r.get("idle_act", "none")) != "none":
				tgt["smirk"] = maxf(float(tgt["smirk"]), float(r.get("idle_expr_smirk", 0.0)))
				tgt["angry"] = maxf(float(tgt["angry"]), float(r.get("idle_expr_angry", 0.0)))
				tgt["panic"] = maxf(float(tgt["panic"]), float(r.get("idle_expr_panic", 0.0)))
			elif str(r.get("_micro_act_kind", "")) != "":
				tgt["smirk"] = maxf(float(tgt["smirk"]), float(r.get("_micro_expr_smirk", 0.0)))
				tgt["angry"] = maxf(float(tgt["angry"]), float(r.get("_micro_expr_angry", 0.0)))
				tgt["panic"] = maxf(float(tgt["panic"]), float(r.get("_micro_expr_panic", 0.0)))
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), float(r.get("_micro_expr_jaw", 0.0)))
				social_blink_override = maxf(social_blink_override, float(r.get("_micro_expr_blink", 0.0)))

		# 2. Watching someone else pull the Russian Roulette trigger
		if is_watching_roulette:
			match cid:
				"don-porky":
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.72)
					tgt["jaw_open"] = 0.12
				"madame-foxy":
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.82)
				"clucky":
					tgt["panic"] = maxf(float(tgt["panic"]), 0.72)
					tgt["shock"] = 0.22
				"deadpan-shiba":
					tgt["smirk"] = 0.10

		# 3. Live Price-Dial Facial Reactions (scoff on $700+ rip-off, greedy grin on $350- bargain!)
		var pr_t_expr := float(r.get("price_react_t", 0.0))
		if pr_t_expr > 0.0 and mood == "idle" and str(r.get("social_act", "")) == "":
			var pr_dur_expr := maxf(0.2, float(r.get("price_react_dur", 1.05)))
			var pr_env := sin(clampf(pr_t_expr / pr_dur_expr, 0.0, 1.0) * PI)
			var pr_dir := float(r.get("price_react_dir", 0.0))
			if pr_dir < 0.0:
				# Rip-off asking price -> skeptical scowl / panic
				var mag := clampf(-pr_dir, 0.35, 1.0) * pr_env
				match cid:
					"don-porky":
						tgt["angry"] = maxf(float(tgt["angry"]), 0.62 * mag)
						tgt["smirk"] *= (1.0 - 0.55 * mag)
					"clucky":
						tgt["panic"] = maxf(float(tgt["panic"]), 0.58 * mag)
						tgt["shock"] = maxf(float(tgt["shock"]), 0.22 * mag)
					"madame-foxy":
						tgt["angry"] = maxf(float(tgt["angry"]), 0.38 * mag)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.50 * mag)
						social_blink_override = maxf(social_blink_override, 0.24 * mag)
					"deadpan-shiba":
						tgt["angry"] = maxf(float(tgt["angry"]), 0.26 * mag)
						social_blink_override = maxf(social_blink_override, 0.22 * mag)
			elif pr_dir > 0.0:
				# Bargain asking price -> intrigued/greedy smirk!
				var mag := clampf(pr_dir, 0.35, 1.0) * pr_env
				match cid:
					"don-porky":
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.78 * mag)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.12 * mag)
					"clucky":
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.56 * mag)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.14 * mag)
					"madame-foxy":
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.84 * mag)
					"deadpan-shiba":
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.24 * mag)

		# 3B. Suspicious bystanders when another merchant sets a fishy/high asking price
		if _current_phase == "BUYER_DECISION" and pid != _merchant_id and pid != _active_actor_id and mood == "idle":
			if _last_asking_price >= 650:
				tgt["angry"] = maxf(float(tgt["angry"]), 0.18 if is_shiba else 0.44)
			else:
				tgt["smirk"] = maxf(float(tgt["smirk"]), 0.08 if is_shiba else 0.30)
		elif _current_phase == "RENT_COLLECTION" and mood == "idle" and str(r.get("social_act", "")) == "":
			var dw_rent := float(r.get("dread_level", 0.0))
			if dw_rent >= 0.45:
				tgt["panic"] = maxf(float(tgt["panic"]), 0.26 if is_shiba else 0.58)
			else:
				tgt["smirk"] = maxf(float(tgt["smirk"]), 0.18 if is_shiba else 0.56)

		# 4. Crisp Keyframed Gameplay Mood Expressions (clean holds, ZERO chattering jaw buzz!)
		match mood:
			"peek":
				if is_shiba:
					tgt["smirk"] = 0.16
					social_blink_override = maxf(social_blink_override, 0.20)
				elif cid == "madame-foxy":
					tgt["smirk"] = 0.92
					tgt["jaw_open"] = 0.10
					social_blink_override = maxf(social_blink_override, 0.26)
				elif cid == "clucky":
					tgt["smirk"] = 0.78
					tgt["panic"] = maxf(float(tgt["panic"]), 0.24)
					tgt["jaw_open"] = 0.14
				else:
					tgt["smirk"] = 0.88
					tgt["jaw_open"] = 0.18
			"consider":
				tgt["angry"] = 0.22 if is_shiba else 0.56
				if cid == "clucky":
					tgt["panic"] = maxf(float(tgt["panic"]), 0.42)
				elif cid == "madame-foxy":
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.62)
					social_blink_override = maxf(social_blink_override, 0.18)
				elif cid == "deadpan-shiba":
					social_blink_override = maxf(social_blink_override, 0.24)
			"slam":
				if is_shiba:
					tgt["angry"] = 0.24
				else:
					tgt["smirk"] = 0.86
					tgt["jaw_open"] = 0.28 if (mt >= 0.18 and mt <= 0.52) else 0.08
					tgt["angry"] = maxf(float(tgt["angry"]), 0.28 if cid == "don-porky" else 0.0)
			"smug":
				# Held cocky smirk + 2-3 slow weighty chuckle beats (~2.2 Hz, eased!)
				var ch_env := clampf(1.0 - _smoothstep(1.15, 1.65, mt), 0.0, 1.0)
				var chuckle_jaw := maxf(0.0, sin(mt * 2.2 * TAU)) * 0.26 * ch_env
				if is_shiba:
					tgt["smirk"] = 0.26
				else:
					tgt["smirk"] = 0.94
					tgt["jaw_open"] = 0.14 + chuckle_jaw
			"point":
				tgt["angry"] = 0.54 if is_shiba else 0.74
				tgt["smirk"] = 0.22 if is_shiba else 0.76
				tgt["jaw_open"] = 0.24
			"shock":
				# Clean, bounded comedic Liar's Bar shock: single clean `shock` morph + mild brow/eye panic — NEVER double-stack jaw_open!
				var hold_w := _trapezoid_beat(mt, 0.16, 0.85, 0.78)
				tgt["shock"] = (0.58 if is_shiba else (0.68 if cid == "clucky" else 0.78)) * hold_w
				tgt["jaw_open"] = 0.0
				tgt["panic"] = 0.24 * hold_w
				tgt["smirk"] = 0.0
			"pass":
				var pass_w := _trapezoid_beat(mt, 0.16, 0.65, 0.50)
				tgt["angry"] = (0.28 if is_shiba else 0.64) * pass_w
				tgt["smirk"] = 0.16 * pass_w if cid == "madame-foxy" else 0.0
				tgt["jaw_open"] = 0.16 * pass_w if mt < 0.55 else 0.0
			"buy":
				var buy_w := _trapezoid_beat(mt, 0.18, 0.48, 0.40)
				tgt["smirk"] = (0.24 if is_shiba else 0.80) * buy_w
				tgt["jaw_open"] = 0.22 * buy_w
			"flinch_nearby":
				var flinch_amp := float(r.get("flinch_amp", 1.0))
				var flinch_w := _trapezoid_beat(mt, 0.14, 0.45, 0.72) * clampf(flinch_amp, 0.35, 1.35)
				tgt["shock"] = clampf((0.48 if is_shiba else (0.56 if cid == "clucky" else 0.68)) * flinch_w, 0.0, 0.82)
				tgt["jaw_open"] = 0.0
				tgt["panic"] = clampf(0.30 * flinch_w, 0.0, 0.75)
				tgt["smirk"] = 0.0
			"roulette":
				if rstage == "raise_mid":
					tgt["panic"] = 0.52 if is_shiba else 0.72
					tgt["jaw_open"] = 0.16
					tgt["smirk"] = 0.0
				elif rstage == "relief":
					var rel := float(r.get("relief_t", 0.0))
					if rel > 0.95:
						tgt["shock"] = 0.64
						tgt["jaw_open"] = 0.0
						tgt["panic"] = 0.22
						tgt["smirk"] = 0.0
					else:
						var rel_u := clampf(rel / 0.95, 0.0, 1.0)
						tgt["smirk"] = 0.44 if is_shiba else lerpf(0.88, 0.45, 1.0 - rel_u)
						tgt["jaw_open"] = 0.28 * rel_u
						tgt["panic"] = 0.0
				else:
					# aim_temple: tense, frozen dread (zero 16 Hz jaw chatter, no jaw_open stacking!)
					tgt["panic"] = 0.82 if is_shiba else 0.92
					tgt["shock"] = 0.28
					tgt["jaw_open"] = 0.0
					tgt["smirk"] = 0.0

		# 5. Live Snipe-Target Spotlight Panic (single clean shock morph, ZERO jaw_open stacking!)
		if is_snipe_victim:
			tgt["shock"] = maxf(float(tgt["shock"]), 0.70 if cid != "clucky" else 0.58)
			tgt["panic"] = maxf(float(tgt["panic"]), 0.42)
			tgt["jaw_open"] = 0.0
			tgt["smirk"] = 0.0

		# 6. Per-Character Viral Social Emotes (Drink / Smoke / Slam-Point / Laugh / Coin-Flip)
		var social_act := str(r.get("social_act", ""))
		if social_act == "drink":
			var st := float(r.get("social_t", 0.0))
			var hold_g := bool(r.get("social_holding_glass", false))
			tgt["grip_r"] = 0.42 if hold_g else 0.18
			match cid:
				"don-porky":
					if st < 0.96:
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.92 * _smoothstep(0.16, 0.58, st))
					elif st < 2.04:
						var gulp_env := _trapezoid_beat(st - 1.12, 0.16, 0.56, 0.20)
						var g_pulse := 0.5 + 0.5 * sin((st - 1.16) * 2.6 * TAU)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), lerpf(0.24, 0.46, g_pulse) * gulp_env)
						social_blink_override = maxf(social_blink_override, 0.46 * gulp_env)
					else:
						var pr_env := _trapezoid_beat(st - 2.38, 0.16, 0.48, 0.30)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * pr_env)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.18 * pr_env)
				"clucky":
					if st < 0.96:
						tgt["panic"] = maxf(float(tgt["panic"]), 0.62 * _trapezoid_beat(st, 0.10, 0.70, 0.16))
					elif st < 1.98:
						var sip_env := _trapezoid_beat(st - 1.08, 0.12, 0.64, 0.18)
						var nibble := 0.5 + 0.5 * sin((st - 1.10) * 3.0 * TAU)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.46 * sip_env)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), lerpf(0.14, 0.34, nibble) * sip_env)
					elif st >= 2.36:
						# Sudden comical booze shudder!
						var sh_env := _trapezoid_beat(st - 2.36, 0.08, 0.48, 0.36)
						tgt["shock"] = maxf(float(tgt["shock"]), 0.54 * sh_env)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.82 * sh_env)
						social_blink_override = maxf(social_blink_override, 0.76 * sh_env)
				"madame-foxy":
					if st < 1.66:
						var sw_env := _trapezoid_beat(st, 0.22, 1.22, 0.22)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.90 * sw_env)
						social_blink_override = maxf(social_blink_override, 0.26 * sw_env)
					elif st < 2.54:
						var sip_env := _trapezoid_beat(st - 1.78, 0.18, 0.38, 0.20)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.22 * sip_env)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.94 * sip_env)
						social_blink_override = maxf(social_blink_override, 0.76 * sip_env)
					else:
						var sat_env := _trapezoid_beat(st - 2.54, 0.12, 0.34, 0.28)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.96 * sat_env)
				_:
					# deadpan-shiba: zero-enthusiasm flat gulp + weary head drop
					if st >= 0.86 and st <= 1.88:
						var gulp_env := _trapezoid_beat(st - 0.86, 0.18, 0.62, 0.22)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.24 * gulp_env)
						social_blink_override = maxf(social_blink_override, 0.44 * gulp_env)
					elif st >= 2.30:
						var weary_env := _trapezoid_beat(st - 2.30, 0.18, 0.48, 0.34)
						social_blink_override = maxf(social_blink_override, 0.64 * weary_env)
		elif social_act == "smoke":
			var st := float(r.get("social_t", 0.0))
			tgt["grip_r"] = 0.34 if st < 3.65 else 0.18
			match cid:
				"don-porky":
					if st >= 0.55 and st <= 2.04:
						var bliss_env := _trapezoid_beat(st - 0.55, 0.18, 1.05, 0.26)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * bliss_env)
						social_blink_override = maxf(social_blink_override, 0.72 * bliss_env)
					elif st >= 2.04 and st <= 3.38:
						var exh_env := _trapezoid_beat(st - 2.04, 0.16, 0.78, 0.40)
						var r_pulse := exp(-pow((st - 2.16) / 0.12, 2.0)) + exp(-pow((st - 2.66) / 0.12, 2.0))
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), (0.20 + 0.22 * r_pulse) * exh_env)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.96 * exh_env)
						social_blink_override = maxf(social_blink_override, 0.46 * exh_env)
				"clucky":
					# HUGE COMEDY BEAT: Clumsy hasty puff -> IMMEDIATELY CHOKES ON THE SMOKE!
					if st < 1.06:
						var p_env := _trapezoid_beat(st - 0.35, 0.10, 0.45, 0.16)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.34 * p_env)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.42 * p_env)
					elif st < 3.50:
						var ch_env := _trapezoid_beat(st - 1.06, 0.08, 1.98, 0.38)
						var cough_p := (
							exp(-pow((st - 1.22) / 0.10, 2.0))
							+ exp(-pow((st - 1.70) / 0.10, 2.0))
							+ exp(-pow((st - 2.22) / 0.10, 2.0))
							+ exp(-pow((st - 2.74) / 0.11, 2.0))
						)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.96 * ch_env)
						tgt["shock"] = maxf(float(tgt["shock"]), clampf((0.46 + 0.28 * cough_p) * ch_env, 0.0, 0.72))
						tgt["smirk"] = 0.0
						social_blink_override = maxf(social_blink_override, 0.82 * ch_env)
				"madame-foxy":
					if st >= 0.62 and st <= 2.05:
						var drag_env := _trapezoid_beat(st - 0.62, 0.20, 0.96, 0.27)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.94 * drag_env)
						social_blink_override = maxf(social_blink_override, 0.66 * drag_env)
					elif st >= 2.05 and st <= 3.40:
						var side_env := _trapezoid_beat(st - 2.05, 0.22, 0.76, 0.37)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.98 * side_env)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.24 * side_env)
						social_blink_override = maxf(social_blink_override, 0.70 * side_env)
				_:
					# deadpan-shiba: drooping eyelids + flat unbothered exhale
					if st >= 0.62 and st <= 2.00:
						var drag_env := _trapezoid_beat(st - 0.62, 0.20, 0.90, 0.28)
						social_blink_override = maxf(social_blink_override, 0.76 * drag_env)
					elif st >= 2.00 and st <= 3.30:
						var exh_env := _trapezoid_beat(st - 2.00, 0.18, 0.72, 0.40)
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.18 * exh_env)
						social_blink_override = maxf(social_blink_override, 0.58 * exh_env)
		elif social_act == "slam_point":
			var st := float(r.get("social_t", 0.0))
			var sd := maxf(0.1, float(r.get("social_dur", 2.25)))
			var su := clampf(st / sd, 0.0, 1.0)
			var sp_env := _trapezoid_beat(st, 0.12, sd * 0.70, sd * 0.18)
			match cid:
				"don-porky":
					tgt["grip_r"] = 1.0 if su < 0.42 else 0.08
					tgt["angry"] = maxf(float(tgt["angry"]), 1.0 * sp_env)
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.46 * sp_env)
					tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.34 * sp_env if (su >= 0.16 and su <= 0.80) else 0.0)
				"clucky":
					tgt["grip_r"] = 0.85 if su < 0.20 else 0.08
					var jab_sq := (
						exp(-pow((su - 0.30) / 0.032, 2.0))
						+ exp(-pow((su - 0.44) / 0.032, 2.0))
						+ exp(-pow((su - 0.58) / 0.032, 2.0))
						+ exp(-pow((su - 0.72) / 0.032, 2.0))
					)
					tgt["angry"] = maxf(float(tgt["angry"]), 0.96 * sp_env)
					tgt["panic"] = maxf(float(tgt["panic"]), 0.58 * sp_env)
					tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), clampf((0.18 + 0.34 * jab_sq) * sp_env, 0.0, 0.52))
				"madame-foxy":
					tgt["grip_r"] = 0.26 if su < 0.34 else 0.08
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.96 * sp_env)
					tgt["angry"] = maxf(float(tgt["angry"]), 0.34 * sp_env)
					social_blink_override = maxf(social_blink_override, 0.32 * sp_env)
				_:
					# deadpan-shiba: ice-cold silent detective glare
					tgt["grip_r"] = 1.0 if su < 0.34 else 0.08
					tgt["angry"] = maxf(float(tgt["angry"]), 0.72 * sp_env)
					tgt["smirk"] = 0.0
					tgt["jaw_open"] = 0.0
					social_blink_override = maxf(social_blink_override, 0.34 * sp_env)
		elif social_act == "laugh":
			var st := float(r.get("social_t", 0.0))
			var sd := maxf(0.1, float(r.get("social_dur", 2.55)))
			var su := clampf(st / sd, 0.0, 1.0)
			var l_env := _trapezoid_beat(st, 0.14, sd * 0.72, sd * 0.22)
			if cid == "clucky":
				# Head-thrown-back rapid crow-cackle bursts (3.85 Hz)
				var c_burst := 0.5 + 0.5 * sin((st - 0.10) * 3.85 * TAU)
				tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * l_env)
				tgt["panic"] = maxf(float(tgt["panic"]), 0.34 * l_env)
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), lerpf(0.16, 0.58, c_burst) * l_env)
				social_blink_override = maxf(social_blink_override, 0.62 * l_env)
			elif cid == "madame-foxy":
				# Smug gloved-hand giggle with silky rhythmic jaw ripple & heavy hooded eye-squint
				var f_burst := 0.5 + 0.5 * sin((st - 0.16) * 2.75 * TAU)
				tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * l_env)
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), lerpf(0.10, 0.34, f_burst) * l_env)
				social_blink_override = maxf(social_blink_override, 0.80 * l_env)
			elif is_shiba:
				# Deadpan smirk -> 3 sudden short snort-nod bursts -> instant stone-faced snap back!
				var dry_env := _trapezoid_beat(su, 0.08, 0.44, 0.12)
				var snort_j := (
					exp(-pow((su - 0.22) / 0.036, 2.0))
					+ exp(-pow((su - 0.36) / 0.036, 2.0))
					+ exp(-pow((su - 0.50) / 0.038, 2.0))
				)
				tgt["smirk"] = maxf(float(tgt["smirk"]), 0.52 * dry_env)
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), clampf(0.24 * snort_j, 0.0, 0.30))
				social_blink_override = maxf(social_blink_override, 0.56 * dry_env + 0.22 * (1.0 - dry_env))
			else:
				# Don Porky booming belly-heave guffaws (2.15 Hz)
				var p_burst := 0.5 + 0.5 * sin((st - 0.12) * 2.15 * TAU)
				tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * l_env)
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), lerpf(0.22, 0.60, p_burst) * l_env)
				social_blink_override = maxf(social_blink_override, 0.80 * l_env)
			tgt["grip_r"] = 0.08
		elif social_act == "coin_flip":
			var st := float(r.get("social_t", 0.0))
			var sd := maxf(0.1, float(r.get("social_dur", 2.30)))
			var su := clampf(st / sd, 0.0, 1.0)
			var c_env := _trapezoid_beat(st, 0.16, sd * 0.66, sd * 0.18)
			match cid:
				"don-porky":
					tgt["smirk"] = maxf(float(tgt["smirk"]), 1.0 * c_env)
					if su >= 0.76 and su <= 0.92:
						tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.18)
					tgt["grip_r"] = 0.95 if (su >= 0.74 and su <= 0.84) else 0.18
				"clucky":
					if su >= 0.24 and su < 0.76:
						var air_w := sin(((su - 0.24) / 0.52) * PI)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.86 * air_w)
						tgt["shock"] = maxf(float(tgt["shock"]), 0.48 * air_w)
					elif su >= 0.76:
						var rel_w := _trapezoid_beat(su - 0.76, 0.04, 0.12, 0.08)
						tgt["smirk"] = maxf(float(tgt["smirk"]), 0.62 * rel_w)
						tgt["panic"] = maxf(float(tgt["panic"]), 0.34 * rel_w)
					tgt["grip_r"] = 1.0 if (su >= 0.76 and su <= 0.92) else 0.22
				"madame-foxy":
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.94 * c_env)
					social_blink_override = maxf(social_blink_override, 0.34 * c_env)
					tgt["grip_r"] = 0.90 if (su >= 0.72 and su <= 0.88) else 0.18
				_:
					# deadpan-shiba: completely flat unimpressed micro-flip
					tgt["smirk"] = maxf(float(tgt["smirk"]), 0.08 * c_env)
					social_blink_override = maxf(social_blink_override, 0.36 * c_env)
					tgt["grip_r"] = 0.90 if (su >= 0.62 and su <= 0.78) else 0.18
		elif mood == "roulette" or _revolver_attached_pid == pid:
			tgt["grip_r"] = 1.0
		elif mood in ["shock", "flinch_nearby", "pass", "point"] or is_snipe_victim:
			tgt["grip_r"] = 0.0
		else:
			tgt["grip_r"] = 0.18

		# 5B. Continuous Low-Chips / Rent / High-Odds Dread & Blank-Click Bystander Relief Expressions
		var dread_w := float(r.get("dread_level", 0.0))
		if dread_w > 0.22 and mood == "idle" and str(r.get("social_act", "")) == "":
			tgt["panic"] = maxf(float(tgt["panic"]), clampf(dread_w * (0.14 if is_shiba else 0.34), 0.0, 0.42))
			if dread_w > 0.50:
				tgt["smirk"] *= (1.0 - dread_w * 0.65)
		var br_t := float(r.get("blank_relief_t", 0.0))
		if br_t > 0.0 and mood == "idle" and str(r.get("social_act", "")) == "":
			var br_env := sin(clampf(br_t / 1.05, 0.0, 1.0) * PI)
			if cid == "clucky":
				tgt["panic"] = maxf(float(tgt["panic"]), 0.28 * br_env)
				tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), 0.18 * br_env)
			elif cid == "don-porky" or cid == "madame-foxy":
				tgt["smirk"] = maxf(float(tgt["smirk"]), 0.74 * br_env)
			else:
				tgt["smirk"] = maxf(float(tgt["smirk"]), 0.16 * br_env)

		# 7. Multiplayer Voice Lip-Sync facial jaw_open blend with 21 rad/s syllable ripple (never fights shock!)
		var v_rms := float(r.get("voice_rms_cur", 0.0))
		if v_rms > 0.03 and float(tgt["shock"]) < 0.10:
			var talk_ripple := 0.68 + 0.32 * sin(elapsed * 21.0 + float(r.get("phase_off", 0.0)))
			tgt["jaw_open"] = maxf(float(tgt["jaw_open"]), clampf(v_rms * 0.48 * talk_ripple, 0.0, 0.46))

	# Blinking (suppressed when dead or wide-eyed in max shock; faster flutter under high dread)
	var suppress_blink := is_dead or float(tgt["shock"]) > 0.68
	var blink_dt := dt * (1.0 + float(r.get("dread_level", 0.0)) * 0.55)
	var natural_blink := _step_character_blink(r, blink_dt, suppress_blink)
	tgt["blink"] = maxf(natural_blink, social_blink_override)

	# Optional QA override
	var ov: Dictionary = r.get("expr_override", {})
	if not ov.is_empty():
		for k in EXPR_KEYS:
			if ov.has(k):
				tgt[k] = float(ov[k])

	# Hard structural anti-stacking budget: NEVER allow shock + jaw_open to double-stack downward!
	if float(tgt["shock"]) > 0.05 and not ov.has("jaw_open"):
		tgt["jaw_open"] = minf(float(tgt["jaw_open"]), maxf(0.0, 0.22 - float(tgt["shock"]) * 0.45))

	# Smooth asymmetric blending: crisp attack, calm settle
	for k in EXPR_KEYS:
		var cv := float(cur.get(k, 0.0))
		var tv := clampf(float(tgt.get(k, 0.0)), 0.0, 1.0)
		var attack_spd := 16.0 if (k == "blink" or k == "grip_r") else (13.0 if k in ["shock", "panic", "dead"] else 8.5)
		var settle_spd := 12.0 if (k == "blink" or k == "grip_r") else 5.2
		var spd := attack_spd if tv >= cv else settle_spd
		cur[k] = lerpf(cv, tv, 1.0 - exp(-dt * spd))

	_apply_blend_values(r["blends"], cur)

func _tick_character(pid: String, r: Dictionary, dt: float) -> void:
	if float(r["speech_timer"]) > 0.0:
		r["speech_timer"] = float(r["speech_timer"]) - dt
		if float(r["speech_timer"]) <= 0.0:
			r["speech"].visible = false

	var skel: Skeleton3D = r["skel"]
	var bones: Dictionary = r["bones"]
	var rim: OmniLight3D = r["rim"]
	var root: Node3D = r["root"]
	var has_chest := bones.has("Chest")
	var has_legs := bool(r.get("has_legs", false))
	var seat_base_pos: Vector3 = r.get("seat_base_pos", Vector3.ZERO)
	var off: float = float(r["phase_off"])
	var cid: String = str(r["cid"])

	if r["mood"] == "dead":
		if bool(r.get("dead_settled", false)) and float(r.get("dead_t", 0.0)) >= 1.0 and float(r.get("dead_delay", 0.0)) <= 0.0 and float(r.get("dead_settled_side", 0.0)) == float(r.get("dead_side_sign", -1.0)):
			return
		r["dead_settled"] = false
		_tick_character_expressions(pid, r, dt)
		if str(r.get("social_act", "")) != "":
			_cancel_ai_social(pid)
		var char_fwd_d := root.global_transform.basis.z.normalized()
		var char_left_d := root.global_transform.basis.x.normalized()
		var side_sign: float = float(r.get("dead_side_sign", -1.0))
		var ci: Node3D = r.get("char_inst", null)

		# Shared Phase 1 recoil apex pose so Phase 1 -> Phase 2 transition is 100% continuous (ZERO 1-frame bone snaps!)
		var snap := float(r.get("shot_snap", 1.0))
		var rec_spine_x := -0.10 * snap
		var rec_chest_x := -0.15 * snap
		var rec_spine_z := 0.08 * snap
		var rec_chest_z := 0.10 * snap
		var rec_neck := Vector3(-0.16 * snap, 0.18 * snap, 0.12 * snap)
		var rec_head := Vector3(-0.30 * snap, 0.32 * snap, 0.22 * snap)
		var rec_jaw := 0.15 * snap
		var rec_sh_r := Vector3(-0.08 * snap, 0.0, 0.14 * snap)
		var rec_sh_l := Vector3(-0.04 * snap, 0.0, -0.08 * snap)
		var rest_r_d := _get_seated_rest_wrist(r, "R")
		var rest_l_d := _get_seated_rest_wrist(r, "L")
		var start_r_d: Vector3 = r.get("dead_start_rw_skel", r.get("last_rw_skel", rest_r_d))
		var start_l_d: Vector3 = r.get("dead_start_lw_skel", rest_l_d)
		var recoil_rw_apex := start_r_d + Vector3(-0.065 * snap, 0.075 * snap, 0.025 * snap)
		recoil_rw_apex.y = maxf(recoil_rw_apex.y, _get_rim_min_skel_y(r, 0.935))
		var recoil_lw_apex := start_l_d + Vector3(0.045 * snap, 0.070 * snap, 0.015 * snap)
		recoil_lw_apex.y = maxf(recoil_lw_apex.y, _get_rim_min_skel_y(r, 0.935))

		var d_delay: float = float(r.get("dead_delay", 0.0))
		if d_delay > 0.0:
			var d_dur := maxf(0.01, float(r.get("dead_delay_dur", 0.22)))
			r["dead_delay"] = maxf(0.0, d_delay - dt)
			var p1_u := clampf(1.0 - float(r["dead_delay"]) / d_dur, 0.0, 1.0)
			# Explosive kick-back in first 0.09s, then brief stunned hang at apex losing muscle tone
			var kick_env := (1.0 - pow(1.0 - p1_u / 0.42, 3.0)) if p1_u < 0.42 else lerpf(1.0, 0.92, (p1_u - 0.42) / 0.58)
			if ci != null:
				ci.position = seat_base_pos + Vector3(0.018 * kick_env, 0.012 * kick_env, -0.028 * kick_env)
			if has_legs:
				_apply_seated_legs(skel, bones, cid, 0.0)
			if has_chest:
				_set_bone_euler(skel, bones, "Hips", Vector3(0.0, 0.0, 0.02 * kick_env))
				_set_bone_euler(skel, bones, "Spine", Vector3(rec_spine_x * kick_env, 0.0, rec_spine_z * kick_env))
				_set_bone_euler(skel, bones, "Chest", Vector3(rec_chest_x * kick_env, 0.0, rec_chest_z * kick_env))
			else:
				_set_bone_euler(skel, bones, "Spine", Vector3((rec_spine_x + rec_chest_x) * kick_env, 0.0, (rec_spine_z + rec_chest_z) * kick_env))
			_set_bone_euler(skel, bones, "Neck", rec_neck * kick_env)
			_set_bone_euler(skel, bones, "Head", rec_head * kick_env)
			_set_bone_euler(skel, bones, "Jaw", Vector3(rec_jaw * kick_env, 0.0, 0.0))
			_set_bone_skeleton_euler(skel, bones, "Ear_L", Vector3(-0.22 * kick_env, 0.0, -0.26 * kick_env))
			_set_bone_skeleton_euler(skel, bones, "Ear_R", Vector3(-0.22 * kick_env, 0.0, 0.26 * kick_env))
			_set_bone_skeleton_euler(skel, bones, "Comb", Vector3(-0.28 * kick_env, 0.0, 0.24 * kick_env))
			_set_bone_skeleton_euler(skel, bones, "Shoulder_R", rec_sh_r * kick_env)
			_set_bone_skeleton_euler(skel, bones, "Shoulder_L", rec_sh_l * kick_env)
			if has_legs:
				var cur_rw := start_r_d.lerp(recoil_rw_apex, kick_env)
				var cur_lw := start_l_d.lerp(recoil_lw_apex, kick_env)
				_solve_arm_ik(skel, bones, "R", cur_rw, 1.0, Vector3(-0.80, -0.46, 0.24))
				_solve_arm_ik(skel, bones, "L", cur_lw, 1.0, Vector3(0.80, -0.46, 0.24))
			else:
				_set_bone_skeleton_euler(skel, bones, "UpperArm_R", Vector3(-0.22 * kick_env, 0.0, -0.14 * kick_env))
				_set_bone_euler(skel, bones, "ForeArm_R", Vector3.ZERO)
			rim.light_energy = lerpf(2.5, 1.9, p1_u)
			return

		# Phase 2 (0.22-0.78s): Gravity takes over -> accelerating collapse onto the green felt!
		# Phase 3 (0.78-0.98s): Damped upward-only thud bounce -> completely limp resting dead pose on TABLE_Y=0.90!
		r["dead_t"] = minf(1.0, float(r["dead_t"]) + dt * 1.32)
		var raw: float = float(r["dead_t"])
		var fall_u := clampf(raw / 0.74, 0.0, 1.0)
		var g := pow(fall_u, 2.35)
		var head_g := pow(fall_u, 1.90) # Slight limp head-turn lead/drag for organic weight
		var arm_g := pow(fall_u, 1.75)

		# Revolver slips from limp hand early during Phase 2 and clatters cleanly onto the felt beside right hand!
		if raw >= 0.22 and _revolver_attached_pid == pid and not bool(r.get("dead_gun_dropped", false)):
			r["dead_gun_dropped"] = true
			var drop_local := Vector3(-0.38 if side_sign > 0.0 else -0.46, TABLE_Y + 0.026 - root.position.y, 0.68)
			var drop_pos := root.to_global(drop_local)
			drop_pos.y = TABLE_Y + 0.026
			var drop_r := Vector2(drop_pos.x, drop_pos.z).length()
			if drop_r > 1.04:
				var scl := 1.04 / drop_r
				drop_pos.x *= scl
				drop_pos.z *= scl
			_detach_revolver_to_world()
			revolver.visible = true
			revolver.position = drop_pos
			revolver.rotation = Vector3(0.0, root.rotation.y + side_sign * 0.55 + 0.35, PI * 0.5)
			if revolver.has_method("set_table_rest"):
				revolver.call("set_table_rest", true)
			trigger_table_jolt(0.28)

		# Per-character anatomically calibrated slump onto TABLE_Y=0.900 green felt!
		# Every character's cheek/side of head lands squarely inside TABLE_FELT_R (1.138m) at head_min_y ~ 0.90-0.93m,
		# with ZERO torso/belly rim clipping and ZERO skull-through-table clipping!
		var dead_z_slide := 0.18
		var dead_y_lift := 0.035
		var dead_x_shift := 0.028
		var hips_pitch_t := 0.10
		var spine_pitch_t := 0.38
		var chest_pitch_t := 0.58
		var dead_side_roll := 0.07
		var neck_pitch_t := 0.12
		var head_pitch_t := 0.04
		var head_yaw_t := 1.12
		var head_roll_t := -0.22
		var wr_world_y := TABLE_Y + 0.052
		var wr_face_x := 0.42
		var wr_face_z := 0.64
		var wr_back_x := 0.34
		var wr_back_z := 0.62

		match cid:
			"don-porky":
				# Chunky mob boss: belly stays cleanly outside mahogany rim while broad upper chest & heavy head fold OVER rim onto felt!
				dead_z_slide = -0.010
				dead_y_lift = 0.062
				dead_x_shift = 0.016
				hips_pitch_t = 0.00
				spine_pitch_t = 0.18
				chest_pitch_t = 0.83
				dead_side_roll = 0.025
				neck_pitch_t = 0.14
				head_pitch_t = 0.01
				head_yaw_t = 1.12
				head_roll_t = -0.12
				wr_world_y = TABLE_Y + 0.095
				wr_face_x = 0.48
				wr_face_z = 0.54
				wr_back_x = 0.42
				wr_back_z = 0.52
			"clucky":
				# Tall slender rooster (rest Hips sit 8cm back): slides forward off backrest and folds cleanly onto the green felt!
				dead_z_slide = 0.112
				dead_y_lift = 0.072
				dead_x_shift = 0.018
				hips_pitch_t = 0.02
				spine_pitch_t = 0.27
				chest_pitch_t = 0.53
				dead_side_roll = 0.05
				neck_pitch_t = 0.12
				head_pitch_t = -0.01
				head_yaw_t = 1.14
				head_roll_t = -0.16
				wr_world_y = TABLE_Y + 0.080
				wr_face_x = 0.38
				wr_face_z = 0.60
				wr_back_x = 0.30
				wr_back_z = 0.58
			"madame-foxy":
				# Graceful slender fox: slides smoothly forward so chest clears mahogany rim and cheek/snout rests squarely on felt!
				dead_z_slide = 0.062
				dead_y_lift = 0.062
				dead_x_shift = 0.018
				hips_pitch_t = 0.02
				spine_pitch_t = 0.27
				chest_pitch_t = 0.69
				dead_side_roll = 0.05
				neck_pitch_t = 0.15
				head_pitch_t = 0.03
				head_yaw_t = 1.12
				head_roll_t = -0.16
				wr_world_y = TABLE_Y + 0.068
				wr_face_x = 0.36
				wr_face_z = 0.58
				wr_back_x = 0.28
				wr_back_z = 0.56
			"deadpan-shiba":
				# Compact boxy detective with big head: pitches forward cleanly over rim so cheek/ear flops squarely onto the green felt!
				dead_z_slide = 0.100
				dead_y_lift = 0.174
				dead_x_shift = 0.018
				hips_pitch_t = 0.03
				spine_pitch_t = 0.25
				chest_pitch_t = 0.69
				dead_side_roll = 0.05
				neck_pitch_t = 0.20
				head_pitch_t = 0.06
				head_yaw_t = 1.16
				head_roll_t = -0.16
				wr_world_y = TABLE_Y + 0.066
				wr_face_x = 0.40
				wr_face_z = 0.60
				wr_back_x = 0.32
				wr_back_z = 0.58

		var bounce_up := 0.0
		var arm_bounce_y := 0.0
		if raw >= 0.74:
			if not bool(r.get("dead_thud_done", false)):
				r["dead_thud_done"] = true
				screen_shake = maxf(screen_shake, 0.052)
				trigger_table_jolt(0.82)
				_impulse_lamp_sway(0.26 * side_sign, 0.14)
				add_camera_trauma(0.36, -0.022, 0.016 * side_sign)
				spawn_table_dust_puff(root.to_global(Vector3(side_sign * 0.04, TABLE_Y + 0.015 - root.position.y, 0.56)), 1.08)
			var bu := clampf((raw - 0.74) / 0.26, 0.0, 1.0)
			# Strictly upward damped rebound off the table surface (NEVER pushes head below felt!)
			bounce_up = sin(bu * PI) * pow(1.0 - bu, 1.45) * 0.072
			arm_bounce_y = sin(bu * PI) * pow(1.0 - bu, 1.50) * 0.016

		# Continuous position slide from Phase 1 recoil apex (0.92) -> Phase 3 slumped on table
		var apex_pos_off := Vector3(0.018 * 0.92, 0.012 * 0.92, -0.028 * 0.92)
		var goal_pos_off := Vector3(side_sign * dead_x_shift, dead_y_lift, dead_z_slide)
		var cur_pos_off := apex_pos_off.lerp(goal_pos_off, g)
		if ci != null:
			ci.position = seat_base_pos + cur_pos_off
		if has_legs:
			_apply_seated_legs(skel, bones, cid, g)

		var eff_hips_p := lerpf(0.0, hips_pitch_t, g)
		var eff_spine_p := lerpf(rec_spine_x * 0.92, spine_pitch_t, g) - bounce_up * 0.45
		var eff_chest_p := lerpf(rec_chest_x * 0.92, chest_pitch_t, g) - bounce_up * 0.55
		var eff_hips_z := lerpf(0.02 * 0.92, side_sign * dead_side_roll * 0.35, g)
		var eff_spine_z := lerpf(rec_spine_z * 0.92, side_sign * dead_side_roll * 0.65, g)
		var eff_chest_z := lerpf(rec_chest_z * 0.92, side_sign * dead_side_roll * 0.70, g)

		if has_chest:
			_set_bone_euler(skel, bones, "Hips", Vector3(eff_hips_p, 0.0, eff_hips_z))
			_set_bone_euler(skel, bones, "Spine", Vector3(eff_spine_p, side_sign * 0.04 * g, eff_spine_z))
			_set_bone_euler(skel, bones, "Chest", Vector3(eff_chest_p, side_sign * 0.05 * g, eff_chest_z))
		else:
			_set_bone_euler(skel, bones, "Spine", Vector3(eff_spine_p + eff_chest_p, side_sign * 0.06 * g, eff_spine_z + eff_chest_z))

		var eff_neck := (rec_neck * 0.92).lerp(Vector3(neck_pitch_t, side_sign * 0.36, side_sign * -0.10), head_g)
		eff_neck.x -= bounce_up * 0.25
		var eff_head := (rec_head * 0.92).lerp(Vector3(head_pitch_t, side_sign * head_yaw_t, side_sign * head_roll_t), head_g)
		eff_head.x -= bounce_up * 0.30
		_set_bone_euler(skel, bones, "Neck", eff_neck)
		_set_bone_euler(skel, bones, "Head", eff_head)
		_set_bone_euler(skel, bones, "Jaw", Vector3(lerpf(rec_jaw * 0.92, 0.16, head_g), 0.0, side_sign * 0.04 * g))

		# Limp drooping ears & comb settle onto the tabletop with secondary bounce
		var ear_flop := head_g
		_set_bone_skeleton_euler(skel, bones, "Ear_L", Vector3(lerpf(-0.22 * 0.92, 0.34, ear_flop) - bounce_up * 0.8, 0.0, lerpf(-0.26 * 0.92, 0.42, ear_flop)))
		_set_bone_skeleton_euler(skel, bones, "Ear_R", Vector3(lerpf(-0.22 * 0.92, 0.34, ear_flop) - bounce_up * 0.8, 0.0, lerpf(0.26 * 0.92, -0.42, ear_flop)))
		_set_bone_skeleton_euler(skel, bones, "Comb", Vector3(lerpf(-0.28 * 0.92, 0.30, ear_flop) - bounce_up * 1.1, 0.0, lerpf(0.24 * 0.92, side_sign * 0.44, ear_flop)))

		# Shoulders droop forward & limply downward as muscle tone leaves the torso
		_set_bone_skeleton_euler(skel, bones, "Shoulder_R", (rec_sh_r * 0.92).lerp(Vector3(0.16, 0.0, -0.10), g))
		_set_bone_skeleton_euler(skel, bones, "Shoulder_L", (rec_sh_l * 0.92).lerp(Vector3(0.16, 0.0, 0.10), g))

		if has_legs:
			# World-space calibrated limp arm placement ON the green felt (invariant to ci.position slide/lift!)
			# Asymmetrical natural sprawl: the arm on the face-facing side sprawls slightly wider so snout has clean space!
			var cur_ci_pos := seat_base_pos + cur_pos_off
			var r_is_face_side := (side_sign < 0.0)
			var rx_root := -(wr_face_x if r_is_face_side else wr_back_x)
			var rz_root := (wr_face_z if r_is_face_side else wr_back_z)
			var lx_root := (wr_back_x if r_is_face_side else wr_face_x)
			var lz_root := (wr_back_z if r_is_face_side else wr_face_z)
			var goal_r_skel := Vector3(rx_root - cur_ci_pos.x, (wr_world_y + arm_bounce_y) - root.position.y - cur_ci_pos.y, rz_root - cur_ci_pos.z)
			var goal_l_skel := Vector3(lx_root - cur_ci_pos.x, (wr_world_y + arm_bounce_y) - root.position.y - cur_ci_pos.y, lz_root - cur_ci_pos.z)
			var rw_dead := recoil_rw_apex.lerp(goal_r_skel, arm_g)
			var lw_dead := recoil_lw_apex.lerp(goal_l_skel, arm_g)
			_solve_arm_ik(skel, bones, "R", rw_dead, 1.0, Vector3(-0.94, 0.24, 0.10))
			_solve_arm_ik(skel, bones, "L", lw_dead, 1.0, Vector3(0.94, 0.24, 0.10))

			# Relaxed, slightly splayed palm-down limp hand bases (NOT robotic parallel flippers!)
			var r_yaw := 0.34 if r_is_face_side else -0.22
			var l_yaw := 0.22 if r_is_face_side else -0.34
			var r_fwd_w := char_fwd_d.rotated(Vector3.UP, r_yaw).normalized()
			var r_left_w := Vector3.UP.cross(r_fwd_w).normalized()
			var palm_r_w := Basis(r_left_w, Vector3.UP, r_fwd_w).orthonormalized()
			var l_fwd_w := char_fwd_d.rotated(Vector3.UP, l_yaw).normalized()
			var l_left_w := Vector3.UP.cross(l_fwd_w).normalized()
			var palm_l_w := Basis(l_left_w, Vector3.UP, l_fwd_w).orthonormalized()
			_aim_hand_bone_side(skel, bones, "R", _palm_down_hand_local_basis(), palm_r_w, 1.0)
			_aim_hand_bone_side(skel, bones, "L", _palm_down_hand_l_local_basis(), palm_l_w, 1.0)
		else:
			var dead_arm_pitch := -0.26 if has_chest else -0.88
			_set_bone_skeleton_euler(skel, bones, "UpperArm_R", Vector3(dead_arm_pitch * g, 0.14 * g, -0.22 * g))
			_set_bone_euler(skel, bones, "ForeArm_R", Vector3(-0.16 * g, 0.06 * g, 0.14 * g))
			_set_bone_euler(skel, bones, "Hand_R", Vector3(0.12 * g, 0.0, 0.0))
			_set_bone_skeleton_euler(skel, bones, "UpperArm_L", Vector3(dead_arm_pitch * g, -0.14 * g, 0.22 * g))
			_set_bone_euler(skel, bones, "ForeArm_L", Vector3(-0.16 * g, -0.06 * g, -0.14 * g))
			_set_bone_euler(skel, bones, "Hand_L", Vector3(0.12 * g, 0.0, 0.0))
		rim.light_energy = lerpf(1.9, 0.24, g)
		if raw >= 1.0 and d_delay <= 0.0 and float(r["speech_timer"]) <= 0.0 and _revolver_attached_pid != pid:
			var expr_c: Dictionary = r.get("expr_cur", {})
			if float(expr_c.get("dead", 0.0)) >= 0.98:
				r["dead_settled"] = true
				r["dead_settled_side"] = side_sign
		return

	r["dead_settled"] = false

	if has_legs:
		_apply_seated_legs(skel, bones, cid, 0.0)

	# Process staggered live-shot flinch & blank-click bystander relief timers!
	var fl_delay := float(r.get("flinch_delay", 0.0))
	if fl_delay > 0.0:
		fl_delay = maxf(0.0, fl_delay - dt)
		r["flinch_delay"] = fl_delay
		if fl_delay <= 0.0:
			set_mood(pid, "flinch_nearby", 1.35)
	var br_delay := float(r.get("blank_relief_delay", 0.0))
	if br_delay > 0.0:
		br_delay = maxf(0.0, br_delay - dt)
		r["blank_relief_delay"] = br_delay
		if br_delay <= 0.0:
			r["blank_relief_t"] = 1.05
			_trigger_character_blink(r, 0.18)
	var br_t := float(r.get("blank_relief_t", 0.0))
	if br_t > 0.0:
		br_t = maxf(0.0, br_t - dt)
		r["blank_relief_t"] = br_t

	r["cur_mood_time"] = float(r.get("cur_mood_time", 0.0)) + dt
	if float(r["mood_timer"]) > 0.0:
		r["mood_timer"] = float(r["mood_timer"]) - dt
		if float(r["mood_timer"]) <= 0.0:
			r["mood"] = "idle"
			r["cur_mood_time"] = 0.0

	if float(r.get("price_react_cd", 0.0)) > 0.0:
		r["price_react_cd"] = maxf(0.0, float(r["price_react_cd"]) - dt)

	var mt: float = float(r["cur_mood_time"])
	var social_act: String = str(r.get("social_act", ""))
	if social_act != "" and str(r["mood"]) == "roulette":
		_cancel_ai_social(pid)
		social_act = ""

	# --- GROUNDED, CHARISMATIC BASELINE + CONTINUOUS DREAD LAYER (Low Chips / High Roulette Odds) ---
	var dread := float(r.get("dread_level", 0.0))
	var breath_hz := float(r.get("breath_hz", 0.27)) * lerpf(1.0, 1.50, dread)
	var breath_amp := float(r.get("breath_amp", 0.016)) * lerpf(1.0, 1.32, dread)
	var breath_phase := elapsed * breath_hz * TAU + off
	var breath := sin(breath_phase) * breath_amp

	var target_spine_x := breath
	var target_spine_y := 0.0
	var target_spine_z := 0.0
	var target_stretch := 1.0
	var target_arm_raise := 0.0
	var target_arm_slam := 0.0
	var target_arm_point := 0.0
	var target_shoulder_lift := 0.0
	var target_head_roll := 0.0
	var mood_extra_yaw := 0.0
	var mood_extra_pitch := 0.0

	# Layer subtle dread tension when chips < rent_amount or facing high roulette odds!
	if dread > 0.20 and social_act == "" and r["mood"] != "roulette":
		target_spine_x += 0.045 * dread
		target_shoulder_lift += 0.075 * dread
		var shiver := sin(elapsed * 29.0 + off) * 0.005 * dread
		target_spine_z += shiver * 0.65
		target_head_roll += shiver

	# Layer visible blank-click bystander relief exhale!
	if br_t > 0.0 and r["mood"] == "idle" and social_act == "":
		var br_env := sin(clampf(br_t / 1.05, 0.0, 1.0) * PI)
		target_spine_x -= 0.085 * br_env
		target_shoulder_lift -= 0.11 * br_env
		mood_extra_pitch += (0.09 if cid == "clucky" else -0.05) * br_env
		target_head_roll += (-0.07 if cid == "madame-foxy" else 0.06) * br_env

	# Rock-steady relaxed arms resting naturally near the table rim (ZERO fidgeting!)
	var arm_l_extra := Vector3(-0.02, 0.04, 0.02)
	var forearm_l_extra := Vector3(-0.03, 0.0, 0.03)
	var arm_r_extra := Vector3(-0.02, -0.04, -0.02)
	var forearm_r_extra := Vector3(-0.03, 0.0, -0.03)
	var hand_l_extra := Vector3(0.03, 0.0, 0.0)
	var hand_r_extra := Vector3(0.03, 0.0, 0.0)

	# Distinctive charismatic resting silhouettes per character
	match cid:
		"don-porky":
			# Imposing mob-boss poise: upright chest, subtle confident chin-up, grounded broad arms
			arm_l_extra = Vector3(-0.03, 0.06, -0.02)
			arm_r_extra = Vector3(-0.03, -0.06, 0.02)
			target_spine_x -= 0.035
			mood_extra_pitch -= 0.025
		"clucky":
			# Frozen wide-eyed paranoid stillness: slightly hunched forward watchful posture
			arm_l_extra = Vector3(-0.04, 0.08, 0.03)
			arm_r_extra = Vector3(-0.04, -0.08, -0.03)
			target_spine_x += 0.045
			target_shoulder_lift += 0.045
		"madame-foxy":
			# Velvety feline poise: subtle signature head tilt & graceful asymmetrical left forearm
			arm_l_extra = Vector3(-0.05, 0.10, 0.03)
			forearm_l_extra = Vector3(-0.11, 0.0, 0.09)
			arm_r_extra = Vector3(-0.03, -0.05, -0.02)
			target_head_roll = -0.055
		"deadpan-shiba":
			# Ultra-stoic deadpan stillness: rock-steady detective presence
			arm_l_extra = Vector3(-0.01, 0.03, 0.02)
			arm_r_extra = Vector3(-0.01, -0.03, -0.02)
			target_spine_x += 0.02

	# --- 20% DELIBERATE STORYTELLING ACTING BEATS (Hold the Pose — ZERO wobble during hold!) ---
	r["idle_expr_smirk"] = 0.0
	r["idle_expr_angry"] = 0.0
	r["idle_expr_panic"] = 0.0
	var idle_act := str(r.get("idle_act", "none"))
	if r["mood"] == "idle" and social_act == "" and idle_act != "none":
		var act_t := float(r.get("idle_act_t", 0.0))
		var t_in := float(r.get("idle_act_in", 0.55))
		var t_hold := float(r.get("idle_act_hold", 1.80))
		var t_out := float(r.get("idle_act_out", 0.65))
		var act_dir := float(r.get("idle_act_dir", 1.0))
		var env := _trapezoid_beat(act_t, t_in, t_hold, t_out)

		match idle_act:
			"boss_chin_raise":
				# Don Porky: heavy slow chin-raise + smug half-smile staring down his nose (HELD steady 2.2s!)
				target_spine_x -= 0.075 * env
				mood_extra_pitch -= 0.145 * env
				target_head_roll += 0.075 * act_dir * env
				r["idle_expr_smirk"] = 0.68 * env
			"boss_lean_box":
				# Don Porky: slow deliberate lean-in eyeing the mystery box (HELD steady 1.85s!)
				target_spine_x += 0.14 * env
				mood_extra_pitch += 0.10 * env
				target_head_roll += 0.06 * act_dir * env
				arm_l_extra += Vector3(-0.08 * env, 0.04 * env, 0.0)
				arm_r_extra += Vector3(-0.08 * env, -0.04 * env, 0.0)
				r["idle_expr_angry"] = 0.28 * env
				r["idle_expr_smirk"] = 0.42 * env
			"clucky_double_take":
				# Clucky: frozen stillness -> ONE crisp head-turn double-take to a neighbor (HELD frozen 1.45s + 1 sharp blink!) -> snaps cleanly back!
				mood_extra_yaw += act_dir * 0.46 * env
				target_head_roll += -act_dir * 0.09 * env
				target_stretch = 1.0 + 0.10 * env
				target_shoulder_lift += 0.09 * env
				r["idle_expr_panic"] = 0.44 * env
				if act_t >= (t_in + t_hold * 0.48) and not bool(r.get("idle_act_blink_done", false)):
					r["idle_act_blink_done"] = true
					_trigger_character_blink(r, 0.11)
			"clucky_box_peer":
				# Clucky: slow cautious neck-crane peering suspiciously at the mystery box (HELD steady 1.6s!)
				target_spine_x += 0.12 * env
				target_stretch = 1.0 + 0.13 * env
				mood_extra_pitch += 0.11 * env
				target_head_roll += 0.12 * act_dir * env
				r["idle_expr_panic"] = 0.30 * env
			"foxy_feline_smirk":
				# Madame Foxy: velvety slow 12-deg head tilt + languid slow blink + piercing smug side-eye smirk HELD steady 2.4s!
				target_spine_x -= 0.045 * env
				target_head_roll += -0.155 * env # combined with -0.055 rest = ~12 deg feline tilt
				mood_extra_yaw += act_dir * 0.16 * env
				r["idle_expr_smirk"] = 0.84 * env
				if act_t >= (t_in + 0.22) and not bool(r.get("idle_act_blink_done", false)):
					r["idle_act_blink_done"] = true
					_trigger_character_blink(r, 0.34)
			"foxy_lean_poise":
				# Madame Foxy: graceful poised lean-in sizing up the table (HELD steady 2.0s!)
				target_spine_x += 0.10 * env
				target_head_roll += 0.15 * env
				forearm_l_extra += Vector3(-0.08 * env, 0.0, 0.04 * env)
				r["idle_expr_smirk"] = 0.66 * env
			"shiba_heavy_sigh":
				# Deadpan Shiba: ultra-stoic stillness -> single slow 1.1s inhale rise -> slow 1.4s tired slump -> back to stone stillness!
				if act_t < 1.10:
					var inh := _ease_in_out_cubic(act_t / 1.10)
					target_spine_x -= 0.068 * inh
					target_shoulder_lift += 0.11 * inh
					mood_extra_pitch -= 0.065 * inh
				elif act_t < 1.35:
					# Brief held breath at top
					target_spine_x -= 0.068
					target_shoulder_lift += 0.11
					mood_extra_pitch -= 0.065
				elif act_t < 2.75:
					# Slow 1.4s tired slump
					var s := _ease_in_out_cubic((act_t - 1.35) / 1.40)
					target_spine_x += lerpf(-0.068, 0.085, s)
					target_shoulder_lift += lerpf(0.11, -0.045, s)
					mood_extra_pitch += lerpf(-0.065, 0.105, s)
					if s >= 0.20 and not bool(r.get("idle_act_blink_done", false)):
						r["idle_act_blink_done"] = true
						_trigger_character_blink(r, 0.32)
				else:
					# Smooth return to stone stillness
					var s := _ease_in_out_cubic(clampf((act_t - 2.75) / 0.70, 0.0, 1.0))
					target_spine_x += lerpf(0.085, 0.0, s)
					target_shoulder_lift += lerpf(-0.045, 0.0, s)
					mood_extra_pitch += lerpf(0.105, 0.0, s)
			"shiba_cold_glance":
				# Deadpan Shiba: slow silent turn sizing up a rival -> steady hold -> slow turn back
				mood_extra_yaw += act_dir * 0.34 * env

	# --- PER-SEAT AUTONOMOUS MICRO-LIFE STATE MACHINE (Rich Micro-Expressions & Micro-Actions!) ---
	# Only runs when alive, seated at table, idle, no active emote/gun/box/global beat, staggered 3.5-7.5s per seat!
	r["_micro_expr_smirk"] = 0.0
	r["_micro_expr_angry"] = 0.0
	r["_micro_expr_panic"] = 0.0
	r["_micro_expr_jaw"] = 0.0
	r["_micro_expr_blink"] = 0.0
	r["_micro_ear_l_extra"] = Vector3.ZERO
	r["_micro_ear_r_extra"] = Vector3.ZERO
	r["_micro_comb_extra"] = Vector3.ZERO
	var micro_can_run: bool = (
		_stage_preset == StagePreset.SEATED_FPS
		and not is_title_mode
		and str(r.get("mood", "")) == "idle"
		and social_act == ""
		and idle_act == "none"
		and _revolver_attached_pid != pid
		and not _any_roulette
		and not hold_roulette_visuals
		and pid != snipe_highlight_id
	)
	var micro_kind := str(r.get("_micro_act_kind", ""))
	if not micro_can_run:
		if micro_kind != "":
			r["_micro_act_kind"] = ""
			r["_micro_act_t"] = 0.0
			r["_micro_act_dur"] = 0.0
			r["_micro_act_timer"] = randf_range(3.5, 7.5)
			micro_kind = ""
	else:
		if micro_kind != "":
			var ma_t := float(r.get("_micro_act_t", 0.0)) + dt
			var ma_dur := maxf(0.4, float(r.get("_micro_act_dur", 2.4)))
			r["_micro_act_t"] = ma_t
			if ma_t >= ma_dur:
				r["_micro_act_last"] = micro_kind
				r["_micro_act_kind"] = ""
				r["_micro_act_t"] = 0.0
				r["_micro_act_dur"] = 0.0
				r["_micro_act_timer"] = randf_range(3.5, 7.5)
				micro_kind = ""
		else:
			var ma_cd := float(r.get("_micro_act_timer", 4.5)) - dt
			if ma_cd <= 0.0:
				var picked := _pick_seated_micro_act(cid, r)
				micro_kind = str(picked["kind"])
				r["_micro_act_kind"] = micro_kind
				r["_micro_act_t"] = 0.0
				r["_micro_act_dur"] = float(picked["dur"])
				r["_micro_act_dir"] = -1.0 if randf() < 0.5 else 1.0
				r["_micro_act_ev1"] = false
				r["_micro_act_ev2"] = false
			else:
				r["_micro_act_timer"] = ma_cd

	var micro_snap := false
	var micro_focus_box := false
	var micro_focus_player := false
	if micro_kind != "":
		var ma_t := float(r.get("_micro_act_t", 0.0))
		var ma_dur := maxf(0.4, float(r.get("_micro_act_dur", 2.4)))
		var ma_dir := float(r.get("_micro_act_dir", 1.0))
		var ma_env := _trapezoid_beat(ma_t, ma_dur * 0.22, ma_dur * 0.54, ma_dur * 0.24)
		match micro_kind:
			# --- Don Porky (猪老大) ---
			"shades_peer":
				# Tilts head down & peeks slyly over his round sunglasses at the player or box, slight smirk
				micro_focus_player = (ma_dir > 0.0)
				micro_focus_box = (ma_dir <= 0.0)
				target_spine_x += 0.075 * ma_env
				mood_extra_pitch += 0.165 * ma_env
				target_head_roll += 0.09 * ma_dir * ma_env
				r["_micro_expr_smirk"] = 0.72 * ma_env
				r["_micro_expr_blink"] = 0.22 * ma_env
			"belly_pat_smug":
				# Satisfied slow lean-back & smug jaw/snout wiggle + chest puff (strictly clear of backrest!)
				var wiggle := sin(ma_t * 4.2 * TAU) * ma_env
				target_spine_x -= 0.115 * ma_env
				target_shoulder_lift += 0.095 * ma_env
				mood_extra_pitch -= 0.105 * ma_env
				target_head_roll += 0.06 * ma_dir * ma_env
				r["_micro_expr_smirk"] = 0.86 * ma_env
				r["_micro_expr_jaw"] = clampf((0.06 + 0.08 * (0.5 + 0.5 * wiggle)) * ma_env, 0.0, 0.16)
			"table_finger_drum":
				# Impatient rhythmic right-hand fingers tapping on the felt near his chips (hand IK driven below!)
				target_spine_x += 0.045 * ma_env
				mood_extra_yaw += 0.14 * ma_dir * ma_env
				target_head_roll += 0.05 * ma_dir * ma_env
				r["_micro_expr_angry"] = 0.34 * ma_env
				r["_micro_expr_smirk"] = 0.32 * ma_env
			"glint_grin":
				# Wide cheeky grin + subtle ear perk when holding high chips or watching a bid
				target_spine_x -= 0.055 * ma_env
				mood_extra_pitch -= 0.085 * ma_env
				target_head_roll += 0.08 * ma_dir * ma_env
				r["_micro_expr_smirk"] = 0.94 * ma_env
				r["_micro_expr_jaw"] = 0.14 * ma_env
				r["_micro_ear_l_extra"] = Vector3(-0.14 * ma_env, 0.0, -0.18 * ma_env)
				r["_micro_ear_r_extra"] = Vector3(-0.14 * ma_env, 0.0, 0.18 * ma_env)
			# --- Clucky (歪嘴鸡) ---
			"bird_dart_glance":
				# Snappy avian 2-step staccato head-jerks (left-pause-right-pause-forward) like a paranoid rooster!
				micro_snap = true
				target_stretch = 1.0 + 0.09 * ma_env
				target_shoulder_lift += 0.08 * ma_env
				r["_micro_expr_panic"] = 0.36 * ma_env
				if ma_t < 0.72:
					var s1 := _ease_in_out_cubic(clampf(ma_t / 0.12, 0.0, 1.0))
					mood_extra_yaw += 0.46 * ma_dir * s1
					target_head_roll += -0.12 * ma_dir * s1
					if ma_t >= 0.42 and not bool(r.get("_micro_act_ev1", false)):
						r["_micro_act_ev1"] = true
						_trigger_character_blink(r, 0.10)
				elif ma_t < 1.58:
					var s2 := _ease_in_out_cubic(clampf((ma_t - 0.72) / 0.13, 0.0, 1.0))
					mood_extra_yaw += lerpf(0.46 * ma_dir, -0.46 * ma_dir, s2)
					target_head_roll += lerpf(-0.12 * ma_dir, 0.12 * ma_dir, s2)
					if ma_t >= 1.20 and not bool(r.get("_micro_act_ev2", false)):
						r["_micro_act_ev2"] = true
						_trigger_character_blink(r, 0.10)
				else:
					var s3 := _ease_in_out_cubic(clampf((ma_t - 1.58) / 0.18, 0.0, 1.0))
					mood_extra_yaw += lerpf(-0.46 * ma_dir, 0.0, s3)
					target_head_roll += lerpf(0.12 * ma_dir, 0.0, s3)
			"nervous_neck_tuck":
				# Puffs comb/chest then nervously shrinks head slightly into shoulders while blinking rapidly!
				if ma_t < 0.65:
					var pu := _ease_in_out_cubic(ma_t / 0.65)
					target_stretch = 1.0 + 0.12 * pu
					target_spine_x -= 0.055 * pu
					mood_extra_pitch -= 0.08 * pu
					r["_micro_comb_extra"] = Vector3(-0.22 * pu, 0.0, 0.0)
				elif ma_t < 2.05:
					var tu := _trapezoid_beat(ma_t - 0.65, 0.22, 0.88, 0.30)
					target_stretch = 1.0 - 0.10 * tu
					target_shoulder_lift += 0.22 * tu
					target_spine_x += 0.065 * tu
					mood_extra_pitch += 0.09 * tu
					r["_micro_expr_panic"] = 0.50 * tu
					r["_micro_comb_extra"] = Vector3(0.16 * tu, 0.0, 0.08 * sin(ma_t * 16.0) * tu)
					if ma_t >= 0.96 and not bool(r.get("_micro_act_ev1", false)):
						r["_micro_act_ev1"] = true
						_trigger_character_blink(r, 0.10)
					if ma_t >= 1.42 and not bool(r.get("_micro_act_ev2", false)):
						r["_micro_act_ev2"] = true
						_trigger_character_blink(r, 0.10)
			"box_peek_snap":
				# Leans furtively ~15 deg forward toward the mystery box with narrowed eyes, then snaps guiltily upright!
				micro_focus_box = (ma_t < 1.48)
				if ma_t < 1.45:
					var lu := _trapezoid_beat(ma_t, 0.42, 0.95, 0.08)
					target_spine_x += 0.17 * lu
					target_stretch = 1.0 + 0.12 * lu
					mood_extra_pitch += 0.13 * lu
					target_head_roll += 0.11 * ma_dir * lu
					r["_micro_expr_blink"] = 0.38 * lu
					r["_micro_expr_angry"] = 0.34 * lu
					r["_micro_expr_panic"] = 0.24 * lu
				else:
					# Snaps guiltily bolt-upright!
					micro_snap = true
					var su := _trapezoid_beat(ma_t - 1.45, 0.10, 0.42, 0.38)
					target_spine_x -= 0.085 * su
					target_shoulder_lift += 0.18 * su
					mood_extra_pitch -= 0.07 * su
					r["_micro_expr_smirk"] = 0.42 * su
					r["_micro_expr_panic"] = 0.30 * su
					if not bool(r.get("_micro_act_ev1", false)):
						r["_micro_act_ev1"] = true
						_trigger_character_blink(r, 0.10)
			"comb_twitch_preen":
				# Quick comical head shake + beak nibble!
				micro_snap = true
				if ma_t < 0.95:
					var sh_e := _trapezoid_beat(ma_t, 0.12, 0.52, 0.31)
					var osc := sin((ma_t - 0.10) * 5.8 * TAU) * sh_e
					mood_extra_yaw += 0.28 * osc
					target_head_roll += 0.22 * osc
					r["_micro_comb_extra"] = Vector3(0.10 * sh_e, 0.0, 0.34 * osc)
					r["_micro_expr_blink"] = 0.48 * sh_e
				else:
					var nib_e := _trapezoid_beat(ma_t - 0.95, 0.14, 0.62, 0.34)
					var nib := 0.5 + 0.5 * sin((ma_t - 0.95) * 6.0 * TAU)
					mood_extra_pitch += 0.10 * nib_e
					r["_micro_expr_jaw"] = (0.04 + 0.14 * nib) * nib_e
					r["_micro_expr_smirk"] = 0.32 * nib_e
			# --- Madame Foxy (狐老板) ---
			"sly_side_eye":
				# Elegant head turn with asymmetric squint/smirk & slow playful ear-swivel
				mood_extra_yaw += 0.34 * ma_dir * ma_env
				target_head_roll += -0.14 * ma_env
				target_spine_x -= 0.04 * ma_env
				r["_micro_expr_smirk"] = 0.92 * ma_env
				r["_micro_expr_blink"] = 0.32 * ma_env
				var sw_l := sin(ma_t * 1.1 * TAU) * ma_env
				var sw_r := sin(ma_t * 1.1 * TAU - 0.95) * ma_env
				r["_micro_ear_l_extra"] = Vector3(0.14 * sw_l, 0.18 * ma_dir * ma_env, 0.16 * sw_l)
				r["_micro_ear_r_extra"] = Vector3(-0.10 * sw_r, -0.16 * ma_dir * ma_env, -0.14 * sw_r)
			"slow_wink":
				# Flirtatious slow wink / half-lidded eyelid dip + delicate chin tilt
				var wink_e := _trapezoid_beat(ma_t - 0.25, 0.42, 0.42, 0.52)
				mood_extra_pitch -= 0.08 * ma_env
				target_head_roll += -0.17 * ma_env
				mood_extra_yaw += 0.12 * ma_dir * ma_env
				r["_micro_expr_smirk"] = 0.94 * ma_env
				r["_micro_expr_blink"] = 0.84 * wink_e
			"poised_wrist_flourish":
				# Graceful forearm/wrist check near her whiskey glass & poised shoulder roll (hand IK driven below!)
				var roll_w := sin(ma_t * 0.95 * TAU) * ma_env
				target_spine_z += 0.045 * roll_w
				target_shoulder_lift += (0.05 + 0.04 * roll_w) * ma_env
				target_head_roll += -0.13 * ma_env
				mood_extra_yaw += -0.14 * ma_env
				r["_micro_expr_smirk"] = 0.78 * ma_env
			"ear_radar_flick":
				# Sharp, independent left/right fox ear flicks tracking whoever is talking or acting!
				var f_l := exp(-pow((ma_t - 0.55) / 0.16, 2.0))
				var f_r := exp(-pow((ma_t - 1.28) / 0.16, 2.0))
				var perk_both := _trapezoid_beat(ma_t - 1.55, 0.14, 0.26, 0.26)
				r["_micro_ear_l_extra"] = Vector3(-0.22 * f_l - 0.14 * perk_both, -0.26 * f_l, -0.34 * f_l - 0.12 * perk_both)
				r["_micro_ear_r_extra"] = Vector3(-0.22 * f_r - 0.14 * perk_both, 0.26 * f_r, 0.34 * f_r + 0.12 * perk_both)
				mood_extra_yaw += 0.16 * ma_dir * ma_env
				target_head_roll += -0.07 * ma_dir * ma_env
				r["_micro_expr_smirk"] = 0.58 * ma_env
			# --- Deadpan Shiba (柴探长) ---
			"shiba_head_tilt":
				# Iconic 18-22 deg (~0.35 rad) pure deadpan Shiba Inu head-tilt stare directly at player/box!
				micro_focus_player = (ma_dir > 0.0)
				micro_focus_box = (ma_dir <= 0.0)
				target_head_roll += 0.35 * ma_dir * ma_env
				target_spine_z += 0.032 * ma_dir * ma_env
				r["_micro_expr_blink"] = 0.16 * ma_env
				r["_micro_ear_l_extra"] = Vector3(0.0, 0.0, 0.12 * ma_dir * ma_env)
				r["_micro_ear_r_extra"] = Vector3(0.0, 0.0, 0.12 * ma_dir * ma_env)
			"exasperated_blink":
				# Slow heavy-lidded sigh-blink + slight ear droop + subtle snout exhale!
				var blink_e := _trapezoid_beat(ma_t - 0.20, 0.45, 0.62, 0.58)
				if ma_t < 0.85:
					var inh := _ease_in_out_cubic(ma_t / 0.85)
					target_spine_x -= 0.045 * inh
					target_shoulder_lift += 0.07 * inh
				else:
					var exh := _trapezoid_beat(ma_t - 0.85, 0.35, 0.72, 0.80)
					target_spine_x += 0.068 * exh
					target_shoulder_lift -= 0.055 * exh
					mood_extra_pitch += 0.08 * exh
					r["_micro_expr_jaw"] = 0.075 * exh
				r["_micro_expr_blink"] = 0.92 * blink_e
				r["_micro_ear_l_extra"] = Vector3(0.14 * ma_env, 0.0, 0.24 * ma_env)
				r["_micro_ear_r_extra"] = Vector3(0.14 * ma_env, 0.0, -0.24 * ma_env)
			"hat_brim_adjust":
				# Cool detective-style subtle head/neck dip as if adjusting an invisible fedora brim, scanning the table!
				var dip := _trapezoid_beat(ma_t, 0.28, 0.34, 0.42)
				var scan_u := clampf((ma_t - 0.72) / maxf(0.2, ma_dur - 0.95), 0.0, 1.0)
				var scan_env := sin(scan_u * PI)
				mood_extra_pitch += 0.135 * dip + 0.04 * scan_env
				target_head_roll += -0.075 * dip
				mood_extra_yaw += sin(scan_u * TAU) * 0.28 * ma_dir * scan_env
				r["_micro_expr_blink"] = 0.26 * ma_env
				r["_micro_expr_angry"] = 0.24 * ma_env
			"suspicious_squint":
				# Narrowed detective eyes leaning slightly forward to inspect a rival's bluff
				target_spine_x += 0.115 * ma_env
				mood_extra_pitch += 0.065 * ma_env
				target_head_roll += 0.06 * ma_dir * ma_env
				r["_micro_expr_blink"] = 0.44 * ma_env
				r["_micro_expr_angry"] = 0.48 * ma_env
				r["_micro_ear_l_extra"] = Vector3(-0.14 * ma_env, 0.0, -0.14 * ma_env)
				r["_micro_ear_r_extra"] = Vector3(-0.14 * ma_env, 0.0, 0.14 * ma_env)

	# Unhurried single reaction when human merchant dials the price (guarded by 1.25s cooldown!)
	var pr_t := float(r.get("price_react_t", 0.0))
	if pr_t > 0.0:
		pr_t = maxf(0.0, pr_t - dt)
		r["price_react_t"] = pr_t
		var pr_dur := maxf(0.2, float(r.get("price_react_dur", 1.05)))
		var pr_elapsed := pr_dur - pr_t
		var pr_env := _trapezoid_beat(pr_elapsed, 0.28, 0.32, 0.45)
		var pr_d := float(r.get("price_react_dir", 0.0))
		if pr_d < 0.0:
			# Rip-off -> single disapproving lean-back & skeptical head tilt (ZERO rapid shaking!)
			target_spine_x -= 0.11 * pr_env
			target_head_roll += 0.14 * pr_env
			mood_extra_pitch -= 0.06 * pr_env
		else:
			# Bargain -> single approving gentle lean-in & nod
			target_spine_x += 0.11 * pr_env
			mood_extra_pitch += 0.12 * pr_env

	var rstage := str(r.get("roulette_stage", "aim_temple"))
	if float(r.get("relief_t", 0.0)) > 0.0:
		r["relief_t"] = maxf(0.0, float(r["relief_t"]) - dt)

	# Watching another player pull the roulette trigger -> calm tense lean-in
	var watching_roulette := (_any_roulette or hold_roulette_visuals) and pid != _roulette_target_id
	if watching_roulette and r["mood"] == "idle":
		target_spine_x = 0.14 + breath
		target_head_roll = -0.10 if cid == "madame-foxy" else (0.10 if cid == "don-porky" else 0.0)
		target_shoulder_lift = 0.10 if cid == "clucky" else 0.0

	# Suspicious side-eye lean when another merchant sets a high price
	if _current_phase == "BUYER_DECISION" and pid != _merchant_id and pid != _active_actor_id and r["mood"] == "idle" and _last_asking_price >= 650:
		target_spine_x = 0.10 + breath
		target_head_roll = 0.12

	var is_snipe_victim := (pid == snipe_highlight_id and snipe_highlight_id != "")

	# --- PER-CHARACTER BESPOKE GAMEPLAY REACTIONS (zero one-size-fits-all template!) ---
	match r["mood"]:
		"peek":
			var pe := _ease_in_out_cubic(clampf(mt / 0.38, 0.0, 1.0))
			match cid:
				"don-porky":
					# Boss leans heavy & broad over felt, chin slightly tucked peering over sunglasses
					target_spine_x = breath + 0.15 * pe
					target_head_roll = 0.14 * pe
					mood_extra_pitch = 0.14 * pe
					arm_l_extra = Vector3(-0.14 * pe, 0.08 * pe, 0.06 * pe)
					arm_r_extra = Vector3(-0.14 * pe, -0.08 * pe, -0.06 * pe)
				"clucky":
					# Rooster stretches skinny neck way forward & tilts head sharply like a bird inspecting shiny bait
					target_spine_x = breath + 0.20 * pe
					target_head_roll = 0.28 * pe
					mood_extra_pitch = 0.12 * pe
					target_stretch = 1.0 + 0.16 * pe
					target_shoulder_lift = 0.10 * pe
				"madame-foxy":
					# Sleek poised slight lean-in, elegant feline tilt, barely breaking posture
					target_spine_x = breath + 0.12 * pe
					target_head_roll = -0.22 * pe
					mood_extra_pitch = 0.08 * pe
					arm_l_extra = Vector3(-0.16 * pe, 0.10 * pe, 0.04 * pe)
				_:
					# Deadpan Shiba: stoic detective lean with minimal extra movement
					target_spine_x = breath + 0.13 * pe
					target_head_roll = 0.09 * pe
					mood_extra_pitch = 0.11 * pe
		"consider":
			var ce := _ease_in_out_cubic(clampf(mt / 0.40, 0.0, 1.0))
			match cid:
				"don-porky":
					# Leaning back slightly sizing up the price with skeptical boss arrogance
					target_spine_x = breath - 0.05 * ce
					target_head_roll = 0.16 * ce
					mood_extra_pitch = -0.04 * ce
				"clucky":
					# Hunched forward paranoid neck-crane + shoulders tucked high
					target_spine_x = breath + 0.18 * ce
					target_head_roll = 0.26 * ce
					mood_extra_pitch = 0.10 * ce
					target_stretch = 1.0 + 0.13 * ce
					target_shoulder_lift = 0.12 * ce
				"madame-foxy":
					# Graceful head tilt & calm predatory gaze
					target_spine_x = breath + 0.09 * ce
					target_head_roll = -0.24 * ce
					mood_extra_pitch = 0.05 * ce
					arm_l_extra = Vector3(-0.14 * ce, 0.08 * ce, 0.05 * ce)
				_:
					# Deadpan Shiba: unblinking detective stare, slight forward weigh-in
					target_spine_x = breath + 0.10 * ce
					target_head_roll = 0.10 * ce
					mood_extra_pitch = 0.06 * ce
		"pass":
			var pw := _trapezoid_beat(mt, 0.16, 0.62, 0.50)
			var shake_u := clampf((mt - 0.14) / 0.80, 0.0, 1.0)
			var shake_env := sin(shake_u * PI)
			var wave_u := clampf((mt - 0.12) / 0.78, 0.0, 1.0)
			var wave_sweep := sin(wave_u * PI)
			match cid:
				"don-porky":
					# Big boss scoff: leans back heavily + wide dismissive backhand wave
					target_spine_x = breath - 0.14 * pw
					target_spine_y = -0.10 * pw
					mood_extra_pitch = -0.08 * pw
					mood_extra_yaw = sin(shake_u * TAU) * 0.22 * shake_env
					arm_r_extra = Vector3(-0.34 * pw, 0.26 * wave_sweep, -0.24 * pw)
				"clucky":
					# Spooked rooster recoils away from box, shoulders way up, frantic quick double head-shake
					target_spine_x = breath - 0.18 * pw
					target_shoulder_lift = 0.22 * pw
					target_head_roll = 0.16 * pw
					mood_extra_yaw = sin(shake_u * TAU * 1.5) * 0.34 * shake_env
					arm_r_extra = Vector3(-0.24 * pw, 0.18 * wave_sweep, -0.18 * pw)
				"madame-foxy":
					# Aloof feline turn-away + subtle elegant wrist flick
					target_spine_x = breath - 0.09 * pw
					target_spine_y = -0.14 * pw
					target_head_roll = -0.18 * pw
					mood_extra_yaw = -0.22 * pw
					arm_r_extra = Vector3(-0.28 * pw, 0.20 * wave_sweep, -0.16 * pw)
				_:
					# Deadpan Shiba: barely moves torso — one slow cold head-shake & quiet exhale
					target_spine_x = breath - 0.04 * pw
					mood_extra_yaw = sin(shake_u * TAU) * 0.24 * shake_env
					mood_extra_pitch = 0.06 * pw
		"buy":
			var bu := _trapezoid_beat(mt, 0.22, 0.36, 0.42)
			match cid:
				"don-porky":
					# Greedy boss forward lunge with both broad arms claiming the deal
					target_spine_x = breath + 0.22 * bu
					mood_extra_pitch = 0.08 * bu
					arm_l_extra = Vector3(-0.34 * bu, 0.18 * bu, 0.06 * bu)
					arm_r_extra = Vector3(-0.34 * bu, -0.18 * bu, -0.06 * bu)
				"clucky":
					# Nervous peck-lunge forward, neck stretched eagerly to snatch the box
					target_spine_x = breath + 0.26 * bu
					target_stretch = 1.0 + 0.12 * bu
					mood_extra_pitch = 0.14 * bu
					arm_l_extra = Vector3(-0.30 * bu, 0.14 * bu, 0.04 * bu)
					arm_r_extra = Vector3(-0.30 * bu, -0.14 * bu, -0.04 * bu)
				"madame-foxy":
					# Cool composed single-hand claim reach with poised chin
					target_spine_x = breath + 0.16 * bu
					target_spine_y = 0.10 * bu
					target_head_roll = -0.12 * bu
					arm_r_extra = Vector3(-0.36 * bu, -0.16 * bu, -0.06 * bu)
				_:
					# Deadpan Shiba: decisive compact forward lean + firm single-hand claim
					target_spine_x = breath + 0.15 * bu
					mood_extra_pitch = 0.08 * bu
					arm_r_extra = Vector3(-0.28 * bu, -0.12 * bu, -0.04 * bu)
		"slam":
			# Clean 0.22s anticipation raise -> snappy 0.11s downward slam impact -> clean grounded settle (ZERO bounce!)
			target_arm_slam = 1.0
			if mt < 0.22:
				var u_up := _ease_in_out_cubic(mt / 0.22)
				target_spine_x = breath - 0.12 * u_up
				target_spine_y = -0.14 * u_up
				target_spine_z = 0.06 * u_up
				target_shoulder_lift = 0.18 * u_up
			elif mt < 0.33:
				var u_dn := _ease_in_out_cubic((mt - 0.22) / 0.11)
				target_spine_x = breath + lerpf(-0.12, 0.24, u_dn)
				target_spine_y = lerpf(-0.14, 0.14, u_dn)
				target_spine_z = lerpf(0.06, -0.09, u_dn)
				mood_extra_pitch = 0.14 * u_dn
			else:
				var settle := 1.0 - _ease_in_out_cubic(clampf((mt - 0.33) / 0.52, 0.0, 1.0))
				target_spine_x = breath + 0.24 * settle
				target_spine_y = 0.14 * settle
				target_spine_z = -0.09 * settle
				mood_extra_pitch = 0.14 * settle
		"point":
			# Confident steady accusing finger-point across the table (ZERO wrist jitter!)
			var pt_e := _ease_in_out_cubic(clampf(mt / 0.26, 0.0, 1.0))
			target_arm_point = pt_e
			target_spine_x = breath + 0.18 * pt_e
			target_spine_y = 0.22 * pt_e
			target_head_roll = -0.10 * pt_e
			target_shoulder_lift = 0.10 * pt_e
			arm_l_extra = Vector3(-0.18 * pt_e, 0.0, 0.14 * pt_e)
		"smug":
			var lean_e := _trapezoid_beat(mt, 0.30, 1.40, 0.65)
			var ch_env := _trapezoid_beat(mt, 0.18, 0.95, 0.35)
			var ch_nod := sin(mt * 2.2 * TAU) * ch_env
			match cid:
				"don-porky":
					# Big belly-laugh boss lean-back + shoulder shakes
					target_spine_x = breath - 0.18 * lean_e + ch_nod * 0.03
					mood_extra_pitch = -0.15 * lean_e + ch_nod * 0.08
					target_shoulder_lift = 0.08 * lean_e + maxf(0.0, ch_nod) * 0.09
					arm_l_extra = Vector3(-0.18 * lean_e, 0.08 * lean_e, 0.10 * lean_e)
					arm_r_extra = Vector3(-0.18 * lean_e, -0.08 * lean_e, -0.10 * lean_e)
				"clucky":
					# Cocky strutting rooster puff-up + proud comb bob
					target_spine_x = breath - 0.12 * lean_e
					target_stretch = 1.0 + 0.12 * lean_e
					mood_extra_pitch = -0.12 * lean_e
					target_head_roll = sin(mt * 1.8 * TAU) * 0.16 * ch_env
				"madame-foxy":
					# Velvety cool 14-deg feline tilt + languid lean-back
					target_spine_x = breath - 0.11 * lean_e
					target_head_roll = -0.22 * lean_e
					mood_extra_pitch = -0.06 * lean_e
				_:
					# Deadpan Shiba: barely perceptible stoic single nod of satisfaction
					target_spine_x = breath - 0.04 * lean_e
					mood_extra_pitch = 0.08 * sin(clampf(mt / 0.85, 0.0, 1.0) * PI)
		"shock":
			var sh_w := _trapezoid_beat(mt, 0.16, 0.85, 0.78)
			match cid:
				"don-porky":
					# Heavy boss jolt backward, bulky arms guarding wide chest
					target_spine_x = breath - 0.16 * sh_w
					mood_extra_pitch = -0.12 * sh_w
					target_shoulder_lift = 0.18 * sh_w
					arm_l_extra = Vector3(-0.34 * sh_w, -0.10 * sh_w, 0.22 * sh_w)
					arm_r_extra = Vector3(-0.34 * sh_w, 0.10 * sh_w, -0.22 * sh_w)
				"clucky":
					# Maximum cartoon panic: neck shoots up, shoulders slam to ears, both arms fly up!
					target_spine_x = breath - 0.22 * sh_w
					mood_extra_pitch = -0.18 * sh_w
					target_head_roll = 0.16 * sh_w
					target_shoulder_lift = 0.30 * sh_w
					target_stretch = 1.0 + 0.18 * sh_w
					arm_l_extra = Vector3(-0.52 * sh_w, -0.16 * sh_w, 0.34 * sh_w)
					arm_r_extra = Vector3(-0.52 * sh_w, 0.16 * sh_w, -0.34 * sh_w)
				"madame-foxy":
					# Crisp sleek recoil back with angled head & defensive poise
					target_spine_x = breath - 0.17 * sh_w
					target_spine_y = -0.10 * sh_w
					mood_extra_pitch = -0.12 * sh_w
					target_head_roll = -0.12 * sh_w
					target_shoulder_lift = 0.16 * sh_w
					arm_l_extra = Vector3(-0.38 * sh_w, -0.12 * sh_w, 0.24 * sh_w)
					arm_r_extra = Vector3(-0.38 * sh_w, 0.12 * sh_w, -0.24 * sh_w)
				_:
					# Deadpan Shiba: stoic veteran grimace — subtle lean back, zero flailing!
					target_spine_x = breath - 0.09 * sh_w
					mood_extra_pitch = -0.07 * sh_w
					target_shoulder_lift = 0.09 * sh_w
		"flinch_nearby":
			var f_amp := float(r.get("flinch_amp", 1.0))
			var jolt := _trapezoid_beat(mt, 0.12, 0.45, 0.72) * f_amp
			var fdir: float = float(r.get("flinch_dir", 1.0))
			match cid:
				"clucky":
					# Biggest duck & cover away from the gunshot!
					target_spine_x = breath - 0.28 * jolt
					target_spine_z = fdir * 0.20 * jolt
					target_head_roll = fdir * 0.32 * jolt
					mood_extra_yaw = fdir * 0.44 * jolt
					target_shoulder_lift = 0.34 * jolt
					target_stretch = 1.0 - 0.14 * jolt
					arm_l_extra = Vector3(-0.54 * jolt, -0.12 * jolt, 0.34 * jolt)
					arm_r_extra = Vector3(-0.54 * jolt, 0.12 * jolt, -0.34 * jolt)
				"deadpan-shiba":
					# Ice-cold noir detective: barely flinches — just a sharp squint & slight head turn!
					target_spine_x = breath - 0.07 * jolt
					mood_extra_yaw = fdir * 0.22 * jolt
					target_head_roll = fdir * 0.08 * jolt
					target_shoulder_lift = 0.08 * jolt
				"madame-foxy":
					# Sleek sideways dodge away from blast
					target_spine_x = breath - 0.18 * jolt
					target_spine_z = fdir * 0.16 * jolt
					target_head_roll = fdir * 0.24 * jolt
					mood_extra_yaw = fdir * 0.34 * jolt
					target_shoulder_lift = 0.20 * jolt
					arm_l_extra = Vector3(-0.36 * jolt, -0.10 * jolt, 0.24 * jolt)
					arm_r_extra = Vector3(-0.36 * jolt, 0.10 * jolt, -0.24 * jolt)
				_:
					# Don Porky: heavy hunkered shoulder-hunch away from shot
					target_spine_x = breath - 0.20 * jolt
					target_spine_z = fdir * 0.12 * jolt
					target_head_roll = fdir * 0.20 * jolt
					mood_extra_yaw = fdir * 0.30 * jolt
					target_shoulder_lift = 0.24 * jolt
					arm_l_extra = Vector3(-0.38 * jolt, -0.08 * jolt, 0.24 * jolt)
					arm_r_extra = Vector3(-0.38 * jolt, 0.08 * jolt, -0.24 * jolt)
		"roulette":
			if rstage == "raise_mid":
				# Calm, tense, suspenseful weight — hunched focus eyeing cylinder (ZERO jitter!)
				target_spine_x = breath + 0.06
				target_arm_raise = 0.56
				target_shoulder_lift = 0.14
				mood_extra_pitch = 0.16
				mood_extra_yaw = -0.12
				target_stretch = 1.08 if cid == "clucky" else 1.02
				arm_l_extra = Vector3(-0.20, 0.0, 0.12)
			elif rstage == "relief":
				var rel: float = float(r.get("relief_t", 0.0))
				if rel > 0.95:
					# Brief stunned freeze right after dry click
					target_spine_x = breath - 0.09
					target_arm_raise = 0.92
					target_shoulder_lift = 0.24
				else:
					# Deep weighted exhale lowering gun smoothly
					var rel_u := clampf(rel / 0.95, 0.0, 1.0)
					target_spine_x = breath + 0.16 * sin(rel_u * PI)
					target_arm_raise = lerpf(0.16, 0.85, _ease_in_out_cubic(rel_u))
					target_shoulder_lift = -0.10 * (1.0 - rel_u)
					mood_extra_pitch = 0.14 * (1.0 - rel_u)
			else:
				# aim_temple: heavy suspenseful stillness bracing against the muzzle (ZERO 24 Hz head-thrashing!)
				target_spine_x = breath - 0.09
				target_arm_raise = 1.0
				target_shoulder_lift = 0.22
				target_stretch = 1.14 if cid == "clucky" else 1.04
				arm_l_extra = Vector3(-0.30, 0.0, 0.20)
				forearm_l_extra = Vector3(-0.26, 0.0, 0.0)

	if is_snipe_victim:
		# Frozen deer-in-headlights defensive recoil under crimson spotlight (ZERO 22 Hz vibrating!)
		target_spine_x = minf(target_spine_x, -0.20)
		target_shoulder_lift = maxf(target_shoulder_lift, 0.26)
		arm_l_extra = Vector3(-0.52, -0.14, 0.34)
		forearm_l_extra = Vector3(-0.42, 0.0, -0.18)
		arm_r_extra = Vector3(-0.52, 0.14, -0.34)
		forearm_r_extra = Vector3(-0.42, 0.0, 0.18)

	# Smooth Voice Chat RMS envelope (fast attack, natural vocal release!)
	var v_tgt := float(r.get("voice_rms_target", 0.0))
	var v_cur := float(r.get("voice_rms_cur", 0.0))
	var v_spd := 18.0 if v_tgt >= v_cur else 9.0
	v_cur = lerpf(v_cur, v_tgt, 1.0 - exp(-dt * v_spd))
	r["voice_rms_cur"] = v_cur
	if v_cur > 0.04 and social_act == "" and r["mood"] == "idle":
		# Subtle animated talking head-bob when player speaks on mic (anti-ADHD smooth!)
		mood_extra_pitch += sin(elapsed * 2.6 * TAU + off) * 0.036 * v_cur
		target_head_roll += cos(elapsed * 1.4 * TAU + off) * 0.028 * v_cur

	# Overlay per-character bespoke choreography for ALL 5 Viral 3rd-Person Social Emotes
	var social_t := 0.0
	var social_u := 0.0
	if social_act != "":
		r["social_t"] = float(r.get("social_t", 0.0)) + dt
		var s_dur := maxf(0.1, float(r.get("social_dur", 3.2)))
		social_t = clampf(float(r["social_t"]), 0.0, s_dur)
		social_u = clampf(social_t / s_dur, 0.0, 1.0)
		var syaw := float(r.get("social_target_yaw", 0.0))
		if social_act == "drink":
			# Natural seated reach-over-table lean toward right-side glass at pickup & set-down (Spine+Chest only; zero table clip!)
			var d_lean := _drink_reach_lean(cid, social_t)
			var lean_fwd := 0.20 if cid == "don-porky" else (0.10 if cid == "deadpan-shiba" else 0.40)
			target_spine_x += lean_fwd * d_lean
			target_spine_y += (0.28 if cid == "don-porky" else (0.24 if cid == "deadpan-shiba" else 0.36)) * d_lean
			target_spine_z += (0.10 if cid == "don-porky" else (0.04 if cid == "deadpan-shiba" else 0.20)) * d_lean
			match cid:
				"don-porky":
					# Boisterous toast lift -> hearty chin-up chug -> heavy glass set-down -> proud chest puff & exhale!
					var toast_env := _trapezoid_beat(social_t - 0.50, 0.18, 0.18, 0.18)
					var gulp_env := _trapezoid_beat(social_t - 1.12, 0.18, 0.54, 0.20)
					var g_bob := sin((social_t - 1.18) * 2.4 * TAU) * 0.036 * gulp_env
					var pr_env := _trapezoid_beat(social_t - 2.46, 0.18, 0.38, 0.28)
					target_spine_x += 0.04 * toast_env - 0.12 * gulp_env - 0.12 * pr_env
					mood_extra_pitch += -0.05 * toast_env - 0.34 * gulp_env + g_bob - 0.10 * pr_env
					target_head_roll += 0.06 * toast_env + 0.07 * gulp_env + 0.07 * pr_env
					target_shoulder_lift += 0.12 * pr_env
				"clucky":
					# Paranoid darting glances -> rapid trembling micro-sips -> hasty drop -> comical booze shudder!
					var peek_env := _trapezoid_beat(social_t - 0.10, 0.10, 0.62, 0.14)
					var gl := _trapezoid_beat(social_t - 0.12, 0.07, 0.16, 0.08)
					var gr := _trapezoid_beat(social_t - 0.44, 0.07, 0.18, 0.08)
					var sip_env := _trapezoid_beat(social_t - 1.08, 0.14, 0.62, 0.18)
					var micro := pow(maxf(0.0, sin((social_t - 1.10) * 2.8 * TAU)), 1.4)
					var sh_env := _trapezoid_beat(social_t - 2.38, 0.08, 0.48, 0.36)
					target_shoulder_lift += 0.12 * peek_env + 0.10 * sip_env + 0.20 * sh_env
					target_stretch = 1.0 + 0.08 * peek_env + 0.06 * sip_env + 0.14 * sh_env
					target_spine_x += -0.05 * sip_env - 0.06 * sh_env
					mood_extra_yaw += 0.42 * gl - 0.42 * gr + sin((social_t - 2.38) * 6.8 * TAU) * 0.38 * sh_env
					mood_extra_pitch += (-0.18 - 0.09 * micro) * sip_env
					target_head_roll += -0.10 * gl + 0.10 * gr + sin(social_t * 24.0) * 0.025 * sip_env + cos((social_t - 2.38) * 6.8 * TAU) * 0.20 * sh_env
				"madame-foxy":
					# Slow hypnotic glass swirl -> poised elevated cheers -> delicate slow sip -> quiet satisfied poise!
					var sw_env := _trapezoid_beat(social_t - 0.48, 0.20, 0.60, 0.20)
					var ch_env := _trapezoid_beat(social_t - 1.24, 0.18, 0.20, 0.18)
					var sip_env := _trapezoid_beat(social_t - 1.76, 0.20, 0.36, 0.22)
					var post_env := _trapezoid_beat(social_t - 2.54, 0.12, 0.32, 0.28)
					target_spine_x += -0.04 * sw_env - 0.04 * sip_env
					mood_extra_pitch += -0.04 * ch_env - 0.20 * sip_env
					mood_extra_yaw += 0.07 * sw_env
					target_head_roll += (-0.14 + sin(social_t * 2.0 * TAU) * 0.020) * sw_env - 0.14 * ch_env - 0.05 * sip_env - 0.09 * post_env
				_:
					# deadpan-shiba: utilitarian lift -> crisp stoic knockback (clears long snout, zero table clip!) -> weary sigh!
					var sip_reach := _trapezoid_beat(social_t - 0.42, 0.24, 1.18, 0.24)
					var gulp_env := _trapezoid_beat(social_t - 0.88, 0.18, 0.58, 0.22)
					var w_env := _trapezoid_beat(social_t - 2.32, 0.20, 0.44, 0.34)
					target_spine_x += 0.05 * sip_reach + 0.07 * w_env
					target_spine_y += 0.18 * sip_reach
					mood_extra_pitch += -0.24 * gulp_env + 0.16 * w_env
					target_shoulder_lift += -0.05 * w_env
		elif social_act == "smoke":
			match cid:
				"don-porky":
					# Big greedy mob-boss inhale -> dramatic lean-back belly tilt -> blows 2 big bold smoke rings proudly!
					if social_t < 0.55:
						var s := _ease_in_out_cubic(social_t / 0.55)
						target_spine_x += 0.04 * s
						mood_extra_pitch += 0.05 * s
					elif social_t < 1.48:
						var drag_env := _trapezoid_beat(social_t - 0.55, 0.16, 0.60, 0.17)
						target_spine_x += 0.04 * drag_env
						target_shoulder_lift += 0.13 * drag_env
						mood_extra_pitch += 0.08 * drag_env
					elif social_t < 2.04:
						# Dramatic mob-boss lean-back belly tilt (strictly clear of chair backrest!)
						var s := _ease_in_out_cubic((social_t - 1.48) / 0.56)
						target_spine_x += lerpf(0.03, -0.19, s)
						target_spine_y += -0.09 * s
						mood_extra_pitch += lerpf(0.05, -0.34, s)
						target_head_roll += -0.14 * s
					elif social_t < 3.35:
						var ex_u := clampf((social_t - 2.04) / 1.31, 0.0, 1.0)
						var ex_hold := 1.0 - _smoothstep(0.68, 1.0, ex_u)
						var ring_nod := exp(-pow((social_t - 2.16) / 0.10, 2.0)) + exp(-pow((social_t - 2.66) / 0.10, 2.0))
						target_spine_x += -0.17 * ex_hold
						target_spine_y += clampf(syaw * 0.30, -0.22, 0.22) * ex_hold
						mood_extra_pitch += (-0.28 - 0.06 * ring_nod) * ex_hold
						target_head_roll += -0.12 * ex_hold
						mood_extra_yaw += clampf(syaw * 0.42, -0.42, 0.42) * ex_hold
					else:
						var s := 1.0 - _ease_in_out_cubic((social_t - 3.35) / 0.75)
						target_spine_x += -0.06 * s
				"clucky":
					# HUGE COMEDY BEAT: Clumsy hasty puff -> IMMEDIATELY CHOKES ON THE SMOKE (violent coughing spasms & frantic head-shake)!
					if social_t < 1.06:
						var s := _ease_in_out_cubic(clampf(social_t / 0.42, 0.0, 1.0))
						target_spine_x += 0.07 * s
						target_shoulder_lift += 0.10 * s
						mood_extra_pitch += 0.06 * s
					elif social_t < 3.50:
						var ch_t := social_t - 1.06
						var ch_env := _trapezoid_beat(ch_t, 0.08, 1.98, 0.38)
						var cough := (
							exp(-pow((social_t - 1.22) / 0.09, 2.0))
							+ exp(-pow((social_t - 1.70) / 0.09, 2.0))
							+ exp(-pow((social_t - 2.22) / 0.095, 2.0))
							+ exp(-pow((social_t - 2.74) / 0.105, 2.0))
						)
						target_spine_x += (0.10 + 0.22 * cough) * ch_env
						target_shoulder_lift += (0.18 + 0.14 * cough) * ch_env
						target_stretch = 1.0 + (0.16 * ch_env)
						mood_extra_pitch += (0.08 + 0.26 * cough) * ch_env
						mood_extra_yaw += sin(ch_t * 4.4 * TAU) * 0.42 * ch_env
						target_head_roll += cos(ch_t * 4.4 * TAU) * 0.24 * ch_env
					else:
						var s := 1.0 - _ease_in_out_cubic((social_t - 3.50) / 0.60)
						target_spine_x += 0.08 * s
						mood_extra_pitch += 0.10 * s
				"madame-foxy":
					# Graceful poised lift -> slow refined drag -> seductive 3/4 side head-turn exhaling smoke ring sideways!
					if social_t < 1.52:
						var drag_env := _trapezoid_beat(social_t, 0.30, 0.96, 0.26)
						target_spine_x += -0.04 * drag_env
						target_head_roll += -0.14 * drag_env
						mood_extra_pitch += 0.03 * drag_env
					elif social_t < 3.40:
						var side_env := _trapezoid_beat(social_t - 1.52, 0.42, 1.06, 0.40)
						target_spine_x += -0.10 * side_env
						target_spine_y += 0.16 * side_env
						mood_extra_yaw += 0.54 * side_env
						mood_extra_pitch += -0.16 * side_env
						target_head_roll += -0.18 * side_env
					else:
						var s := 1.0 - _ease_in_out_cubic((social_t - 3.40) / 0.70)
						target_head_roll += -0.08 * s
				_:
					# deadpan-shiba: tired deadpan drag -> flat straight-ahead unbothered exhale -> slow indifferent ash tap
					if social_t < 1.56:
						var drag_env := _trapezoid_beat(social_t, 0.30, 0.96, 0.30)
						target_spine_x += 0.04 * drag_env
						mood_extra_pitch += 0.05 * drag_env
					elif social_t < 3.30:
						var ex_env := _trapezoid_beat(social_t - 1.56, 0.24, 1.08, 0.42)
						# NO bliss lean-back — flat weary straight-ahead exhale!
						target_spine_x += 0.05 * ex_env
						mood_extra_pitch += 0.04 * ex_env
		elif social_act == "slam_point":
			var clamped_yaw := clampf(syaw, -0.82, 0.82)
			match cid:
				"don-porky":
					# Heavy DOUBLE-BEAT fist slam -> wide sweeping mafia boss finger point across the table!
					if social_u < 0.12:
						var s := _ease_in_out_cubic(social_u / 0.12)
						target_spine_x += -0.13 * s
						target_shoulder_lift += 0.20 * s
					elif social_u < 0.40:
						var b1 := exp(-pow((social_u - 0.16) / 0.036, 2.0))
						var b2 := exp(-pow((social_u - 0.30) / 0.040, 2.0))
						var impact := b1 * 0.85 + b2 * 1.15
						target_spine_x += -0.06 + 0.26 * impact
						mood_extra_pitch += 0.15 * impact
						target_shoulder_lift += 0.14 * (1.0 - minf(1.0, impact))
					elif social_u < 0.84:
						var sw_u := clampf((social_u - 0.40) / 0.44, 0.0, 1.0)
						var sweep := sin(sw_u * PI * 1.35 - 0.55)
						var eff_yaw := clampf(clamped_yaw + sweep * 0.46, -0.82, 0.82)
						target_spine_x += 0.22
						target_spine_y += eff_yaw * 0.48
						mood_extra_yaw += eff_yaw * 0.54
						target_head_roll += -0.10 * sweep
					else:
						var s := 1.0 - _ease_in_out_cubic((social_u - 0.84) / 0.16)
						target_spine_x += 0.22 * s
						target_spine_y += clamped_yaw * 0.36 * s
				"clucky":
					# Stretches neck forward like fighting rooster -> rapid 4-beat frantic jabbing finger pokes + panicked comb/head bobbing!
					if social_u < 0.20:
						var s := clampf(social_u / 0.16, 0.0, 1.0)
						target_spine_x += 0.18 * s
						target_stretch = 1.0 + 0.16 * s
					elif social_u < 0.84:
						var jab := (
							exp(-pow((social_u - 0.30) / 0.030, 2.0))
							+ exp(-pow((social_u - 0.44) / 0.030, 2.0))
							+ exp(-pow((social_u - 0.58) / 0.030, 2.0))
							+ exp(-pow((social_u - 0.72) / 0.030, 2.0))
						)
						target_spine_x += 0.27 + 0.05 * jab
						target_spine_y += clamped_yaw * 0.42
						target_stretch = 1.24 + 0.06 * jab
						target_shoulder_lift += 0.18
						mood_extra_yaw += clamped_yaw * 0.52
						mood_extra_pitch += 0.12 * jab + sin(social_u * 28.0) * 0.08
						target_head_roll += sin(social_u * 24.0) * 0.18
					else:
						var s := 1.0 - _ease_in_out_cubic((social_u - 0.84) / 0.16)
						target_spine_x += 0.24 * s
						target_stretch = 1.0 + 0.22 * s
				"madame-foxy":
					# Crisp 2-tap delicate knuckle rap -> slow poised accusing finger extend with seductive head tilt & smirk!
					if social_u < 0.34:
						var env := _smoothstep(0.0, 0.12, social_u)
						target_spine_x += 0.07 * env
						target_head_roll += -0.14 * env
					elif social_u < 0.84:
						var ext_s := _ease_in_out_cubic(clampf((social_u - 0.34) / 0.22, 0.0, 1.0))
						target_spine_x += lerpf(0.07, 0.14, ext_s)
						target_spine_y += clamped_yaw * 0.34 * ext_s
						mood_extra_yaw += clamped_yaw * 0.44 * ext_s
						target_head_roll += lerpf(-0.14, -0.24, ext_s)
						mood_extra_pitch += -0.05 * ext_s
					else:
						var s := 1.0 - _ease_in_out_cubic((social_u - 0.84) / 0.16)
						target_spine_x += 0.14 * s
						target_head_roll += -0.24 * s
				_:
					# deadpan-shiba: Single heavy decisive detective palm plant -> ROCK-STEADY MOTIONLESS accusing point (zero bobbing!)
					if social_u < 0.16:
						var s := _ease_in_out_cubic(social_u / 0.16)
						target_spine_x += -0.06 * s
					elif social_u < 0.34:
						var sl := pow(clampf((social_u - 0.16) / 0.08, 0.0, 1.0), 2.1)
						target_spine_x += lerpf(-0.06, 0.16, sl)
						target_spine_y += clamped_yaw * 0.28 * sl
						mood_extra_yaw += clamped_yaw * 0.42 * sl
					elif social_u < 0.84:
						# 100% ice-cold motionless lock — ZERO bobbing, ZERO jabbing!
						target_spine_x += 0.16
						target_spine_y += clamped_yaw * 0.32
						mood_extra_yaw += clamped_yaw * 0.46
						mood_extra_pitch += 0.03
					else:
						var s := 1.0 - _ease_in_out_cubic((social_u - 0.84) / 0.16)
						target_spine_x += 0.16 * s
						target_spine_y += clamped_yaw * 0.32 * s
						mood_extra_yaw += clamped_yaw * 0.46 * s
		elif social_act == "laugh":
			var l_env := _trapezoid_beat(social_t, 0.14, s_dur * 0.72, s_dur * 0.22)
			match cid:
				"don-porky":
					# Anticipation inhale -> booming lean-back belly-heave guffaws (4 rhythmic beats) + shades-tip flourish!
					if social_u < 0.11:
						var ant := _ease_in_out_cubic(social_u / 0.11)
						target_spine_x += 0.06 * ant
						target_shoulder_lift += 0.12 * ant
					else:
						var burst := 0.5 + 0.5 * sin((social_t - 0.12) * 2.15 * TAU)
						var l_wave := (burst - 0.5) * 2.0 * l_env
						target_spine_x += -0.235 * l_env + l_wave * 0.056
						target_spine_z += sin((social_t - 0.12) * 1.08 * TAU) * 0.065 * l_env
						mood_extra_pitch += -0.34 * l_env - l_wave * 0.095
						target_head_roll += sin((social_t - 0.12) * 1.08 * TAU) * 0.19 * l_env
						target_shoulder_lift += 0.16 * l_env + burst * 0.22 * l_env
				"clucky":
					# Anticipation tuck -> head thrown way back crow-cackling with wild rhythmic bursts & wing-flaps!
					if social_u < 0.09:
						var ant := _ease_in_out_cubic(social_u / 0.09)
						target_spine_x += 0.10 * ant
						target_stretch = 1.0 - 0.08 * ant
						mood_extra_pitch += 0.14 * ant
					else:
						var cackle := sin((social_t - 0.10) * 3.85 * TAU) * l_env
						var crow := pow(maxf(0.0, sin((social_t - 0.10) * 2.25 * TAU)), 1.2) * l_env
						target_spine_x += (-0.11 + cackle * 0.15) * l_env
						target_stretch = 1.0 + 0.18 * l_env + 0.06 * crow
						mood_extra_pitch += (-0.22 + cackle * 0.28 - crow * 0.12) * l_env
						target_head_roll += cos((social_t - 0.10) * 3.85 * TAU) * 0.26 * l_env
						target_shoulder_lift += (0.18 + absf(cackle) * 0.16) * l_env
				"madame-foxy":
					# Gloved hand covers mouth while shoulders ripple smoothly with smug aristocratic laughter!
					var ripple := (0.5 + 0.5 * sin((social_t - 0.16) * 2.75 * TAU)) * l_env
					var sway := cos((social_t - 0.16) * 1.38 * TAU) * l_env
					target_spine_x += -0.095 * l_env
					target_spine_y += 0.10 * l_env
					target_spine_z += 0.055 * sway
					target_head_roll += -0.24 * l_env + 0.04 * sway
					mood_extra_yaw += 0.18 * l_env
					mood_extra_pitch += -0.075 * l_env - ripple * 0.055
					target_shoulder_lift += 0.06 * l_env + ripple * 0.125
				_:
					# deadpan-shiba: Deadpan smirk -> 3 sudden short snort-nods with ears twitching -> instant stone-faced snap back!
					var dry_env := _trapezoid_beat(social_u, 0.08, 0.44, 0.12)
					var snort1 := exp(-pow((social_u - 0.22) / 0.036, 2.0))
					var snort2 := exp(-pow((social_u - 0.36) / 0.036, 2.0))
					var snort3 := exp(-pow((social_u - 0.50) / 0.038, 2.0))
					var snorts := snort1 + snort2 * 1.15 + snort3 * 0.90
					target_spine_x += 0.055 * snorts
					mood_extra_pitch += -0.04 * dry_env + 0.135 * snorts
					target_head_roll += (0.09 * snort1 - 0.10 * snort2 + 0.07 * snort3)
					target_shoulder_lift += 0.13 * snorts
		elif social_act == "coin_flip":
			match cid:
				"don-porky":
					# Flashy high boastful toss -> wide triumphant catch-and-flash!
					if social_u < 0.22:
						var s := _ease_in_out_cubic(social_u / 0.22)
						target_spine_x += 0.06 * s
						mood_extra_pitch += 0.10 * s
						mood_extra_yaw += -0.18 * s
					elif social_u < 0.76:
						var air_u := clampf((social_u - 0.24) / 0.52, 0.0, 1.0)
						var arc := sin(air_u * PI)
						target_spine_x += -0.14 * arc
						mood_extra_pitch += -0.54 * arc
						mood_extra_yaw += -0.22 * arc
						target_head_roll += -0.10 * arc
					else:
						var s := clampf((social_u - 0.76) / 0.24, 0.0, 1.0)
						var proud := sin(clampf(s * 1.2, 0.0, 1.0) * PI)
						target_spine_x += -0.09 * proud
						mood_extra_pitch += -0.08 * proud
						target_head_roll += 0.08 * proud
				"clucky":
					# Panicked crooked high toss -> frantic head-craning tracking left-right -> clumsy desperate grab catch!
					if social_u < 0.22:
						var s := _ease_in_out_cubic(social_u / 0.22)
						target_shoulder_lift += 0.14 * s
						mood_extra_yaw += -0.20 * s
					elif social_u < 0.76:
						var air_u := clampf((social_u - 0.24) / 0.52, 0.0, 1.0)
						var arc := sin(air_u * PI)
						var track_lr := sin(air_u * 1.7 * TAU)
						target_stretch = 1.0 + 0.22 * arc
						target_shoulder_lift += 0.18 * arc
						mood_extra_pitch += -0.52 * arc
						mood_extra_yaw += 0.44 * track_lr * arc
						target_head_roll += -0.22 * track_lr * arc
					else:
						var s := clampf((social_u - 0.76) / 0.24, 0.0, 1.0)
						var lunge := sin(clampf(s * 1.6, 0.0, 1.0) * PI)
						target_spine_x += 0.14 * lunge
						target_spine_z += -0.10 * lunge
						mood_extra_pitch += 0.16 * lunge
				"madame-foxy":
					# Effortless minimal wrist flick -> DOESN'T EVEN LOOK UP (cool eyes stay locked on opponents!)
					var poise_env := _trapezoid_beat(social_u, 0.14, 0.68, 0.18)
					target_spine_x += -0.04 * poise_env
					target_head_roll += -0.13 * poise_env
					# Zero upward pitch or yaw deviation — cool gaze stays dead-level on rivals!
				_:
					# deadpan-shiba: minimalist micro-flip -> deadpan catch WITHOUT moving head a millimeter!
					pass

	# Tick facial expressions after idle beat targets are computed so expressions & body acting lock 1:1!
	_tick_character_expressions(pid, r, dt)
	var expr_cur: Dictionary = r["expr_cur"]
	var jaw_w := float(expr_cur.get("jaw_open", 0.0))
	var shock_w := float(expr_cur.get("shock", 0.0))
	var panic_w := float(expr_cur.get("panic", 0.0))
	var angry_w := float(expr_cur.get("angry", 0.0))
	var smirk_w := float(expr_cur.get("smirk", 0.0))

	# --- EXPRESSIVE PER-CHARACTER SPRING PHYSICS (Weighty Overshoot + Overlapping Follow-Through!) ---
	var crisp_mood: bool = (r["mood"] in ["flinch_nearby", "slam", "shock", "point", "pass", "buy"]) or (social_act in ["slam_point", "laugh", "coin_flip"])
	var clucky_snap: bool = (r["mood"] == "idle" and idle_act == "clucky_double_take") or micro_snap
	var char_damp := 0.66 if cid == "clucky" else (0.74 if cid == "don-porky" else (0.76 if cid == "madame-foxy" else 0.86))
	var char_freq_mul := 1.24 if cid == "clucky" else (0.94 if cid == "don-porky" else (1.06 if cid == "madame-foxy" else 0.90))
	var sp_freq := (9.2 if crisp_mood else (7.8 if social_act == "drink" else 4.8)) * char_freq_mul
	var sp_damp := maxf(0.60, char_damp - (0.06 if crisp_mood else 0.0))

	var s_x := _spring_step(float(r["cur_spine_x"]), float(r.get("vel_spine_x", 0.0)), target_spine_x, sp_freq, sp_damp, dt)
	r["cur_spine_x"] = s_x.x
	r["vel_spine_x"] = s_x.y
	var s_y := _spring_step(float(r.get("cur_spine_y", 0.0)), float(r.get("vel_spine_y", 0.0)), target_spine_y, sp_freq, sp_damp, dt)
	r["cur_spine_y"] = s_y.x
	r["vel_spine_y"] = s_y.y
	var s_z := _spring_step(float(r.get("cur_spine_z", 0.0)), float(r.get("vel_spine_z", 0.0)), target_spine_z, sp_freq, sp_damp, dt)
	r["cur_spine_z"] = s_z.x
	r["vel_spine_z"] = s_z.y

	# Chest trails Spine organically with delayed overlapping inertia
	var ch_freq := (7.4 if crisp_mood else (6.8 if social_act == "drink" else 4.0)) * char_freq_mul
	var ch_damp := maxf(0.62, char_damp - (0.05 if crisp_mood else 0.0))
	var c_x := _spring_step(float(r.get("cur_chest_x", 0.0)), float(r.get("vel_chest_x", 0.0)), s_x.x + breath * 0.32, ch_freq, ch_damp, dt)
	r["cur_chest_x"] = c_x.x
	r["vel_chest_x"] = c_x.y
	var c_y := _spring_step(float(r.get("cur_chest_y", 0.0)), float(r.get("vel_chest_y", 0.0)), s_y.x, ch_freq, ch_damp, dt)
	r["cur_chest_y"] = c_y.x
	r["vel_chest_y"] = c_y.y
	var c_z := _spring_step(float(r.get("cur_chest_z", 0.0)), float(r.get("vel_chest_z", 0.0)), s_z.x, ch_freq, ch_damp, dt)
	r["cur_chest_z"] = c_z.x
	r["vel_chest_z"] = c_z.y

	var sh_s := _spring_step(float(r.get("cur_shoulder_lift", 0.0)), float(r.get("vel_shoulder_lift", 0.0)), target_shoulder_lift, (8.2 if crisp_mood else 4.6) * char_freq_mul, maxf(0.64, char_damp), dt)
	r["cur_shoulder_lift"] = sh_s.x
	r["vel_shoulder_lift"] = sh_s.y

	var sm := 1.0 - exp(-dt * (8.5 if crisp_mood else 4.5))
	r["cur_neck_stretch"] = lerpf(float(r["cur_neck_stretch"]), target_stretch, sm)
	r["cur_arm_raise"] = lerpf(float(r["cur_arm_raise"]), target_arm_raise, 1.0 - exp(-dt * 4.5))
	r["cur_arm_slam"] = lerpf(float(r["cur_arm_slam"]), target_arm_slam, 1.0 - exp(-dt * 10.0))
	r["cur_arm_point"] = lerpf(float(r.get("cur_arm_point", 0.0)), target_arm_point, 1.0 - exp(-dt * 7.5))

	# Subtle ambient micro-glances when idle so seated rivals organically scan the table instead of staring frozen!
	var mg_yaw := 0.0
	if r["mood"] == "idle" and social_act == "" and idle_act == "none" and micro_kind == "" and not _any_roulette and snipe_highlight_id == "":
		var mg_t := float(r.get("micro_glance_t", 0.0))
		if mg_t > 0.0:
			mg_t = maxf(0.0, mg_t - dt)
			r["micro_glance_t"] = mg_t
			mg_yaw = float(r.get("micro_glance_yaw", 0.0)) * _trapezoid_beat(1.35 - mg_t, 0.24, 0.78, 0.33)
		else:
			var mg_cd := float(r.get("micro_glance_cd", 2.6)) - dt
			if mg_cd <= 0.0:
				r["micro_glance_t"] = 1.35
				r["micro_glance_yaw"] = randf_range(-0.34, 0.34) * (0.65 if cid == "deadpan-shiba" else 1.0)
				r["micro_glance_cd"] = randf_range(2.2, 4.4) if cid == "clucky" else randf_range(3.2, 5.8)
			else:
				r["micro_glance_cd"] = mg_cd

	# Purposeful Gaze Tracking via critically-damped springs (supports Buyer Merchant<->Box glances, Dread Owl/Revolver glances, Speaker glances & Remote Head-Look!)
	var eff_look_target: Vector3 = r["look_target"]
	if micro_focus_box:
		eff_look_target = Vector3(mystery_box.global_position.x, TABLE_Y + 0.15, mystery_box.global_position.z)
	elif micro_focus_player:
		eff_look_target = cam_base_pos
	elif _current_phase == "BUYER_DECISION" and pid == _active_actor_id and social_act == "" and r["mood"] in ["consider", "idle"]:
		# Active buyer alternates suspicious glances between the Mystery Box and the Merchant's face every ~1.1s!
		r["buyer_glance_t"] = float(r.get("buyer_glance_t", 0.0)) + dt
		var cycle := fmod(float(r["buyer_glance_t"]), 2.2)
		var merch_seat := _pid_to_seat(_merchant_id)
		var merch_face: Vector3 = cam_base_pos if merch_seat == 0 else (SEATS[merch_seat]["pos"] + Vector3(0.0, 1.48, 0.0))
		var box_pt := Vector3(mystery_box.global_position.x, TABLE_Y + 0.16, mystery_box.global_position.z)
		eff_look_target = merch_face if cycle >= 1.1 else box_pt
	elif dread >= 0.42 and r["mood"] == "idle" and social_act == "" and not _any_roulette and snipe_highlight_id == "":
		# Periodic nervous glances toward Landlord Owl (when broke) or table center/revolver (when high roulette odds)
		var dg_t := float(r.get("dread_glance_t", 0.0))
		if dg_t > 0.0:
			dg_t = maxf(0.0, dg_t - dt)
			r["dread_glance_t"] = dg_t
			var owl_pt := Vector3(0.58, 1.75, -3.10)
			var broke_now := int(r.get("chips", 9999)) < int(r.get("rent_amount", 600))
			eff_look_target = owl_pt if broke_now else Vector3(0.0, TABLE_Y + 0.18, 0.0)
		else:
			var dg_cd := float(r.get("dread_glance_timer", 5.5)) - dt
			if dg_cd <= 0.0:
				r["dread_glance_t"] = 0.95
				r["dread_glance_timer"] = randf_range(4.8, 8.2)
			else:
				r["dread_glance_timer"] = dg_cd
	elif _active_speaker_pid != "" and _active_speaker_pid != pid and r["mood"] == "idle" and social_act == "" and not _any_roulette and snipe_highlight_id == "":
		# Subtle bystander gaze toward active mic speaker (including Seat 0 local mic!)
		var sp_seat_pos: Vector3 = SEATS[_pid_to_seat(_active_speaker_pid)]["pos"]
		var sp_pos: Vector3 = cam_base_pos if _active_speaker_pid == "p0" else (sp_seat_pos + Vector3(0.0, 1.48, 0.0))
		eff_look_target = eff_look_target.lerp(sp_pos, 0.65)

	var local_t := root.to_local(eff_look_target)
	var base_dyaw := atan2(local_t.x, local_t.z)
	var base_dpitch := -atan2(local_t.y - 1.42, Vector2(local_t.x, local_t.z).length() + 0.18)
	if bool(r.get("remote_look_active", false)) and r["mood"] != "roulette" and social_act != "slam_point":
		base_dyaw = float(r.get("remote_look_yaw", 0.0))
		base_dpitch = -float(r.get("remote_look_pitch", -0.18))
	if social_act == "coin_flip" and (cid == "don-porky" or cid == "clucky") and social_u >= 0.22 and social_u < 0.76:
		# Release downward tabletop gaze so Porky & Clucky visibly tilt UP tracking the coin (Foxy & Shiba stay dead-level!)
		var track_arc := sin(clampf((social_u - 0.24) / 0.515, 0.0, 1.0) * PI)
		base_dpitch = lerpf(base_dpitch, -0.06, track_arc)
	elif social_act == "drink":
		# Release downward tabletop stare & center head cleanly toward the glass during active sip (zero sideways spill or snout clip!)
		var d_gaze_rel := _trapezoid_beat(social_t - 0.36, 0.28, 2.08 if cid == "madame-foxy" else 1.72, 0.34)
		base_dpitch = lerpf(base_dpitch, 0.0, d_gaze_rel)
		var d_sip_focus := _drink_sip_focus(cid, social_t)
		base_dyaw = lerpf(base_dyaw, 0.0, (0.96 if cid == "deadpan-shiba" else 0.92) * d_sip_focus)
	var max_gaze_yaw := 0.68 if cid == "don-porky" else 0.86
	var dyaw := clampf(base_dyaw + mood_extra_yaw + mg_yaw, -max_gaze_yaw, max_gaze_yaw)
	var min_pitch := -0.60 if social_act == "coin_flip" else -0.46
	var dpitch := clampf(base_dpitch + mood_extra_pitch, min_pitch, 0.42)
	var hd_freq := (10.2 if (crisp_mood or clucky_snap or bool(r.get("remote_look_active", false))) else (7.6 if social_act == "drink" else 4.8)) * char_freq_mul
	var hd_damp := maxf(0.58, char_damp - (0.08 if (crisp_mood or clucky_snap) else 0.0))
	var hy := _spring_step(float(r["cur_yaw"]), float(r.get("vel_yaw", 0.0)), dyaw, hd_freq, hd_damp, dt)
	r["cur_yaw"] = hy.x
	r["vel_yaw"] = hy.y
	var hp := _spring_step(float(r["cur_pitch"]), float(r.get("vel_pitch", 0.0)), dpitch, hd_freq, hd_damp, dt)
	r["cur_pitch"] = hp.x
	r["vel_pitch"] = hp.y
	var hr := _spring_step(float(r.get("cur_head_roll", 0.0)), float(r.get("vel_head_roll", 0.0)), target_head_roll, hd_freq * 0.9, hd_damp, dt)
	r["cur_head_roll"] = hr.x
	r["vel_head_roll"] = hr.y

	var yaw: float = hy.x
	var pitch: float = hp.x
	var head_roll: float = hr.x
	var stretch: float = float(r["cur_neck_stretch"])
	var arm_raise: float = float(r["cur_arm_raise"])
	var arm_slam: float = float(r["cur_arm_slam"])
	var arm_point: float = float(r["cur_arm_point"])
	var sh_lift: float = sh_s.x

	# Highlight Snipe target dramatically while dimming other seats
	var base_rim := 0.58 if int(r["seat"]) != 2 else 0.42
	var target_rim := 2.8 if pid == snipe_highlight_id else (0.15 if snipe_highlight_id != "" else base_rim)
	rim.light_energy = lerpf(rim.light_energy, target_rim, dt * 5.0)

	r["shot_kick"] = lerpf(float(r.get("shot_kick", 0.0)), 0.0, 1.0 - exp(-dt * 6.5))
	r["shot_flinch"] = lerpf(float(r.get("shot_flinch", 0.0)), 0.0, 1.0 - exp(-dt * 3.8))
	var shot_kick: float = float(r["shot_kick"])
	var shot_flinch: float = float(r["shot_flinch"])

	var temple_factor := clampf((arm_raise - 0.56) / 0.44, 0.0, 1.0)
	var fear_tilt := (-0.18 * temple_factor) - (0.20 * shot_flinch)
	var fear_yaw := (0.20 * temple_factor) + (0.22 * shot_flinch)

	# Share gaze yaw naturally down Spine/Chest so bulky characters (especially Don Porky) turn their
	# shoulders instead of twisting a thick neck 55° over a frozen suit collar!
	var gaze_sp_frac := 0.20 if cid == "don-porky" else 0.12
	var gaze_ch_frac := 0.22 if cid == "don-porky" else 0.14
	var gaze_nk_frac := 0.22 if cid == "don-porky" else 0.28
	var gaze_hd_frac := 0.36 if cid == "don-porky" else 0.46
	var sp_x := s_x.x - 0.05 * temple_factor - 0.06 * shot_flinch
	var sp_y := s_y.x + yaw * gaze_sp_frac
	var sp_z := s_z.x
	var ch_x := c_x.x - 0.05 * temple_factor - 0.06 * shot_flinch
	var ch_y := c_y.x + yaw * gaze_ch_frac
	var ch_z := c_z.x
	if has_chest:
		_set_bone_euler(skel, bones, "Hips", Vector3(0.0, sp_y * 0.14, sp_z * 0.18))
		_set_bone_euler(skel, bones, "Spine", Vector3(sp_x * 0.45, sp_y * 0.42, sp_z * 0.45))
		_set_bone_euler(skel, bones, "Chest", Vector3(ch_x * 0.55, ch_y * 0.58, ch_z * 0.55))
	else:
		_set_bone_euler(skel, bones, "Spine", Vector3(sp_x, sp_y, sp_z))

	var nk_yaw := clampf(yaw * gaze_nk_frac + fear_yaw * 0.35, -0.32, 0.32)
	var hd_yaw := clampf(yaw * gaze_hd_frac + fear_yaw * 0.65, -0.44, 0.44)
	_set_bone_euler(skel, bones, "Neck", Vector3(pitch * 0.36, nk_yaw, (fear_tilt + head_roll) * 0.45), Vector3(1.0, stretch, 1.0))
	_set_bone_euler(skel, bones, "Head", Vector3(pitch * 0.64 - 0.10 * shot_flinch, hd_yaw, fear_tilt + head_roll))

	# Expressive Jaw hinge strictly capped against horror stretch (Voice Lip-Sync with 21 rad/s syllable ripple <= 0.16 rad!)
	var jaw_rad := 0.0
	if shock_w > 0.05:
		jaw_rad = clampf(shock_w * 0.11 + jaw_w * 0.08, 0.0, 0.14)
	elif social_act == "laugh":
		var l_j_env := _trapezoid_beat(social_t, 0.14, maxf(0.1, float(r.get("social_dur", 2.55))) * 0.72, 0.56)
		match cid:
			"don-porky":
				var l_j_p := 0.5 + 0.5 * sin((social_t - 0.12) * 2.15 * TAU)
				jaw_rad = clampf(lerpf(0.04, 0.175, l_j_p) * l_j_env, 0.0, 0.175)
			"clucky":
				var l_j_c := 0.5 + 0.5 * sin((social_t - 0.10) * 3.85 * TAU)
				jaw_rad = clampf(lerpf(0.04, 0.175, l_j_c) * l_j_env, 0.0, 0.175)
			"madame-foxy":
				var l_j_f := 0.5 + 0.5 * sin((social_t - 0.16) * 2.75 * TAU)
				jaw_rad = clampf(lerpf(0.03, 0.115, l_j_f) * l_j_env, 0.0, 0.12)
			_:
				var snort_j := (
					exp(-pow((social_u - 0.22) / 0.036, 2.0))
					+ exp(-pow((social_u - 0.36) / 0.036, 2.0))
					+ exp(-pow((social_u - 0.50) / 0.038, 2.0))
				)
				jaw_rad = clampf(0.095 * snort_j, 0.0, 0.10)
	else:
		var talk_ripple_j := 0.68 + 0.32 * sin(elapsed * 21.0 + off)
		var voice_jaw := clampf(v_cur * 0.16 * talk_ripple_j, 0.0, 0.16)
		var expr_jaw := clampf(jaw_w * (0.14 if cid == "deadpan-shiba" else 0.18), 0.0, 0.18)
		jaw_rad = clampf(maxf(voice_jaw, expr_jaw), 0.0, 0.16 if v_cur > 0.04 else 0.18)
	_set_bone_euler(skel, bones, "Jaw", Vector3(jaw_rad, 0.0, 0.0))
	var ear_perk := shock_w * 0.34 + panic_w * 0.16 - angry_w * 0.22 + smirk_w * 0.06
	# True 2nd-order spring-damper inertia on Ears & Comb so every head turn, shock & laugh visibly whips and bounces!
	var ear_drive := clampf(-hy.y * 0.10 - hr.y * 0.12 - s_x.y * 0.08, -0.26, 0.26)
	var ear_sp := _spring_step(float(r.get("ear_p", 0.0)), float(r.get("ear_v", 0.0)), ear_drive, 11.0, 0.48, dt)
	r["ear_p"] = ear_sp.x; r["ear_v"] = ear_sp.y
	var comb_drive := clampf(-hy.y * 0.14 - hp.y * 0.12 - hr.y * 0.14, -0.36, 0.36)
	var comb_sp := _spring_step(float(r.get("comb_p", 0.0)), float(r.get("comb_v", 0.0)), comb_drive, 12.5, 0.40, dt)
	r["comb_p"] = comb_sp.x; r["comb_v"] = comb_sp.y
	var ear_l_m: Vector3 = r.get("_micro_ear_l_extra", Vector3.ZERO)
	var ear_r_m: Vector3 = r.get("_micro_ear_r_extra", Vector3.ZERO)
	var comb_m: Vector3 = r.get("_micro_comb_extra", Vector3.ZERO)
	if social_act == "laugh" and cid == "deadpan-shiba":
		# Signature Shiba snort-laugh ear twitches synced to the 3 crisp snort-nods!
		var tw1 := exp(-pow((social_u - 0.22) / 0.035, 2.0))
		var tw2 := exp(-pow((social_u - 0.36) / 0.035, 2.0))
		var tw3 := exp(-pow((social_u - 0.50) / 0.038, 2.0))
		ear_l_m += Vector3(-0.18 * (tw1 + tw3), 0.0, -0.30 * tw1 + 0.16 * tw2 - 0.22 * tw3)
		ear_r_m += Vector3(-0.18 * (tw2 + tw3), 0.0, -0.16 * tw1 + 0.32 * tw2 + 0.22 * tw3)
	_set_bone_skeleton_euler(skel, bones, "Ear_L", Vector3(-ear_perk * 0.5 + ear_sp.x * 0.55, 0.0, -ear_perk + ear_sp.x) + ear_l_m)
	_set_bone_skeleton_euler(skel, bones, "Ear_R", Vector3(-ear_perk * 0.5 + ear_sp.x * 0.55, 0.0, ear_perk + ear_sp.x) + ear_r_m)
	_set_bone_skeleton_euler(skel, bones, "Comb", Vector3(-0.20 * shock_w + comb_sp.x * 0.5, 0.0, comb_sp.x) + comb_m)

	# Calm slow breathing on Shoulders (same 0.25-0.31 Hz breath_phase!)
	var breathe_sh := sin(breath_phase) * 0.008
	var right_ik_active := arm_raise > 0.01 or social_act != ""
	var drink_sh_protract := 0.0
	if social_act == "drink":
		drink_sh_protract = 0.42 * _drink_reach_lean(cid, social_t)
		if cid == "deadpan-shiba":
			drink_sh_protract = maxf(drink_sh_protract, 0.24 * _drink_sip_focus(cid, social_t))
	_set_bone_skeleton_euler(skel, bones, "Shoulder_L", Vector3(0.0, 0.0, (sh_lift + breathe_sh) * 0.72))
	_set_bone_skeleton_euler(skel, bones, "Shoulder_R", Vector3(0.0, drink_sh_protract, -(sh_lift + breathe_sh) * 0.72 * (0.25 if right_ik_active else 1.0)))

	var arm_sm := 1.0 - exp(-dt * (10.0 if crisp_mood else 5.5))
	r["cur_arm_l"] = (r.get("cur_arm_l", Vector3.ZERO) as Vector3).lerp(arm_l_extra, arm_sm)
	r["cur_forearm_l"] = (r.get("cur_forearm_l", Vector3.ZERO) as Vector3).lerp(forearm_l_extra, arm_sm)
	r["cur_arm_r"] = (r.get("cur_arm_r", Vector3.ZERO) as Vector3).lerp(arm_r_extra, arm_sm)
	r["cur_forearm_r"] = (r.get("cur_forearm_r", Vector3.ZERO) as Vector3).lerp(forearm_r_extra, arm_sm)
	r["cur_hand_l"] = (r.get("cur_hand_l", Vector3.ZERO) as Vector3).lerp(hand_l_extra, arm_sm)
	r["cur_hand_r"] = (r.get("cur_hand_r", Vector3.ZERO) as Vector3).lerp(hand_r_extra, arm_sm)
	var sm_arm_l: Vector3 = r["cur_arm_l"]
	var sm_forearm_l: Vector3 = r["cur_forearm_l"]
	var sm_arm_r: Vector3 = r["cur_arm_r"]
	var sm_forearm_r: Vector3 = r["cur_forearm_r"]
	var sm_hand_l: Vector3 = r["cur_hand_l"]
	var sm_hand_r: Vector3 = r["cur_hand_r"]

	var char_fwd_s := root.global_transform.basis.z.normalized()
	var char_left_s := root.global_transform.basis.x.normalized()
	var seated_palm_down := Basis(char_left_s, Vector3.UP, char_fwd_s).orthonormalized()
	var seated_defensive := Basis(char_left_s, -char_fwd_s, Vector3.UP).orthonormalized()
	var rim_min_s := _get_rim_min_skel_y(r, 0.962)
	var rest_wr_r_s := _get_seated_rest_wrist(r, "R")
	var rest_wr_l_s := _get_seated_rest_wrist(r, "L")

	# Right Arm Priority:
	# 1. Roulette Gun-Holding IK (live Head-pose world transform + continuous IK blend=1.0 on has_legs -> ZERO pop-back!)
	# 2. AI 3rd-Person Social Emotes (Drink / Smoke / Slam-Point / Laugh / Coin-Flip)
	# 3. Table Slam + push follow-through
	# 4. Accusing Finger-Point
	# 5. Expressive Seated Full-Body IK Gestures (Box reach/cup, Pass wave, Buy grab, Shock/Flinch/Snipe hands-up, Palm-Down rest!)
	if arm_raise > 0.01 and bones.has("Head"):
		var h_idx_r: int = int(bones["Head"]["idx"])
		var head_pose: Transform3D = skel.get_bone_global_pose(h_idx_r)
		var head_cur_pos: Vector3 = head_pose.origin
		var mid_wrist := Vector3(-0.29, head_cur_pos.y - 0.19, 0.32)
		var temple_base := Vector3(-0.37, head_cur_pos.y + 0.01, 0.23)
		var temple_head_local := Vector3(-0.12, 0.11, 0.05)
		var ik_pole := Vector3(-0.76, -0.58, 0.30)
		if cid == "don-porky":
			mid_wrist = Vector3(-0.37, head_cur_pos.y - 0.18, 0.35)
			temple_base = Vector3(-0.46, head_cur_pos.y + 0.02, 0.25)
			temple_head_local = Vector3(-0.14, 0.13, 0.06)
			ik_pole = Vector3(-0.84, -0.48, 0.24)
		elif cid == "deadpan-shiba":
			mid_wrist = Vector3(-0.32, head_cur_pos.y - 0.19, 0.33)
			temple_base = Vector3(-0.40, head_cur_pos.y + 0.01, 0.24)
			temple_head_local = Vector3(-0.13, 0.11, 0.05)

		var wrist_base := mid_wrist.lerp(temple_base, temple_factor)
		# Tiny 0.002m realistic hand tension ONLY while aiming at temple (zero frantic thrashing!)
		var tension_amp := 0.0020 * temple_factor if rstage == "aim_temple" else 0.0
		var subtle_tension := Vector3(sin(elapsed * 7.2 + off), cos(elapsed * 8.6 + off), 0.0) * tension_amp
		var kick_offset := Vector3(-0.075, 0.085, 0.04) * shot_kick
		var solved_wrist := wrist_base + subtle_tension + kick_offset
		var ik_blend := minf(1.0, arm_raise * 1.25)
		var eff_wrist := rest_wr_r_s.lerp(solved_wrist, ik_blend) if has_legs else solved_wrist
		eff_wrist.y = maxf(eff_wrist.y, rim_min_s)
		r["last_rw_skel"] = eff_wrist
		_solve_right_arm_ik(skel, bones, eff_wrist, 1.0 if has_legs else ik_blend, ik_pole)

		# Exact world-space aim using live posed Head transform (fixes ±20cm seat_base_pos & head-tilt offset!)
		var mid_aim := skel.global_transform * (head_pose * Vector3(-0.08, 0.04, 0.56))
		var temple_aim := skel.global_transform * (head_pose * (temple_head_local + Vector3(0.0, 0.16 * shot_kick, 0.0)))
		var aim_world := mid_aim.lerp(temple_aim, temple_factor)
		var pivot_world := skel.global_transform * eff_wrist
		if skel != null and bones.has("Hand_R"):
			var h_idx: int = int(bones["Hand_R"]["idx"])
			pivot_world = skel.global_transform * skel.get_bone_global_pose(h_idx).origin
		var aim_dir := (aim_world - pivot_world).normalized()
		if aim_dir.length_squared() > 0.01:
			var up_ref := Vector3.UP
			var right_v := up_ref.cross(aim_dir).normalized()
			if right_v.length_squared() < 0.001:
				right_v = Vector3.RIGHT
			var true_up := aim_dir.cross(right_v).normalized()
			var desired_rev_basis := Basis(right_v, true_up, aim_dir)
			if has_legs:
				_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, _revolver_hand_local_basis(), desired_rev_basis, ik_blend, 1.0)
			else:
				_aim_hand_bone_with_prop(skel, bones, _revolver_hand_local_basis(), desired_rev_basis, ik_blend)
	elif social_act != "" and bones.has("Head") and bones.has("Hand_R"):
		_tick_ai_social_arm(pid, r, social_act, social_t, social_u, dt)
	elif arm_slam > 0.01 and bones.has("Hand_R"):
		var slam_y := 0.0
		var slam_z := 0.055
		if mt < 0.22:
			slam_y = lerpf(0.0, 0.21, _ease_in_out_cubic(mt / 0.22))
		elif mt < 0.33:
			slam_y = lerpf(0.21, -0.024, pow((mt - 0.22) / 0.11, 2.0))
		else:
			var su := _ease_in_out_cubic(clampf((mt - 0.33) / 0.45, 0.0, 1.0))
			slam_y = lerpf(-0.024, 0.0, su)
			# Subtle forward box-shove follow-through right after price slam!
			slam_z = lerpf(0.11, 0.0, su)
		var slam_wr := rest_wr_r_s + Vector3(0.0, slam_y, slam_z)
		slam_wr.y = maxf(slam_wr.y, _get_rim_min_skel_y(r, 0.954))
		var eff_slam := rest_wr_r_s.lerp(slam_wr, arm_slam) if has_legs else slam_wr
		r["last_rw_skel"] = eff_slam
		_solve_right_arm_ik(skel, bones, eff_slam, 1.0 if has_legs else arm_slam, Vector3(-0.92, -0.22, 0.16))
		if has_legs:
			_aim_hand_bone_side(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, 1.0)
		else:
			_set_bone_euler(skel, bones, "Hand_R", Vector3(0.18 * arm_slam, 0.0, 0.0))
	elif arm_point > 0.01 and bones.has("Hand_R") and bones.has("Head"):
		# Rock-steady dramatic accusing finger-point extended across the table (ZERO wrist buzz or pop-back!)
		var head_p: Vector3 = skel.get_bone_global_pose(int(bones["Head"]["idx"])).origin
		var point_wr := Vector3(-0.12, maxf(_get_rim_min_skel_y(r, 0.95), head_p.y - 0.22), 0.56 - seat_base_pos.z)
		var eff_pt := rest_wr_r_s.lerp(point_wr, arm_point) if has_legs else point_wr
		r["last_rw_skel"] = eff_pt
		_solve_right_arm_ik(skel, bones, eff_pt, 1.0 if has_legs else arm_point, Vector3(-0.65, -0.65, 0.18))
		if has_legs:
			var point_basis := Basis(char_left_s, Vector3.UP, char_fwd_s).orthonormalized()
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, _point_hand_local_basis(), point_basis, arm_point, 1.0)
		else:
			_set_bone_euler(skel, bones, "Hand_R", Vector3(-0.16 * arm_point, 0.0, 0.0))
	elif has_legs:
		# Full-body seated rig: LIVING per-character 2-hand IK + smooth wrist tracking + wrist articulation (0 rim clipping!)
		var breath_w_r := sin(breath_phase) * 0.009 + sin(breath_phase * 1.618 + 0.7) * 0.003
		var target_r := rest_wr_r_s + Vector3(sin(breath_phase * 0.5) * 0.008, breath_w_r, cos(breath_phase) * 0.006)
		var pole_r := Vector3(-0.96, -0.14, -0.06) if (cid == "deadpan-shiba" or cid == "don-porky") else Vector3(-0.94, -0.14, 0.14)
		var r_hand_mode := "palm_down"
		var r_hand_blend := 0.0
		var r_custom_basis := seated_palm_down
		var r_wr_pitch := sin(breath_phase) * 0.055
		var r_wr_roll := cos(breath_phase * 0.5) * 0.045

		# Living Idle-Beat Right-Hand Storytelling!
		if r["mood"] == "idle" and idle_act != "none":
			var ia_t := float(r.get("idle_act_t", 0.0))
			var ia_env := _trapezoid_beat(ia_t, float(r.get("idle_act_in", 0.55)), float(r.get("idle_act_hold", 1.80)), float(r.get("idle_act_out", 0.65)))
			match idle_act:
				"boss_chin_raise":
					# Don Porky: 3 slow heavy boss finger-thumps on the rim while smirking!
					var thump := pow(maxf(0.0, sin(ia_t * 2.1 * TAU)), 1.6) * ia_env
					target_r += Vector3(-0.02 * ia_env, 0.032 * thump, -0.015 * ia_env)
					r_wr_pitch += 0.22 * thump
				"boss_lean_box":
					target_r += Vector3(0.035 * ia_env, 0.015 * ia_env, 0.065 * ia_env)
				"clucky_double_take":
					target_r += Vector3(0.035 * ia_env, 0.040 * ia_env, -0.025 * ia_env)
					r_wr_pitch += 0.18 * ia_env
				"clucky_box_peer":
					var jit := sin(ia_t * 7.0 * TAU) * 0.008 * ia_env
					target_r += Vector3(0.02 * ia_env, 0.022 * ia_env + jit, 0.055 * ia_env)
				"foxy_feline_smirk":
					target_r += Vector3(0.02 * ia_env, 0.016 * ia_env, 0.055 * ia_env)
					r_wr_roll -= 0.14 * ia_env
				"foxy_lean_poise":
					target_r += Vector3(0.03 * ia_env, 0.025 * ia_env, 0.055 * ia_env)
				"shiba_heavy_sigh":
					target_r += Vector3(0.0, 0.016 * ia_env, 0.025 * ia_env)
		elif r["mood"] == "idle" and micro_kind != "":
			var ma_t_h := float(r.get("_micro_act_t", 0.0))
			var ma_dur_h := maxf(0.4, float(r.get("_micro_act_dur", 2.4)))
			var ma_env_h := _trapezoid_beat(ma_t_h, ma_dur_h * 0.22, ma_dur_h * 0.54, ma_dur_h * 0.24)
			match micro_kind:
				"table_finger_drum":
					# Don Porky: impatient rhythmic right-hand finger taps on the felt near his chips (strictly >= rim_min_s!)
					var drum_tap := pow(maxf(0.0, sin(ma_t_h * 3.0 * TAU)), 1.6) * ma_env_h
					target_r += Vector3(-0.025 * ma_env_h, 0.028 * drum_tap, 0.030 * ma_env_h)
					r_wr_pitch += 0.26 * drum_tap
				"belly_pat_smug":
					var pat_r := pow(maxf(0.0, sin(ma_t_h * 2.2 * TAU)), 1.4) * ma_env_h
					target_r += Vector3(-0.015 * ma_env_h, 0.034 * pat_r, -0.020 * ma_env_h)
					r_wr_pitch += 0.16 * pat_r
				"nervous_neck_tuck":
					var tuck_e := _trapezoid_beat(ma_t_h - 0.65, 0.22, 0.88, 0.30)
					target_r += Vector3(0.022 * tuck_e, 0.042 * tuck_e, -0.022 * tuck_e)
					r_wr_pitch += 0.16 * tuck_e
				"poised_wrist_flourish":
					# Madame Foxy: graceful forearm/wrist check near her whiskey glass (strictly clear of rim & torso!)
					var fl_sway := sin(ma_t_h * 1.15 * TAU) * ma_env_h
					target_r += Vector3(-0.038 * ma_env_h + 0.012 * fl_sway, 0.052 * ma_env_h + 0.014 * absf(fl_sway), 0.032 * ma_env_h)
					r_wr_pitch += 0.26 * ma_env_h
					r_wr_roll -= 0.34 * ma_env_h + 0.12 * fl_sway

		if r["mood"] == "flinch_nearby" or r["mood"] == "shock" or is_snipe_victim:
			var rec_w := 1.0 if is_snipe_victim else (
				_trapezoid_beat(mt, 0.12, 0.45, 0.72) * clampf(float(r.get("flinch_amp", 1.0)), 0.40, 1.30)
				if r["mood"] == "flinch_nearby"
				else _trapezoid_beat(mt, 0.16, 0.85, 0.78)
			)
			rec_w = clampf(rec_w, 0.0, 1.15)
			# Per-character shock height: Clucky full cartoon hands-up, Shiba deadpan micro-recoil!
			var sh_h := 0.30 if cid == "clucky" else (0.09 if cid == "deadpan-shiba" else (0.22 if cid == "madame-foxy" else 0.21))
			target_r = rest_wr_r_s + Vector3(-0.08 * rec_w, sh_h * rec_w, -0.04 * rec_w)
			pole_r = Vector3(-0.92, -0.26, 0.16)
			r_hand_mode = "defensive"
			r_hand_blend = clampf(rec_w * (0.45 if cid == "deadpan-shiba" else 1.0), 0.0, 1.0)
		elif r["mood"] == "pass":
			# Per-character Pass gesture: Porky huge boss wave, Clucky frantic recoil, Foxy aloof flick, Shiba cold low push!
			var pw := _trapezoid_beat(mt, 0.16, 0.62, 0.50)
			var wave_u := clampf((mt - 0.12) / 0.78, 0.0, 1.0)
			var wave_sweep := sin(wave_u * PI)
			match cid:
				"don-porky":
					target_r = rest_wr_r_s + Vector3(-0.18 * pw - 0.18 * wave_sweep, 0.22 * pw, 0.08 * pw)
					r_hand_mode = "custom"
					r_hand_blend = pw
					r_custom_basis = (Basis(char_fwd_s, -0.75 * wave_sweep) * Basis(Vector3.UP, -0.55 * wave_sweep) * seated_defensive).orthonormalized()
				"clucky":
					target_r = rest_wr_r_s + Vector3(-0.14 * pw, 0.26 * pw, -0.05 * pw)
					r_hand_mode = "defensive"
					r_hand_blend = pw
				"madame-foxy":
					target_r = rest_wr_r_s + Vector3(-0.12 * pw - 0.12 * wave_sweep, 0.19 * pw, 0.06 * pw)
					r_hand_mode = "custom"
					r_hand_blend = pw
					r_custom_basis = (Basis(char_fwd_s, -0.55 * wave_sweep) * Basis(char_left_s, 0.35 * pw) * seated_defensive).orthonormalized()
				_:
					target_r = rest_wr_r_s + Vector3(-0.07 * pw, 0.08 * pw, 0.05 * pw)
					r_wr_pitch += 0.32 * pw
			pole_r = Vector3(-0.92, -0.24, 0.20)
		elif r["mood"] == "buy":
			var bu := _trapezoid_beat(mt, 0.18, 0.38, 0.42)
			var box_sk := skel.to_local(mystery_box.global_position)
			var reach_r := rest_wr_r_s + Vector3(0.06, 0.06, 0.18)
			if box_sk.z > 0.18 and box_sk.z < 0.96 and absf(box_sk.x) < 0.60:
				reach_r = Vector3(clampf(box_sk.x - 0.18, -0.44, -0.10), maxf(rim_min_s + 0.04, box_sk.y + 0.09), clampf(box_sk.z - 0.02, 0.32, 0.62))
			target_r = rest_wr_r_s.lerp(reach_r, bu)
			r_wr_pitch += 0.16 * bu
			pole_r = Vector3(-0.90, -0.22, 0.24)
		elif r["mood"] == "peek":
			var pe := _ease_in_out_cubic(clampf(mt / 0.38, 0.0, 1.0))
			var box_sk := skel.to_local(mystery_box.global_position)
			var peek_r := rest_wr_r_s + Vector3(0.05, 0.06, 0.12)
			if cid == "clucky":
				# Clucky keeps hands tucked cautiously back while craning neck forward!
				peek_r = rest_wr_r_s + Vector3(-0.03, 0.07, -0.02)
			elif box_sk.z > 0.15 and box_sk.z < 0.92 and absf(box_sk.x) < 0.58:
				peek_r = Vector3(clampf(box_sk.x - 0.19, -0.44, -0.12), maxf(rim_min_s + 0.05, box_sk.y + 0.12), clampf(box_sk.z - 0.05, 0.30, 0.58))
			target_r = rest_wr_r_s.lerp(peek_r, pe)
			r_wr_pitch += (0.28 if cid == "madame-foxy" else 0.12) * pe
		elif r["mood"] == "consider":
			var ce := _ease_in_out_cubic(clampf(mt / 0.36, 0.0, 1.0))
			match cid:
				"don-porky":
					var drum := pow(maxf(0.0, sin(mt * 2.4 * TAU)), 1.5) * ce
					target_r = rest_wr_r_s + Vector3(-0.03 * ce, 0.032 * drum + breath_w_r, -0.02 * ce)
					r_wr_pitch += 0.22 * drum
				"clucky":
					var fid := sin(mt * 4.5 * TAU) * 0.014 * ce
					target_r = rest_wr_r_s + Vector3(0.03 * ce + fid, 0.045 * ce + absf(fid), 0.03 * ce)
				"madame-foxy":
					var ftap := maxf(0.0, sin(mt * 3.0 * TAU)) * 0.016 * ce
					target_r = rest_wr_r_s + Vector3(0.02 * ce, 0.035 * ce + ftap, 0.04 * ce)
					r_wr_roll -= 0.18 * ce
				_:
					target_r = rest_wr_r_s + Vector3(0.0, 0.022 * ce + breath_w_r, 0.02 * ce)
		elif r["mood"] == "smug":
			var lean_e := _trapezoid_beat(mt, 0.28, 1.40, 0.65)
			var ch_b := sin(mt * 2.2 * TAU) * _trapezoid_beat(mt, 0.18, 0.95, 0.35)
			if cid == "don-porky":
				target_r = rest_wr_r_s + Vector3(-0.05 * lean_e, 0.06 * lean_e + ch_b * 0.028, -0.04 * lean_e)
				r_wr_pitch += 0.18 * lean_e + ch_b * 0.16
			elif cid == "madame-foxy":
				target_r = rest_wr_r_s + Vector3(-0.04 * lean_e, 0.08 * lean_e, 0.02 * lean_e)
				r_wr_roll -= 0.28 * lean_e
			elif cid == "clucky":
				target_r = rest_wr_r_s + Vector3(-0.07 * lean_e, 0.09 * lean_e + absf(ch_b) * 0.02, -0.02 * lean_e)
			else:
				target_r = rest_wr_r_s + Vector3(0.0, 0.02 * lean_e + breath_w_r, 0.0)

		target_r.y = maxf(target_r.y, rim_min_s)
		if not bool(r.get("wr_skel_init", false)):
			r["cur_wr_r_skel"] = target_r
		var wr_sm_r := 1.0 - exp(-dt * (15.0 if crisp_mood else 10.0))
		var sm_target_r: Vector3 = (r.get("cur_wr_r_skel", target_r) as Vector3).lerp(target_r, wr_sm_r)
		sm_target_r.y = maxf(sm_target_r.y, rim_min_s)
		r["cur_wr_r_skel"] = sm_target_r
		r["last_rw_skel"] = sm_target_r
		_solve_arm_ik(skel, bones, "R", sm_target_r, 1.0, pole_r)
		var r_artic_palm := (Basis(char_left_s, r_wr_pitch) * Basis(char_fwd_s, r_wr_roll) * seated_palm_down).orthonormalized()
		if r_hand_mode == "defensive":
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), r_artic_palm, _palm_down_hand_local_basis(), seated_defensive, r_hand_blend, 1.0)
		elif r_hand_mode == "custom":
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), r_artic_palm, _palm_down_hand_local_basis(), r_custom_basis, r_hand_blend, 1.0)
		else:
			_aim_hand_bone_side(skel, bones, "R", _palm_down_hand_local_basis(), r_artic_palm, 1.0)
	elif r["mood"] == "flinch_nearby" or r["mood"] == "shock" or is_snipe_victim:
		_set_bone_skeleton_euler(skel, bones, "UpperArm_R", sm_arm_r)
		_set_bone_euler(skel, bones, "ForeArm_R", sm_forearm_r)
		_set_bone_euler(skel, bones, "Hand_R", Vector3(-0.18, 0.0, 0.0))
	else:
		# Rock-steady relaxed right arm resting calmly near table rim (0.0075 rad slow breathing ONLY!)
		var arm_breathe_r := sin(breath_phase) * 0.0075
		_set_bone_skeleton_euler(skel, bones, "UpperArm_R", Vector3(arm_breathe_r, 0.0, 0.0) + sm_arm_r)
		_set_bone_euler(skel, bones, "ForeArm_R", sm_forearm_r + Vector3(sin(breath_phase - 0.35) * 0.005, 0.0, 0.0))
		_set_bone_euler(skel, bones, "Hand_R", sm_hand_r)

	# Left Arm: LIVING per-character 2-hand IK + smooth wrist tracking + Madame Foxy signature poised arch (0 rim clipping!)
	if has_legs:
		var breath_w_l := sin(breath_phase + 0.35) * 0.009 + sin(breath_phase * 1.618 + 1.1) * 0.003
		var target_l := rest_wr_l_s + Vector3(-sin(breath_phase * 0.5) * 0.008, breath_w_l, cos(breath_phase + 0.3) * 0.006)
		var pole_l := Vector3(0.96, -0.14, -0.06) if (cid == "deadpan-shiba" or cid == "don-porky") else Vector3(0.94, -0.14, 0.14)
		var l_def_blend := 0.0
		var l_wr_pitch := sin(breath_phase + 0.35) * 0.055
		var l_wr_roll := -cos(breath_phase * 0.5) * 0.045
		var l_palm_basis := (Basis(char_left_s, l_wr_pitch) * Basis(char_fwd_s, l_wr_roll) * seated_palm_down).orthonormalized()

		if cid == "madame-foxy" and r["mood"] in ["idle", "consider", "smug"] and social_act == "":
			# Madame Foxy seated feline poise: graceful arched left wrist gliding subtly with breath & smugness!
			var f_arch := 0.085 + (0.055 if r["mood"] == "consider" else (0.045 if r["mood"] == "smug" else 0.0))
			var f_sway := sin(elapsed * 0.42 * TAU + off) * 0.014
			target_l = rest_wr_l_s + Vector3(-0.030 + f_sway, f_arch + breath_w_l, 0.035)
			l_palm_basis = (Basis(char_left_s, 0.34 + sin(elapsed * 0.55 * TAU) * 0.08) * Basis(char_fwd_s, -0.22 + f_sway * 4.0) * seated_palm_down).orthonormalized()

		# Living Idle-Beat Left-Hand Storytelling!
		if r["mood"] == "idle" and idle_act != "none":
			var ia_t := float(r.get("idle_act_t", 0.0))
			var ia_env := _trapezoid_beat(ia_t, float(r.get("idle_act_in", 0.55)), float(r.get("idle_act_hold", 1.80)), float(r.get("idle_act_out", 0.65)))
			match idle_act:
				"boss_lean_box":
					target_l += Vector3(-0.035 * ia_env, 0.015 * ia_env, 0.065 * ia_env)
				"clucky_double_take":
					target_l += Vector3(-0.035 * ia_env, 0.040 * ia_env, -0.025 * ia_env)
				"foxy_feline_smirk":
					target_l += Vector3(-0.01 * ia_env, 0.035 * ia_env, 0.02 * ia_env)
				"shiba_heavy_sigh":
					target_l += Vector3(0.0, 0.016 * ia_env, 0.025 * ia_env)
		elif r["mood"] == "idle" and micro_kind != "":
			var ma_t_l := float(r.get("_micro_act_t", 0.0))
			var ma_dur_l := maxf(0.4, float(r.get("_micro_act_dur", 2.4)))
			var ma_env_l := _trapezoid_beat(ma_t_l, ma_dur_l * 0.22, ma_dur_l * 0.54, ma_dur_l * 0.24)
			match micro_kind:
				"belly_pat_smug":
					# Rhythmic satisfied left-hand pat near belly/rim (strictly >= rim_min_s & outside torso!)
					var pat_l := pow(maxf(0.0, sin(ma_t_l * 2.2 * TAU + 0.5)), 1.4) * ma_env_l
					target_l += Vector3(0.018 * ma_env_l, 0.038 * pat_l, -0.020 * ma_env_l)
				"nervous_neck_tuck":
					var tuck_el := _trapezoid_beat(ma_t_l - 0.65, 0.22, 0.88, 0.30)
					target_l += Vector3(-0.022 * tuck_el, 0.042 * tuck_el, -0.022 * tuck_el)
				"poised_wrist_flourish":
					target_l += Vector3(-0.012 * ma_env_l, 0.032 * ma_env_l, 0.020 * ma_env_l)

		if r["mood"] == "flinch_nearby" or r["mood"] == "shock" or is_snipe_victim:
			var rec_l := 1.0 if is_snipe_victim else (
				_trapezoid_beat(mt, 0.12, 0.45, 0.72) * clampf(float(r.get("flinch_amp", 1.0)), 0.40, 1.30)
				if r["mood"] == "flinch_nearby"
				else _trapezoid_beat(mt, 0.16, 0.85, 0.78)
			)
			rec_l = clampf(rec_l, 0.0, 1.15)
			var sh_hl := 0.30 if cid == "clucky" else (0.09 if cid == "deadpan-shiba" else (0.22 if cid == "madame-foxy" else 0.21))
			target_l = rest_wr_l_s + Vector3(0.08 * rec_l, sh_hl * rec_l, -0.04 * rec_l)
			pole_l = Vector3(0.92, -0.26, 0.16)
			l_def_blend = clampf(rec_l * (0.45 if cid == "deadpan-shiba" else 1.0), 0.0, 1.0)
		elif r["mood"] == "pass" and cid == "clucky":
			var pw_l := _trapezoid_beat(mt, 0.16, 0.62, 0.50)
			target_l = rest_wr_l_s + Vector3(0.14 * pw_l, 0.24 * pw_l, -0.05 * pw_l)
			pole_l = Vector3(0.92, -0.24, 0.18)
			l_def_blend = pw_l
		elif r["mood"] == "buy" and (cid == "don-porky" or cid == "clucky"):
			var bu := _trapezoid_beat(mt, 0.18, 0.38, 0.42)
			var box_sk := skel.to_local(mystery_box.global_position)
			var reach_l := rest_wr_l_s + Vector3(-0.06, 0.06, 0.18)
			if box_sk.z > 0.18 and box_sk.z < 0.96 and absf(box_sk.x) < 0.60:
				reach_l = Vector3(clampf(box_sk.x + 0.18, 0.10, 0.44), maxf(rim_min_s + 0.04, box_sk.y + 0.09), clampf(box_sk.z - 0.02, 0.32, 0.62))
			target_l = rest_wr_l_s.lerp(reach_l, bu)
			pole_l = Vector3(0.90, -0.22, 0.24)
		elif r["mood"] == "peek":
			var pe := _ease_in_out_cubic(clampf(mt / 0.38, 0.0, 1.0))
			var box_sk := skel.to_local(mystery_box.global_position)
			var cup_l := rest_wr_l_s + Vector3(-0.05, 0.05, 0.12)
			if cid == "clucky":
				cup_l = rest_wr_l_s + Vector3(0.03, 0.07, -0.02)
			elif box_sk.z > 0.15 and box_sk.z < 0.92 and absf(box_sk.x) < 0.58:
				cup_l = Vector3(clampf(box_sk.x + 0.19, 0.12, 0.44), maxf(rim_min_s + 0.04, box_sk.y + 0.10), clampf(box_sk.z - 0.04, 0.30, 0.58))
			target_l = rest_wr_l_s.lerp(cup_l, pe)
		elif r["mood"] == "consider" and cid != "madame-foxy":
			var ce := _ease_in_out_cubic(clampf(mt / 0.36, 0.0, 1.0))
			var tap := maxf(0.0, sin(mt * 4.2)) * 0.018 * ce
			target_l = rest_wr_l_s + Vector3(-0.02 * ce, tap + breath_w_l, 0.04 * ce)
		elif r["mood"] == "smug" and cid == "don-porky":
			var lean_el := _trapezoid_beat(mt, 0.28, 1.40, 0.65)
			var ch_bl := sin(mt * 2.2 * TAU) * _trapezoid_beat(mt, 0.18, 0.95, 0.35)
			target_l = rest_wr_l_s + Vector3(0.05 * lean_el, 0.06 * lean_el + ch_bl * 0.028, -0.04 * lean_el)
		elif r["mood"] == "roulette":
			target_l = rest_wr_l_s + Vector3(0.03, 0.025 + 0.035 * temple_factor, 0.05)
		elif social_act == "smoke" and cid == "clucky" and social_t >= 1.06 and social_t <= 3.50:
			# Clucky raises left hand defensively in coughing panic while right hand fans smoke!
			var ch_env_l := _trapezoid_beat(social_t - 1.06, 0.12, 1.94, 0.38)
			target_l = rest_wr_l_s + Vector3(0.06 * ch_env_l, 0.17 * ch_env_l + absf(sin(social_t * 14.0)) * 0.03 * ch_env_l, 0.04 * ch_env_l)
			l_def_blend = ch_env_l
		elif social_act == "laugh" and cid == "don-porky":
			# Booming rhythmic left-hand belly/rim thumps synced with belly-heave guffaws!
			var l_env_p := _trapezoid_beat(social_t, 0.14, 1.82, 0.58)
			var b_l := pow(maxf(0.0, sin((social_t - 0.12) * 2.15 * TAU + 0.35)), 1.2)
			target_l = rest_wr_l_s + Vector3(0.055 * l_env_p, 0.095 * b_l * l_env_p, -0.025 * l_env_p)
		elif social_act == "laugh" and cid == "clucky":
			# Frantic comical left wing-flap synced with head-thrown-back crow-cackling (strictly >= rim_min_s & outside torso!)
			var l_env_c := _trapezoid_beat(social_t, 0.12, 1.88, 0.54)
			var flap_l := pow(maxf(0.0, sin((social_t - 0.10) * 4.60 * TAU)), 1.2)
			target_l = rest_wr_l_s + Vector3(0.085 * flap_l * l_env_c + 0.035 * l_env_c, 0.045 * l_env_c + 0.185 * flap_l * l_env_c, -0.02 * l_env_c)
			pole_l = Vector3(0.95, -0.18, 0.12)
			l_def_blend = 0.65 * flap_l * l_env_c
		elif social_act == "laugh" and cid == "madame-foxy":
			# Poised arched left wrist shimmering elegantly while right gloved hand covers her mouth!
			var l_env_f := _trapezoid_beat(social_t, 0.18, 1.72, 0.64)
			var f_rip := (0.5 + 0.5 * sin((social_t - 0.16) * 2.75 * TAU)) * l_env_f
			target_l = rest_wr_l_s + Vector3(-0.025 * l_env_f, 0.095 * l_env_f + 0.020 * f_rip, 0.035 * l_env_f)

		target_l.y = maxf(target_l.y, rim_min_s)
		if not bool(r.get("wr_skel_init", false)):
			r["cur_wr_l_skel"] = target_l
			r["wr_skel_init"] = true
		var wr_sm_l := 1.0 - exp(-dt * (15.0 if crisp_mood else 10.0))
		var sm_target_l: Vector3 = (r.get("cur_wr_l_skel", target_l) as Vector3).lerp(target_l, wr_sm_l)
		sm_target_l.y = maxf(sm_target_l.y, rim_min_s)
		r["cur_wr_l_skel"] = sm_target_l
		_solve_arm_ik(skel, bones, "L", sm_target_l, 1.0, pole_l)
		if l_def_blend > 0.01:
			_aim_hand_bone_blend_bases(skel, bones, "L", _palm_down_hand_l_local_basis(), l_palm_basis, _palm_down_hand_l_local_basis(), seated_defensive, l_def_blend, 1.0)
		else:
			_aim_hand_bone_side(skel, bones, "L", _palm_down_hand_l_local_basis(), l_palm_basis, 1.0)
	else:
		var arm_breathe_l := sin(breath_phase) * 0.0075
		_set_bone_skeleton_euler(skel, bones, "UpperArm_L", Vector3(arm_breathe_l, 0.0, 0.0) + sm_arm_l)
		_set_bone_euler(skel, bones, "ForeArm_L", sm_forearm_l + Vector3(sin(breath_phase - 0.35) * 0.005, 0.0, 0.0))
		_set_bone_euler(skel, bones, "Hand_L", sm_hand_l)

## AI 3rd-Person Social Emote Arm Choreography: Per-Character Bespoke Drink / Smoke / Slam-Point / Laugh / Coin-Flip!
func _tick_ai_social_arm(pid: String, r: Dictionary, social_act: String, t: float, u: float, dt: float) -> void:
	var skel: Skeleton3D = r["skel"]
	var bones: Dictionary = r["bones"]
	var root: Node3D = r["root"]
	var cid: String = str(r["cid"])
	var seat_i: int = int(r["seat"])
	var rest_wr: Vector3 = _get_seated_rest_wrist(r, "R")
	var head_gpos: Vector3 = bones["Head"]["grest_pos"]
	var rim_min_y: float = _get_rim_min_skel_y(r, 0.958)
	var seat_z_off: float = float((r.get("seat_base_pos", Vector3.ZERO) as Vector3).z)

	var mouth_skel := _get_character_mouth_skel_pos(r, social_act == "drink")
	var skel_gbasis := skel.global_transform.basis.orthonormalized()
	var ik_pole := Vector3(-0.92, -0.22, 0.18) if cid == "don-porky" else Vector3(-0.90, -0.26, 0.20)
	var has_legs := bool(r.get("has_legs", false))
	var char_fwd_a := root.global_transform.basis.z.normalized()
	var char_left_a := root.global_transform.basis.x.normalized()
	var seated_palm_down := Basis(char_left_a, Vector3.UP, char_fwd_a).orthonormalized()

	if social_act == "drink":
		var glass_home_w: Vector3 = seat_glass_home.get(seat_i, SEATS[seat_i]["glass"])
		var glass_home_skel: Vector3 = skel.to_local(glass_home_w)
		var start_wr: Vector3 = r.get("drink_start_wr", rest_wr)
		var p_piv_hand: Vector3 = DRINK_HAND_LOCAL_POS + (Vector3(-0.014, 0.014, 0.004) if cid == "don-porky" else Vector3.ZERO)
		var wg_grip_pos := Vector3(0.0, -0.030, 0.0)
		var p_glass_in_hand: Vector3 = p_piv_hand + (_drink_hand_local_basis() * wg_grip_pos)

		# Live shoulder & physical arm length for comfortable reach clamping (zero hyperextension!)
		var sh_idx_d: int = int(bones["UpperArm_R"]["idx"])
		var sh_live: Vector3 = skel.get_bone_global_pose(sh_idx_d).origin
		var l1_d: float = (bones["UpperArm_R"]["grest_pos"] as Vector3).distance_to(bones["ForeArm_R"]["grest_pos"])
		var l2_d: float = (bones["ForeArm_R"]["grest_pos"] as Vector3).distance_to(bones["Hand_R"]["grest_pos"])
		var max_arm_reach: float = maxf(0.28, (l1_d + l2_d) * 0.965)

		# Character root frame (+X = char LEFT, +Y = UP, +Z = char FORWARD) and live posed Head horizontal frame
		var char_fwd := root.global_transform.basis.z.normalized()
		var char_left := root.global_transform.basis.x.normalized()
		var head_idx_d: int = int(bones["Head"]["idx"])
		var head_gbasis := (skel_gbasis * skel.get_bone_global_pose(head_idx_d).basis).orthonormalized()
		var face_fwd := Vector3(head_gbasis.z.x, 0.0, head_gbasis.z.z)
		if face_fwd.length_squared() < 0.001:
			face_fwd = char_fwd
		else:
			face_fwd = face_fwd.normalized()
		var face_left := Vector3.UP.cross(face_fwd).normalized()

		# Exact analytical grab wrist target that places the gripped tumbler directly at seat_glass_home!
		# Positive grip_yaw aligns Hand_R +Y (fingertips) with the right forearm (+Z/+X), palm (-X_hand) wrapping glass from outside-right!
		var grab_grip_yaw := 0.24
		var grab_glass_basis := (Basis(char_left, Vector3.UP, char_fwd) * Basis(Vector3.UP, grab_grip_yaw)).orthonormalized()
		var r_hand_grab_skel := (skel_gbasis.inverse() * grab_glass_basis * _drink_hand_local_basis().inverse()).orthonormalized()
		var rim_drink_y: float = _get_rim_min_skel_y(r, 0.972 if cid == "deadpan-shiba" else 0.962)
		var grab_wr := glass_home_skel - (r_hand_grab_skel * p_glass_in_hand)
		grab_wr.y = maxf(grab_wr.y, rim_drink_y + 0.006)
		var to_grab := grab_wr - sh_live
		if to_grab.length() > max_arm_reach:
			grab_wr = sh_live + to_grab.normalized() * max_arm_reach
			grab_wr.y = maxf(grab_wr.y, rim_drink_y + 0.006)

		# Per-character smooth C1 envelopes: glass_tilt, glass_swirl_roll, sip_align, ik_blend, set_blend
		var glass_tilt := 0.0
		var glass_swirl_roll := 0.0
		var sip_align := 0.0
		var ik_blend := 1.0
		var set_blend := 0.0
		match cid:
			"don-porky":
				# grab=0.50 | toast=0.50..0.96 | to_sip=0.96..1.24 | chug=1.24..1.88 | pull=1.88..2.04 | set=2.04..2.42 | return=2.42..3.30
				ik_blend = _smoothstep(0.06, 0.34, t) * (1.0 - _smoothstep(2.54, 3.20, t))
				sip_align = _trapezoid_beat(t - 0.96, 0.24, 0.84, 0.22)
				if t >= 0.50 and t < 0.96:
					glass_tilt = -0.07 * sin(clampf((t - 0.50) / 0.46, 0.0, 1.0) * PI)
				elif t >= 1.12 and t < 2.04:
					var gulp_env := _trapezoid_beat(t - 1.12, 0.18, 0.54, 0.20)
					var g_rip := 0.5 + 0.5 * sin((t - 1.18) * 2.4 * TAU)
					glass_tilt = (0.56 + 0.10 * g_rip) * gulp_env
				if t >= 1.98 and t < 2.42:
					set_blend = _smoothstep(1.98, 2.42, t)
			"clucky":
				# grab=0.44 | paranoid hold=0.44..0.96 | to_sip=0.96..1.20 | micro-sips=1.20..1.92 | set=1.92..2.34 | return=2.34..3.30
				ik_blend = _smoothstep(0.06, 0.32, t) * (1.0 - _smoothstep(2.44, 3.18, t))
				sip_align = _trapezoid_beat(t - 0.94, 0.20, 0.88, 0.20)
				if t >= 0.44 and t < 0.96:
					var tr_env := _trapezoid_beat(t - 0.44, 0.10, 0.32, 0.10)
					glass_swirl_roll = sin(t * 26.0) * 0.04 * tr_env
				elif t >= 1.08 and t < 1.98:
					var sip_env := _trapezoid_beat(t - 1.08, 0.14, 0.60, 0.16)
					var micro := pow(maxf(0.0, sin((t - 1.10) * 2.8 * TAU)), 1.3)
					glass_tilt = (0.16 + 0.28 * micro) * sip_env
					glass_swirl_roll = sin(t * 26.0) * 0.03 * sip_env
				if t >= 1.92 and t < 2.34:
					set_blend = _smoothstep(1.92, 2.34, t)
			"madame-foxy":
				# grab=0.48 | swirl=0.48..1.28 | cheers=1.28..1.66 | sip=1.66..2.54 | set=2.54..2.94 | return=2.94..3.30
				ik_blend = _smoothstep(0.06, 0.34, t) * (1.0 - _smoothstep(2.96, 3.26, t))
				sip_align = _trapezoid_beat(t - 1.62, 0.22, 0.68, 0.22)
				if t >= 0.48 and t < 1.28:
					var sw_env := _trapezoid_beat(t - 0.48, 0.16, 0.48, 0.16)
					glass_swirl_roll = cos((t - 0.48) * 2.0 * TAU) * 0.10 * sw_env
				elif t >= 1.76 and t < 2.52:
					var sip_env := _trapezoid_beat(t - 1.76, 0.20, 0.36, 0.20)
					glass_tilt = 0.42 * sip_env
				if t >= 2.50 and t < 2.94:
					set_blend = _smoothstep(2.50, 2.94, t)
			_:
				# deadpan-shiba: grab=0.50 | lift=0.50..0.92 | knockback=0.92..1.82 | set=1.82..2.28 | return=2.28..3.30
				ik_blend = _smoothstep(0.06, 0.34, t) * (1.0 - _smoothstep(2.38, 3.18, t))
				sip_align = _trapezoid_beat(t - 0.62, 0.24, 1.04, 0.22)
				if t >= 0.86 and t < 1.88:
					var gulp_env := _trapezoid_beat(t - 0.86, 0.18, 0.60, 0.24)
					glass_tilt = 0.48 * gulp_env
				if t >= 1.84 and t < 2.28:
					set_blend = _smoothstep(1.84, 2.28, t)

		# Smoothly blend glass orientation plane from character root -> live Head horizontal forward during sip (ZERO sideways spill!)
		var eff_fwd := char_fwd.slerp(face_fwd, sip_align).normalized()
		var eff_left := Vector3.UP.cross(eff_fwd).normalized()
		var glass_upright := Basis(eff_left, Vector3.UP, eff_fwd).orthonormalized()
		# Natural right-hand grip yaw: +0.24 rad at table -> +0.86..+1.00 rad at mouth so Hand_R +Y stays aligned with right forearm!
		var sip_grip_yaw := 0.80 if cid == "deadpan-shiba" else 0.96
		var grip_yaw := lerpf(grab_grip_yaw, sip_grip_yaw, sip_align)
		var hand_grip_yaw := Basis(Vector3.UP, grip_yaw)
		var tilt_world := Basis(eff_left, -glass_tilt) * Basis(eff_fwd, glass_swirl_roll)
		var desired_glass_basis := (tilt_world * glass_upright * hand_grip_yaw).orthonormalized()

		# Compute exact sip wrist target so actual whiskey_glass.glb rim (y=0.115 - 0.030 = 0.085, r=0.0445 at scale 1.0)
		# meets lower lip/beak cleanly with subtle per-character snout/beak clearance (ZERO face penetration!)
		var r_hand_skel := (skel_gbasis.inverse() * desired_glass_basis * _drink_hand_local_basis().inverse()).orthonormalized()
		var r_tilt_upright_skel := (skel_gbasis.inverse() * (tilt_world * glass_upright)).orthonormalized()
		var rim_in_upright := Vector3(0.0, 0.085, -0.0445)
		var snout_clear_z := 0.052 if cid == "deadpan-shiba" else (0.028 if cid == "clucky" else (0.016 if cid == "madame-foxy" else 0.012))
		var snout_clear_y := -0.010 if cid == "deadpan-shiba" else (-0.008 if cid == "clucky" else (-0.004 if cid == "madame-foxy" else 0.0))
		var mouth_clear_skel := mouth_skel + (skel_gbasis.inverse() * (eff_fwd * snout_clear_z + Vector3.UP * snout_clear_y))
		var sip_wr := mouth_clear_skel - (r_hand_skel * p_piv_hand) - (r_tilt_upright_skel * rim_in_upright)
		var to_sip_v := sip_wr - sh_live
		if to_sip_v.length() > max_arm_reach:
			sip_wr = sh_live + to_sip_v.normalized() * max_arm_reach
		var fwd_arc_skel := skel_gbasis.inverse() * (eff_fwd * 0.040)

		var just_attached := false
		# Per-character continuous wrist choreography
		var target_wr := rest_wr
		match cid:
			"don-porky":
				var toast_wr := Vector3(-0.24, maxf(rim_min_y + 0.24, head_gpos.y - 0.06), clampf(0.46 - seat_z_off, 0.34, 0.50))
				if t < 0.50:
					var s := _ease_in_out_cubic(t / 0.50)
					target_wr = start_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.045, 0.0)
				elif t < 0.96:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.50) / 0.46, 0.0, 1.0))
					target_wr = grab_wr.lerp(toast_wr, s) + Vector3(0.0, sin(s * PI) * 0.032, 0.0)
				elif t < 1.24:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.96) / 0.28, 0.0, 1.0))
					target_wr = toast_wr.lerp(sip_wr, s)
				elif t < 1.88:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					target_wr = sip_wr
				elif t < 2.04:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 1.88) / 0.16, 0.0, 1.0))
					var pull_wr := sip_wr.lerp(toast_wr, 0.35)
					target_wr = sip_wr.lerp(pull_wr, s)
				elif t < 2.42:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 2.04) / 0.38, 0.0, 1.0))
					var pull_wr := sip_wr.lerp(toast_wr, 0.35)
					target_wr = pull_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.020, 0.0)
					if t >= 2.36 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.022)
						trigger_table_jolt(0.36)
						spawn_table_dust_puff(glass_home_w, 0.85)
				else:
					if bool(r.get("social_holding_glass", false)):
						_restore_seat_glass(seat_i)
						r["social_holding_glass"] = false
					var s := _ease_in_out_cubic(clampf((t - 2.42) / 0.72, 0.0, 1.0))
					target_wr = grab_wr.lerp(rest_wr, s) + Vector3(0.0, sin(s * PI) * 0.036, 0.0)
			"clucky":
				var nerv_wr := Vector3(-0.28, maxf(rim_min_y + 0.10, head_gpos.y - 0.23), clampf(0.44 - seat_z_off, 0.34, 0.50))
				var tremor := Vector3(sin(t * 30.0), cos(t * 36.0), 0.0) * 0.006
				if t < 0.44:
					var s := _ease_in_out_cubic(t / 0.44)
					target_wr = start_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.040, 0.0)
				elif t < 0.96:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.44) / 0.34, 0.0, 1.0))
					var tr_w := _trapezoid_beat(t - 0.44, 0.10, 0.32, 0.10)
					target_wr = grab_wr.lerp(nerv_wr, s) + tremor * tr_w
				elif t < 1.20:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.96) / 0.24, 0.0, 1.0))
					target_wr = nerv_wr.lerp(sip_wr, s) + fwd_arc_skel * sin(s * PI) * 0.6 + tremor * 0.6
				elif t < 1.92:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var sip_env := _trapezoid_beat(t - 1.20, 0.08, 0.56, 0.08)
					var micro := pow(maxf(0.0, sin((t - 1.20) * 2.8 * TAU)), 1.3)
					# Gentle nervous micro-bob right near lips (continuous at both ends!)
					target_wr = sip_wr.lerp(nerv_wr, (1.0 - micro) * 0.16 * sip_env) + tremor * 0.8 * sip_env
				elif t < 2.34:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 1.92) / 0.42, 0.0, 1.0))
					target_wr = sip_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.024, 0.0) + fwd_arc_skel * sin(s * PI) * 0.5
					if t >= 2.28 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.010)
				else:
					if bool(r.get("social_holding_glass", false)):
						_restore_seat_glass(seat_i)
						r["social_holding_glass"] = false
					var s := _ease_in_out_cubic(clampf((t - 2.34) / 0.72, 0.0, 1.0))
					target_wr = grab_wr.lerp(rest_wr, s) + Vector3(0.0, sin(s * PI) * 0.032, 0.0)
			"madame-foxy":
				var swirl_wr := Vector3(-0.22, maxf(rim_min_y + 0.14, head_gpos.y - 0.14), clampf(0.38 - seat_z_off, 0.28, 0.44))
				var cheers_wr := Vector3(-0.18, maxf(rim_min_y + 0.20, head_gpos.y - 0.07), clampf(0.42 - seat_z_off, 0.30, 0.46))
				if t < 0.48:
					var s := _ease_in_out_cubic(t / 0.48)
					target_wr = start_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.038, 0.0)
				elif t < 1.28:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.48) / 0.30, 0.0, 1.0))
					var sw_ang := (t - 0.48) * 2.0 * TAU
					var sw_env := _trapezoid_beat(t - 0.48, 0.16, 0.48, 0.16)
					target_wr = grab_wr.lerp(swirl_wr, s) + Vector3(cos(sw_ang) * 0.032, sin(sw_ang) * 0.010, sin(sw_ang) * 0.024) * sw_env
				elif t < 1.66:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 1.28) / 0.38, 0.0, 1.0))
					target_wr = swirl_wr.lerp(cheers_wr, s)
				elif t < 2.54:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var sip_env := _trapezoid_beat(t - 1.66, 0.22, 0.42, 0.24)
					target_wr = cheers_wr.lerp(sip_wr, sip_env)
				elif t < 2.94:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 2.54) / 0.40, 0.0, 1.0))
					target_wr = cheers_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.020, 0.0)
				else:
					if bool(r.get("social_holding_glass", false)):
						_restore_seat_glass(seat_i)
						r["social_holding_glass"] = false
					var s := _ease_in_out_cubic(clampf((t - 2.94) / 0.36, 0.0, 1.0))
					target_wr = grab_wr.lerp(rest_wr, s) + Vector3(0.0, sin(s * PI) * 0.028, 0.0)
			_:
				# deadpan-shiba: direct utilitarian lift -> crisp stoic knockback -> heavy set-down
				if t < 0.50:
					var s := _ease_in_out_cubic(t / 0.50)
					target_wr = start_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.030, 0.0)
				elif t < 0.92:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 0.50) / 0.42, 0.0, 1.0))
					target_wr = grab_wr.lerp(sip_wr, s) + Vector3(0.0, sin(s * PI) * 0.020, 0.0) + fwd_arc_skel * sin(s * PI)
				elif t < 1.82:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					target_wr = sip_wr
				elif t < 2.28:
					if not bool(r.get("social_holding_glass", false)):
						just_attached = true
					var s := _ease_in_out_cubic(clampf((t - 1.82) / 0.46, 0.0, 1.0))
					target_wr = sip_wr.lerp(grab_wr, s) + Vector3(0.0, sin(s * PI) * 0.020, 0.0) + fwd_arc_skel * sin(s * PI)
					if t >= 2.22 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.012)
				else:
					if bool(r.get("social_holding_glass", false)):
						_restore_seat_glass(seat_i)
						r["social_holding_glass"] = false
					var s := _ease_in_out_cubic(clampf((t - 2.28) / 0.72, 0.0, 1.0))
					target_wr = grab_wr.lerp(rest_wr, s) + Vector3(0.0, sin(s * PI) * 0.028, 0.0)

		target_wr.y = maxf(target_wr.y, rim_drink_y)
		# Height-adaptive elbow pole: keeps elbow cleanly ABOVE table rim (y>0.91m) when low (incl. Clucky's low shoulder!), hangs naturally when sipping!
		var lift_f := _smoothstep(0.04, 0.26, target_wr.y - rim_drink_y)
		var low_pole := Vector3(-0.84, 0.52, 0.18) if cid == "clucky" else Vector3(-0.94, 0.22, 0.16)
		var high_pole := Vector3(-0.86, 0.04, 0.26) if cid == "clucky" else (Vector3(-0.74, -0.58, 0.22) if cid == "don-porky" else Vector3(-0.66, -0.66, 0.24))
		var drink_pole := low_pole.lerp(high_pole, lift_f).normalized()

		# Gentle wrist velocity guard to guarantee butter-smooth motion with zero 1-frame pops across phase transitions
		var prev_wr_d: Vector3 = r.get("cur_wr_r_skel", target_wr)
		if prev_wr_d.length_squared() > 0.001 and t > 0.001:
			var sm_wr := prev_wr_d.lerp(target_wr, 1.0 - exp(-dt * 24.0))
			target_wr = sm_wr
		target_wr.y = maxf(target_wr.y, rim_drink_y)
		r["last_rw_skel"] = target_wr
		r["cur_wr_r_skel"] = target_wr
		_solve_right_arm_ik(skel, bones, target_wr, 1.0 if has_legs else ik_blend, drink_pole)
		if has_legs:
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, _drink_hand_local_basis(), desired_glass_basis, ik_blend, 1.0)
		else:
			_aim_hand_bone_with_prop(skel, bones, _drink_hand_local_basis(), desired_glass_basis, ik_blend)

		# Attach glass AFTER IK & Hand_R pose update for this frame so attach_local matches exact world position (0.000m attach jump!)
		if just_attached:
			_attach_seat_glass_to_rig(r)

		# Smoothly bridge glass pickup/set-down inside drink_hand_pivot (ZERO teleport jump, ZERO tabletop dip!)
		if bool(r.get("social_holding_glass", false)) and seat_glasses.has(seat_i):
			var wg_held: Node3D = seat_glasses[seat_i]
			var pivot_d: Node3D = r.get("drink_hand_pivot", null)
			if is_instance_valid(wg_held) and pivot_d != null and wg_held.get_parent() == pivot_d:
				var at_t := float(r.get("drink_attach_t", 0.0)) + (0.0 if just_attached else dt)
				r["drink_attach_t"] = at_t
				var at_u := _smoothstep(0.0, 0.36, at_t)
				var at_pos: Vector3 = r.get("drink_attach_pos", wg_grip_pos)
				var at_basis: Basis = r.get("drink_attach_basis", Basis.IDENTITY)
				var cur_p := at_pos.lerp(wg_grip_pos, at_u)
				var cur_q := at_basis.orthonormalized().get_rotation_quaternion().slerp(Quaternion.IDENTITY, at_u)
				var h_idx_g: int = int(bones["Hand_R"]["idx"])
				var live_piv_gxf := skel.global_transform * skel.get_bone_global_pose(h_idx_g) * pivot_d.transform
				if set_blend > 0.001:
					var home_local := live_piv_gxf.affine_inverse() * Transform3D(Basis.IDENTITY, glass_home_w)
					cur_p = cur_p.lerp(home_local.origin, set_blend)
					cur_q = cur_q.slerp(home_local.basis.orthonormalized().get_rotation_quaternion(), set_blend)
				# Floor/tabletop safety clamp: glass bottom never sinks below TABLE_Y + 0.002!
				var world_p := live_piv_gxf * cur_p
				if world_p.y < TABLE_Y + 0.002:
					var lift_w := Vector3(0.0, (TABLE_Y + 0.002) - world_p.y, 0.0)
					cur_p += live_piv_gxf.basis.inverse() * lift_w
				wg_held.position = cur_p
				wg_held.basis = Basis(cur_q).orthonormalized()
				wg_held.scale = Vector3.ONE

		if u >= 1.0:
			_cancel_ai_social(pid)

	elif social_act == "smoke":
		var cn: Props3D.LitCigarNode = r.get("cigar_node", null)
		var flourish_wr := Vector3(
			-0.44 if cid == "don-porky" else (-0.36 if cid == "madame-foxy" else -0.34),
			maxf(rim_min_y + 0.12, head_gpos.y - (0.08 if cid == "madame-foxy" else 0.12)),
			clampf(0.42 - seat_z_off, 0.34, 0.50)
		)
		var ik_blend := 1.0
		var drag_glow := 0.20
		var flourish_f := 0.0
		var ash_flick := 0.0
		var fan_wave := 0.0

		match cid:
			"don-porky":
				if t < 0.55:
					ik_blend = _smoothstep(0.0, 0.20, t)
					drag_glow = lerpf(0.22, 0.62, _ease_in_out_cubic(t / 0.55))
				elif t < 1.48:
					drag_glow = lerpf(0.62, 1.0, _trapezoid_beat(t - 0.55, 0.14, 0.62, 0.17))
				elif t < 2.04:
					flourish_f = _ease_in_out_cubic((t - 1.48) / 0.56)
					drag_glow = lerpf(0.96, 0.44, flourish_f)
				elif t < 3.30:
					flourish_f = 1.0
					drag_glow = lerpf(0.44, 0.24, (t - 2.04) / 1.26)
				elif t < 3.65:
					flourish_f = 1.0
					ash_flick = sin(((t - 3.30) / 0.35) * PI)
					if t >= 3.42 and not bool(r.get("social_ev3", false)):
						r["social_ev3"] = true
						if cn != null:
							cn.trigger_ash_flick()
				else:
					flourish_f = 1.0 - _ease_in_out_cubic((t - 3.65) / 0.45)
					ik_blend = 1.0 - _smoothstep(3.80, 4.10, t)
			"clucky":
				# Clumsy hasty puff -> IMMEDIATELY CHOKES & WAVES RIGHT HAND/CIGAR WILDLY IN FRONT OF FACE!
				if t < 0.42:
					ik_blend = _smoothstep(0.0, 0.16, t)
					drag_glow = lerpf(0.20, 0.65, t / 0.42)
				elif t < 1.06:
					drag_glow = lerpf(0.65, 0.96, _trapezoid_beat(t - 0.42, 0.08, 0.42, 0.14))
				elif t < 3.50:
					flourish_f = 1.0
					var ch_env := _trapezoid_beat(t - 1.06, 0.08, 1.98, 0.38)
					fan_wave = sin((t - 1.06) * 5.0 * TAU) * ch_env
					drag_glow = lerpf(0.60, 0.22, clampf((t - 1.06) / 2.44, 0.0, 1.0))
				else:
					flourish_f = 1.0 - _ease_in_out_cubic((t - 3.50) / 0.60)
					ik_blend = 1.0 - _smoothstep(3.75, 4.10, t)
			"madame-foxy":
				if t < 0.62:
					ik_blend = _smoothstep(0.0, 0.22, t)
					drag_glow = lerpf(0.18, 0.50, _ease_in_out_cubic(t / 0.62))
				elif t < 1.52:
					drag_glow = lerpf(0.50, 0.84, _trapezoid_beat(t - 0.62, 0.18, 0.56, 0.16))
				elif t < 2.08:
					flourish_f = _ease_in_out_cubic((t - 1.52) / 0.56)
					drag_glow = lerpf(0.78, 0.34, flourish_f)
				elif t < 3.35:
					flourish_f = 1.0
					drag_glow = lerpf(0.34, 0.22, (t - 2.08) / 1.27)
				elif t < 3.68:
					flourish_f = 1.0
					ash_flick = sin(((t - 3.35) / 0.33) * PI) * 0.65
					if t >= 3.48 and not bool(r.get("social_ev3", false)):
						r["social_ev3"] = true
						if cn != null:
							cn.trigger_ash_flick()
				else:
					flourish_f = 1.0 - _ease_in_out_cubic((t - 3.68) / 0.42)
					ik_blend = 1.0 - _smoothstep(3.82, 4.10, t)
			_:
				# deadpan-shiba: tired drag -> low flat unbothered hold -> slow indifferent ash tap
				flourish_wr = Vector3(-0.34, maxf(rim_min_y + 0.08, head_gpos.y - 0.22), clampf(0.40 - seat_z_off, 0.34, 0.48))
				if t < 0.65:
					ik_blend = _smoothstep(0.0, 0.24, t)
					drag_glow = lerpf(0.16, 0.44, _ease_in_out_cubic(t / 0.65))
				elif t < 1.56:
					drag_glow = lerpf(0.44, 0.72, _trapezoid_beat(t - 0.65, 0.20, 0.52, 0.19))
				elif t < 2.08:
					flourish_f = _ease_in_out_cubic((t - 1.56) / 0.52)
					drag_glow = lerpf(0.68, 0.26, flourish_f)
				elif t < 3.22:
					flourish_f = 1.0
					drag_glow = lerpf(0.26, 0.18, (t - 2.08) / 1.14)
				elif t < 3.66:
					flourish_f = 1.0
					ash_flick = sin(((t - 3.22) / 0.44) * PI) * 0.55
					if t >= 3.42 and not bool(r.get("social_ev3", false)):
						r["social_ev3"] = true
						if cn != null:
							cn.trigger_ash_flick()
				else:
					flourish_f = 1.0 - _ease_in_out_cubic((t - 3.66) / 0.44)
					ik_blend = 1.0 - _smoothstep(3.82, 4.10, t)

		var drag_dir := (root.global_transform.basis.z * 0.90 - root.global_transform.basis.x * 0.36 + Vector3(0.0, 0.06, 0.0)).normalized()
		var flour_dir := (root.global_transform.basis.z * 0.72 - root.global_transform.basis.x * (0.48 - fan_wave * 0.45) + Vector3(0.0, 0.46 - ash_flick * 0.38, 0.0)).normalized()
		var cig_dir := drag_dir.lerp(flour_dir, flourish_f).normalized()
		var r_v := Vector3.UP.cross(cig_dir).normalized()
		if r_v.length_squared() < 0.001:
			r_v = Vector3.RIGHT
		var u_v := cig_dir.cross(r_v).normalized()
		var desired_cig_basis := Basis(r_v, u_v, cig_dir).orthonormalized()

		var p_cig_hand: Vector3 = CIGAR_HAND_LOCAL_POS + (Vector3(-0.018, 0.020, 0.008) if cid == "don-porky" else Vector3.ZERO)
		var r_hand_cig_skel := (skel_gbasis.inverse() * desired_cig_basis * _cigar_hand_local_basis().inverse()).orthonormalized()
		var r_cig_skel := (skel_gbasis.inverse() * desired_cig_basis).orthonormalized()
		var filter_in_pivot := Vector3(0.0, 0.0, -0.038)
		var drag_wr := mouth_skel - (r_hand_cig_skel * p_cig_hand) - (r_cig_skel * filter_in_pivot)

		var target_wr := rest_wr
		var mouth_world := skel.global_transform * mouth_skel
		var look_off_yaw := clampf(float(r.get("social_target_yaw", 0.0)) + (float(r.get("remote_look_yaw", 0.0)) if bool(r.get("remote_look_active", false)) else 0.0), -0.85, 0.85)
		var exhale_fwd := (Basis(Vector3.UP, look_off_yaw) * root.global_transform.basis.z).normalized()

		if cid == "clucky":
			# Wild smoke-fanning right hand strictly clear of beak & chest (z >= 0.45 - seat_z_off)!
			var fan_base := Vector3(-0.22, maxf(rim_min_y + 0.24, head_gpos.y - 0.06), maxf(rest_wr.z + 0.08, 0.45 - seat_z_off))
			if t < 0.42:
				target_wr = rest_wr.lerp(drag_wr, _ease_in_out_cubic(t / 0.42))
			elif t < 1.06:
				target_wr = drag_wr + Vector3(sin(t * 30.0) * 0.008, 0.0, 0.0)
			elif t < 3.50:
				var move_s := _ease_in_out_cubic(clampf((t - 1.06) / 0.16, 0.0, 1.0))
				target_wr = drag_wr.lerp(fan_base, move_s) + Vector3(fan_wave * 0.16, absf(fan_wave) * 0.035, 0.02 * absf(fan_wave))
				# 2 sputtering cough smoke puffs (NO suave O-rings!)
				if t >= 1.22 and not bool(r.get("social_puff1", false)):
					r["social_puff1"] = true
					spawn_smoke_puff(mouth_world + exhale_fwd * 0.04, (exhale_fwd + root.global_transform.basis.x * 0.22 + Vector3(0.0, 0.08, 0.0)).normalized(), false)
				if t >= 1.72 and not bool(r.get("social_puff2", false)):
					r["social_puff2"] = true
					spawn_smoke_puff(mouth_world + exhale_fwd * 0.04, (exhale_fwd - root.global_transform.basis.x * 0.22 + Vector3(0.0, 0.12, 0.0)).normalized(), false)
			else:
				target_wr = fan_base.lerp(rest_wr, _ease_in_out_cubic((t - 3.50) / 0.60))
		else:
			var t_lift := 0.55 if cid == "don-porky" else (0.62 if cid == "madame-foxy" else 0.65)
			var t_drag := 1.48 if cid == "don-porky" else (1.52 if cid == "madame-foxy" else 1.56)
			var t_fl := 2.04 if cid == "don-porky" else 2.08
			var t_ash := 3.30 if cid == "don-porky" else (3.35 if cid == "madame-foxy" else 3.22)
			var t_ash_end := 3.65 if cid == "don-porky" else (3.68 if cid == "madame-foxy" else 3.66)
			if t < t_lift:
				var s := _ease_in_out_cubic(t / t_lift)
				target_wr = rest_wr.lerp(drag_wr, s) + Vector3(-0.03 * sin(s * PI), 0.035 * sin(s * PI), 0.0)
			elif t < t_drag:
				target_wr = drag_wr
			elif t < t_fl:
				var s := _ease_in_out_cubic((t - t_drag) / maxf(0.1, t_fl - t_drag))
				target_wr = drag_wr.lerp(flourish_wr, s) + Vector3(-0.02 * sin(s * PI), 0.035 * sin(s * PI), 0.0)
			elif t < t_ash:
				var hold_s := _ease_in_out_cubic((t - t_fl) / maxf(0.1, t_ash - t_fl))
				target_wr = flourish_wr + Vector3(0.0, -0.010 * hold_s, 0.0)
				if cid == "don-porky":
					# 2 BIG bold proud smoke rings!
					if t >= 2.12 and not bool(r.get("social_puff1", false)):
						r["social_puff1"] = true
						var rd1 := (exhale_fwd + Vector3(0.0, 0.16, 0.0)).normalized()
						spawn_smoke_ring(mouth_world + exhale_fwd * 0.06, rd1, false, 1.24)
						spawn_smoke_puff(mouth_world + exhale_fwd * 0.03, rd1, false)
					if t >= 2.62 and not bool(r.get("social_puff2", false)):
						r["social_puff2"] = true
						var rd2 := (exhale_fwd + root.global_transform.basis.x * 0.08 + Vector3(0.0, 0.22, 0.0)).normalized()
						spawn_smoke_ring(mouth_world + exhale_fwd * 0.07, rd2, false, 1.38)
				elif cid == "madame-foxy":
					# 1 smooth deliberate smoke ring exhaled SIDEWAYS matching her 3/4 head turn!
					if t >= 2.16 and not bool(r.get("social_puff1", false)):
						r["social_puff1"] = true
						var side_exhale := (Basis(Vector3.UP, 0.56) * root.global_transform.basis.z + Vector3(0.0, 0.14, 0.0)).normalized()
						spawn_smoke_ring(mouth_world + side_exhale * 0.06, side_exhale, false, 1.08)
						spawn_smoke_puff(mouth_world + side_exhale * 0.03, side_exhale, false)
				else:
					# deadpan-shiba: 1 single low flat drift puff straight ahead (NO O-rings!)
					if t >= 2.18 and not bool(r.get("social_puff1", false)):
						r["social_puff1"] = true
						var flat_exhale := (exhale_fwd + Vector3(0.0, 0.02, 0.0)).normalized()
						spawn_smoke_puff(mouth_world + exhale_fwd * 0.04, flat_exhale, false)
			elif t < t_ash_end:
				target_wr = flourish_wr + Vector3(-0.022 * ash_flick, -0.042 * ash_flick, 0.018 * ash_flick)
			else:
				var s := _ease_in_out_cubic(clampf((t - t_ash_end) / maxf(0.1, 4.10 - t_ash_end), 0.0, 1.0))
				target_wr = flourish_wr.lerp(rest_wr, s) + Vector3(0.0, sin(s * PI) * 0.025, 0.0)

		if cn != null:
			cn.visible = true
			cn.set_emitting(true)
			cn.set_inhale(drag_glow)
			cn.tick(dt, elapsed)

		target_wr.y = maxf(target_wr.y, rim_min_y + 0.01)
		r["last_rw_skel"] = target_wr
		_solve_right_arm_ik(skel, bones, target_wr, 1.0 if has_legs else ik_blend, ik_pole)
		if has_legs:
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, _cigar_hand_local_basis(), desired_cig_basis, ik_blend, 1.0)
		else:
			_aim_hand_bone_with_prop(skel, bones, _cigar_hand_local_basis(), desired_cig_basis, ik_blend)

		if u >= 1.0:
			_cancel_ai_social(pid)

	elif social_act == "slam_point":
		var clamped_yaw := clampf(float(r.get("social_target_yaw", 0.0)), -0.82, 0.82)
		var eff_point_yaw := clamped_yaw
		var slam_wr := Vector3(clampf(rest_wr.x + 0.02, -0.34, -0.10), rim_min_y, clampf(rest_wr.z + 0.08, 0.30, 0.50))
		var target_wr := rest_wr
		var ik_blend := 1.0
		var cur_pole := Vector3(-0.70, -0.58, 0.22)
		var point_slerp := 0.0

		match cid:
			"don-porky":
				# Heavy DOUBLE-BEAT fist slam -> wide sweeping mafia boss finger point across the table!
				var raise_wr := slam_wr + Vector3(0.0, 0.28, -0.02)
				var mid_raise := slam_wr + Vector3(0.0, 0.20, -0.01)
				if u < 0.12:
					ik_blend = _smoothstep(0.0, 0.06, u)
					target_wr = rest_wr.lerp(raise_wr, clampf(_ease_out_back(u / 0.12, 1.12), 0.0, 1.06))
				elif u < 0.24:
					var sl := pow(clampf((u - 0.12) / 0.055, 0.0, 1.0), 2.2)
					var up := _ease_in_out_cubic(clampf((u - 0.175) / 0.065, 0.0, 1.0))
					target_wr = raise_wr.lerp(slam_wr, sl).lerp(mid_raise, up)
					if u >= 0.16 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.022)
						trigger_table_jolt(0.36)
						spawn_table_dust_puff(skel.global_transform * slam_wr, 0.90)
				elif u < 0.40:
					var sl2 := pow(clampf((u - 0.24) / 0.065, 0.0, 1.0), 2.3)
					target_wr = mid_raise.lerp(slam_wr, sl2)
					if u >= 0.29 and not bool(r.get("social_ev2", false)):
						r["social_ev2"] = true
						screen_shake = maxf(screen_shake, 0.032)
						trigger_table_jolt(0.54)
						_impulse_lamp_sway(0.11, 0.05)
						spawn_table_dust_puff(skel.global_transform * slam_wr, 1.25)
				elif u < 0.84:
					cur_pole = Vector3(-0.52, -0.78, 0.20)
					var sw_u := clampf((u - 0.40) / 0.44, 0.0, 1.0)
					var sweep := sin(sw_u * PI * 1.35 - 0.55)
					eff_point_yaw = clampf(clamped_yaw + sweep * 0.48, -0.82, 0.82)
					var pdir_l := Vector3(sin(eff_point_yaw), 0.0, cos(eff_point_yaw)).normalized()
					var point_wr := Vector3(
						clampf(pdir_l.x * 0.48 - 0.10, -0.46, 0.36),
						maxf(rim_min_y + 0.24, head_gpos.y - 0.14),
						clampf(pdir_l.z * 0.64 - seat_z_off, 0.38, 0.66)
					)
					target_wr = slam_wr.lerp(point_wr, _ease_out_back(clampf(sw_u * 4.0, 0.0, 1.0), 1.05))
					point_slerp = _smoothstep(0.38, 0.46, u)
				else:
					cur_pole = Vector3(-0.58, -0.70, 0.22)
					var pdir_l := Vector3(sin(clamped_yaw), 0.0, cos(clamped_yaw)).normalized()
					var point_wr := Vector3(clampf(pdir_l.x * 0.44 - 0.10, -0.44, 0.34), maxf(rim_min_y + 0.24, head_gpos.y - 0.14), clampf(pdir_l.z * 0.62 - seat_z_off, 0.38, 0.64))
					target_wr = point_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.84) / 0.16))
					ik_blend = 1.0 - _smoothstep(0.88, 1.0, u)
					point_slerp = 1.0 - _smoothstep(0.84, 0.98, u)
			"clucky":
				# Quick frantic mini-slap -> rapid 4-beat frantic jabbing finger pokes!
				var pdir_l := Vector3(sin(clamped_yaw), 0.0, cos(clamped_yaw)).normalized()
				var point_wr := Vector3(
					clampf(pdir_l.x * 0.44 - 0.08, -0.42, 0.34),
					maxf(rim_min_y + 0.24, head_gpos.y - 0.12),
					clampf(pdir_l.z * 0.62 - seat_z_off, 0.38, 0.65)
				)
				if u < 0.20:
					ik_blend = _smoothstep(0.0, 0.06, u)
					var sl := pow(clampf(u / 0.14, 0.0, 1.0), 1.9)
					target_wr = (rest_wr + Vector3(0.0, 0.14, 0.0)).lerp(slam_wr, sl)
					if u >= 0.14 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.016)
						spawn_table_dust_puff(skel.global_transform * slam_wr, 0.65)
				elif u < 0.84:
					cur_pole = Vector3(-0.50, -0.80, 0.20)
					var jab := (
						exp(-pow((u - 0.30) / 0.028, 2.0))
						+ exp(-pow((u - 0.44) / 0.028, 2.0))
						+ exp(-pow((u - 0.58) / 0.028, 2.0))
						+ exp(-pow((u - 0.72) / 0.028, 2.0))
					)
					var snap := clampf((u - 0.20) / 0.08, 0.0, 1.0)
					target_wr = slam_wr.lerp(point_wr, snap) + Vector3(pdir_l.x * 0.085 * jab, -0.028 * jab, pdir_l.z * 0.085 * jab)
					point_slerp = _smoothstep(0.18, 0.26, u)
				else:
					target_wr = point_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.84) / 0.16))
					ik_blend = 1.0 - _smoothstep(0.88, 1.0, u)
					point_slerp = 1.0 - _smoothstep(0.84, 0.98, u)
			"madame-foxy":
				# NO brute fist smash — crisp 2-tap delicate knuckle/finger rap -> slow poised accusing finger extend!
				var pdir_l := Vector3(sin(clamped_yaw), 0.0, cos(clamped_yaw)).normalized()
				var tap_hover := slam_wr + Vector3(0.0, 0.068, 0.02)
				var point_wr := Vector3(
					clampf(pdir_l.x * 0.42 - 0.10, -0.42, 0.32),
					maxf(rim_min_y + 0.22, head_gpos.y - 0.15),
					clampf(pdir_l.z * 0.60 - seat_z_off, 0.38, 0.62)
				)
				if u < 0.34:
					ik_blend = _smoothstep(0.0, 0.08, u)
					var rise := _ease_in_out_cubic(clampf(u / 0.10, 0.0, 1.0))
					var tap := exp(-pow((u - 0.16) / 0.026, 2.0)) + exp(-pow((u - 0.28) / 0.026, 2.0))
					target_wr = rest_wr.lerp(tap_hover, rise) + Vector3(0.0, -0.064 * tap, 0.0)
					if u >= 0.16 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						spawn_table_dust_puff(skel.global_transform * slam_wr, 0.35)
				elif u < 0.84:
					cur_pole = Vector3(-0.56, -0.74, 0.22)
					var ext_s := _ease_in_out_cubic(clampf((u - 0.34) / 0.22, 0.0, 1.0))
					var press := exp(-pow((u - 0.64) / 0.08, 2.0))
					target_wr = tap_hover.lerp(point_wr, ext_s) + Vector3(pdir_l.x * 0.028 * press, 0.0, pdir_l.z * 0.028 * press)
					point_slerp = _smoothstep(0.32, 0.46, u)
				else:
					target_wr = point_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.84) / 0.16))
					ik_blend = 1.0 - _smoothstep(0.88, 1.0, u)
					point_slerp = 1.0 - _smoothstep(0.84, 0.98, u)
			_:
				# deadpan-shiba: Single heavy decisive detective palm plant -> ROCK-STEADY MOTIONLESS accusing point!
				var pdir_l := Vector3(sin(clamped_yaw), 0.0, cos(clamped_yaw)).normalized()
				var raise_wr := slam_wr + Vector3(0.0, 0.14, 0.0)
				var point_wr := Vector3(
					clampf(pdir_l.x * 0.44 - 0.10, -0.44, 0.32),
					maxf(rim_min_y + 0.21, head_gpos.y - 0.16),
					clampf(pdir_l.z * 0.62 - seat_z_off, 0.38, 0.64)
				)
				if u < 0.16:
					ik_blend = _smoothstep(0.0, 0.08, u)
					target_wr = rest_wr.lerp(raise_wr, _ease_in_out_cubic(u / 0.16))
				elif u < 0.34:
					var sl := pow(clampf((u - 0.16) / 0.075, 0.0, 1.0), 2.3)
					target_wr = raise_wr.lerp(slam_wr, sl)
					if u >= 0.22 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.024)
						trigger_table_jolt(0.45)
						spawn_table_dust_puff(skel.global_transform * slam_wr, 0.95)
				elif u < 0.84:
					# 100% ice-cold motionless point (ZERO jabbing!)
					cur_pole = Vector3(-0.54, -0.76, 0.20)
					var s := _ease_in_out_cubic(clampf((u - 0.34) / 0.14, 0.0, 1.0))
					target_wr = slam_wr.lerp(point_wr, s)
					point_slerp = _smoothstep(0.32, 0.44, u)
				else:
					target_wr = point_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.84) / 0.16))
					ik_blend = 1.0 - _smoothstep(0.88, 1.0, u)
					point_slerp = 1.0 - _smoothstep(0.84, 0.98, u)

		target_wr.y = maxf(target_wr.y, rim_min_y)
		r["last_rw_skel"] = target_wr
		_solve_right_arm_ik(skel, bones, target_wr, 1.0 if has_legs else ik_blend, cur_pole)

		var char_fwd := root.global_transform.basis.z.normalized()
		var char_right := root.global_transform.basis.x.normalized()
		var palm_down_basis := Basis(char_right, Vector3.UP, char_fwd).orthonormalized()
		var pdir_w := (Basis(Vector3.UP, eff_point_yaw) * char_fwd + Vector3(0.0, -0.04, 0.0)).normalized()
		var pr := Vector3.UP.cross(pdir_w).normalized()
		if pr.length_squared() < 0.001:
			pr = char_right
		var pu := pdir_w.cross(pr).normalized()
		var desired_point_basis := Basis(pr, pu, pdir_w).orthonormalized()
		_aim_hand_bone_blend_bases(
			skel,
			bones,
			"R",
			_palm_down_hand_local_basis(),
			palm_down_basis,
			_point_hand_local_basis(),
			desired_point_basis,
			point_slerp,
			1.0 if has_legs else ik_blend
		)

		if u >= 1.0:
			_cancel_ai_social(pid)

	elif social_act == "laugh":
		var slap_base := Vector3(clampf(rest_wr.x + 0.02, -0.34, -0.10), rim_min_y + 0.002, clampf(rest_wr.z + 0.07, 0.30, 0.50))
		var target_wr := rest_wr
		var ik_blend := _smoothstep(0.0, 0.10, u) * (1.0 - _smoothstep(0.88, 1.0, u))
		var char_fwd := root.global_transform.basis.z.normalized()
		var char_right := root.global_transform.basis.x.normalized()
		var hand_basis := seated_palm_down
		var use_point_hand := false

		match cid:
			"don-porky":
				# 2 booming knee/table slaps -> signature cheeky shades-tip flourish while leaning back roaring!
				var lift_base := slap_base + Vector3(-0.03, 0.23, -0.03)
				var shades_wr := Vector3(-0.24, maxf(rim_min_y + 0.28, head_gpos.y + 0.02), maxf(rest_wr.z + 0.04, 0.40 - seat_z_off))
				var l_env := _trapezoid_beat(t, 0.14, 1.82, 0.59)
				if u < 0.12:
					target_wr = rest_wr.lerp(lift_base, _ease_out_back(u / 0.12, 1.12))
				elif u < 0.56:
					var slap1 := exp(-pow((u - 0.22) / 0.040, 2.0))
					var slap2 := exp(-pow((u - 0.44) / 0.040, 2.0))
					var slap_dn := clampf(slap1 + slap2, 0.0, 1.0)
					target_wr = lift_base.lerp(slap_base, slap_dn)
					if u >= 0.215 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						screen_shake = maxf(screen_shake, 0.020)
						trigger_table_jolt(0.32)
						spawn_table_dust_puff(skel.global_transform * slap_base, 0.95)
					if u >= 0.435 and not bool(r.get("social_ev2", false)):
						r["social_ev2"] = true
						screen_shake = maxf(screen_shake, 0.022)
						trigger_table_jolt(0.34)
						spawn_table_dust_puff(skel.global_transform * slap_base, 1.05)
					hand_basis = (Basis(char_right, -0.32 * (1.0 - slap_dn) * l_env) * Basis(char_right, Vector3.UP, char_fwd)).orthonormalized()
				elif u < 0.84:
					# Cheeky boss shades-tip flourish (strictly outside snout & face!)
					use_point_hand = true
					var fl_env := _trapezoid_beat(u - 0.56, 0.07, 0.14, 0.07)
					var bob := 0.5 + 0.5 * sin((t - 0.12) * 2.15 * TAU)
					target_wr = lift_base.lerp(shades_wr, fl_env) + Vector3(-0.015 * bob, 0.022 * bob * fl_env, 0.0)
					hand_basis = (Basis(char_right, 0.42) * Basis(char_fwd, 0.36) * Basis(char_right, Vector3.UP, char_fwd)).orthonormalized()
				else:
					target_wr = lift_base.lerp(rest_wr, _ease_in_out_cubic((u - 0.84) / 0.16))
					hand_basis = seated_palm_down
			"clucky":
				# Frantic right wing-flaps & excited rim-slaps (4.6 Hz, strictly >= rim_min_y & outside torso!)
				var flap_hi := slap_base + Vector3(-0.095, 0.215, -0.02)
				var l_env := _trapezoid_beat(t, 0.12, 1.88, 0.55)
				var fast_flap := pow(maxf(0.0, sin((t - 0.10) * 4.60 * TAU)), 1.2)
				target_wr = slap_base.lerp(flap_hi, fast_flap * l_env)
				if u < 0.10:
					target_wr = rest_wr.lerp(target_wr, _ease_in_out_cubic(u / 0.10))
				elif u > 0.86:
					target_wr = target_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.86) / 0.14))
				if u >= 0.22 and not bool(r.get("social_ev1", false)):
					r["social_ev1"] = true
					spawn_table_dust_puff(skel.global_transform * slap_base, 0.65)
				if u >= 0.54 and not bool(r.get("social_ev2", false)):
					r["social_ev2"] = true
					spawn_table_dust_puff(skel.global_transform * slap_base, 0.58)
				hand_basis = (Basis(char_right, -0.32 * fast_flap * l_env) * Basis(char_fwd, -0.28 * fast_flap * l_env) * Basis(char_right, Vector3.UP, char_fwd)).orthonormalized()
			"madame-foxy":
				# Gloved right hand sweeps gracefully up to cover her mouth/snout area (strictly clear of muzzle!) with silky smug shimmer!
				use_point_hand = true
				var mouth_cover_wr := Vector3(-0.18, maxf(rim_min_y + 0.26, head_gpos.y - 0.05), maxf(rest_wr.z + 0.08, 0.44 - seat_z_off))
				var l_env := _trapezoid_beat(t, 0.20, 1.70, 0.65)
				var ripple := (0.5 + 0.5 * sin((t - 0.16) * 2.75 * TAU)) * l_env
				target_wr = rest_wr.lerp(mouth_cover_wr, l_env) + Vector3(-0.010 * ripple, 0.018 * ripple, 0.008 * ripple)
				hand_basis = (Basis(char_right, 0.44 + 0.10 * ripple) * Basis(char_fwd, 0.56) * Basis(char_right, Vector3.UP, char_fwd)).orthonormalized()
			_:
				# deadpan-shiba: Crisp single flat rim tap synced to snort-nod #2 (u=0.36), then straight back to stone-still rest!
				var tap_lift := slap_base + Vector3(0.0, 0.075, 0.0)
				if u < 0.26:
					target_wr = rest_wr.lerp(tap_lift, _ease_in_out_cubic(u / 0.26))
				elif u < 0.40:
					var s := pow(clampf((u - 0.26) / 0.10, 0.0, 1.0), 2.1)
					target_wr = tap_lift.lerp(slap_base, s)
					if u >= 0.35 and not bool(r.get("social_ev1", false)):
						r["social_ev1"] = true
						trigger_table_jolt(0.18)
						spawn_table_dust_puff(skel.global_transform * slap_base, 0.48)
				elif u < 0.58:
					target_wr = slap_base.lerp(rest_wr, _ease_in_out_cubic((u - 0.40) / 0.18))
				else:
					target_wr = rest_wr
					ik_blend = 0.0
				hand_basis = seated_palm_down

		target_wr.y = maxf(target_wr.y, rim_min_y)
		r["last_rw_skel"] = target_wr
		_solve_right_arm_ik(skel, bones, target_wr, 1.0 if has_legs else ik_blend, Vector3(-0.92, -0.22, 0.16))
		var target_hand_local := _point_hand_local_basis() if use_point_hand else _palm_down_hand_local_basis()
		if has_legs:
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, target_hand_local, hand_basis, ik_blend, 1.0)
		else:
			_aim_hand_bone_with_prop(skel, bones, target_hand_local, hand_basis, ik_blend)

		if u >= 1.0:
			_cancel_ai_social(pid)

	elif social_act == "coin_flip":
		var coin_n: Node3D = r.get("coin_node", null)
		var coin_piv: Node3D = r.get("coin_hand_pivot", null)
		var target_wr := rest_wr
		var ik_blend := 1.0
		var palm_pitch := 0.0
		var cup_angle := 0.73
		var char_fwd := root.global_transform.basis.z.normalized()
		var char_right := root.global_transform.basis.x.normalized()

		match cid:
			"don-porky":
				# Flashy high boastful toss -> wide triumphant catch-and-flash palm!
				var ready_wr := Vector3(-0.36, maxf(rim_min_y + 0.16, head_gpos.y - 0.20), 0.50 - seat_z_off)
				var flick_wr := ready_wr + Vector3(-0.02, 0.16, 0.05)
				var catch_wr := ready_wr + Vector3(-0.07, -0.05, 0.02)
				var show_wr := Vector3(-0.22, maxf(rim_min_y + 0.24, head_gpos.y - 0.10), clampf(0.57 - seat_z_off, 0.42, 0.60))
				if u < 0.22:
					ik_blend = _smoothstep(0.0, 0.10, u)
					var s := _ease_in_out_cubic(u / 0.22)
					target_wr = rest_wr.lerp(ready_wr, s) + Vector3(0.0, -0.025 * sin(s * PI), 0.0)
					if coin_n != null:
						coin_n.visible = true
				elif u < 0.28:
					var s := _ease_out_back((u - 0.22) / 0.06, 1.15)
					target_wr = ready_wr.lerp(flick_wr, clampf(s, 0.0, 1.06))
					palm_pitch = -0.50 * clampf((u - 0.22) / 0.06, 0.0, 1.0)
				elif u < 0.76:
					var s := _ease_in_out_cubic(clampf((u - 0.28) / 0.14, 0.0, 1.0))
					target_wr = flick_wr.lerp(ready_wr, s)
					palm_pitch = lerpf(-0.44, 0.06, s)
					if coin_n != null:
						coin_n.visible = false
				elif u < 0.90:
					if coin_n != null:
						coin_n.visible = true
					if u < 0.80:
						var cs := sin(clampf((u - 0.76) / 0.04, 0.0, 1.0) * PI)
						target_wr = ready_wr.lerp(catch_wr, cs)
						palm_pitch = 0.28 * cs
					else:
						var ss := _ease_out_back(clampf((u - 0.80) / 0.10, 0.0, 1.0), 1.12)
						target_wr = catch_wr.lerp(show_wr, clampf(ss, 0.0, 1.05))
						palm_pitch = -0.18
				else:
					target_wr = show_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.90) / 0.10))
					ik_blend = 1.0 - _smoothstep(0.92, 1.0, u)
					if coin_n != null:
						coin_n.visible = (u < 0.94)
			"clucky":
				# Panicked crooked high toss -> scrambling hand -> clumsy last-second desperate grab catch!
				var ready_wr := Vector3(-0.32, maxf(rim_min_y + 0.16, head_gpos.y - 0.19), 0.48 - seat_z_off)
				var flick_wr := ready_wr + Vector3(-0.06, 0.11, 0.03)
				var lunge_wr := Vector3(-0.16, maxf(rim_min_y + 0.10, head_gpos.y - 0.25), clampf(0.56 - seat_z_off, 0.42, 0.60))
				if u < 0.22:
					ik_blend = _smoothstep(0.0, 0.10, u)
					target_wr = rest_wr.lerp(ready_wr, _ease_in_out_cubic(u / 0.22))
					if coin_n != null:
						coin_n.visible = true
				elif u < 0.28:
					var s := _ease_in_out_cubic((u - 0.22) / 0.06)
					target_wr = ready_wr.lerp(flick_wr, s)
					palm_pitch = -0.38 * s
				elif u < 0.76:
					var air_u := (u - 0.28) / 0.48
					var scramble := sin(air_u * 2.4 * TAU)
					target_wr = ready_wr.lerp(lunge_wr, air_u * 0.75) + Vector3(0.055 * scramble, 0.025 * cos(air_u * 3.0 * TAU), 0.0)
					if coin_n != null:
						coin_n.visible = false
				elif u < 0.89:
					if coin_n != null:
						coin_n.visible = true
					var cs := sin(clampf((u - 0.76) / 0.07, 0.0, 1.0) * PI)
					target_wr = lunge_wr + Vector3(0.03 * cs, -0.045 * cs, 0.02 * cs)
					palm_pitch = 0.34 * cs
				else:
					target_wr = lunge_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.89) / 0.11))
					ik_blend = 1.0 - _smoothstep(0.91, 1.0, u)
					if coin_n != null:
						coin_n.visible = (u < 0.94)
			"madame-foxy":
				# Effortless minimal wrist flick -> smooth blind side-palm catch!
				var ready_wr := Vector3(-0.34, maxf(rim_min_y + 0.15, head_gpos.y - 0.20), 0.48 - seat_z_off)
				var flick_wr := ready_wr + Vector3(0.0, 0.042, 0.01)
				var blind_wr := ready_wr + Vector3(-0.05, -0.01, 0.01)
				if u < 0.22:
					ik_blend = _smoothstep(0.0, 0.10, u)
					target_wr = rest_wr.lerp(ready_wr, _ease_in_out_cubic(u / 0.22))
					if coin_n != null:
						coin_n.visible = true
				elif u < 0.27:
					var s := _ease_in_out_cubic((u - 0.22) / 0.05)
					target_wr = ready_wr.lerp(flick_wr, s)
					palm_pitch = -0.22 * s
				elif u < 0.72:
					target_wr = flick_wr.lerp(blind_wr, _ease_in_out_cubic(clampf((u - 0.27) / 0.20, 0.0, 1.0)))
					if coin_n != null:
						coin_n.visible = false
				elif u < 0.87:
					if coin_n != null:
						coin_n.visible = true
					var cs := sin(clampf((u - 0.72) / 0.08, 0.0, 1.0) * PI)
					target_wr = blind_wr + Vector3(-0.015 * cs, -0.020 * cs, 0.0)
					palm_pitch = 0.14 * cs
				else:
					target_wr = blind_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.87) / 0.13))
					ik_blend = 1.0 - _smoothstep(0.90, 1.0, u)
					if coin_n != null:
						coin_n.visible = (u < 0.93)
			_:
				# deadpan-shiba: Minimalist low micro-flip (half height, tight wrist snap) -> deadpan motionless catch!
				var ready_wr := Vector3(-0.34, maxf(rim_min_y + 0.09, head_gpos.y - 0.24), 0.44 - seat_z_off)
				var flick_wr := ready_wr + Vector3(0.0, 0.036, 0.0)
				if u < 0.20:
					ik_blend = _smoothstep(0.0, 0.10, u)
					target_wr = rest_wr.lerp(ready_wr, _ease_in_out_cubic(u / 0.20))
					if coin_n != null:
						coin_n.visible = true
				elif u < 0.25:
					var s := _ease_in_out_cubic((u - 0.20) / 0.05)
					target_wr = ready_wr.lerp(flick_wr, s)
					palm_pitch = -0.20 * s
				elif u < 0.62:
					target_wr = flick_wr.lerp(ready_wr, _ease_in_out_cubic(clampf((u - 0.25) / 0.12, 0.0, 1.0)))
					if coin_n != null:
						coin_n.visible = false
				elif u < 0.78:
					if coin_n != null:
						coin_n.visible = true
					var cs := sin(clampf((u - 0.62) / 0.08, 0.0, 1.0) * PI)
					target_wr = ready_wr + Vector3(0.0, -0.016 * cs, 0.0)
					palm_pitch = 0.10 * cs
				else:
					target_wr = ready_wr.lerp(rest_wr, _ease_in_out_cubic((u - 0.78) / 0.22))
					ik_blend = 1.0 - _smoothstep(0.84, 1.0, u)
					if coin_n != null:
						coin_n.visible = (u < 0.88)

		target_wr.y = maxf(target_wr.y, rim_min_y + 0.01)
		r["last_rw_skel"] = target_wr
		_solve_right_arm_ik(skel, bones, target_wr, 1.0 if has_legs else ik_blend, ik_pole)
		var cup_roll := Basis(char_fwd, cup_angle)
		var coin_hand_basis := (Basis(char_right, palm_pitch) * cup_roll * Basis(char_right, Vector3.UP, char_fwd)).orthonormalized()
		if has_legs:
			_aim_hand_bone_blend_bases(skel, bones, "R", _palm_down_hand_local_basis(), seated_palm_down, _coin_hand_local_basis(), coin_hand_basis, ik_blend, 1.0)
		else:
			_aim_hand_bone_with_prop(skel, bones, _coin_hand_local_basis(), coin_hand_basis, ik_blend)

		# Launch coin AFTER IK & Hand_R pose update with character-specific apex & trajectory!
		var launch_u := 0.225 if cid == "deadpan-shiba" else 0.245
		if u >= launch_u and not bool(r.get("social_ev1", false)):
			r["social_ev1"] = true
			if coin_n != null:
				coin_n.visible = false
			var toss_world := _get_coin_hand_world_pos(r)
			var catch_u := 0.62 if cid == "deadpan-shiba" else (0.72 if cid == "madame-foxy" else 0.76)
			var air_dur := (catch_u - u) * maxf(0.1, float(r.get("social_dur", 2.30)))
			var apex_h := 0.62 if cid == "don-porky" else (0.56 if cid == "clucky" else (0.40 if cid == "madame-foxy" else 0.22))
			var coin_drift := (-char_right * 0.10 + char_fwd * 0.10)
			if cid == "clucky":
				coin_drift = (char_right * 0.20 + char_fwd * 0.14)
			elif cid == "madame-foxy":
				coin_drift = (-char_right * 0.14 + char_fwd * 0.06)
			elif cid == "deadpan-shiba":
				coin_drift = char_fwd * 0.04
			spawn_coin_flip_vfx(toss_world, apex_h, air_dur, false, coin_piv, coin_drift, pid)

		if u >= 1.0:
			_cancel_ai_social(pid)

func _drink_reach_lean(cid: String, t: float) -> float:
	match cid:
		"don-porky":
			return maxf(_trapezoid_beat(t - 0.04, 0.34, 0.16, 0.22), _trapezoid_beat(t - 2.06, 0.26, 0.16, 0.26))
		"clucky":
			return maxf(_trapezoid_beat(t - 0.02, 0.30, 0.16, 0.22), _trapezoid_beat(t - 1.96, 0.28, 0.16, 0.26))
		"madame-foxy":
			return maxf(_trapezoid_beat(t - 0.02, 0.34, 0.16, 0.22), _trapezoid_beat(t - 2.58, 0.26, 0.16, 0.22))
		_:
			return maxf(_trapezoid_beat(t - 0.04, 0.34, 0.16, 0.22), _trapezoid_beat(t - 1.90, 0.28, 0.16, 0.26))

func _drink_sip_focus(cid: String, t: float) -> float:
	match cid:
		"don-porky":
			return _trapezoid_beat(t - 0.72, 0.24, 1.08, 0.24)
		"clucky":
			return _trapezoid_beat(t - 0.80, 0.22, 0.96, 0.24)
		"madame-foxy":
			return _trapezoid_beat(t - 1.32, 0.26, 1.02, 0.24)
		_:
			return _trapezoid_beat(t - 0.24, 0.28, 1.48, 0.24)

func _attach_seat_glass_to_rig(r: Dictionary) -> void:
	var seat_i: int = int(r["seat"])
	var pivot: Node3D = r.get("drink_hand_pivot", null)
	if pivot == null or not seat_glasses.has(seat_i):
		return
	var wg: Node3D = seat_glasses[seat_i]
	if not is_instance_valid(wg):
		return
	var prev_gxf := wg.global_transform
	var par := wg.get_parent()
	if par != null:
		par.remove_child(wg)
	pivot.add_child(wg)
	Props3D._set_coaster_visible(wg, false)
	var attach_pos := Vector3(0.0, -0.030, 0.0)
	var attach_basis := Basis.IDENTITY
	var skel: Skeleton3D = r.get("skel", null)
	var bones: Dictionary = r.get("bones", {})
	if skel != null and bones.has("Hand_R"):
		var h_idx: int = int(bones["Hand_R"]["idx"])
		var live_piv_gxf := skel.global_transform * skel.get_bone_global_pose(h_idx) * pivot.transform
		var attach_local := live_piv_gxf.affine_inverse() * prev_gxf
		attach_pos = attach_local.origin
		attach_basis = attach_local.basis.orthonormalized()
	wg.position = attach_pos
	wg.basis = attach_basis
	wg.scale = Vector3.ONE
	wg.visible = true
	r["drink_attach_pos"] = attach_pos
	r["drink_attach_basis"] = attach_basis
	r["drink_attach_t"] = 0.0
	r["social_holding_glass"] = true
