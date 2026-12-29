class_name TavernWorld
extends Node3D

## Native Godot 4 Forward+ Speakeasy World for Crook's Bar:
## - Pure FPS mouse head-look (zero camera tug-of-war!)
## - Exact 2-bone analytical arm IK so ALL 4 rigged characters raise the Revolver cleanly to their own temple
## - Zero high-frequency jitter/twitching; calm organic breathing & head tracking
## - Poly Haven CC0 2K scanned PBR textures + real interior HDRI IBL lighting + Blender Victorian architecture

const TABLE_Y := 0.90

const SEATS := [
	{
		"seat": 0,
		"pos": Vector3(0.0, 0.0, 1.56),
		"rot_y": PI,
		"box": Vector3(0.0, TABLE_Y, 0.54),
		"revolver": Vector3(0.0, TABLE_Y + 0.16, 0.86),
		"chips": Vector3(-0.56, TABLE_Y + 0.004, 0.72),
		"glass": Vector3(0.64, TABLE_Y + 0.002, 0.68),
	},
	{
		"seat": 1,
		"pos": Vector3(-1.46, 0.0, -0.20),
		"rot_y": PI * 0.42,
		"box": Vector3(-0.58, TABLE_Y, -0.06),
		"revolver": Vector3(-0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(-0.78, TABLE_Y + 0.004, -0.52),
		"glass": Vector3(-0.84, TABLE_Y + 0.002, 0.44),
	},
	{
		"seat": 2,
		"pos": Vector3(0.0, 0.0, -1.52),
		"rot_y": 0.0,
		"box": Vector3(0.0, TABLE_Y, -0.58),
		"revolver": Vector3(0.0, TABLE_Y + 0.24, -0.88),
		"chips": Vector3(0.54, TABLE_Y + 0.004, -0.78),
		"glass": Vector3(-0.58, TABLE_Y + 0.002, -0.76),
	},
	{
		"seat": 3,
		"pos": Vector3(1.46, 0.0, -0.20),
		"rot_y": -PI * 0.42,
		"box": Vector3(0.58, TABLE_Y, -0.06),
		"revolver": Vector3(0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(0.78, TABLE_Y + 0.004, 0.46),
		"glass": Vector3(0.82, TABLE_Y + 0.002, -0.52),
	},
]

var camera := Camera3D.new()
var fp_roulette_pivot := Node3D.new()
var fp_arm_holder := Node3D.new()
var fp_revolver_mount := Node3D.new()
var fp_light := OmniLight3D.new()
var fp_raise_t := 0.0

var lamp_pivot := Node3D.new()
var main_lamp_light := SpotLight3D.new()
var snipe_spotlight := SpotLight3D.new()
var mystery_box := Props3D.MysteryBoxNode.new()
var revolver := Props3D.RevolverNode.new()
var revolver_world_holder := Node3D.new()
var revolver_hand_pivot := Node3D.new()

var landlord_root := Node3D.new()
var landlord_skel: Skeleton3D = null
var landlord_bones: Dictionary = {}
var landlord_light := OmniLight3D.new()
var landlord_rent_mode := false
var landlord_swivel := 0.0

var wood_tex: Texture2D
var players_root := Node3D.new()
var cards_root := Node3D.new()

var char_rigs: Dictionary = {}       # player_id -> Dictionary
var chip_stacks: Dictionary = {}     # player_id -> ChipStackNode
var nameplates_3d: Dictionary = {}   # player_id -> Label3D
var status_stamps_3d: Dictionary = {} # player_id -> Label3D (Rent Night diegetic stamp!)
var table_cards: Array = []          # Array[TableCardNode]

var elapsed := 0.0
var screen_shake := 0.0
var is_title_mode := true

# Pure FPS head-look state (100% player controlled — NEVER yanked by AI turns!)
var look_yaw := 0.0
var look_pitch := -0.18
var current_yaw := 0.0
var current_pitch := -0.18
var current_fov := 54.0
var cam_base_pos := Vector3(0.0, 1.68, 1.90)
var current_cam_pos := Vector3(0.0, 1.68, 1.90)

var snipe_highlight_id: String = ""
var _active_actor_id: String = ""
var _human_is_merchant := false
var _human_is_buyer := false
var _human_is_sniper := false
var _human_is_roulette := false
var _any_roulette := false
var _revolver_attached_pid := ""
var _revolver_in_fp := false

func _ready() -> void:
	wood_tex = ProceduralTextures.make_wood_texture()

	_build_environment()
	_build_tavern_room()
	_build_camera()

	add_child(players_root)
	add_child(cards_root)
	add_child(revolver_world_holder)

	mystery_box.setup(wood_tex)
	mystery_box.position = Vector3(0.0, TABLE_Y, 0.0)
	mystery_box.target_pos = Vector3(0.0, TABLE_Y, 0.0)
	add_child(mystery_box)

	revolver.setup()
	revolver.visible = false
	revolver_world_holder.add_child(revolver)

	_build_landlord_owl()

func _load_pbr_mat(slot: String, tint := Color(1, 1, 1), uv_scale := Vector3.ONE, rough_scale := 1.0, metal := 0.0, normal_scale := 1.0) -> StandardMaterial3D:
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
							var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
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

	if ResourceLoader.exists("res://assets/models/rigged/fp_revolver_arm.glb"):
		var fp_arm := Props3D._instantiate_glb("res://assets/models/rigged/fp_revolver_arm.glb")
		fp_arm.scale = Vector3(0.76, 0.76, 0.76)
		fp_arm_holder.add_child(fp_arm)
	fp_revolver_mount.position = Vector3(0.0, 0.095 * 0.76, 0.102 * 0.76)

	fp_light.position = Vector3(0.08, 0.04, -0.20)
	fp_light.light_color = Color(1.0, 0.84, 0.58)
	fp_light.light_energy = 1.85
	fp_light.omni_range = 1.8
	fp_light.visible = false
	camera.add_child(fp_light)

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
	add_child(floor_m)

	# Card Table: deep matte baize felt + rich satin mahogany rim (no blown-out neon specular ring!)
	var table_glb := Props3D._instantiate_glb("res://assets/models/props/tavern_table.glb")
	_apply_polyhaven_surface_upgrade(table_glb, {
		"felt": {"slot": "felt", "replace_albedo": false, "rough": 0.96, "normal_scale": 0.45},
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.48, 0.32, 0.24), "rough": 0.68, "normal_scale": 0.75},
	})
	add_child(table_glb)

	for s in SEATS:
		var wg := Props3D.build_whiskey_glass()
		wg.position = s["glass"]
		add_child(wg)
	var ashtray := Props3D.build_ashtray()
	ashtray.position = Vector3(-0.48, TABLE_Y + 0.002, 0.42)
	add_child(ashtray)

	_build_particles()

	var wall_rules := {
		"brick": {"slot": "brick", "replace_albedo": true, "tint": Color(0.52, 0.40, 0.36), "rough": 0.95, "normal_scale": 1.35, "uv_scale": Vector3(2.0, 2.0, 1.0)},
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.42, 0.28, 0.22), "rough": 0.62, "normal_scale": 0.85},
	}

	# Back wall: 3 seamless architectural bays with Poly Haven scanned 2K brick & mahogany
	for bx in [-3.0, 0.0, 3.0]:
		var wb := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wb, wall_rules)
		wb.position = Vector3(bx, 0.0, -3.75)
		add_child(wb)

	for bz in [-2.25, 0.75, 3.75]:
		var wl := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wl, wall_rules)
		wl.position = Vector3(-4.40, 0.0, bz)
		wl.rotation.y = PI * 0.5
		add_child(wl)

		var wr := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		_apply_polyhaven_surface_upgrade(wr, wall_rules)
		wr.position = Vector3(4.40, 0.0, bz)
		wr.rotation.y = -PI * 0.5
		add_child(wr)

	var ceiling := Props3D._instantiate_glb("res://assets/models/env/ceiling_beams.glb")
	_apply_polyhaven_surface_upgrade(ceiling, {
		"wood": {"slot": "wood_floor", "replace_albedo": true, "tint": Color(0.45, 0.34, 0.26), "rough": 0.78, "normal_scale": 1.0},
	})
	ceiling.position = Vector3(0.0, 3.92, 0.0)
	add_child(ceiling)

	var back_bar := Props3D._instantiate_glb("res://assets/models/env/back_bar_cabinet.glb")
	_apply_polyhaven_surface_upgrade(back_bar, {
		"mahogany": {"slot": "mahogany", "replace_albedo": true, "tint": Color(0.62, 0.44, 0.36), "rough": 0.46, "normal_scale": 0.8},
	})
	back_bar.position = Vector3(0.0, 0.0, -2.72)
	add_child(back_bar)

	var art_l := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	art_l.position = Vector3(-4.26, 2.24, -1.25)
	art_l.rotation.y = PI * 0.5
	add_child(art_l)

	var art_r := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	art_r.position = Vector3(4.26, 2.24, -1.25)
	art_r.rotation.y = -PI * 0.5
	add_child(art_r)

	var barrels_l := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	barrels_l.position = Vector3(-3.55, 0.0, -2.95)
	barrels_l.rotation.y = 0.55
	add_child(barrels_l)

	var barrels_r := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	barrels_r.position = Vector3(3.55, 0.0, -2.95)
	barrels_r.rotation.y = -0.55
	add_child(barrels_r)

	# Mount curated Poly Haven CC0 hero props if present
	_mount_polyhaven_hero_props()

	for side in [-1.0, 1.0]:
		for b in range(5):
			var bx: float = side * (1.12 + b * 0.34)
			var bottle := Props3D.build_liquor_bottle(b + (1 if side > 0 else 0))
			bottle.position = Vector3(bx, 1.565, -3.52)
			bottle.rotation.y = randf_range(-0.35, 0.35)
			add_child(bottle)
		for b2 in range(4):
			var bx2: float = side * (1.22 + b2 * 0.38)
			var bottle2 := Props3D.build_liquor_bottle(b2 + 2 + (1 if side < 0 else 0))
			bottle2.position = Vector3(bx2, 2.045, -3.52)
			bottle2.rotation.y = randf_range(-0.35, 0.35)
			add_child(bottle2)

		# Subtle low-key warm shelf accent (keeps background deep moody noir instead of washed-out orange!)
		var shelf_glow := OmniLight3D.new()
		shelf_glow.position = Vector3(side * 1.75, 1.80, -3.10)
		shelf_glow.light_color = Color(1.0, 0.66, 0.30)
		shelf_glow.light_energy = 0.24
		shelf_glow.omni_range = 2.2
		add_child(shelf_glow)

		# Real Hand-Crafted Poly Haven Industrial Vintage Wall Sconce (intimate pool of amber, dark walls around!)
		var sc_path := "res://assets/polyhaven/models/industrial_wall_sconce.glb"
		var sc := Props3D._instantiate_glb(sc_path if ResourceLoader.exists(sc_path) else "res://assets/models/props/wall_sconce.glb")
		sc.position = Vector3(side * 2.48, 2.46, -3.62)
		add_child(sc)
		var sl := OmniLight3D.new()
		sl.position = Vector3(side * 2.48, 2.50, -3.32)
		sl.light_color = Color(1.0, 0.66, 0.30)
		sl.light_energy = 0.42
		sl.omni_range = 2.8
		add_child(sl)

	var neon_tex := load("res://assets/branding/logo-neon-tavern.jpg") as Texture2D
	if neon_tex != null:
		var sign_mesh := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.36, 1.33)
		sign_mesh.mesh = quad
		sign_mesh.position = Vector3(0.0, 2.94, -3.56)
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

		var sign_glow := OmniLight3D.new()
		sign_glow.position = Vector3(0.0, 2.82, -3.18)
		sign_glow.light_color = Color(1.0, 0.48, 0.18)
		sign_glow.light_energy = 0.48
		sign_glow.omni_range = 2.8
		add_child(sign_glow)

	# ONE HERO OVERHEAD PENDANT SPOTLIGHT carving dramatic chiaroscuro onto the poker table & faces!
	lamp_pivot.position = Vector3(0.0, 3.88, -0.05)
	add_child(lamp_pivot)
	var lamp_glb := Props3D._instantiate_glb("res://assets/models/props/pendant_lamp.glb")
	lamp_pivot.add_child(lamp_glb)

	main_lamp_light.position = Vector3(0, -1.56, 0)
	main_lamp_light.rotation_degrees = Vector3(-90, 0, 0)
	main_lamp_light.light_color = Color(1.0, 0.80, 0.52)
	main_lamp_light.light_energy = 4.4
	main_lamp_light.light_volumetric_fog_energy = 2.8
	main_lamp_light.spot_range = 6.2
	main_lamp_light.spot_angle = 44.0
	main_lamp_light.spot_angle_attenuation = 1.15
	main_lamp_light.shadow_enabled = true
	lamp_pivot.add_child(main_lamp_light)

	# Dramatic Crimson Overhead Targeting Spotlight for SNIPE_TARGET / Rent Defaulter!
	snipe_spotlight.position = Vector3(0.0, 3.10, 0.0)
	snipe_spotlight.light_color = Color(1.0, 0.22, 0.18)
	snipe_spotlight.light_energy = 7.5
	snipe_spotlight.light_volumetric_fog_energy = 3.2
	snipe_spotlight.spot_range = 6.0
	snipe_spotlight.spot_angle = 20.0
	snipe_spotlight.spot_angle_attenuation = 1.2
	snipe_spotlight.visible = false
	add_child(snipe_spotlight)

func _mount_polyhaven_hero_props() -> void:
	# 1. Classic tall wooden pub barstools lined cleanly along the front of the back bar (Y=0)
	if ResourceLoader.exists("res://assets/polyhaven/models/bar_chair_round_01.glb"):
		for bx in [-2.30, -1.55, 1.55, 2.30]:
			var stool := Props3D._instantiate_glb("res://assets/polyhaven/models/bar_chair_round_01.glb")
			stool.position = Vector3(bx, 0.0, -2.14)
			stool.rotation.y = randf_range(-0.4, 0.4)
			add_child(stool)

	# 2. Vintage brass oil lamp glowing softly on the right side of the serving bar counter (Y=1.04)
	if ResourceLoader.exists("res://assets/polyhaven/models/vintage_oil_lamp.glb"):
		var oil := Props3D._instantiate_glb("res://assets/polyhaven/models/vintage_oil_lamp.glb")
		oil.position = Vector3(1.52, 1.04, -2.62)
		oil.scale = Vector3(0.56, 0.56, 0.56)
		add_child(oil)
		var ol := OmniLight3D.new()
		ol.position = Vector3(1.52, 1.32, -2.55)
		ol.light_color = Color(1.0, 0.64, 0.22)
		ol.light_energy = 0.45
		ol.omni_range = 1.9
		add_child(ol)

	# 3. Antique ornate wooden mantel clock on the left-center bar counter (clear of cash register & Owl!)
	if ResourceLoader.exists("res://assets/polyhaven/models/mantel_clock_01.glb"):
		var clk := Props3D._instantiate_glb("res://assets/polyhaven/models/mantel_clock_01.glb")
		clk.position = Vector3(-0.62, 1.04, -2.62)
		clk.rotation.y = 0.14
		add_child(clk)

	# 4. Matching Poly Haven industrial sconces on the left & right side walls (subtle dim edge glow)
	if ResourceLoader.exists("res://assets/polyhaven/models/industrial_wall_sconce.glb"):
		for side in [-1.0, 1.0]:
			var sw := Props3D._instantiate_glb("res://assets/polyhaven/models/industrial_wall_sconce.glb")
			sw.position = Vector3(side * 4.26, 2.32, -2.45)
			sw.rotation.y = -side * PI * 0.5
			add_child(sw)
			var swl := OmniLight3D.new()
			swl.position = Vector3(side * 3.92, 2.38, -2.45)
			swl.light_color = Color(1.0, 0.66, 0.30)
			swl.light_energy = 0.30
			swl.omni_range = 2.8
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
	smoke.position = Vector3(-0.50, TABLE_Y + 0.05, 0.45)
	smoke.amount = 9
	smoke.lifetime = 2.8
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0, 1, 0)
	spm.spread = 10.0
	spm.gravity = Vector3(0.012, 0.035, 0.0)
	spm.initial_velocity_min = 0.05
	spm.initial_velocity_max = 0.09
	spm.scale_min = 0.45
	spm.scale_max = 1.0
	smoke.process_material = spm

	var squad := QuadMesh.new()
	squad.size = Vector2(0.09, 0.09)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(0.84, 0.78, 0.72, 0.11))
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	squad.material = smat
	smoke.draw_pass_1 = squad
	add_child(smoke)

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
	for bname in ["Root", "Spine", "Neck", "Head", "UpperArm_L", "Forearm_L", "Hand_L", "UpperArm_R", "Forearm_R", "Hand_R"]:
		var idx := skel.find_bone(bname)
		if idx >= 0:
			var rest := skel.get_bone_rest(idx)
			var grest := skel.get_bone_global_rest(idx)
			out[bname] = {
				"idx": idx,
				"rest_rot": rest.basis.get_rotation_quaternion(),
				"rest_pos": rest.origin,
				"rest_scale": rest.basis.get_scale(),
				"grest_pos": grest.origin,
				"grest_rot": grest.basis.get_rotation_quaternion(),
			}
	return out

func _fix_character_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED
					if sm.metallic > 0.25:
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

## Exact 2-bone analytical IK for UpperArm_R -> Forearm_R in character/skeleton space!
## Guarantees EVERY character (Don Porky, Clucky, Madame Foxy, Deadpan Shiba) smoothly
## brings Hand_R cleanly to their own temple — ZERO sky-pointing arm bugs!
func _solve_right_arm_ik(skel: Skeleton3D, bones: Dictionary, target_wrist: Vector3, blend: float) -> void:
	if skel == null or blend <= 0.001:
		return
	if not (bones.has("UpperArm_R") and bones.has("Forearm_R") and bones.has("Hand_R")):
		return

	var sh_info: Dictionary = bones["UpperArm_R"]
	var el_info: Dictionary = bones["Forearm_R"]
	var wr_info: Dictionary = bones["Hand_R"]

	var p_sh: Vector3 = sh_info["grest_pos"]
	var p_el: Vector3 = el_info["grest_pos"]
	var p_wr: Vector3 = wr_info["grest_pos"]

	var l1 := p_sh.distance_to(p_el)
	var l2 := p_el.distance_to(p_wr)
	var to_t := target_wrist - p_sh
	var dist := clampf(to_t.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.96)
	var dir_t := to_t.normalized()

	# Outward-and-slightly-forward elbow pole vector (anatomical right elbow = -X)
	var pole := Vector3(-1.0, -0.08, 0.22).normalized()
	var ortho := (pole - dir_t * pole.dot(dir_t)).normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var solved_el := p_sh + dir_t * (l1 * cos_a) + ortho * (l1 * sin_a)

	# UpperArm_R: rotate from rest direction (p_el - p_sh) to (solved_el - p_sh)
	var rest_u_dir := (p_el - p_sh).normalized()
	var targ_u_dir := (solved_el - p_sh).normalized()
	var q_u_world := Quaternion(rest_u_dir, targ_u_dir)
	var q_u_goal: Quaternion = q_u_world * sh_info["rest_rot"]
	var q_u_pose: Quaternion = sh_info["rest_rot"].slerp(q_u_goal, blend)
	skel.set_bone_pose_rotation(int(sh_info["idx"]), q_u_pose)

	# Forearm_R: compute its current global direction after UpperArm_R rotated, then align to (target_wrist - solved_el)
	var rest_f_dir := (p_wr - p_el).normalized()
	var cur_f_dir := (q_u_world * rest_f_dir).normalized()
	var targ_f_dir := (target_wrist - solved_el).normalized()
	var q_f_world := Quaternion(cur_f_dir, targ_f_dir)

	# Convert world delta into Forearm_R's parent (UpperArm_R posed) local frame!
	var parent_grot: Quaternion = q_u_world * sh_info["grest_rot"]
	var q_f_local_delta: Quaternion = parent_grot.inverse() * q_f_world * parent_grot
	var q_f_goal: Quaternion = q_f_local_delta * el_info["rest_rot"]
	var q_f_pose: Quaternion = el_info["rest_rot"].slerp(q_f_goal, blend)
	skel.set_bone_pose_rotation(int(el_info["idx"]), q_f_pose)

func _build_landlord_owl() -> void:
	landlord_root.position = Vector3(0.58, 0.14, -3.12)
	landlord_root.rotation.y = PI
	add_child(landlord_root)

	var inst := Props3D._instantiate_glb("res://assets/models/rigged/landlord-owl.glb")
	_fix_character_materials(inst)
	landlord_root.add_child(inst)
	landlord_skel = _find_skeleton(inst)
	landlord_bones = _cache_bones(landlord_skel)
	landlord_swivel = 0.0

	landlord_light.position = Vector3(0, 1.85, -0.85)
	landlord_light.light_color = Color(1.0, 0.76, 0.36)
	landlord_light.light_energy = 0.42
	landlord_light.omni_range = 2.4
	landlord_root.add_child(landlord_light)

func setup_players(players: Array) -> void:
	_detach_revolver_to_world()
	for ch in players_root.get_children():
		ch.queue_free()
	char_rigs.clear()
	chip_stacks.clear()
	nameplates_3d.clear()
	status_stamps_3d.clear()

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

		var cs := Props3D.ChipStackNode.new()
		cs.setup(crest_tex)
		cs.position = layout["chips"]
		cs.set_amount(int(p["chips"]))
		players_root.add_child(cs)
		chip_stacks[p["id"]] = cs

		if seat_i == 0:
			continue

		var root := Node3D.new()
		root.position = layout["pos"]
		root.rotation.y = layout["rot_y"]
		players_root.add_child(root)

		var chair := Props3D._instantiate_glb("res://assets/models/props/saloon_chair.glb")
		_apply_polyhaven_surface_upgrade(chair, chair_rules)
		chair.position = Vector3(0, 0, -0.04)
		root.add_child(chair)

		var char_inst := Props3D._instantiate_glb(prof["model"])
		_fix_character_materials(char_inst)
		root.add_child(char_inst)
		var skel := _find_skeleton(char_inst)
		var bones := _cache_bones(skel)

		var hand_attach: BoneAttachment3D = null
		if skel != null and bones.has("Hand_R"):
			hand_attach = BoneAttachment3D.new()
			hand_attach.bone_name = "Hand_R"
			skel.add_child(hand_attach)

		var rim := OmniLight3D.new()
		rim.position = Vector3(0, 1.66, 0.78)
		rim.light_color = Color(1.0, 0.80, 0.54)
		rim.light_energy = 0.58 if seat_i != 2 else 0.42
		rim.omni_range = 2.0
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

		# Minimal 1-line opponent status (HIDDEN at rest; shown ONLY for active actor, Snipe target, or TAB!)
		var tag_lbl := Label3D.new()
		tag_lbl.font = game_font
		tag_lbl.position = Vector3(0, 1.72, 0.22)
		tag_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_lbl.pixel_size = 0.0015
		tag_lbl.font_size = 22
		tag_lbl.modulate = Color(0.99, 0.90, 0.58)
		tag_lbl.outline_modulate = Color(0.02, 0.01, 0.005, 0.96)
		tag_lbl.outline_size = 10
		tag_lbl.visible = false
		root.add_child(tag_lbl)
		nameplates_3d[p["id"]] = tag_lbl

		char_rigs[p["id"]] = {
			"seat": seat_i,
			"cid": cid,
			"root": root,
			"skel": skel,
			"bones": bones,
			"hand_attach": hand_attach,
			"rim": rim,
			"speech": speech_lbl,
			"speech_timer": 0.0,
			"mood": "idle",
			"mood_timer": 0.0,
			"dead_t": 0.0,
			"look_target": Vector3(0, 1.18, 0),
			"cur_yaw": 0.0,
			"cur_pitch": 0.0,
			"cur_spine_x": 0.0,
			"cur_neck_stretch": 1.0,
			"cur_arm_raise": 0.0,
			"cur_arm_slam": 0.0,
			"phase_off": randf() * TAU,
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
	_revolver_attached_pid = ""
	_revolver_in_fp = false
	fp_roulette_pivot.visible = false
	fp_light.visible = false

func _attach_revolver_to_fp() -> void:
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
	fp_roulette_pivot.visible = true
	fp_light.visible = true
	fp_raise_t = 0.0
	_revolver_in_fp = true

func _attach_revolver_to_hand(pid: String) -> void:
	if not char_rigs.has(pid):
		_detach_revolver_to_world()
		return
	var attach: BoneAttachment3D = char_rigs[pid]["hand_attach"]
	if attach == null:
		_detach_revolver_to_world()
		return
	if _revolver_attached_pid == pid:
		return
	_detach_revolver_to_world()
	# Mount revolver_hand_pivot at the character's palm center (along Hand_R +Y),
	# and offset revolver inside it so the ROSEWOOD GRIP sits squarely INSIDE the character's hand!
	attach.add_child(revolver_hand_pivot)
	revolver_hand_pivot.position = Vector3(0.0, 0.055, 0.0)
	revolver_world_holder.remove_child(revolver)
	revolver_hand_pivot.add_child(revolver)
	# Exact grip-to-origin offset matching fp_revolver_arm (0.76x glb scale -> grip is at (0, -0.072, -0.077))
	revolver.position = Vector3(0.0, 0.068, 0.074)
	revolver.rotation = Vector3.ZERO
	revolver.scale = Vector3(0.84, 0.84, 0.84)
	_revolver_attached_pid = pid

func show_speech(actor_id: String, text: String) -> void:
	if char_rigs.has(actor_id):
		var r: Dictionary = char_rigs[actor_id]
		var lbl: Label3D = r["speech"]
		lbl.text = "“%s”" % text
		lbl.visible = true
		r["speech_timer"] = 4.2

func set_mood(player_id: String, mood: String, dur := 2.2) -> void:
	if char_rigs.has(player_id):
		var r: Dictionary = char_rigs[player_id]
		if r["mood"] == "dead":
			return
		r["mood"] = mood
		r["mood_timer"] = 0.0 if (mood == "dead" or mood == "idle") else dur

func sync_from_core(core: GameCore, draft_use_swap: bool) -> void:
	_human_is_merchant = core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0"
	_human_is_buyer = core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0"
	_human_is_sniper = core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0"
	_human_is_roulette = core.phase == "ROULETTE" and core.roulette_target_id == "p0"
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

	for p in core.players:
		if chip_stacks.has(p["id"]):
			chip_stacks[p["id"]].set_amount(int(p["chips"]))
		if nameplates_3d.has(p["id"]):
			var tag: Label3D = nameplates_3d[p["id"]]
			if not p["alive"]:
				tag.text = "%s · 出局" % p["name"]
				tag.modulate = Color(0.62, 0.52, 0.48, 0.80)
			else:
				var odds := GameCore.get_odds_text(p)
				var prefix := "◆ " if p["id"] == core.merchant_id else ""
				tag.text = "%s%s   $%d   %s" % [prefix, p["name"], int(p["chips"]), odds]
				if p["id"] == snipe_highlight_id:
					tag.modulate = Color(1.0, 0.36, 0.32)
				elif p["id"] == _active_actor_id:
					tag.modulate = Color(1.0, 0.90, 0.52)
				else:
					tag.modulate = Color(0.95, 0.90, 0.80)
		if not p["alive"] and char_rigs.has(p["id"]):
			char_rigs[p["id"]]["mood"] = "dead"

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
					st.text = "✔  结清 $%d" % int(o["amount"])
					st.modulate = Color(0.55, 0.96, 0.66)
				else:
					st.text = "✕  欠租 · 扣扳机"
					st.modulate = Color(1.0, 0.34, 0.28)

	_sync_table_cards(core, draft_use_swap)

	mystery_box.set_item(core.box.get("actual_item", "GOLD"))
	landlord_rent_mode = (core.phase == "RENT_COLLECTION")

	var m_seat := int(core.get_player(core.merchant_id).get("seat", 0))
	var m_layout: Dictionary = SEATS[m_seat]

	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(m_layout["box"], m_layout["rot_y"] + PI)
			mystery_box.set_lid_mode("peek" if _human_is_merchant else "closed")
			set_mood(core.merchant_id, "peek", 3.5)
			_focus_heads(m_layout["pos"])

		"BUYER_DECISION":
			_detach_revolver_to_world()
			revolver.visible = false
			var b_seat := int(core.get_player(core.current_buyer_id).get("seat", 0))
			var b_layout: Dictionary = SEATS[b_seat]
			var human_knows: bool = _human_is_buyer and core.box.get("known_by", []).has("p0")
			mystery_box.slide_to(b_layout["box"], b_layout["rot_y"] + PI)
			mystery_box.set_lid_mode("peek" if human_knows else "closed")
			_focus_heads(b_layout["pos"])

		"BOX_REVEAL":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.02), 0.0)
			mystery_box.set_lid_mode("open")
			_focus_heads(Vector3(0.0, TABLE_Y + 0.2, 0.0))

		"SNIPE_TARGET":
			_detach_revolver_to_world()
			mystery_box.slide_to(Vector3(-0.42, TABLE_Y, -0.18), 0.45)
			mystery_box.set_lid_mode("closed")
			revolver.visible = true
			revolver.position = Vector3(0.0, TABLE_Y + 0.12, 0.20)
			revolver.scale = Vector3(1.15, 1.15, 1.15)

		"ROULETTE":
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.04), 0.0)
			mystery_box.set_lid_mode("closed")
			var tid := core.roulette_target_id
			var t_seat := int(core.get_player(tid).get("seat", 0))
			var t_layout: Dictionary = SEATS[t_seat]
			revolver.visible = true
			if t_seat == 0:
				_attach_revolver_to_fp()
				_focus_heads(cam_base_pos)
			else:
				_attach_revolver_to_hand(tid)
				set_mood(tid, "roulette", 8.0)
				_focus_heads(t_layout["pos"])

		"RENT_COLLECTION":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, 0.0), 0.0)
			mystery_box.set_lid_mode("closed")
			_focus_heads(Vector3(0.55, 1.85, -3.0))

		"GAME_OVER":
			_detach_revolver_to_world()
			revolver.visible = false

func _sync_table_cards(core: GameCore, draft_use_swap: bool) -> void:
	for ch in cards_root.get_children():
		ch.queue_free()
	table_cards.clear()

	var human := core.get_player("p0")
	if human.is_empty() or not human["alive"]:
		return
	var cards: Array = human["cheat_cards"]
	var already_peeked: bool = core.box.get("known_by", []).has("p0")

	for i in range(cards.size()):
		var ctype: String = cards[i]
		var node := Props3D.TableCardNode.new()
		node.setup(ctype, i)
		var x_off := 0.34 + float(i) * 0.21
		var z_off := 0.86 - float(i) * 0.06
		node.base_pos = Vector3(x_off, TABLE_Y + 0.010, z_off)
		node.position = node.base_pos
		node.rotation.y = -0.22 - float(i) * 0.14
		node.usable = (
			(ctype == "PEEK" and _human_is_buyer and not already_peeked)
			or (ctype == "SWAP" and (_human_is_merchant or _human_is_buyer))
		)
		node.armed = (ctype == "SWAP" and _human_is_merchant and draft_use_swap)
		cards_root.add_child(node)
		table_cards.append(node)

func _focus_heads(world_pos: Vector3) -> void:
	var target := Vector3(world_pos.x, maxf(1.22, world_pos.y), world_pos.z)
	for r in char_rigs.values():
		r["look_target"] = target

func trigger_slam() -> void:
	screen_shake = 0.045

func trigger_spin() -> void:
	revolver.spin()

func trigger_click() -> void:
	revolver.trigger_click()
	screen_shake = 0.032

func trigger_bang() -> void:
	revolver.trigger_bang()
	screen_shake = 0.16

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_title_mode:
			# Pure buttery-smooth Liar's Bar FPS head-turn!
			look_yaw = clampf(look_yaw - mm.relative.x * 0.0024, -1.22, 1.22)
			look_pitch = clampf(look_pitch - mm.relative.y * 0.0020, -0.68, 0.42)
		elif is_title_mode:
			var vp := get_viewport().get_visible_rect().size
			if vp.x > 1.0 and vp.y > 1.0:
				var nx := (mm.position.x / vp.x) * 2.0 - 1.0
				var ny := (mm.position.y / vp.y) * 2.0 - 1.0
				look_yaw = -nx * 0.12
				look_pitch = -0.14 - ny * 0.07

func _process(dt: float) -> void:
	elapsed += dt

	# Gentle natural chandelier sway & warm candle flicker
	lamp_pivot.rotation.z = sin(elapsed * 0.85) * 0.020
	lamp_pivot.rotation.x = cos(elapsed * 0.65) * 0.012
	var base_lamp := 2.4 if snipe_highlight_id != "" else 4.4
	main_lamp_light.light_energy = lerpf(main_lamp_light.light_energy, base_lamp + sin(elapsed * 4.8) * 0.08, dt * 4.0)

	# SNIPE_TARGET: Physically aim the 3D Revolver on the table + Crimson Overhead Spotlight directly at the chosen opponent!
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
				revolver.rotation.x = lerpf(revolver.rotation.x, -0.10, 1.0 - exp(-dt * 8.0))
	else:
		snipe_spotlight.visible = false

	var target_yaw := (sin(elapsed * 0.20) * 0.10 + look_yaw) if is_title_mode else look_yaw
	var target_pitch := look_pitch
	var cam_smooth := 1.0 - exp(-dt * 11.0)
	current_yaw = lerpf(current_yaw, target_yaw, cam_smooth)
	current_pitch = lerpf(current_pitch, target_pitch, cam_smooth)

	var breath_y := sin(elapsed * 1.45) * 0.008
	var desired_pos := cam_base_pos + Vector3(0.0, breath_y, 0.0)
	if screen_shake > 0.002:
		desired_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * screen_shake
		screen_shake *= exp(-dt * 10.0)

	current_cam_pos = current_cam_pos.lerp(desired_pos, cam_smooth)
	camera.position = current_cam_pos
	camera.rotation = Vector3(current_pitch, current_yaw, 0.0)

	# Smooth dramatic FOV tighten during Roulette or Rent Night (never jerks yaw/pitch!)
	var target_fov := 45.0 if _any_roulette else (48.0 if landlord_rent_mode else 54.0)
	current_fov = lerpf(current_fov, target_fov, 1.0 - exp(-dt * 3.5))
	camera.fov = current_fov

	# First-person Roulette gun-to-temple animation (slow deliberate raise + subtle tension tremor)
	if _revolver_in_fp:
		fp_raise_t = minf(1.0, fp_raise_t + dt * 1.35)
		var ease_t := 1.0 - pow(1.0 - fp_raise_t, 3.0)
		var tremor := Vector3(sin(elapsed * 9.5), cos(elapsed * 11.2), 0.0) * 0.0018 * ease_t
		var low_pos := Vector3(0.36, -0.40, -0.48)
		var aim_pos := Vector3(0.25, -0.11, -0.46) + tremor
		var low_rot := Vector3(0.35, -0.55, 0.25)
		var aim_rot := Vector3(0.14, -2.42, 0.08) + Vector3(0.0, 0.0, sin(elapsed * 8.5) * 0.008 * ease_t)
		fp_roulette_pivot.position = low_pos.lerp(aim_pos, ease_t)
		fp_roulette_pivot.rotation = low_rot.lerp(aim_rot, ease_t)

	# Minimalist opponent nameplate visibility: hidden at rest, shown ONLY on active actor, Snipe target, or TAB!
	var show_all_tags := Input.is_key_pressed(KEY_TAB)
	for pid in nameplates_3d.keys():
		var tag: Label3D = nameplates_3d[pid]
		tag.visible = (not is_title_mode) and (show_all_tags or pid == _active_actor_id or pid == snipe_highlight_id)

	mystery_box.tick(dt, elapsed)
	revolver.tick(dt)
	for tc in table_cards:
		tc.tick(dt)

	# Landlord Owl smooth 180-degree skeletal swivel on Rent Night
	var owl_target := PI if landlord_rent_mode else 0.0
	landlord_swivel = lerpf(landlord_swivel, owl_target, 1.0 - exp(-dt * 2.8))
	var owl_tilt := sin(elapsed * 1.8) * 0.05 if landlord_rent_mode else 0.0
	_set_bone_euler(landlord_skel, landlord_bones, "Spine", Vector3(0.0, landlord_swivel * 0.14, 0.0))
	_set_bone_euler(landlord_skel, landlord_bones, "Neck", Vector3(0.0, landlord_swivel * 0.34, 0.0))
	_set_bone_euler(landlord_skel, landlord_bones, "Head", Vector3(0.05 if landlord_rent_mode else 0.0, landlord_swivel * 0.52, owl_tilt))
	landlord_light.light_energy = lerpf(landlord_light.light_energy, 2.8 if landlord_rent_mode else 0.42, dt * 3.0)

	for pid in char_rigs.keys():
		_tick_character(pid, char_rigs[pid], dt)

func _tick_character(pid: String, r: Dictionary, dt: float) -> void:
	if float(r["speech_timer"]) > 0.0:
		r["speech_timer"] = float(r["speech_timer"]) - dt
		if float(r["speech_timer"]) <= 0.0:
			r["speech"].visible = false

	var skel: Skeleton3D = r["skel"]
	var bones: Dictionary = r["bones"]
	var rim: OmniLight3D = r["rim"]
	var root: Node3D = r["root"]

	if r["mood"] == "dead":
		# Controlled slump forward onto edge of tabletop (clamped cleanly clear of ashtray!)
		r["dead_t"] = minf(1.0, float(r["dead_t"]) + dt * 1.8)
		var t: float = 1.0 - pow(1.0 - float(r["dead_t"]), 2.0)
		_set_bone_euler(skel, bones, "Spine", Vector3(lerpf(0.0, 0.56, t), 0.0, lerpf(0.0, 0.14, t)))
		_set_bone_euler(skel, bones, "Neck", Vector3(lerpf(0.0, 0.24, t), 0.0, 0.0))
		_set_bone_euler(skel, bones, "Head", Vector3(lerpf(0.0, 0.30, t), 0.0, lerpf(0.0, -0.22, t)))
		_set_bone_euler(skel, bones, "UpperArm_R", Vector3.ZERO)
		_set_bone_euler(skel, bones, "Forearm_R", Vector3.ZERO)
		rim.light_energy = lerpf(1.75, 0.18, t)
		return

	if float(r["mood_timer"]) > 0.0:
		r["mood_timer"] = float(r["mood_timer"]) - dt
		if float(r["mood_timer"]) <= 0.0:
			r["mood"] = "idle"

	var off: float = float(r["phase_off"])
	var breath := sin(elapsed * 1.55 + off) * 0.015
	var sway := cos(elapsed * 0.95 + off) * 0.012

	var target_spine_x := breath
	var target_stretch := 1.0
	var target_arm_raise := 0.0
	var target_arm_slam := 0.0

	match r["mood"]:
		"peek":
			target_spine_x = 0.14
			target_stretch = 1.28 if r["cid"] == "clucky" else 1.08
		"slam":
			target_spine_x = 0.12
			target_arm_slam = 1.0
		"roulette":
			target_spine_x = -0.04
			target_arm_raise = 1.0
			target_stretch = 1.14 if r["cid"] == "clucky" else 1.02

	var sm := 1.0 - exp(-dt * 4.2)
	r["cur_spine_x"] = lerpf(float(r["cur_spine_x"]), target_spine_x, sm)
	r["cur_neck_stretch"] = lerpf(float(r["cur_neck_stretch"]), target_stretch, sm)
	r["cur_arm_raise"] = lerpf(float(r["cur_arm_raise"]), target_arm_raise, 1.0 - exp(-dt * 3.6))
	r["cur_arm_slam"] = lerpf(float(r["cur_arm_slam"]), target_arm_slam, 1.0 - exp(-dt * 6.5))

	# Calm, natural independent Neck + Head tracking (no bobblehead snapping!)
	var local_t := root.to_local(r["look_target"])
	var dyaw := clampf(atan2(local_t.x, local_t.z), -0.78, 0.78)
	var dpitch := clampf(-atan2(local_t.y - 1.42, Vector2(local_t.x, local_t.z).length() + 0.18), -0.24, 0.28)
	var head_sm := 1.0 - exp(-dt * 3.4)
	r["cur_yaw"] = lerpf(float(r["cur_yaw"]), dyaw, head_sm)
	r["cur_pitch"] = lerpf(float(r["cur_pitch"]), dpitch, head_sm)

	var yaw: float = float(r["cur_yaw"])
	var pitch: float = float(r["cur_pitch"])
	var stretch: float = float(r["cur_neck_stretch"])
	var arm_raise: float = float(r["cur_arm_raise"])
	var arm_slam: float = float(r["cur_arm_slam"])

	# Highlight Snipe target dramatically while dimming other seats
	var base_rim := 0.58 if int(r["seat"]) != 2 else 0.42
	var target_rim := 2.8 if pid == snipe_highlight_id else (0.15 if snipe_highlight_id != "" else base_rim)
	rim.light_energy = lerpf(rim.light_energy, target_rim, dt * 5.0)

	_set_bone_euler(skel, bones, "Spine", Vector3(float(r["cur_spine_x"]), 0.0, sway))
	_set_bone_euler(skel, bones, "Neck", Vector3(pitch * 0.35, yaw * 0.38, 0.0), Vector3(1.0, stretch, 1.0))
	_set_bone_euler(skel, bones, "Head", Vector3(pitch * 0.65, yaw * 0.62, 0.0))

	# Right Arm: exact 2-bone analytical IK holding the 6-shot Revolver's ROSEWOOD GRIP cleanly in palm!
	if arm_raise > 0.01 and bones.has("Head"):
		var head_gpos: Vector3 = bones["Head"]["grest_pos"]
		var gentle_tremor := Vector3(sin(elapsed * 9.0 + off), cos(elapsed * 10.5 + off), 0.0) * 0.004 * arm_raise
		var temple_wrist := Vector3(-0.34, head_gpos.y + 0.06, 0.16) + gentle_tremor
		_solve_right_arm_ik(skel, bones, temple_wrist, arm_raise)
		# Curl Hand_R inward cleanly around the revolver grip (no flat open palm slapping the barrel!)
		_set_bone_euler(skel, bones, "Hand_R", Vector3(0.65 * arm_raise, 0.25 * arm_raise, 0.85 * arm_raise))

		# Aim revolver_hand_pivot (origin = grip inside palm!) so barrel points squarely at THIS character's temple!
		if _revolver_attached_pid == pid and revolver.visible:
			var temple_world := root.to_global(Vector3(-0.04, head_gpos.y + 0.16, 0.08))
			var pivot_world := revolver_hand_pivot.global_position
			var aim_dir := (temple_world - pivot_world).normalized()
			if aim_dir.length_squared() > 0.01:
				var up_ref := Vector3.UP
				var right_v := up_ref.cross(aim_dir).normalized()
				var true_up := aim_dir.cross(right_v).normalized()
				revolver_hand_pivot.global_basis = Basis(right_v, true_up, aim_dir)
	elif arm_slam > 0.01 and bones.has("Hand_R"):
		var rest_wr: Vector3 = bones["Hand_R"]["grest_pos"]
		var slam_wr := rest_wr + Vector3(0.0, -0.025 + sin(arm_slam * PI) * 0.09, 0.03)
		_solve_right_arm_ik(skel, bones, slam_wr, arm_slam)
		_set_bone_euler(skel, bones, "Hand_R", Vector3.ZERO)
	else:
		_set_bone_euler(skel, bones, "UpperArm_R", Vector3.ZERO)
		_set_bone_euler(skel, bones, "Forearm_R", Vector3.ZERO)
		_set_bone_euler(skel, bones, "Hand_R", Vector3.ZERO)

	# Calm resting Left Arm
	_set_bone_euler(skel, bones, "UpperArm_L", Vector3(sin(elapsed * 1.2 + off) * 0.018, 0.0, 0.0), Vector3.ONE, true)
	_set_bone_euler(skel, bones, "Forearm_L", Vector3.ZERO)
