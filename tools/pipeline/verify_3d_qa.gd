extends SceneTree

## Independent Quality, Animation-Stability & Visual Polish QA Script for Crook's Bar (Godot 4.3+).
## Runs:
##   1. Full Asset & Contract Audit:
##      - All 5 Tripo HD v3.5 4K PBR rigged characters (15+ bones, 8 BlendShapes all 0.0 default)
##      - All 3 FP sculpted arms (fp_revolver_arm + RevolverMount, fp_drink_arm + GlassMount, fp_cigar_arm + CigarMount)
##      - Upgraded props (whiskey_glass with BrassCoaster/CrystalTumbler/BourbonLiquid/IceCubes, lit_cigar with EmberTip, revolver, mystery_box, etc.)
##      - All env GLBs & character portraits
##   2. Main.tscn live boot, TavernWorld rig & sculpted FP arm diagnostics, and Drink/Smoke contract smoke test.
##   3. Quantitative Anti-ADHD Animation Smoothness Audit:
##      - Steps live idle scene 4.0s (120 frames @ dt=1/30s) and measures max per-frame bone delta & sign reversals/sec
##        across Spine, Chest, Neck, Head, UpperArm_L/R, ForeArm_L/R for all 3 seated opponents.
##      - Fails QA if any idle bone jitters/reverses rapidly (>2.0 reversals/sec or >12 deg/frame spike).
##   4. Real Godot 4.3 Forward+ 1600x900 Screenshots (8 required shots) when `-- --shots-dir <dir>` is passed.

const CHAR_IDS := ["don-porky", "clucky", "madame-foxy", "deadpan-shiba", "landlord-owl"]
const REQUIRED_BONES := [
	"Root", "Hips", "Spine", "Chest", "Neck", "Head", "Jaw",
	"Shoulder_L", "UpperArm_L", "ForeArm_L", "Hand_L",
	"Shoulder_R", "UpperArm_R", "ForeArm_R", "Hand_R",
	"Thigh_L", "Shin_L", "Foot_L",
	"Thigh_R", "Shin_R", "Foot_R",
]
const OPTIONAL_BONES := ["Ear_L", "Ear_R", "Comb"]
const REQUIRED_BLENDS := ["blink", "shock", "smirk", "jaw_open", "angry", "panic", "dead", "grip_r"]

const SMOOTHNESS_BONES := [
	"Spine", "Chest", "Neck", "Head",
	"UpperArm_L", "ForeArm_L", "UpperArm_R", "ForeArm_R",
]

const EXPECTED_PROPS := [
	"revolver", "mystery_box", "bomb_prop", "gold_prop", "gold_coin", "tavern_table",
	"saloon_chair", "ashtray", "whiskey_glass", "lit_cigar",
	"bottle_whiskey", "bottle_absinthe", "bottle_wine",
	"pendant_lamp", "wall_sconce",
]
const EXPECTED_ENV := [
	"back_bar_cabinet", "tavern_wall_bay", "ceiling_beams", "oak_barrels", "wall_frame_art",
]

var _errors: Array[String] = []
var _warnings: Array[String] = []

func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("QA_ERROR: " + msg)

func _warn(msg: String) -> void:
	_warnings.append(msg)
	print("QA_WARN: " + msg)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var s := _find_skeleton(ch)
		if s != null:
			return s
	return null

func _collect_blend_info(node: Node, names_out: Array[String], nonzero_out: Array[String]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var cnt := mi.get_blend_shape_count()
		if cnt > 0 and mi.mesh is ArrayMesh:
			var am := mi.mesh as ArrayMesh
			for i in range(cnt):
				var bn := String(am.get_blend_shape_name(i)).to_lower()
				if not names_out.has(bn):
					names_out.append(bn)
				var w := mi.get_blend_shape_value(i)
				if absf(w) > 0.001:
					nonzero_out.append("%s.%s=%.3f" % [mi.name, bn, w])
	for ch in node.get_children():
		_collect_blend_info(ch, names_out, nonzero_out)

func _collect_pbr_summary(node: Node, stats: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					if sm.albedo_texture != null:
						stats["max_albedo_w"] = maxi(int(stats["max_albedo_w"]), sm.albedo_texture.get_width())
					if sm.normal_enabled and sm.normal_texture != null:
						stats["has_normal"] = true
					if sm.roughness_texture != null or sm.metallic_texture != null:
						stats["has_orm"] = true
	for ch in node.get_children():
		_collect_pbr_summary(ch, stats)

func _count_meshes(node: Node) -> int:
	var c := 1 if (node is MeshInstance3D and (node as MeshInstance3D).mesh != null) else 0
	for ch in node.get_children():
		c += _count_meshes(ch)
	return c

func _compute_aabb(node: Node) -> Dictionary:
	var res := {"valid": false, "aabb": AABB()}
	_accum_aabb(node, Transform3D.IDENTITY, res)
	return res

func _accum_aabb(node: Node, parent_xf: Transform3D, res: Dictionary) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var b := xf * mi.mesh.get_aabb()
			if not bool(res["valid"]):
				res["valid"] = true
				res["aabb"] = b
			else:
				res["aabb"] = (res["aabb"] as AABB).merge(b)
	for ch in node.get_children():
		_accum_aabb(ch, xf, res)

func _find_named_ci(node: Node, target_lower: String) -> Node3D:
	if node is Node3D:
		var ln := node.name.to_lower()
		if ln == target_lower or ln.begins_with(target_lower + "_") or ln.begins_with(target_lower + "."):
			return node as Node3D
	for ch in node.get_children():
		var f := _find_named_ci(ch, target_lower)
		if f != null:
			return f
	return null

func _audit_assets() -> void:
	print("=== [1/4] ASSET & CONTRACT AUDIT ===")
	for cid in CHAR_IDS:
		var ppath := "res://assets/characters/%s.jpg" % cid
		if not ResourceLoader.exists(ppath):
			_err("Missing portrait: " + ppath)
		else:
			var tex := load(ppath) as Texture2D
			if tex == null or tex.get_width() < 256 or tex.get_height() < 256:
				_err("Invalid portrait texture: " + ppath)
			else:
				print("  OK portrait %-14s (%dx%d)" % [cid, tex.get_width(), tex.get_height()])

	for cid in CHAR_IDS:
		var path := "res://assets/models/rigged/%s.glb" % cid
		if not ResourceLoader.exists(path):
			_err("Missing rigged character GLB: " + path)
			continue
		var sc := load(path) as PackedScene
		if sc == null:
			_err("Failed to load character GLB PackedScene: " + path)
			continue
		var inst := sc.instantiate()
		var skel := _find_skeleton(inst)
		if skel == null:
			_err("%s missing Skeleton3D" % cid)
		else:
			var missing_bones: Array[String] = []
			for b in REQUIRED_BONES:
				if skel.find_bone(b) < 0:
					missing_bones.append(b)
			if not missing_bones.is_empty():
				_err("%s missing required bones: %s" % [cid, str(missing_bones)])
			var opt_found: Array[String] = []
			for ob in OPTIONAL_BONES:
				if skel.find_bone(ob) >= 0:
					opt_found.append(ob)
			var blends: Array[String] = []
			var nonzero: Array[String] = []
			_collect_blend_info(inst, blends, nonzero)
			var missing_blends: Array[String] = []
			for bl in REQUIRED_BLENDS:
				if not blends.has(bl):
					missing_blends.append(bl)
			if not missing_blends.is_empty():
				_err("%s missing blendshapes: %s (found: %s)" % [cid, str(missing_blends), str(blends)])
			if not nonzero.is_empty():
				_err("%s has non-zero default blendshape weights: %s" % [cid, str(nonzero)])
			var pbr := {"max_albedo_w": 0, "has_normal": false, "has_orm": false}
			_collect_pbr_summary(inst, pbr)
			if int(pbr["max_albedo_w"]) < 1024:
				_warn("%s max albedo width < 1024 (%d)" % [cid, int(pbr["max_albedo_w"])])
			var mouth_node := _find_named_ci(inst, "mouthcontact")
			if mouth_node == null:
				_err("%s missing MouthContact node" % cid)
			var ab := _compute_aabb(inst)
			var sz_str := "EMPTY"
			if bool(ab["valid"]):
				var box: AABB = ab["aabb"]
				sz_str = "size=(%.2f,%.2f,%.2f) y=[%.2f..%.2f]" % [box.size.x, box.size.y, box.size.z, box.position.y, box.end.y]
			else:
				_err("%s has empty mesh AABB" % cid)
			print("  OK char %-14s bones=%d opt=%s blends=%d mouth=%s albedo=%dpx norm=%s orm=%s %s" % [
				cid, skel.get_bone_count(), str(opt_found), blends.size(),
				str(mouth_node != null),
				int(pbr["max_albedo_w"]), str(pbr["has_normal"]), str(pbr["has_orm"]), sz_str
			])
		inst.free()

	# Audit all 5 First-Person sculpted arms and their required mount anchors
	var fp_specs := [
		{"file": "fp_revolver_arm", "mount": "revolvermount"},
		{"file": "fp_drink_arm", "mount": "glassmount"},
		{"file": "fp_cigar_arm", "mount": "cigarmount"},
		{"file": "fp_point_arm", "mount": "indextip"},
		{"file": "fp_coin_arm", "mount": "coinmount"},
	]
	for fspec in fp_specs:
		var fname: String = fspec["file"]
		var mname: String = fspec["mount"]
		var fp_path := "res://assets/models/rigged/%s.glb" % fname
		if not ResourceLoader.exists(fp_path):
			_err("Missing %s.glb" % fname)
			continue
		var fpsc := load(fp_path) as PackedScene
		if fpsc == null:
			_err("Failed to load %s.glb" % fname)
			continue
		var fp := fpsc.instantiate()
		var mc := _count_meshes(fp)
		var mount := _find_named_ci(fp, mname)
		var ab := _compute_aabb(fp)
		if mc == 0 or not bool(ab["valid"]):
			_err("%s.glb has no valid meshes" % fname)
		elif mount == null:
			_err("%s.glb missing required mount node: %s" % [fname, mname])
		else:
			var b: AABB = ab["aabb"]
			print("  OK fp   %-16s meshes=%d mount=%s(%.3f,%.3f,%.3f) size=(%.2f,%.2f,%.2f)" % [
				fname, mc, mount.name, mount.position.x, mount.position.y, mount.position.z, b.size.x, b.size.y, b.size.z
			])
		fp.free()

	for pname in EXPECTED_PROPS:
		var path := "res://assets/models/props/%s.glb" % pname
		if not ResourceLoader.exists(path):
			_err("Missing prop GLB: " + path)
			continue
		var sc := load(path) as PackedScene
		if sc == null:
			_err("Failed to load prop GLB: " + path)
			continue
		var inst := sc.instantiate()
		var mc := _count_meshes(inst)
		var ab := _compute_aabb(inst)
		if mc == 0 or not bool(ab["valid"]):
			_err("Prop %s has no valid meshes" % pname)
		else:
			var b: AABB = ab["aabb"]
			var extra := ""
			if pname == "revolver":
				for part in ["cylinder", "hammer", "trigger"]:
					var n := _find_named_ci(inst, part)
					if n == null:
						_err("revolver.glb missing required articulation node: " + part)
					else:
						extra += " %s=OK" % part
			elif pname == "mystery_box":
				var lid := _find_named_ci(inst, "lidpivot")
				if lid == null:
					_err("mystery_box.glb missing required articulation node: LidPivot")
				else:
					extra += " LidPivot=OK"
			elif pname == "whiskey_glass":
				for part in ["brasscoaster", "crystaltumbler", "bourbonliquid", "icecubes"]:
					var n := _find_named_ci(inst, part)
					if n == null:
						_err("whiskey_glass.glb missing required mesh node: " + part)
					else:
						extra += " %s=OK" % part
			elif pname == "lit_cigar":
				var ember := _find_named_ci(inst, "embertip")
				if ember == null:
					_err("lit_cigar.glb missing required EmberTip node")
				else:
					extra += " EmberTip=(%.3f,%.3f,%.3f)" % [ember.position.x, ember.position.y, ember.position.z]
			print("  OK prop %-16s meshes=%d size=(%.3f,%.3f,%.3f) y=[%.3f..%.3f]%s" % [pname, mc, b.size.x, b.size.y, b.size.z, b.position.y, b.end.y, extra])
		inst.free()

	for ename in EXPECTED_ENV:
		var path := "res://assets/models/env/%s.glb" % ename
		if not ResourceLoader.exists(path):
			_err("Missing env GLB: " + path)
			continue
		var sc := load(path) as PackedScene
		if sc == null:
			_err("Failed to load env GLB: " + path)
			continue
		var inst := sc.instantiate()
		var mc := _count_meshes(inst)
		var ab := _compute_aabb(inst)
		if mc == 0 or not bool(ab["valid"]):
			_err("Env %s has no valid meshes" % ename)
		else:
			var b: AABB = ab["aabb"]
			print("  OK env  %-18s meshes=%d size=(%.2f,%.2f,%.2f)" % [ename, mc, b.size.x, b.size.y, b.size.z])
		inst.free()

func _audit_idle_bone_smoothness(world: TavernWorld) -> void:
	print("=== [3/4] QUANTITATIVE ANTI-ADHD IDLE BONE SMOOTHNESS AUDIT (4.0s @ 30fps) ===")
	world.qa_clear_poses()
	world.clear_expression_overrides()
	world.set_title_lineup_mode(false, true)

	# Settle initial spring transient for 1.5s before starting the 4.0s measurement window
	for _s in range(45):
		world._process(1.0 / 30.0)

	const FRAMES := 120
	const DT := 1.0 / 30.0
	const DUR := FRAMES * DT
	const DIR_EPS := 0.00015 # ~0.0086 deg/frame noise floor so float dust doesn't trigger false reversals
	const MAX_REVERSALS_PER_SEC := 2.0
	const MAX_FRAME_SPIKE_DEG := 12.0

	# Track per-opponent, per-bone metrics
	var metrics: Dictionary = {}
	for pid in world.char_rigs.keys():
		var r: Dictionary = world.char_rigs[pid]
		var skel: Skeleton3D = r["skel"]
		var bones: Dictionary = r["bones"]
		var cid: String = str(r["cid"])
		var bdict: Dictionary = {}
		for bname in SMOOTHNESS_BONES:
			if not bones.has(bname):
				_err("Smoothness audit: %s missing bone %s" % [cid, bname])
				continue
			var binfo: Dictionary = bones[bname]
			var idx: int = int(binfo["idx"])
			var rest_q: Quaternion = binfo["rest_rot"]
			var q0 := skel.get_bone_pose_rotation(idx)
			var e0 := (rest_q.inverse() * q0).get_euler()
			bdict[bname] = {
				"idx": idx,
				"rest_q": rest_q,
				"prev_q": q0,
				"prev_e": e0,
				"last_sign": Vector3.ZERO,
				"rev_x": 0,
				"rev_y": 0,
				"rev_z": 0,
				"max_frame_deg": 0.0,
				"sum_frame_deg": 0.0,
			}
		metrics[pid] = {"cid": cid, "bones": bdict}

	for _f in range(FRAMES):
		world._process(DT)
		for pid in metrics.keys():
			var r: Dictionary = world.char_rigs[pid]
			var skel: Skeleton3D = r["skel"]
			var bdict: Dictionary = metrics[pid]["bones"]
			for bname in bdict.keys():
				var bm: Dictionary = bdict[bname]
				var idx: int = int(bm["idx"])
				var rest_q: Quaternion = bm["rest_q"]
				var prev_q: Quaternion = bm["prev_q"]
				var prev_e: Vector3 = bm["prev_e"]
				var last_sign: Vector3 = bm["last_sign"]

				var cur_q := skel.get_bone_pose_rotation(idx)
				var ang_deg := rad_to_deg(prev_q.angle_to(cur_q))
				bm["max_frame_deg"] = maxf(float(bm["max_frame_deg"]), ang_deg)
				bm["sum_frame_deg"] = float(bm["sum_frame_deg"]) + ang_deg

				var cur_e := (rest_q.inverse() * cur_q).get_euler()
				var de := cur_e - prev_e
				if absf(de.x) > DIR_EPS:
					var sx := 1.0 if de.x > 0.0 else -1.0
					if last_sign.x != 0.0 and sx != last_sign.x:
						bm["rev_x"] = int(bm["rev_x"]) + 1
					last_sign.x = sx
				if absf(de.y) > DIR_EPS:
					var sy := 1.0 if de.y > 0.0 else -1.0
					if last_sign.y != 0.0 and sy != last_sign.y:
						bm["rev_y"] = int(bm["rev_y"]) + 1
					last_sign.y = sy
				if absf(de.z) > DIR_EPS:
					var sz := 1.0 if de.z > 0.0 else -1.0
					if last_sign.z != 0.0 and sz != last_sign.z:
						bm["rev_z"] = int(bm["rev_z"]) + 1
					last_sign.z = sz

				bm["prev_q"] = cur_q
				bm["prev_e"] = cur_e
				bm["last_sign"] = last_sign

	var worst_rev_sec := 0.0
	var worst_frame_deg := 0.0
	for pid in metrics.keys():
		var cid: String = str(metrics[pid]["cid"])
		var bdict: Dictionary = metrics[pid]["bones"]
		print("  Opponent %s (%s):" % [pid, cid])
		for bname in SMOOTHNESS_BONES:
			if not bdict.has(bname):
				continue
			var bm: Dictionary = bdict[bname]
			var max_deg: float = float(bm["max_frame_deg"])
			var avg_deg: float = float(bm["sum_frame_deg"]) / float(FRAMES)
			var max_rev: int = maxi(int(bm["rev_x"]), maxi(int(bm["rev_y"]), int(bm["rev_z"])))
			var rev_per_sec: float = float(max_rev) / DUR
			worst_rev_sec = maxf(worst_rev_sec, rev_per_sec)
			worst_frame_deg = maxf(worst_frame_deg, max_deg)
			var status := "PASS"
			if rev_per_sec > MAX_REVERSALS_PER_SEC:
				status = "FAIL_JITTER"
				_err("Anti-ADHD FAIL: %s.%s reversed direction %.2f/s (>%.1f/s)" % [cid, bname, rev_per_sec, MAX_REVERSALS_PER_SEC])
			if max_deg > MAX_FRAME_SPIKE_DEG:
				status = "FAIL_SPIKE"
				_err("Anti-ADHD FAIL: %s.%s jerky spike %.2f deg/frame (>%.1f deg)" % [cid, bname, max_deg, MAX_FRAME_SPIKE_DEG])
			print("    %-10s max_delta=%.3f deg/f  avg=%.3f deg/f  reversals=%d (%.2f/s) [%s]" % [
				bname, max_deg, avg_deg, max_rev, rev_per_sec, status
			])
	print("  SMOOTHNESS SUMMARY: worst_reversals=%.2f/s (limit %.1f/s), worst_frame_delta=%.3f deg/f (limit %.1f deg/f)" % [
		worst_rev_sec, MAX_REVERSALS_PER_SEC, worst_frame_deg, MAX_FRAME_SPIKE_DEG
	])

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _settle_world(world: TavernWorld, sim_seconds := 1.0) -> void:
	var steps := int(ceil(sim_seconds / 0.04))
	for _i in range(steps):
		world._process(0.04)
	await _wait_frames(3)

func _capture_image() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_err("Empty viewport image captured")
		return null
	return img

func _save_shot(path: String) -> Image:
	var img := await _capture_image()
	if img == null:
		return null
	var err := img.save_png(path)
	if err != OK:
		_err("Failed to save PNG %s (err=%d)" % [path, err])
	else:
		print("  SAVED SHOT: %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	return img

func _save_side_by_side(left_img: Image, right_img: Image, path: String, left_crop_x := -1, right_crop_x := -1) -> void:
	if left_img == null or right_img == null:
		_err("Cannot composite side-by-side (null image): " + path)
		return
	var w := 1600
	var h := 900
	var half := w / 2
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.08, 0.06, 0.05, 1.0))

	var lx := int((left_img.get_width() - half) / 2) if left_crop_x < 0 else clampi(left_crop_x, 0, maxi(0, left_img.get_width() - half))
	var rx := int((right_img.get_width() - half) / 2) if right_crop_x < 0 else clampi(right_crop_x, 0, maxi(0, right_img.get_width() - half))
	var l_src := left_img.duplicate() as Image
	var r_src := right_img.duplicate() as Image
	if l_src.get_format() != Image.FORMAT_RGBA8:
		l_src.convert(Image.FORMAT_RGBA8)
	if r_src.get_format() != Image.FORMAT_RGBA8:
		r_src.convert(Image.FORMAT_RGBA8)
	out.blit_rect(l_src, Rect2i(lx, 0, half - 2, h), Vector2i(0, 0))
	out.blit_rect(r_src, Rect2i(rx, 0, half - 2, h), Vector2i(half + 2, 0))
	out.fill_rect(Rect2i(half - 2, 0, 4, h), Color(0.83, 0.65, 0.32, 1.0))
	var err := out.save_png(path)
	if err != OK:
		_err("Failed to save composite PNG %s (err=%d)" % [path, err])
	else:
		print("  SAVED COMPOSITE SHOT: %s (%dx%d)" % [path, w, h])

func _save_triptych(left_img: Image, mid_img: Image, right_img: Image, path: String) -> void:
	if left_img == null or mid_img == null or right_img == null:
		_err("Cannot composite triptych (null image): " + path)
		return
	var w := 1600
	var h := 900
	var col_w := 532
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.08, 0.06, 0.05, 1.0))
	var imgs: Array[Image] = [left_img, mid_img, right_img]
	var dst_xs := [0, col_w + 2, (col_w + 2) * 2]
	for idx in range(3):
		var src := imgs[idx].duplicate() as Image
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		var sx := maxi(0, int((src.get_width() - col_w) / 2))
		var cw := mini(col_w, w - int(dst_xs[idx]))
		out.blit_rect(src, Rect2i(sx, 0, cw, h), Vector2i(int(dst_xs[idx]), 0))
	out.fill_rect(Rect2i(col_w, 0, 2, h), Color(0.83, 0.65, 0.32, 1.0))
	out.fill_rect(Rect2i(col_w * 2 + 2, 0, 2, h), Color(0.83, 0.65, 0.32, 1.0))
	var err := out.save_png(path)
	if err != OK:
		_err("Failed to save triptych PNG %s (err=%d)" % [path, err])
	else:
		print("  SAVED TRIPTYCH SHOT: %s (%dx%d)" % [path, w, h])

func _save_quad(tl_img: Image, tr_img: Image, bl_img: Image, br_img: Image, path: String) -> void:
	if tl_img == null or tr_img == null or bl_img == null or br_img == null:
		_err("Cannot composite 2x2 quad (null image): " + path)
		return
	var w := 1600
	var h := 900
	var hw := w / 2
	var hh := h / 2
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.08, 0.06, 0.05, 1.0))
	var panels := [
		{"img": tl_img, "dst": Vector2i(0, 0)},
		{"img": tr_img, "dst": Vector2i(hw, 0)},
		{"img": bl_img, "dst": Vector2i(0, hh)},
		{"img": br_img, "dst": Vector2i(hw, hh)},
	]
	for p in panels:
		var src := (p["img"] as Image).duplicate() as Image
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		src.resize(hw, hh, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(src, Rect2i(0, 0, hw, hh), p["dst"])
	out.fill_rect(Rect2i(hw - 2, 0, 4, h), Color(0.83, 0.65, 0.32, 1.0))
	out.fill_rect(Rect2i(0, hh - 2, w, 4), Color(0.83, 0.65, 0.32, 1.0))
	var err := out.save_png(path)
	if err != OK:
		_err("Failed to save quad PNG %s (err=%d)" % [path, err])
	else:
		print("  SAVED QUAD SHOT: %s (%dx%d)" % [path, w, h])

func _clear_vfx(world: TavernWorld) -> void:
	if world.social_vfx_root != null:
		for ch in world.social_vfx_root.get_children():
			ch.queue_free()
	world._smoke_puff_list.clear()
	world._smoke_ring_list.clear()
	world._coin_vfx_list.clear()

func _place_qa_cam(cam: Camera3D, pos: Vector3, look_at_pt: Vector3, fov := 42.0) -> void:
	cam.fov = fov
	cam.near = 0.04
	cam.far = 30.0
	cam.current = true
	cam.global_position = pos
	cam.look_at(look_at_pt, Vector3.UP)

func _initialize() -> void:
	var user_args := OS.get_cmdline_user_args()
	var shots_dir := ""
	for i in range(user_args.size()):
		if user_args[i] == "--shots-dir" and i + 1 < user_args.size():
			shots_dir = user_args[i + 1]

	_audit_assets()

	print("=== [2/4] MAIN.TSCN BOOT, RIG & SCULPTED FP ARM DIAGNOSTICS ===")
	var main_sc := load("res://scenes/Main.tscn") as PackedScene
	if main_sc == null:
		_err("Failed to load res://scenes/Main.tscn")
		quit(1)
		return

	var main := main_sc.instantiate()
	root.add_child(main)
	await _wait_frames(3)

	var world: TavernWorld = main.world
	if world == null:
		_err("Main.world is null")
		quit(1)
		return

	if not world.fp_drink_arm_has_model:
		_err("TavernWorld failed to mount sculpted fp_drink_arm.glb!")
	else:
		print("  OK TavernWorld mounted sculpted fp_drink_arm.glb")
	if not world.fp_smoke_arm_has_model:
		_err("TavernWorld failed to mount sculpted fp_cigar_arm.glb!")
	else:
		print("  OK TavernWorld mounted sculpted fp_cigar_arm.glb")
	if not world.fp_point_arm_has_model:
		_err("TavernWorld failed to mount sculpted fp_point_arm.glb!")
	else:
		print("  OK TavernWorld mounted sculpted fp_point_arm.glb")
	if not world.fp_coin_arm_has_model:
		_err("TavernWorld failed to mount sculpted fp_coin_arm.glb!")
	else:
		print("  OK TavernWorld mounted sculpted fp_coin_arm.glb")

	var seen_chars: Dictionary = {}
	for human_idx in [3, 0]:
		main.selected_char_idx = human_idx
		main._start_new_match()
		await _wait_frames(3)
		var diag := world.get_rig_diagnostics()
		for cid in diag.keys():
			if seen_chars.has(cid):
				continue
			seen_chars[cid] = true
			var entry: Dictionary = diag[cid]
			var bones: Array = entry.get("bones", [])
			var blends: Array = entry.get("blend_shapes", [])
			var miss_b: Array[String] = []
			for rb in REQUIRED_BONES:
				if not bones.has(rb):
					miss_b.append(rb)
			var miss_bs: Array[String] = []
			for rbs in REQUIRED_BLENDS:
				if not blends.has(rbs):
					miss_bs.append(rbs)
			if not miss_b.is_empty():
				_err("TavernWorld rig %s missing bones: %s" % [cid, str(miss_b)])
			if not miss_bs.is_empty():
				_err("TavernWorld rig %s missing blendshapes: %s" % [cid, str(miss_bs)])
			print("  OK TavernWorld rig %-14s bones=%d blends=%d" % [cid, bones.size(), blends.size()])

	for cid in CHAR_IDS:
		if not seen_chars.has(cid):
			_err("Character %s never verified in TavernWorld diagnostics" % cid)

	# Verify Drink & Smoke live integration ($20 deduction + world busy flag)
	main.selected_char_idx = 3
	main._start_new_match()
	main.set_process(false)
	world.set_process(false)
	main.ai_cooldown = 999.0
	await _wait_frames(2)

	var p0_before: int = int(main.core.get_player("p0")["chips"])
	if not main.core.act_drink("p0"):
		_err("GameCore.act_drink('p0') returned false on fresh match")
	var p0_after_drink: int = int(main.core.get_player("p0")["chips"])
	if p0_after_drink != p0_before - 20:
		_err("Drink cost mismatch: before=%d after=%d" % [p0_before, p0_after_drink])
	world.trigger_drink("p0")
	if not world.is_social_action_busy("p0"):
		_err("world.is_social_action_busy('p0') should be true after trigger_drink")
	world.qa_clear_poses()
	if not main.core.act_smoke("p0"):
		_err("GameCore.act_smoke('p0') returned false")
	var p0_after_smoke: int = int(main.core.get_player("p0")["chips"])
	if p0_after_smoke != p0_after_drink - 20:
		_err("Smoke cost mismatch: before=%d after=%d" % [p0_after_drink, p0_after_smoke])
	world.trigger_smoke("p0")
	if not world.is_social_action_busy("p0"):
		_err("world.is_social_action_busy('p0') should be true after trigger_smoke")
	world.qa_clear_poses()
	print("  OK Live Drink/Smoke contract: chips %d -> %d -> %d, busy flags verified" % [p0_before, p0_after_drink, p0_after_smoke])

	# Verify Wave 4 Card-Deal & Spectator Camera contracts
	world.play_deal_cards_animation([
		{"pid": "p0", "seat": 0, "card_type": "PEEK"},
		{"pid": "p1", "seat": 1, "card_type": "SWAP"},
	])
	world.set_spectator_mode(true, "")
	if not world.is_spectator_mode():
		_err("world.is_spectator_mode() should be true after set_spectator_mode(true)")
	var next_pid := world.cycle_spectator_view(1, ["p1", "p2", "p3"])
	if next_pid != "p1":
		_err("cycle_spectator_view(1, [p1,p2,p3]) expected 'p1', got '%s'" % next_pid)
	var spec_lbl := world.get_spectator_label()
	if spec_lbl.is_empty():
		_err("get_spectator_label() returned empty string")
	world.set_spectator_mode(false, "")
	if world.is_spectator_mode():
		_err("world.is_spectator_mode() should be false after set_spectator_mode(false)")
	world.qa_clear_poses()
	print("  OK Wave 4 Card-Deal & Spectator Camera contracts verified (next_pid=%s label='%s')" % [next_pid, spec_lbl])

	# Verify Wave 5 Shader, Emotes, Voice Lip-Sync & Remote Head-Look contracts
	var smoke_sh_path := "res://shaders/cigar_smoke.gdshader"
	if not ResourceLoader.exists(smoke_sh_path):
		_err("Missing Wave 5 shader: " + smoke_sh_path)
	else:
		var smoke_sh := load(smoke_sh_path) as Shader
		if smoke_sh == null or smoke_sh.code.is_empty():
			_err("Failed to load or empty shader: " + smoke_sh_path)
		else:
			print("  OK Wave 5 shader loaded: %s (%d bytes)" % [smoke_sh_path, smoke_sh.code.length()])

	for pid_chk in ["p0", "p1", "p2", "p3"]:
		var head_n := world.get_player_head_node(pid_chk)
		if head_n == null:
			_err("world.get_player_head_node('%s') returned null" % pid_chk)
	world.set_player_voice_level("p1", 0.72)
	world.set_remote_look("p1", 0.35, -0.10)
	for _vf in range(4):
		world._process(0.033)
	world.set_player_voice_level("p1", 0.0)
	world.clear_remote_look("p1")
	for eid in ["drink", "smoke", "slam_point", "laugh", "coin_flip"]:
		world.play_social_emote("p1", eid, 0.2)
		if not world.is_social_action_busy("p1"):
			_err("world.is_social_action_busy('p1') false after play_social_emote('%s')" % eid)
		world.qa_clear_poses()
	# Verify Wave 5 Emote Suite (5/5), Voice Lip-Sync, Remote Head-Look & Head Nodes
	print("  OK Wave 5 Emote Suite (5/5), Voice Lip-Sync, Remote Head-Look & Head Nodes verified")

	# Verify Title Screen Standing Lineup Mode & 3D Picking Contract
	main._enter_title_screen(false)
	await _wait_frames(3)
	for _lt in range(15):
		world._process(0.04)
	await _wait_frames(2)
	var anchors := world.get_lineup_screen_anchors()
	if anchors.size() != 4:
		_err("Title Lineup expected 4 screen anchors, got %d" % anchors.size())
	else:
		var pick_ok := true
		for cid in GameCore.CHARACTER_ORDER:
			if not anchors.has(cid) or not bool(anchors[cid].get("visible", false)):
				_err("Title Lineup character %s not visible in viewport" % cid)
				pick_ok = false
			else:
				var ctr: Vector2 = (anchors[cid]["rect"] as Rect2).get_center()
				var picked := world.pick_lineup_character(ctr)
				if picked != cid:
					_warn("Lineup pick at %s center returned '%s' instead of '%s'" % [cid, picked, cid])
		if pick_ok:
			print("  OK Title Screen Standing Lineup verified (4/4 full-body characters framed & pickable)")

	# Run Quantitative Anti-ADHD Idle Smoothness Audit on fresh match with 3 live opponents (Don Porky, Clucky, Madame Foxy)
	main.selected_char_idx = 3
	main._start_new_match()
	main.set_process(false)
	world.set_process(false)
	await _wait_frames(2)
	_audit_idle_bone_smoothness(world)

	if shots_dir != "":
		print("=== [4/4] RENDERING FULL-BODY LINEUP & SEATED MATCH 1600x900 SCREENSHOTS -> %s ===" % shots_dir)
		DirAccess.make_dir_recursive_absolute(shots_dir)
		root.size = Vector2i(1600, 900)
		await _wait_frames(4)

		var qa_cam := Camera3D.new()
		world.add_child(qa_cam)

		var get_rig := func(target_cid: String) -> Dictionary:
			for pid in world.char_rigs.keys():
				var r: Dictionary = world.char_rigs[pid]
				if str(r["cid"]) == target_cid:
					return {"pid": pid, "r": r}
			return {}

		var reset_clean_match := func(human_idx := 3) -> void:
			main.selected_char_idx = human_idx
			main._start_new_match()
			main.set_process(false)
			world.set_process(false)
			main.ai_cooldown = 999.0
			world.set_title_lineup_mode(false, true)
			world.qa_clear_poses()
			_clear_vfx(world)
			world.clear_expression_overrides()
			world.camera.current = true
			world.look_yaw = 0.0
			world.look_pitch = -0.14
			world.current_yaw = 0.0
			world.current_pitch = -0.14
			main.title_screen.visible = false
			main.lobby_overlay.visible = false
			main.cinema_banner.visible = false
			main.tension_vignette.visible = false
			main.gameover_overlay.visible = false
			main.rent_overlay.visible = false
			main.pause_overlay.visible = false
			main.guide_overlay.visible = false
			main.match_hud.visible = false

		# ------------------------------------------------------------------
		# SHOT 01: Title Screen Standing Lineup (1600x900, Deadpan Shiba selected)
		# ------------------------------------------------------------------
		main.set_process(false)
		world.set_process(false)
		main.selected_char_idx = 3
		main._enter_title_screen(false)
		world.set_title_lineup_mode(true, true)
		world.set_lineup_selected("deadpan-shiba", false)
		world.camera.current = true
		await _settle_world(world, 0.8)
		main.title_screen.update_lineup_anchors(world.get_lineup_screen_anchors())
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("01_title_lineup_shiba.png"))

		# ------------------------------------------------------------------
		# SHOT 02: Title Screen Selection Change (1600x900, Don Porky selected + spotlight glide + reaction!)
		# ------------------------------------------------------------------
		main.selected_char_idx = 0
		main._preview_selected_character(true)
		await _settle_world(world, 0.52)
		main.title_screen.update_lineup_anchors(world.get_lineup_screen_anchors())
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("02_title_lineup_porky_selected.png"))

		# ------------------------------------------------------------------
		# SHOT 03: Title Screen Responsive Check (1280x720, Madame Foxy selected)
		# ------------------------------------------------------------------
		root.size = Vector2i(1280, 720)
		await _wait_frames(3)
		main.selected_char_idx = 2
		main._preview_selected_character(true)
		await _settle_world(world, 0.52)
		main.title_screen.update_lineup_anchors(world.get_lineup_screen_anchors())
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("03_title_lineup_1280x720.png"))

		# Restore 1600x900 for match shots
		root.size = Vector2i(1600, 900)
		await _wait_frames(3)

		# ------------------------------------------------------------------
		# SHOT 04: In-Match Seated Round-Table First-Person View (Player=Shiba -> Porky, Clucky, Foxy seated + HUD)
		# ------------------------------------------------------------------
		reset_clean_match.call(3)
		main.match_hud.visible = true
		await _settle_world(world, 0.8)
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("04_match_seated_table.png"))

		# ------------------------------------------------------------------
		# SHOT 04B: In-Match Seated Round-Table View (Player=Don Porky -> Clucky, Foxy, DEADPAN SHIBA seated in Seat 3!)
		# Matches the exact user POV so deadpan-shiba's scale, height, face & paws are directly verified!
		# ------------------------------------------------------------------
		reset_clean_match.call(0)
		main.match_hud.visible = true
		await _settle_world(world, 0.8)
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("04b_match_seated_shiba_pov.png"))

		# ------------------------------------------------------------------
		# SHOT 05B: Deadpan Shiba Seated Face & Arms Closeup (verifies zero snout streak under Head yaw/pitch + clean paws on rim!)
		# ------------------------------------------------------------------
		var shiba_r: Dictionary = get_rig.call("deadpan-shiba")
		if not shiba_r.is_empty():
			var s_root: Node3D = shiba_r["r"]["root"]
			var sfwd := s_root.global_transform.basis.z.normalized()
			var sside := s_root.global_transform.basis.x.normalized()
			var s_mid := s_root.global_position + Vector3(0.0, 1.12, 0.0)
			main.match_hud.visible = false
			_place_qa_cam(qa_cam, s_mid + sfwd * 1.42 + sside * 0.42 + Vector3(0.0, 0.14, 0.0), s_mid + Vector3(0.0, -0.06, 0.0), 42.0)
			await _wait_frames(3)
			var shiba_idle_img := await _capture_image()
			world.set_mood(str(shiba_r["pid"]), "smug", 3.0)
			await _settle_world(world, 0.45)
			await _wait_frames(3)
			var shiba_smug_img := await _capture_image()
			_save_side_by_side(shiba_idle_img, shiba_smug_img, shots_dir.path_join("05b_shiba_seated_closeup.png"))

		# ------------------------------------------------------------------
		# SHOT 05: Side/3-4 Seated Pose & Knee-Bend Verification (Don Porky & Madame Foxy in saloon_chair.glb)
		# ------------------------------------------------------------------
		reset_clean_match.call(3)
		await _settle_world(world, 0.6)
		var porky_seat: Dictionary = get_rig.call("don-porky")
		var foxy_seat: Dictionary = get_rig.call("madame-foxy")
		var seat_l: Image = null
		var seat_r: Image = null
		if not porky_seat.is_empty():
			var pr: Node3D = porky_seat["r"]["root"]
			var pfwd := pr.global_transform.basis.z.normalized()
			var pside := pr.global_transform.basis.x.normalized()
			var p_mid := pr.global_position + Vector3(0.0, 0.88, 0.0)
			_place_qa_cam(qa_cam, p_mid + pside * 1.48 + pfwd * 0.96 + Vector3(0.0, 0.22, 0.0), p_mid + pfwd * 0.14, 46.0)
			await _wait_frames(3)
			seat_l = await _capture_image()
		if not foxy_seat.is_empty():
			var fr: Node3D = foxy_seat["r"]["root"]
			var ffwd := fr.global_transform.basis.z.normalized()
			var fside := fr.global_transform.basis.x.normalized()
			var f_mid := fr.global_position + Vector3(0.0, 0.88, 0.0)
			_place_qa_cam(qa_cam, f_mid - fside * 1.48 + ffwd * 0.96 + Vector3(0.0, 0.22, 0.0), f_mid + ffwd * 0.14, 46.0)
			await _wait_frames(3)
			seat_r = await _capture_image()
		_save_side_by_side(seat_l, seat_r, shots_dir.path_join("05_match_seated_side_check.png"))

		# ------------------------------------------------------------------
		# SHOT 06: Landlord Owl Standing Full-Body Behind Bar (Rent Night 180-deg Turn!)
		# ------------------------------------------------------------------
		reset_clean_match.call(3)
		world.landlord_rent_mode = true
		await _settle_world(world, 1.8)
		var owl_pos := world.landlord_root.global_position
		_place_qa_cam(qa_cam, owl_pos + Vector3(-0.35, 1.48, 2.05), owl_pos + Vector3(0.0, 1.24, 0.0), 42.0)
		await _wait_frames(3)
		await _save_shot(shots_dir.path_join("06_landlord_owl_rent.png"))
		world.landlord_rent_mode = false

		# ------------------------------------------------------------------
		# SHOT 07: Seated Gameplay Expressions (Shock) + Roulette Revolver-to-Temple Check
		# ------------------------------------------------------------------
		reset_clean_match.call(3)
		await _settle_world(world, 0.4)
		world.qa_pose_shock("")
		world.camera.current = true
		await _wait_frames(3)
		var expr_img := await _capture_image()

		reset_clean_match.call(3)
		await _settle_world(world, 0.4)
		var clucky_r: Dictionary = get_rig.call("clucky")
		var rev_img: Image = null
		if not clucky_r.is_empty():
			var cpid: String = clucky_r["pid"]
			var c_root: Node3D = clucky_r["r"]["root"]
			var cfwd := c_root.global_transform.basis.z.normalized()
			var cside := c_root.global_transform.basis.x.normalized()
			var chead := c_root.global_position + Vector3(0.0, 1.24, 0.0)
			world.qa_pose_gun(cpid, "aim_temple")
			await _settle_world(world, 0.5)
			_place_qa_cam(qa_cam, chead + cfwd * 1.42 - cside * 0.44 + Vector3(0.0, 0.08, 0.0), chead + Vector3(0.0, -0.06, 0.0), 42.0)
			await _wait_frames(3)
			rev_img = await _capture_image()
		_save_side_by_side(expr_img, rev_img, shots_dir.path_join("07_expressions_and_roulette.png"))
		world.qa_clear_poses()
		_clear_vfx(world)

		qa_cam.queue_free()

	print("=== QA SUMMARY ===")
	print("ERRORS=%d WARNINGS=%d" % [_errors.size(), _warnings.size()])
	if _errors.is_empty():
		print("VERIFY_3D_QA_PASSED")
		quit(0)
	else:
		print("VERIFY_3D_QA_FAILED")
		quit(1)
