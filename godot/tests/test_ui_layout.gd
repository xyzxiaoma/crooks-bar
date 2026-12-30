extends SceneTree

## Headless UI layout, focus, and non-overlap verification suite for Crook's Bar.
## Checks 1600x900 (base), 1280x720 (expand), and 1920x1080 across all screens & P0/P1 overlays:
## - TitleScreen with 5 bottom action buttons (incl. 设置), 4 diegetic foot plates & focus-bar query
## - MatchHud with Opponent Strip, Mic Badge, Lightweight Turn Timer, Emotes & Online Spectator Bar
## - Paginated Single-Card Flip-Through GuideOverlay (pages 1..4)
## - 3D-Stage LobbyOverlay (single Leave button, zero duplicate preview chars, center stage clearance,
##   collapsible Rules Drawer, Streamer Mode IP masking, 3s countdown)
## - SettingsOverlay (3 tabs, 11-key settings contract, live mic meter)
## - ToastStack (non-blocking MOUSE_FILTER_IGNORE, max-3 eviction, in-bounds)
## - ConfirmDialog (danger mode defaults focus to Cancel)
## - PauseOverlay (Solo pause vs Online active menu + live countdown banner + streamer-masked room card)
## - RentOverlay (Solo/Host CTA vs Client waiting pill, >= 24px bottom safe margin)
## - GameOverOverlay (Solo vs Online Host 3-button vs Online Client waiting pill)
## - CinemaBanner & TensionVignette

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
	for node in root_ctrl.find_children("*", "Button", true, false):
		var b := node as Button
		if not b.is_visible_in_tree():
			continue
		if b.text.contains(needle):
			count += 1
			continue
		for ch in b.find_children("*", "Label", true, false):
			var l := ch as Label
			if l.is_visible_in_tree() and l.text.contains(needle):
				count += 1
				break
	return count

func _initialize() -> void:
	var core := GameCore.new()
	core.start_game("deadpan-shiba", 2026)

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
		# 1. TitleScreen (5 bottom action buttons incl. 设置 + 4 diegetic foot plates + focus bar API)
		var vp1 := SubViewport.new()
		vp1.size = size
		root.add_child(vp1)
		var title := TitleScreen.new()
		vp1.add_child(title)
		await process_frame
		title.show_screen(false)
		await process_frame
		if title._action_btns.size() != 5:
			_fail("TitleScreen must have 5 action buttons (Solo/Lobby/Guide/Settings/Quit), found %d" % title._action_btns.size())
		if title._foot_plates.size() != 4:
			_fail("TitleScreen must have 4 diegetic foot plates, found %d" % title._foot_plates.size())
		if _count_visible_buttons_with_text(title, "设置") < 1:
			_fail("TitleScreen must expose a visible '设置' button at %s" % size)
		if not title.is_action_bar_focused():
			_fail("TitleScreen must focus action bar by default at %s" % size)
		title.focus_action_bar(3)
		await process_frame
		if not title.is_action_bar_focused():
			_fail("TitleScreen.focus_action_bar(3) must keep is_action_bar_focused() == true at %s" % size)
		for ci in range(4):
			title.set_selected_character(ci, false)
			await process_frame
			await process_frame
			_check_bounds(vp1, title, "TitleScreen[char=%d]" % ci, size)
			var dock_rect := title._bottom_dock.get_global_rect()
			var head_rect := title._top_header.get_global_rect()
			if dock_rect.end.y > float(size.y) - 10.0:
				_fail("TitleScreen[char=%d] bottom dock too close to bottom at %s: %s" % [ci, size, dock_rect])
			if head_rect.intersects(dock_rect):
				_fail("TitleScreen[char=%d] top header overlaps bottom dock at %s" % [ci, size])
		if vp1.gui_get_focus_owner() == null:
			_fail("TitleScreen has no focus owner at %s" % size)
		vp1.free()

		# 2. MatchHud across all phases + Voice Mic Badge + Lightweight Turn Timer + Online Spectator Bar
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

		# Remote Client seat local_pid ("p2") check
		hud.set_local_pid("p2")
		core.phase = "BUYER_DECISION"
		core.merchant_id = "p0"
		core.current_buyer_id = "p2"
		hud.sync_from_core(core, 450, false, "", 0)
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[client_p2]", size)
		hud.set_local_pid("p0")

		# Card-deal animation & toast check
		hud.play_card_deal_animation("PEEK")
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[DEAL_TOAST]", size)

		# AI turn handoff prompt state check
		core.phase = "BUYER_DECISION"
		core.merchant_id = "p1"
		core.current_buyer_id = "p2"
		hud.set_handoff_prompt("$400 → 猪老大 考虑中…", CrooksTheme.BRASS_HOT)
		hud.sync_from_core(core, 450, false, "", 0)
		await process_frame
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[AI_HANDOFF]", size)

		# Spectator Mode Bar: Solo vs Online (no fake SPACE skip button in multiplayer!)
		hud.set_network_match(false)
		hud.set_spectator_mode(true, "全局赌桌")
		await process_frame
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[SPECTATOR_SOLO]", size)
		if not hud._spectator_bar.visible:
			_fail("MatchHud[SPECTATOR_SOLO] spectator bar must be visible at %s" % size)
		if not hud._spectator_skip_row.visible or hud._spectator_net_lbl.visible:
			_fail("MatchHud[SPECTATOR_SOLO] should show SPACE skip row and hide network label at %s" % size)
		if hud._bl_cluster.visible or hud._keycap_dock.visible:
			_fail("MatchHud[SPECTATOR_SOLO] self cluster & keycaps should hide during spectator mode at %s" % size)
		if hud._deal_toast_wrap.visible or hud._fly_layer.get_child_count() > 0:
			_fail("MatchHud[SPECTATOR_SOLO] deal toast / flying cards leaked into spectator mode at %s" % size)

		hud.set_network_match(true)
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[SPECTATOR_NET]", size)
		if hud._spectator_skip_row.visible or not hud._spectator_net_lbl.visible:
			_fail("MatchHud[SPECTATOR_NET] must hide SPACE skip row and show online spectator label at %s" % size)
		hud.set_spectator_mode(false)
		hud.set_network_match(false)
		vp2.free()

		# 3. Paginated Single-Card Flip-Through GuideOverlay (pages 1..4)
		var vp3 := SubViewport.new()
		vp3.size = size
		root.add_child(vp3)
		var guide := GuideOverlay.new()
		vp3.add_child(guide)
		await process_frame
		guide.show_overlay(false)
		await process_frame
		await process_frame
		if guide.get_page_count() != 4 or guide._page_cards.size() != 4:
			_fail("GuideOverlay must have exactly 4 paginated rule cards, found %d" % guide._page_cards.size())
		for page_idx in range(4):
			guide.go_to_page(page_idx, false)
			await process_frame
			await process_frame
			var vis_cards := 0
			for ci in range(guide._page_cards.size()):
				var card_ctrl: Control = guide._page_cards[ci]
				if card_ctrl.visible:
					vis_cards += 1
					if card_ctrl.size.y > GuideOverlay.CARD_H + 4.0 or card_ctrl.size.x > GuideOverlay.CARD_W + 8.0:
						_fail("GuideOverlay page %d exploded to %s at %s" % [ci, card_ctrl.size, size])
			if vis_cards != 1:
				_fail("GuideOverlay page %d must show exactly 1 active card, saw %d at %s" % [page_idx, vis_cards, size])
			_check_bounds(vp3, guide, "GuideOverlay[page=%d]" % [page_idx + 1], size)
		var final_lbl: Label = guide._next_btn.get_meta("_nav_lbl")
		if final_lbl == null or final_lbl.text != "我明白了":
			_fail("GuideOverlay page 4 CTA must say '我明白了', got '%s'" % (final_lbl.text if final_lbl != null else "null"))
		if vp3.gui_get_focus_owner() == null:
			_fail("GuideOverlay has no focus owner at %s" % size)
		vp3.free()

		# 4. 3D-Stage Multiplayer LobbyOverlay (no duplicate Leave, no duplicate preview chars, center clear, rules drawer, streamer mask)
		var vp_lobby := SubViewport.new()
		vp_lobby.size = size
		root.add_child(vp_lobby)
		var lobby := LobbyOverlay.new()
		vp_lobby.add_child(lobby)
		await process_frame

		# Verify default preview seats have 4 distinct characters for every chosen character
		for chosen_cid in GameCore.CHARACTER_ORDER:
			lobby.show_overlay("192.168.1.42", chosen_cid, false)
			await process_frame
			var seen_preview: Dictionary = {}
			for s in lobby._current_seats:
				seen_preview[str(s.get("char_id", ""))] = true
			if seen_preview.size() != 4:
				_fail("LobbyOverlay preview has duplicate characters for chosen '%s' (unique=%d)" % [chosen_cid, seen_preview.size()])

		lobby.show_overlay("192.168.1.42", "deadpan-shiba", false)
		await process_frame
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[host_entry]", size)
		if vp_lobby.gui_get_focus_owner() == null:
			_fail("LobbyOverlay[host_entry] has no focus owner at %s" % size)

		lobby._set_mode("join", false)
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[join_entry]", size)

		# Room stage mode via qa_show_preview
		lobby.qa_show_preview()
		await process_frame
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[room_stage]", size)
		if lobby._seat_cards.size() != 4:
			_fail("LobbyOverlay must render 4 seats, found %d" % lobby._seat_cards.size())
		var leave_btn_count := _count_visible_buttons_with_text(lobby, "离开房间")
		if leave_btn_count != 1:
			_fail("LobbyOverlay[room_stage] must have exactly 1 '离开房间' button (no duplicate!), found %d at %s" % [leave_btn_count, size])

		# 3D center stage clearance check (>= 52% viewport height completely unobstructed between top bar and bottom dock)
		var top_bar_end := lobby._top_bar.get_global_rect().end.y
		var bot_dock_top := lobby._room_bottom_dock.get_global_rect().position.y
		var clear_ratio := (bot_dock_top - top_bar_end) / float(size.y)
		if clear_ratio < 0.52:
			_fail("LobbyOverlay[room_stage] 3D center stage clearance too small at %s: %.2f (top=%.1f bot=%.1f)" % [size, clear_ratio, top_bar_end, bot_dock_top])

		# Streamer mode IP masking check
		lobby.set_streamer_mode(true)
		await process_frame
		if not lobby._addr_lbl.text.contains("•••") or lobby._addr_lbl.text.contains("192.168"):
			_fail("LobbyOverlay streamer mode failed to mask IP: '%s'" % lobby._addr_lbl.text)
		lobby.set_streamer_mode(false)
		await process_frame
		if not lobby._addr_lbl.text.contains("192.168.1.42"):
			_fail("LobbyOverlay streamer mode off must show room IP, got '%s'" % lobby._addr_lbl.text)

		# Collapsible Rules Drawer check
		if lobby._rules_drawer.visible:
			_fail("LobbyOverlay rules drawer should be collapsed by default at %s" % size)
		lobby._set_rules_drawer_open(true, false)
		await process_frame
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[rules_drawer_open]", size)
		if not lobby._rules_drawer.visible:
			_fail("LobbyOverlay rules drawer did not open at %s" % size)
		if lobby._rules_drawer.get_global_rect().intersects(lobby._top_bar.get_global_rect()):
			_fail("LobbyOverlay rules drawer overlaps top bar at %s" % size)
		if lobby._rules_drawer.get_global_rect().intersects(lobby._room_bottom_dock.get_global_rect()):
			_fail("LobbyOverlay rules drawer overlaps bottom room dock at %s" % size)
		lobby._set_rules_drawer_open(false, false)

		# Countdown CTA check
		lobby.set_countdown(3)
		await process_frame
		if not lobby._primary_cta_btn.text.contains("3"):
			_fail("LobbyOverlay.set_countdown(3) must reflect countdown in CTA, got '%s'" % lobby._primary_cta_btn.text)
		lobby.set_countdown(0)
		if vp_lobby.gui_get_focus_owner() == null:
			_fail("LobbyOverlay[room_stage] has no focus owner at %s" % size)
		vp_lobby.free()

		# 5. PauseOverlay (Solo Pause vs Online Active Menu)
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
			"room_address": "192.168.1.42:24567",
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
		_check_bounds(vp4, pause, "PauseOverlay[online_host]", size)
		if not pause._live_banner.visible or not pause._room_card.visible:
			_fail("PauseOverlay[online_host] must show live banner and room card at %s" % size)
		if not pause._addr_lbl.text.contains("•••"):
			_fail("PauseOverlay[online_host] streamer mode must mask address, got '%s'" % pause._addr_lbl.text)
		if pause._leave_btn.text != "解散房间":
			_fail("PauseOverlay[online_host] leave button must say '解散房间', got '%s'" % pause._leave_btn.text)
		if not pause._live_timer_lbl.visible or not pause._live_timer_lbl.text.contains("轮到你行动"):
			_fail("PauseOverlay[online_host] must show urgent my-turn countdown, got '%s'" % pause._live_timer_lbl.text)

		pause.set_network_context({
			"is_network": true,
			"is_host": false,
			"room_address": "192.168.1.42:24567",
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
		if pause._leave_btn.text != "离开房间":
			_fail("PauseOverlay[online_client] leave button must say '离开房间', got '%s'" % pause._leave_btn.text)
		vp4.free()

		# 6. RentOverlay (Host/Solo CTA vs Client no-fake-button waiting pill, >= 24px bottom margin)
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
			_fail("RentOverlay[host_4p] violates >=24px bottom safe margin at %s: dock=%s rows=%s cta=%s" % [size, dock_rect, rows_rect, cta_rect])
		if dock_rect.position.y < float(size.y) * 0.36:
			_fail("RentOverlay[host_4p] encroaches upper Landlord Owl zone at %s: %s" % [size, dock_rect])
		if vp5.gui_get_focus_owner() == null:
			_fail("RentOverlay[host_4p] has no focus owner at %s" % size)

		# Client view: NO fake advance button, shows wait pill instead!
		rent.set_advance_permission(false)
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[client_wait]", size)
		if rent._cta_btn.visible or not rent._cta_btn.disabled or not rent._wait_pill.visible:
			_fail("RentOverlay[client_wait] must hide/disable CTA button and show wait pill at %s" % size)

		rent.set_advance_permission(true)
		rent.show_rent(2, 900, false, true, false, [])
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[fallback]", size)
		if not rent._status_lbl.visible:
			_fail("RentOverlay[fallback] single-line status not visible at %s" % size)
		vp5.free()

		# 7. GameOverOverlay (Solo vs Online Host 3-button vs Online Client waiting pill)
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
		var go_cy := go._sheet.get_global_rect().get_center().y
		if absf(go_cy - float(size.y) * 0.5) > 28.0:
			_fail("GameOverOverlay[solo_win] not vertically centered at %s: center_y=%.1f vs %.1f" % [size, go_cy, float(size.y) * 0.5])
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

		# 8. SettingsOverlay (3 tabs, 11-key dict emission, in-bounds)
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

		# 9. ToastStack (non-blocking, max-3 cap, in-bounds)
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
		toast.push_toast("房间地址已复制到剪贴板", "safe", 4.0)
		await create_timer(0.24).timeout
		await process_frame
		if toast._entries.size() > ToastStack.MAX_TOASTS:
			_fail("ToastStack exceeded MAX_TOASTS (%d > %d)" % [toast._entries.size(), ToastStack.MAX_TOASTS])
		_check_bounds(vp_toast, toast, "ToastStack[3_items]", size)
		toast.clear_all()
		if not toast._entries.is_empty():
			_fail("ToastStack.clear_all() did not empty entries")
		vp_toast.free()

		# 10. ConfirmDialog (danger defaults focus to Cancel, in-bounds)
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

		# 11. CinemaBanner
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
		_check_bounds(vp7, banner, "CinemaBanner[impact-zh]", size)

		banner.show_impact("DRAW.", "DEADPAN SHIBA", CrooksTheme.BRASS_GOLD, 1.4)
		await process_frame
		await process_frame
		_check_bounds(vp7, banner, "CinemaBanner[impact-en]", size)
		vp7.free()

		# 12. TensionVignette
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

	print("GODOT_UI_LAYOUT_TESTS: %d failed across %d viewport sizes" % [_failed, SIZES.size()])
	quit(1 if _failed > 0 else 0)
