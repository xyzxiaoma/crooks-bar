class_name TavernWorld
extends Node3D

## Native Godot 4 Forward+ Vulkan Speakeasy World:
## - Real Volumetric Fog, SSAO, ACES Filmic Tonemap, Glow
## - First-person smooth mouse-look camera + 3D Raycast click interaction
## - Zero-clipping table zones (Mystery Box & Revolver NEVER overlap!)
## - Seated lower torsos on all 5 GLB character busts (ZERO floating cutoffs!)
## - Diegetic 3D Brass Table Placards & 3D Physical Cheat Cards on tabletop

signal interact_clicked(kind: String, meta: Dictionary)

const TABLE_Y := 0.90

# Dedicated non-overlapping anchors around the 1.24m intimate pub table
const SEATS := [
	{
		"seat": 0,
		"pos": Vector3(0.0, 0.0, 1.56),
		"rot_y": PI,
		"box": Vector3(0.0, TABLE_Y, 0.54),
		"revolver": Vector3(0.0, TABLE_Y + 0.16, 0.82),
		"chips": Vector3(-0.56, TABLE_Y + 0.008, 0.72),
		"glass": Vector3(0.62, TABLE_Y + 0.008, 0.68),
		"placard": Vector3(0.0, TABLE_Y, 1.04),
	},
	{
		"seat": 1,
		"pos": Vector3(-1.44, 0.0, -0.22),
		"rot_y": PI * 0.42,
		"box": Vector3(-0.58, TABLE_Y, -0.06),
		"revolver": Vector3(-0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(-0.78, TABLE_Y + 0.008, -0.52),
		"glass": Vector3(-0.82, TABLE_Y + 0.008, 0.42),
		"placard": Vector3(-0.98, TABLE_Y + 0.006, -0.18),
	},
	{
		"seat": 2,
		"pos": Vector3(0.0, 0.0, -1.52),
		"rot_y": 0.0,
		"box": Vector3(0.0, TABLE_Y, -0.58),
		"revolver": Vector3(0.0, TABLE_Y + 0.24, -0.88),
		"chips": Vector3(0.54, TABLE_Y + 0.008, -0.78),
		"glass": Vector3(-0.58, TABLE_Y + 0.008, -0.76),
		"placard": Vector3(0.0, TABLE_Y + 0.006, -1.00),
	},
	{
		"seat": 3,
		"pos": Vector3(1.44, 0.0, -0.22),
		"rot_y": -PI * 0.42,
		"box": Vector3(0.58, TABLE_Y, -0.06),
		"revolver": Vector3(0.88, TABLE_Y + 0.24, -0.14),
		"chips": Vector3(0.78, TABLE_Y + 0.008, 0.46),
		"glass": Vector3(0.80, TABLE_Y + 0.008, -0.52),
		"placard": Vector3(0.98, TABLE_Y + 0.006, -0.18),
	},
]

var camera := Camera3D.new()
var lamp_pivot := Node3D.new()
var main_lamp_light := SpotLight3D.new()
var mystery_box := Props3D.MysteryBoxNode.new()
var revolver := Props3D.RevolverNode.new()
var landlord_root := Node3D.new()
var landlord_holder := Node3D.new()
var landlord_light := OmniLight3D.new()
var landlord_rent_mode := false

var wood_tex: Texture2D
var wood_mat: StandardMaterial3D
var players_root := Node3D.new()
var cards_root := Node3D.new()

var char_rigs: Dictionary = {}       # player_id -> Dictionary
var chip_stacks: Dictionary = {}     # player_id -> ChipStackNode
var nameplates_3d: Dictionary = {}   # player_id -> Label3D (clean floating diegetic serif text, ZERO clunky boxes!)
var table_cards: Array = []          # Array[TableCardNode]

var elapsed := 0.0
var screen_shake := 0.0
var is_title_mode := true

# First-person smooth mouse-look state (Liar's Bar style!)
var mouse_norm := Vector2.ZERO       # -1..1 across screen
var cam_base_pos := Vector3(0.0, 1.68, 1.88)
var cam_focus_bias := Vector2.ZERO   # subtle yaw/pitch bias toward active actor
var current_cam_pos := Vector3(0.0, 1.68, 1.88)
var current_yaw := 0.0
var current_pitch := -0.16

# Raycast hover prompt exposed to Main HUD
var hovered_prompt: String = ""
var hovered_meta: Dictionary = {}
var _current_phase := "TITLE"
var _human_is_merchant := false
var _human_is_buyer := false
var _human_is_sniper := false
var _human_is_roulette := false

func _ready() -> void:
	wood_tex = ProceduralTextures.make_wood_texture()
	wood_mat = Props3D._make_std_mat(Color(0.62, 0.39, 0.24), 0.62, 0.08, wood_tex)

	_build_environment()
	_build_tavern_room()
	_build_camera()

	add_child(players_root)
	add_child(cards_root)

	mystery_box.setup(wood_tex)
	mystery_box.position = Vector3(0.0, TABLE_Y, 0.0)
	mystery_box.target_pos = Vector3(0.0, TABLE_Y, 0.0)
	add_child(mystery_box)

	revolver.setup()
	revolver.visible = false
	add_child(revolver)

	_build_landlord_owl()

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.035, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.30, 0.19)
	env.ambient_light_energy = 0.48
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.ssao_enabled = true
	env.ssao_radius = 0.55
	env.ssao_intensity = 1.65
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.35
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.026
	env.volumetric_fog_albedo = Color(0.95, 0.72, 0.44)
	env.volumetric_fog_emission = Color(0.04, 0.025, 0.015)
	world_env.environment = env
	add_child(world_env)

func _build_camera() -> void:
	camera.fov = 54.0
	camera.near = 0.08
	camera.far = 30.0
	camera.position = current_cam_pos
	camera.current = true
	add_child(camera)

func _build_tavern_room() -> void:
	var felt_tex := ProceduralTextures.make_felt_texture()
	var brick_tex := ProceduralTextures.make_brick_texture()

	var floor_mat := Props3D._make_std_mat(Color(0.26, 0.16, 0.10), 0.78, 0.05, wood_tex)
	floor_mat.uv1_scale = Vector3(6, 6, 1)
	var wall_mat := Props3D._make_std_mat(Color(0.55, 0.34, 0.26), 0.86, 0.02, brick_tex)
	wall_mat.uv1_scale = Vector3(4, 2.5, 1)
	var felt_mat := Props3D._make_std_mat(Color(1.0, 1.0, 1.0), 0.90, 0.02, felt_tex)
	var brass_mat := Props3D._make_std_mat(Color(0.80, 0.60, 0.24), 0.32, 0.86)
	var iron_mat := Props3D._make_std_mat(Color(0.14, 0.12, 0.12), 0.45, 0.82)

	# Floor
	var floor_m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	floor_m.mesh = plane
	floor_m.material_override = floor_mat
	add_child(floor_m)

	# Compact Intimate Pub Card Table (1.24m radius)
	Props3D._add_cyl(self, 0.26, 0.54, TABLE_Y, Vector3(0, TABLE_Y * 0.5, 0), wood_mat, 18)
	Props3D._add_cyl(self, 1.26, 1.20, 0.11, Vector3(0, TABLE_Y - 0.055, 0), wood_mat, 48)
	Props3D._add_torus(self, 1.21, 1.265, Vector3(0, TABLE_Y + 0.002, 0), brass_mat)
	Props3D._add_cyl(self, 1.13, 1.13, 0.014, Vector3(0, TABLE_Y, 0), felt_mat, 48)

	# Whiskey tumblers at seats + ashtray safely out of Mystery Box path
	for s in SEATS:
		var wg := Props3D.build_whiskey_glass()
		wg.position = s["glass"]
		add_child(wg)
	var ashtray := Props3D.build_ashtray()
	ashtray.position = Vector3(-0.46, TABLE_Y + 0.008, 0.40)
	add_child(ashtray)

	# Warm smoky dust & rising cigar smoke GPUParticles3D
	_build_particles()

	# Enclosed Cozy Brick & Wood-Paneled Pub Walls
	var back_wall := Props3D._add_box(self, Vector3(11.0, 5.5, 0.12), Vector3(0, 2.75, -3.75), wall_mat)
	back_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Props3D._add_box(self, Vector3(0.12, 5.5, 9.0), Vector3(-4.4, 2.75, -0.3), wall_mat)
	Props3D._add_box(self, Vector3(0.12, 5.5, 9.0), Vector3(4.4, 2.75, -0.3), wall_mat)
	# Wooden wainscoting along back wall
	Props3D._add_box(self, Vector3(10.8, 1.25, 0.16), Vector3(0, 0.62, -3.68), wood_mat)

	# Back Bar Counter
	Props3D._add_box(self, Vector3(5.6, 1.02, 0.62), Vector3(0, 0.51, -2.72), wood_mat)
	Props3D._add_box(self, Vector3(5.76, 0.055, 0.72), Vector3(0, 1.03, -2.72), brass_mat)

	# Liquor Shelves & Real Sculpted Wall Sconces
	var bottle_colors := [Color(0.55, 0.25, 0.06), Color(0.12, 0.36, 0.18), Color(0.45, 0.09, 0.12), Color(0.62, 0.40, 0.09)]
	for side in [-1.0, 1.0]:
		Props3D._add_box(self, Vector3(1.85, 0.055, 0.32), Vector3(side * 1.72, 1.54, -3.54), wood_mat)
		for b in range(5):
			var bx: float = side * (1.02 + b * 0.35)
			var col: Color = bottle_colors[(b + (2 if side > 0 else 0)) % bottle_colors.size()]
			var bmat := Props3D._make_std_mat(col, 0.18, 0.15, null, col, 0.12)
			var grp := Node3D.new()
			grp.position = Vector3(bx, 1.57, -3.52)
			Props3D._add_cyl(grp, 0.048, 0.052, 0.21, Vector3(0, 0.105, 0), bmat, 12)
			Props3D._add_sphere(grp, 0.048, Vector3(0, 0.21, 0), bmat)
			Props3D._add_cyl(grp, 0.016, 0.020, 0.10, Vector3(0, 0.28, 0), bmat, 10)
			Props3D._add_cyl(grp, 0.018, 0.018, 0.024, Vector3(0, 0.335, 0), brass_mat, 10)
			add_child(grp)

		# Sculpted Vintage Brass Wall Sconce (bracket + fluted frosted amber lantern dome)
		var sc := Node3D.new()
		sc.position = Vector3(side * 2.48, 2.32, -3.66)
		Props3D._add_cyl(sc, 0.075, 0.085, 0.035, Vector3.ZERO, brass_mat, 14).rotation.x = PI * 0.5
		Props3D._add_box(sc, Vector3(0.035, 0.035, 0.18), Vector3(0, -0.02, 0.09), brass_mat)
		Props3D._add_cyl(sc, 0.09, 0.06, 0.18, Vector3(0, 0.07, 0.16), Props3D._make_std_mat(Color(1.0, 0.86, 0.56), 0.3, 0.0, null, Color(1.0, 0.72, 0.30), 2.8), 14)
		Props3D._add_cyl(sc, 0.11, 0.08, 0.04, Vector3(0, 0.17, 0.16), iron_mat, 14)
		var sl := OmniLight3D.new()
		sl.position = Vector3(0, 0.08, 0.32)
		sl.light_color = Color(1.0, 0.68, 0.32)
		sl.light_energy = 1.65
		sl.omni_range = 5.5
		sc.add_child(sl)
		add_child(sc)

	# Glowing Transparent-Blended CROOK'S BAR Neon Sign (Black-Knockout Shader — ZERO TV box border!)
	var neon_tex := load("res://assets/branding/logo-neon-tavern.jpg") as Texture2D
	if neon_tex != null:
		var sign_mesh := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.65, 1.49)
		sign_mesh.mesh = quad
		sign_mesh.position = Vector3(0.0, 2.58, -3.65)
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;
uniform sampler2D neon_tex : source_color;
void fragment() {
	vec3 col = texture(neon_tex, UV).rgb;
	float lum = max(col.r, max(col.g, col.b));
	float mask = smoothstep(0.09, 0.28, lum);
	ALBEDO = col * 1.45 * mask;
	ALPHA = mask;
}
"""
		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.set_shader_parameter("neon_tex", neon_tex)
		sign_mesh.material_override = smat
		add_child(sign_mesh)

		var sign_glow := OmniLight3D.new()
		sign_glow.position = Vector3(0.0, 2.55, -3.05)
		sign_glow.light_color = Color(1.0, 0.52, 0.20)
		sign_glow.light_energy = 1.9
		sign_glow.omni_range = 5.2
		add_child(sign_glow)

	# Swinging Overhead Antique Edison Pendant Lamp (casts real volumetric cone + soft shadows!)
	lamp_pivot.position = Vector3(0.0, 3.85, -0.05)
	add_child(lamp_pivot)
	Props3D._add_cyl(lamp_pivot, 0.012, 0.012, 1.35, Vector3(0, -0.68, 0), iron_mat, 8)
	Props3D._add_cyl(lamp_pivot, 0.12, 0.34, 0.22, Vector3(0, -1.42, 0), Props3D._make_std_mat(Color(0.10, 0.16, 0.12), 0.35, 0.72), 24)
	Props3D._add_torus(lamp_pivot, 0.32, 0.345, Vector3(0, -1.53, 0), brass_mat)
	Props3D._add_sphere(lamp_pivot, 0.068, Vector3(0, -1.50, 0), Props3D._make_std_mat(Color(1.0, 0.94, 0.76), 0.1, 0.0, null, Color(1.0, 0.85, 0.48), 5.5))

	main_lamp_light.position = Vector3(0, -1.58, 0)
	main_lamp_light.rotation_degrees = Vector3(-90, 0, 0)
	main_lamp_light.light_color = Color(1.0, 0.78, 0.48)
	main_lamp_light.light_energy = 4.0
	main_lamp_light.light_volumetric_fog_energy = 1.8
	main_lamp_light.spot_range = 6.5
	main_lamp_light.spot_angle = 52.0
	main_lamp_light.spot_angle_attenuation = 0.85
	main_lamp_light.shadow_enabled = true
	lamp_pivot.add_child(main_lamp_light)

func _build_particles() -> void:
	# Soft drifting golden tavern dust motes
	var dust := GPUParticles3D.new()
	dust.position = Vector3(0.0, 1.75, -0.3)
	dust.amount = 48
	dust.lifetime = 8.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.8, 0.9, 1.8)
	pm.gravity = Vector3(0.0, 0.015, 0.0)
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.04
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	dust.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.024, 0.024)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.85, 0.52, 0.45))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = false
	quad.material = mat
	dust.draw_pass_1 = quad
	add_child(dust)

	# Delicate rising cigar smoke above ashtray (small & wispy, never blocking faces!)
	var smoke := GPUParticles3D.new()
	smoke.position = Vector3(-0.48, TABLE_Y + 0.06, 0.43)
	smoke.amount = 10
	smoke.lifetime = 2.8
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0, 1, 0)
	spm.spread = 10.0
	spm.gravity = Vector3(0.015, 0.04, 0.0)
	spm.initial_velocity_min = 0.06
	spm.initial_velocity_max = 0.11
	spm.scale_min = 0.45
	spm.scale_max = 1.05
	smoke.process_material = spm

	var squad := QuadMesh.new()
	squad.size = Vector2(0.11, 0.11)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(0.84, 0.78, 0.72, 0.12))
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	squad.material = smat
	smoke.draw_pass_1 = squad
	add_child(smoke)

func _build_landlord_owl() -> void:
	landlord_root.position = Vector3(0.58, 1.04, -3.02)
	add_child(landlord_root)
	landlord_root.add_child(landlord_holder)

	var scene := load("res://assets/models/landlord-owl.glb") as PackedScene
	if scene != null:
		var inst := scene.instantiate()
		_normalize_glb_bust(inst, 1.06, Color(0.11, 0.24, 0.16))
		landlord_holder.add_child(inst)
	landlord_holder.rotation.y = PI * 0.82

	landlord_light.position = Vector3(0, 1.25, 0.75)
	landlord_light.light_color = Color(1.0, 0.76, 0.35)
	landlord_light.light_energy = 0.9
	landlord_light.omni_range = 3.2
	landlord_root.add_child(landlord_light)

func _normalize_glb_bust(inst: Node3D, target_height: float, suit_color: Color) -> void:
	# Compute bounding box across all MeshInstances in GLB
	var aabb := AABB()
	var first := true
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var ma := mi.get_aabb()
			if first:
				aabb = ma
				first = false
			else:
				aabb = aabb.merge(ma)
		for ch in n.get_children():
			stack.append(ch)

	if not first and aabb.size.y > 0.001:
		var s := target_height / aabb.size.y
		inst.scale = Vector3(s, s, s)
		var center := aabb.get_center() * s
		inst.position = Vector3(-center.x, -aabb.position.y * s, -center.z)

	# Add a tailored seated lower-torso extension beneath the bust so it NEVER hovers or cuts off!
	var lower_mat := Props3D._make_std_mat(suit_color, 0.85, 0.04)
	var waist := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.29
	cyl.height = 0.56
	cyl.radial_segments = 16
	waist.mesh = cyl
	waist.position = Vector3(0.0, -0.22, -0.02)
	waist.material_override = lower_mat
	var wrap := Node3D.new()
	wrap.add_child(waist)
	# Attach under parent when caller adds inst
	inst.set_meta("lower_torso", wrap)

func setup_players(players: Array) -> void:
	for ch in players_root.get_children():
		ch.queue_free()
	char_rigs.clear()
	chip_stacks.clear()
	nameplates_3d.clear()

	var crest_tex := load("res://assets/branding/logo-crest-badge.jpg") as Texture2D
	var game_font := UiAssets.get_game_font()

	for p in players:
		var seat_i: int = p["seat"]
		var layout: Dictionary = SEATS[seat_i]
		var cid: String = p["character_id"]
		var prof: Dictionary = GameCore.CHARACTERS[cid]

		# Chip stack
		var cs := Props3D.ChipStackNode.new()
		cs.setup(crest_tex)
		cs.position = layout["chips"]
		cs.set_amount(int(p["chips"]))
		players_root.add_child(cs)
		chip_stacks[p["id"]] = cs

		if seat_i == 0:
			continue

		# Opponent rig + saloon chair + diegetic 3D brass table placard!
		var root := Node3D.new()
		root.position = layout["pos"]
		root.rotation.y = layout["rot_y"]
		players_root.add_child(root)

		# Saloon chair behind character
		var leather := Props3D._make_std_mat(Color(0.24, 0.09, 0.07), 0.65, 0.05)
		for sx in [-0.28, 0.28]:
			Props3D._add_cyl(root, 0.028, 0.032, 1.38, Vector3(sx, 0.70, -0.34), wood_mat, 10)
		Props3D._add_box(root, Vector3(0.66, 0.11, 0.065), Vector3(0, 1.37, -0.34), wood_mat)
		Props3D._add_box(root, Vector3(0.52, 0.56, 0.075), Vector3(0, 1.02, -0.32), leather)

		var anim_pivot := Node3D.new()
		anim_pivot.position = Vector3(0, 0.74, 0.06)
		root.add_child(anim_pivot)

		var model_holder := Node3D.new()
		anim_pivot.add_child(model_holder)

		var scene := load(prof["model"]) as PackedScene
		var th := 1.02 if cid == "clucky" else 0.96
		if scene != null:
			var inst := scene.instantiate()
			_normalize_glb_bust(inst, th, prof["suit_color"])
			if inst.has_meta("lower_torso"):
				model_holder.add_child(inst.get_meta("lower_torso"))
			model_holder.add_child(inst)

		# Warm character key/rim light so sculpt pops cleanly
		var rim := OmniLight3D.new()
		rim.position = Vector3(0, 1.72, 0.68)
		rim.light_color = Color(1.0, 0.78, 0.50)
		rim.light_energy = 1.25
		rim.omni_range = 2.4
		root.add_child(rim)

		# Clickable Area3D for direct 3D Snipe Target selection!
		var click_area := Area3D.new()
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.34
		cap.height = 1.05
		col.shape = cap
		col.position = Vector3(0, 1.24, 0.06)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "OPPONENT")
		click_area.set_meta("player_id", p["id"])
		root.add_child(click_area)

		# 3D Floating Speech Caption right above the character's head!
		var speech_lbl := Label3D.new()
		speech_lbl.font = game_font
		speech_lbl.position = Vector3(0, 1.88, 0.08)
		speech_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		speech_lbl.pixel_size = 0.0020
		speech_lbl.font_size = 26
		speech_lbl.modulate = Color(0.99, 0.93, 0.78)
		speech_lbl.outline_modulate = Color(0.05, 0.025, 0.015, 0.96)
		speech_lbl.outline_size = 12
		speech_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		speech_lbl.width = 420.0
		speech_lbl.visible = false
		root.add_child(speech_lbl)

		# Clean floating diegetic serif nameplate cleanly above opponent's crown (ZERO overlap with neon sign!)
		var tag_lbl := Label3D.new()
		tag_lbl.font = game_font
		var tag_y := 1.80 if seat_i == 2 else 1.88
		tag_lbl.position = Vector3(0, tag_y, 0.10)
		tag_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_lbl.pixel_size = 0.0017
		tag_lbl.font_size = 24
		tag_lbl.modulate = Color(0.96, 0.85, 0.56)
		tag_lbl.outline_modulate = Color(0.04, 0.02, 0.01, 0.96)
		tag_lbl.outline_size = 11
		tag_lbl.visible = not is_title_mode
		root.add_child(tag_lbl)
		nameplates_3d[p["id"]] = tag_lbl

		char_rigs[p["id"]] = {
			"seat": seat_i,
			"cid": cid,
			"root": root,
			"pivot": anim_pivot,
			"holder": model_holder,
			"rim": rim,
			"speech": speech_lbl,
			"speech_timer": 0.0,
			"mood": "idle",
			"mood_timer": 0.0,
			"dead_t": 0.0,
			"look_target": Vector3(0, 1.15, 0),
			"phase_off": randf() * TAU,
		}

func show_speech(actor_id: String, text: String) -> void:
	if char_rigs.has(actor_id):
		var r: Dictionary = char_rigs[actor_id]
		var lbl: Label3D = r["speech"]
		lbl.text = "“%s”" % text
		lbl.visible = true
		r["speech_timer"] = 3.8

func set_mood(player_id: String, mood: String, dur := 2.0) -> void:
	if char_rigs.has(player_id):
		var r: Dictionary = char_rigs[player_id]
		if r["mood"] == "dead":
			return
		r["mood"] = mood
		r["mood_timer"] = 0.0 if (mood == "dead" or mood == "idle") else dur

func sync_from_core(core: GameCore, draft_use_swap: bool) -> void:
	_current_phase = core.phase
	_human_is_merchant = core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0"
	_human_is_buyer = core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0"
	_human_is_sniper = core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0"
	_human_is_roulette = core.phase == "ROULETTE" and core.roulette_target_id == "p0"

	for p in core.players:
		if chip_stacks.has(p["id"]):
			chip_stacks[p["id"]].set_amount(int(p["chips"]))
		if nameplates_3d.has(p["id"]):
			var tag: Label3D = nameplates_3d[p["id"]]
			tag.visible = not is_title_mode
			var acting: bool = (
				(core.phase == "MERCHANT_PEEK_AND_PRICE" and p["id"] == core.merchant_id)
				or (core.phase == "BUYER_DECISION" and p["id"] == core.current_buyer_id)
				or (core.phase == "ROULETTE" and p["id"] == core.roulette_target_id)
				or (core.phase == "SNIPE_TARGET" and p["id"] == core.snipe_shooter_id)
			)
			if not p["alive"]:
				tag.text = "%s · 出局" % p["name"]
				tag.modulate = Color(0.55, 0.45, 0.42, 0.7)
			else:
				var dots := ""
				for di in range(int(p["total_chambers"])):
					dots += "○" if di < int(p["shots_fired"]) else "●"
				var prefix := "◆ 掌柜 " if p["id"] == core.merchant_id else ""
				tag.text = "%s%s\n$%d   %s" % [prefix, p["name"], int(p["chips"]), dots]
				tag.modulate = Color(1.0, 0.88, 0.46) if acting else Color(0.94, 0.86, 0.72, 0.92)
		if not p["alive"] and char_rigs.has(p["id"]):
			char_rigs[p["id"]]["mood"] = "dead"

	# Rebuild physical 3D cheat cards lying on the table right in front of human seat!
	_sync_table_cards(core, draft_use_swap)

	mystery_box.set_item(core.box.get("actual_item", "GOLD"))
	landlord_rent_mode = (core.phase == "RENT_COLLECTION")

	var m_seat := int(core.get_player(core.merchant_id).get("seat", 0))
	var m_layout: Dictionary = SEATS[m_seat]

	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			revolver.visible = false
			mystery_box.slide_to(m_layout["box"], m_layout["rot_y"])
			mystery_box.set_lid_mode("peek" if _human_is_merchant else "closed")
			set_mood(core.merchant_id, "peek", 3.0)
			_focus_heads(m_layout["pos"])
			cam_focus_bias = Vector2(0.0, -0.14) if _human_is_merchant else _bias_toward(m_layout["pos"])

		"BUYER_DECISION":
			revolver.visible = false
			var b_seat := int(core.get_player(core.current_buyer_id).get("seat", 0))
			var b_layout: Dictionary = SEATS[b_seat]
			var human_knows: bool = _human_is_buyer and core.box.get("known_by", []).has("p0")
			mystery_box.slide_to(b_layout["box"], b_layout["rot_y"])
			mystery_box.set_lid_mode("peek" if human_knows else "closed")
			_focus_heads(b_layout["pos"])
			cam_focus_bias = Vector2(0.0, -0.10) if _human_is_buyer else _bias_toward(b_layout["pos"])

		"BOX_REVEAL":
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.02), 0.0)
			mystery_box.set_lid_mode("open")
			_focus_heads(Vector3(0.0, TABLE_Y + 0.2, 0.0))
			cam_focus_bias = Vector2(0.0, -0.22)

		"SNIPE_TARGET":
			# Park mystery box neatly aside at center-back so revolver stands completely clear!
			mystery_box.slide_to(Vector3(-0.36, TABLE_Y, -0.26), 0.4)
			mystery_box.set_lid_mode("closed")
			revolver.visible = true
			revolver.position = Vector3(0.18, TABLE_Y + 0.14, 0.28)
			revolver.rotation = Vector3(0, PI, 0)
			cam_focus_bias = Vector2(0.0, -0.06)

		"ROULETTE":
			# CRITICAL FIX: Move Mystery Box to center pad so Revolver NEVER clips into the Box!
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.04), 0.0)
			mystery_box.set_lid_mode("closed")
			var t_seat := int(core.get_player(core.roulette_target_id).get("seat", 0))
			var t_layout: Dictionary = SEATS[t_seat]
			revolver.visible = true
			revolver.position = t_layout["revolver"]
			revolver.rotation = Vector3(0, t_layout["rot_y"] + PI, 0)
			set_mood(core.roulette_target_id, "shiver", 4.0)
			_focus_heads(t_layout["pos"])
			cam_focus_bias = Vector2(0.0, -0.18) if t_seat == 0 else _bias_toward(t_layout["pos"])

		"RENT_COLLECTION":
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, 0.0), 0.0)
			mystery_box.set_lid_mode("closed")
			_focus_heads(Vector3(0.55, 1.85, -3.0))
			cam_focus_bias = Vector2(-0.14, 0.10)

		"GAME_OVER":
			revolver.visible = false
			cam_focus_bias = Vector2(0.0, -0.04)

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
		# Place neatly to human's right front on the felt (completely clear of box & chips!)
		var x_off := 0.34 + float(i) * 0.21
		var z_off := 0.86 - float(i) * 0.06
		node.base_pos = Vector3(x_off, TABLE_Y + 0.012, z_off)
		node.position = node.base_pos
		node.rotation.y = -0.22 - float(i) * 0.14
		node.usable = (
			(ctype == "PEEK" and _human_is_buyer and not already_peeked)
			or (ctype == "SWAP" and (_human_is_merchant or _human_is_buyer))
		)
		node.armed = (ctype == "SWAP" and _human_is_merchant and draft_use_swap)
		cards_root.add_child(node)
		table_cards.append(node)

func _bias_toward(world_pos: Vector3) -> Vector2:
	var dir := (world_pos + Vector3(0, 1.35, 0) - cam_base_pos).normalized()
	var yaw := clampf(atan2(-dir.x, -dir.z) * 0.42, -0.35, 0.35)
	return Vector2(yaw, -0.08)

func _focus_heads(world_pos: Vector3) -> void:
	var target := Vector3(world_pos.x, maxf(1.18, world_pos.y), world_pos.z)
	for r in char_rigs.values():
		r["look_target"] = target

func trigger_slam() -> void:
	screen_shake = 0.06

func trigger_spin() -> void:
	revolver.spin()

func trigger_click() -> void:
	revolver.trigger_click()
	screen_shake = 0.045

func trigger_bang() -> void:
	revolver.trigger_bang()
	screen_shake = 0.22

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp := get_viewport().get_visible_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			var m: Vector2 = (event as InputEventMouseMotion).position
			mouse_norm = Vector2((m.x / vp.x) * 2.0 - 1.0, (m.y / vp.y) * 2.0 - 1.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not is_title_mode:
			if not hovered_meta.is_empty():
				emit_signal("interact_clicked", str(hovered_meta.get("kind", "")), hovered_meta)

func _update_raycast_hover() -> void:
	mystery_box.hovered = false
	revolver.hovered = false
	for tc in table_cards:
		tc.hovered = false
	hovered_prompt = ""
	hovered_meta = {}

	if is_title_mode:
		return

	var mp := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mp)
	var dir := camera.project_ray_normal(mp)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 10.0)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var area: Object = hit.get("collider")
	if not (area is Area3D):
		return
	var kind: String = str(area.get_meta("interact_kind", ""))

	if kind == "BOX":
		if _human_is_merchant:
			mystery_box.hovered = true
			hovered_prompt = "[左键] 拍桌定价并推给下家"
			hovered_meta = {"kind": "BOX"}
		elif _human_is_buyer:
			mystery_box.hovered = true
			hovered_prompt = "[左键] 买下黑匣子开盒！"
			hovered_meta = {"kind": "BOX"}
	elif kind == "REVOLVER" and _human_is_roulette:
		revolver.hovered = true
		hovered_prompt = "[左键] 扣动扳机！"
		hovered_meta = {"kind": "REVOLVER"}
	elif kind == "CARD":
		var ctype: String = str(area.get_meta("card_type", ""))
		for tc in table_cards:
			if tc.card_type == ctype and tc.usable:
				tc.hovered = true
				hovered_prompt = "[左键] 发动偷窥镜" if ctype == "PEEK" else "[左键] 发动掉包计（换炸弹）"
				hovered_meta = {"kind": "CARD", "card_type": ctype}
				break
	elif kind == "OPPONENT" and _human_is_sniper:
		var tid: String = str(area.get_meta("player_id", ""))
		hovered_prompt = "[左键] 借刀杀人：指定该对手立刻开枪！"
		hovered_meta = {"kind": "OPPONENT", "player_id": tid}

func _process(dt: float) -> void:
	elapsed += dt

	# Swinging overhead lamp + warm candle flicker
	lamp_pivot.rotation.z = sin(elapsed * 1.05) * 0.028
	lamp_pivot.rotation.x = cos(elapsed * 0.80) * 0.018
	main_lamp_light.light_energy = 4.0 + sin(elapsed * 12.0) * 0.16 + cos(elapsed * 25.0) * 0.10

	# First-person smooth mouse-look camera (Liar's Bar style!)
	var target_yaw: float
	var target_pitch: float
	if is_title_mode:
		target_yaw = sin(elapsed * 0.22) * 0.18 - mouse_norm.x * 0.14
		target_pitch = -0.14 - mouse_norm.y * 0.08
	else:
		# Free seated head look: ±42° horizontal, -32°..+22° vertical!
		target_yaw = clampf(cam_focus_bias.x - mouse_norm.x * 0.72, -0.82, 0.82)
		target_pitch = clampf(cam_focus_bias.y - mouse_norm.y * 0.44, -0.62, 0.36)

	var cam_smooth := 1.0 - exp(-dt * 6.5)
	current_yaw = lerpf(current_yaw, target_yaw, cam_smooth)
	current_pitch = lerpf(current_pitch, target_pitch, cam_smooth)

	var breath_y := sin(elapsed * 1.7) * 0.012
	var desired_pos := cam_base_pos + Vector3(0.0, breath_y, 0.0)
	if screen_shake > 0.003:
		desired_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * screen_shake
		screen_shake *= exp(-dt * 12.0)

	current_cam_pos = current_cam_pos.lerp(desired_pos, cam_smooth)
	camera.position = current_cam_pos
	camera.rotation = Vector3(current_pitch, current_yaw, 0.0)

	# Update 3D raycast hover
	_update_raycast_hover()

	# Update props & characters
	mystery_box.tick(dt, elapsed)
	revolver.tick(dt)
	for tc in table_cards:
		tc.tick(dt)

	# Landlord Owl 180° swivel on Rent Night!
	var owl_yaw := 0.0 if landlord_rent_mode else PI * 0.82
	landlord_holder.rotation.y = lerp_angle(landlord_holder.rotation.y, owl_yaw, 1.0 - exp(-dt * 4.5))
	landlord_holder.rotation.z = lerpf(landlord_holder.rotation.z, sin(elapsed * 2.5) * 0.07 if landlord_rent_mode else 0.02, dt * 5.0)
	landlord_light.light_energy = lerpf(landlord_light.light_energy, 3.8 if landlord_rent_mode else 0.9, dt * 4.0)

	for r in char_rigs.values():
		_tick_character(r, dt)

func _tick_character(r: Dictionary, dt: float) -> void:
	if float(r["speech_timer"]) > 0.0:
		r["speech_timer"] = float(r["speech_timer"]) - dt
		if float(r["speech_timer"]) <= 0.0:
			r["speech"].visible = false

	var pivot: Node3D = r["pivot"]
	var holder: Node3D = r["holder"]
	var rim: OmniLight3D = r["rim"]

	if r["mood"] == "dead":
		r["dead_t"] = minf(1.0, float(r["dead_t"]) + dt * 2.5)
		var t: float = float(r["dead_t"])
		pivot.rotation.x = lerpf(0.0, 1.05, t)
		pivot.rotation.z = lerpf(0.0, 0.22, t)
		pivot.position.y = lerpf(0.74, 0.44, t)
		rim.light_energy = lerpf(1.25, 0.15, t)
		return

	if float(r["mood_timer"]) > 0.0:
		r["mood_timer"] = float(r["mood_timer"]) - dt
		if float(r["mood_timer"]) <= 0.0:
			r["mood"] = "idle"

	var off: float = float(r["phase_off"])
	var breath := sin(elapsed * 2.1 + off) * 0.016
	var sway := cos(elapsed * 1.3 + off) * 0.022
	var lean_x := 0.02
	var roll_z := sway
	var pos_y := 0.74 + breath
	var stretch := 1.0

	match r["mood"]:
		"peek":
			lean_x = 0.22
			stretch = 1.22 if r["cid"] == "clucky" else 1.09
		"slam":
			lean_x = 0.20
			pos_y = 0.68
			stretch = 0.94
		"shiver":
			lean_x = -0.05
			roll_z = sin(elapsed * 44.0) * 0.07
			stretch = 1.12 if r["cid"] == "clucky" else 1.02

	var sm := 1.0 - exp(-dt * 8.0)
	pivot.rotation.x = lerpf(pivot.rotation.x, lean_x, sm)
	pivot.rotation.z = lerpf(pivot.rotation.z, roll_z, sm)
	pivot.position.y = lerpf(pivot.position.y, pos_y, sm)
	var cur_sy := lerpf(holder.scale.y, stretch, sm)
	holder.scale = Vector3(1.0 / sqrt(cur_sy), cur_sy, 1.0 / sqrt(cur_sy))

	var root: Node3D = r["root"]
	var local_t := root.to_local(r["look_target"])
	var dyaw := clampf(atan2(local_t.x, local_t.z), -0.66, 0.66)
	pivot.rotation.y = lerpf(pivot.rotation.y, dyaw, 1.0 - exp(-dt * 5.0))
