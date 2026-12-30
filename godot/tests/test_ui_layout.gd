extends SceneTree

## Headless UI layout, focus, and non-overlap verification suite for Crook's Bar.
## Checks 1600x900 (base), 1280x720 (expand), and 1920x1080 across all screens & Wave 5 states:
## - TitleScreen with 4 menu options (including `联机房间`) + bottom-center carousel (zero overlap)
## - MatchHud with Top-Center Opponent Strip + Speaking Soundwaves, Top-Right Mic [V]/[M] Badge,
##   Online Turn Timer, Viral `[1]-[5]` Emotes, Deal Toast & Spectator Bar
## - Paginated Single-Card Flip-Through `GuideOverlay` (pages 1..4 + stacked deck depth)
## - New Multiplayer `LobbyOverlay` (Host/Join modes + 4-seat Human/AI roster + live mic meter)
## - Populated 4-row RentOverlay (>= 24px bottom margin), PauseOverlay, GameOverOverlay, CinemaBanner, TensionVignette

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

func _initialize() -> void:
	var core := GameCore.new()
	core.start_game("deadpan-shiba", 2026)

	var sample_outcomes: Array = [
		{"name": "柴探长 (你)", "is_human": true, "paid": true, "amount": 900, "chips_left": 550, "odds": "1/6"},
		{"name": "猪老大", "is_human": false, "paid": false, "amount": 350, "chips_left": 0, "odds": "1/4"},
		{"name": "歪嘴鸡", "is_human": false, "paid": true, "amount": 900, "chips_left": 200, "odds": "1/5"},
		{"name": "狐老板", "is_human": false, "paid": false, "amount": 100, "chips_left": 0, "odds": "1/3"},
	]

	for size in SIZES:
		# 1. TitleScreen (4 menu options incl. 联机房间 + bottom-center carousel, zero overlap)
		var vp1 := SubViewport.new()
		vp1.size = size
		root.add_child(vp1)
		var title := TitleScreen.new()
		vp1.add_child(title)
		await process_frame
		title.show_screen(false)
		if title._menu_items.size() != 4:
			_fail("TitleScreen must have 4 menu items (Solo/Lobby/Guide/Quit), found %d" % title._menu_items.size())
		for ci in range(4):
			title.set_selected_character(ci, false)
			await process_frame
			await process_frame
			_check_bounds(vp1, title, "TitleScreen[char=%d]" % ci, size)
			var car_rect := title._carousel_box.get_global_rect()
			var menu_rect := title._menu_container.get_global_rect()
			if car_rect.end.y > float(size.y) - 16.0:
				_fail("TitleScreen[char=%d] carousel too close to bottom at %s: %s" % [ci, size, car_rect])
			if menu_rect.intersects(car_rect):
				_fail("TitleScreen[char=%d] left menu overlaps carousel at %s: %s vs %s" % [ci, size, menu_rect, car_rect])
		if vp1.gui_get_focus_owner() == null:
			_fail("TitleScreen has no focus owner at %s" % size)
		vp1.free()

		# 2. MatchHud across all phases + Voice Mic Badge + Opponent Speaking Wave + [1]-[5] Emotes + Turn Timer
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

		# Spectator Mode Bar state check
		hud.set_spectator_mode(true, "全局赌桌")
		await process_frame
		await process_frame
		_check_bounds(vp2, hud, "MatchHud[SPECTATOR]", size)
		if not hud._spectator_bar.visible:
			_fail("MatchHud[SPECTATOR] spectator bar must be visible at %s" % size)
		if hud._bl_cluster.visible or hud._keycap_dock.visible:
			_fail("MatchHud[SPECTATOR] self cluster & keycaps should hide during spectator mode at %s" % size)
		if hud._deal_toast_wrap.visible or hud._fly_layer.get_child_count() > 0:
			_fail("MatchHud[SPECTATOR] deal toast / flying cards leaked into spectator mode at %s" % size)
		hud.set_spectator_mode(false)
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

		# 4. Multiplayer Room Lobby & Mic Test Overlay (LobbyOverlay)
		var vp_lobby := SubViewport.new()
		vp_lobby.size = size
		root.add_child(vp_lobby)
		var lobby := LobbyOverlay.new()
		vp_lobby.add_child(lobby)
		await process_frame
		lobby.show_overlay("192.168.1.42", "deadpan-shiba", false)
		await process_frame
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[host_form]", size)
		if vp_lobby.gui_get_focus_owner() == null:
			_fail("LobbyOverlay[host_form] has no focus owner at %s" % size)

		lobby._set_mode("join", false)
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[join_form]", size)

		lobby.qa_show_preview()
		await process_frame
		await process_frame
		_check_bounds(vp_lobby, lobby, "LobbyOverlay[qa_preview]", size)
		if lobby._seat_cards.size() != 4:
			_fail("LobbyOverlay must render 4 seats, found %d" % lobby._seat_cards.size())
		if vp_lobby.gui_get_focus_owner() == null:
			_fail("LobbyOverlay[qa_preview] has no focus owner at %s" % size)
		vp_lobby.free()

		# 5. Lightened PauseOverlay
		var vp4 := SubViewport.new()
		vp4.size = size
		root.add_child(vp4)
		var pause := PauseOverlay.new()
		vp4.add_child(pause)
		await process_frame
		pause.show_overlay(false, false)
		await process_frame
		await process_frame
		_check_bounds(vp4, pause, "PauseOverlay", size)
		if vp4.gui_get_focus_owner() == null:
			_fail("PauseOverlay has no focus owner at %s" % size)
		vp4.free()

		# 6. Populated 4-Row RentOverlay (strict bottom margin >= 24px across all 3 viewport sizes!)
		var vp5 := SubViewport.new()
		vp5.size = size
		root.add_child(vp5)
		var rent := RentOverlay.new()
		vp5.add_child(rent)
		await process_frame
		rent.show_rent(2, 900, true, true, false, sample_outcomes)
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[4-player]", size)
		if not rent._rows_box.visible:
			_fail("RentOverlay[4-player] showdown rows not visible at %s" % size)
		var dock_rect := rent._dock.get_global_rect()
		var rows_rect := rent._rows_box.get_global_rect()
		var cta_rect := rent._cta_btn.get_global_rect()
		var max_bottom := float(size.y) - 24.0
		if dock_rect.end.y > max_bottom or rows_rect.end.y > max_bottom or cta_rect.end.y > max_bottom:
			_fail("RentOverlay[4-player] violates >=24px bottom safe margin at %s: dock=%s rows=%s cta=%s" % [size, dock_rect, rows_rect, cta_rect])
		if dock_rect.position.y < float(size.y) * 0.36:
			_fail("RentOverlay[4-player] encroaches upper Landlord Owl zone at %s: %s" % [size, dock_rect])
		if vp5.gui_get_focus_owner() == null:
			_fail("RentOverlay[4-player] has no focus owner at %s" % size)

		rent.show_rent(2, 900, false, true, false, [])
		await process_frame
		await process_frame
		_check_bounds(vp5, rent, "RentOverlay[fallback]", size)
		if not rent._status_lbl.visible:
			_fail("RentOverlay[fallback] single-line status not visible at %s" % size)
		if vp5.gui_get_focus_owner() == null:
			_fail("RentOverlay[fallback] has no focus owner at %s" % size)
		vp5.free()

		# 7. Lightened GameOverOverlay
		var vp6 := SubViewport.new()
		vp6.size = size
		root.add_child(vp6)
		var go := GameOverOverlay.new()
		vp6.add_child(go)
		await process_frame
		go.show_result(true, "柴探长 (你)", 3, h, true)
		await process_frame
		await process_frame
		_check_bounds(vp6, go, "GameOverOverlay[win]", size)
		var go_cy := go._sheet.get_global_rect().get_center().y
		if absf(go_cy - float(size.y) * 0.5) > 28.0:
			_fail("GameOverOverlay[win] not vertically centered at %s: center_y=%.1f vs %.1f" % [size, go_cy, float(size.y) * 0.5])
		if vp6.gui_get_focus_owner() == null:
			_fail("GameOverOverlay[win] has no focus owner at %s" % size)

		go.show_result(false, "狐老板", 3, h, false)
		await process_frame
		await process_frame
		_check_bounds(vp6, go, "GameOverOverlay[loss]", size)
		if vp6.gui_get_focus_owner() == null:
			_fail("GameOverOverlay[loss] has no focus owner at %s" % size)
		vp6.free()

		# 8. CinemaBanner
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

		# 9. TensionVignette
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
