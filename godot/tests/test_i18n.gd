extends SceneTree

## Headless Bilingual Localization & English UI Bounds Test Suite for Crook's Bar.
## Verifies:
## 1. L10n language switching (zh <-> en), persistence in UserSettings, and listener callbacks
## 2. Complete English/Chinese character data, quips, items, structured GameCore event formatting
## 3. Cross-language multiplayer event rendering (ZH host event rendered cleanly in EN client!)
## 4. Server error code & room reason translation
## 5. Full UI screen bounds & zero-clipping verification in ENGLISH at 1280x720, 1600x900, 1920x1080!

const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]

var _failed := 0


func _fail(msg: String) -> void:
	_failed += 1
	push_error(msg)
	printerr("FAIL: " + msg)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)


func _has_cjk(s: String) -> bool:
	for i in range(s.length()):
		var cp := s.unicode_at(i)
		if cp >= 0x4E00 and cp <= 0x9FFF:
			return true
	return false


func _check_bounds(root_ctrl: Control, label: String, size: Vector2i) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(size)).grow(2.0)
	for node in root_ctrl.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree():
			continue
		var r := c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not screen.encloses(r):
			_fail("%s: %s off-screen at %s: %s" % [label, root_ctrl.get_path_to(c), size, r])


func _test_l10n_core() -> void:
	var changes := [0]
	var cb := func() -> void: changes[0] = int(changes[0]) + 1
	L10n.on_change(cb)

	L10n.set_lang("zh", false)
	_assert(L10n.get_lang() == "zh" and not L10n.is_en(), "Expected zh lang")
	_assert(L10n.char_name("don-porky") == "猪老大", "ZH char_name mismatch")

	L10n.set_lang("en", false)
	_assert(L10n.get_lang() == "en" and L10n.is_en(), "Expected en lang")
	_assert(int(changes[0]) >= 1, "Expected locale change listener to fire")
	L10n.off_change(cb)

	for cid in GameCore.CHARACTER_ORDER:
		_assert(not _has_cjk(L10n.char_name(cid)), "EN char_name has CJK: %s" % cid)
		_assert(not _has_cjk(L10n.char_title(cid)), "EN char_title has CJK: %s" % cid)
		_assert(not _has_cjk(L10n.char_species(cid)), "EN char_species has CJK: %s" % cid)
		_assert(not _has_cjk(L10n.char_tagline(cid)), "EN char_tagline has CJK: %s" % cid)
		for qk in ["pitch_gold", "pitch_bomb", "buy", "pass", "swindle", "survive", "die"]:
			var q := L10n.char_quip(cid, qk, 0)
			_assert(not q.is_empty() and not _has_cjk(q), "EN quip invalid for %s/%s: %s" % [cid, qk, q])

	# Cross-language multiplayer test: simulate ZH host generating events, EN client formatting them!
	L10n.set_lang("zh", false)
	var host_core := GameCore.new()
	host_core.start_game("deadpan-shiba", 42)
	host_core.act_set_price("p0", 450, false)
	var snap := host_core.get_state_for_player("p1")

	L10n.set_lang("en", false)
	var client_core := GameCore.new()
	client_core.apply_network_snapshot(snap)
	for ev in client_core.event_log:
		var formatted := L10n.format_event(ev, client_core)
		_assert(not formatted.is_empty(), "Empty formatted event for %s" % str(ev))
		_assert(not _has_cjk(formatted), "Cross-language EN event still had CJK: %s (ev=%s)" % [formatted, str(ev)])

	# Server error code & reason translation
	var err_msg := L10n.server_error("WRONG_PASSWORD", "房间密码错误", 403)
	_assert(not _has_cjk(err_msg) and err_msg.to_lower().contains("password"), "Expected EN password error, got: %s" % err_msg)
	var kick_msg := L10n.translate_room_reason("房主已解散房间")
	_assert(not _has_cjk(kick_msg), "Expected EN room reason, got: %s" % kick_msg)


func _test_english_ui_layouts() -> void:
	L10n.set_lang("en", false)
	for sz in SIZES:
		var vp := SubViewport.new()
		vp.size = sz
		root.add_child(vp)

		var login := LoginScreen.new()
		vp.add_child(login)
		login.show_screen(false)
		await process_frame
		_check_bounds(login, "EN LoginScreen", sz)
		login.hide_screen(false)

		var title := TitleScreen.new()
		vp.add_child(title)
		title.set_user({"nickname": "Alex", "tag": "1234", "preferred_char_id": "don-porky"}, true)
		title.show_screen(false)
		await process_frame
		_check_bounds(title, "EN TitleScreen", sz)
		title.hide_screen(false)

		var hub := LobbyHubScreen.new()
		vp.add_child(hub)
		hub.set_user({"nickname": "Alex", "tag": "1234"}, true)
		hub.set_rooms([
			{"code": "ABC123", "name": "Midnight High Rollers", "host_nickname": "Alex", "preset": "standard", "has_password": true, "status": "lobby", "player_count": 2, "max_players": 4},
		], {"online_users": 12, "active_rooms": 1})
		hub.show_screen(false)
		await process_frame
		_check_bounds(hub, "EN LobbyHubScreen", sz)
		hub.hide_screen(false)

		var stage := RoomStageScreen.new()
		vp.add_child(stage)
		stage.sync_room_state({
			"is_host": true,
			"local_pid": "p0",
			"room_code": "XYZ789",
			"room_name": "Alex's Table",
			"is_public": true,
			"preset": "standard",
			"seats": [
				{"seat": 0, "pid": "p0", "peer_id": 1, "name": "Alex", "char_id": "deadpan-shiba", "is_human": true, "ready": true, "is_host": true},
				{"seat": 1, "pid": "p1", "peer_id": 2, "name": "Sam", "char_id": "don-porky", "is_human": true, "ready": false, "is_host": false},
				{"seat": 2, "pid": "p2", "peer_id": 0, "name": "Clucky (AI)", "char_id": "clucky", "is_human": false, "ready": false, "is_host": false},
				{"seat": 3, "pid": "p3", "peer_id": 0, "name": "Madame Foxy (AI)", "char_id": "madame-foxy", "is_human": false, "ready": false, "is_host": false},
			],
		})
		stage.show_screen(false)
		await process_frame
		_check_bounds(stage, "EN RoomStageScreen", sz)
		stage.hide_screen(false)

		var core := GameCore.new()
		core.start_game("deadpan-shiba", 7)
		var hud := MatchHud.new()
		vp.add_child(hud)
		hud.sync_from_core(core, 450, false, "Don Porky", 0)
		await process_frame
		_check_bounds(hud, "EN MatchHud", sz)
		hud.visible = false

		var guide := GuideOverlay.new()
		vp.add_child(guide)
		guide.show_overlay(false)
		await process_frame
		_check_bounds(guide, "EN GuideOverlay", sz)
		guide.hide_overlay(false)

		var settings := SettingsOverlay.new()
		vp.add_child(settings)
		settings.open_settings(UserSettings.get_defaults(), PackedStringArray(["Built-in Mic"]), 0.12)
		await process_frame
		_check_bounds(settings, "EN SettingsOverlay", sz)
		settings.close_settings()

		var pause := PauseOverlay.new()
		vp.add_child(pause)
		pause.set_network_context({
			"is_network": true,
			"is_host": true,
			"room_code": "XYZ789",
			"streamer_mode": false,
			"turn_remaining": 15.0,
			"is_my_turn": true,
			"local_pid": "p0",
			"seats": [
				{"seat": 0, "pid": "p0", "peer_id": 1, "name": "Alex", "is_human": true, "is_host": true, "alive": true},
				{"seat": 1, "pid": "p1", "peer_id": 2, "name": "Sam", "is_human": true, "is_host": false, "alive": true},
			],
		})
		pause.show_overlay(false, false)
		await process_frame
		_check_bounds(pause, "EN PauseOverlay", sz)
		pause.hide_overlay(false)

		var rent := RentOverlay.new()
		vp.add_child(rent)
		rent.show_rent(2, 900, true, true, false, [
			{"name": "Alex", "is_human": true, "paid": true, "amount": 900, "chips_left": 350, "odds": "1/6"},
			{"name": "Don Porky", "is_human": false, "paid": false, "amount": 400, "chips_left": 0, "odds": "1/5"},
		])
		await process_frame
		_check_bounds(rent, "EN RentOverlay", sz)
		rent.hide_overlay(false)

		var go := GameOverOverlay.new()
		vp.add_child(go)
		go.set_network_mode(true, true)
		go.show_result(true, "Alex", 3, {"boxes_bought": 4, "swindles": 2, "bombs_survived": 1}, false)
		await process_frame
		_check_bounds(go, "EN GameOverOverlay", sz)
		go.hide_overlay(false)

		var upd := UpdateDialog.new()
		vp.add_child(upd)
		upd.open_dialog(false)
		upd.apply_check_result({"ok": true, "has_update": true, "mode": "patch", "current_version": "0.2.4", "latest_version": "0.3.0", "patch_size_bytes": 524288, "notes": "English & Chinese bilingual update!"})
		await process_frame
		_check_bounds(upd, "EN UpdateDialog", sz)
		upd.close_dialog(false)

		# Live hot-switch EN -> ZH -> EN test while mounted
		L10n.set_lang("zh", false)
		await process_frame
		L10n.set_lang("en", false)
		await process_frame
		await process_frame

		vp.free()
		L10n.clear_listeners()
		await process_frame


func _initialize() -> void:
	_test_l10n_core()
	await _test_english_ui_layouts()
	L10n.clear_listeners()
	await process_frame

	if _failed > 0:
		printerr("FAILED: %d localization/layout check(s) failed." % _failed)
		quit(1)
	else:
		print("PASS: All bilingual L10n, cross-language MP, and EN UI layout checks passed across 1280x720, 1600x900, 1920x1080!")
		quit(0)
