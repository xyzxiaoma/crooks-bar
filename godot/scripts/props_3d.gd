class_name Props3D
extends RefCounted

## High-craft 3D props for Crook's Bar in Godot 4:
## Mystery Box (clickable Area3D + hinged lid + 4 glowing interior props),
## 6-Shot Revolver (clickable Area3D + rotating cylinder + muzzle flash),
## Dynamic Chip Stacks, Diegetic Brass Table Placards, 3D Physical Cheat Cards,
## Whiskey Tumblers, and Brass Ashtray.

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

## ---------- MYSTERY BOX ----------
class MysteryBoxNode extends Node3D:
	var lid_pivot := Node3D.new()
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

	func setup(wood_tex: Texture2D) -> void:
		var wood := Props3D._make_std_mat(Color(0.32, 0.19, 0.12), 0.72, 0.08, wood_tex)
		var velvet := Props3D._make_std_mat(Color(0.38, 0.06, 0.09), 0.94, 0.0)
		var brass := Props3D._make_std_mat(Color(0.84, 0.64, 0.25), 0.30, 0.88)

		var w := 0.42
		var h := 0.19
		var d := 0.32

		Props3D._add_box(self, Vector3(w, 0.032, d), Vector3(0, 0.016, 0), wood)
		Props3D._add_box(self, Vector3(w - 0.06, 0.028, d - 0.06), Vector3(0, 0.044, 0), velvet)
		Props3D._add_box(self, Vector3(w, h, 0.03), Vector3(0, h * 0.5 + 0.016, d * 0.5 - 0.015), wood)
		Props3D._add_box(self, Vector3(w, h, 0.03), Vector3(0, h * 0.5 + 0.016, -d * 0.5 + 0.015), wood)
		Props3D._add_box(self, Vector3(0.03, h, d - 0.06), Vector3(-w * 0.5 + 0.015, h * 0.5 + 0.016, 0), wood)
		Props3D._add_box(self, Vector3(0.03, h, d - 0.06), Vector3(w * 0.5 - 0.015, h * 0.5 + 0.016, 0), wood)

		# Brass corner posts & lock clasp
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				Props3D._add_box(self, Vector3(0.048, h + 0.025, 0.048), Vector3(sx * (w * 0.5 - 0.014), h * 0.5 + 0.018, sz * (d * 0.5 - 0.014)), brass)
		Props3D._add_box(self, Vector3(w + 0.02, 0.024, d + 0.02), Vector3(0, 0.014, 0), brass)
		Props3D._add_box(self, Vector3(0.095, 0.085, 0.022), Vector3(0, h * 0.78, d * 0.5 + 0.006), brass)

		# Hinged lid
		lid_pivot.position = Vector3(0, h + 0.018, -d * 0.5)
		add_child(lid_pivot)
		Props3D._add_box(lid_pivot, Vector3(w + 0.02, 0.052, d + 0.02), Vector3(0, 0.026, d * 0.5), wood)
		Props3D._add_box(lid_pivot, Vector3(w - 0.06, 0.024, d - 0.06), Vector3(0, 0.06, d * 0.5), wood)
		Props3D._add_box(lid_pivot, Vector3(w + 0.03, 0.018, d + 0.03), Vector3(0, 0.01, d * 0.5), brass)
		for sx in [-0.12, 0.12]:
			Props3D._add_box(lid_pivot, Vector3(0.03, 0.08, d + 0.026), Vector3(sx, 0.038, d * 0.5), brass)

		# Subtle hover halo ring on tabletop
		hover_ring = Props3D._add_torus(self, 0.25, 0.285, Vector3(0, 0.008, 0), Props3D._make_std_mat(Color(1.0, 0.84, 0.42), 0.2, 0.2, null, Color(1.0, 0.8, 0.35), 2.2))
		hover_ring.visible = false

		# Clickable Area3D collider for direct mouse interaction!
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(w + 0.08, h + 0.14, d + 0.08)
		col.shape = shape
		col.position = Vector3(0, (h + 0.12) * 0.5, 0)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "BOX")
		add_child(click_area)

		# Interior glow
		inner_light.position = Vector3(0, 0.22, 0)
		inner_light.omni_range = 1.9
		inner_light.light_energy = 0.0
		add_child(inner_light)

		# --- 4 Interior Item Props ---
		var gold_grp := Node3D.new()
		var gold_mat := Props3D._make_std_mat(Color(1.0, 0.82, 0.28), 0.18, 0.94, null, Color(0.95, 0.68, 0.12), 0.65)
		for i in range(7):
			Props3D._add_cyl(gold_grp, 0.044, 0.044, 0.018, Vector3(((i % 3) - 1) * 0.08, 0.07 + (i / 3) * 0.024, (((i * 5) % 3) - 1) * 0.04), gold_mat, 14)
		var bar := Props3D._add_box(gold_grp, Vector3(0.17, 0.058, 0.082), Vector3(0, 0.095, 0), gold_mat)
		bar.rotation.y = 0.22
		add_child(gold_grp)
		item_nodes["GOLD"] = gold_grp

		var bomb_grp := Node3D.new()
		var iron := Props3D._make_std_mat(Color(0.12, 0.13, 0.16), 0.32, 0.78)
		Props3D._add_sphere(bomb_grp, 0.095, Vector3(0, 0.13, 0), iron)
		Props3D._add_cyl(bomb_grp, 0.03, 0.038, 0.04, Vector3(0, 0.23, 0), brass, 12)
		var fuse := Props3D._add_cyl(bomb_grp, 0.009, 0.009, 0.095, Vector3(0.028, 0.275, 0), Props3D._make_std_mat(Color(0.8, 0.68, 0.48), 0.9), 8)
		fuse.rotation.z = -0.42
		spark_mesh = Props3D._add_sphere(bomb_grp, 0.028, Vector3(0.058, 0.315, 0), Props3D._make_std_mat(Color(1.0, 0.55, 0.12), 0.2, 0.0, null, Color(1.0, 0.45, 0.08), 5.0))
		add_child(bomb_grp)
		item_nodes["BOMB"] = bomb_grp

		var snipe_grp := Node3D.new()
		var crim := Props3D._make_std_mat(Color(0.95, 0.24, 0.24), 0.24, 0.7, null, Color(0.95, 0.15, 0.15), 2.2)
		Props3D._add_torus(snipe_grp, 0.072, 0.094, Vector3(0, 0.145, 0), crim)
		Props3D._add_box(snipe_grp, Vector3(0.21, 0.015, 0.015), Vector3(0, 0.145, 0), crim)
		Props3D._add_box(snipe_grp, Vector3(0.015, 0.015, 0.21), Vector3(0, 0.145, 0), crim)
		add_child(snipe_grp)
		item_nodes["SNIPE"] = snipe_grp

		var robin_grp := Node3D.new()
		var em := Props3D._make_std_mat(Color(0.18, 0.85, 0.48), 0.3, 0.4, null, Color(0.12, 0.78, 0.4), 1.4)
		var sack := Props3D._add_sphere(robin_grp, 0.092, Vector3(0, 0.135, 0), em)
		sack.scale = Vector3(1.0, 1.15, 0.9)
		Props3D._add_torus(robin_grp, 0.036, 0.054, Vector3(0, 0.21, 0), gold_mat)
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
			target_lid_rad = -0.52
		else:
			target_lid_rad = -1.72
			reveal_pulse = 1.0

	func tick(dt: float, elapsed: float) -> void:
		var s := 1.0 - exp(-dt * 7.5)
		position = position.lerp(target_pos, s)
		rotation.y = lerp_angle(rotation.y, target_yaw, s)
		lid_pivot.rotation.x = lerpf(lid_pivot.rotation.x, target_lid_rad, 1.0 - exp(-dt * 9.0))
		hover_ring.visible = hovered

		var open_f: float = clampf(absf(lid_pivot.rotation.x) / 1.1, 0.0, 1.0)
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
			item_nodes["ROBIN_HOOD"].position.y = sin(elapsed * 4.0) * 0.018

## ---------- 6-SHOT REVOLVER ----------
class RevolverNode extends Node3D:
	var cylinder := Node3D.new()
	var hammer: MeshInstance3D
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
		var steel := Props3D._make_std_mat(Color(0.36, 0.39, 0.46), 0.22, 0.94)
		var dark := Props3D._make_std_mat(Color(0.16, 0.18, 0.22), 0.32, 0.86)
		var grip_mat := Props3D._make_std_mat(Color(0.42, 0.22, 0.12), 0.52, 0.08)
		var brass := Props3D._make_std_mat(Color(0.88, 0.69, 0.28), 0.20, 0.95)

		var barrel := Props3D._add_cyl(self, 0.024, 0.028, 0.40, Vector3(0, 0.10, 0.24), steel, 8)
		barrel.rotation.x = PI * 0.5
		var ejector := Props3D._add_cyl(self, 0.010, 0.010, 0.27, Vector3(0, 0.062, 0.20), dark, 8)
		ejector.rotation.x = PI * 0.5
		Props3D._add_box(self, Vector3(0.011, 0.026, 0.04), Vector3(0, 0.132, 0.40), brass)
		Props3D._add_box(self, Vector3(0.052, 0.10, 0.20), Vector3(0, 0.075, -0.02), steel)
		var guard := Props3D._add_torus(self, 0.032, 0.042, Vector3(0, 0.0, -0.01), dark)
		guard.rotation.z = PI * 0.5

		cylinder.position = Vector3(0, 0.092, 0.01)
		add_child(cylinder)
		var drum := Props3D._add_cyl(cylinder, 0.060, 0.060, 0.125, Vector3.ZERO, dark, 18)
		drum.rotation.x = PI * 0.5
		for i in range(6):
			var a := (float(i) / 6.0) * TAU
			var hole := Props3D._add_cyl(cylinder, 0.014, 0.014, 0.13, Vector3(cos(a) * 0.036, sin(a) * 0.036, 0), brass if i == 0 else steel, 10)
			hole.rotation.x = PI * 0.5

		var grip := Props3D._add_box(self, Vector3(0.048, 0.19, 0.082), Vector3(0, -0.045, -0.12), grip_mat)
		grip.rotation.x = 0.36

		hammer = Props3D._add_box(self, Vector3(0.02, 0.058, 0.032), Vector3(0, 0.142, -0.11), brass)

		muzzle_flash = Props3D._add_sphere(self, 0.095, Vector3(0, 0.10, 0.48), Props3D._make_std_mat(Color(1.0, 0.72, 0.22), 0.1, 0.0, null, Color(1.0, 0.65, 0.15), 8.0))
		muzzle_flash.visible = false
		muzzle_light.position = Vector3(0, 0.11, 0.48)
		muzzle_light.light_color = Color(1.0, 0.6, 0.18)
		muzzle_light.omni_range = 4.5
		muzzle_light.light_energy = 0.0
		add_child(muzzle_light)

		hover_ring = Props3D._add_torus(self, 0.15, 0.175, Vector3(0, -0.02, 0.12), Props3D._make_std_mat(Color(1.0, 0.32, 0.28), 0.2, 0.2, null, Color(1.0, 0.22, 0.18), 3.0))
		hover_ring.visible = false

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.18, 0.28, 0.62)
		col.shape = shape
		col.position = Vector3(0, 0.06, 0.12)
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
		if spin_vel > 0.05:
			cylinder.rotation.z += spin_vel * dt
			spin_vel *= exp(-dt * 3.8)
		hammer_ang = lerpf(hammer_ang, 0.0, 1.0 - exp(-dt * 12.0))
		hammer.rotation.x = hammer_ang
		recoil = lerpf(recoil, 0.0, 1.0 - exp(-dt * 9.0))
		rotation.x = -recoil * 0.6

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

## ---------- DIEGETIC 3D BRASS TABLE PLACARD (Replaces 2D Corner Portrait Boxes!) ----------
class BrassPlacardNode extends Node3D:
	var name_label := Label3D.new()
	var stats_label := Label3D.new()
	var active_bar: MeshInstance3D

	func setup() -> void:
		var brass := Props3D._make_std_mat(Color(0.68, 0.49, 0.18), 0.44, 0.78)
		var dark_plate := Props3D._make_std_mat(Color(0.04, 0.025, 0.02), 0.94, 0.04)
		var base := Props3D._add_box(self, Vector3(0.44, 0.018, 0.11), Vector3(0, 0.009, 0), brass)
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		var stand := Node3D.new()
		stand.position = Vector3(0, 0.072, 0)
		stand.rotation.x = -0.34
		add_child(stand)
		Props3D._add_box(stand, Vector3(0.42, 0.135, 0.016), Vector3.ZERO, brass)
		Props3D._add_box(stand, Vector3(0.39, 0.112, 0.020), Vector3(0, 0, 0.002), dark_plate)
		active_bar = Props3D._add_box(stand, Vector3(0.40, 0.012, 0.024), Vector3(0, 0.062, 0.003), Props3D._make_std_mat(Color(1.0, 0.84, 0.35), 0.2, 0.2, null, Color(1.0, 0.78, 0.25), 2.5))
		active_bar.visible = false

		name_label.position = Vector3(0, 0.024, 0.015)
		name_label.pixel_size = 0.0014
		name_label.font_size = 24
		name_label.modulate = Color(0.96, 0.88, 0.70)
		name_label.outline_size = 4
		stand.add_child(name_label)

		stats_label.position = Vector3(0, -0.022, 0.015)
		stats_label.pixel_size = 0.0013
		stats_label.font_size = 20
		stats_label.modulate = Color(0.95, 0.74, 0.32)
		stats_label.outline_size = 4
		stand.add_child(stats_label)

	func update_info(display_name: String, chips: int, shots: int, total: int, is_merchant: bool, is_acting: bool, alive: bool) -> void:
		active_bar.visible = is_acting and alive
		if not alive:
			name_label.text = "%s [出局]" % display_name
			name_label.modulate = Color(0.55, 0.45, 0.42)
			stats_label.text = "—"
			return
		name_label.modulate = Color(1.0, 0.88, 0.48) if is_acting else Color(0.95, 0.88, 0.74)
		name_label.text = ("★ %s · 掌柜" % display_name) if is_merchant else display_name
		var dots := ""
		for i in range(total):
			dots += "○" if i < shots else "●"
		stats_label.text = "$%d   %s" % [chips, dots]

## ---------- PHYSICAL 3D CHEAT CARD ON TABLE (Direct Click to Play!) ----------
class TableCardNode extends Node3D:
	var card_type := "PEEK"
	var card_index := 0
	var click_area := Area3D.new()
	var title_lbl := Label3D.new()
	var sub_lbl := Label3D.new()
	var border_mesh: MeshInstance3D
	var base_pos := Vector3.ZERO
	var hovered := false
	var usable := false
	var armed := false

	func setup(ctype: String, idx: int) -> void:
		card_type = ctype
		card_index = idx
		var brass := Props3D._make_std_mat(Color(0.86, 0.66, 0.28), 0.25, 0.82)
		var card_face := Props3D._make_std_mat(Color(0.13, 0.08, 0.06), 0.72, 0.05)

		border_mesh = Props3D._add_box(self, Vector3(0.175, 0.008, 0.245), Vector3.ZERO, brass)
		Props3D._add_box(self, Vector3(0.158, 0.010, 0.228), Vector3(0, 0.001, 0), card_face)

		title_lbl.position = Vector3(0, 0.009, -0.02)
		title_lbl.rotation.x = -PI * 0.5
		title_lbl.pixel_size = 0.0012
		title_lbl.font_size = 28
		title_lbl.text = "偷窥镜" if ctype == "PEEK" else "掉包计"
		title_lbl.modulate = Color(0.96, 0.82, 0.44)
		add_child(title_lbl)

		sub_lbl.position = Vector3(0, 0.009, 0.048)
		sub_lbl.rotation.x = -PI * 0.5
		sub_lbl.pixel_size = 0.0010
		sub_lbl.font_size = 18
		sub_lbl.text = "PEEK" if ctype == "PEEK" else "SWAP"
		sub_lbl.modulate = Color(0.75, 0.65, 0.52)
		add_child(sub_lbl)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.19, 0.06, 0.26)
		col.shape = shape
		col.position = Vector3(0, 0.02, 0)
		click_area.add_child(col)
		click_area.set_meta("interact_kind", "CARD")
		click_area.set_meta("card_type", ctype)
		add_child(click_area)

	func tick(dt: float) -> void:
		var lift := 0.065 if (hovered and usable) or armed else (0.018 if usable else 0.0)
		var tilt := 0.26 if (hovered and usable) or armed else 0.0
		position = position.lerp(base_pos + Vector3(0, lift, 0), 1.0 - exp(-dt * 12.0))
		rotation.x = lerpf(rotation.x, tilt, 1.0 - exp(-dt * 12.0))
		var m := border_mesh.material_override as StandardMaterial3D
		if m:
			m.emission_enabled = usable or armed
			m.emission = Color(0.95, 0.26, 0.22) if armed else Color(0.95, 0.76, 0.32)
			m.emission_energy_multiplier = 2.6 if armed else (1.8 if hovered and usable else 0.35)

static func build_whiskey_glass() -> Node3D:
	var g := Node3D.new()
	var coaster := _make_std_mat(Color(0.72, 0.52, 0.20), 0.35, 0.85)
	_add_cyl(g, 0.060, 0.064, 0.007, Vector3(0, 0.0035, 0), coaster, 18)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.92, 0.96, 1.0, 0.34)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic = 0.12
	_add_cyl(g, 0.046, 0.039, 0.105, Vector3(0, 0.058, 0), glass, 16)

	var bourbon := _make_std_mat(Color(0.78, 0.40, 0.09), 0.15, 0.08, null, Color(0.45, 0.18, 0.02), 0.45)
	_add_cyl(g, 0.041, 0.036, 0.050, Vector3(0, 0.034, 0), bourbon, 16)

	var ice := _add_box(g, Vector3(0.028, 0.028, 0.028), Vector3(0.006, 0.055, -0.005), glass)
	ice.rotation = Vector3(0.35, 0.5, 0.2)
	return g

static func build_ashtray() -> Node3D:
	var g := Node3D.new()
	var brass := _make_std_mat(Color(0.76, 0.56, 0.22), 0.30, 0.88)
	_add_torus(g, 0.056, 0.072, Vector3(0, 0.018, 0), brass)
	_add_cyl(g, 0.065, 0.058, 0.016, Vector3(0, 0.008, 0), brass, 20)
	var cigar := _add_cyl(g, 0.009, 0.008, 0.12, Vector3(0.024, 0.032, 0.008), _make_std_mat(Color(0.36, 0.21, 0.10), 0.88), 10)
	cigar.rotation = Vector3(0.0, 0.45, PI * 0.5 - 0.12)
	_add_sphere(g, 0.010, Vector3(-0.028, 0.025, 0.034), _make_std_mat(Color(1.0, 0.36, 0.1), 0.2, 0.0, null, Color(1.0, 0.35, 0.05), 3.8))
	return g
