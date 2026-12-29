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
	var sc := load(path) as PackedScene
	if sc != null:
		var inst := sc.instantiate()
		if inst is Node3D:
			return inst as Node3D
	return Node3D.new()

## ---------- BLENDER MYSTERY BOX (with articulated LidPivot + 4 glowing interior props) ----------
class MysteryBoxNode extends Node3D:
	var lid_pivot: Node3D = null
	var inner_light := OmniLight3D.new()
	var item_nodes: Dictionary = {}
	var spark_mesh: MeshInstance3D
	var hover_ring: MeshInstance3D
	var click_area := Area3D.new()

	var target_pos := Vector3.ZERO
	var target_yaw := 0.0
	var target_lid_rad := 0.0
	var current_item := "GOLD"
	var reveal_pulse := 0.0
	var hovered := false

	func setup(_wood_tex: Texture2D = null) -> void:
		var glb := Props3D._instantiate_glb("res://assets/models/props/mystery_box.glb")
		add_child(glb)
		var found := glb.find_child("LidPivot", true, false)
		if found is Node3D:
			lid_pivot = found as Node3D

		var brass := Props3D._make_std_mat(Color(0.84, 0.64, 0.25), 0.30, 0.88)

		# Subtle hover halo ring on tabletop
		hover_ring = Props3D._add_torus(self, 0.25, 0.285, Vector3(0, 0.008, 0), Props3D._make_std_mat(Color(1.0, 0.84, 0.42), 0.2, 0.2, null, Color(1.0, 0.8, 0.35), 2.2))
		hover_ring.visible = false

		# Clickable Area3D collider for direct mouse interaction
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.50, 0.28, 0.40)
		col.shape = shape
		col.position = Vector3(0, 0.14, 0)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "BOX")
		add_child(click_area)

		# Interior dramatic glow
		inner_light.position = Vector3(0, 0.20, 0)
		inner_light.omni_range = 1.9
		inner_light.light_energy = 0.0
		add_child(inner_light)

		# --- 4 Swappable Interior Item Props tucked neatly inside hollow velvet cavity ---
		var gold_grp := Node3D.new()
		var gold_mat := Props3D._make_std_mat(Color(1.0, 0.82, 0.28), 0.18, 0.94, null, Color(0.95, 0.68, 0.12), 0.70)
		for i in range(7):
			Props3D._add_cyl(gold_grp, 0.040, 0.040, 0.016, Vector3(((i % 3) - 1) * 0.075, 0.068 + (i / 3) * 0.020, (((i * 5) % 3) - 1) * 0.036), gold_mat, 14)
		var bar := Props3D._add_box(gold_grp, Vector3(0.15, 0.052, 0.075), Vector3(0, 0.09, 0), gold_mat)
		bar.rotation.y = 0.22
		add_child(gold_grp)
		item_nodes["GOLD"] = gold_grp

		var bomb_grp := Node3D.new()
		var iron := Props3D._make_std_mat(Color(0.11, 0.12, 0.15), 0.32, 0.78)
		Props3D._add_sphere(bomb_grp, 0.072, Vector3(0, 0.105, 0), iron)
		Props3D._add_cyl(bomb_grp, 0.022, 0.030, 0.030, Vector3(0, 0.178, 0), brass, 12)
		var fuse := Props3D._add_cyl(bomb_grp, 0.007, 0.007, 0.062, Vector3(0.020, 0.212, 0), Props3D._make_std_mat(Color(0.8, 0.68, 0.48), 0.9), 8)
		fuse.rotation.z = -0.42
		spark_mesh = Props3D._add_sphere(bomb_grp, 0.020, Vector3(0.042, 0.240, 0), Props3D._make_std_mat(Color(1.0, 0.55, 0.12), 0.2, 0.0, null, Color(1.0, 0.45, 0.08), 5.0))
		add_child(bomb_grp)
		item_nodes["BOMB"] = bomb_grp

		var snipe_grp := Node3D.new()
		var crim := Props3D._make_std_mat(Color(0.95, 0.24, 0.24), 0.24, 0.7, null, Color(0.95, 0.15, 0.15), 2.2)
		Props3D._add_torus(snipe_grp, 0.064, 0.084, Vector3(0, 0.135, 0), crim)
		Props3D._add_box(snipe_grp, Vector3(0.19, 0.014, 0.014), Vector3(0, 0.135, 0), crim)
		Props3D._add_box(snipe_grp, Vector3(0.014, 0.014, 0.19), Vector3(0, 0.135, 0), crim)
		add_child(snipe_grp)
		item_nodes["SNIPE"] = snipe_grp

		var robin_grp := Node3D.new()
		var em := Props3D._make_std_mat(Color(0.18, 0.85, 0.48), 0.3, 0.4, null, Color(0.12, 0.78, 0.4), 1.4)
		var sack := Props3D._add_sphere(robin_grp, 0.082, Vector3(0, 0.125, 0), em)
		sack.scale = Vector3(1.0, 1.15, 0.9)
		Props3D._add_torus(robin_grp, 0.032, 0.048, Vector3(0, 0.195, 0), gold_mat)
		add_child(robin_grp)
		item_nodes["ROBIN_HOOD"] = robin_grp

		set_item("GOLD")

	func set_item(item: String) -> void:
		current_item = item
		for k in item_nodes.keys():
			item_nodes[k].visible = (k == item)

	func slide_to(pos: Vector3, yaw: float = 0.0) -> void:
		target_pos = pos
		target_yaw = yaw

	func set_lid_mode(mode: String) -> void:
		if mode == "closed":
			target_lid_rad = 0.0
		elif mode == "peek":
			target_lid_rad = -0.58
		else:
			target_lid_rad = -1.75
			reveal_pulse = 1.0

	func tick(dt: float, elapsed: float) -> void:
		var s := 1.0 - exp(-dt * 7.5)
		position = position.lerp(target_pos, s)
		rotation.y = lerp_angle(rotation.y, target_yaw, s)
		var lid_ang := 0.0
		if lid_pivot != null:
			lid_pivot.rotation.x = lerpf(lid_pivot.rotation.x, target_lid_rad, 1.0 - exp(-dt * 9.0))
			lid_ang = lid_pivot.rotation.x
		hover_ring.visible = hovered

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
		inner_light.light_energy = open_f * (2.2 + sin(elapsed * 9.0) * 0.35 + reveal_pulse * 2.0)

		if spark_mesh:
			var sc := 0.85 + sin(elapsed * 28.0) * 0.35
			spark_mesh.scale = Vector3(sc, sc, sc)
		if item_nodes.has("SNIPE"):
			item_nodes["SNIPE"].rotation.y = elapsed * 2.2
		if item_nodes.has("ROBIN_HOOD"):
			item_nodes["ROBIN_HOOD"].position.y = sin(elapsed * 4.0) * 0.015

## ---------- BLENDER 6-SHOT REVOLVER (articulated Cylinder + Hammer + Muzzle Flash) ----------
class RevolverNode extends Node3D:
	var model_root := Node3D.new()
	var cylinder_node: Node3D = null
	var hammer_node: Node3D = null
	var muzzle_flash: MeshInstance3D
	var muzzle_light := OmniLight3D.new()
	var click_area := Area3D.new()
	var hover_ring: MeshInstance3D

	var spin_vel := 0.0
	var recoil := 0.0
	var flash_timer := 0.0
	var hammer_ang := 0.0
	var hovered := false

	func setup() -> void:
		add_child(model_root)
		var glb := Props3D._instantiate_glb("res://assets/models/props/revolver.glb")
		# Slightly compact hand-prop scale (0.78x of 0.53m = 0.41m classic heavy Colt)
		glb.scale = Vector3(0.78, 0.78, 0.78)
		model_root.add_child(glb)

		var c := glb.find_child("Cylinder", true, false)
		if c is Node3D:
			cylinder_node = c as Node3D
		var h := glb.find_child("Hammer", true, false)
		if h is Node3D:
			hammer_node = h as Node3D

		muzzle_flash = Props3D._add_sphere(model_root, 0.075, Vector3(0, 0.045, 0.30), Props3D._make_std_mat(Color(1.0, 0.72, 0.22), 0.1, 0.0, null, Color(1.0, 0.65, 0.15), 8.0))
		muzzle_flash.visible = false
		muzzle_light.position = Vector3(0, 0.05, 0.31)
		muzzle_light.light_color = Color(1.0, 0.6, 0.18)
		muzzle_light.omni_range = 4.5
		muzzle_light.light_energy = 0.0
		model_root.add_child(muzzle_light)

		hover_ring = Props3D._add_torus(self, 0.14, 0.165, Vector3(0, -0.04, 0.08), Props3D._make_std_mat(Color(1.0, 0.32, 0.28), 0.2, 0.2, null, Color(1.0, 0.22, 0.18), 3.0))
		hover_ring.visible = false

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.16, 0.24, 0.48)
		col.shape = shape
		col.position = Vector3(0, 0.0, 0.06)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "REVOLVER")
		add_child(click_area)

	func spin() -> void:
		spin_vel = 22.0

	func trigger_click() -> void:
		hammer_ang = -0.68
		recoil = 0.16

	func trigger_bang() -> void:
		hammer_ang = -0.84
		recoil = 0.75
		flash_timer = 0.20

	func tick(dt: float) -> void:
		hover_ring.visible = hovered
		if spin_vel > 0.05 and cylinder_node != null:
			cylinder_node.rotation.z += spin_vel * dt
			spin_vel *= exp(-dt * 3.8)
		hammer_ang = lerpf(hammer_ang, 0.0, 1.0 - exp(-dt * 12.0))
		if hammer_node != null:
			hammer_node.rotation.x = hammer_ang
		recoil = lerpf(recoil, 0.0, 1.0 - exp(-dt * 9.0))
		model_root.rotation.x = -recoil * 0.6

		if flash_timer > 0.0:
			flash_timer -= dt
			muzzle_flash.visible = true
			var s := 0.8 + flash_timer * 4.5
			muzzle_flash.scale = Vector3(s, s, s)
			muzzle_light.light_energy = 10.0 * (flash_timer / 0.20)
		else:
			muzzle_flash.visible = false
			muzzle_light.light_energy = 0.0

## ---------- DYNAMIC CHIP STACK ----------
class ChipStackNode extends Node3D:
	var chips: Array[MeshInstance3D] = []

	func setup(crest_tex: Texture2D = null) -> void:
		var mats := [
			Props3D._make_std_mat(Color(0.78, 0.16, 0.20), 0.35, 0.25),
			Props3D._make_std_mat(Color(0.90, 0.71, 0.28), 0.24, 0.78, crest_tex),
			Props3D._make_std_mat(Color(0.15, 0.16, 0.20), 0.38, 0.30),
		]
		for i in range(24):
			var stack_i := i / 8
			var level := i % 8
			var ang := float(stack_i - 1) * 1.05
			var pos := Vector3(sin(ang) * 0.145, 0.009 + level * 0.019, cos(ang) * 0.08 - 0.05)
			var m := Props3D._add_cyl(self, 0.062, 0.062, 0.017, pos, mats[stack_i % 3], 18)
			chips.append(m)

	func set_amount(amount: int) -> void:
		var count: int = clampi(int(ceil(float(amount) / 110.0)), 0, chips.size())
		for i in range(chips.size()):
			chips[i].visible = i < count

## ---------- PHYSICAL 3D ILLUSTRATED TAROT CHEAT CARD ON TABLE ----------
class TableCardNode extends Node3D:
	var card_type := "PEEK"
	var card_index := 0
	var click_area := Area3D.new()
	var border_mesh: MeshInstance3D
	var base_pos := Vector3.ZERO
	var hovered := false
	var usable := false
	var armed := false

	func setup(ctype: String, idx: int) -> void:
		card_type = ctype
		card_index = idx
		var brass := Props3D._make_std_mat(Color(0.86, 0.66, 0.28), 0.28, 0.85)
		var art_path := "res://assets/ui/card-peek.jpg" if ctype == "PEEK" else "res://assets/ui/card-swap.jpg"
		var art_tex := load(art_path) as Texture2D
		var face_mat := Props3D._make_std_mat(Color(1.0, 1.0, 1.0), 0.42, 0.08, art_tex)

		border_mesh = Props3D._add_box(self, Vector3(0.185, 0.008, 0.275), Vector3.ZERO, brass)
		var face := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(0.172, 0.260)
		face.mesh = q
		face.position = Vector3(0, 0.0055, 0)
		face.material_override = face_mat
		add_child(face)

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
		var lift := 0.065 if (hovered and usable) or armed else (0.015 if usable else 0.0)
		var tilt := 0.28 if (hovered and usable) or armed else 0.0
		position = position.lerp(base_pos + Vector3(0, lift, 0), 1.0 - exp(-dt * 12.0))
		rotation.x = lerpf(rotation.x, tilt, 1.0 - exp(-dt * 12.0))
		var m := border_mesh.material_override as StandardMaterial3D
		if m:
			m.emission_enabled = usable or armed
			m.emission = Color(0.95, 0.26, 0.22) if armed else Color(0.95, 0.76, 0.32)
			m.emission_energy_multiplier = 2.4 if armed else (1.6 if hovered and usable else 0.28)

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
