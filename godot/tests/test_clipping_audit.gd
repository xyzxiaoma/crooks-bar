extends SceneTree

## Deep Skinned-Mesh 3D Clipping ("穿模") Verification & Regression Test for Crook's Bar.
## Measures ACTUAL skinned vertex penetrations, tabletop prop footprints, standing foot grounding,
## arm/hand vs torso clearance, seated torso/arm vs table/chair clearance, dead slump vs tabletop,
## and Landlord Owl vs back-bar counter clearance.

const CHAR_IDS := ["don-porky", "clucky", "madame-foxy", "deadpan-shiba"]
const TABLE_Y := 0.900
const TABLE_RIM_Y := 0.909
const TABLE_OUTER_R := 1.260
const TABLE_FELT_R := 1.138
const TABLE_APRON_BOT_Y := 0.755

var failures := 0

func _init() -> void:
	call_deferred("_run_audit")

func _fail(msg: String) -> void:
	failures += 1
	print("  [FAIL] " + msg)

func _run_audit() -> void:
	print("=== DEEP SKINNED-MESH 3D CLIPPING VERIFICATION ===")
	var world := TavernWorld.new()
	root.add_child(world)
	await process_frame
	await process_frame

	_audit_tabletop_props(world)

	var pass_configs := [
		{
			"label": "Pass1 (Porky@1, Clucky@2, Foxy@3)",
			"players": [
				{"id": "p0", "name": "你", "seat": 0, "character_id": "deadpan-shiba", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p1", "name": "猪老大", "seat": 1, "character_id": "don-porky", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p2", "name": "歪脖鸡", "seat": 2, "character_id": "clucky", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p3", "name": "狐老板", "seat": 3, "character_id": "madame-foxy", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
			],
		},
		{
			"label": "Pass2 (Shiba@1, Porky@2, Foxy@3)",
			"players": [
				{"id": "p0", "name": "你", "seat": 0, "character_id": "clucky", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p1", "name": "柴探长", "seat": 1, "character_id": "deadpan-shiba", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p2", "name": "猪老大", "seat": 2, "character_id": "don-porky", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
				{"id": "p3", "name": "狐老板", "seat": 3, "character_id": "madame-foxy", "chips": 1000, "alive": true, "cheat_cards": ["PEEK", "SWAP"], "total_chambers": 6, "shots_fired": 0},
			],
		},
	]

	world.set_stage_preset(TavernWorld.StagePreset.SEATED_FPS, [], true)
	for cfg in pass_configs:
		world.setup_players(cfg["players"])
		await process_frame
		await _audit_seated_skinned(world, str(cfg["label"]))

	await _audit_standing_skinned(world)
	await _audit_landlord_skinned(world)
	print("=== AUDIT SUMMARY: failures=%d ===" % failures)
	quit(0 if failures == 0 else 1)

func _sample_skinned_verts(char_inst: Node3D, skel: Skeleton3D, stride := 24) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if skel == null:
		return out
	var bcount := skel.get_bone_count()
	var skin_mats: Array[Transform3D] = []
	var bone_tags: Array[String] = []
	skin_mats.resize(bcount)
	bone_tags.resize(bcount)
	for b in range(bcount):
		var gpose := skel.get_bone_global_pose(b)
		var grest := skel.get_bone_global_rest(b)
		skin_mats[b] = gpose * grest.affine_inverse()
		var bn := skel.get_bone_name(b).to_lower()
		if bn.contains("forearm") or bn.contains("hand"):
			bone_tags[b] = "forearm_hand"
		elif bn.contains("arm") or bn.contains("shoulder"):
			bone_tags[b] = "upper_arm"
		elif bn.contains("thigh") or bn.contains("shin") or bn.contains("foot"):
			bone_tags[b] = "leg"
		elif bn.contains("head") or bn.contains("jaw") or bn.contains("ear") or bn.contains("comb") or bn.contains("neck"):
			bone_tags[b] = "head"
		else:
			bone_tags[b] = "torso"

	var skel_gx := skel.global_transform
	_collect_skinned_mesh(char_inst, skel_gx, skin_mats, bone_tags, stride, out)
	return out

func _collect_skinned_mesh(node: Node, skel_gx: Transform3D, skin_mats: Array[Transform3D], bone_tags: Array[String], stride: int, out: Array[Dictionary]) -> void:
	if node is BoneAttachment3D:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(s)
				if arr.size() <= Mesh.ARRAY_VERTEX or not (arr[Mesh.ARRAY_VERTEX] is PackedVector3Array):
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var has_skin := (arr.size() > Mesh.ARRAY_WEIGHTS and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null)
				var bones_arr = arr[Mesh.ARRAY_BONES] if has_skin else null
				var weights_arr = arr[Mesh.ARRAY_WEIGHTS] if has_skin else null
				var step := maxi(1, stride)
				var i := 0
				while i < verts.size():
					var v := verts[i]
					var tag := "torso"
					var posed := v
					if has_skin and bones_arr.size() >= (i + 1) * 4 and weights_arr.size() >= (i + 1) * 4:
						var acc := Vector3.ZERO
						var wsum := 0.0
						var max_w := -1.0
						var dom_b := 0
						for k in range(4):
							var bi := int(bones_arr[i * 4 + k])
							var bw := float(weights_arr[i * 4 + k])
							if bw > 0.0001 and bi >= 0 and bi < skin_mats.size():
								acc += (skin_mats[bi] * v) * bw
								wsum += bw
								if bw > max_w:
									max_w = bw
									dom_b = bi
						if wsum > 0.001:
							posed = acc / wsum
							tag = bone_tags[dom_b]
					out.append({"pos": skel_gx * posed, "tag": tag})
					i += step
	for ch in node.get_children():
		_collect_skinned_mesh(ch, skel_gx, skin_mats, bone_tags, stride, out)

func _audit_tabletop_props(world: TavernWorld) -> void:
	print("\n--- [1] TABLETOP PROP FOOTPRINT AUDIT ---")
	var items: Array[Dictionary] = []
	for s in TavernWorld.SEATS:
		var si: int = int(s["seat"])
		var bp: Vector3 = s["box"]
		var cp: Vector3 = s["chips"]
		var gp: Vector3 = s["glass"]
		items.append({"name": "Seat%d_Chips" % si, "pos": Vector2(cp.x, cp.z), "r": 0.140})
		items.append({"name": "Seat%d_Glass" % si, "pos": Vector2(gp.x, gp.z), "r": 0.065})
		items.append({"name": "Seat%d_BoxSlot" % si, "pos": Vector2(bp.x, bp.z), "r": 0.210, "is_box": true})
		for slot_idx in range(2):
			var land: Dictionary = world._get_deal_seat_landing(si, slot_idx)
			var lp: Vector3 = land["pos"]
			# Actual card size is 0.152m x 0.224m; effective side-by-side radius along card fan axis is 0.112m
			items.append({"name": "Seat%d_Card%d" % [si, slot_idx], "pos": Vector2(lp.x, lp.z), "r": 0.112})

	items.append({"name": "Ashtray", "pos": Vector2(-0.52, 0.34), "r": 0.095})
	items.append({"name": "Snipe_Box", "pos": Vector2(-0.42, -0.18), "r": 0.210, "is_box": true})
	items.append({"name": "Snipe_Revolver", "pos": Vector2(0.0, 0.20), "r": 0.155, "is_box": true})
	items.append({"name": "DealDeck_Offset", "pos": Vector2(-0.34, 0.04), "r": 0.115, "is_box": true})

	var prop_issues := 0
	for it in items:
		var p: Vector2 = it["pos"]
		var outer := p.length() + float(it["r"])
		if outer > TABLE_FELT_R:
			prop_issues += 1
			_fail("RIM OVERLAP: %s outer=%.3f > felt_r=%.3f" % [it["name"], outer, TABLE_FELT_R])

	for i in range(items.size()):
		for j in range(i + 1, items.size()):
			var a: Dictionary = items[i]
			var b: Dictionary = items[j]
			if bool(a.get("is_box", false)) and bool(b.get("is_box", false)):
				continue
			var d := (a["pos"] as Vector2).distance_to(b["pos"] as Vector2)
			var min_d := float(a["r"]) + float(b["r"])
			if d < min_d:
				prop_issues += 1
				_fail("PROP COLLISION: %s <-> %s dist=%.3fm < sum_r=%.3fm" % [a["name"], b["name"], d, min_d])
	if prop_issues == 0:
		print("  [PASS] All 24 tabletop prop zones have ZERO collisions and stay inside felt_r=%.3fm!" % TABLE_FELT_R)

func _audit_seated_skinned(world: TavernWorld, label: String) -> void:
	print("\n--- [2] SKINNED SEATED AUDIT: %s ---" % label)
	for _i in range(30):
		for pid in world.char_rigs.keys():
			world._tick_character(pid, world.char_rigs[pid], 0.033)
	await process_frame

	for pid in world.char_rigs.keys():
		var r: Dictionary = world.char_rigs[pid]
		var cid: String = str(r["cid"])
		var seat_i: int = int(r["seat"])
		var root_n: Node3D = r["root"]
		var skel: Skeleton3D = r["skel"]
		var ci: Node3D = r["char_inst"]
		var inv_root := root_n.global_transform.affine_inverse()
		var chair_back_z := -0.450 if cid == "don-porky" else (-0.415 if cid == "deadpan-shiba" else -0.348)
		var chair_arm_x := 0.44 if cid == "don-porky" else (0.42 if cid == "deadpan-shiba" else 0.34)

		var verts := _sample_skinned_verts(ci, skel, 24)
		var table_pen_torso := 0
		var table_pen_arm := 0
		var table_pen_leg := 0
		var table_pen_max_depth := 0.0
		var chair_back_pen := 0
		var chair_arm_pen := 0
		var min_foot_y := 99.0

		for entry in verts:
			var wp: Vector3 = entry["pos"]
			var tag: String = entry["tag"]
			var lp: Vector3 = inv_root * wp
			var r_tbl := Vector2(wp.x, wp.z).length()

			var pen := 0.0
			if r_tbl < 1.255 and wp.y > 0.788 and wp.y < 0.905:
				pen = minf(1.255 - r_tbl, minf(0.905 - wp.y, wp.y - 0.788))
			elif r_tbl < 0.995 and wp.y > 0.758 and wp.y <= 0.788:
				pen = minf(0.995 - r_tbl, wp.y - 0.758)

			if pen > 0.012:
				table_pen_max_depth = maxf(table_pen_max_depth, pen)
				if tag == "torso":
					table_pen_torso += 1
				elif tag == "forearm_hand" or tag == "upper_arm":
					table_pen_arm += 1
				elif tag == "leg":
					table_pen_leg += 1

			if lp.z < chair_back_z - 0.015 and lp.y > 0.48 and lp.y < 1.08 and absf(lp.x) < 0.34:
				chair_back_pen += 1
			if tag == "torso" and absf(lp.x) > chair_arm_x - 0.03 and lp.y > 0.56 and lp.y < 0.82 and lp.z > -0.32 and lp.z < 0.24:
				chair_arm_pen += 1
			if tag == "leg":
				min_foot_y = minf(min_foot_y, wp.y)

		print("  [%s @ Seat %d] IDLE: tbl_pen(torso=%d arm=%d leg=%d max=%.3f) chair(back=%d arm=%d) min_foot_y=%.3f" % [
			cid, seat_i, table_pen_torso, table_pen_arm, table_pen_leg, table_pen_max_depth, chair_back_pen, chair_arm_pen, min_foot_y
		])
		if table_pen_torso > 0 or table_pen_arm > 0 or table_pen_leg > 0:
			_fail("%s@Seat%d IDLE clips table (torso=%d arm=%d leg=%d max=%.3fm)" % [cid, seat_i, table_pen_torso, table_pen_arm, table_pen_leg, table_pen_max_depth])
		if chair_back_pen > 0 or chair_arm_pen > 0:
			_fail("%s@Seat%d IDLE clips chair (back=%d arm=%d)" % [cid, seat_i, chair_back_pen, chair_arm_pen])
		if min_foot_y < -0.015:
			_fail("%s@Seat%d seated foot sinks below floor (min_foot_y=%.3f)" % [cid, seat_i, min_foot_y])

		# Check active gameplay moods (peek, consider, pass, buy, smug, shock) for ZERO table clipping!
		for mname in ["peek", "consider", "pass", "buy", "smug", "shock"]:
			world.set_mood(pid, mname, 3.0)
			for _m in range(18):
				world.elapsed += 0.033
				world._tick_character(pid, r, 0.033)
			await process_frame
			var mverts := _sample_skinned_verts(ci, skel, 36)
			var m_tbl_pen := 0
			for mv in mverts:
				var mwp: Vector3 = mv["pos"]
				var mrt := Vector2(mwp.x, mwp.z).length()
				if mrt < 1.252 and mwp.y > 0.790 and mwp.y < 0.902:
					var mpen := minf(1.252 - mrt, minf(0.902 - mwp.y, mwp.y - 0.790))
					if mpen > 0.015:
						m_tbl_pen += 1
			if m_tbl_pen > 0:
				_fail("%s@Seat%d MOOD %s clips table (%d verts)" % [cid, seat_i, mname, m_tbl_pen])
		world.set_mood(pid, "idle", 0.0)

		# Check DEAD SLUMP skinned head & arm contact ON TABLE_Y=0.900 (both left & right slump sides):
		# Must genuinely rest ON the green felt (no floating > 5.5cm above table, no hanging outside felt, AND zero clipping below!)
		for dside in [-1.0, 1.0]:
			r["mood"] = "dead"
			r["dead_delay"] = 0.0
			r["dead_t"] = 1.0
			r["dead_side_sign"] = dside
			world._tick_character(pid, r, 0.016)
			await process_frame
			var dverts := _sample_skinned_verts(ci, skel, 24)
			var dead_head_min_y := 99.0
			var dead_head_below := 0
			var dead_arm_below := 0
			var dead_torso_pen := 0
			var dead_head_r_sum := 0.0
			var dead_head_cnt := 0
			for dv in dverts:
				var wp: Vector3 = dv["pos"]
				var rt := Vector2(wp.x, wp.z).length()
				if dv["tag"] == "head":
					dead_head_r_sum += rt
					dead_head_cnt += 1
					if rt < TABLE_OUTER_R:
						dead_head_min_y = minf(dead_head_min_y, wp.y)
						if wp.y < TABLE_Y - 0.015:
							dead_head_below += 1
				elif dv["tag"] == "forearm_hand" and rt < TABLE_OUTER_R and wp.y < TABLE_Y - 0.015:
					dead_arm_below += 1
				elif dv["tag"] == "torso" and rt < 1.255 and wp.y > 0.788 and wp.y < 0.900:
					var tpen := minf(1.255 - rt, minf(0.900 - wp.y, wp.y - 0.788))
					if tpen > 0.015:
						dead_torso_pen += 1
			var dead_head_mean_r := dead_head_r_sum / maxf(1.0, float(dead_head_cnt))
			print("    DEAD SLUMP (side=%.0f): head_min_y=%.3f (table=%.3f) head_mean_r=%.3f (felt=%.3f) head_below=%d forearm_hand_below=%d torso_pen=%d" % [
				dside, dead_head_min_y, TABLE_Y, dead_head_mean_r, TABLE_FELT_R, dead_head_below, dead_arm_below, dead_torso_pen
			])
			if dead_head_below > 0 or dead_arm_below > 0 or dead_torso_pen > 0:
				_fail("%s@Seat%d DEAD SLUMP(side=%.0f) clips table (head_min_y=%.3f head_below=%d arm_below=%d torso_pen=%d)" % [cid, seat_i, dside, dead_head_min_y, dead_head_below, dead_arm_below, dead_torso_pen])
			if dead_head_min_y > TABLE_Y + 0.055:
				_fail("%s@Seat%d DEAD SLUMP(side=%.0f) head hovers too high above table (head_min_y=%.3f > %.3f)" % [cid, seat_i, dside, dead_head_min_y, TABLE_Y + 0.055])
			if dead_head_mean_r > TABLE_FELT_R:
				_fail("%s@Seat%d DEAD SLUMP(side=%.0f) head does not reach onto green felt (head_mean_r=%.3f > %.3f)" % [cid, seat_i, dside, dead_head_mean_r, TABLE_FELT_R])

func _audit_standing_skinned(world: TavernWorld) -> void:
	print("\n--- [3] SKINNED STANDING LINEUP AUDIT ---")
	world.set_stage_preset(TavernWorld.StagePreset.ROOM_STAGE, [], true)
	for _i in range(20):
		world._tick_lineup_stage(0.033)
	await process_frame

	for cid in CHAR_IDS:
		var lr: Dictionary = world.lineup_rigs[cid]
		var skel: Skeleton3D = lr["skel"]
		var ci: Node3D = lr["char_inst"]
		var r_root: Node3D = lr["root"]
		var inv_r := r_root.global_transform.affine_inverse()
		var verts := _sample_skinned_verts(ci, skel, 24)
		var min_y := 99.0
		var torso_hw_by_bin: Dictionary = {}
		for entry in verts:
			var lp: Vector3 = inv_r * (entry["pos"] as Vector3)
			min_y = minf(min_y, (entry["pos"] as Vector3).y)
			if entry["tag"] == "torso":
				var bin := int(floor(lp.y * 25.0))
				torso_hw_by_bin[bin] = maxf(float(torso_hw_by_bin.get(bin, 0.0)), absf(lp.x))
		var forearm_in_torso := 0
		var min_fa_clearance := 99.0
		for entry in verts:
			if entry["tag"] == "forearm_hand":
				var lp: Vector3 = inv_r * (entry["pos"] as Vector3)
				var bin := int(floor(lp.y * 25.0))
				var thw := float(torso_hw_by_bin.get(bin, 0.0))
				if thw > 0.05 and absf(lp.z) < 0.22:
					min_fa_clearance = minf(min_fa_clearance, absf(lp.x) - thw)
					if absf(lp.x) < thw - 0.022:
						forearm_in_torso += 1
		print("  [%s] STANDING: min_foot_y=%.3f | forearm_hand_in_torso=%d (min_clear=%.3fm)" % [
			cid, min_y, forearm_in_torso, min_fa_clearance
		])
		if min_y < -0.012 or min_y > 0.025:
			_fail("%s STANDING foot grounding off (min_foot_y=%.3f)" % [cid, min_y])
		if forearm_in_torso > 0:
			_fail("%s STANDING forearm/hand clips torso (verts=%d, min_clear=%.3fm)" % [cid, forearm_in_torso, min_fa_clearance])

		# Also verify standing flourish plays cleanly with real movement AND zero torso/floor clipping!
		var beat_map := {
			"don-porky": "porky_swagger",
			"clucky": "clucky_paranoia",
			"madame-foxy": "foxy_claw_admire",
			"deadpan-shiba": "shiba_sigh",
		}
		lr["stand_beat"] = beat_map[cid]
		lr["stand_beat_t"] = 0.0
		lr["stand_beat_dur"] = 2.8
		for _f in range(36):
			world.elapsed += 0.033
			world._tick_lineup_stage(0.033)
		await process_frame
		var fverts := _sample_skinned_verts(ci, skel, 32)
		var f_min_y := 99.0
		var f_in_torso := 0
		for entry in fverts:
			f_min_y = minf(f_min_y, (entry["pos"] as Vector3).y)
			if entry["tag"] == "forearm_hand":
				var lp: Vector3 = inv_r * (entry["pos"] as Vector3)
				var bin := int(floor(lp.y * 25.0))
				var thw := float(torso_hw_by_bin.get(bin, 0.0))
				if thw > 0.05 and absf(lp.z) < 0.22 and absf(lp.x) < thw - 0.022:
					f_in_torso += 1
		print("    FLOURISH [%s]: min_foot_y=%.3f forearm_hand_in_torso=%d" % [beat_map[cid], f_min_y, f_in_torso])
		if f_min_y < -0.015 or f_min_y > 0.030:
			_fail("%s FLOURISH foot grounding off (min_foot_y=%.3f)" % [cid, f_min_y])
		if f_in_torso > 0:
			_fail("%s FLOURISH forearm/hand clips torso (verts=%d)" % [cid, f_in_torso])

func _audit_landlord_skinned(world: TavernWorld) -> void:
	print("\n--- [4] SKINNED LANDLORD OWL AUDIT ---")
	world.landlord_rent_mode = true
	for _i in range(45):
		world._tick_landlord_owl(0.05)
	await process_frame
	var owl_inst: Node3D = null
	for ch in world.landlord_root.get_children():
		if not (ch is OmniLight3D):
			owl_inst = ch as Node3D
			break
	if owl_inst != null and world.landlord_skel != null:
		var verts := _sample_skinned_verts(owl_inst, world.landlord_skel, 24)
		var front_bar_pen := 0
		var rear_cab_pen := 0
		var min_z := 99.0
		var max_z := -99.0
		for entry in verts:
			var wp: Vector3 = entry["pos"]
			min_z = minf(min_z, wp.z)
			max_z = maxf(max_z, wp.z)
			# Front bar counter solid volume: z in [-3.03, -2.32], y < 1.03
			if wp.z > -3.02 and wp.z < -2.32 and wp.y < 1.02:
				front_bar_pen += 1
			# Rear sideboard solid volume: z < -3.44, y < 1.05 (above 1.06 mirror is at z = -3.665!)
			if wp.z < -3.45 and wp.y < 1.04:
				rear_cab_pen += 1
			elif wp.z < -3.65 and wp.y >= 1.04:
				rear_cab_pen += 1
		print("  Landlord Owl (RENT): z_span=[%.3f, %.3f] | front_bar_pen=%d rear_cab_pen=%d" % [
			min_z, max_z, front_bar_pen, rear_cab_pen
		])
		if front_bar_pen > 0 or rear_cab_pen > 0:
			_fail("Landlord Owl clips bar/cabinet (front=%d rear=%d)" % [front_bar_pen, rear_cab_pen])
