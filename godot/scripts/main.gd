extends Node

## Main game-state & orchestration controller for Crook's Bar (Godot 4.3+).
## - Layer 10: TensionVignette (1.2 Hz roulette heartbeat + gunshot flash)
## - Layer 20: MatchHud + CinemaBanner
## - Layer 30: TitleScreen + LobbyOverlay + RentOverlay + GameOverOverlay
## - Layer 40: PauseOverlay + GuideOverlay
## - Seamless Single-Player + Host-Authoritative LAN/Direct-IP Multiplayer (`NetManager`)
## - Live Spatial 3D Microphone Voice Chat (`VoiceChat` [V] PTT / [M] Mute) + Jaw Lip-Sync + Remote Head-Look
## - Viral Social Emotes (`[1]`–`[5]`: Drink, Ecstatic Cigar Smoke, Table Slam Point, Laugh, Coin Flip)

var core := GameCore.new()
var _client_world_core := GameCore.new()
var world := TavernWorld.new()
var sfx := SfxSynth.new()
var net := NetManager.new()
var voice := VoiceChat.new()

var fx_layer := CanvasLayer.new()
var hud_layer := CanvasLayer.new()
var screen_layer := CanvasLayer.new()
var modal_layer := CanvasLayer.new()

var tension_vignette := TensionVignette.new()
var match_hud := MatchHud.new()
var cinema_banner := CinemaBanner.new()
var title_screen := TitleScreen.new()
var lobby_overlay := LobbyOverlay.new()
var rent_overlay := RentOverlay.new()
var gameover_overlay := GameOverOverlay.new()
var pause_overlay := PauseOverlay.new()
var guide_overlay := GuideOverlay.new()

var selected_char_idx := 3  # Deadpan Shiba
var draft_price := 450
var draft_use_swap := false
var snipe_target_idx := 0
var last_event_id := 0

# Multiplayer & Local Player identity
var is_online_match := false
var local_pid := "p0"
var local_seat := 0
var online_turn_timer := 0.0
var online_turn_total := 0.0
var _last_turn_key := ""
var _timer_sync_accum := 0.0

# Pacing & choreographed Roulette state
const HUMAN_SOCIAL_COOLDOWN_SEC := 3.8
const AI_SOCIAL_MIN_CHIPS := 380
const EMOTE_COOLDOWNS := {
	"DRINK": 3.8,
	"SMOKE": 3.8,
	"SLAM_POINT": 2.5,
	"LAUGH": 3.0,
	"COIN_FLIP": 2.0,
}

var ai_cooldown := 0.0
var ai_decision_stage := 0       # 0 = thinking/considering, 1 = decision announced -> execute
var ai_pending_action: Dictionary = {}
var pending_human_pass_timer := 0.0
var reveal_cooldown := 0.0
var post_shot_hold := 0.0
var roulette_stage := 0          # AI roulette: 0=raise -> 1=spin+cock -> 2=pull
var human_shot_stage := 0        # Human FP roulette: 0=idle -> 1=spin+cock -> 2=silence -> fire!
var human_shot_timer := 0.0
var heartbeat_timer := 0.0
var human_social_cooldown := 0.0
var _human_social_was_cd := false
var emote_cooldowns: Dictionary = {
	"DRINK": 0.0,
	"SMOKE": 0.0,
	"SLAM_POINT": 0.0,
	"LAUGH": 0.0,
	"COIN_FLIP": 0.0,
}
var ai_social_timer := 9.0

# Spectator mode state (when local player is eliminated while >= 2 players remain)
var is_spectating := false
var spectator_target_pid := ""
var spectator_rent_timer := 0.0

var is_paused := false
var show_rules := false
var show_lobby := false
var _tab_held := false
var _ptt_held := false
var _last_phase := ""

func _ready() -> void:
	add_child(world)
	add_child(sfx)
	add_child(net)
	add_child(voice)
	voice.bind_network(net)
	_setup_ui_layers()
	_connect_ui_signals()
	_connect_net_and_voice_signals()
	_enter_title_screen(false)

func _setup_ui_layers() -> void:
	fx_layer.layer = 10
	hud_layer.layer = 20
	screen_layer.layer = 30
	modal_layer.layer = 40

	add_child(fx_layer)
	add_child(hud_layer)
	add_child(screen_layer)
	add_child(modal_layer)

	fx_layer.add_child(tension_vignette)

	hud_layer.add_child(match_hud)
	hud_layer.add_child(cinema_banner)

	screen_layer.add_child(title_screen)
	screen_layer.add_child(lobby_overlay)
	screen_layer.add_child(rent_overlay)
	screen_layer.add_child(gameover_overlay)

	modal_layer.add_child(pause_overlay)
	modal_layer.add_child(guide_overlay)

func _connect_ui_signals() -> void:
	title_screen.play_requested.connect(_start_new_match)
	title_screen.multiplayer_requested.connect(func() -> void: _set_lobby_visible(true))
	title_screen.guide_requested.connect(func() -> void: _set_guide_visible(not show_rules))
	title_screen.quit_requested.connect(func() -> void: get_tree().quit())
	title_screen.character_selected.connect(func(idx: int) -> void:
		selected_char_idx = idx
		sfx.play("slide")
		_preview_selected_character()
	)
	title_screen.ui_sfx.connect(func(key: String) -> void: sfx.play("tick" if key == "click" else key))

	lobby_overlay.close_requested.connect(func() -> void: _set_lobby_visible(false))
	lobby_overlay.host_room_requested.connect(_on_lobby_host_room)
	lobby_overlay.join_room_requested.connect(_on_lobby_join_room)
	lobby_overlay.leave_room_requested.connect(_on_lobby_leave_room)
	lobby_overlay.character_change_requested.connect(_on_lobby_char_changed)
	lobby_overlay.toggle_ready_requested.connect(func() -> void: net.request_toggle_ready())
	lobby_overlay.start_match_requested.connect(_on_lobby_start_match)
	lobby_overlay.mic_mode_changed.connect(func(mode: String) -> void:
		voice.set_mic_mode(mode)
		_sync_mic_ui_state()
	)
	lobby_overlay.mic_mute_toggled.connect(func(muted: bool) -> void:
		voice.set_muted(muted)
		_sync_mic_ui_state()
	)
	lobby_overlay.ui_sfx.connect(func(key: String) -> void: sfx.play("tick" if key == "click" else key))

	pause_overlay.resume_requested.connect(func() -> void: _set_paused(false))
	pause_overlay.guide_requested.connect(func() -> void: _set_guide_visible(true))
	pause_overlay.toggle_mute_requested.connect(func() -> void:
		sfx.muted = not sfx.muted
		pause_overlay.set_muted(sfx.muted)
	)
	pause_overlay.return_title_requested.connect(func() -> void: _enter_title_screen(true))
	pause_overlay.ui_sfx.connect(func(key: String) -> void: sfx.play("tick" if key == "click" else key))

	guide_overlay.close_requested.connect(func() -> void:
		sfx.play("tick")
		_set_guide_visible(false)
	)
	guide_overlay.ui_sfx.connect(func(key: String) -> void: sfx.play("tick" if key == "click" else key))

	rent_overlay.advance_requested.connect(_do_advance_rent)

	gameover_overlay.rematch_requested.connect(_on_rematch_requested)
	gameover_overlay.return_title_requested.connect(func() -> void: _enter_title_screen(true))

func _connect_net_and_voice_signals() -> void:
	net.lobby_updated.connect(_on_net_lobby_updated)
	net.connection_state_changed.connect(_on_net_connection_state_changed)
	net.match_started.connect(_on_net_match_started)
	net.state_snapshot_received.connect(_on_net_state_snapshot)
	net.remote_emote_received.connect(_on_net_remote_emote)
	net.remote_look_received.connect(_on_net_remote_look)
	net.action_rejected.connect(func(reason: String) -> void:
		if not reason.is_empty():
			cinema_banner.show_banner(reason, CrooksTheme.BLOOD_DANGER, 1.6)
	)

	voice.speaker_rms_changed.connect(func(pid: String, rms: float) -> void:
		var wpid := _net_to_world_pid(pid)
		world.set_player_voice_level(wpid, rms)
		match_hud.set_speaker_voice_level(pid, rms)
	)

# --- Seat Rotation Helpers (Keeps Local Player in FP Seat 0 on All 4 Online Clients!) ---

func _net_to_world_pid(pid: String) -> String:
	if not is_online_match or local_seat == 0:
		return pid
	if pid.length() < 2 or not pid.begins_with("p"):
		return pid
	var s := int(pid.substr(1))
	return "p%d" % ((s - local_seat + 4) % 4)

func _net_to_world_seat(seat_idx: int) -> int:
	if not is_online_match or local_seat == 0:
		return seat_idx
	return (seat_idx - local_seat + 4) % 4

func _get_world_core() -> GameCore:
	if not is_online_match or local_seat == 0:
		return core
	# Build rotated mirror for TavernWorld so remote clients sit in FP Seat 0!
	_client_world_core.phase = core.phase
	_client_world_core.night = core.night
	_client_world_core.round_in_night = core.round_in_night
	_client_world_core.total_round = core.total_round
	_client_world_core.rent_amount = core.rent_amount
	_client_world_core.merchant_id = _net_to_world_pid(core.merchant_id)
	_client_world_core.asking_price = core.asking_price
	_client_world_core.current_buyer_id = _net_to_world_pid(core.current_buyer_id)
	_client_world_core.roulette_target_id = _net_to_world_pid(core.roulette_target_id)
	_client_world_core.roulette_reason = core.roulette_reason
	_client_world_core.snipe_shooter_id = _net_to_world_pid(core.snipe_shooter_id)
	_client_world_core.winner_id = _net_to_world_pid(core.winner_id)

	var rot_queue: Array = []
	for qpid in core.buyer_queue:
		rot_queue.append(_net_to_world_pid(str(qpid)))
	_client_world_core.buyer_queue = rot_queue

	var rot_known: Array = []
	for kpid in core.box.get("known_by", []):
		rot_known.append(_net_to_world_pid(str(kpid)))
	_client_world_core.box = {
		"actual_item": core.box.get("actual_item", "HIDDEN"),
		"gold_value": int(core.box.get("gold_value", 0)),
		"swapped_by": _net_to_world_pid(str(core.box.get("swapped_by", ""))),
		"known_by": rot_known,
	}
	_client_world_core.last_resolution = core.last_resolution.duplicate(true)

	var rot_players: Array = []
	rot_players.resize(core.players.size())
	for p in core.players:
		var pc: Dictionary = p.duplicate(true)
		var wseat := _net_to_world_seat(int(p.get("seat", 0)))
		pc["seat"] = wseat
		pc["id"] = "p%d" % wseat
		pc["is_human"] = (wseat == 0)
		if wseat >= 0 and wseat < rot_players.size():
			rot_players[wseat] = pc
	_client_world_core.players = rot_players
	return _client_world_core

func _bind_voice_spatial_heads() -> void:
	var head_map: Dictionary = {}
	for p in core.players:
		var pid: String = str(p.get("id", ""))
		if pid == local_pid:
			continue
		var head := world.get_player_head_node(_net_to_world_pid(pid))
		if head != null:
			head_map[pid] = head
	voice.bind_remote_speakers(head_map)

# --- Lobby & Network Callbacks ---

func _set_lobby_visible(open: bool) -> void:
	if not world.is_title_mode and open:
		return
	show_lobby = open
	if show_lobby:
		world.set_lineup_hovered("")
		title_screen.set_hovered_character("")
		var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
		voice.set_lobby_mic_test(true)
		lobby_overlay.set_mic_state(voice.get_mic_mode(), voice.is_muted(), voice.is_speaking(), voice.get_local_rms(), voice.is_capture_available())
		lobby_overlay.show_overlay(net.get_local_ip(), cid, true)
	else:
		if net.is_online() and not is_online_match:
			net.leave_room()
			lobby_overlay.set_room_info(false, false, "")
		voice.set_lobby_mic_test(false)
		lobby_overlay.hide_overlay(true)
		if world.is_title_mode:
			title_screen.focus_default()
	_update_mouse_capture()

func _on_lobby_host_room(player_name: String, port: int, char_id: String) -> void:
	var err := net.host_room(player_name, char_id, port)
	if err == OK:
		sfx.play("bell", -6.0)
		lobby_overlay.set_room_info(true, true, "%s:%d" % [net.room_host_ip, net.room_port], net.get_local_pid())
		lobby_overlay.update_seats(net.get_lobby_seats())

func _on_lobby_join_room(host_ip: String, port: int, player_name: String, char_id: String) -> void:
	net.join_room(host_ip, port, player_name, char_id)

func _on_lobby_leave_room() -> void:
	net.leave_room()
	lobby_overlay.set_room_info(false, false, "")
	lobby_overlay.set_connection_state("offline", "已离开房间")

func _on_lobby_char_changed(char_id: String) -> void:
	var idx := GameCore.CHARACTER_ORDER.find(char_id)
	if idx >= 0:
		selected_char_idx = idx
		_preview_selected_character()
	if net.is_online():
		net.request_change_character(char_id)

func _on_lobby_start_match() -> void:
	if not net.is_room_host():
		return
	net.bind_host_core(core)
	net.start_network_match()

func _on_net_lobby_updated(seats: Array) -> void:
	if net.is_online() and not is_online_match:
		var addr := "%s:%d" % [net.room_host_ip, net.room_port]
		lobby_overlay.set_room_info(true, net.is_room_host(), addr, net.get_local_pid())
	lobby_overlay.update_seats(seats)

func _on_net_connection_state_changed(state: String, detail: String) -> void:
	lobby_overlay.set_connection_state(state, detail)
	if state == "connected" and not net.is_room_host():
		lobby_overlay.set_room_info(true, false, "%s:%d" % [net.room_host_ip, net.room_port], net.get_local_pid())
	elif state == "peer_left":
		if is_online_match:
			cinema_banner.show_banner(detail if not detail.is_empty() else "有玩家断线，AI 已接管座位", CrooksTheme.BRASS_GOLD, 2.4)
	elif state == "disconnected" or state == "error":
		if is_online_match:
			var notice := detail if not detail.is_empty() else "房主已离开房间或连接断开"
			is_online_match = false
			_enter_title_screen(false)
			cinema_banner.show_impact("联机中断", notice, CrooksTheme.BLOOD_DANGER, 2.6)
		elif show_lobby:
			lobby_overlay.set_room_info(false, false, "")

func _on_net_match_started(init_payload: Dictionary) -> void:
	is_online_match = true
	local_pid = str(init_payload.get("local_pid", net.get_local_pid()))
	local_seat = int(init_payload.get("local_seat", net.get_local_seat()))
	if not net.is_room_host():
		var snap: Dictionary = init_payload.get("snapshot", {})
		if not snap.is_empty():
			core.apply_network_snapshot(snap)

	_reset_match_runtime_state()
	show_lobby = false
	voice.set_lobby_mic_test(false)
	lobby_overlay.hide_overlay(false)
	title_screen.hide_screen(true)
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	rent_overlay.hide_overlay(false)
	gameover_overlay.hide_overlay(false)
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	match_hud.reset_state()
	match_hud.set_local_pid(local_pid)
	match_hud.visible = true

	world.set_title_lineup_mode(false)
	world.hold_roulette_visuals = false
	world.setup_players(_get_world_core().players)
	_bind_voice_spatial_heads()
	_sync_mic_ui_state()
	sfx.play("bell", -4.0)
	_update_mouse_capture()
	_sync_all()

func _on_net_state_snapshot(masked_state: Dictionary, _events: Array) -> void:
	if not is_online_match:
		return
	if not net.is_room_host():
		core.apply_network_snapshot(masked_state)
	# Sync remote/host turn timer readout
	if masked_state.has("turn_timer") and masked_state["turn_timer"] is Dictionary:
		var tt: Dictionary = masked_state["turn_timer"]
		online_turn_timer = float(tt.get("remaining", 0.0))
		online_turn_total = float(tt.get("total", 0.0))
	else:
		_refresh_online_turn_timer_if_changed()
	match_hud.set_turn_timer(online_turn_timer, online_turn_total)
	_sync_all()

func _on_net_remote_emote(pid: String, emote_id: String, target_yaw: float) -> void:
	if world.is_title_mode or pid == local_pid:
		return
	var wpid := _net_to_world_pid(pid)
	world.play_social_emote(wpid, emote_id, target_yaw)
	_play_emote_sfx(emote_id, -5.0)

func _on_net_remote_look(pid: String, yaw: float, pitch: float) -> void:
	if world.is_title_mode or pid == local_pid:
		return
	world.set_remote_look(_net_to_world_pid(pid), yaw, pitch)

func _sync_mic_ui_state() -> void:
	var mode := voice.get_mic_mode()
	var muted := voice.is_muted()
	var speaking := voice.is_speaking()
	var rms := voice.get_local_rms()
	match_hud.set_mic_status(mode, muted, speaking, rms)
	if show_lobby:
		lobby_overlay.set_mic_state(mode, muted, speaking, rms, voice.is_capture_available())

func _make_turn_timer_dict() -> Dictionary:
	return {
		"remaining": maxf(0.0, online_turn_timer),
		"total": maxf(0.0, online_turn_total),
		"actor_id": core.get_active_actor_id(),
	}

func _refresh_online_turn_timer_if_changed() -> void:
	if not is_online_match:
		online_turn_timer = 0.0
		online_turn_total = 0.0
		return
	var actor := core.get_active_actor_id()
	var tkey := "%s|%s|%d|%d" % [core.phase, actor, core.total_round, core.buyer_queue.size()]
	if tkey == _last_turn_key:
		return
	_last_turn_key = tkey
	var p := core.get_player(actor)
	var is_human_turn := (not p.is_empty()) and bool(p.get("is_human", false))
	if is_human_turn and (core.phase == "MERCHANT_PEEK_AND_PRICE" or core.phase == "BUYER_DECISION" or core.phase == "SNIPE_TARGET" or core.phase == "ROULETTE"):
		online_turn_total = GameCore.get_turn_timeout_for_phase(core.phase)
		online_turn_timer = online_turn_total
	else:
		online_turn_total = 0.0
		online_turn_timer = 0.0

func _is_editing_text() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit

func _update_mouse_capture() -> void:
	var need_cursor := world.is_title_mode or show_lobby or is_paused or show_rules or core.phase == "GAME_OVER" or (core.phase == "RENT_COLLECTION" and not is_spectating)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if need_cursor else Input.MOUSE_MODE_CAPTURED

func _get_alive_pids() -> Array:
	var out: Array = []
	for p in _get_world_core().get_alive_players():
		out.append(str(p["id"]))
	return out

func _enter_spectator_mode() -> void:
	if is_spectating:
		return
	is_spectating = true
	spectator_target_pid = ""
	spectator_rent_timer = 0.0
	world.set_spectator_mode(true, "")
	var lbl := world.get_spectator_label()
	match_hud.set_spectator_mode(true, lbl if not lbl.is_empty() else "全局赌桌")
	_sync_hud_visibility()
	_update_mouse_capture()

func _exit_spectator_mode() -> void:
	is_spectating = false
	spectator_target_pid = ""
	spectator_rent_timer = 0.0
	world.set_spectator_mode(false, "")
	match_hud.set_spectator_mode(false)

func _set_paused(paused: bool) -> void:
	if world.is_title_mode:
		return
	is_paused = paused
	if is_paused:
		pause_overlay.show_overlay(sfx.muted, true)
	else:
		pause_overlay.hide_overlay(true)
	_sync_hud_visibility()
	_update_mouse_capture()

func _set_guide_visible(open: bool) -> void:
	show_rules = open
	if show_rules:
		world.set_lineup_hovered("")
		title_screen.set_hovered_character("")
		if is_paused:
			pause_overlay.visible = false
		guide_overlay.show_overlay(true)
	else:
		guide_overlay.hide_overlay(true)
		if world.is_title_mode and not show_lobby:
			title_screen.focus_default()
		elif is_paused:
			pause_overlay.visible = true
			pause_overlay.modulate.a = 1.0
			pause_overlay.focus_default()
	_sync_hud_visibility()
	_update_mouse_capture()

func _sync_hud_visibility() -> void:
	var hide_hud := world.is_title_mode or show_lobby or show_rules or is_paused or core.phase == "RENT_COLLECTION" or core.phase == "GAME_OVER"
	match_hud.visible = not hide_hud
	if hide_hud and _tab_held:
		_tab_held = false
		match_hud.set_tab_held(false)

func _reset_match_runtime_state() -> void:
	_exit_spectator_mode()
	last_event_id = 0
	draft_price = 450
	draft_use_swap = false
	snipe_target_idx = 0
	is_paused = false
	show_rules = false
	ai_cooldown = 0.0
	ai_decision_stage = 0
	ai_pending_action = {}
	pending_human_pass_timer = 0.0
	reveal_cooldown = 0.0
	post_shot_hold = 0.0
	roulette_stage = 0
	human_shot_stage = 0
	human_shot_timer = 0.0
	heartbeat_timer = 0.0
	human_social_cooldown = 0.0
	_human_social_was_cd = false
	for k in emote_cooldowns.keys():
		emote_cooldowns[k] = 0.0
	ai_social_timer = randf_range(7.0, 13.0)
	online_turn_timer = 0.0
	online_turn_total = 0.0
	_last_turn_key = ""
	_timer_sync_accum = 0.0
	_last_phase = ""

func _enter_title_screen(animate := true) -> void:
	if net.is_online():
		net.leave_room()
	voice.unbind_remote_speakers()
	voice.set_lobby_mic_test(false)
	is_online_match = false
	local_pid = "p0"
	local_seat = 0
	show_lobby = false
	world.hold_roulette_visuals = false
	_reset_match_runtime_state()
	_last_phase = "TITLE"

	match_hud.visible = false
	match_hud.reset_state()
	match_hud.set_local_pid("p0")
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	lobby_overlay.set_room_info(false, false, "")
	lobby_overlay.hide_overlay(false)
	rent_overlay.hide_overlay(false)
	gameover_overlay.hide_overlay(false)
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)

	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	world.set_lineup_selected(cid, false)
	world.set_title_lineup_mode(true, not animate)
	title_screen.show_screen(animate)

	_update_mouse_capture()
	_preview_selected_character(false)

func _preview_selected_character(trigger_reaction := true) -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	title_screen.set_selected_character(selected_char_idx, trigger_reaction)
	core.phase = "TITLE"
	world.set_lineup_selected(cid, trigger_reaction)

func _on_rematch_requested() -> void:
	if is_online_match:
		if net.is_room_host():
			net.bind_host_core(core)
			net.start_network_match()
		else:
			cinema_banner.show_banner("等待房主开启下一局…", CrooksTheme.BRASS_GOLD, 1.8)
	else:
		_start_new_match()

func _start_new_match() -> void:
	if net.is_online():
		net.leave_room()
	voice.unbind_remote_speakers()
	voice.set_lobby_mic_test(false)
	is_online_match = false
	local_pid = "p0"
	local_seat = 0
	show_lobby = false

	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	_reset_match_runtime_state()
	core.start_game(cid)

	world.set_title_lineup_mode(false)
	world.hold_roulette_visuals = false
	lobby_overlay.hide_overlay(false)
	title_screen.hide_screen(true)
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	rent_overlay.hide_overlay(false)
	gameover_overlay.hide_overlay(false)
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	match_hud.reset_state()
	match_hud.set_local_pid("p0")
	match_hud.set_turn_timer(0.0, 0.0)
	match_hud.visible = true

	world.setup_players(core.players)
	_sync_mic_ui_state()
	sfx.play("bell", -4.0)
	_update_mouse_capture()
	_sync_all()

func _get_snipe_candidates() -> Array:
	var out: Array = []
	for p in core.get_alive_players():
		if str(p["id"]) != local_pid:
			out.append(p)
	return out

func _current_snipe_target_name() -> String:
	var cands := _get_snipe_candidates()
	if cands.is_empty():
		return ""
	return str(cands[clampi(snipe_target_idx, 0, cands.size() - 1)]["name"])

func _play_item_reveal_sfx(item: String) -> void:
	sfx.play("box_open")
	match item:
		"GOLD":
			sfx.play("gold")
		"BOMB":
			sfx.play("bomb")
		"SNIPE":
			sfx.play("snipe")
		"ROBIN_HOOD":
			sfx.play("robin")

func _play_emote_sfx(emote_id: String, vol_db := 0.0) -> void:
	match emote_id:
		"drink":
			sfx.play("drink", vol_db)
		"smoke":
			sfx.play("smoke", vol_db)
		"slam_point":
			sfx.play("table_slam", vol_db)
		"laugh":
			sfx.play("emote_laugh", vol_db)
		"coin_flip":
			sfx.play("coin_flip", vol_db)

func _sync_all() -> void:
	var is_client_online := is_online_match and not net.is_room_host()
	for ev in core.event_log:
		if int(ev["id"]) <= last_event_id:
			continue
		last_event_id = int(ev["id"])
		var t: String = str(ev.get("type", ""))
		var actor_id: String = str(ev.get("actor_id", ""))
		var w_actor := _net_to_world_pid(actor_id)
		var w_merch := _net_to_world_pid(core.merchant_id)

		if t == "BOX_BOUGHT":
			var it: String = str(core.last_resolution.get("item", "GOLD"))
			if is_online_match and actor_id != local_pid:
				_play_item_reveal_sfx(it)
			if it == "BOMB":
				cinema_banner.show_impact("定时炸弹！", ev["text"], CrooksTheme.BLOOD_DANGER, 1.8)
				world.set_mood(w_actor, "shock", 2.8)
				world.set_mood(w_merch, "smug", 2.8)
				for p in core.get_alive_players():
					var pid_s := str(p["id"])
					if pid_s != actor_id and pid_s != core.merchant_id:
						world.set_mood(_net_to_world_pid(pid_s), "shock", 1.7)
			elif it == "SNIPE":
				cinema_banner.show_impact("借刀杀人！", ev["text"], CrooksTheme.BLOOD_DANGER, 1.7)
				world.set_mood(w_actor, "point", 2.2)
				for p in core.get_alive_players():
					var pid_s := str(p["id"])
					if pid_s != actor_id:
						world.set_mood(_net_to_world_pid(pid_s), "shock", 1.9)
			elif it == "ROBIN_HOOD":
				cinema_banner.show_banner(ev["text"], CrooksTheme.FELT_SAFE, 2.3)
				world.set_mood(w_actor, "smug", 2.4)
				for p in core.get_alive_players():
					var pid_s := str(p["id"])
					if pid_s != actor_id:
						world.set_mood(_net_to_world_pid(pid_s), "shock", 1.8)
			else:
				cinema_banner.show_banner(ev["text"], CrooksTheme.BRASS_HOT, 2.3)
				world.set_mood(w_actor, "smug", 2.3)
				if core.merchant_id != actor_id:
					world.set_mood(w_merch, "pass", 1.6)
		elif t == "BOX_UNSOLD":
			var it: String = str(core.last_resolution.get("item", "GOLD"))
			if is_online_match:
				_play_item_reveal_sfx(it)
			if it == "BOMB":
				cinema_banner.show_impact("自作自受！", ev["text"], CrooksTheme.BLOOD_DANGER, 1.8)
				world.set_mood(w_merch, "shock", 2.8)
				for p in core.get_alive_players():
					var pid_s := str(p["id"])
					if pid_s != core.merchant_id:
						world.set_mood(_net_to_world_pid(pid_s), "smug", 2.4)
			else:
				cinema_banner.show_banner(ev["text"], CrooksTheme.BRASS_HOT, 2.2)
				world.set_mood(w_merch, "pass", 1.8)
		elif t == "RENT_DEFAULTED":
			world.set_mood(w_actor, "shock", 3.0)
		elif t == "BLACK_MARKET_BAILOUT" or t == "TURN_TIMEOUT":
			cinema_banner.show_banner(str(ev.get("text", "")), CrooksTheme.BRASS_GOLD, 2.0)
		elif t == "ROULETTE_BANG":
			if actor_id == local_pid:
				cinema_banner.show_impact("实弹击发！", "你倒在了牌桌上", CrooksTheme.BLOOD_DANGER, 1.85)
				if is_online_match:
					world.hold_roulette_visuals = true
					post_shot_hold = 2.4
					sfx.play("bang")
					world.trigger_fp_shot(true)
					world.trigger_nearby_flinch("p0")
					tension_vignette.trigger_death_burst(2.2)
			else:
				var pname := str(core.get_player(actor_id).get("name", ""))
				cinema_banner.show_impact("实弹！", "%s 当场倒下" % pname, CrooksTheme.BLOOD_DANGER, 1.6)
				if is_client_online or (is_online_match and bool(core.get_player(actor_id).get("is_human", false))):
					world.hold_roulette_visuals = true
					post_shot_hold = 2.2
					sfx.play("bang")
					world.trigger_ai_shot(w_actor, true)
					world.trigger_nearby_flinch(w_actor)
					tension_vignette.trigger_flash(Color(1.0, 0.36, 0.22), 0.30)
					tension_vignette.trigger_spike(0.38)
		elif t == "ROULETTE_CLICK":
			if actor_id == local_pid:
				cinema_banner.show_impact("空 枪 ！", "捡回一条命", CrooksTheme.FELT_SAFE, 1.4)
				if is_online_match:
					world.hold_roulette_visuals = true
					post_shot_hold = 1.75
					sfx.play("click")
					sfx.play("relief", -3.0)
					world.trigger_fp_shot(false)
					tension_vignette.trigger_spike(0.32)
					tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.24)
			else:
				var pname := str(core.get_player(actor_id).get("name", ""))
				cinema_banner.show_impact("空 枪 ！", "%s 惊险逃生" % pname, CrooksTheme.FELT_SAFE, 1.35)
				if is_client_online or (is_online_match and bool(core.get_player(actor_id).get("is_human", false))):
					world.hold_roulette_visuals = true
					post_shot_hold = 1.65
					sfx.play("click")
					sfx.play("relief", -4.0)
					world.trigger_ai_shot(w_actor, false)
		elif t == "SNIPE_CHOSEN":
			cinema_banner.show_impact("借刀杀人！", ev["text"], CrooksTheme.BLOOD_DANGER, 1.6)
			world.set_mood(w_actor, "point", 2.4)
			if core.roulette_target_id != "":
				world.set_mood(_net_to_world_pid(core.roulette_target_id), "shock", 2.4)
		elif t == "CARDS_DEALT":
			var deals: Array = ev.get("deals", [])
			if not deals.is_empty():
				sfx.play("card_deal")
				var rot_deals: Array = []
				for d in deals:
					var dc: Dictionary = d.duplicate()
					var dp := str(d.get("pid", ""))
					dc["pid"] = _net_to_world_pid(dp)
					dc["seat"] = _net_to_world_seat(int(d.get("seat", 0)))
					rot_deals.append(dc)
					if dp == local_pid:
						var ctype := str(d.get("card_type", "PEEK"))
						if ctype != "HIDDEN":
							match_hud.play_card_deal_animation(ctype)
				world.play_deal_cards_animation(rot_deals)

	if core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
		var cands := _get_snipe_candidates()
		snipe_target_idx = clampi(snipe_target_idx, 0, maxi(0, cands.size() - 1))
		world.snipe_highlight_id = _net_to_world_pid(str(cands[snipe_target_idx]["id"])) if not cands.is_empty() else ""
	else:
		world.snipe_highlight_id = ""

	var wcore := _get_world_core()
	world.sync_from_core(wcore, draft_use_swap)
	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
		var hname := str(core.get_player(local_pid).get("name", "你"))
		world.set_table_projection(
			"%s 坐庄" % hname,
			"暗换炸弹 · %s" % CrooksTheme.format_dollars(draft_price) if draft_use_swap else "报价 %s" % CrooksTheme.format_dollars(draft_price),
			CrooksTheme.BLOOD_DANGER if draft_use_swap else CrooksTheme.BRASS_HOT,
			0
		)
	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
		var cands := _get_snipe_candidates()
		if not cands.is_empty():
			var cand: Dictionary = cands[clampi(snipe_target_idx, 0, cands.size() - 1)]
			world.set_table_projection("借刀杀人", "锁定 %s" % str(cand["name"]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(cand["seat"])))

	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, _is_human_social_on_cooldown(), emote_cooldowns)
	if is_online_match:
		_refresh_online_turn_timer_if_changed()
		match_hud.set_turn_timer(online_turn_timer, online_turn_total)
	if not world.hold_roulette_visuals:
		_sync_phase_overlays()
	_sync_hud_visibility()
	_update_mouse_capture()
	_schedule_next_step()

func _sync_phase_overlays() -> void:
	var phase_changed := (_last_phase != core.phase)
	_last_phase = core.phase

	if core.phase == "RENT_COLLECTION":
		var human_paid := true
		var outcomes: Array = []
		for o in core.rent_outcomes:
			var pid: String = str(o["player_id"])
			var p := core.get_player(pid)
			if pid == local_pid:
				human_paid = bool(o["paid"])
			outcomes.append({
				"name": str(p.get("name", pid)),
				"is_human": (pid == local_pid),
				"paid": bool(o["paid"]),
				"amount": int(o["amount"]),
				"chips_left": int(p.get("chips", 0)),
				"odds": GameCore.get_odds_text(p) if not p.is_empty() else "1/6",
			})
		if phase_changed:
			sfx.play("bell", -2.0)
			sfx.play("tension_drone", -2.0)
		rent_overlay.show_rent(core.night, core.rent_amount, human_paid, not core.rent_queue.is_empty(), phase_changed, outcomes)
	elif rent_overlay.visible:
		rent_overlay.hide_overlay(true)

	if core.phase == "GAME_OVER":
		if is_spectating:
			is_spectating = false
			spectator_rent_timer = 0.0
			match_hud.set_spectator_mode(false)
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and (str(w.get("id", "")) == local_pid)
		var wname: String = str(w["name"]) if not w.is_empty() else ""
		if phase_changed:
			if won:
				sfx.play("victory", -2.0)
			else:
				sfx.play("tension_drone", -3.0)
				if core.winner_id != "" and core.winner_id != local_pid:
					world.set_mood(_net_to_world_pid(core.winner_id), "smug", 6.0)
		gameover_overlay.show_result(won, wname, core.night, core.get_player(local_pid), phase_changed)
	else:
		if gameover_overlay.visible:
			gameover_overlay.hide_overlay(false)
		var human_p := core.get_player(local_pid)
		if not world.is_title_mode and not human_p.is_empty() and not bool(human_p.get("alive", true)) and core.get_alive_players().size() >= 2:
			if not is_spectating:
				_enter_spectator_mode()
			elif not spectator_target_pid.is_empty():
				var watched := _get_world_core().get_player(spectator_target_pid)
				if watched.is_empty() or not bool(watched.get("alive", false)):
					spectator_target_pid = ""
					world.set_spectator_mode(true, "")
					match_hud.set_spectator_mode(true, world.get_spectator_label())

func _schedule_next_step() -> void:
	ai_cooldown = 0.0
	ai_decision_stage = 0
	ai_pending_action = {}
	reveal_cooldown = 0.0
	roulette_stage = 0
	spectator_rent_timer = 0.0
	match_hud.clear_handoff_prompt()

	# Online clients never schedule authoritative AI/reveal timers
	if is_online_match and not net.is_room_host():
		return

	if post_shot_hold > 0.0 or human_shot_stage > 0 or pending_human_pass_timer > 0.0:
		return
	if core.phase == "RENT_COLLECTION":
		if is_spectating:
			spectator_rent_timer = 2.4
		return
	if core.phase == "BOX_REVEAL":
		reveal_cooldown = 2.8
		return
	var ai_act := core.decide_ai_action()
	if not ai_act.is_empty():
		var act_pid := str(ai_act["player_id"])
		if ai_act["type"] == "PULL_TRIGGER":
			roulette_stage = 0
			world.set_ai_roulette_stage(_net_to_world_pid(act_pid), "raise_mid")
			ai_cooldown = 1.05
		elif core.phase == "BUYER_DECISION":
			var bname: String = str(core.get_player(act_pid).get("name", ""))
			world.set_mood(_net_to_world_pid(act_pid), "consider", 1.25)
			match_hud.set_handoff_prompt("%s → %s 考虑中…" % [CrooksTheme.format_dollars(core.asking_price), bname], CrooksTheme.BRASS_HOT)
			ai_cooldown = 1.0
		elif core.phase == "MERCHANT_PEEK_AND_PRICE":
			var mname: String = str(core.get_player(core.merchant_id).get("name", ""))
			match_hud.set_handoff_prompt("%s 正在暗看黑箱并定价…" % mname, CrooksTheme.PARCHMENT)
			ai_cooldown = 1.05
		else:
			ai_cooldown = 1.25

func _adjust_price(delta: int) -> void:
	draft_price = clampi(draft_price + delta, GameCore.MIN_ASKING_PRICE, GameCore.MAX_ASKING_PRICE)
	sfx.play("tick")
	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
	match_hud.pulse_dial(-1 if delta < 0 else 1)
	match_hud.flash_keycap("ADJUST")
	world.notify_price_adjusted(draft_price, delta)
	var hname := str(core.get_player(local_pid).get("name", "你"))
	world.set_table_projection(
		"%s 坐庄" % hname,
		"暗换炸弹 · %s" % CrooksTheme.format_dollars(draft_price) if draft_use_swap else "报价 %s" % CrooksTheme.format_dollars(draft_price),
		CrooksTheme.BLOOD_DANGER if draft_use_swap else CrooksTheme.BRASS_HOT,
		0
	)

func _confirm_merchant_price() -> void:
	match_hud.flash_keycap("CONFIRM")
	var used_swap := draft_use_swap
	if is_online_match:
		sfx.play("slam")
		sfx.play("box_slide")
		if used_swap:
			sfx.play("card_flick")
			world.trigger_card_flick("SWAP")
		world.trigger_slam()
		draft_use_swap = false
		net.submit_player_action("set_price", {"price": draft_price, "use_swap": used_swap})
		return
	if core.act_set_price(local_pid, draft_price, draft_use_swap):
		sfx.play("slam")
		sfx.play("box_slide")
		if used_swap:
			sfx.play("card_flick")
			world.trigger_card_flick("SWAP")
		world.trigger_slam()
		draft_use_swap = false
		_sync_all()

func _do_human_buy() -> void:
	match_hud.flash_keycap("BUY")
	if is_online_match:
		net.submit_player_action("buy")
		return
	if core.act_buy_box(local_pid):
		var it: String = core.last_resolution.get("item", "GOLD")
		_play_item_reveal_sfx(it)
		_sync_all()

func _do_human_pass() -> void:
	if pending_human_pass_timer > 0.0:
		return
	match_hud.flash_keycap("PASS")
	if is_online_match:
		sfx.play("box_slide")
		net.submit_player_action("pass")
		return
	if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid and core.buyer_queue.size() <= 1:
		var mname := str(core.get_player(core.merchant_id).get("name", "掌柜"))
		sfx.play("box_slide")
		match_hud.set_handoff_prompt("你选择跳过 · 全员流拍，退回掌柜 %s 自开…" % mname, CrooksTheme.BRASS_GOLD)
		pending_human_pass_timer = 0.68
		return
	if core.act_pass_box(local_pid):
		sfx.play("box_slide")
		if core.phase == "BOX_REVEAL":
			_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
		_sync_all()

func _do_human_cheat() -> void:
	var human := core.get_player(local_pid)
	if human.is_empty() or not human["alive"]:
		return
	var cards: Array = human["cheat_cards"]
	match_hud.flash_keycap("CHEAT")
	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
		if cards.has("SWAP"):
			draft_use_swap = not draft_use_swap
			sfx.play("card_flick")
			sfx.play("swap", -3.0)
			if draft_use_swap:
				world.trigger_card_flick("SWAP")
			tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
			_sync_all()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid:
		var already_peeked: bool = core.box.get("known_by", []).has(local_pid)
		if cards.has("PEEK") and not already_peeked:
			sfx.play("card_flick")
			sfx.play("peek")
			sfx.play("box_open", -4.0)
			world.trigger_card_flick("PEEK")
			tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.18)
			if is_online_match:
				net.submit_player_action("use_peek")
			elif core.act_use_peek(local_pid):
				_sync_all()
		elif cards.has("SWAP"):
			sfx.play("card_flick")
			sfx.play("swap")
			world.trigger_card_flick("SWAP")
			tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
			if is_online_match:
				net.submit_player_action("use_swap")
			elif core.act_use_swap(local_pid):
				if core.phase == "BOX_REVEAL":
					_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
				_sync_all()

func _do_human_swap_direct() -> void:
	var human := core.get_player(local_pid)
	if human.is_empty() or not human["alive"]:
		return
	var cards: Array = human["cheat_cards"]
	if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid and cards.has("SWAP"):
		match_hud.flash_keycap("SWAP")
		sfx.play("card_flick")
		sfx.play("swap")
		world.trigger_card_flick("SWAP")
		tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
		if is_online_match:
			net.submit_player_action("use_swap")
		elif core.act_use_swap(local_pid):
			if core.phase == "BOX_REVEAL":
				_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
			_sync_all()

func _do_snipe_confirm() -> void:
	var cands := _get_snipe_candidates()
	if cands.is_empty():
		return
	match_hud.flash_keycap("CONFIRM")
	var tid: String = str(cands[clampi(snipe_target_idx, 0, cands.size() - 1)]["id"])
	if is_online_match:
		sfx.play("snipe")
		sfx.play("spin")
		world.trigger_spin()
		net.submit_player_action("snipe", {"target_id": tid})
		return
	if core.act_choose_snipe(local_pid, tid):
		sfx.play("snipe")
		sfx.play("spin")
		world.trigger_spin()
		if tid == local_pid:
			match_hud.pulse_cylinder_spin()
		_sync_all()

func _begin_human_pull() -> void:
	if human_shot_stage > 0 or post_shot_hold > 0.0:
		return
	if core.phase != "ROULETTE" or core.roulette_target_id != local_pid:
		return
	match_hud.flash_keycap("PULL")
	match_hud.pulse_cylinder_spin()
	human_shot_stage = 1
	human_shot_timer = 0.48
	sfx.play("spin")
	sfx.play("cock")
	world.set_fp_roulette_stage("cock")
	tension_vignette.trigger_spike(0.30)
	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, _is_human_social_on_cooldown(), emote_cooldowns)

func _finish_human_pull() -> void:
	if is_online_match:
		net.submit_player_action("pull_trigger")
		return
	world.hold_roulette_visuals = true
	var res := core.act_pull_trigger(local_pid)
	if not res.is_empty():
		var live := bool(res["live"])
		if live:
			sfx.play("bang")
			world.trigger_fp_shot(true)
			world.trigger_nearby_flinch("p0")
			tension_vignette.trigger_death_burst(2.2)
			post_shot_hold = 2.4
		else:
			sfx.play("click")
			sfx.play("relief", -3.0)
			world.trigger_fp_shot(false)
			tension_vignette.trigger_spike(0.32)
			tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.24)
			post_shot_hold = 1.75
		_sync_all()
	else:
		world.hold_roulette_visuals = false

func _do_advance_rent() -> void:
	if core.phase != "RENT_COLLECTION":
		return
	sfx.play("tick")
	if is_online_match:
		if net.is_room_host():
			net.submit_player_action("next_night")
		else:
			cinema_banner.show_banner("等待房主推进下一夜…", CrooksTheme.BRASS_GOLD, 1.4)
		return
	core.act_advance_rent()
	if core.phase == "ROULETTE":
		sfx.play("spin")
		world.trigger_spin()
		if core.roulette_target_id == local_pid:
			match_hud.pulse_cylinder_spin()
	_sync_all()

func _input(event: InputEvent) -> void:
	if not world.is_title_mode or show_lobby or show_rules or _is_editing_text():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).keycode
		if k == KEY_A or k == KEY_LEFT:
			selected_char_idx = (selected_char_idx - 1 + 4) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character(true)
			get_viewport().set_input_as_handled()
		elif k == KEY_D or k == KEY_RIGHT:
			selected_char_idx = (selected_char_idx + 1) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character(true)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if world.is_title_mode and not show_lobby and not show_rules:
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var hovered := world.pick_lineup_character(mm.position)
			world.set_lineup_hovered(hovered)
			title_screen.set_hovered_character(hovered)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var picked := world.pick_lineup_character(mb.position)
				if picked != "":
					var idx := GameCore.CHARACTER_ORDER.find(picked)
					if idx >= 0:
						selected_char_idx = idx
						sfx.play("slide")
						_preview_selected_character(true)
						get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if not world.is_title_mode and not show_lobby and not is_paused and not show_rules and core.phase != "GAME_OVER" and core.phase != "RENT_COLLECTION":
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.keycode

	# Never hijack keys while user is typing IP / Port / Nickname in LobbyOverlay!
	if _is_editing_text():
		if k == KEY_ESCAPE:
			get_viewport().gui_release_focus()
		return

	# Global Microphone Mute toggle [M] (works in both Lobby and Match!)
	if k == KEY_M and (show_lobby or not world.is_title_mode):
		voice.set_muted(not voice.is_muted())
		sfx.play("tick", -4.0)
		_sync_mic_ui_state()
		return

	if show_lobby:
		if k == KEY_ESCAPE:
			if net.is_online():
				_on_lobby_leave_room()
			else:
				_set_lobby_visible(false)
		return

	if world.is_title_mode:
		if show_rules:
			if k == KEY_ESCAPE or k == KEY_F1:
				_set_guide_visible(false)
			elif k == KEY_SPACE or k == KEY_ENTER:
				if guide_overlay.get_current_page() >= guide_overlay.get_page_count() - 1:
					_set_guide_visible(false)
				else:
					guide_overlay.flip_page(1)
			elif k == KEY_A or k == KEY_LEFT:
				guide_overlay.flip_page(-1)
			elif k == KEY_D or k == KEY_RIGHT:
				guide_overlay.flip_page(1)
			return
		if k == KEY_A or k == KEY_LEFT:
			selected_char_idx = (selected_char_idx - 1 + 4) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character()
		elif k == KEY_D or k == KEY_RIGHT:
			selected_char_idx = (selected_char_idx + 1) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character()
		elif k == KEY_ENTER or k == KEY_SPACE:
			title_screen.flash_keycap("START")
			_start_new_match()
		elif k == KEY_F1:
			title_screen.flash_keycap("GUIDE")
			_set_guide_visible(not show_rules)
		return

	if k == KEY_F1:
		match_hud.flash_utility_key("F1")
		_set_guide_visible(not show_rules)
		return

	if k == KEY_ESCAPE:
		if core.phase == "GAME_OVER":
			_enter_title_screen(true)
			return
		if show_rules:
			_set_guide_visible(false)
		else:
			match_hud.flash_utility_key("ESC")
			_set_paused(not is_paused)
		return

	if show_rules:
		if k == KEY_SPACE or k == KEY_ENTER:
			if guide_overlay.get_current_page() >= guide_overlay.get_page_count() - 1:
				_set_guide_visible(false)
			else:
				guide_overlay.flip_page(1)
		elif k == KEY_A or k == KEY_LEFT:
			guide_overlay.flip_page(-1)
		elif k == KEY_D or k == KEY_RIGHT:
			guide_overlay.flip_page(1)
		return

	if is_paused:
		if k == KEY_W or k == KEY_UP:
			pause_overlay.move_selection(-1)
		elif k == KEY_S or k == KEY_DOWN:
			pause_overlay.move_selection(1)
		elif k == KEY_ENTER or k == KEY_SPACE:
			pause_overlay.activate_selected()
		return

	if core.phase == "GAME_OVER":
		if k == KEY_SPACE or k == KEY_ENTER:
			_on_rematch_requested()
		return

	# Spectator Mode Controls: A/D cycle camera views, SPACE fast-forwards in Solo mode!
	if is_spectating:
		if k == KEY_A or k == KEY_LEFT:
			spectator_target_pid = world.cycle_spectator_view(-1, _get_alive_pids())
			sfx.play("tick")
			match_hud.set_spectator_mode(true, world.get_spectator_label())
		elif k == KEY_D or k == KEY_RIGHT:
			spectator_target_pid = world.cycle_spectator_view(1, _get_alive_pids())
			sfx.play("tick")
			match_hud.set_spectator_mode(true, world.get_spectator_label())
		elif k == KEY_SPACE and not is_online_match:
			sfx.play("tick")
			pending_human_pass_timer = 0.0
			ai_cooldown = 0.0
			ai_decision_stage = 0
			ai_pending_action = {}
			reveal_cooldown = 0.0
			post_shot_hold = 0.0
			world.hold_roulette_visuals = false
			core.fast_forward_to_game_over()
			_exit_spectator_mode()
			_sync_all()
		return

	if post_shot_hold > 0.0 or human_shot_stage > 0 or pending_human_pass_timer > 0.0:
		return

	if core.phase == "RENT_COLLECTION":
		if k == KEY_SPACE or k == KEY_E or k == KEY_ENTER:
			_do_advance_rent()
		return

	# Viral Social Emotes ([1]-[5])
	if k == KEY_1 or k == KEY_KP_1:
		_try_human_social_action("DRINK")
		return
	if k == KEY_2 or k == KEY_KP_2:
		_try_human_social_action("SMOKE")
		return
	if k == KEY_3 or k == KEY_KP_3:
		_try_human_social_action("SLAM_POINT")
		return
	if k == KEY_4 or k == KEY_KP_4:
		_try_human_social_action("LAUGH")
		return
	if k == KEY_5 or k == KEY_KP_5:
		_try_human_social_action("COIN_FLIP")
		return

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
		if k == KEY_A or k == KEY_LEFT:
			_adjust_price(-GameCore.PRICE_STEP)
		elif k == KEY_D or k == KEY_RIGHT:
			_adjust_price(GameCore.PRICE_STEP)
		elif k == KEY_E or k == KEY_SPACE or k == KEY_ENTER:
			_confirm_merchant_price()
		elif k == KEY_F:
			_do_human_cheat()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid:
		if k == KEY_E or k == KEY_ENTER:
			_do_human_buy()
		elif k == KEY_Q:
			_do_human_pass()
		elif k == KEY_F:
			_do_human_cheat()
		elif k == KEY_G:
			_do_human_swap_direct()
	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
		var cands := _get_snipe_candidates()
		if not cands.is_empty():
			if k == KEY_A or k == KEY_LEFT:
				snipe_target_idx = (snipe_target_idx - 1 + cands.size()) % cands.size()
				sfx.play("tick")
				var cand: Dictionary = cands[snipe_target_idx]
				world.snipe_highlight_id = _net_to_world_pid(str(cand["id"]))
				world.set_table_projection("借刀杀人", "锁定 %s" % str(cand["name"]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(cand["seat"])))
				match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
				match_hud.pulse_dial(-1)
				match_hud.flash_keycap("ADJUST")
			elif k == KEY_D or k == KEY_RIGHT:
				snipe_target_idx = (snipe_target_idx + 1) % cands.size()
				sfx.play("tick")
				var cand: Dictionary = cands[snipe_target_idx]
				world.snipe_highlight_id = _net_to_world_pid(str(cand["id"]))
				world.set_table_projection("借刀杀人", "锁定 %s" % str(cand["name"]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(cand["seat"])))
				match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
				match_hud.pulse_dial(1)
				match_hud.flash_keycap("ADJUST")
			elif k == KEY_E or k == KEY_SPACE or k == KEY_ENTER:
				_do_snipe_confirm()
	elif core.phase == "ROULETTE" and core.roulette_target_id == local_pid:
		if k == KEY_SPACE or k == KEY_E or k == KEY_ENTER:
			_begin_human_pull()

func _process(dt: float) -> void:
	# [V] Push-to-Talk hold handling (active in both Lobby and Match; skipped while typing!)
	var allow_ptt := (show_lobby or not world.is_title_mode) and not _is_editing_text()
	var ptt_now := allow_ptt and Input.is_key_pressed(KEY_V)
	if ptt_now != _ptt_held:
		_ptt_held = ptt_now
		voice.set_ptt_active(_ptt_held)

	# Keep live mic meter & HUD badge responsive
	if show_lobby:
		lobby_overlay.set_mic_level(voice.get_local_rms(), voice.is_speaking())
	elif not world.is_title_mode and match_hud.visible:
		match_hud.set_mic_status(voice.get_mic_mode(), voice.is_muted(), voice.is_speaking(), voice.get_local_rms())

	var in_self_roulette := (not world.is_title_mode) and ((core.phase == "ROULETTE" and core.roulette_target_id == local_pid) or human_shot_stage > 0)
	tension_vignette.step_effect(dt, in_self_roulette)

	# Audible heartbeat during human Roulette waiting beat
	if in_self_roulette and human_shot_stage == 0 and not is_paused and not show_rules:
		heartbeat_timer -= dt
		if heartbeat_timer <= 0.0:
			heartbeat_timer = 0.85
			sfx.play("heartbeat", -2.0)
	else:
		heartbeat_timer = 0.25

	var tab_now := (not _is_editing_text()) and Input.is_key_pressed(KEY_TAB)
	if tab_now != _tab_held:
		_tab_held = tab_now
		if match_hud.visible:
			if _tab_held:
				match_hud.update_ledger(core)
			match_hud.set_tab_held(_tab_held)

	if world.is_title_mode:
		if not show_lobby and not show_rules and title_screen.visible:
			title_screen.update_lineup_anchors(world.get_lineup_screen_anchors())
		return

	if show_lobby or is_paused or show_rules:
		return

	# Stream local camera head-look (~15 Hz throttled in NetManager) when online
	if is_online_match and not is_spectating:
		net.send_look(world.look_yaw, world.look_pitch)

	# Tick all 5 emote cooldowns & brass sweep bar
	if human_social_cooldown > 0.0:
		human_social_cooldown = maxf(0.0, human_social_cooldown - dt)
		if match_hud.visible:
			match_hud.set_social_cooldown_progress(human_social_cooldown / HUMAN_SOCIAL_COOLDOWN_SEC)
	var any_emote_expired := false
	for ek in emote_cooldowns.keys():
		var cur := float(emote_cooldowns[ek])
		if cur > 0.0:
			var nxt := maxf(0.0, cur - dt)
			emote_cooldowns[ek] = nxt
			if nxt <= 0.0:
				any_emote_expired = true
	var human_cd_now := _is_human_social_on_cooldown()
	if human_cd_now != _human_social_was_cd or any_emote_expired:
		_human_social_was_cd = human_cd_now
		if match_hud.visible:
			match_hud.sync_human_chips_only(core, human_cd_now, emote_cooldowns)
			if not human_cd_now:
				match_hud.set_social_cooldown_progress(0.0)

	# Online Turn Timer tick (Host authoritative AFK auto-action + smooth client display)
	if is_online_match and online_turn_total > 0.0 and online_turn_timer > 0.0:
		online_turn_timer = maxf(0.0, online_turn_timer - dt)
		if match_hud.visible:
			match_hud.set_turn_timer(online_turn_timer, online_turn_total)
		if net.is_room_host():
			_timer_sync_accum += dt
			if online_turn_timer <= 0.0:
				var res := core.auto_act_timeout()
				if bool(res.get("handled", false)):
					_last_turn_key = ""
					net.broadcast_state_snapshot(_make_turn_timer_dict())
					_sync_all()
			elif _timer_sync_accum >= 1.5:
				_timer_sync_accum = 0.0
				net.broadcast_state_snapshot(_make_turn_timer_dict())

	# Human First-Person Trigger Pull Choreography (runs on both Solo & Online before firing!)
	if human_shot_stage > 0:
		human_shot_timer -= dt
		if human_shot_timer <= 0.0:
			if human_shot_stage == 1:
				human_shot_stage = 2
				human_shot_timer = 0.62
				world.set_fp_roulette_stage("temple")
				sfx.play("slide", -4.0)
				tension_vignette.trigger_spike(0.45)
				match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, _is_human_social_on_cooldown(), emote_cooldowns)
			elif human_shot_stage == 2:
				human_shot_stage = 3
				human_shot_timer = 0.28
				sfx.play("heartbeat", 0.0)
				match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, _is_human_social_on_cooldown(), emote_cooldowns)
			else:
				human_shot_stage = 0
				_finish_human_pull()
		return

	# Hold revolver & recoil/collapse animation before releasing to next round (runs on both Host & Client!)
	if post_shot_hold > 0.0:
		post_shot_hold -= dt
		if post_shot_hold <= 0.0:
			world.hold_roulette_visuals = false
			world.sync_from_core(_get_world_core(), draft_use_swap)
			match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
			_sync_phase_overlays()
			_sync_hud_visibility()
			_update_mouse_capture()
			_schedule_next_step()
		return

	# Online Clients wait for Host snapshots; do not run AI/reveal timers locally
	if is_online_match and not net.is_room_host():
		return

	# Lively autonomous AI drinking & smoking during normal table turns
	if human_shot_stage == 0 and post_shot_hold <= 0.0 and (core.phase == "MERCHANT_PEEK_AND_PRICE" or core.phase == "BUYER_DECISION"):
		ai_social_timer -= dt
		if ai_social_timer <= 0.0:
			ai_social_timer = randf_range(7.0, 13.0)
			_try_autonomous_ai_social_action()

	# Delayed handoff when solo human passes as the LAST buyer
	if pending_human_pass_timer > 0.0:
		pending_human_pass_timer -= dt
		if pending_human_pass_timer <= 0.0:
			match_hud.clear_handoff_prompt()
			if core.act_pass_box(local_pid):
				if core.phase == "BOX_REVEAL":
					_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
				_sync_all()
		return

	# Auto-advance Rent Collection smoothly while spectating remaining AI players
	if is_spectating and core.phase == "RENT_COLLECTION" and spectator_rent_timer > 0.0:
		spectator_rent_timer -= dt
		if spectator_rent_timer <= 0.0:
			_do_advance_rent()
		return

	if reveal_cooldown > 0.0:
		reveal_cooldown -= dt
		if reveal_cooldown <= 0.0 and core.phase == "BOX_REVEAL":
			core.act_continue_reveal()
			if core.phase == "ROULETTE":
				sfx.play("spin")
				world.trigger_spin()
				if core.roulette_target_id == local_pid:
					match_hud.pulse_cylinder_spin()
			elif core.phase == "SNIPE_TARGET":
				sfx.play("tension_drone", -2.0)
				if core.snipe_shooter_id == local_pid:
					cinema_banner.show_impact("借刀锁定！", "选择一名对手立刻开枪", CrooksTheme.BLOOD_DANGER, 1.4)
			if is_online_match:
				net.broadcast_state_snapshot(_make_turn_timer_dict())
			_sync_all()
		return

	if ai_cooldown > 0.0:
		ai_cooldown -= dt
		if ai_cooldown <= 0.0:
			_execute_ai_step()

func _execute_ai_step() -> void:
	var act: Dictionary = ai_pending_action if (ai_decision_stage == 1 and not ai_pending_action.is_empty()) else core.decide_ai_action()
	if act.is_empty():
		ai_decision_stage = 0
		ai_pending_action = {}
		return

	if act["type"] == "PULL_TRIGGER":
		var shooter_id: String = act["player_id"]
		if roulette_stage == 0:
			roulette_stage = 1
			sfx.play("spin")
			sfx.play("cock")
			world.trigger_spin()
			world.set_ai_roulette_stage(_net_to_world_pid(shooter_id), "aim_temple")
			world.trigger_cock(true)
			ai_cooldown = 1.15
			return
		world.hold_roulette_visuals = true
		var res := core.act_pull_trigger(shooter_id)
		if not res.is_empty():
			var live := bool(res["live"])
			if live:
				sfx.play("bang")
				world.trigger_ai_shot(_net_to_world_pid(shooter_id), true)
				world.trigger_nearby_flinch(_net_to_world_pid(shooter_id))
				tension_vignette.trigger_flash(Color(1.0, 0.36, 0.22), 0.30)
				tension_vignette.trigger_spike(0.38)
				post_shot_hold = 2.2
			else:
				sfx.play("click")
				sfx.play("relief", -4.0)
				world.trigger_ai_shot(_net_to_world_pid(shooter_id), false)
				post_shot_hold = 1.65
		if is_online_match:
			net.broadcast_state_snapshot(_make_turn_timer_dict())
		_sync_all()
		return

	# Beat 2 of AI Buyer Decision: explicitly announce BUY / PASS / PEEK / SWAP for ~0.75s BEFORE executing!
	if core.phase == "BUYER_DECISION" and ai_decision_stage == 0:
		ai_pending_action = act
		ai_decision_stage = 1
		var pid: String = str(act["player_id"])
		var bname: String = str(core.get_player(pid).get("name", ""))
		match act["type"]:
			"BUY_BOX":
				match_hud.set_handoff_prompt("%s 决定买下！" % bname, CrooksTheme.FELT_SAFE)
				world.set_mood(_net_to_world_pid(pid), "buy", 1.0)
				sfx.play("tick")
				ai_cooldown = 0.75
				return
			"PASS_BOX":
				if core.buyer_queue.size() > 1:
					var next_p := maxi(GameCore.MIN_PASSED_PRICE, core.asking_price - GameCore.PASS_DISCOUNT)
					match_hud.set_handoff_prompt("%s 跳过 · 降价至 %s" % [bname, CrooksTheme.format_dollars(next_p)], CrooksTheme.BRASS_GOLD)
				else:
					var mname: String = str(core.get_player(core.merchant_id).get("name", "掌柜"))
					match_hud.set_handoff_prompt("%s 跳过 · 全员流拍，退回掌柜 %s！" % [bname, mname], CrooksTheme.BLOOD_DANGER)
				world.set_mood(_net_to_world_pid(pid), "pass", 1.1)
				sfx.play("tick", -4.0)
				ai_cooldown = 0.75
				return
			"USE_PEEK":
				match_hud.set_handoff_prompt("%s 发动偷窥镜！" % bname, CrooksTheme.BRASS_HOT)
				world.set_mood(_net_to_world_pid(pid), "peek", 1.0)
				ai_cooldown = 0.65
				return
			"USE_SWAP":
				match_hud.set_handoff_prompt("%s 悄悄动了手脚…" % bname, CrooksTheme.BLOOD_DANGER)
				world.set_mood(_net_to_world_pid(pid), "peek", 1.0)
				ai_cooldown = 0.65
				return

	ai_decision_stage = 0
	ai_pending_action = {}
	match_hud.clear_handoff_prompt()

	match act["type"]:
		"SET_PRICE":
			core.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
			sfx.play("slam")
			sfx.play("box_slide")
			if bool(act["use_swap"]):
				sfx.play("card_flick", -3.0)
			world.trigger_slam()
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "slam", 1.0)
		"USE_PEEK":
			core.act_use_peek(act["player_id"])
			sfx.play("card_flick", -3.0)
			sfx.play("peek", -3.0)
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "peek", 1.2)
		"USE_SWAP":
			core.act_use_swap(act["player_id"])
			sfx.play("card_flick", -3.0)
			sfx.play("swap", -3.0)
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "peek", 1.2)
			if core.phase == "BOX_REVEAL":
				_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
		"BUY_BOX":
			core.act_buy_box(act["player_id"])
			var it: String = core.last_resolution.get("item", "GOLD")
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "buy", 1.1)
			_play_item_reveal_sfx(it)
		"PASS_BOX":
			core.act_pass_box(act["player_id"])
			sfx.play("box_slide")
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "pass", 1.45)
			if core.phase == "BOX_REVEAL":
				_play_item_reveal_sfx(core.last_resolution.get("item", "GOLD"))
		"CHOOSE_SNIPE":
			core.act_choose_snipe(act["player_id"], act["target_id"])
			sfx.play("snipe")
			sfx.play("spin")
			world.trigger_spin()
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "point", 2.4)
			world.set_mood(_net_to_world_pid(str(act["target_id"])), "shock", 2.4)
			if str(act["target_id"]) == local_pid:
				match_hud.pulse_cylinder_spin()
	if is_online_match:
		net.broadcast_state_snapshot(_make_turn_timer_dict())
	_sync_all()

func _is_human_social_on_cooldown() -> bool:
	return human_social_cooldown > 0.0 or world.is_social_action_busy("p0")

func _sync_player_chips_visual(pid: String) -> void:
	var p := core.get_player(pid)
	if p.is_empty():
		return
	var wpid := _net_to_world_pid(pid)
	if world.chip_stacks.has(wpid):
		world.chip_stacks[wpid].set_amount(int(p["chips"]))
	if world.nameplates_3d.has(wpid):
		var tag: Label3D = world.nameplates_3d[wpid]
		if bool(p["alive"]):
			var odds := GameCore.get_odds_text(p)
			var prefix := "◆ " if pid == core.merchant_id else ""
			tag.text = "%s%s   $%d   %s" % [prefix, p["name"], int(p["chips"]), odds]

func _try_human_social_action(kind: String) -> void:
	if world.is_title_mode:
		if not show_lobby and not show_rules and title_screen.visible:
			title_screen.update_lineup_anchors(world.get_lineup_screen_anchors())
		return

	if show_lobby or is_paused or show_rules:
		return
	if human_shot_stage > 0 or post_shot_hold > 0.0:
		return
	if core.phase == "ROULETTE" or core.phase == "GAME_OVER" or core.phase == "RENT_COLLECTION" or core.phase == "TITLE":
		return
	if float(emote_cooldowns.get(kind, 0.0)) > 0.0:
		return
	var human := core.get_player(local_pid)
	if human.is_empty() or not bool(human["alive"]):
		return

	var is_paid := (kind == "DRINK" or kind == "SMOKE")
	if is_paid and _is_human_social_on_cooldown():
		return

	var emote_id := kind.to_lower()  # "drink", "smoke", "slam_point", "laugh", "coin_flip"
	var yaw := world.look_yaw if (kind == "SLAM_POINT" or kind == "SMOKE") else 0.0

	if is_paid:
		var cost := GameCore.DRINK_COST if kind == "DRINK" else GameCore.SMOKE_COST
		if int(human.get("chips", 0)) < cost:
			return
		if is_online_match:
			net.submit_player_action(emote_id, {"target_yaw": yaw})
		else:
			var ok := core.act_drink(local_pid) if kind == "DRINK" else core.act_smoke(local_pid)
			if not ok:
				return
		human_social_cooldown = HUMAN_SOCIAL_COOLDOWN_SEC
		_human_social_was_cd = true
		emote_cooldowns[kind] = float(EMOTE_COOLDOWNS[kind])
		_play_emote_sfx(emote_id)
		world.play_social_emote("p0", emote_id, yaw)
		match_hud.flash_keycap(kind)
		_sync_player_chips_visual(local_pid)
		if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid and not core.can_afford(local_pid):
			match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, true, emote_cooldowns)
		else:
			match_hud.sync_human_chips_only(core, true, emote_cooldowns)
		match_hud.set_social_cooldown_progress(1.0)
	else:
		# Free viral emotes ([3] slam_point, [4] laugh, [5] coin_flip)
		emote_cooldowns[kind] = float(EMOTE_COOLDOWNS[kind])
		_play_emote_sfx(emote_id)
		world.play_social_emote("p0", emote_id, yaw)
		match_hud.flash_keycap(kind)
		match_hud.sync_human_chips_only(core, _is_human_social_on_cooldown(), emote_cooldowns)
		if is_online_match:
			net.send_emote(emote_id, yaw)

func _try_autonomous_ai_social_action() -> void:
	var candidates: Array = []
	for p in core.get_alive_players():
		if bool(p["is_human"]):
			continue
		var pid: String = str(p["id"])
		if int(p["chips"]) < AI_SOCIAL_MIN_CHIPS:
			continue
		if world.is_social_action_busy(_net_to_world_pid(pid)):
			continue
		candidates.append(pid)
	if candidates.is_empty():
		return

	var chosen_pid: String = str(candidates[randi() % candidates.size()])
	var wpid := _net_to_world_pid(chosen_pid)
	var roll := randf()
	if roll < 0.36:
		if core.act_drink(chosen_pid):
			_play_emote_sfx("drink", -7.0)
			_sync_player_chips_visual(chosen_pid)
			match_hud.update_ledger(core)
			world.play_social_emote(wpid, "drink", 0.0)
			if is_online_match:
				net.broadcast_state_snapshot(_make_turn_timer_dict())
	elif roll < 0.72:
		if core.act_smoke(chosen_pid):
			_play_emote_sfx("smoke", -7.0)
			_sync_player_chips_visual(chosen_pid)
			match_hud.update_ledger(core)
			world.play_social_emote(wpid, "smoke", 0.0)
			if is_online_match:
				net.broadcast_state_snapshot(_make_turn_timer_dict())
	elif roll < 0.88:
		_play_emote_sfx("coin_flip", -8.0)
		world.play_social_emote(wpid, "coin_flip", 0.0)
	else:
		_play_emote_sfx("laugh", -8.0)
		world.play_social_emote(wpid, "laugh", 0.0)
