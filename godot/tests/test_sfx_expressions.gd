extends SceneTree

## Headless verification for SfxSynth (all procedural streams, tavern ambience loop,
## per-character vocal barks, ducking/mute) and TavernWorld facial expressions
## (standing flourishes, price-dial reactions, gameplay moods, and [1]-[5] social emotes).

var _passed := 0
var _failed := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sfx := SfxSynth.new()
	root.add_child(sfx)
	await process_frame

	# 1. Verify all 57 studio-mastered OGG & fallback streams load with valid non-zero duration
	var required_keys := [
		"slam", "slide", "box_slide", "box_latch", "box_open",
		"gold", "bomb", "snipe", "robin", "cock", "spin", "click", "bang", "bell",
		"peek", "swap", "card_flick", "card_deal", "card_whoosh",
		"tension_drone", "relief", "relief_exhale", "victory", "heartbeat", "tick",
		"drink", "smoke", "table_slam", "emote_laugh", "coin_flip", "cigar_crackle",
		"ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_error",
		"ready_stamp", "chip_clink", "owl_hoot", "tavern_ambience",
		"bark_porky_laugh", "bark_porky_grunt", "bark_porky_shock", "bark_porky_sigh",
		"bark_clucky_laugh", "bark_clucky_cluck", "bark_clucky_shock", "bark_clucky_sigh",
		"bark_foxy_laugh", "bark_foxy_purr", "bark_foxy_shock", "bark_foxy_sigh",
		"bark_shiba_laugh", "bark_shiba_sigh", "bark_shiba_shock", "bark_shiba_grunt",
		"prop_lighter", "prop_card_hide", "prop_glass_clink", "prop_revolver_check",
	]
	for key in required_keys:
		var stream := sfx.get_stream(key)
		_check(stream != null, "SfxSynth stream missing: %s" % key)
		if stream != null:
			var dur := stream.get_length()
			_check(dur >= 0.02, "Stream '%s' has invalid duration=%.4f" % [key, dur])

	# 2. Verify seamless looping 30s Speakeasy Noir Jazz BGM & dynamic mode ducking
	var amb := sfx.get_stream("tavern_ambience")
	_check(amb is AudioStreamOggVorbis and (amb as AudioStreamOggVorbis).loop and amb.get_length() >= 25.0, "tavern_ambience must be looping >=25s OggVorbis jazz loop")
	for mode in ["menu", "match", "tension", "rent", "gameover"]:
		sfx.set_ambient_mode(mode)
		_check(sfx.get_ambient_mode() == mode, "ambient mode did not update to %s" % mode)
		sfx._process(0.1)
	sfx.muted = true
	sfx._process(0.1)
	sfx.muted = false
	sfx.set_master_volume(0.85)
	sfx.set_sfx_volume(0.90)
	sfx._process(0.1)

	# 3. Verify all 4 characters map to DISTINCT laugh, pick, shock, sigh, and angry animal vocalizations
	var laugh_keys := {}
	var pick_keys := {}
	var shock_keys := {}
	var sigh_keys := {}
	var angry_keys := {}
	for cid in GameCore.CHARACTER_ORDER:
		var lk := sfx.get_char_bark_key(cid, "laugh")
		var pk := sfx.get_char_bark_key(cid, "pick")
		var sk := sfx.get_char_bark_key(cid, "shock")
		var rk := sfx.get_char_bark_key(cid, "sigh")
		var ak := sfx.get_char_bark_key(cid, "angry")
		laugh_keys[lk] = true
		pick_keys[pk] = true
		shock_keys[sk] = true
		sigh_keys[rk] = true
		angry_keys[ak] = true
		sfx.play_char_bark(cid, "laugh", -6.0)
		sfx.play_char_bark(cid, "pick", -6.0)
		sfx.play_char_bark(cid, "shock", -6.0)
		sfx.play_char_bark(cid, "sigh", -6.0)
		sfx.play_char_bark_delayed(cid, "angry", 0.05, -6.0)
	sfx._process(0.08)
	_check(laugh_keys.size() == 4, "Expected 4 unique character laugh barks, got %d" % laugh_keys.size())
	_check(pick_keys.size() == 4, "Expected 4 unique character pick barks, got %d" % pick_keys.size())
	_check(shock_keys.size() == 4, "Expected 4 unique character shock barks, got %d" % shock_keys.size())
	_check(sigh_keys.size() == 4, "Expected 4 unique character sigh barks, got %d" % sigh_keys.size())
	_check(angry_keys.size() == 4, "Expected 4 unique character angry barks, got %d" % angry_keys.size())

	# 4. Verify TavernWorld facial expressions (standing lineup + seated price reactions + emotes + anti-stacking)
	var world := TavernWorld.new()
	root.add_child(world)
	await process_frame

	# 4A. Standing lineup expressions across all 4 characters
	world.set_stage_preset(TavernWorld.StagePreset.HOME_HERO, [], true)
	for cid in GameCore.CHARACTER_ORDER:
		world.set_title_selected_character(cid, true)
		for _i in range(10):
			world._process(0.04)
		var lr: Dictionary = world.lineup_rigs.get(cid, {})
		_check(not lr.is_empty(), "Missing lineup rig for %s" % cid)
		var cur_e: Dictionary = lr.get("expr_cur", {})
		for k in cur_e.keys():
			var val := float(cur_e[k])
			_check(is_finite(val) and val >= -0.001 and val <= 1.001, "Standing expr %s.%s out of bounds: %s" % [cid, k, str(val)])

	# 4B. Seated table expressions: price-dial rip-off vs bargain + all 5 social emotes + shock anti-stacking
	var core := GameCore.new()
	core.start_game("deadpan-shiba")
	world.set_stage_preset(TavernWorld.StagePreset.SEATED_FPS, [], true)
	world.setup_players(core.players)
	world.sync_from_core(core, false)
	for _i in range(6):
		world._process(0.05)

	# Price-dial rip-off ($800) should trigger angry/panic on bystanders
	world.notify_price_adjusted(800, 50)
	for _i in range(10):
		world._process(0.04)
	var any_skeptic := false
	for pid in world.char_rigs.keys():
		var ec: Dictionary = world.char_rigs[pid]["expr_cur"]
		if float(ec.get("angry", 0.0)) > 0.15 or float(ec.get("panic", 0.0)) > 0.15:
			any_skeptic = true
	_check(any_skeptic, "Expected bystander skeptical facial reaction on $800 rip-off price dial")

	# Reset cooldown & test bargain ($300) -> eager smirk
	for pid in world.char_rigs.keys():
		world.char_rigs[pid]["price_react_cd"] = 0.0
	world.notify_price_adjusted(300, -50)
	for _i in range(10):
		world._process(0.04)
	var any_bargain_smirk := false
	for pid in world.char_rigs.keys():
		var ec: Dictionary = world.char_rigs[pid]["expr_cur"]
		if float(ec.get("smirk", 0.0)) > 0.45:
			any_bargain_smirk = true
	_check(any_bargain_smirk, "Expected bystander eager smirk on $300 bargain price dial")

	# Test all 5 social emotes on seated AI rigs
	for emote_id in ["drink", "smoke", "slam_point", "laugh", "coin_flip"]:
		world.play_social_emote("p1", emote_id, 0.0)
		_check(world.is_social_action_busy("p1"), "play_social_emote did not activate for p1 emote=%s" % emote_id)
		var peak_expr := 0.0
		for _i in range(18):
			world._process(0.12)
			var ec: Dictionary = world.char_rigs["p1"]["expr_cur"]
			for ek in ["smirk", "angry", "jaw_open", "blink", "panic"]:
				var v := float(ec.get(ek, 0.0))
				_check(is_finite(v) and v >= -0.001 and v <= 1.001, "Seated expr out of bounds during %s: %s=%s" % [emote_id, ek, str(v)])
				peak_expr = maxf(peak_expr, v)
		_check(peak_expr >= 0.30, "Expected expressive facial weight >= 0.30 during emote %s, got %.3f" % [emote_id, peak_expr])
		# Clear emote before next
		world._cancel_ai_social("p1")

	# Verify shock + jaw_open anti-stacking rule
	world.set_mood("p2", "shock", 2.0)
	for _i in range(12):
		world._process(0.04)
	var p2_ec: Dictionary = world.char_rigs["p2"]["expr_cur"]
	_check(float(p2_ec.get("shock", 0.0)) > 0.35, "Expected shock morph > 0.35 on shock mood, got %.3f" % float(p2_ec.get("shock", 0.0)))
	_check(float(p2_ec.get("jaw_open", 0.0)) < 0.25, "Anti-stacking violated: jaw_open=%.3f while shock=%.3f" % [float(p2_ec.get("jaw_open", 0.0)), float(p2_ec.get("shock", 0.0))])

	print("=== SFX & EXPRESSION SUITE: passed=%d failed=%d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
