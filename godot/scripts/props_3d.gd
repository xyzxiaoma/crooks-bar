class_name Props3D
extends RefCounted

## High-craft Blender-sculpted 3D props for Crook's Bar in Godot 4:
## Loads precision .glb models from res://assets/models/props/ with articulated
## LidPivot (MysteryBox), Cylinder & Hammer (Revolver), clickable Area3D colliders,
## dynamic ChipStacks, illustrated 3D Tarot Cheat Cards, Whiskey Glasses, Ashtray, and Bottles.

static func _make_std_mat(col: Color, rough := 0.5, metal := 0.0, tex: Texture2D = null, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if tex != null:
		m.albedo_texture = tex
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

static func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, seg := 18) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = rt
	mesh.bottom_radius = rb
	mesh.height = h
	mesh.radial_segments = seg
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_torus(parent: Node3D, inner_r: float, outer_r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_r
	mesh.outer_radius = outer_r
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _instantiate_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return Node3D.new()
	var sc := load(path) as PackedScene
	if sc != null:
		var inst := sc.instantiate()
		if inst is Node3D:
			return inst as Node3D
	return Node3D.new()

static func _find_named_node3d(root: Node, candidates: Array) -> Node3D:
	for raw_name in candidates:
		var found := root.find_child(str(raw_name), true, false)
		if found is Node3D:
			return found as Node3D
	# Case-insensitive / prefix fallback for Blender-exported variants (e.g. Cylinder_001)
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var cur: Node = queue.pop_front()
		var lname := cur.name.to_lower()
		if cur is Node3D:
			for raw_name in candidates:
				var target := str(raw_name).to_lower()
				if lname == target or lname.begins_with(target + "_") or lname.begins_with(target + "."):
					return cur as Node3D
		for ch in cur.get_children():
			queue.append(ch)
	return null

static func _compute_local_aabb(node: Node3D, root_inv: Transform3D) -> Dictionary:
	var result := {"valid": false, "aabb": AABB()}
	_accumulate_aabb(node, Transform3D.IDENTITY, root_inv, result)
	return result

static func _accumulate_aabb(node: Node, parent_xform: Transform3D, root_inv: Transform3D, result: Dictionary) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var local_box := mi.mesh.get_aabb()
			var rel_xform := root_inv * cur_xform
			var xf_box := rel_xform * local_box
			if not bool(result["valid"]):
				result["aabb"] = xf_box
				result["valid"] = true
			else:
				result["aabb"] = (result["aabb"] as AABB).merge(xf_box)
	for ch in node.get_children():
		_accumulate_aabb(ch, cur_xform, root_inv, result)

static func _local_pos_in_ancestor(node: Node3D, ancestor: Node3D) -> Vector3:
	return _local_xform_in_ancestor(node, ancestor).origin

static func _local_xform_in_ancestor(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

static func _collect_standard_materials(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					mi.set_surface_override_material(s, dup)
					out.append(dup)
	for ch in node.get_children():
		_collect_standard_materials(ch, out)

## ---------- BLENDER / TRIPO MYSTERY BOX (articulated LidPivot + Tripo Bomb/Gold + 4 glowing interior props) ----------
class MysteryBoxNode extends Node3D:
	var lid_pivot: Node3D = null
	var lid_base_rot_x := 0.0
	var inner_light := OmniLight3D.new()
	var _fx_light := OmniLight3D.new()
	var item_nodes: Dictionary = {}
	var spark_mesh: MeshInstance3D = null
	var spark_core_mesh: MeshInstance3D = null
	var bomb_spark_particles: GPUParticles3D = null
	var _bomb_burst_particles: GPUParticles3D = null
	var _gold_sparkle_particles: GPUParticles3D = null
	var bomb_fuse_light: OmniLight3D = null
	var gold_shimmer_mats: Array = []
	var gold_glint_light: OmniLight3D = null
	var robin_emerald_mats: Array = []
	var snipe_crimson_mats: Array = []
	var bomb_base_pos := Vector3.ZERO
	var click_area := Area3D.new()

	var target_pos := Vector3.ZERO
	var target_yaw := 0.0
	var target_lid_rad := 0.0
	var _lid_cur_rad := 0.0
	var _lid_vel_rad := 0.0
	var _lid_spring_pop := false
	var current_item := "GOLD"
	var reveal_pulse := 0.0
	var hovered := false

	var slide_start_pos := Vector3.ZERO
	var slide_start_yaw := 0.0
	var slide_progress := 1.0
	var slide_duration := 0.38
	var slide_yaw_swing := 0.0
	var slide_antic_frac := 0.17
	var slide_antic_dist := 0.015
	var slide_micro_hop := 0.003
	var slide_pitch_kick := 0.022
	var slide_settle_amp := 0.018
	var slide_travel_dir := Vector3.ZERO
	var settle_timer := 0.0

	var _peek_tilt_target := 0.0
	var _peek_tilt_cur := 0.0
	var _swap_shudder_timer := 0.0
	var _reveal_antic_timer := 0.0
	var _reveal_pop_pending := false
	var _reveal_pop_item := ""
	var _bomb_strobe_timer := 0.0
	var _box_tremor_timer := 0.0
	var _robin_gleam_timer := 0.0
	var _snipe_pulse_timer := 0.0
	var _fx_light_timer := 0.0
	var _fx_light_dur := 0.45
	var _fx_light_peak := 0.0
	var _fx_light_color := Color.WHITE
	var _fountain_coins: Array = []
	var _coin_mesh_cache: CylinderMesh = null
	var _coin_mat_cache: StandardMaterial3D = null
	var _reveal_tw: Tween = null

	func setup(_wood_tex: Texture2D = null) -> void:
		var glb := Props3D._instantiate_glb("res://assets/models/props/mystery_box.glb")
		add_child(glb)
		lid_pivot = Props3D._find_named_node3d(glb, ["LidPivot", "Lid_Pivot", "BoxLid", "Lid"])
		if lid_pivot != null:
			lid_base_rot_x = lid_pivot.rotation.x

		var brass := Props3D._make_std_mat(Color(0.84, 0.64, 0.25), 0.30, 0.88)

		# Clickable Area3D collider for direct mouse interaction
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.50, 0.28, 0.40)
		col.shape = shape
		col.position = Vector3(0, 0.14, 0)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "BOX")
		add_child(click_area)

		# Interior dramatic glow (strictly non-shadow to preserve GPU light budget)
		inner_light.position = Vector3(0, 0.20, 0)
		inner_light.omni_range = 1.9
		inner_light.light_energy = 0.0
		inner_light.shadow_enabled = false
		inner_light.light_volumetric_fog_energy = 0.0
		inner_light.visible = false
		add_child(inner_light)

		# Transient reveal / swap-shudder burst light (non-shadow)
		_fx_light.position = Vector3(0, 0.22, 0.02)
		_fx_light.omni_range = 1.8
		_fx_light.light_energy = 0.0
		_fx_light.shadow_enabled = false
		_fx_light.light_volumetric_fog_energy = 0.0
		_fx_light.visible = false
		add_child(_fx_light)

		# --- 4 Sculpted Interior Item Props tucked neatly inside velvet cavity ---
		var velvet_mat := Props3D._make_std_mat(Color(0.28, 0.04, 0.05), 0.92, 0.0)
		var brass_hi := Props3D._make_std_mat(Color(0.92, 0.74, 0.32), 0.22, 0.92)
		var gold_mat := Props3D._make_std_mat(Color(1.0, 0.84, 0.30), 0.16, 0.96, null, Color(0.95, 0.70, 0.14), 0.55)

		# 1. GOLD: Tripo/Blender gold_prop.glb with warm metallic shimmer (fallback to procedural bullion ingots)
		var gold_grp := Node3D.new()
		var gold_path := "res://assets/models/props/gold_prop.glb"
		if ResourceLoader.exists(gold_path):
			var gold_glb := Props3D._instantiate_glb(gold_path)
			gold_glb.position = Vector3(0.0, 0.046, 0.0)
			# Auto-fit safely inside hollow velvet cavity (y_floor=0.045m, lid seam=0.168m)
			var ga_info := Props3D._compute_local_aabb(gold_glb, gold_glb.transform.affine_inverse())
			if bool(ga_info["valid"]):
				var ga: AABB = ga_info["aabb"]
				var max_xz := maxf(ga.size.x, ga.size.z)
				if max_xz > 0.26 or ga.size.y > 0.125:
					var fit := minf(0.22 / maxf(0.001, max_xz), 0.118 / maxf(0.001, ga.size.y))
					gold_glb.scale = Vector3(fit, fit, fit)
				elif max_xz > 0.001 and max_xz < 0.08:
					var up := minf(0.16 / max_xz, 0.10 / maxf(0.001, ga.size.y))
					gold_glb.scale = Vector3(up, up, up)
				var base_y := ga.position.y * gold_glb.scale.y
				gold_glb.position.y = 0.046 - base_y
			gold_grp.add_child(gold_glb)
			Props3D._collect_standard_materials(gold_glb, gold_shimmer_mats)
			for sm_raw in gold_shimmer_mats:
				var sm := sm_raw as StandardMaterial3D
				sm.metallic = maxf(sm.metallic, 0.88)
				sm.roughness = minf(sm.roughness, 0.26)
				sm.emission_enabled = true
				sm.emission = Color(1.0, 0.78, 0.22)
				sm.emission_energy_multiplier = 0.22
		else:
			Props3D._add_box(gold_grp, Vector3(0.32, 0.018, 0.20), Vector3(0, 0.056, 0), velvet_mat)
			var b1 := Props3D._add_box(gold_grp, Vector3(0.145, 0.040, 0.062), Vector3(-0.04, 0.084, -0.02), gold_mat)
			b1.rotation.y = 0.14
			var b2 := Props3D._add_box(gold_grp, Vector3(0.145, 0.040, 0.062), Vector3(0.045, 0.084, 0.032), gold_mat)
			b2.rotation.y = -0.18
			var b3 := Props3D._add_box(gold_grp, Vector3(0.140, 0.038, 0.058), Vector3(0.0, 0.122, 0.005), gold_mat)
			b3.rotation.y = 0.06
			for i in range(9):
				var cx := -0.115 + float(i % 3) * 0.115 + (0.012 if i > 5 else 0.0)
				var cz := -0.055 + float((i / 3) % 3) * 0.055
				var cy := 0.072 + float(i % 2) * 0.015
				Props3D._add_cyl(gold_grp, 0.026, 0.026, 0.012, Vector3(cx, cy, cz), gold_mat, 16)
			gold_shimmer_mats.append(gold_mat)

		gold_glint_light = OmniLight3D.new()
		gold_glint_light.position = Vector3(0.05, 0.18, 0.04)
		gold_glint_light.light_color = Color(1.0, 0.86, 0.36)
		gold_glint_light.omni_range = 0.85
		gold_glint_light.light_energy = 0.0
		gold_glint_light.shadow_enabled = false
		gold_glint_light.light_volumetric_fog_energy = 0.0
		gold_glint_light.visible = false
		gold_grp.add_child(gold_glint_light)

		# One-shot celebratory golden sparkle burst on GOLD reveal
		_gold_sparkle_particles = GPUParticles3D.new()
		_gold_sparkle_particles.position = Vector3(0.0, 0.14, 0.0)
		_gold_sparkle_particles.one_shot = true
		_gold_sparkle_particles.emitting = false
		_gold_sparkle_particles.explosiveness = 0.90
		_gold_sparkle_particles.amount = 24
		_gold_sparkle_particles.lifetime = 0.65
		_gold_sparkle_particles.local_coords = false
		var gsp_mat := ParticleProcessMaterial.new()
		gsp_mat.direction = Vector3(0.0, 1.0, 0.0)
		gsp_mat.spread = 48.0
		gsp_mat.initial_velocity_min = 0.65
		gsp_mat.initial_velocity_max = 1.65
		gsp_mat.gravity = Vector3(0.0, -2.8, 0.0)
		gsp_mat.damping_min = 0.4
		gsp_mat.damping_max = 0.9
		gsp_mat.scale_min = 0.5
		gsp_mat.scale_max = 1.25
		_gold_sparkle_particles.process_material = gsp_mat
		var gsp_quad := QuadMesh.new()
		gsp_quad.size = Vector2(0.018, 0.018)
		var gsp_draw := StandardMaterial3D.new()
		gsp_draw.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.94, 0.56, 1.0))
		gsp_draw.albedo_color = Color(1.0, 0.88, 0.36, 1.0)
		gsp_draw.emission_enabled = true
		gsp_draw.emission = Color(1.0, 0.80, 0.24)
		gsp_draw.emission_energy_multiplier = 4.6
		gsp_draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gsp_draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gsp_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gsp_draw.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gsp_draw.cull_mode = BaseMaterial3D.CULL_DISABLED
		gsp_draw.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		gsp_quad.material = gsp_draw
		_gold_sparkle_particles.draw_pass_1 = gsp_quad
		add_child(_gold_sparkle_particles)

		add_child(gold_grp)
		item_nodes["GOLD"] = gold_grp

		# 2. BOMB: Tripo/Blender bomb_prop.glb + animated crackling spark fuse (fallback to procedural iron bomb)
		var bomb_grp := Node3D.new()
		var danger_glow := Props3D._make_std_mat(Color(1.0, 0.26, 0.14), 0.2, 0.0, null, Color(1.0, 0.20, 0.08), 3.4)
		var spark_pos := Vector3(0.044, 0.215, 0.008)
		var bomb_path := "res://assets/models/props/bomb_prop.glb"
		if ResourceLoader.exists(bomb_path):
			var bomb_glb := Props3D._instantiate_glb(bomb_path)
			bomb_glb.position = Vector3(0.0, 0.046, 0.0)
			var ba_info := Props3D._compute_local_aabb(bomb_glb, bomb_glb.transform.affine_inverse())
			if bool(ba_info["valid"]):
				var ba: AABB = ba_info["aabb"]
				var max_xz := maxf(ba.size.x, ba.size.z)
				if max_xz > 0.20 or ba.size.y > 0.17:
					var fit := minf(0.165 / maxf(0.001, max_xz), 0.158 / maxf(0.001, ba.size.y))
					bomb_glb.scale = Vector3(fit, fit, fit)
				elif ba.size.y > 0.001 and ba.size.y < 0.08:
					var up := minf(0.14 / ba.size.y, 0.16 / maxf(0.001, max_xz))
					bomb_glb.scale = Vector3(up, up, up)
				var base_y := ba.position.y * bomb_glb.scale.y
				bomb_glb.position.y = 0.046 - base_y
				spark_pos = Vector3(
					(ba.position.x + ba.size.x * 0.50) * bomb_glb.scale.x,
					bomb_glb.position.y + ba.end.y * bomb_glb.scale.y + 0.004,
					(ba.position.z + ba.size.z * 0.50) * bomb_glb.scale.z
				)
			bomb_grp.add_child(bomb_glb)
			var fuse_anchor := Props3D._find_named_node3d(bomb_glb, ["FuseTip", "SparkAnchor", "Fuse_Tip", "Spark"])
			if fuse_anchor != null:
				spark_pos = bomb_glb.position + (Props3D._local_pos_in_ancestor(fuse_anchor, bomb_glb) * bomb_glb.scale)
		else:
			var iron := Props3D._make_std_mat(Color(0.09, 0.095, 0.11), 0.28, 0.84)
			Props3D._add_sphere(bomb_grp, 0.066, Vector3(0, 0.102, 0), iron)
			var band := Props3D._add_torus(bomb_grp, 0.062, 0.069, Vector3(0, 0.102, 0), brass)
			band.scale = Vector3(1.0, 0.55, 1.0)
			Props3D._add_cyl(bomb_grp, 0.020, 0.027, 0.026, Vector3(0, 0.166, 0), brass_hi, 14)
			var rope_mat := Props3D._make_std_mat(Color(0.84, 0.72, 0.50), 0.92)
			var fuse1 := Props3D._add_cyl(bomb_grp, 0.007, 0.007, 0.034, Vector3(0.010, 0.190, 0), rope_mat, 10)
			fuse1.rotation.z = -0.34
			var fuse2 := Props3D._add_cyl(bomb_grp, 0.006, 0.007, 0.028, Vector3(0.028, 0.208, 0.005), rope_mat, 10)
			fuse2.rotation.z = -0.90

		spark_mesh = Props3D._add_sphere(bomb_grp, 0.019, spark_pos, Props3D._make_std_mat(Color(1.0, 0.82, 0.26), 0.1, 0.0, null, Color(1.0, 0.52, 0.10), 6.5))
		spark_core_mesh = Props3D._add_sphere(bomb_grp, 0.010, spark_pos, danger_glow)

		bomb_fuse_light = OmniLight3D.new()
		bomb_fuse_light.position = spark_pos + Vector3(0.0, 0.015, 0.0)
		bomb_fuse_light.light_color = Color(1.0, 0.56, 0.14)
		bomb_fuse_light.omni_range = 0.75
		bomb_fuse_light.light_energy = 0.0
		bomb_fuse_light.shadow_enabled = false
		bomb_fuse_light.light_volumetric_fog_energy = 0.0
		bomb_fuse_light.visible = false
		bomb_grp.add_child(bomb_fuse_light)

		bomb_spark_particles = GPUParticles3D.new()
		bomb_spark_particles.position = spark_pos
		bomb_spark_particles.emitting = false
		bomb_spark_particles.amount = 14
		bomb_spark_particles.lifetime = 0.34
		bomb_spark_particles.local_coords = false
		var bsp_mat := ParticleProcessMaterial.new()
		bsp_mat.direction = Vector3(0.15, 1.0, 0.05)
		bsp_mat.spread = 65.0
		bsp_mat.initial_velocity_min = 0.25
		bsp_mat.initial_velocity_max = 0.78
		bsp_mat.gravity = Vector3(0.0, -2.2, 0.0)
		bsp_mat.scale_min = 0.55
		bsp_mat.scale_max = 1.15
		bomb_spark_particles.process_material = bsp_mat
		var bsp_quad := QuadMesh.new()
		bsp_quad.size = Vector2(0.012, 0.012)
		var bsp_draw := StandardMaterial3D.new()
		bsp_draw.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.90, 0.45, 1.0))
		bsp_draw.albedo_color = Color(1.0, 0.72, 0.20, 1.0)
		bsp_draw.emission_enabled = true
		bsp_draw.emission = Color(1.0, 0.54, 0.12)
		bsp_draw.emission_energy_multiplier = 5.0
		bsp_draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bsp_draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bsp_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bsp_draw.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bsp_draw.cull_mode = BaseMaterial3D.CULL_DISABLED
		bsp_draw.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		bsp_quad.material = bsp_draw
		bomb_spark_particles.draw_pass_1 = bsp_quad
		bomb_grp.add_child(bomb_spark_particles)

		# High-energy one-shot fuse spark burst on dramatic BOMB reveal
		_bomb_burst_particles = GPUParticles3D.new()
		_bomb_burst_particles.position = spark_pos
		_bomb_burst_particles.one_shot = true
		_bomb_burst_particles.emitting = false
		_bomb_burst_particles.explosiveness = 0.94
		_bomb_burst_particles.amount = 28
		_bomb_burst_particles.lifetime = 0.48
		_bomb_burst_particles.local_coords = false
		var bbp_mat := ParticleProcessMaterial.new()
		bbp_mat.direction = Vector3(0.0, 1.0, 0.0)
		bbp_mat.spread = 78.0
		bbp_mat.initial_velocity_min = 0.75
		bbp_mat.initial_velocity_max = 2.15
		bbp_mat.gravity = Vector3(0.0, -4.4, 0.0)
		bbp_mat.damping_min = 0.8
		bbp_mat.damping_max = 1.6
		bbp_mat.scale_min = 0.65
		bbp_mat.scale_max = 1.35
		_bomb_burst_particles.process_material = bbp_mat
		_bomb_burst_particles.draw_pass_1 = bsp_quad
		bomb_grp.add_child(_bomb_burst_particles)

		bomb_base_pos = bomb_grp.position
		add_child(bomb_grp)
		item_nodes["BOMB"] = bomb_grp

		# 3. SNIPE: Pedestal + rotating crimson brass telescopic crosshair + crossed brass bullets
		var snipe_grp := Node3D.new()
		var crim := Props3D._make_std_mat(Color(0.95, 0.20, 0.18), 0.20, 0.78, null, Color(0.96, 0.14, 0.12), 2.6)
		snipe_crimson_mats.append(crim)
		Props3D._add_cyl(snipe_grp, 0.058, 0.068, 0.022, Vector3(0, 0.064, 0), velvet_mat, 18)
		Props3D._add_torus(snipe_grp, 0.058, 0.074, Vector3(0, 0.145, 0), crim)
		Props3D._add_torus(snipe_grp, 0.030, 0.038, Vector3(0, 0.145, 0), brass_hi)
		Props3D._add_box(snipe_grp, Vector3(0.185, 0.012, 0.012), Vector3(0, 0.145, 0), crim)
		Props3D._add_box(snipe_grp, Vector3(0.012, 0.185, 0.012), Vector3(0, 0.145, 0), crim)
		Props3D._add_sphere(snipe_grp, 0.016, Vector3(0, 0.145, 0), crim)
		var bull1 := Props3D._add_cyl(snipe_grp, 0.010, 0.011, 0.075, Vector3(-0.075, 0.082, 0.045), brass_hi, 12)
		bull1.rotation = Vector3(0.0, 0.4, PI * 0.5)
		var bull2 := Props3D._add_cyl(snipe_grp, 0.010, 0.011, 0.075, Vector3(0.075, 0.082, -0.045), brass_hi, 12)
		bull2.rotation = Vector3(0.0, -0.4, PI * 0.5)
		add_child(snipe_grp)
		item_nodes["SNIPE"] = snipe_grp

		# 4. ROBIN_HOOD: Sculpted Golden Justice Scales with twin pans piled with emerald chips
		var robin_grp := Node3D.new()
		var em := Props3D._make_std_mat(Color(0.22, 0.88, 0.54), 0.22, 0.45, null, Color(0.16, 0.82, 0.44), 1.6)
		robin_emerald_mats.append(em)
		Props3D._add_cyl(robin_grp, 0.048, 0.058, 0.018, Vector3(0, 0.062, 0), brass_hi, 18)
		Props3D._add_cyl(robin_grp, 0.011, 0.015, 0.148, Vector3(0, 0.140, 0), brass_hi, 12)
		Props3D._add_sphere(robin_grp, 0.018, Vector3(0, 0.216, 0), brass_hi)
		var beam := Props3D._add_box(robin_grp, Vector3(0.23, 0.012, 0.012), Vector3(0, 0.205, 0), brass_hi)
		beam.name = "ScaleBeam"
		for sx in [-0.105, 0.105]:
			Props3D._add_cyl(robin_grp, 0.003, 0.003, 0.080, Vector3(sx, 0.162, 0), brass, 8)
			Props3D._add_cyl(robin_grp, 0.042, 0.026, 0.016, Vector3(sx, 0.120, 0), brass_hi, 16)
			Props3D._add_cyl(robin_grp, 0.024, 0.024, 0.016, Vector3(sx, 0.136, 0), em, 14)
			Props3D._add_cyl(robin_grp, 0.018, 0.018, 0.014, Vector3(sx, 0.150, 0), gold_mat, 14)
		add_child(robin_grp)
		item_nodes["ROBIN_HOOD"] = robin_grp

		set_item("GOLD")

	func set_item(item: String) -> void:
		current_item = item
		for k in item_nodes.keys():
			item_nodes[k].visible = (k == item)

	func slide_to(pos: Vector3, yaw: float = 0.0, profile: String = "normal") -> void:
		var dist := pos.distance_to(target_pos)
		var dyaw := absf(wrapf(yaw - target_yaw, -PI, PI))
		if dist > 0.025 or dyaw > 0.08:
			slide_start_pos = position
			slide_start_yaw = rotation.y
			target_pos = pos
			target_yaw = yaw
			slide_progress = 0.0
			var delta_xz := Vector3(pos.x - position.x, 0.0, pos.z - position.z)
			slide_travel_dir = delta_xz.normalized() if delta_xz.length() > 0.005 else Vector3.ZERO
			var travel_len := position.distance_to(pos)
			var dir_sign := 1.0 if (pos.x - position.x) >= 0.0 else -1.0
			match profile:
				"merchant_push":
					slide_duration = clampf(0.25 + travel_len * 0.20, 0.27, 0.42)
					slide_antic_frac = 0.18
					slide_antic_dist = 0.016
					slide_micro_hop = 0.004
					slide_yaw_swing = clampf((pos.x - position.x) * 0.18, -0.10, 0.10)
					slide_pitch_kick = 0.028
					slide_settle_amp = 0.022
				"pass_shove":
					slide_duration = clampf(0.30 + travel_len * 0.23, 0.32, 0.48)
					slide_antic_frac = 0.16
					slide_antic_dist = 0.015
					slide_micro_hop = 0.0035
					slide_yaw_swing = dir_sign * clampf(0.16 + travel_len * 0.12, 0.16, 0.26)
					slide_pitch_kick = 0.020
					slide_settle_amp = 0.024
				"buy_pull":
					slide_duration = clampf(0.22 + travel_len * 0.18, 0.24, 0.38)
					slide_antic_frac = 0.12
					slide_antic_dist = 0.011
					slide_micro_hop = 0.0018
					slide_yaw_swing = clampf((pos.x - position.x) * 0.12, -0.07, 0.07)
					slide_pitch_kick = 0.014
					slide_settle_amp = 0.013
				"reveal_center":
					slide_duration = clampf(0.32 + travel_len * 0.22, 0.34, 0.46)
					slide_antic_frac = 0.16
					slide_antic_dist = 0.015
					slide_micro_hop = 0.0022
					slide_yaw_swing = clampf((pos.x - position.x) * 0.14, -0.08, 0.08)
					slide_pitch_kick = 0.018
					slide_settle_amp = 0.016
				_:
					slide_duration = clampf(0.28 + travel_len * 0.23, 0.30, 0.48)
					slide_antic_frac = 0.16
					slide_antic_dist = 0.014
					slide_micro_hop = 0.0025
					slide_yaw_swing = clampf((pos.x - position.x) * 0.16, -0.10, 0.10)
					slide_pitch_kick = 0.020
					slide_settle_amp = 0.017
			settle_timer = 0.0
		else:
			target_pos = pos
			target_yaw = yaw

	var lid_mode := "closed"

	func set_lid_state(mode: String) -> void:
		set_lid_mode(mode)

	func set_lid_mode(mode: String) -> void:
		var prev_mode := lid_mode
		lid_mode = mode
		if mode == "closed":
			target_lid_rad = 0.0
			_lid_spring_pop = false
			_peek_tilt_target = 0.0
			_reveal_pop_pending = false
			_reveal_antic_timer = 0.0
			_clear_fountain_coins()
			if _reveal_tw != null and _reveal_tw.is_valid():
				_reveal_tw.kill()
		elif mode == "peek":
			# Cracked open ONLY locally toward the peeking player (other peers stay closed!)
			target_lid_rad = -0.64
			_lid_spring_pop = false
		else:
			# Overshooting spring lid pop (~116 deg peak -> 104 deg settled)
			target_lid_rad = -deg_to_rad(104.0)
			_peek_tilt_target = 0.0
			if prev_mode != "open":
				_lid_spring_pop = true
				_lid_vel_rad = minf(_lid_vel_rad, -2.6)
				reveal_pulse = 1.0

	func set_peek_tilt(tilt_rad: float) -> void:
		_peek_tilt_target = clampf(tilt_rad, -0.35, 0.35)

	func trigger_swap_shudder() -> void:
		_swap_shudder_timer = 0.36
		_trigger_fx_light(Color(1.0, 0.16, 0.12), 2.8, 0.34, 1.25)
		if lid_mode == "closed":
			# Quick under-lid rattle so crimson spill briefly glints under the seam
			_lid_vel_rad = minf(_lid_vel_rad, -2.4)

	func trigger_reveal_pop(item_type: String = "") -> void:
		if not item_type.is_empty():
			set_item(item_type)
		if _reveal_tw != null and _reveal_tw.is_valid():
			_reveal_tw.kill()
		_peek_tilt_target = 0.0
		# Beat 1: Crisp 0.16s anticipation latch rattle if lid is closed/peeked; otherwise pop immediately
		if absf(_lid_cur_rad) < 0.95:
			_reveal_pop_pending = true
			_reveal_pop_item = current_item
			_reveal_antic_timer = 0.16
			_trigger_fx_light(Color(1.0, 0.84, 0.48), 0.95, 0.18, 0.95)
		else:
			_execute_reveal_pop_beat(current_item)

	func _execute_reveal_pop_beat(item_type: String) -> void:
		_reveal_pop_pending = false
		_reveal_antic_timer = 0.0
		if not item_type.is_empty():
			set_item(item_type)
		# Beat 2: Overshooting spring lid pop (116 deg -> 104 deg)
		lid_mode = "open"
		target_lid_rad = -deg_to_rad(104.0)
		_lid_spring_pop = true
		_lid_vel_rad = -3.4
		reveal_pulse = 1.0

		# Beat 3: Item-specific 3D spectacle
		match current_item:
			"GOLD":
				_trigger_fx_light(Color(1.0, 0.86, 0.34), 4.0, 0.72, 2.2)
				if _gold_sparkle_particles != null:
					_gold_sparkle_particles.restart()
					_gold_sparkle_particles.emitting = true
				_spawn_gold_fountain()
			"BOMB":
				_bomb_strobe_timer = 0.92
				_box_tremor_timer = 0.82
				_trigger_fx_light(Color(1.0, 0.18, 0.10), 4.2, 0.75, 2.4)
				if _bomb_burst_particles != null:
					_bomb_burst_particles.restart()
					_bomb_burst_particles.emitting = true
			"ROBIN_HOOD":
				_robin_gleam_timer = 0.85
				_trigger_fx_light(Color(0.20, 0.96, 0.56), 3.6, 0.70, 2.1)
			"SNIPE":
				_snipe_pulse_timer = 0.78
				_trigger_fx_light(Color(1.0, 0.14, 0.24), 4.2, 0.60, 2.2)

	func _trigger_fx_light(col: Color, peak: float, dur: float, light_range: float = 1.9) -> void:
		_fx_light_color = col
		_fx_light_peak = peak
		_fx_light_dur = maxf(0.08, dur)
		_fx_light_timer = _fx_light_dur
		_fx_light.light_color = col
		_fx_light.omni_range = light_range
		_fx_light.light_energy = peak

	func _clear_fountain_coins() -> void:
		for c_raw in _fountain_coins:
			var entry: Dictionary = c_raw
			var nd: Node3D = entry.get("node") as Node3D
			if nd != null and is_instance_valid(nd):
				nd.queue_free()
		_fountain_coins.clear()

	func _spawn_gold_fountain() -> void:
		_clear_fountain_coins()
		if _coin_mesh_cache == null:
			_coin_mesh_cache = CylinderMesh.new()
			_coin_mesh_cache.top_radius = 0.019
			_coin_mesh_cache.bottom_radius = 0.019
			_coin_mesh_cache.height = 0.0052
			_coin_mesh_cache.radial_segments = 16
		if _coin_mat_cache == null:
			_coin_mat_cache = Props3D._make_std_mat(Color(1.0, 0.85, 0.28), 0.15, 0.96, null, Color(1.0, 0.78, 0.20), 0.65)

		# 1 hero embossed gold coin with sparkle trail + 8 lightweight tumbling coins popping out
		var hero_coin := Props3D.build_gold_coin(true)
		hero_coin.position = Vector3(0.0, 0.13, 0.0)
		hero_coin.scale = Vector3(0.88, 0.88, 0.88)
		add_child(hero_coin)
		_fountain_coins.append({
			"node": hero_coin,
			"vel": Vector3(randf_range(-0.14, 0.14), 1.48, randf_range(-0.10, 0.16)),
			"rot_vel": Vector3(11.0, 5.0, 7.0),
			"age": 0.0,
			"life": 1.08,
			"base_scale": 0.88,
		})

		for i in range(8):
			var mi := MeshInstance3D.new()
			mi.mesh = _coin_mesh_cache
			mi.material_override = _coin_mat_cache
			var ang := TAU * float(i) / 8.0 + randf_range(-0.22, 0.22)
			var spd_xz := randf_range(0.18, 0.42)
			mi.position = Vector3(cos(ang) * 0.03, 0.11 + randf_range(0.0, 0.03), sin(ang) * 0.025)
			mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
			add_child(mi)
			_fountain_coins.append({
				"node": mi,
				"vel": Vector3(cos(ang) * spd_xz, randf_range(0.95, 1.42), sin(ang) * spd_xz),
				"rot_vel": Vector3(randf_range(-14.0, 14.0), randf_range(-10.0, 10.0), randf_range(-14.0, 14.0)),
				"age": 0.0,
				"life": randf_range(0.88, 1.12),
				"base_scale": randf_range(0.82, 1.08),
			})

	func _tick_fountain_coins(dt: float) -> void:
		if _fountain_coins.is_empty():
			return
		var idx := _fountain_coins.size() - 1
		while idx >= 0:
			var entry: Dictionary = _fountain_coins[idx]
			var nd: Node3D = entry.get("node") as Node3D
			var age: float = float(entry["age"]) + dt
			var life: float = float(entry["life"])
			if nd == null or not is_instance_valid(nd) or age >= life:
				if nd != null and is_instance_valid(nd):
					nd.queue_free()
				_fountain_coins.remove_at(idx)
				idx -= 1
				continue
			entry["age"] = age
			var vel: Vector3 = entry["vel"]
			vel.y -= 4.6 * dt
			var np := nd.position + vel * dt
			# Bounce crisply on table felt level (y = 0.012m)
			if np.y < 0.012 and vel.y < 0.0:
				np.y = 0.012
				vel.y = -vel.y * 0.36
				vel.x *= 0.68
				vel.z *= 0.68
			entry["vel"] = vel
			nd.position = np
			var rv: Vector3 = entry["rot_vel"]
			nd.rotation += rv * dt
			var fade_start := life * 0.72
			var bs: float = float(entry["base_scale"])
			if age > fade_start:
				var k := clampf(1.0 - (age - fade_start) / maxf(0.05, life - fade_start), 0.0, 1.0)
				var s := bs * k
				nd.scale = Vector3(s, s, s)
			idx -= 1

	func tick(dt: float, elapsed: float) -> void:
		var hover_y := 0.008 if hovered else 0.0
		_peek_tilt_cur = lerpf(_peek_tilt_cur, _peek_tilt_target, 1.0 - exp(-dt * 11.0))

		# Pending 3-beat reveal anticipation timer -> trigger lid burst & item payoff
		var antic_rattle_lid := 0.0
		var antic_rattle_xz := Vector3.ZERO
		if _reveal_pop_pending:
			_reveal_antic_timer = maxf(0.0, _reveal_antic_timer - dt)
			antic_rattle_lid = -absf(sin(elapsed * 52.0)) * 0.055
			antic_rattle_xz = Vector3(sin(elapsed * 64.0) * 0.0022, 0.0, cos(elapsed * 58.0) * 0.0022)
			if _reveal_antic_timer <= 0.0:
				_execute_reveal_pop_beat(_reveal_pop_item)

		# SWAP under-lid shudder + BOMB reveal rapid box tremor
		var shudder_xz := Vector3.ZERO
		var shudder_roll := 0.0
		var shudder_lid := 0.0
		if _swap_shudder_timer > 0.0:
			_swap_shudder_timer = maxf(0.0, _swap_shudder_timer - dt)
			var sf := _swap_shudder_timer / 0.36
			shudder_xz += Vector3(sin(elapsed * 68.0) * 0.0052 * sf, 0.0, cos(elapsed * 56.0) * 0.0038 * sf)
			shudder_roll += sin(elapsed * 62.0) * 0.032 * sf
			if lid_mode == "closed":
				shudder_lid = -sin(sf * PI) * 0.11

		if _box_tremor_timer > 0.0:
			_box_tremor_timer = maxf(0.0, _box_tremor_timer - dt)
			var bf := _box_tremor_timer / 0.82
			shudder_xz += Vector3(sin(elapsed * 74.0) * 0.0046 * bf, 0.0, cos(elapsed * 66.0) * 0.0042 * bf)
			shudder_roll += sin(elapsed * 58.0) * 0.020 * bf

		if slide_progress < 1.0:
			slide_progress = minf(1.0, slide_progress + dt / maxf(0.05, slide_duration))
			if slide_progress < slide_antic_frac:
				# Brief anticipation pull-back (-0.011..-0.016m) before forward felt thrust
				var q := slide_progress / maxf(0.01, slide_antic_frac)
				var pull := sin(q * PI * 0.5)
				position = slide_start_pos - slide_travel_dir * (slide_antic_dist * pull) + Vector3(0.0, hover_y, 0.0) + shudder_xz + antic_rattle_xz
				rotation.y = slide_start_yaw
				rotation.x = _peek_tilt_cur - pull * 0.018
				rotation.z = shudder_roll
			else:
				# Grounded heavy felt-skid deceleration (max micro-hop <= 0.004m on initial push only)
				var u := (slide_progress - slide_antic_frac) / maxf(0.01, 1.0 - slide_antic_frac)
				var ease_u := 1.0 - pow(1.0 - u, 3.4)
				var launch_origin := slide_start_pos - slide_travel_dir * slide_antic_dist
				var hop := sin(minf(1.0, u / 0.52) * PI) * slide_micro_hop if u < 0.52 else 0.0
				position = launch_origin.lerp(target_pos, ease_u) + Vector3(0.0, hop + hover_y, 0.0) + shudder_xz + antic_rattle_xz
				var spin_env := sin(u * PI) * (1.0 - u * 0.35)
				rotation.y = lerp_angle(slide_start_yaw, target_yaw, ease_u) + spin_env * slide_yaw_swing
				rotation.x = _peek_tilt_cur + sin(u * PI) * (1.0 - u) * slide_pitch_kick
				rotation.z = -spin_env * slide_yaw_swing * 0.22 + shudder_roll
			if slide_progress >= 1.0:
				settle_timer = 0.24
		else:
			var s := 1.0 - exp(-dt * 10.5)
			var bounce_y := 0.0
			var wobble_z := 0.0
			var wobble_x := 0.0
			if settle_timer > 0.0:
				settle_timer = maxf(0.0, settle_timer - dt)
				var st := settle_timer / 0.24
				bounce_y = -sin(st * PI) * 0.0022 * st
				wobble_z = sin(st * PI * 2.5) * slide_settle_amp * st
				wobble_x = cos(st * PI * 2.0) * (slide_settle_amp * 0.45) * st
			var lift_pos := target_pos + Vector3(0.0, hover_y + bounce_y, 0.0) + shudder_xz + antic_rattle_xz
			position = position.lerp(lift_pos, s)
			rotation.y = lerp_angle(rotation.y, target_yaw, s)
			rotation.x = lerpf(rotation.x, _peek_tilt_cur + wobble_x, 1.0 - exp(-dt * 12.0))
			rotation.z = lerpf(rotation.z, wobble_z + shudder_roll, 1.0 - exp(-dt * 15.0))

		# 2nd-order damped spring for articulated lid (overshoots ~116 deg -> 104 deg on reveal!)
		var lid_ang := 0.0
		if lid_pivot != null:
			var step_dt := minf(dt, 0.04)
			var omega := 21.0 if _lid_spring_pop else 15.0
			var zeta := 0.54 if _lid_spring_pop else 0.88
			var accel := (target_lid_rad - _lid_cur_rad) * (omega * omega) - 2.0 * zeta * omega * _lid_vel_rad
			_lid_vel_rad += accel * step_dt
			_lid_cur_rad += _lid_vel_rad * step_dt
			if _lid_spring_pop and absf(target_lid_rad - _lid_cur_rad) < 0.015 and absf(_lid_vel_rad) < 0.08:
				_lid_spring_pop = false
			lid_ang = _lid_cur_rad + antic_rattle_lid + shudder_lid
			lid_pivot.rotation.x = lid_base_rot_x + lid_ang

		var open_f: float = clampf(absf(lid_ang) / 1.1, 0.0, 1.0)
		var show_inside := absf(lid_ang) > 0.04
		for k in item_nodes.keys():
			item_nodes[k].visible = show_inside and (k == current_item)
		match current_item:
			"GOLD": inner_light.light_color = Color(1.0, 0.82, 0.32)
			"BOMB": inner_light.light_color = Color(1.0, 0.22, 0.12)
			"SNIPE": inner_light.light_color = Color(1.0, 0.18, 0.35)
			_: inner_light.light_color = Color(0.22, 0.92, 0.52)

		reveal_pulse = maxf(0.0, reveal_pulse - dt * 1.4)
		# Tight contained interior glow during local peek (no room-flooding beacon); dramatic glow on full reveal!
		var is_peek_only := (lid_mode == "peek")
		inner_light.omni_range = 0.65 if is_peek_only else 2.0
		var base_energy := 1.15 if is_peek_only else (2.4 + reveal_pulse * 2.2)
		var strobe_boost := 0.0
		if _bomb_strobe_timer > 0.0:
			_bomb_strobe_timer = maxf(0.0, _bomb_strobe_timer - dt)
			var sf := _bomb_strobe_timer / 0.92
			strobe_boost = (0.5 + 0.5 * sin(elapsed * 42.0)) * 3.4 * sf
		inner_light.light_energy = open_f * (base_energy + sin(elapsed * 9.0) * 0.25 + strobe_boost)
		inner_light.visible = inner_light.light_energy > 0.005

		# Transient FX light (swap crimson flash, gold warm flash, robin emerald gleam, snipe crimson lock pulse)
		if _fx_light_timer > 0.0:
			_fx_light_timer = maxf(0.0, _fx_light_timer - dt)
			var u_fx := _fx_light_timer / _fx_light_dur
			var fx_e := _fx_light_peak * pow(u_fx, 1.45)
			if _snipe_pulse_timer > 0.0:
				fx_e *= (0.55 + 0.45 * absf(sin(elapsed * 26.0)))
			_fx_light.light_energy = fx_e
			_fx_light.visible = fx_e > 0.005
		else:
			_fx_light.light_energy = 0.0
			_fx_light.visible = false

		# Animated crackling bomb fuse spark & frantic micro-tremor on reveal
		var bomb_active := show_inside and (current_item == "BOMB")
		if spark_mesh != null:
			var sc := 0.80 + sin(elapsed * 32.0) * 0.34 + cos(elapsed * 51.0) * 0.12
			spark_mesh.scale = Vector3(sc, sc, sc)
		if spark_core_mesh != null:
			var sc2 := 0.90 + cos(elapsed * 44.0) * 0.25
			spark_core_mesh.scale = Vector3(sc2, sc2, sc2)
		if bomb_spark_particles != null:
			bomb_spark_particles.emitting = bomb_active
		if bomb_fuse_light != null:
			bomb_fuse_light.light_energy = (1.6 + sin(elapsed * 36.0) * 0.65) * open_f if bomb_active else 0.0
			bomb_fuse_light.visible = bomb_fuse_light.light_energy > 0.005
		if item_nodes.has("BOMB"):
			var shake_amp := (0.0042 if _bomb_strobe_timer > 0.0 else 0.0022) if (bomb_active and not is_peek_only) else 0.0
			item_nodes["BOMB"].position = bomb_base_pos + Vector3(sin(elapsed * 46.0) * shake_amp, 0.0, cos(elapsed * 39.0) * shake_amp)

		# Warm metallic shimmer pulse on GOLD bars
		var gold_active := show_inside and (current_item == "GOLD")
		var shimmer := 0.24 + (0.28 + sin(elapsed * 5.2) * 0.16 + cos(elapsed * 8.7) * 0.08 + reveal_pulse * 0.45) * open_f
		for sm_raw in gold_shimmer_mats:
			var sm := sm_raw as StandardMaterial3D
			if sm != null:
				sm.emission_energy_multiplier = shimmer if gold_active else 0.0
		if gold_glint_light != null:
			gold_glint_light.light_energy = (0.95 + sin(elapsed * 6.4) * 0.45 + reveal_pulse * 1.4) * open_f if gold_active else 0.0
			gold_glint_light.visible = gold_glint_light.light_energy > 0.005
			if gold_glint_light.visible:
				gold_glint_light.position = Vector3(sin(elapsed * 2.1) * 0.07, 0.17, cos(elapsed * 2.1) * 0.04)

		# SNIPE sharp crimson targeting pulse
		var snipe_spd := 2.0
		if _snipe_pulse_timer > 0.0:
			_snipe_pulse_timer = maxf(0.0, _snipe_pulse_timer - dt)
			var snf := _snipe_pulse_timer / 0.78
			snipe_spd = 2.0 + 7.5 * snf
			for cm_raw in snipe_crimson_mats:
				var cm := cm_raw as StandardMaterial3D
				if cm != null:
					cm.emission_energy_multiplier = 2.6 + (2.4 + 1.8 * sin(elapsed * 32.0)) * snf
		else:
			for cm_raw in snipe_crimson_mats:
				var cm := cm_raw as StandardMaterial3D
				if cm != null:
					cm.emission_energy_multiplier = 2.6
		if item_nodes.has("SNIPE"):
			item_nodes["SNIPE"].rotation.y += snipe_spd * dt

		# ROBIN_HOOD warm emerald scale-gleam flash
		var robin_rock := 0.08
		if _robin_gleam_timer > 0.0:
			_robin_gleam_timer = maxf(0.0, _robin_gleam_timer - dt)
			var rbf := _robin_gleam_timer / 0.85
			robin_rock = 0.08 + 0.16 * rbf
			for em_raw in robin_emerald_mats:
				var em := em_raw as StandardMaterial3D
				if em != null:
					em.emission_energy_multiplier = 1.6 + 3.2 * rbf
		else:
			for em_raw in robin_emerald_mats:
				var em := em_raw as StandardMaterial3D
				if em != null:
					em.emission_energy_multiplier = 1.6
		if item_nodes.has("ROBIN_HOOD"):
			item_nodes["ROBIN_HOOD"].rotation.z = sin(elapsed * 2.6) * robin_rock

		_tick_fountain_coins(dt)

## ---------- BLENDER / TRIPO 6-SHOT REVOLVER (articulated Cylinder + Hammer + Trigger + Explosive Muzzle VFX) ----------
class RevolverNode extends Node3D:
	var model_root := Node3D.new()
	var cylinder_node: Node3D = null
	var hammer_node: Node3D = null
	var trigger_node: Node3D = null
	var cylinder_base_rot_z := 0.0
	var hammer_base_rot_x := 0.0
	var trigger_base_rot_x := 0.0
	var cylinder_spin_angle := 0.0
	var muzzle_group := Node3D.new()
	var muzzle_flash: MeshInstance3D
	var muzzle_cone: MeshInstance3D
	var muzzle_light := OmniLight3D.new()
	var _hammer_glint_light := OmniLight3D.new()
	var _hammer_glint_mesh: MeshInstance3D = null
	var spark_particles := GPUParticles3D.new()
	var smoke_particles := GPUParticles3D.new()
	var click_area := Area3D.new()

	var spin_vel := 0.0
	var recoil := 0.0
	var trigger_kick := 0.0
	var flash_timer := 0.0
	var light_timer := 0.0
	var hammer_ang := 0.0
	var hovered := false
	var _recoil_roll_dir := 1.0
	var _table_rest_flat := false
	var _table_rest_blend := 0.0
	var _hammer_cock_glint := 0.0
	var _hammer_cock_kick := 0.0

	func setup() -> void:
		add_child(model_root)
		var glb := Props3D._instantiate_glb("res://assets/models/props/revolver.glb")

		# Match exact 0.84x hand-prop scale with fp_revolver_arm.glb RevolverMount (0.0, 0.095, 0.102) -> millimeter-accurate grip!
		var ra_info := Props3D._compute_local_aabb(glb, glb.transform.affine_inverse())
		var muzzle_pos := Vector3(0.0, 0.044, 0.18)
		var scale_f := 0.84
		if bool(ra_info["valid"]):
			var ra: AABB = ra_info["aabb"]
			var length_z := ra.size.z
			if length_z > 0.42:
				scale_f = 0.76
			elif length_z > 0.20:
				# Rebuilt 0.340m snub-nose Tripo detective revolver: 0.84x matches fp_revolver_arm 0.84x grip 1:1
				scale_f = 0.84
			else:
				scale_f = 1.0
			glb.scale = Vector3(scale_f, scale_f, scale_f)
			muzzle_pos = Vector3(
				(ra.position.x + ra.size.x * 0.5) * scale_f,
				(ra.position.y + ra.size.y * 0.76) * scale_f,
				ra.end.z * scale_f + 0.006
			)
		else:
			glb.scale = Vector3(scale_f, scale_f, scale_f)
		model_root.add_child(glb)

		cylinder_node = Props3D._find_named_node3d(glb, ["Cylinder", "RevolverCylinder", "Drum"])
		if cylinder_node != null:
			cylinder_base_rot_z = cylinder_node.rotation.z
		hammer_node = Props3D._find_named_node3d(glb, ["Hammer", "RevolverHammer"])
		if hammer_node != null:
			hammer_base_rot_x = hammer_node.rotation.x
		trigger_node = Props3D._find_named_node3d(glb, ["Trigger", "RevolverTrigger"])
		if trigger_node != null:
			trigger_base_rot_x = trigger_node.rotation.x

		var muzzle_anchor := Props3D._find_named_node3d(glb, ["Muzzle", "MuzzleTip", "BarrelTip"])
		if muzzle_anchor != null:
			muzzle_pos = Props3D._local_pos_in_ancestor(muzzle_anchor, glb) * scale_f

		# Multi-layer explosive muzzle flash assembly at barrel tip
		muzzle_group.position = muzzle_pos
		muzzle_group.visible = false
		model_root.add_child(muzzle_group)

		var core_mat := Props3D._make_std_mat(Color(1.0, 0.96, 0.84), 0.05, 0.0, null, Color(1.0, 0.96, 0.82), 12.0)
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		muzzle_flash = Props3D._add_sphere(muzzle_group, 0.044, Vector3.ZERO, core_mat)

		var cone_mat := StandardMaterial3D.new()
		cone_mat.albedo_color = Color(1.0, 0.62, 0.16, 0.92)
		cone_mat.emission_enabled = true
		cone_mat.emission = Color(1.0, 0.56, 0.12)
		cone_mat.emission_energy_multiplier = 6.5
		cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		muzzle_cone = Props3D._add_cyl(muzzle_group, 0.005, 0.075, 0.24, Vector3(0.0, 0.0, 0.11), cone_mat, 14)
		muzzle_cone.rotation.x = PI * 0.5

		var star_tex := ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.88, 0.48, 0.95))
		var star_mat := StandardMaterial3D.new()
		star_mat.albedo_texture = star_tex
		star_mat.albedo_color = Color(1.0, 0.84, 0.38, 0.90)
		star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		star_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		star_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		for rot_z in [0.0, PI * 0.5, PI * 0.25, -PI * 0.25]:
			var flare := MeshInstance3D.new()
			var fq := QuadMesh.new()
			fq.size = Vector2(0.24, 0.062) if absf(rot_z) < 0.1 or absf(rot_z - PI * 0.5) < 0.1 else Vector2(0.18, 0.048)
			flare.mesh = fq
			flare.position = Vector3(0.0, 0.0, 0.025)
			flare.rotation.z = rot_z
			flare.material_override = star_mat
			muzzle_group.add_child(flare)

		muzzle_light.position = muzzle_pos + Vector3(0.0, 0.005, 0.02)
		muzzle_light.light_color = Color(1.0, 0.72, 0.32)
		muzzle_light.omni_range = 5.2
		muzzle_light.light_energy = 0.0
		muzzle_light.shadow_enabled = false
		muzzle_light.light_volumetric_fog_energy = 0.0
		muzzle_light.visible = false
		model_root.add_child(muzzle_light)

		# Metallic specular hammer-cock glint (non-shadow, distinct from spin!)
		var hammer_glint_pos := Vector3(0.0, 0.052, -0.025)
		if hammer_node != null:
			hammer_glint_pos = Props3D._local_pos_in_ancestor(hammer_node, glb) * scale_f + Vector3(0.0, 0.018, -0.012)
		_hammer_glint_light.position = hammer_glint_pos
		_hammer_glint_light.light_color = Color(1.0, 0.94, 0.78)
		_hammer_glint_light.omni_range = 0.55
		_hammer_glint_light.light_energy = 0.0
		_hammer_glint_light.shadow_enabled = false
		_hammer_glint_light.light_volumetric_fog_energy = 0.0
		_hammer_glint_light.visible = false
		model_root.add_child(_hammer_glint_light)

		_hammer_glint_mesh = MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2(0.052, 0.018)
		var hmat := StandardMaterial3D.new()
		hmat.albedo_texture = star_tex
		hmat.albedo_color = Color(1.0, 0.95, 0.80, 0.95)
		hmat.emission_enabled = true
		hmat.emission = Color(1.0, 0.92, 0.72)
		hmat.emission_energy_multiplier = 6.0
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		hmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_hammer_glint_mesh.mesh = hq
		_hammer_glint_mesh.material_override = hmat
		_hammer_glint_mesh.position = hammer_glint_pos
		_hammer_glint_mesh.visible = false
		model_root.add_child(_hammer_glint_mesh)

		# 16-spark glowing shower bursting forward from muzzle
		spark_particles.position = muzzle_pos + Vector3(0.0, 0.0, 0.005)
		spark_particles.one_shot = true
		spark_particles.emitting = false
		spark_particles.explosiveness = 0.94
		spark_particles.amount = 16
		spark_particles.lifetime = 0.38
		spark_particles.local_coords = false
		var sp_mat := ParticleProcessMaterial.new()
		sp_mat.direction = Vector3(0.0, 0.15, 1.0)
		sp_mat.spread = 36.0
		sp_mat.initial_velocity_min = 2.6
		sp_mat.initial_velocity_max = 5.4
		sp_mat.gravity = Vector3(0.0, -6.5, 0.0)
		sp_mat.damping_min = 1.2
		sp_mat.damping_max = 2.4
		sp_mat.scale_min = 0.55
		sp_mat.scale_max = 1.15
		spark_particles.process_material = sp_mat
		var spark_quad := QuadMesh.new()
		spark_quad.size = Vector2(0.016, 0.036)
		var spark_draw := StandardMaterial3D.new()
		spark_draw.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.88, 0.44, 1.0))
		spark_draw.albedo_color = Color(1.0, 0.78, 0.24, 1.0)
		spark_draw.emission_enabled = true
		spark_draw.emission = Color(1.0, 0.65, 0.15)
		spark_draw.emission_energy_multiplier = 4.5
		spark_draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark_draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		spark_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_draw.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		spark_draw.cull_mode = BaseMaterial3D.CULL_DISABLED
		spark_draw.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		spark_quad.material = spark_draw
		spark_particles.draw_pass_1 = spark_quad
		model_root.add_child(spark_particles)

		# Lingering wispy barrel smoke drifting upward for ~1.85s (volumetric FBM shader, zero circle blobs!)
		smoke_particles.position = muzzle_pos + Vector3(0.0, 0.005, 0.01)
		smoke_particles.one_shot = true
		smoke_particles.emitting = false
		smoke_particles.explosiveness = 0.42
		smoke_particles.amount = 14
		smoke_particles.lifetime = 1.85
		smoke_particles.local_coords = false
		var sm_mat := ParticleProcessMaterial.new()
		sm_mat.direction = Vector3(0.0, 0.35, 0.65)
		sm_mat.spread = 28.0
		sm_mat.initial_velocity_min = 0.14
		sm_mat.initial_velocity_max = 0.34
		sm_mat.gravity = Vector3(0.03, 0.28, 0.0)
		sm_mat.damping_min = 0.35
		sm_mat.damping_max = 0.65
		sm_mat.scale_min = 0.65
		sm_mat.scale_max = 1.60
		sm_mat.angle_min = -180.0
		sm_mat.angle_max = 180.0
		sm_mat.color = Color(0.82, 0.85, 0.90, 0.85)
		smoke_particles.process_material = sm_mat
		var smoke_quad := QuadMesh.new()
		smoke_quad.size = Vector2(0.18, 0.18)
		smoke_quad.material = Props3D.make_cigar_smoke_material(0, 0.28, 3.7, true)
		smoke_particles.draw_pass_1 = smoke_quad
		model_root.add_child(smoke_particles)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.22, 0.28, 0.52)
		col.shape = shape
		col.position = Vector3(0, 0.0, 0.06)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "REVOLVER")
		add_child(click_area)

	var cocked := false

	func set_table_rest(flat: bool, instant: bool = false) -> void:
		_table_rest_flat = flat
		if instant:
			_table_rest_blend = 1.0 if flat else 0.0

	func cock_hammer(state: bool) -> void:
		cocked = state

	func trigger_hammer_cock() -> void:
		cocked = true
		_hammer_cock_kick = 1.0
		_hammer_cock_glint = 0.22
		hammer_ang = minf(hammer_ang, -0.35)

	func spin() -> void:
		spin_vel = 28.0

	func trigger_spin() -> void:
		spin()

	func trigger_click() -> void:
		cocked = false
		_hammer_cock_kick = 0.0
		hammer_ang = 0.08
		recoil = 0.24
		trigger_kick = 0.65
		_recoil_roll_dir = -1.0 if randf() < 0.5 else 1.0
		spin_vel = maxf(spin_vel, 3.4)

	func trigger_bang() -> void:
		cocked = false
		_hammer_cock_kick = 0.0
		hammer_ang = 0.12
		recoil = 1.0
		trigger_kick = 1.0
		_recoil_roll_dir = -1.0 if randf() < 0.5 else 1.0
		flash_timer = 0.11
		light_timer = 0.18
		muzzle_group.rotation.z = randf() * TAU
		spark_particles.restart()
		spark_particles.emitting = true
		smoke_particles.restart()
		smoke_particles.emitting = true

	func tick(dt: float) -> void:
		if cylinder_node != null:
			if spin_vel > 0.05:
				cylinder_spin_angle += spin_vel * dt
				spin_vel *= exp(-dt * 3.1)
				# Mechanical 6-chamber ratchet detent as cylinder slows down
				if spin_vel < 4.5:
					var step := TAU / 6.0
					var snapped := roundf(cylinder_spin_angle / step) * step
					var err := wrapf(snapped - cylinder_spin_angle, -PI, PI)
					cylinder_spin_angle += err * minf(1.0, dt * 8.0)
					if spin_vel < 0.35 and absf(err) < 0.04:
						cylinder_spin_angle = snapped
						spin_vel = 0.0
			cylinder_node.rotation.z = cylinder_base_rot_z + cylinder_spin_angle

		_hammer_cock_kick = maxf(0.0, _hammer_cock_kick - dt * 5.2)
		var target_hammer := (-0.82 - _hammer_cock_kick * 0.20) if cocked else (-0.34 if hovered else 0.0)
		hammer_ang = lerpf(hammer_ang, target_hammer, 1.0 - exp(-dt * (26.0 if _hammer_cock_kick > 0.0 else 18.0)))
		if hammer_node != null:
			hammer_node.rotation.x = hammer_base_rot_x + hammer_ang
		if trigger_node != null:
			trigger_node.rotation.x = lerpf(trigger_node.rotation.x, trigger_base_rot_x + 0.35 * trigger_kick, 1.0 - exp(-dt * 24.0))

		if _hammer_cock_glint > 0.0:
			_hammer_cock_glint = maxf(0.0, _hammer_cock_glint - dt)
			var gn := _hammer_cock_glint / 0.22
			_hammer_glint_light.light_energy = 3.2 * pow(gn, 1.5)
			_hammer_glint_light.visible = _hammer_glint_light.light_energy > 0.005
			if _hammer_glint_mesh != null:
				_hammer_glint_mesh.visible = true
				var gs := 0.35 + sin(gn * PI) * 1.15
				_hammer_glint_mesh.scale = Vector3(gs, gs, 1.0)
		else:
			_hammer_glint_light.light_energy = 0.0
			_hammer_glint_light.visible = false
			if _hammer_glint_mesh != null:
				_hammer_glint_mesh.visible = false

		_table_rest_blend = lerpf(_table_rest_blend, 1.0 if _table_rest_flat else 0.0, 1.0 - exp(-dt * 12.0))
		recoil = lerpf(recoil, 0.0, 1.0 - exp(-dt * 7.2))
		trigger_kick = lerpf(trigger_kick, 0.0, 1.0 - exp(-dt * 18.0))
		var cock_pitch := _hammer_cock_kick * 0.055
		var cock_back := _hammer_cock_kick * 0.007
		var rest_roll := _table_rest_blend * (PI * 0.5)
		model_root.rotation.x = (-recoil * 0.78 - trigger_kick * 0.12 - cock_pitch) * (1.0 - _table_rest_blend * 0.85)
		model_root.rotation.z = rest_roll + trigger_kick * 0.14 * _recoil_roll_dir * (1.0 - _table_rest_blend)
		model_root.position.y = recoil * 0.022 * (1.0 - _table_rest_blend)
		model_root.position.z = -recoil * 0.062 - cock_back

		if flash_timer > 0.0:
			flash_timer = maxf(0.0, flash_timer - dt)
			muzzle_group.visible = true
			var fn := flash_timer / 0.11
			var s := 0.72 + pow(fn, 0.55) * 0.95
			muzzle_group.scale = Vector3(s, s, 0.85 + fn * 0.75)
		else:
			muzzle_group.visible = false

		if light_timer > 0.0:
			light_timer = maxf(0.0, light_timer - dt)
			var ln := light_timer / 0.18
			muzzle_light.light_energy = 15.0 * pow(ln, 1.55)
			muzzle_light.visible = muzzle_light.light_energy > 0.005
		else:
			muzzle_light.light_energy = 0.0
			muzzle_light.visible = false

## ---------- DYNAMIC CHIP STACK (Instanced MultiMesh: 3 draw calls instead of 24 per player!) ----------
class ChipStackNode extends Node3D:
	static var _shared_chip_mesh: CylinderMesh = null
	static var _shared_chip_mats: Array = []
	var _stack_mms: Array[MultiMesh] = []
	var _stack_nodes: Array[MultiMeshInstance3D] = []

	func setup(crest_tex: Texture2D = null) -> void:
		if _shared_chip_mesh == null:
			_shared_chip_mesh = CylinderMesh.new()
			_shared_chip_mesh.top_radius = 0.044
			_shared_chip_mesh.bottom_radius = 0.044
			_shared_chip_mesh.height = 0.012
			_shared_chip_mesh.radial_segments = 16
		if _shared_chip_mats.is_empty():
			_shared_chip_mats = [
				Props3D._make_std_mat(Color(0.78, 0.16, 0.20), 0.35, 0.25),
				Props3D._make_std_mat(Color(0.90, 0.71, 0.28), 0.24, 0.78, crest_tex),
				Props3D._make_std_mat(Color(0.15, 0.16, 0.20), 0.38, 0.30),
			]
		_stack_mms.clear()
		_stack_nodes.clear()
		for stack_i in range(3):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _shared_chip_mesh
			mm.instance_count = 8
			mm.visible_instance_count = 8
			var ang := float(stack_i - 1) * 1.05
			for level in range(8):
				# Realistic casino chip diameter (8.8cm) and compact cluster so chips never clip glasses or hands!
				var pos := Vector3(sin(ang) * 0.102, 0.007 + level * 0.0135, cos(ang) * 0.058 - 0.035)
				mm.set_instance_transform(level, Transform3D(Basis.IDENTITY, pos))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = _shared_chip_mats[stack_i]
			add_child(mmi)
			_stack_mms.append(mm)
			_stack_nodes.append(mmi)

	func set_amount(amount: int) -> void:
		var count: int = clampi(int(ceil(float(amount) / 110.0)), 0, 24)
		for stack_i in range(_stack_mms.size()):
			var vis := clampi(count - stack_i * 8, 0, 8)
			_stack_mms[stack_i].visible_instance_count = vis
			_stack_nodes[stack_i].visible = vis > 0

## ---------- PHYSICAL 3D ILLUSTRATED TAROT CHEAT CARD ON TABLE ----------
class TableCardNode extends Node3D:
	var card_type := "PEEK"
	var card_index := 0
	var click_area := Area3D.new()
	var border_mesh: MeshInstance3D
	var face_mesh: MeshInstance3D
	var back_mesh: MeshInstance3D
	var hint_lbl: Label3D
	var base_pos := Vector3.ZERO
	var hovered := false
	var usable := false
	var armed := false
	var flick_t := 0.0
	var flick_burst := 0.0
	var deal_glow := 0.0
	var _land_settle_t := 0.0
	var _land_skid_dir := Vector3(0.0, 0.0, 1.0)
	var _land_yaw_kick := 0.0
	var _base_yaw := 0.0
	var _base_yaw_captured := false

	func trigger_flick() -> void:
		flick_t = 0.48
		flick_burst = 1.0

	func trigger_land_settle(skid_dir: Vector3 = Vector3(0.0, 0.0, 1.0)) -> void:
		_land_settle_t = 0.24
		var flat := Vector3(skid_dir.x, 0.0, skid_dir.z)
		_land_skid_dir = flat.normalized() if flat.length() > 0.001 else Vector3(0.0, 0.0, 1.0)
		_land_yaw_kick = randf_range(-0.085, 0.085)
		if not _base_yaw_captured:
			_base_yaw = rotation.y
			_base_yaw_captured = true
		deal_glow = maxf(deal_glow, 0.85)

	func trigger_deal_land() -> void:
		deal_glow = 1.0
		trigger_land_settle()

	func setup(ctype: String, idx: int) -> void:
		card_type = ctype
		card_index = idx
		var brass := Props3D._make_std_mat(Color(0.70, 0.54, 0.25), 0.38, 0.76)
		var art_path := "res://assets/ui/card-peek.jpg" if ctype == "PEEK" else "res://assets/ui/card-swap.jpg"
		var art_tex := load(art_path) as Texture2D
		var face_mat := Props3D._make_std_mat(Color(0.76, 0.72, 0.66), 0.68, 0.04, art_tex)

		border_mesh = Props3D._add_box(self, Vector3(0.152, 0.006, 0.224), Vector3.ZERO, brass)
		face_mesh = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(0.142, 0.212)
		face_mesh.mesh = q
		face_mesh.position = Vector3(0, 0.0042, 0)
		face_mesh.material_override = face_mat
		add_child(face_mesh)

		# Ornate noir-crimson tarot back face so spinning / face-down dealt cards read richly from both sides!
		var back_tex := load("res://assets/branding/logo-crest-badge.jpg") as Texture2D
		var back_mat := Props3D._make_std_mat(Color(0.36, 0.14, 0.12), 0.52, 0.24, back_tex)
		back_mesh = MeshInstance3D.new()
		var bq := PlaneMesh.new()
		bq.size = Vector2(0.142, 0.212)
		back_mesh.mesh = bq
		back_mesh.position = Vector3(0, -0.0042, 0)
		back_mesh.rotation.x = PI
		back_mesh.material_override = back_mat
		add_child(back_mesh)

		# Diegetic floating key prompt ONLY shown when this card can actually be used on your turn!
		hint_lbl = Label3D.new()
		hint_lbl.font = UiAssets.get_game_font()
		hint_lbl.position = Vector3(0, 0.14, 0)
		hint_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hint_lbl.pixel_size = 0.0014
		hint_lbl.font_size = 20
		hint_lbl.outline_modulate = Color(0.02, 0.01, 0.005, 0.96)
		hint_lbl.outline_size = 10
		hint_lbl.visible = false
		add_child(hint_lbl)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.20, 0.06, 0.29)
		col.shape = shape
		col.position = Vector3(0, 0.02, 0)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "CARD")
		click_area.set_meta("card_type", ctype)
		add_child(click_area)

	func tick(dt: float) -> void:
		# Flat & muted when unavailable; gently tilted up when usable; snappy pop-arch & glow burst when flicked or dealt!
		var lift := 0.055 if armed else (0.024 if usable else 0.0)
		var tilt := 0.36 if armed else (0.20 if usable else 0.0)
		if hovered:
			lift += 0.018
			tilt += 0.14
		var roll := 0.0
		var skid_offset := Vector3.ZERO
		var yaw_offset := 0.0

		if flick_t > 0.0:
			flick_t = maxf(0.0, flick_t - dt)
			var u := 1.0 - (flick_t / 0.48)
			lift += sin(u * PI) * 0.135
			tilt += u * TAU
			roll = sin(u * PI * 2.0) * 0.26
		flick_burst = maxf(0.0, flick_burst - dt * 2.0)

		if _land_settle_t > 0.0:
			_land_settle_t = maxf(0.0, _land_settle_t - dt)
			var u := 1.0 - (_land_settle_t / 0.24)
			# Crisp 2-beat felt micro-bounce (1.2cm -> 0.3cm) + damped baize friction micro-skid
			var hop := 0.0
			if u < 0.56:
				hop = sin((u / 0.56) * PI) * 0.012
			else:
				hop = sin(((u - 0.56) / 0.44) * PI) * 0.003
			lift += hop
			var rem := 1.0 - u
			skid_offset = -_land_skid_dir * (rem * rem * 0.022)
			yaw_offset = _land_yaw_kick * rem * rem
			tilt += sin(u * PI) * 0.055 * rem

		if deal_glow > 0.0:
			deal_glow = maxf(0.0, deal_glow - dt * 1.15)
			if _land_settle_t <= 0.0:
				lift += sin(deal_glow * PI) * 0.014

		var sm := 1.0 - exp(-dt * (20.0 if (_land_settle_t > 0.0 or flick_t > 0.0) else 9.0))
		position = position.lerp(base_pos + skid_offset + Vector3(0, lift, 0), sm)
		if flick_t > 0.0:
			rotation.x = tilt
		else:
			rotation.x = lerpf(rotation.x, tilt, sm)
		if _base_yaw_captured:
			rotation.y = lerp_angle(rotation.y, _base_yaw + yaw_offset, sm)
		rotation.z = lerpf(rotation.z, roll, sm)

		var gleam := maxf(flick_burst, deal_glow)
		var fm := face_mesh.material_override as StandardMaterial3D
		if fm:
			var bright := (usable or armed or gleam > 0.02)
			var base_col := Color(0.95, 0.90, 0.82) if bright else Color(0.42, 0.39, 0.35)
			fm.albedo_color = base_col.lerp(Color(1.0, 0.98, 0.88), gleam * 0.72)
		var bm := border_mesh.material_override as StandardMaterial3D
		if bm:
			bm.emission_enabled = usable or armed or gleam > 0.02
			var burst_col := Color(0.98, 0.30, 0.24) if (armed or (flick_burst > 0.05 and card_type == "SWAP")) else Color(1.0, 0.86, 0.42)
			bm.emission = burst_col
			var base_e := 1.4 if armed else (0.55 if usable else 0.0)
			bm.emission_energy_multiplier = base_e + flick_burst * 3.6 + deal_glow * 2.4

		# Keep 3D table card purely diegetic (glow + gentle tilt); crisp tactical guidance lives in the 2D HUD card dock!
		hint_lbl.visible = false

static func build_whiskey_glass() -> Node3D:
	return _instantiate_glb("res://assets/models/props/whiskey_glass.glb")

static func build_ashtray() -> Node3D:
	return _instantiate_glb("res://assets/models/props/ashtray.glb")

static func build_liquor_bottle(idx: int) -> Node3D:
	var paths := [
		"res://assets/models/props/bottle_whiskey.glb",
		"res://assets/models/props/bottle_absinthe.glb",
		"res://assets/models/props/bottle_wine.glb",
	]
	return _instantiate_glb(paths[idx % paths.size()])

static var _cached_smoke_shader: Shader = null

static func make_cigar_smoke_material(mode: int = 0, density_val: float = 0.24, seed: float = 0.0, use_bb: bool = true) -> ShaderMaterial:
	if _cached_smoke_shader == null:
		if ResourceLoader.exists("res://shaders/cigar_smoke.gdshader"):
			_cached_smoke_shader = load("res://shaders/cigar_smoke.gdshader") as Shader
	var smat := ShaderMaterial.new()
	if _cached_smoke_shader != null:
		smat.shader = _cached_smoke_shader
	smat.set_shader_parameter("noise_tex", ProceduralTextures.make_seamless_smoke_noise_texture())
	smat.set_shader_parameter("smoke_mode", mode)
	smat.set_shader_parameter("use_billboard", use_bb)
	smat.set_shader_parameter("smoke_color_cool", Color(0.74, 0.78, 0.86))
	smat.set_shader_parameter("smoke_color_warm", Color(0.96, 0.82, 0.60))
	smat.set_shader_parameter("density", density_val)
	smat.set_shader_parameter("seed_offset", seed)
	smat.set_shader_parameter("scroll_speed", 0.44 if mode == 0 else 0.56)
	smat.set_shader_parameter("warp_strength", 0.88 if mode == 0 else 0.72)
	smat.set_shader_parameter("noise_scale", 3.1 if mode == 0 else 2.6)
	smat.set_shader_parameter("lantern_rim_strength", 0.78)
	return smat

## ---------- HAND-ROLLED LIT CIGAR WITH GLOWING EMBER, WARM LIGHT & RISING SMOKE WISP ----------
## Loads sculpted res://assets/models/props/lit_cigar.glb when present (with clean procedural fallback).
## Oriented along +Z: mouthpiece at -Z, finger-pinch center at (0,0,0), burning ember tip at +Z.
class LitCigarNode extends Node3D:
	var ember_mats: Array = []
	var ash_ring_mat: StandardMaterial3D = null
	var ember_light := OmniLight3D.new()
	var wisp_particles := GPUParticles3D.new()
	var ash_particles := GPUParticles3D.new()
	var drag_intensity := 0.0
	var _drag_cur := 0.0

	func setup() -> void:
		ember_mats.clear()
		var ember_pos := Vector3(0.0, 0.0, 0.071)
		var cigar_path := "res://assets/models/props/lit_cigar.glb"
		if ResourceLoader.exists(cigar_path):
			var glb := Props3D._instantiate_glb(cigar_path)
			add_child(glb)
			var ember_node := Props3D._find_named_node3d(glb, ["EmberTip", "Ember_Tip", "Ember", "CigarEmber"])
			if ember_node != null:
				ember_pos = Props3D._local_pos_in_ancestor(ember_node, glb)
				Props3D._collect_standard_materials(ember_node, ember_mats)
			else:
				var ab_info := Props3D._compute_local_aabb(glb, glb.transform.affine_inverse())
				if bool(ab_info["valid"]):
					var ab: AABB = ab_info["aabb"]
					ember_pos = Vector3(ab.position.x + ab.size.x * 0.5, ab.position.y + ab.size.y * 0.5, ab.end.z)
			# Fallback scan: if EmberTip is an Empty anchor (no child mesh), grab any emissive material on the GLB
			if ember_mats.is_empty():
				var all_mats: Array = []
				Props3D._collect_standard_materials(glb, all_mats)
				for m_raw in all_mats:
					var sm := m_raw as StandardMaterial3D
					if sm != null and (sm.emission_enabled or sm.resource_name.to_lower().contains("ember")):
						ember_mats.append(sm)
			# If still none, attach a subtle recessed incandescent ember core at ember_pos so inhale glow ALWAYS reads!
			if ember_mats.is_empty():
				var em_fallback := Props3D._make_std_mat(Color(1.0, 0.42, 0.10), 0.35, 0.0, null, Color(1.0, 0.36, 0.06), 2.4)
				var em_mesh := Props3D._add_sphere(self, 0.0062, ember_pos, em_fallback)
				em_mesh.scale = Vector3(1.0, 1.0, 0.65)
				ember_mats.append(em_fallback)
			else:
				for m_raw in ember_mats:
					var sm := m_raw as StandardMaterial3D
					if sm != null:
						sm.emission_enabled = true
		else:
			var tobacco_mat := Props3D._make_std_mat(Color(0.22, 0.125, 0.072), 0.84, 0.02)
			var wrapper_rib_mat := Props3D._make_std_mat(Color(0.18, 0.10, 0.058), 0.88, 0.02)
			var band_crimson := Props3D._make_std_mat(Color(0.62, 0.08, 0.08), 0.36, 0.18)
			var band_gold := Props3D._make_std_mat(Color(0.92, 0.74, 0.26), 0.22, 0.88)
			var ash_mat := Props3D._make_std_mat(Color(0.46, 0.44, 0.42), 0.96, 0.0)
			ash_ring_mat = Props3D._make_std_mat(Color(0.24, 0.12, 0.06), 0.90, 0.0, null, Color(0.95, 0.28, 0.05), 0.45)
			var ember_mat := Props3D._make_std_mat(Color(1.0, 0.42, 0.10), 0.35, 0.0, null, Color(1.0, 0.36, 0.06), 2.4)
			ember_mats.append(ember_mat)

			# Main rolled tobacco body (~0.114m body + ~0.014m ash/ember = ~0.128m total)
			var body := Props3D._add_cyl(self, 0.0094, 0.0086, 0.112, Vector3(0.0, 0.0, 0.002), tobacco_mat, 14)
			body.rotation.x = PI * 0.5

			# Rounded tapered mouthpiece tip at z = -0.055m
			var tip := Props3D._add_sphere(self, 0.0085, Vector3(0.0, 0.0, -0.054), tobacco_mat)
			tip.scale = Vector3(1.0, 1.0, 0.78)

			# Subtle rolled leaf seam rings for closeup tactile detail
			for rz in [-0.036, 0.012, 0.034]:
				var seam := Props3D._add_cyl(self, 0.0096, 0.0096, 0.004, Vector3(0.0, 0.0, rz), wrapper_rib_mat, 14)
				seam.rotation.x = PI * 0.5

			# Ornate crimson & metallic gold cigar band near grip zone
			var band := Props3D._add_cyl(self, 0.0099, 0.0099, 0.016, Vector3(0.0, 0.0, -0.020), band_crimson, 16)
			band.rotation.x = PI * 0.5
			for gz in [-0.028, -0.012]:
				var trim := Props3D._add_cyl(self, 0.0102, 0.0102, 0.0028, Vector3(0.0, 0.0, gz), band_gold, 16)
				trim.rotation.x = PI * 0.5
			var crest := Props3D._add_sphere(self, 0.0046, Vector3(0.0, 0.0085, -0.020), band_gold)
			crest.scale = Vector3(1.15, 0.35, 1.35)

			# Charred hot collar between tobacco and ash
			var char_ring := Props3D._add_cyl(self, 0.0093, 0.0095, 0.006, Vector3(0.0, 0.0, 0.059), ash_ring_mat, 14)
			char_ring.rotation.x = PI * 0.5

			# Flaky gray ash cone at front
			var ash := Props3D._add_cyl(self, 0.0074, 0.0091, 0.011, Vector3(0.0, 0.0, 0.066), ash_mat, 12)
			ash.rotation.x = PI * 0.5

			# Glowing orange-red ember dome pulsing at tip
			var ember := Props3D._add_sphere(self, 0.0072, ember_pos, ember_mat)
			ember.scale = Vector3(1.0, 1.0, 0.72)

		# Warm ember point light casting subtle fiery orange glint onto leather glove / snout
		ember_light.position = ember_pos + Vector3(0.0, 0.0, 0.008)
		ember_light.light_color = Color(1.0, 0.42, 0.10)
		ember_light.omni_range = 0.52
		ember_light.light_energy = 0.18
		ember_light.shadow_enabled = false
		ember_light.light_volumetric_fog_energy = 0.0
		add_child(ember_light)

		# Lightweight rising world-space smoke wisp trailing lazily from the ember tip (texture-driven shader!)
		wisp_particles.position = ember_pos + Vector3(0.0, 0.004, 0.002)
		wisp_particles.amount = 6
		wisp_particles.lifetime = 1.85
		wisp_particles.local_coords = false
		wisp_particles.emitting = true

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.0038
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 14.0
		pm.initial_velocity_min = 0.042
		pm.initial_velocity_max = 0.095
		pm.gravity = Vector3(0.014, 0.11, 0.006)
		pm.damping_min = 0.25
		pm.damping_max = 0.55
		pm.scale_min = 0.52
		pm.scale_max = 1.48
		pm.angle_min = -180.0
		pm.angle_max = 180.0

		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.20, 0.68, 1.0])
		grad.colors = PackedColorArray([
			Color(0.84, 0.86, 0.90, 0.0),
			Color(0.84, 0.86, 0.90, 0.88),
			Color(0.76, 0.80, 0.86, 0.45),
			Color(0.70, 0.74, 0.82, 0.0),
		])
		var gtex := GradientTexture1D.new()
		gtex.gradient = grad
		pm.color_ramp = gtex
		wisp_particles.process_material = pm

		var wq := QuadMesh.new()
		wq.size = Vector2(0.058, 0.068)
		wq.material = Props3D.make_cigar_smoke_material(0, 0.21, 1.7, true)
		wisp_particles.draw_pass_1 = wq
		add_child(wisp_particles)

		# Subtle falling ash & ember sparks triggered on suave ash-flick!
		ash_particles.position = ember_pos
		ash_particles.one_shot = true
		ash_particles.emitting = false
		ash_particles.explosiveness = 0.92
		ash_particles.amount = 10
		ash_particles.lifetime = 0.75
		ash_particles.local_coords = false
		var apm := ParticleProcessMaterial.new()
		apm.direction = Vector3(0.1, -0.6, 0.3).normalized()
		apm.spread = 42.0
		apm.initial_velocity_min = 0.14
		apm.initial_velocity_max = 0.34
		apm.gravity = Vector3(0.0, -1.65, 0.0)
		apm.scale_min = 0.6
		apm.scale_max = 1.25
		ash_particles.process_material = apm
		var aq := QuadMesh.new()
		aq.size = Vector2(0.007, 0.007)
		var amat := StandardMaterial3D.new()
		amat.albedo_color = Color(1.0, 0.56, 0.18, 0.95)
		amat.emission_enabled = true
		amat.emission = Color(1.0, 0.46, 0.12)
		amat.emission_energy_multiplier = 4.2
		amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		amat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		aq.material = amat
		ash_particles.draw_pass_1 = aq
		add_child(ash_particles)

	func trigger_ash_flick() -> void:
		ash_particles.restart()
		ash_particles.emitting = true

	func set_inhale(intensity: float) -> void:
		drag_intensity = clampf(intensity, 0.0, 1.0)

	func set_drag_intensity(intensity: float) -> void:
		set_inhale(intensity)

	func set_emitting(active: bool) -> void:
		wisp_particles.emitting = active

	func tick(dt: float, elapsed: float) -> void:
		var spd := 8.5 if drag_intensity > _drag_cur else 3.8
		_drag_cur = lerpf(_drag_cur, drag_intensity, 1.0 - exp(-dt * spd))
		# Soft organic ember breath (no spastic strobing!)
		var ember_breath := sin(elapsed * 4.2) * 0.10 + cos(elapsed * 7.1) * 0.05
		var e_col := Color(1.0, 0.34, 0.05).lerp(Color(1.0, 0.64, 0.18), _drag_cur)
		var e_energy := lerpf(2.2, 9.6, _drag_cur) + ember_breath * (0.35 + _drag_cur * 1.1)
		for m_raw in ember_mats:
			var em := m_raw as StandardMaterial3D
			if em != null:
				em.emission_enabled = true
				em.emission = e_col
				em.albedo_color = e_col
				em.emission_energy_multiplier = e_energy
		if ash_ring_mat != null:
			ash_ring_mat.emission_energy_multiplier = lerpf(0.35, 3.0, _drag_cur) + maxf(0.0, ember_breath) * 0.3
		ember_light.light_energy = lerpf(0.16, 1.15, _drag_cur) + ember_breath * 0.05

static func build_lit_cigar() -> LitCigarNode:
	var c := LitCigarNode.new()
	c.setup()
	return c

static func _set_coaster_visible(glass_node: Node, vis: bool) -> void:
	if glass_node == null:
		return
	var coaster := _find_named_node3d(glass_node, ["BrassCoaster", "Coaster", "GlassCoaster"])
	if coaster != null:
		coaster.visible = vis

static var _fp_arm_shared_mats: Dictionary = {}

static func _lift_fp_arm_visibility(arm_root: Node) -> void:
	_apply_shared_fp_arm_mats(arm_root)

static func _apply_shared_fp_arm_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var key := mat.resource_name
					if not key.is_empty() and _fp_arm_shared_mats.has(key):
						mi.set_surface_override_material(s, _fp_arm_shared_mats[key])
					else:
						var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						# Gently lift dark leather/sleeve readability in candlelit Noir speakeasy without washing out PBR contrast
						sm.rim_enabled = true
						sm.rim = 0.42
						sm.rim_tint = 0.55
						sm.albedo_color = sm.albedo_color.lerp(Color(0.95, 0.86, 0.72), 0.14)
						if not key.is_empty():
							_fp_arm_shared_mats[key] = sm
						mi.set_surface_override_material(s, sm)
	for ch in node.get_children():
		_apply_shared_fp_arm_mats(ch)

static func build_fp_cheat_card(ctype: String) -> Node3D:
	var root := Node3D.new()
	var is_peek := (ctype == "PEEK")
	var accent := Color(1.0, 0.84, 0.34) if is_peek else Color(0.96, 0.26, 0.22)
	var border_mat := _make_std_mat(Color(0.90, 0.72, 0.30), 0.22, 0.88, null, accent, 0.75)
	_add_box(root, Vector3(0.088, 0.132, 0.004), Vector3.ZERO, border_mat)

	var tex_path := "res://assets/cards/card-peek.jpg" if is_peek else "res://assets/cards/card-swap.jpg"
	var art_tex: Texture2D = null
	if ResourceLoader.exists(tex_path):
		art_tex = load(tex_path) as Texture2D
	var face_mat := _make_std_mat(Color(0.98, 0.94, 0.86), 0.32, 0.08, art_tex, accent, 0.28)
	var f_quad := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.080, 0.122)
	f_quad.mesh = fq
	f_quad.position = Vector3(0.0, 0.0, 0.0024)
	f_quad.material_override = face_mat
	root.add_child(f_quad)

	var back_mat := _make_std_mat(Color(0.18, 0.06, 0.07), 0.45, 0.28, null, Color(0.75, 0.54, 0.18), 0.16)
	var b_quad := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(0.080, 0.122)
	b_quad.mesh = bq
	b_quad.position = Vector3(0.0, 0.0, -0.0024)
	b_quad.rotation.y = PI
	b_quad.material_override = back_mat
	root.add_child(b_quad)
	return root

## First-Person Sculpted Drink Arm: loads res://assets/models/rigged/fp_drink_arm.glb and mounts
## the cut-crystal whiskey_glass.glb directly inside its GlassMount anchor (safe standalone fallback if GLB not landed yet).
static func build_fp_drink_arm() -> Dictionary:
	var root := Node3D.new()
	var glass := build_whiskey_glass()
	_set_coaster_visible(glass, false)
	var arm_path := "res://assets/models/rigged/fp_drink_arm.glb"
	if ResourceLoader.exists(arm_path):
		var fp_arm := _instantiate_glb(arm_path)
		_lift_fp_arm_visibility(fp_arm)
		# Match fp_revolver_arm.glb frame: sleeve extends to glTF -Z -> rotate Y by PI so sleeve extends to +Z (off-camera right shoulder)
		fp_arm.rotation.y = PI
		fp_arm.scale = Vector3(0.84, 0.84, 0.84)
		root.add_child(fp_arm)
		var mount := _find_named_node3d(fp_arm, ["GlassMount", "DrinkMount", "TumblerMount", "HandSocket"])
		if mount != null:
			mount.add_child(glass)
			glass.position = Vector3.ZERO
			glass.rotation = Vector3.ZERO
			glass.scale = Vector3.ONE
		else:
			glass.position = Vector3(0.0, -0.042, 0.0)
			root.add_child(glass)
		return {"root": root, "arm": fp_arm, "glass": glass, "has_arm": true, "mount": mount}
	# Safe standalone glass fallback when fp_drink_arm.glb has not landed yet
	glass.position = Vector3(0.0, -0.045, 0.0)
	glass.scale = Vector3(0.88, 0.88, 0.88)
	root.add_child(glass)
	return {"root": root, "arm": null, "glass": glass, "has_arm": false, "mount": null}

## First-Person Sculpted Cigar Arm: loads res://assets/models/rigged/fp_cigar_arm.glb and mounts
## lit_cigar.glb inside its CigarMount V-pinch anchor (replaces procedural hand automatically once landed!).
static func build_fp_cigar_hand() -> Dictionary:
	var root := Node3D.new()
	var cigar := build_lit_cigar()
	var arm_path := "res://assets/models/rigged/fp_cigar_arm.glb"
	if ResourceLoader.exists(arm_path):
		var fp_arm := _instantiate_glb(arm_path)
		_lift_fp_arm_visibility(fp_arm)
		# Match fp_revolver_arm.glb frame: sleeve extends to glTF -Z -> rotate Y by PI so sleeve extends to +Z (off-camera right shoulder)
		fp_arm.rotation.y = PI
		fp_arm.scale = Vector3(0.84, 0.84, 0.84)
		root.add_child(fp_arm)
		var mount := _find_named_node3d(fp_arm, ["CigarMount", "SmokeMount", "HandSocket"])
		if mount != null:
			mount.add_child(cigar)
			cigar.position = Vector3.ZERO
			cigar.rotation = Vector3.ZERO
			cigar.scale = Vector3.ONE
		else:
			cigar.position = Vector3(-0.006, 0.010, -0.064)
			root.add_child(cigar)
		return {"root": root, "arm": fp_arm, "cigar": cigar, "has_arm": true, "mount": mount}

	# Procedural gloved hand fallback (used only if fp_cigar_arm.glb is not yet on disk)
	var sleeve_mat := _make_std_mat(Color(0.14, 0.11, 0.09), 0.82, 0.04)
	var cuff_mat := _make_std_mat(Color(0.86, 0.82, 0.74), 0.72, 0.02)
	var brass_mat := _make_std_mat(Color(0.88, 0.70, 0.26), 0.24, 0.88)
	var glove_mat := _make_std_mat(Color(0.12, 0.095, 0.085), 0.56, 0.08)

	var sleeve := _add_cyl(root, 0.044, 0.054, 0.34, Vector3(0.024, -0.055, 0.215), sleeve_mat, 16)
	sleeve.rotation = Vector3(1.28, 0.12, -0.14)

	var cuff := _add_cyl(root, 0.036, 0.039, 0.048, Vector3(0.008, -0.018, 0.068), cuff_mat, 16)
	cuff.rotation = Vector3(1.26, 0.08, -0.10)
	_add_sphere(root, 0.007, Vector3(0.044, -0.020, 0.068), brass_mat)

	var palm := _add_box(root, Vector3(0.064, 0.036, 0.076), Vector3(0.0, -0.004, 0.012), glove_mat)
	palm.rotation = Vector3(0.14, 0.06, -0.22)
	var knuckle_pad := _add_sphere(root, 0.034, Vector3(0.0, -0.002, -0.020), glove_mat)
	knuckle_pad.scale = Vector3(1.05, 0.56, 0.78)

	var idx_f := _add_cyl(root, 0.0085, 0.010, 0.066, Vector3(-0.014, 0.008, -0.054), glove_mat, 12)
	idx_f.rotation = Vector3(1.42, 0.14, 0.16)
	var mid_f := _add_cyl(root, 0.0085, 0.010, 0.068, Vector3(0.006, 0.005, -0.056), glove_mat, 12)
	mid_f.rotation = Vector3(1.46, -0.04, 0.06)

	var ring_f := _add_cyl(root, 0.008, 0.009, 0.044, Vector3(0.022, -0.014, -0.032), glove_mat, 10)
	ring_f.rotation = Vector3(2.25, -0.10, -0.15)
	var pinky_f := _add_cyl(root, 0.007, 0.008, 0.036, Vector3(0.032, -0.020, -0.022), glove_mat, 10)
	pinky_f.rotation = Vector3(2.35, -0.16, -0.22)

	var thumb := _add_cyl(root, 0.010, 0.0115, 0.052, Vector3(-0.034, -0.006, -0.016), glove_mat, 12)
	thumb.rotation = Vector3(1.22, -0.45, 0.35)

	cigar.position = Vector3(-0.006, 0.010, -0.064)
	cigar.rotation = Vector3(0.08, -0.68, 0.06)
	cigar.scale = Vector3(1.16, 1.16, 1.16)
	root.add_child(cigar)

	return {"root": root, "arm": null, "cigar": cigar, "has_arm": false, "mount": null}

## ---------- GLEAMING 1920s EMBOSSED GOLD MEDALLION COIN FOR [5] COIN FLIP EMOTE ----------
static func build_gold_coin(with_trail_glint := false) -> Node3D:
	var root := Node3D.new()
	var coin_path := "res://assets/models/props/gold_coin.glb"
	if ResourceLoader.exists(coin_path):
		var glb := _instantiate_glb(coin_path)
		root.add_child(glb)
		var mats: Array = []
		_collect_standard_materials(glb, mats)
		for m_raw in mats:
			var sm := m_raw as StandardMaterial3D
			if sm != null:
				sm.metallic = maxf(sm.metallic, 0.90)
				sm.roughness = minf(sm.roughness, 0.24)
				sm.emission_enabled = true
				sm.emission = Color(1.0, 0.80, 0.24)
				sm.emission_energy_multiplier = 0.18 if with_trail_glint else 0.06
	else:
		var gold_mat := _make_std_mat(Color(1.0, 0.84, 0.28), 0.14, 0.96, null, Color(1.0, 0.78, 0.20), 0.42)
		var rim_mat := _make_std_mat(Color(0.94, 0.74, 0.22), 0.20, 0.94, null, Color(0.92, 0.68, 0.14), 0.24)
		_add_cyl(root, 0.022, 0.022, 0.0056, Vector3.ZERO, gold_mat, 24)
		var rim := _add_torus(root, 0.0185, 0.023, Vector3.ZERO, rim_mat)
		rim.scale = Vector3(1.0, 0.55, 1.0)
		_add_cyl(root, 0.014, 0.014, 0.0064, Vector3.ZERO, rim_mat, 16)

	var glint := OmniLight3D.new()
	glint.light_color = Color(1.0, 0.86, 0.38)
	glint.omni_range = 0.72 if with_trail_glint else 0.48
	glint.light_energy = 0.90 if with_trail_glint else 0.36
	glint.shadow_enabled = false
	glint.light_volumetric_fog_energy = 0.0
	root.add_child(glint)

	if with_trail_glint:
		# Subtle golden specular sparkle trail catching the pendant lamp while coin spins in mid-air!
		var sparkles := GPUParticles3D.new()
		sparkles.amount = 14
		sparkles.lifetime = 0.36
		sparkles.local_coords = false
		sparkles.emitting = true
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.016
		pm.direction = Vector3(0.0, -1.0, 0.0)
		pm.spread = 48.0
		pm.initial_velocity_min = 0.04
		pm.initial_velocity_max = 0.16
		pm.gravity = Vector3(0.0, -0.35, 0.0)
		pm.scale_min = 0.45
		pm.scale_max = 1.05
		sparkles.process_material = pm
		var sq := QuadMesh.new()
		sq.size = Vector2(0.016, 0.016)
		var smat := StandardMaterial3D.new()
		smat.albedo_texture = ProceduralTextures.make_soft_circle_texture(Color(1.0, 0.92, 0.52, 0.95))
		smat.albedo_color = Color(1.0, 0.86, 0.34, 0.88)
		smat.emission_enabled = true
		smat.emission = Color(1.0, 0.80, 0.24)
		smat.emission_energy_multiplier = 3.8
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sq.material = smat
		sparkles.draw_pass_1 = sq
		root.add_child(sparkles)
	return root

## ---------- FIRST-PERSON SCULPTED POINTING ARM (FOR [3] SLAM_POINT & [4] LAUGH MOCKING SLAP) ----------
static func build_fp_point_arm() -> Dictionary:
	var root := Node3D.new()
	var arm_path := "res://assets/models/rigged/fp_point_arm.glb"
	if ResourceLoader.exists(arm_path):
		var fp_arm := _instantiate_glb(arm_path)
		_lift_fp_arm_visibility(fp_arm)
		# Match fp_drink_arm/fp_cigar_arm frame: sleeve extends to glTF -Z -> rotate Y by PI so fingers point along -Z forward!
		fp_arm.rotation.y = PI
		fp_arm.scale = Vector3(0.84, 0.84, 0.84)
		root.add_child(fp_arm)
		var tip := _find_named_node3d(fp_arm, ["IndexTip", "Index_Tip", "PointTip", "FingerTip"])
		return {"root": root, "arm": fp_arm, "index_tip": tip, "has_arm": true}
	var fb := build_fp_emote_hand()
	return {"root": fb["root"], "arm": null, "index_tip": null, "has_arm": false, "fallback": fb}

## ---------- FIRST-PERSON SCULPTED COIN-FLIP ARM (FOR [5] COIN_FLIP) ----------
static func build_fp_coin_arm() -> Dictionary:
	var root := Node3D.new()
	var held_coin := build_gold_coin(false)
	var arm_path := "res://assets/models/rigged/fp_coin_arm.glb"
	if ResourceLoader.exists(arm_path):
		var fp_arm := _instantiate_glb(arm_path)
		_lift_fp_arm_visibility(fp_arm)
		# Match fp_drink_arm/fp_cigar_arm frame: sleeve extends to glTF -Z -> rotate Y by PI so palm faces forward/up cleanly!
		fp_arm.rotation.y = PI
		fp_arm.scale = Vector3(0.84, 0.84, 0.84)
		root.add_child(fp_arm)
		var mount := _find_named_node3d(fp_arm, ["CoinMount", "Coin_Mount", "PalmMount", "HandSocket"])
		if mount != null:
			mount.add_child(held_coin)
			held_coin.position = Vector3.ZERO
			held_coin.rotation = Vector3.ZERO
			held_coin.scale = Vector3.ONE
		else:
			mount = Node3D.new()
			mount.position = Vector3(-0.012, 0.028, -0.042)
			root.add_child(mount)
			mount.add_child(held_coin)
		held_coin.visible = false
		return {"root": root, "arm": fp_arm, "coin_mount": mount, "held_coin": held_coin, "has_arm": true}
	var fb := build_fp_emote_hand()
	var fb_mount: Node3D = fb["coin_mount"]
	fb_mount.add_child(held_coin)
	held_coin.visible = false
	return {"root": fb["root"], "arm": null, "coin_mount": fb_mount, "held_coin": held_coin, "has_arm": false, "fallback": fb}

## ---------- FIRST-PERSON GLOVED SOCIAL EMOTE HAND (PROCEDURAL FALLBACK) ----------
static func build_fp_emote_hand() -> Dictionary:
	var root := Node3D.new()
	var sleeve_mat := _make_std_mat(Color(0.11, 0.115, 0.13), 0.84, 0.04)
	var cuff_mat := _make_std_mat(Color(0.88, 0.85, 0.79), 0.78, 0.02)
	var brass_mat := _make_std_mat(Color(0.88, 0.68, 0.26), 0.20, 0.92)
	var glove_mat := _make_std_mat(Color(0.145, 0.068, 0.036), 0.46, 0.08)

	var sleeve := _add_cyl(root, 0.046, 0.058, 0.42, Vector3(0.028, -0.052, 0.255), sleeve_mat, 16)
	sleeve.rotation = Vector3(1.42, 0.10, -0.10)

	var cuff := _add_cyl(root, 0.037, 0.040, 0.050, Vector3(0.008, -0.016, 0.070), cuff_mat, 16)
	cuff.rotation = Vector3(1.42, 0.06, -0.06)
	_add_sphere(root, 0.0075, Vector3(0.046, -0.016, 0.070), brass_mat)

	var palm := _add_box(root, Vector3(0.068, 0.036, 0.080), Vector3(0.0, -0.002, 0.008), glove_mat)
	palm.rotation = Vector3(0.06, 0.02, -0.08)
	var kn := _add_sphere(root, 0.034, Vector3(0.0, 0.0, -0.026), glove_mat)
	kn.scale = Vector3(1.06, 0.56, 0.78)

	# Articulated index finger pivot (straight out for pointing, curled for fist slam!)
	var idx_pivot := Node3D.new()
	idx_pivot.position = Vector3(-0.022, 0.004, -0.032)
	root.add_child(idx_pivot)
	var idx_f := _add_cyl(idx_pivot, 0.0084, 0.0102, 0.078, Vector3(0.0, 0.0, -0.038), glove_mat, 12)
	idx_f.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_add_sphere(idx_pivot, 0.0084, Vector3(0.0, 0.0, -0.076), glove_mat)

	# Middle / ring / pinky group pivot (curls cleanly into palm for fist or point, opens for coin catch!)
	var curled_pivot := Node3D.new()
	curled_pivot.position = Vector3(0.010, -0.002, -0.030)
	root.add_child(curled_pivot)
	for fi in range(3):
		var fx := -0.010 + float(fi) * 0.018
		var flen := 0.068 - float(fi) * 0.009
		var fmesh := _add_cyl(curled_pivot, 0.0076, 0.0094, flen, Vector3(fx, -0.004 * float(fi), -flen * 0.48), glove_mat, 10)
		fmesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)

	# Thumb pivot
	var thumb_pivot := Node3D.new()
	thumb_pivot.position = Vector3(-0.034, 0.002, -0.004)
	root.add_child(thumb_pivot)
	var thumb_m := _add_cyl(thumb_pivot, 0.0094, 0.0114, 0.056, Vector3(-0.010, 0.004, -0.024), glove_mat, 12)
	thumb_m.rotation = Vector3(1.25, -0.40, 0.30)

	var coin_mount := Node3D.new()
	coin_mount.position = Vector3(-0.012, 0.028, -0.042)
	root.add_child(coin_mount)

	return {
		"root": root,
		"idx_pivot": idx_pivot,
		"curled_pivot": curled_pivot,
		"thumb_pivot": thumb_pivot,
		"coin_mount": coin_mount,
	}
