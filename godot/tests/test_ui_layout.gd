extends SceneTree

## Headless UI layout, ScreenRouter exclusivity, focus, and non-overlap verification suite for Crook's Bar.
## Checks 1600x900 (base), 1280x720 (expand), and 1920x1080 across all screens & modals:
## - ScreenRouter strict single-screen exclusivity across LOGIN -> HOME -> LOBBY_HUB -> ROOM_STAGE -> IN_MATCH -> RENT_SHOWDOWN -> GAME_OVER -> HOME
## - LoginScreen (account+password only, zero guest button, login+register tabs, brass CTA, server URL)
## - TitleScreen (HOME: AccountBadge, 5 menu actions, 4 portrait switcher buttons, zero old foot-plates)
## - LobbyHubScreen (zero raw IP/Port in main view, public room list, 6-char room code input, create room card)
## - LanFallbackDialog (Layer-40 isolated ENet host/join modal)
## - RoomStageScreen (Room Code + Streamer Mode ••••••, sliding Rules Drawer vertical fit, 4 seat plates aligned via update_seat_anchors)
## - PauseOverlay (Solo vs Online with Room Code + Streamer Mask + LAN fallback)
## - GameOverOverlay, SettingsOverlay, ToastStack, ConfirmDialog, MatchHud, GuideOverlay, RentOverlay, CinemaBanner, TensionVignette

const SIZES: Array[Vector2i] = [
	Vector2i(1600, 900),
	Vector2i(1280, 720),
	Vector2i(1920, 1080),
]

var _failed := 0

func _fail(msg: String) -> void:
	_failed += 1
	push_error(msg)
	printerr("FAIL: " + msg)

func _check_bounds(_vp: SubViewport, root_ctrl: Control, label: String, size: Vector2i) -> void:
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

func _count_visible_buttons_with_text(root_ctrl: Control, needle: String) -> int:
	var count := 0
	var low_needle := needle.to_lower()
	for node in root_ctrl.find_children("*", "Button", true, false):
		var b := node as Button
		if not b.is_visible_in_tree():
			continue
		if b.text.to_lower().contains(low_needle):
			count += 1
			continue
		for ch in b.find_children("*", "Label", true, false):
			var l := ch as Label
			if l.is_visible_in_tree() and l.text.to_lower().contains(low_needle):
				count += 1
				break
	return count

func _has_visible_text_matching(root_ctrl: Control, needle: String) -> bool:
	var low_needle := needle.to_lower()
	for node in root_ctrl.find_children("*", "Label", true, false):
		var l := node as Label
		if l.is_visible_in_tree() and l.text.to_lower().contains(low_needle):
			return true
	for node in root_ctrl.find_children("*", "LineEdit", true, false):
		var le := node as LineEdit
		if le.is_visible_in_tree():
			if le.text.to_lower().contains(low_needle) or le.placeholder_text.to_lower().contains(low_needle):
				return true
	return false

func _test_screen_router_exclusivity() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	root.add_child(vp)

	var router := ScreenRouter.new()
	vp.add_child(router)

	var login := LoginScreen.new()
	var title := TitleScreen.new()
	var hub := LobbyHubScreen.new()
	var stage := RoomStageScreen.new()
	var rent := RentOverlay.new()
	var go := GameOverOverlay.new()

	for ctrl in [login, title, hub, stage, rent, go]:
		vp.add_child(ctrl)

	router.register_screen(ScreenRouter.Screen.LOGIN, login)
	router.register_screen(ScreenRouter.Screen.HOME, title)
	router.register_screen(ScreenRouter.Screen.LOBBY_HUB, hub)
	router.register_screen(ScreenRouter.Screen.ROOM_STAGE, stage)
	router.register_screen(ScreenRouter.Screen.RENT_SHOWDOWN, rent)
	router.register_screen(ScreenRouter.Screen.GAME_OVER, go)
	await process_frame

	var transitions: Array[int] = [
		ScreenRouter.Screen.LOGIN,
		ScreenRouter.Screen.HOME,
		ScreenRouter.Screen.LOBBY_HUB,
		ScreenRouter.Screen.ROOM_STAGE,
		ScreenRouter.Screen.IN_MATCH,
		ScreenRouter.Screen.RENT_SHOWDOWN,
		ScreenRouter.Screen.GAME_OVER,
		ScreenRouter.Screen.HOME,
	]

	for target_screen in transitions:
		router.go_to(target_screen, false)
		await process_frame
		var vis: Array[int] = router.get_visible_registered_screens()
		if vis.size() > 1:
			_fail("ScreenRouter exclusivity VIOLATED at screen %d: visible=%s" % [target_screen, str(vis)])
		if target_screen == ScreenRouter.Screen.IN_MATCH:
			if not vis.is_empty():
				_fail("ScreenRouter IN_MATCH must hide all registered Layer-30 screens, got %s" % str(vis))
		else:
			if vis.size() != 1 or vis[0] != target_screen:
				_fail("ScreenRouter expected only screen %d visible, got %s" % [target_screen, str(vis)])

	vp.free()

func _initialize() -> void:
	L10n.set_lang("zh", false)
	await _test_screen_router_exclusivity()

	var core := GameCore.new()
	core.start_game("deadpan-shiba", 2026)

	var sample_user: Dictionary = {
		"id": "u_test_1",
		"username": "shiba_boss",
		"nickname": "柴探长",
		"tag": "4821",
		"preferred_char_id": "deadpan-shiba",
	}

	var sample_rooms: Array = [
		{
			"code": "A7K9P2",
			"name": "午夜黑箱老千局",
			"host_nickname": "柴探长",
			"preset": "standard",
			"has_password": false,
			"status": "lobby",
			"player_count": 2,
			"max_players": 4,
		},
		{
			"code": "B3M8Q5",
			"name": "极速收租VIP桌",
			"host_nickname": "狐老板",
			"preset": "blitz",
			"has_password": true,
			"status": "lobby",
			"player_count": 3,
			"max_players": 4,
		},
	]

	var sample_outcomes: Array = [
		{"name": "柴探长 (你)", "is_human": true, "paid": true, "amount": 900, "chips_left": 550, "odds": "1/6"},
		{"name": "猪老大", "is_human": false, "paid": false, "amount": 350, "chips_left": 0, "odds": "1/4"},
		{"name": "歪嘴鸡", "is_human": false, "paid": true, "amount": 900, "chips_left": 200, "odds": "1/5"},
		{"name": "狐老板", "is_human": false, "paid": false, "amount": 100, "chips_left": 0, "odds": "1/3"},
	]

	var sample_net_seats: Array = [
		{"seat": 0, "pid": "p0", "peer_id": 1, "name": "柴探长", "char_id": "deadpan-shiba", "is_human": true, "ready": true, "is_host": true, "alive": true},
		{"seat": 1, "pid": "p1", "peer_id": 2, "name": "阿狐", "char_id": "madame-foxy", "is_human": true, "ready": true, "is_host": false, "alive": true},
		{"seat": 2, "pid": "p2", "peer_id": 0, "name": "猪老大 (AI)", "char_id": "don-porky", "is_human": false, "ready": true, "is_host": false, "alive": true},
		{"seat": 3, "pid": "p3", "peer_id": 0, "name": "歪嘴鸡 (AI)", "char_id": "clucky", "is_human": false, "ready": true, "is_host": false, "alive": false},
	]

	for size in SIZES:
		# 0. LoginScreen (zero guest button, login + register tabs, brass CTA, server URL toggle)
		var vp0 := SubViewport.new()
		vp0.size = size
		root.add_child(vp0)
		var login := LoginScreen.new()
		vp0.add_child(login)
		await process_frame
		login.prefill("shiba_boss", "http://127.0.0.1:8080", true)
		login.set_server_status(true, "服务在线 · 12人在线")
		login.show_screen(false)
		await process_frame
		await process_frame
		_check_bounds(vp0, login, "LoginScreen[login]", size)
		if _count_visible_buttons_with_text(login, "游客") > 0 or _count_visible_buttons_with_text(login, "guest") > 0:
			_fail("LoginScreen must NOT contain any guest login button at %s" % size)
		if _count_visible_buttons_with_text(login, "服务器地址") > 0:
			_fail("LoginScreen must NOT expose server URL toggle/field to players at %s" % size)
		if not login._tab_login_btn.visible or not login._tab_register_btn.visible:
			_fail("LoginScreen must display login and register tabs at %s" % size)
		if not login._submit_btn.visible:
			_fail("LoginScreen must display primary brass CTA at %s" % size)
		if vp0.gui_get_focus_owner() == null:
			_fail("LoginScreen[login] has no focus owner at %s" % size)

		login._set_mode("register", false)
		await process_frame
		await process_frame
		_check_bounds(vp0, login, "LoginScreen[register]", size)
		if not login._nick_row.visible or not login._confirm_row.visible:
			_fail("LoginScreen register rows not visible at %s" % size)
		vp0.free()

		# 1. TitleScreen (HOME: AccountBadge, 5 menu actions, 4 portrait buttons, zero old foot-plates)
		var vp1 := SubViewport.new()
		vp1.size = size
		root.add_child(vp1)
		var title := TitleScreen.new()
		vp1.add_child(title)
		await process_frame
		title.set_user(sample_user, true)
		title.show_screen(false)
		await process_frame
		if "_foot_plates" in title:
			_fail("TitleScreen must NOT contain legacy _foot_plates at %s" % size)
		if not title._account_badge.is_visible_in_tree():
			_fail("TitleScreen must display AccountBadge at %s" % size)
		if title._action_btns.size() != 5:
			_fail("TitleScreen must have 5 menu actions (Multiplayer/Solo/Guide/Settings/Quit), found %d" % title._action_btns.size())
		if title._portrait_btns.size() != 4:
			_fail("TitleScreen must have 4 portrait switcher buttons, found %d" % title._portrait_btns.size())
		if _count_visible_buttons_with_text(title, "联机开黑") < 1 or _count_visible_buttons_with_text(title, "系统设置") < 1:
			_fail("TitleScreen must expose '联机开黑' and '系统设置' buttons at %s" % size)
		if not title.is_action_bar_focused():
			_fail("TitleScreen must focus action menu by default at %s" % size)
		title.focus_action_bar(3)
		await process_frame
		if not title.is_action_bar_focused():
			_fail("TitleScreen.focus_action_bar(3) must keep is_action_bar_focused() == true at %s" % size)
		for ci in range(4):
			title.set_selected_character(ci, false)
			await process_frame
			await process_frame
			_check_bounds(vp1, title, "TitleScreen[char=%d]" % ci, size)
			var left_r := title._left_panel.get_global_rect()
			var badge_r := title._account_badge.get_global_rect()
			var card_r := title._showcase_card.get_global_rect()
			if left_r.intersects(badge_r):
				_fail("TitleScreen[char=%d] left menu overlaps AccountBadge at %s" % [ci, size])
			if left_r.intersects(card_r):
				_fail("TitleScreen[char=%d] left menu overlaps ShowcaseCard at %s" % [ci, size])
			if badge_r.intersects(card_r):
				_fail("TitleScreen[char=%d] AccountBadge overlaps ShowcaseCard at %s" % [ci, size])
		if vp1.gui_get_focus_owner() == null:
			_fail("TitleScreen has no focus owner at %s" % size)
		vp1.free()

		# 2. LobbyHubScreen (zero raw IP/Port in main view, room list, room code input, create room card)
		var vp_hub := SubViewport.new()
		vp_hub.size = size
		root.add_child(vp_hub)
		var hub := LobbyHubScreen.new()
		vp_hub.add_child(hub)
		await process_frame
		hub.set_user(sample_user, true)
		hub.set_rooms(sample_rooms, {"online_users": 18, "active_rooms": 2})
		hub.show_screen(false)
		await process_frame
		await process_frame
		_check_bounds(vp_hub, hub, "LobbyHubScreen[populated]", size)
		if _has_visible_text_matching(hub, "192.168") or _has_visible_text_matching(hub, "127.0.0.1") or _has_visible_text_matching(hub, "24567"):
			_fail("LobbyHubScreen must NOT expose raw IP/Port text in main view at %s" % size)
		if hub._rooms_list.get_child_count() != 2 or hub._empty_state.visible:
			_fail("LobbyHubScreen must render 2 room cards and hide empty state at %s" % size)
		if not hub._code_edit.is_visible_in_tree() or not hub._create_cta_btn.is_visible_in_tree():
			_fail("LobbyHubScreen must show Room Code input and Create Table CTA at %s" % size)
		if vp_hub.gui_get_focus_owner() == null:
			_fail("LobbyHubScreen has no focus owner at %s" % size)

		hub.set_rooms([], {"online_users": 1, "active_rooms": 0})
		await process_frame
		_check_bounds(vp_hub, hub, "LobbyHubScreen[empty]", size)
		if not hub._empty_state.visible:
			_fail("LobbyHubScreen must show empty state when rooms list is empty at %s" % size)
		vp_hub.free()

		# 3. LanFallbackDialog (Layer-40 modal)
		var vp_lan := SubViewport.new()
		vp_lan.size = size
		root.add_child(vp_lan)
		var lan := LanFallbackDialog.new()
		vp_lan.add_child(lan)
		await process_frame
		lan.open_dialog("192.168.1.42", "柴探长", "deadpan-shiba", false)
		await process_frame
		await process_frame
		if not lan.is_open():
			_fail("LanFallbackDialog must report is_open() == true after open_dialog")
		_check_bounds(vp_lan, lan, "LanFallbackDialog[idle]", size)
		if vp_lan.gui_get_focus_owner() == null:
			_fail("LanFallbackDialog has no focus owner at %s" % size)
		lan.set_connecting(true, "正在连接 192.168.1.42:24567…")
		await process_frame
		_check_bounds(vp_lan, lan, "LanFallbackDialog[connecting]", size)
		if not lan._cancel_btn.visible or lan._host_btn.visible:
			_fail("LanFallbackDialog[connecting] must swap Host/Join for Cancel button at %s" % size)
		lan.set_error("连接超时")
		await process_frame
		_check_bounds(vp_lan, lan, "LanFallbackDialog[error]", size)
		lan.close_dialog(false)
		if lan.is_open():
			_fail("LanFallbackDialog must report is_open() == false after close_dialog")
		vp_lan.free()

		# 4. RoomStageScreen (Room Code + Streamer Mode ••••••, Rules Drawer vertical fit, 4 seat plates aligned via update_seat_anchors)
		var vp_stage := SubViewport.new()
		vp_stage.size = size
		root.add_child(vp_stage)
		var stage := RoomStageScreen.new()
		vp_stage.add_child(stage)
		await process_frame
		stage.sync_room_state({
			"is_host": true,
			"local_pid": "p0",
			"room_code": "A7K9P2",
			"room_name": "午夜黑箱老千局",
			"is_public": true,
			"preset": "standard",
			"rules": GameCore.get_default_rules(),
			"can_start": {"ok": true, "reason": ""},
			"countdown": 0,
			"seats": sample_net_seats,
		})
		stage.show_screen(false)
		await process_frame

		var mock_anchors: Array = [
			{"visible": true, "seat_idx": 0, "char_id": "deadpan-shiba", "foot": Vector2(float(size.x) * 0.19, float(size.y) * 0.67)},
			{"visible": true, "seat_idx": 1, "char_id": "madame-foxy", "foot": Vector2(float(size.x) * 0.40, float(size.y) * 0.67)},
			{"visible": true, "seat_idx": 2, "char_id": "don-porky", "foot": Vector2(float(size.x) * 0.60, float(size.y) * 0.67)},
			{"visible": true, "seat_idx": 3, "char_id": "clucky", "foot": Vector2(float(size.x) * 0.81, float(size.y) * 0.67)},
		]
		stage.update_seat_anchors(mock_anchors)
		stage.set_voice_rms(1, 0.64)
		stage.set_local_mic_level(0.45, true)
		await process_frame
		await process_frame
		_check_bounds(vp_stage, stage, "RoomStageScreen[host]", size)

		if stage._seat_plates.size() != 4:
			_fail("RoomStageScreen must render 4 seat foot-plates, found %d" % stage._seat_plates.size())
		for si in range(4):
			var plate_r := stage._seat_plates[si].get_global_rect()
			var expected_x: float = (mock_anchors[si]["foot"] as Vector2).x
			var actual_cx: float = plate_r.get_center().x
			if absf(actual_cx - expected_x) > 4.0:
				_fail("RoomStageScreen seat plate %d misaligned at %s: center_x=%.1f vs anchor_x=%.1f" % [si, size, actual_cx, expected_x])
			if plate_r.intersects(stage._bottom_dock.get_global_rect()):
				_fail("RoomStageScreen seat plate %d overlaps bottom dock at %s" % [si, size])

		# 3D center stage clearance between top bar and bottom dock
		var top_bar_end := stage._top_bar.get_global_rect().end.y
		var bot_dock_top := stage._bottom_dock.get_global_rect().position.y
		var clear_ratio := (bot_dock_top - top_bar_end) / float(size.y)
		if clear_ratio < 0.58:
			_fail("RoomStageScreen 3D center stage clearance too small at %s: %.2f" % [size, clear_ratio])

		# Room Code & Streamer Mode masking
		if stage._code_lbl.text != "A7K-9P2":
			_fail("RoomStageScreen must format room code as 'A7K-9P2', got '%s'" % stage._code_lbl.text)
		stage.set_streamer_mode(true)
		await process_frame
		if stage._code_lbl.text != "••••••" or stage._code_lbl.text.contains("A7K"):
			_fail("RoomStageScreen streamer mode must mask room code as '••••••', got '%s'" % stage._code_lbl.text)
		stage.set_streamer_mode(false)
		await process_frame

		# Sliding Rules Drawer vertical fit & non-overlap
		if stage._rules_drawer.visible:
			_fail("RoomStageScreen rules drawer must be closed by default at %s" % size)
		stage._set_rules_drawer_open(true, false)
		await process_frame
		await process_frame
		_check_bounds(vp_stage, stage, "RoomStageScreen[rules_drawer]", size)
		if not stage._rules_drawer.visible:
			_fail("RoomStageScreen rules drawer failed to open at %s" % size)
		if stage._rules_drawer.get_global_rect().intersects(stage._top_bar.get_global_rect()):
			_fail("RoomStageScreen rules drawer overlaps top bar at %s" % size)
		if stage._rules_drawer.get_global_rect().intersects(stage._bottom_dock.get_global_rect()):
			_fail("RoomStageScreen rules drawer overlaps bottom dock at %s" % size)
		stage._set_rules_drawer_open(false, false)

		# Countdown CTA check
		stage.set_countdown(3)
		await process_frame
		if not stage._primary_cta_btn.text.contains("3"):
			_fail("RoomStageScreen.set_countdown(3) must show countdown in CTA, got '%s'" % stage._primary_cta_btn.text)
		stage.set_countdown(0)
		if vp_stage.gui_get_focus_owner() == null:
			_fail("RoomStageScreen has no focus owner at %s" % size)
		vp_stage.free()

		# 5. MatchHud across all phases + Voice Mic Badge + Lightweight Turn Timer + Online Spectator Bar
		var vp2 := SubViewport.new()
		vp2.size = size
		root.add_child(vp2)
		var hud := MatchHud.new()
		vp2.add_child(hud)
		await process_frame

		var h := core.get_player("p0")
		h["cheat_cards"] = ["PEEK", "SWAP"]
		h["shots_fired"] = 4
		core.box["actual_item"] = "BOMB"
		core.box["known_by"] = ["p0"]

		hud.set_mic_status("ptt", false, true, 0.72)
		hud.set_speaker_voice_level("p1", 0.68)
		hud.set_turn_timer(12.0, 20.0)
		hud.update_turn_timer(4.2)
		if not hud._timer_pill.visible or hud._timer_lbl.text != "5s":
			_fail("MatchHud.update_turn_timer(4.2) must display '5s', got '%s'" % hud._timer_lbl.text)
		hud.set_turn_timer(12.0, 20.0)

		var phases := ["MERCHANT_PEEK_AND_PRICE", "BUYER_DECISION", "SNIPE_TARGET", "ROULETTE"]
		for ph in phases:
			core.phase = ph
			core.merchant_id = "p0" if ph == "MERCHANT_PEEK_AND_PRICE" else "p1"
			core.current_buyer_id = "p0"
			core.buyer_queue = ["p0", "p2"]
			core.snipe_shooter_id = "p0"
			core.roulette_target_id = "p0"
			var swap_modes := [false, true] if ph == "MERCHANT_PEEK_AND_PRICE" else [false]
			for sw in swap_modes:
				hud.sync_from_core(core, 450, sw, "猪老大", 0, false, {"SLAM_POINT": 1.2})
				if ph == "ROULETTE":
					hud.pulse_cylinder_spin()
				await process_frame
				await process_frame
				_check_bounds(vp2, hud, "MatchHud[%s,swap=%s]" % [ph, str(sw)], size)

				if not hud._opp_strip.visible:
					_fail("MatchHud[%s] Opponent Money Strip must be visible at %s" % [ph, size])
				if hud._opp_strip.get_global_rect().intersects(hud._util_row.get_global_rect()):
					_fail("MatchHud[%s] Opponent Strip overlaps TR utility row at %s" % [ph, size])
				if hud._opp_strip.get_global_rect().intersects(hud._mic_badge.get_global_rect()):
					_fail("MatchHud[%s] Opponent Strip overlaps TR Mic badge at %s" % [ph, size])
				if hud._util_row.get_global_rect().intersects(hud._mic_badge.get_global_rect()):
					_fail("MatchHud[%s] TR utility row overlaps Mic badge at %s" % [ph, size])
				if ph != "ROULETTE" and (not hud._social_row.visible or not hud._emote_row.visible):
					_fail("MatchHud[%s] [1]-[5] emote rows must be visible at %s" % [ph, size])

				var bl_rect := hud._cylinder.get_global_rect().merge(hud._chips_lbl.get_global_rect())
				if hud._cards_row.visible and hud._cards_row.get_child_count() > 0:
					bl_rect = bl_rect.merge(hud._cards_row.get_global_rect())
				if hud._card_guide_col.visible:
					bl_rect = bl_rect.merge(hud._card_guide_col.get_global_rect())
				var cb_rect := hud._center_stack.get_global_rect()
				var br_rect := hud._keycap_dock.get_global_rect()
				if hud._center_stack.visible:
					if bl_rect.intersects(cb_rect):
						_fail("MatchHud[%s] BL overlaps CB at %s: %s vs %s" % [ph, size, bl_rect, cb_rect])
					if cb_rect.intersects(br_rect):
						_fail("MatchHud[%s] CB overlaps BR at %s: %s vs %s" % [ph, size, cb_rect, br_rect])

		hud.set_local_pid("p2")
		core.phase = "BUYER_DECISION"
		core.merchant_id = "p0"
		core.current_buyer_id = "p2"
		hud.sync_from_core(core, 450, false, "", 0)
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[client_p2]", size)
		hud.set_local_pid("p0")

		hud.play_card_deal_animation("PEEK")
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[DEAL_TOAST]", size)

		core.phase = "BUYER_DECISION"
		core.merchant_id = "p1"
		core.current_buyer_id = "p2"
		hud.set_handoff_prompt("$400 → 猪老大 考虑中…", CrooksTheme.BRASS_HOT)
		hud.sync_from_core(core, 450, false, "", 0)
		await process_frame
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[AI_HANDOFF]", size)

		hud.set_network_match(false)
		hud.set_spectator_mode(true, "全局赌桌")
		await process_frame
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[SPECTATOR_SOLO]", size)
		if not hud._spectator_bar.visible:
			_fail("MatchHud[SPECTATOR_SOLO] spectator bar must be visible at %s" % size)
		if not hud._spectator_skip_row.visible or hud._spectator_net_lbl.visible:
			_fail("MatchHud[SPECTATOR_SOLO] should show SPACE skip row and hide network label at %s" % size)

		hud.set_network_match(true)
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[SPECTATOR_NET]", size)
		if hud._spectator_skip_row.visible or not hud._spectator_net_lbl.visible:
			_fail("MatchHud[SPECTATOR_NET] must hide SPACE skip row and show online spectator label at %s" % size)
		hud.set_spectator_mode(false)
		hud.set_network_match(false)
		vp2.free()

		# 6. Single-Page Tavern Cheat-Sheet GuideOverlay (1 compact card, zero overflow/clipping)
		var vp3 := SubViewport.new()
		vp3.size = size
		root.add_child(vp3)
		var guide := GuideOverlay.new()
		vp3.add_child(guide)
		await process_frame
		guide.show_overlay(false)
		await process_frame
		await process_frame
		if guide.get_page_count() != 1 or guide.get_current_page() != 0 or guide._page_cards.size() != 1:
			_fail("GuideOverlay must be a single-page cheat-sheet card (count=1, cur=0), got count=%d cur=%d cards=%d" % [
				guide.get_page_count(), guide.get_current_page(), guide._page_cards.size()
			])
		# Compatibility no-ops must keep page locked at 0
		guide.flip_page(1)
		guide.go_to_page(2, false)
		await process_frame
		if guide.get_current_page() != 0:
			_fail("GuideOverlay compatibility flip/go_to_page must keep current_page == 0, got %d" % guide.get_current_page())
		var card_ctrl: Control = guide._page_cards[0]
		if not card_ctrl.visible:
			_fail("GuideOverlay single card must be visible at %s" % size)
		if card_ctrl.size.y > GuideOverlay.CARD_H + 4.0 or card_ctrl.size.x > GuideOverlay.CARD_W + 8.0:
			_fail("GuideOverlay single card exploded to %s (max %sx%s) at %s" % [
				card_ctrl.size, GuideOverlay.CARD_W, GuideOverlay.CARD_H, size
			])
		if card_ctrl.size.y > float(size.y) - 48.0:
			_fail("GuideOverlay leaves <24px vertical breathing room at %s: height=%.1f" % [size, card_ctrl.size.y])
		if guide._story_cards.size() != 3 or guide._flow_arrows.size() != 2:
			_fail("GuideOverlay must display 3 story cards and 2 flow arrows, got %d cards / %d arrows" % [
				guide._story_cards.size(), guide._flow_arrows.size()
			])
		else:
			var flow_chain: Array[Control] = [
				guide._story_cards[0],
				guide._flow_arrows[0],
				guide._story_cards[1],
				guide._flow_arrows[1],
				guide._story_cards[2],
			]
			for fi in range(flow_chain.size() - 1):
				var r_left := flow_chain[fi].get_global_rect()
				var r_right := flow_chain[fi + 1].get_global_rect()
				if r_left.intersects(r_right) or r_left.end.x > r_right.position.x + 1.0:
					_fail("GuideOverlay story card / arrow flow overlap at idx %d (%s vs %s) at %s" % [fi, r_left, r_right, size])
		if guide._header_row != null and guide._close_top_btn != null:
			if guide._header_row.get_global_rect().intersects(guide._close_top_btn.get_global_rect()):
				_fail("GuideOverlay header overlaps top-right close button at %s" % size)
		if not _has_visible_text_matching(guide, "活到最后即胜"):
			_fail("GuideOverlay missing hero win-condition subtitle at %s" % size)
		if not _has_visible_text_matching(guide, "偷窥/掉包"):
			_fail("GuideOverlay missing accurate [F] 偷窥/掉包 cheat badge at %s" % size)
		var card_rect := card_ctrl.get_global_rect().grow(2.0)
		for child_node in card_ctrl.find_children("*", "Control", true, false):
			var cc := child_node as Control
			if not cc.is_visible_in_tree():
				continue
			var cr := cc.get_global_rect()
			if cr.size.x <= 0.0 or cr.size.y <= 0.0:
				continue
			if not card_rect.encloses(cr):
				_fail("GuideOverlay child %s clipped/overflowed card bounds (%s vs %s) at %s" % [
					card_ctrl.get_path_to(cc), cr, card_rect, size
				])
		_check_bounds(vp3, guide, "GuideOverlay[single_page]", size)
		if vp3.gui_get_focus_owner() == null:
			_fail("GuideOverlay has no focus owner at %s" % size)
		vp3.free()

		# 7. PauseOverlay (Solo Pause vs Online Active Menu with Room Code + Streamer Mask)
		var vp4 := SubViewport.new()
		vp4.size = size
		root.add_child(vp4)
		var pause := PauseOverlay.new()
		vp4.add_child(pause)
		await process_frame
		pause.set_network_context({"is_network": false})
		pause.show_overlay(false, false)
		await process_frame
		await process_frame
		_check_bounds(vp4, pause, "PauseOverlay[solo]", size)
		if pause._live_banner.visible or pause._room_card.visible:
			_fail("PauseOverlay[solo] must hide live banner and room card at %s" % size)
		if vp4.gui_get_focus_owner() == null:
			_fail("PauseOverlay[solo] has no focus owner at %s" % size)

		pause.set_network_context({
			"is_network": true,
			"is_host": true,
			"room_code": "A7K9P2",
			"room_address": "",
			"streamer_mode": true,
			"seats": sample_net_seats,
			"muted_pids": {1: true},
			"turn_remaining": 7.0,
			"is_my_turn": true,
			"local_pid": "p0",
			"local_seat": 0,
			"local_peer_id": 1,
		})
		pause.update_turn_countdown(6.0, true)
		await process_frame
		await process_frame
		_check_bounds(vp4, pause, "PauseOverlay[online_host_masked]", size)
		if not pause._live_banner.visible or not pause._room_card.visible:
			_fail("PauseOverlay[online_host] must show live banner and room card at %s" % size)
		if pause._addr_lbl.text != "••••••":
			_fail("PauseOverlay[online_host] streamer mode must mask room code as '••••••', got '%s'" % pause._addr_lbl.text)
		if pause._leave_btn.text != "解散房间":
			_fail("PauseOverlay[online_host] leave button must say '解散房间', got '%s'" % pause._leave_btn.text)
		if not pause._live_timer_lbl.visible or not pause._live_timer_lbl.text.contains("轮到你行动"):
			_fail("PauseOverlay[online_host] must show urgent my-turn countdown, got '%s'" % pause._live_timer_lbl.text)

		pause.set_network_context({
			"is_network": true,
			"is_host": false,
			"room_code": "A7K9P2",
			"room_address": "",
			"streamer_mode": false,
			"seats": sample_net_seats,
			"muted_pids": {},
			"turn_remaining": 12.0,
			"is_my_turn": false,
			"local_pid": "p1",
			"local_seat": 1,
			"local_peer_id": 2,
		})
		await process_frame
		_check_bounds(vp4, pause, "PauseOverlay[online_client]", size)
		if pause._addr_lbl.text != "A7K-9P2":
			_fail("PauseOverlay[online_client] unmasked room code must be 'A7K-9P2', got '%s'" % pause._addr_lbl.text)
		if pause._leave_btn.text != "离开房间":
			_fail("PauseOverlay[online_client] leave button must say '离开房间', got '%s'" % pause._leave_btn.text)
		vp4.free()

		# 8. RentOverlay (Host/Solo CTA vs Client no-fake-button waiting pill, >= 24px bottom margin)
		var vp5 := SubViewport.new()
		vp5.size = size
		root.add_child(vp5)
		var rent := RentOverlay.new()
		vp5.add_child(rent)
		await process_frame
		rent.set_advance_permission(true)
		rent.show_rent(2, 900, true, true, false, sample_outcomes)
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[host_4p]", size)
		if not rent._rows_box.visible or not rent._cta_btn.visible or rent._wait_pill.visible:
			_fail("RentOverlay[host_4p] must show rows + CTA and hide wait pill at %s" % size)
		var dock_rect := rent._dock.get_global_rect()
		var rows_rect := rent._rows_box.get_global_rect()
		var cta_rect := rent._cta_btn.get_global_rect()
		var max_bottom := float(size.y) - 24.0
		if dock_rect.end.y > max_bottom or rows_rect.end.y > max_bottom or cta_rect.end.y > max_bottom:
			_fail("RentOverlay[host_4p] violates >=24px bottom safe margin at %s" % size)
		if dock_rect.position.y < float(size.y) * 0.36:
			_fail("RentOverlay[host_4p] encroaches upper Landlord Owl zone at %s" % size)
		if vp5.gui_get_focus_owner() == null:
			_fail("RentOverlay[host_4p] has no focus owner at %s" % size)

		rent.set_advance_permission(false)
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[client_wait]", size)
		if rent._cta_btn.visible or not rent._cta_btn.disabled or not rent._wait_pill.visible:
			_fail("RentOverlay[client_wait] must hide/disable CTA button and show wait pill at %s" % size)
		vp5.free()

		# 9. GameOverOverlay (Solo vs Online Host 3-button vs Online Client waiting pill)
		var vp6 := SubViewport.new()
		vp6.size = size
		root.add_child(vp6)
		var go := GameOverOverlay.new()
		vp6.add_child(go)
		await process_frame
		go.set_network_mode(false, false)
		go.show_result(true, "柴探长 (你)", 3, h, false)
		await process_frame
		await process_frame
		_check_bounds(vp6, go, "GameOverOverlay[solo_win]", size)
		if not go._rematch_btn.visible or go._lobby_btn.visible or go._client_wait_pill.visible:
			_fail("GameOverOverlay[solo_win] button visibility mismatch at %s" % size)
		if vp6.gui_get_focus_owner() == null:
			_fail("GameOverOverlay[solo_win] has no focus owner at %s" % size)

		go.set_network_mode(true, true)
		await process_frame
		await process_frame
		_check_bounds(vp6, go, "GameOverOverlay[net_host]", size)
		if not go._rematch_btn.visible or not go._lobby_btn.visible or not go._title_btn.visible or not go._voice_hint_row.visible:
			_fail("GameOverOverlay[net_host] must show Rematch, Return-to-Lobby, Disband & voice hint at %s" % size)

		go.set_network_mode(true, false)
		go.show_result(false, "狐老板", 3, h, false)
		await process_frame
		await process_frame
		_check_bounds(vp6, go, "GameOverOverlay[net_client]", size)
		if go._rematch_btn.visible or go._lobby_btn.visible or not go._client_wait_pill.visible or not go._title_btn.visible:
			_fail("GameOverOverlay[net_client] must hide Host buttons and show wait pill + Leave Room at %s" % size)
		if vp6.gui_get_focus_owner() == null:
			_fail("GameOverOverlay[net_client] has no focus owner at %s" % size)
		vp6.free()

		# 10. SettingsOverlay (3 tabs, 11-key dict emission, in-bounds)
		var vp_set := SubViewport.new()
		vp_set.size = size
		root.add_child(vp_set)
		var settings_ov := SettingsOverlay.new()
		vp_set.add_child(settings_ov)
		await process_frame
		var emitted_cfgs: Array = []
		settings_ov.settings_changed.connect(func(c: Dictionary) -> void: emitted_cfgs.append(c))
		settings_ov.open_settings(UserSettings.get_defaults(), PackedStringArray(["USB Mic", "Studio Mic"]), 0.42)
		await process_frame
		await process_frame
		if not settings_ov.is_open():
			_fail("SettingsOverlay must report is_open() == true after open_settings")
		for tab_key in ["audio", "display", "controls"]:
			settings_ov._switch_tab(tab_key, false)
			await process_frame
			_check_bounds(vp_set, settings_ov, "SettingsOverlay[%s]" % tab_key, size)
		settings_ov._master_slider.value = 0.50
		await process_frame
		if emitted_cfgs.is_empty() or not (emitted_cfgs[emitted_cfgs.size() - 1] as Dictionary).has("streamer_mode"):
			_fail("SettingsOverlay slider update must emit full settings dictionary")
		if vp_set.gui_get_focus_owner() == null:
			_fail("SettingsOverlay has no focus owner at %s" % size)
		settings_ov.close_settings()
		if settings_ov.is_open():
			_fail("SettingsOverlay must report is_open() == false after close_settings")
		vp_set.free()

		# 11. ToastStack (non-blocking, max-3 cap, in-bounds)
		var vp_toast := SubViewport.new()
		vp_toast.size = size
		root.add_child(vp_toast)
		var toast := ToastStack.new()
		vp_toast.add_child(toast)
		await process_frame
		if toast.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("ToastStack must remain MOUSE_FILTER_IGNORE at %s" % size)
		toast.push_toast("阿狐加入了私人牌桌", "info", 4.0)
		toast.push_toast("房主调整了赌桌规则，请重新准备", "warn", 4.0)
		toast.push_toast("无法连接到目标主机", "danger", 4.0)
		toast.push_toast("房间码 A7K-9P2 已复制到剪贴板", "safe", 4.0)
		await create_timer(0.24).timeout
		await process_frame
		if toast._entries.size() > ToastStack.MAX_TOASTS:
			_fail("ToastStack exceeded MAX_TOASTS (%d > %d)" % [toast._entries.size(), ToastStack.MAX_TOASTS])
		_check_bounds(vp_toast, toast, "ToastStack[3_items]", size)
		toast.clear_all()
		if not toast._entries.is_empty():
			_fail("ToastStack.clear_all() did not empty entries")
		vp_toast.free()

		# 12. ConfirmDialog (danger defaults focus to Cancel, in-bounds)
		var vp_cfm := SubViewport.new()
		vp_cfm.size = size
		root.add_child(vp_cfm)
		var cfm := ConfirmDialog.new()
		vp_cfm.add_child(cfm)
		await process_frame
		cfm.ask("kick_peer", "移出玩家？", "确定将「阿狐」移出当前房间吗？", "确认移出", "取消", true)
		await process_frame
		await process_frame
		if not cfm.is_open():
			_fail("ConfirmDialog must report is_open() == true after ask()")
		_check_bounds(vp_cfm, cfm, "ConfirmDialog[danger]", size)
		if vp_cfm.gui_get_focus_owner() != cfm._cancel_btn:
			_fail("ConfirmDialog danger prompt must focus Cancel button by default at %s" % size)
		cfm.close_dialog()
		if cfm.is_open():
			_fail("ConfirmDialog must report is_open() == false after close_dialog()")
		vp_cfm.free()

		# 13. CinemaBanner & TensionVignette
		var vp7 := SubViewport.new()
		vp7.size = size
		root.add_child(vp7)
		var banner := CinemaBanner.new()
		vp7.add_child(banner)
		await process_frame
		banner.show_banner("纯金筹码箱 (+$1,200) 落袋！", CrooksTheme.BRASS_HOT, 1.8)
		await process_frame
		await process_frame
		_check_bounds(vp7, banner, "CinemaBanner[ribbon]", size)
		banner.show_impact("实弹击发！", "你倒在了牌桌上", CrooksTheme.BLOOD_DANGER, 1.6)
		await process_frame
		await process_frame
		_check_bounds(vp7, banner, "CinemaBanner[impact]", size)
		vp7.free()

		var vp8 := SubViewport.new()
		vp8.size = size
		root.add_child(vp8)
		var vig := TensionVignette.new()
		vp8.add_child(vig)
		await process_frame
		vig.trigger_death_burst(2.1)
		vig.step_effect(0.05, true)
		await process_frame
		_check_bounds(vp8, vig, "TensionVignette[death_burst]", size)
		if vig.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("TensionVignette must remain MOUSE_FILTER_IGNORE at %s" % size)
		vig.reset_effects()
		vig.step_effect(0.05, false)
		await process_frame
		vp8.free()

	L10n.clear_listeners()
	print("GODOT_UI_LAYOUT_TESTS: %d failed across %d viewport sizes" % [_failed, SIZES.size()])
	quit(1 if _failed > 0 else 0)
