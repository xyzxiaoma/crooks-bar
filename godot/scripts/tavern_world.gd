class_name TavernWorld
extends Node3D

## Native Godot 4 Forward+ Vulkan Speakeasy World powered by:
## - 11 Blender-sculpted PBR .glb tavern furniture & props
## - 5 Blender-rigged skeletal .glb characters with seated lower torsos & articulated arms
## - True Skeleton3D bone animations: independent Neck/Head tracking, Clucky's neck-bone stretch,
##   right-arm table slam, BoneAttachment3D Revolver held to temple during Roulette,
##   and Landlord Owl's creepy 180-degree neck-bone swivel!
## - First-person smooth mouse-look camera + 3D Raycast click interaction

signal interact_clicked(kind: String, meta: Dictionary)

const TABLE_Y := 0.90

# Dedicated non-overlapping anchors around the 1.26m Blender-sculpted pub table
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
var mystery_box := Props3D.MysteryBoxNode.new()
var revolver := Props3D.RevolverNode.new()
var revolver_world_holder := Node3D.new()

var landlord_root := Node3D.new()
var landlord_skel: Skeleton3D = null
var landlord_bones: Dictionary = {}
var landlord_light := OmniLight3D.new()
var landlord_rent_mode := false
var landlord_swivel := PI * 0.84

var wood_tex: Texture2D
var wood_mat: StandardMaterial3D
var players_root := Node3D.new()
var cards_root := Node3D.new()

var char_rigs: Dictionary = {}       # player_id -> Dictionary (with Skeleton3D & BoneAttachment3D)
var chip_stacks: Dictionary = {}     # player_id -> ChipStackNode
var nameplates_3d: Dictionary = {}   # player_id -> Label3D
var table_cards: Array = []          # Array[TableCardNode]

var elapsed := 0.0
var screen_shake := 0.0
var is_title_mode := true

# First-person smooth mouse-look state (Liar's Bar style!)
var mouse_norm := Vector2.ZERO
var cam_base_pos := Vector3(0.0, 1.68, 1.90)
var cam_focus_bias := Vector2.ZERO
var current_cam_pos := Vector3(0.0, 1.68, 1.90)
var current_yaw := 0.0
var current_pitch := -0.16

var hovered_prompt: String = ""
var hovered_meta: Dictionary = {}
var hovered_opponent_id: String = ""
var _active_actor_id: String = ""
var _human_is_merchant := false
var _human_is_buyer := false
var _human_is_sniper := false
var _human_is_roulette := false
var _any_roulette := false
var _revolver_attached_pid := ""
var _revolver_in_fp := false
var current_fov := 54.0

func _ready() -> void:
	wood_tex = ProceduralTextures.make_wood_texture()
	wood_mat = Props3D._make_std_mat(Color(0.56, 0.34, 0.20), 0.62, 0.08, wood_tex)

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

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.020, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.27, 0.16)
	env.ambient_light_energy = 0.24
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.ssao_enabled = true
	env.ssao_radius = 0.60
	env.ssao_intensity = 1.90
	env.glow_enabled = true
	env.glow_intensity = 0.34
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.45
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.95, 0.70, 0.42)
	env.volumetric_fog_emission = Color(0.025, 0.015, 0.008)
	world_env.environment = env
	add_child(world_env)

func _build_camera() -> void:
	camera.fov = 54.0
	camera.near = 0.05
	camera.far = 30.0
	camera.position = current_cam_pos
	camera.current = true
	add_child(camera)

	# First-person Roulette rig mounted on camera: lifts right hand + revolver straight up to player's temple!
	fp_roulette_pivot.visible = false
	camera.add_child(fp_roulette_pivot)
	fp_roulette_pivot.add_child(fp_arm_holder)
	fp_roulette_pivot.add_child(fp_revolver_mount)

	if ResourceLoader.exists("res://assets/models/rigged/fp_revolver_arm.glb"):
		var fp_arm := Props3D._instantiate_glb("res://assets/models/rigged/fp_revolver_arm.glb")
		# Match RevolverNode's internal 0.76x glb scale so gloved fingers & index trigger finger align to the millimeter!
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
	var floor_mat := Props3D._make_std_mat(Color(0.20, 0.12, 0.075), 0.76, 0.05, wood_tex)
	floor_mat.uv1_scale = Vector3(6, 6, 1)

	# Dark plank hardwood floor
	var floor_m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	floor_m.mesh = plane
	floor_m.material_override = floor_mat
	add_child(floor_m)

	# Blender-Sculpted Mahogany Round Speakeasy Card Table (exact Y=0.900 felt surface!)
	var table_glb := Props3D._instantiate_glb("res://assets/models/props/tavern_table.glb")
	add_child(table_glb)

	# Blender Whiskey Tumblers at seats + Blender Brass Ashtray cleanly clear of Mystery Box path
	for s in SEATS:
		var wg := Props3D.build_whiskey_glass()
		wg.position = s["glass"]
		add_child(wg)
	var ashtray := Props3D.build_ashtray()
	ashtray.position = Vector3(-0.48, TABLE_Y + 0.002, 0.42)
	add_child(ashtray)

	_build_particles()

	# --- BLENDER 3D SPEAKEASY ARCHITECTURE (Wainscoted Brick Walls, Coffered Ceiling, Victorian Back Bar) ---
	# Back wall: 3 seamless 3.0m architectural bays
	for bx in [-3.0, 0.0, 3.0]:
		var wb := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		wb.position = Vector3(bx, 0.0, -3.75)
		add_child(wb)

	# Left & Right walls: 3 seamless bays each
	for bz in [-2.25, 0.75, 3.75]:
		var wl := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		wl.position = Vector3(-4.40, 0.0, bz)
		wl.rotation.y = PI * 0.5
		add_child(wl)

		var wr := Props3D._instantiate_glb("res://assets/models/env/tavern_wall_bay.glb")
		wr.position = Vector3(4.40, 0.0, bz)
		wr.rotation.y = -PI * 0.5
		add_child(wr)

	# Coffered oak ceiling rafters + iron strap brackets + octagonal chandelier medallion
	var ceiling := Props3D._instantiate_glb("res://assets/models/env/ceiling_beams.glb")
	ceiling.position = Vector3(0.0, 3.92, 0.0)
	add_child(ceiling)

	# Hero Victorian Mahogany Back-Bar Counter, Arched Smoked Mirror, Cash Register & Glassware
	var back_bar := Props3D._instantiate_glb("res://assets/models/env/back_bar_cabinet.glb")
	back_bar.position = Vector3(0.0, 0.0, -2.72)
	add_child(back_bar)

	# Framed Chiaroscuro Speakeasy Oil Paintings on Left & Right Walls
	var art_l := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	art_l.position = Vector3(-4.26, 2.24, -1.25)
	art_l.rotation.y = PI * 0.5
	add_child(art_l)

	var art_r := Props3D._instantiate_glb("res://assets/models/env/wall_frame_art.glb")
	art_r.position = Vector3(4.26, 2.24, -1.25)
	art_r.rotation.y = -PI * 0.5
	add_child(art_r)

	# Stacked Iron-Hooped Bourbon Barrels & Brass Spittoons in Rear Corners
	var barrels_l := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	barrels_l.position = Vector3(-3.55, 0.0, -2.95)
	barrels_l.rotation.y = 0.55
	add_child(barrels_l)

	var barrels_r := Props3D._instantiate_glb("res://assets/models/env/oak_barrels.glb")
	barrels_r.position = Vector3(3.55, 0.0, -2.95)
	barrels_r.rotation.y = -0.55
	add_child(barrels_r)

	# Stock both lower (Y=1.565) & upper (Y=2.045) Back-Bar Shelves with Vintage Bottles + Wall Sconces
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

		# Warm shelf accent glow illuminating bottles, cash register & hanging wineglasses
		var shelf_glow := OmniLight3D.new()
		shelf_glow.position = Vector3(side * 1.75, 1.80, -3.05)
		shelf_glow.light_color = Color(1.0, 0.70, 0.34)
		shelf_glow.light_energy = 0.95
		shelf_glow.omni_range = 3.2
		add_child(shelf_glow)

		# Blender-Sculpted Vintage Wall Sconce
		var sc := Props3D._instantiate_glb("res://assets/models/props/wall_sconce.glb")
		sc.position = Vector3(side * 2.48, 2.52, -3.64)
		add_child(sc)
		var sl := OmniLight3D.new()
		sl.position = Vector3(side * 2.48, 2.58, -3.28)
		sl.light_color = Color(1.0, 0.68, 0.32)
		sl.light_energy = 1.65
		sl.omni_range = 5.6
		add_child(sl)

	# Transparent-Blended CROOK'S BAR Neon Sign (Black-Knockout Shader, cleanly proud of 3D brick!)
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

	# Blender-Sculpted Swinging Antique Emerald & Brass Edison Pendant Lamp!
	lamp_pivot.position = Vector3(0.0, 3.88, -0.05)
	add_child(lamp_pivot)
	var lamp_glb := Props3D._instantiate_glb("res://assets/models/props/pendant_lamp.glb")
	lamp_pivot.add_child(lamp_glb)

	main_lamp_light.position = Vector3(0, -1.56, 0)
	main_lamp_light.rotation_degrees = Vector3(-90, 0, 0)
	main_lamp_light.light_color = Color(1.0, 0.78, 0.48)
	main_lamp_light.light_energy = 4.2
	main_lamp_light.light_volumetric_fog_energy = 1.8
	main_lamp_light.spot_range = 6.5
	main_lamp_light.spot_angle = 52.0
	main_lamp_light.spot_angle_attenuation = 0.85
	main_lamp_light.shadow_enabled = true
	lamp_pivot.add_child(main_lamp_light)

func _build_particles() -> void:
	var dust := GPUParticles3D.new()
	dust.position = Vector3(0.0, 1.75, -0.3)
	dust.amount = 42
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
	quad.size = Vector2(0.022, 0.022)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.85, 0.52, 0.42))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	dust.draw_pass_1 = quad
	add_child(dust)

	var smoke := GPUParticles3D.new()
	smoke.position = Vector3(-0.50, TABLE_Y + 0.05, 0.45)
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
	squad.size = Vector2(0.10, 0.10)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(0.84, 0.78, 0.72, 0.12))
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
			out[bname] = {
				"idx": idx,
				"rest_rot": skel.get_bone_rest(idx).basis.get_rotation_quaternion(),
				"rest_pos": skel.get_bone_rest(idx).origin,
				"rest_scale": skel.get_bone_rest(idx).basis.get_scale(),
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
					# Render Hunyuan3D organic busts double-sided (automatically flipping back-face normals)
					# and clamp metallicFactor=1.0 to matte fur/fabric so faces glow warmly with zero dark blotches!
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
		var base_s: Vector3 = info["rest_scale"]
		skel.set_bone_pose_scale(idx, base_s * scale_mult)
	else:
		skel.set_bone_pose_scale(idx, info["rest_scale"])

func _build_landlord_owl() -> void:
	# Rigged Landlord Owl stands behind bar counter facing the liquor shelves (rot_y = PI),
	# then swivels Spine+Neck+Head 180 degrees to stare dead-on at the table on Rent Night!
	landlord_root.position = Vector3(0.58, 0.14, -3.12)
	landlord_root.rotation.y = PI
	add_child(landlord_root)

	var inst := Props3D._instantiate_glb("res://assets/models/rigged/landlord-owl.glb")
	_fix_character_materials(inst)
	landlord_root.add_child(inst)
	landlord_skel = _find_skeleton(inst)
	landlord_bones = _cache_bones(landlord_skel)
	landlord_swivel = 0.0

	# Key light positioned on table side (-Z in landlord_root's flipped local frame)
	landlord_light.position = Vector3(0, 1.85, -0.85)
	landlord_light.light_color = Color(1.0, 0.78, 0.40)
	landlord_light.light_energy = 1.35
	landlord_light.omni_range = 3.6
	landlord_root.add_child(landlord_light)

func setup_players(players: Array) -> void:
	# Detach revolver back to world holder before freeing previous character rigs
	_detach_revolver_to_world()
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

		var root := Node3D.new()
		root.position = layout["pos"]
		root.rotation.y = layout["rot_y"]
		players_root.add_child(root)

		# Blender-Sculpted Vintage Tufted-Leather Saloon Chair!
		var chair := Props3D._instantiate_glb("res://assets/models/props/saloon_chair.glb")
		chair.position = Vector3(0, 0, -0.04)
		root.add_child(chair)

		# Blender-Rigged Full Seated Character with 10-bone Armature!
		var char_inst := Props3D._instantiate_glb(prof["model"])
		_fix_character_materials(char_inst)
		root.add_child(char_inst)
		var skel := _find_skeleton(char_inst)
		var bones := _cache_bones(skel)

		# BoneAttachment3D mounted directly on Hand_R so the character physically HOLDS the Revolver!
		var hand_attach: BoneAttachment3D = null
		if skel != null and bones.has("Hand_R"):
			hand_attach = BoneAttachment3D.new()
			hand_attach.bone_name = "Hand_R"
			skel.add_child(hand_attach)

		# Dedicated warm character face/rim key light
		var rim := OmniLight3D.new()
		rim.position = Vector3(0, 1.72, 0.72)
		rim.light_color = Color(1.0, 0.80, 0.54)
		rim.light_energy = 1.85 if seat_i != 2 else 1.45
		rim.omni_range = 2.6
		root.add_child(rim)

		# Clickable Area3D for direct 3D Snipe Target selection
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

		# 3D Floating Speech Caption cleanly ABOVE the nameplate (zero overlap!)
		var speech_lbl := Label3D.new()
		speech_lbl.font = game_font
		speech_lbl.position = Vector3(0, 2.08 if seat_i != 2 else 2.04, 0.08)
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

		# Clean floating diegetic serif nameplate (HIDDEN at rest; revealed ONLY when active, hovered, or sniping!)
		var tag_lbl := Label3D.new()
		tag_lbl.font = game_font
		var tag_y := 1.72 if seat_i == 2 else 1.70
		tag_lbl.position = Vector3(0, tag_y, 0.22)
		tag_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_lbl.pixel_size = 0.0015
		tag_lbl.font_size = 22
		tag_lbl.modulate = Color(0.96, 0.86, 0.60, 0.92)
		tag_lbl.outline_modulate = Color(0.03, 0.015, 0.01, 0.94)
		tag_lbl.outline_size = 9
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
	revolver_world_holder.remove_child(revolver)
	attach.add_child(revolver)
	# Orient revolver grip cleanly in character's raised Hand_R with muzzle pressed toward temple!
	revolver.position = Vector3(0.03, 0.03, 0.02)
	revolver.rotation = Vector3(0.28, PI * 0.46, 0.06)
	revolver.scale = Vector3(0.84, 0.84, 0.84)
	_revolver_attached_pid = pid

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
				tag.modulate = Color(0.55, 0.46, 0.42, 0.72)
			else:
				var odds := GameCore.get_odds_text(p)
				var prefix := "◆ " if p["id"] == core.merchant_id else ""
				tag.text = "%s%s  $%d  %s" % [prefix, p["name"], int(p["chips"]), odds]
				tag.modulate = Color(1.0, 0.90, 0.54) if p["id"] == _active_actor_id else Color(0.92, 0.86, 0.74, 0.90)
		if not p["alive"] and char_rigs.has(p["id"]):
			char_rigs[p["id"]]["mood"] = "dead"

	_sync_table_cards(core, draft_use_swap)

	mystery_box.set_item(core.box.get("actual_item", "GOLD"))
	landlord_rent_mode = (core.phase == "RENT_COLLECTION")

	var m_seat := int(core.get_player(core.merchant_id).get("seat", 0))
	var m_layout: Dictionary = SEATS[m_seat]

	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			_detach_revolver_to_world()
			revolver.visible = false
			# Front brass clasp (+Z) faces the active player so hinged LidPivot opens AWAY from them!
			mystery_box.slide_to(m_layout["box"], m_layout["rot_y"] + PI)
			mystery_box.set_lid_mode("peek" if _human_is_merchant else "closed")
			set_mood(core.merchant_id, "peek", 3.0)
			_focus_heads(m_layout["pos"])
			cam_focus_bias = Vector2(0.0, -0.14) if _human_is_merchant else _bias_toward(m_layout["pos"])

		"BUYER_DECISION":
			_detach_revolver_to_world()
			revolver.visible = false
			var b_seat := int(core.get_player(core.current_buyer_id).get("seat", 0))
			var b_layout: Dictionary = SEATS[b_seat]
			var human_knows: bool = _human_is_buyer and core.box.get("known_by", []).has("p0")
			mystery_box.slide_to(b_layout["box"], b_layout["rot_y"] + PI)
			mystery_box.set_lid_mode("peek" if human_knows else "closed")
			_focus_heads(b_layout["pos"])
			cam_focus_bias = Vector2(0.0, -0.10) if _human_is_buyer else _bias_toward(b_layout["pos"])

		"BOX_REVEAL":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.02), 0.0)
			mystery_box.set_lid_mode("open")
			_focus_heads(Vector3(0.0, TABLE_Y + 0.2, 0.0))
			cam_focus_bias = Vector2(0.0, -0.22)

		"SNIPE_TARGET":
			_detach_revolver_to_world()
			mystery_box.slide_to(Vector3(-0.36, TABLE_Y, -0.26), 0.4)
			mystery_box.set_lid_mode("closed")
			revolver.visible = true
			revolver.position = Vector3(0.18, TABLE_Y + 0.14, 0.28)
			revolver.rotation = Vector3(0, PI, 0)
			cam_focus_bias = Vector2(0.0, -0.06)

		"ROULETTE":
			# Mystery Box parks cleanly at center pad so Revolver NEVER clips!
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, -0.04), 0.0)
			mystery_box.set_lid_mode("closed")
			var tid := core.roulette_target_id
			var t_seat := int(core.get_player(tid).get("seat", 0))
			var t_layout: Dictionary = SEATS[t_seat]
			revolver.visible = true
			if t_seat == 0:
				# Human holds Revolver in first-person right hand aimed squarely at own temple!
				_attach_revolver_to_fp()
				_focus_heads(cam_base_pos)
				cam_focus_bias = Vector2(0.0, -0.04)
			else:
				# Opponent raises right hand holding Revolver directly to their temple!
				_attach_revolver_to_hand(tid)
				set_mood(tid, "shiver", 4.5)
				_focus_heads(t_layout["pos"])
				cam_focus_bias = _bias_toward(t_layout["pos"])

		"RENT_COLLECTION":
			_detach_revolver_to_world()
			revolver.visible = false
			mystery_box.slide_to(Vector3(0.0, TABLE_Y, 0.0), 0.0)
			mystery_box.set_lid_mode("closed")
			_focus_heads(Vector3(0.55, 1.85, -3.0))
			cam_focus_bias = Vector2(-0.14, 0.10)

		"GAME_OVER":
			_detach_revolver_to_world()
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

func _bias_toward(world_pos: Vector3) -> Vector2:
	var dir := (world_pos + Vector3(0, 1.35, 0) - cam_base_pos).normalized()
	var yaw := clampf(atan2(-dir.x, -dir.z) * 0.42, -0.35, 0.35)
	return Vector2(yaw, -0.08)

func _focus_heads(world_pos: Vector3) -> void:
	var target := Vector3(world_pos.x, maxf(1.20, world_pos.y), world_pos.z)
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
	hovered_opponent_id = ""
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
			hovered_prompt = "拍桌开价"
			hovered_meta = {"kind": "BOX"}
		elif _human_is_buyer:
			mystery_box.hovered = true
			hovered_prompt = "买下开盒"
			hovered_meta = {"kind": "BOX"}
	elif kind == "REVOLVER" and _human_is_roulette:
		revolver.hovered = true
		hovered_prompt = "扣动扳机"
		hovered_meta = {"kind": "REVOLVER"}
	elif kind == "CARD":
		var ctype: String = str(area.get_meta("card_type", ""))
		for tc in table_cards:
			if tc.card_type == ctype and tc.usable:
				tc.hovered = true
				hovered_prompt = "偷窥镜" if ctype == "PEEK" else "掉包计"
				hovered_meta = {"kind": "CARD", "card_type": ctype}
				break
	elif kind == "OPPONENT":
		var tid: String = str(area.get_meta("player_id", ""))
		hovered_opponent_id = tid
		if _human_is_sniper:
			hovered_prompt = "指定开枪"
			hovered_meta = {"kind": "OPPONENT", "player_id": tid}

func _process(dt: float) -> void:
	elapsed += dt

	lamp_pivot.rotation.z = sin(elapsed * 1.05) * 0.028
	lamp_pivot.rotation.x = cos(elapsed * 0.80) * 0.018
	main_lamp_light.light_energy = 4.2 + sin(elapsed * 12.0) * 0.16 + cos(elapsed * 25.0) * 0.10

	var target_yaw: float
	var target_pitch: float
	if is_title_mode:
		target_yaw = sin(elapsed * 0.22) * 0.14 - mouse_norm.x * 0.14
		target_pitch = -0.14 - mouse_norm.y * 0.08
	else:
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

	# Dramatic FOV zoom during Roulette suspense or Landlord Owl Rent Night
	var target_fov := 43.0 if _any_roulette else (47.0 if landlord_rent_mode else 54.0)
	current_fov = lerpf(current_fov, target_fov, 1.0 - exp(-dt * 4.5))
	camera.fov = current_fov

	# First-person Roulette gun-to-temple animation (smoothly lifts from right side up to temple & trembles!)
	if _revolver_in_fp:
		fp_raise_t = minf(1.0, fp_raise_t + dt * 2.4)
		var ease_t := 1.0 - pow(1.0 - fp_raise_t, 3.0)
		var tremor := Vector3(sin(elapsed * 38.0), cos(elapsed * 44.0), 0.0) * 0.0028 * ease_t
		# Raised pose: clearly shows gloved hand + pinstripe cuff holding 6-shot revolver angled straight back toward player's right temple!
		var low_pos := Vector3(0.36, -0.40, -0.48)
		var aim_pos := Vector3(0.26, -0.11, -0.46) + tremor
		var low_rot := Vector3(0.35, -0.55, 0.25)
		var aim_rot := Vector3(0.14, -2.42, 0.08) + Vector3(0.0, 0.0, sin(elapsed * 32.0) * 0.018 * ease_t)
		fp_roulette_pivot.position = low_pos.lerp(aim_pos, ease_t)
		fp_roulette_pivot.rotation = low_rot.lerp(aim_rot, ease_t)

	_update_raycast_hover()

	# Minimalist opponent nameplate visibility: HIDDEN at rest, shown ONLY when needed!
	var show_all_tags := Input.is_key_pressed(KEY_ALT) or _human_is_sniper
	for pid in nameplates_3d.keys():
		var tag: Label3D = nameplates_3d[pid]
		tag.visible = (not is_title_mode) and (show_all_tags or pid == _active_actor_id or pid == hovered_opponent_id)
	mystery_box.tick(dt, elapsed)
	revolver.tick(dt)
	for tc in table_cards:
		tc.tick(dt)

	# Landlord Owl true 180-degree skeletal Spine+Neck+Head swivel on Rent Night (0 deg = facing bar shelves, PI = staring dead-on at table!)
	var owl_target := PI if landlord_rent_mode else 0.0
	landlord_swivel = lerpf(landlord_swivel, owl_target, 1.0 - exp(-dt * 4.5))
	var owl_tilt := sin(elapsed * 2.5) * 0.08 if landlord_rent_mode else 0.0
	_set_bone_euler(landlord_skel, landlord_bones, "Spine", Vector3(0.0, landlord_swivel * 0.14, 0.0))
	_set_bone_euler(landlord_skel, landlord_bones, "Neck", Vector3(0.0, landlord_swivel * 0.34, 0.0))
	_set_bone_euler(landlord_skel, landlord_bones, "Head", Vector3(0.06 if landlord_rent_mode else 0.0, landlord_swivel * 0.52, owl_tilt))
	landlord_light.light_energy = lerpf(landlord_light.light_energy, 3.8 if landlord_rent_mode else 1.35, dt * 4.0)

	for r in char_rigs.values():
		_tick_character(r, dt)

func _tick_character(r: Dictionary, dt: float) -> void:
	if float(r["speech_timer"]) > 0.0:
		r["speech_timer"] = float(r["speech_timer"]) - dt
		if float(r["speech_timer"]) <= 0.0:
			r["speech"].visible = false

	var skel: Skeleton3D = r["skel"]
	var bones: Dictionary = r["bones"]
	var rim: OmniLight3D = r["rim"]
	var root: Node3D = r["root"]

	if r["mood"] == "dead":
		r["dead_t"] = minf(1.0, float(r["dead_t"]) + dt * 2.4)
		var t: float = float(r["dead_t"])
		_set_bone_euler(skel, bones, "Spine", Vector3(lerpf(0.0, 0.92, t), 0.0, lerpf(0.0, 0.22, t)))
		_set_bone_euler(skel, bones, "Neck", Vector3(lerpf(0.0, 0.28, t), 0.0, 0.0))
		_set_bone_euler(skel, bones, "Head", Vector3(lerpf(0.0, 0.35, t), 0.0, lerpf(0.0, -0.30, t)))
		_set_bone_euler(skel, bones, "UpperArm_R", Vector3(0.25 * t, 0.0, 0.2 * t))
		rim.light_energy = lerpf(1.25, 0.15, t)
		return

	if float(r["mood_timer"]) > 0.0:
		r["mood_timer"] = float(r["mood_timer"]) - dt
		if float(r["mood_timer"]) <= 0.0:
			r["mood"] = "idle"

	var off: float = float(r["phase_off"])
	var breath := sin(elapsed * 2.1 + off) * 0.025
	var sway := cos(elapsed * 1.25 + off) * 0.022

	var target_spine_x := breath
	var target_stretch := 1.0
	var target_arm_raise := 0.0
	var target_arm_slam := 0.0
	var shiver_z := 0.0

	match r["mood"]:
		"peek":
			target_spine_x = 0.20
			target_stretch = 1.42 if r["cid"] == "clucky" else 1.12
		"slam":
			target_spine_x = 0.16
			target_arm_slam = 1.0
		"shiver":
			target_spine_x = -0.05
			target_arm_raise = 1.0
			shiver_z = sin(elapsed * 42.0) * 0.08
			target_stretch = 1.18 if r["cid"] == "clucky" else 1.02

	var sm := 1.0 - exp(-dt * 8.0)
	r["cur_spine_x"] = lerpf(float(r["cur_spine_x"]), target_spine_x, sm)
	r["cur_neck_stretch"] = lerpf(float(r["cur_neck_stretch"]), target_stretch, sm)
	r["cur_arm_raise"] = lerpf(float(r["cur_arm_raise"]), target_arm_raise, sm)
	r["cur_arm_slam"] = lerpf(float(r["cur_arm_slam"]), target_arm_slam, 1.0 - exp(-dt * 12.0))

	# Independent Neck + Head tracking toward look_target (torso stays seated!)
	var local_t := root.to_local(r["look_target"])
	var dyaw := clampf(atan2(local_t.x, local_t.z), -0.82, 0.82)
	var dpitch := clampf(-atan2(local_t.y - 1.42, Vector2(local_t.x, local_t.z).length() + 0.15), -0.28, 0.34)
	r["cur_yaw"] = lerpf(float(r["cur_yaw"]), dyaw, 1.0 - exp(-dt * 6.0))
	r["cur_pitch"] = lerpf(float(r["cur_pitch"]), dpitch, 1.0 - exp(-dt * 6.0))

	var yaw: float = float(r["cur_yaw"])
	var pitch: float = float(r["cur_pitch"])
	var stretch: float = float(r["cur_neck_stretch"])
	var arm_raise: float = float(r["cur_arm_raise"])
	var arm_slam: float = float(r["cur_arm_slam"])

	_set_bone_euler(skel, bones, "Spine", Vector3(float(r["cur_spine_x"]), 0.0, sway + shiver_z * 0.45))
	_set_bone_euler(skel, bones, "Neck", Vector3(pitch * 0.35, yaw * 0.38, shiver_z * 0.5), Vector3(1.0, stretch, 1.0))
	_set_bone_euler(skel, bones, "Head", Vector3(pitch * 0.65, yaw * 0.62, shiver_z * 0.6))

	# Right arm: raises to temple holding the Revolver in ROULETTE (pressed close to temple!), or slams table when pricing!
	var r_upper_x := -0.44 * arm_raise + 0.28 * arm_slam
	var r_upper_z := -1.82 * arm_raise + shiver_z * 0.55 * arm_raise
	# Forearm_R bends UPWARD & INWARD so muzzle sits right next to character's temple!
	var r_fore_x := -0.78 * arm_raise - 0.35 * arm_slam
	var r_fore_y := 0.35 * arm_raise
	var r_fore_z := -1.60 * arm_raise
	_set_bone_euler(skel, bones, "UpperArm_R", Vector3(r_upper_x, 0.0, r_upper_z), Vector3.ONE, true)
	_set_bone_euler(skel, bones, "Forearm_R", Vector3(r_fore_x, r_fore_y, r_fore_z), Vector3.ONE, false)

	# Subtle idle fidget on Left arm resting on tabletop
	_set_bone_euler(skel, bones, "UpperArm_L", Vector3(sin(elapsed * 1.4 + off) * 0.03, 0.0, 0.0), Vector3.ONE, true)
	_set_bone_euler(skel, bones, "Forearm_L", Vector3(cos(elapsed * 1.4 + off) * 0.04, 0.0, 0.0), Vector3.ONE, false)
