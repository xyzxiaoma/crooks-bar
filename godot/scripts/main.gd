extends Node

## Main game-state & orchestration controller for Crook's Bar (Godot 4.3+).
## - Layer 10: TensionVignette (1.2 Hz roulette heartbeat + gunshot flash)
## - Layer 20: MatchHud + CinemaBanner
## - Layer 30: ScreenRouter-managed exclusive full-screen views
##   (LoginScreen, TitleScreen [HOME], LobbyHubScreen, RoomStageScreen, RentOverlay, GameOverOverlay)
## - Layer 40: LanFallbackDialog + PauseOverlay + GuideOverlay + SettingsOverlay + ConfirmDialog
## - Layer 50: ToastStack (non-blocking top-right notifications)
## - Standalone Account & Room Directory Backend (`BackendClient` + `SessionStore`)
## - Seamless Single-Player + Relay Online / LAN Fallback Multiplayer (`NetManager`)
## - Live Spatial 3D Microphone Voice Chat (`VoiceChat` [V] PTT / [M] Mute) + Jaw Lip-Sync + Remote Head-Look
## - Viral Social Emotes (`[1]`–`[5]`: Drink, Ecstatic Cigar Smoke, Table Slam Point, Laugh, Coin Flip)

const PHASE_IDS := {
	"TITLE": 0,
	"MERCHANT_PEEK_AND_PRICE": 1,
	"BUYER_DECISION": 2,
	"BOX_REVEAL": 3,
	"SNIPE_TARGET": 4,
	"ROULETTE": 5,
	"RENT_COLLECTION": 6,
	"GAME_OVER": 7,
}

var core := GameCore.new()
var _client_world_core := GameCore.new()
var world := TavernWorld.new()
var sfx := SfxSynth.new()
var net := NetManager.new()
var voice := VoiceChat.new()
var backend := BackendClient.new()
var updater := AutoUpdater.new()
var router := ScreenRouter.new()

var fx_layer := CanvasLayer.new()
var hud_layer := CanvasLayer.new()
var screen_layer := CanvasLayer.new()
var modal_layer := CanvasLayer.new()
var toast_layer := CanvasLayer.new()

var tension_vignette := TensionVignette.new()
var match_hud := MatchHud.new()
var cinema_banner := CinemaBanner.new()
var login_screen := LoginScreen.new()
var title_screen := TitleScreen.new()
var lobby_hub_screen := LobbyHubScreen.new()
var room_stage_screen := RoomStageScreen.new()
var rent_overlay := RentOverlay.new()
var gameover_overlay := GameOverOverlay.new()
var lan_fallback_dialog := LanFallbackDialog.new()
var pause_overlay := PauseOverlay.new()
var guide_overlay := GuideOverlay.new()
var settings_overlay := SettingsOverlay.new()
var confirm_dialog := ConfirmDialog.new()
var update_dialog := UpdateDialog.new()
var toast_stack := ToastStack.new()

var user_cfg: Dictionary = {}
var session_cfg: Dictionary = {}
var _server_online := false
var _last_lobby_filters: Dictionary = {"status": "all", "preset": "all", "q": ""}
var _pending_lan_join := false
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
var _seat_transition_busy := false
var _pending_confirm_payload: Dictionary = {}
var _pending_deal_event: Dictionary = {}
var _pending_ai_cues: Array[Dictionary] = []
var _last_synced_phase := ""
var _last_roulette_spin_key := ""
var _last_broadcast_snipe_target := ""
var _reveal_sfx_tw: Tween = null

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
var ai_price_pause_pending := false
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
var ai_social_timer := 7.5
var _ai_roulette_hb_timer := 0.0
var _reactive_emote_timer := 0.0
var _reactive_emote_pid := ""
var _reactive_emote_id := ""

# Spectator mode state (when local player is eliminated while >= 2 players remain)
var is_spectating := false
var spectator_target_pid := ""
var spectator_rent_timer := 0.0

var is_paused := false
var show_rules := false
var show_settings := false
var _settings_return_to_pause := false
var _tab_held := false
var _ptt_held := false
var _last_phase := ""

func _ready() -> void:
	AutoUpdater.load_pending_patch()
	if DisplayServer.get_name().to_lower() != "headless" and ResourceLoader.exists("res://assets/branding/app-icon.png"):
		var app_icon_tex := load("res://assets/branding/app-icon.png") as Texture2D
		if app_icon_tex != null:
			var app_icon_img := app_icon_tex.get_image()
			if app_icon_img != null and not app_icon_img.is_empty():
				DisplayServer.set_icon(app_icon_img)
	user_cfg = UserSettings.load_settings()
	L10n.ensure_init()
	L10n.on_change(Callable(self, "_on_locale_changed"))
	session_cfg = SessionStore.load_session()
	var pref_cid: String = str(session_cfg.get("preferred_char_id", SessionStore.DEFAULT_CHAR_ID))
	var pref_idx: int = GameCore.CHARACTER_ORDER.find(pref_cid)
	if pref_idx >= 0:
		selected_char_idx = pref_idx

	add_child(world)
	add_child(sfx)
	add_child(net)
	add_child(voice)
	add_child(backend)
	add_child(updater)
	add_child(router)
	voice.bind_network(net)
	_setup_ui_layers()
	_connect_world_signals()
	_connect_ui_signals()
	_connect_net_and_voice_signals()
	_apply_user_settings(user_cfg, false)

	var saved_url: String = str(session_cfg.get("server_url", SessionStore.DEFAULT_SERVER_URL))
	var saved_token: String = str(session_cfg.get("access_token", ""))
	var saved_remember: bool = bool(session_cfg.get("remember_me", true))
	var saved_user: Dictionary = {
		"id": str(session_cfg.get("user_id", "")),
		"username": str(session_cfg.get("username", "")),
		"nickname": str(session_cfg.get("nickname", "")),
		"tag": str(session_cfg.get("tag", "")),
		"preferred_char_id": GameCore.CHARACTER_ORDER[selected_char_idx],
	}
	backend.configure(saved_url, saved_token if saved_remember else "", saved_user if saved_remember else {})
	login_screen.prefill(str(session_cfg.get("username", "")), backend.server_url, saved_remember)
	login_screen.set_server_status(false, L10n.pick("连接中…", "Connecting…"))

	match_hud.visible = false
	world.set_stage_preset(TavernWorld.StagePreset.AMBIENT, [], true)
	router.go_to(ScreenRouter.Screen.LOGIN, false)
	_boot_session_and_health()

func _setup_ui_layers() -> void:
	fx_layer.layer = 10
	hud_layer.layer = 20
	screen_layer.layer = 30
	modal_layer.layer = 40
	toast_layer.layer = 50

	add_child(fx_layer)
	add_child(hud_layer)
	add_child(screen_layer)
	add_child(modal_layer)
	add_child(toast_layer)

	fx_layer.add_child(tension_vignette)

	hud_layer.add_child(match_hud)
	hud_layer.add_child(cinema_banner)

	screen_layer.add_child(login_screen)
	screen_layer.add_child(title_screen)
	screen_layer.add_child(lobby_hub_screen)
	screen_layer.add_child(room_stage_screen)
	screen_layer.add_child(rent_overlay)
	screen_layer.add_child(gameover_overlay)

	router.register_screen(ScreenRouter.Screen.LOGIN, login_screen)
	router.register_screen(ScreenRouter.Screen.HOME, title_screen)
	router.register_screen(ScreenRouter.Screen.LOBBY_HUB, lobby_hub_screen)
	router.register_screen(ScreenRouter.Screen.ROOM_STAGE, room_stage_screen)
	router.register_screen(ScreenRouter.Screen.RENT_SHOWDOWN, rent_overlay)
	router.register_screen(ScreenRouter.Screen.GAME_OVER, gameover_overlay)
	router.screen_changed.connect(_on_router_screen_changed)

	modal_layer.add_child(lan_fallback_dialog)
	modal_layer.add_child(pause_overlay)
	modal_layer.add_child(guide_overlay)
	modal_layer.add_child(settings_overlay)
	modal_layer.add_child(confirm_dialog)
	modal_layer.add_child(update_dialog)

	toast_layer.add_child(toast_stack)

func _connect_ui_signals() -> void:
	# Login Screen
	login_screen.login_submitted.connect(_on_login_submitted)
	login_screen.register_submitted.connect(_on_register_submitted)
	login_screen.server_health_retry_requested.connect(_on_server_health_retry)
	login_screen.settings_requested.connect(_open_settings_overlay)
	login_screen.quit_requested.connect(func() -> void: get_tree().quit())
	login_screen.ui_sfx.connect(_on_ui_sfx)

	# Home / Title Screen
	title_screen.play_requested.connect(_start_new_match)
	title_screen.multiplayer_requested.connect(_enter_lobby_hub)
	title_screen.guide_requested.connect(func() -> void: _set_guide_visible(not show_rules))
	title_screen.settings_requested.connect(_open_settings_overlay)
	title_screen.logout_requested.connect(_request_logout_confirm)
	title_screen.update_requested.connect(_open_update_dialog)
	title_screen.quit_requested.connect(func() -> void: get_tree().quit())
	title_screen.character_selected.connect(_on_home_character_selected)
	title_screen.ui_sfx.connect(_on_ui_sfx)

	# Online Lobby Hub Screen
	lobby_hub_screen.back_requested.connect(func() -> void:
		sfx.play_varied("ui_back", -2.5, 0.04)
		router.go_to(ScreenRouter.Screen.HOME, true)
	)
	lobby_hub_screen.refresh_rooms_requested.connect(_fetch_lobby_rooms)
	lobby_hub_screen.create_room_requested.connect(_on_hub_create_room)
	lobby_hub_screen.join_by_code_requested.connect(_on_hub_join_by_code)
	lobby_hub_screen.lan_fallback_requested.connect(_open_lan_fallback_dialog)
	lobby_hub_screen.logout_requested.connect(_request_logout_confirm)
	lobby_hub_screen.ui_sfx.connect(_on_ui_sfx)

	# Layer-40 LAN Fallback Dialog
	lan_fallback_dialog.host_lan_requested.connect(_on_lan_host_room)
	lan_fallback_dialog.join_lan_requested.connect(_on_lan_join_room)
	lan_fallback_dialog.cancel_connect_requested.connect(func() -> void:
		_pending_lan_join = false
		net.cancel_connect()
	)
	lan_fallback_dialog.closed.connect(func() -> void:
		_pending_lan_join = false
		_update_mouse_capture()
	)
	lan_fallback_dialog.ui_sfx.connect(_on_ui_sfx)

	# 3D Room Waiting Stage Screen
	room_stage_screen.leave_room_requested.connect(_on_room_stage_leave_requested)
	room_stage_screen.character_change_requested.connect(_on_room_stage_char_changed)
	room_stage_screen.toggle_ready_requested.connect(func() -> void:
		sfx.play_varied("ready_stamp", -2.0, 0.04)
		var cid: String = GameCore.CHARACTER_ORDER[clampi(selected_char_idx, 0, GameCore.CHARACTER_ORDER.size() - 1)]
		sfx.play_char_bark(cid, "ready", -4.5)
		net.request_toggle_ready()
	)
	room_stage_screen.start_countdown_requested.connect(func() -> void:
		sfx.play("ui_confirm", -1.5)
		net.bind_host_core(core)
		net.request_start_countdown()
	)
	room_stage_screen.cancel_countdown_requested.connect(func() -> void:
		sfx.play("ui_back", -2.0)
		net.cancel_start_countdown(L10n.pick("房主已取消开局倒计时", "Host canceled the countdown"))
	)
	room_stage_screen.rule_preset_selected.connect(func(preset_id: String) -> void:
		sfx.play_varied("ui_confirm", -3.0, 0.04)
		net.apply_rule_preset(preset_id)
		toast_stack.push_toast(L10n.pick("已切换房间规则预设", "Room rule preset updated"), "info", 2.2)
	)
	room_stage_screen.room_rules_updated.connect(func(rules: Dictionary) -> void:
		net.set_room_rules(rules)
	)
	room_stage_screen.kick_peer_requested.connect(_request_kick_peer_confirm)
	room_stage_screen.peer_mute_toggled.connect(_on_peer_mute_toggled)
	room_stage_screen.copy_code_requested.connect(_on_copy_room_code_toast)
	room_stage_screen.streamer_mode_toggled.connect(_on_streamer_mode_toggled)
	room_stage_screen.mic_mode_changed.connect(func(mode: String) -> void:
		voice.set_mic_mode(mode)
		user_cfg["voice_mode"] = "vad" if (mode == "open" or mode == "vad") else "ptt"
		UserSettings.set_value("voice_mode", user_cfg["voice_mode"])
		_sync_mic_ui_state()
	)
	room_stage_screen.mic_mute_toggled.connect(func(muted: bool) -> void:
		voice.set_muted(muted)
		_sync_mic_ui_state()
		toast_stack.push_toast(L10n.pick("麦克风已关闭", "Mic muted") if muted else L10n.pick("麦克风已开启", "Mic unmuted"), "warn" if muted else "safe", 1.8)
	)
	room_stage_screen.ui_sfx.connect(_on_ui_sfx)

	pause_overlay.resume_requested.connect(func() -> void: _set_paused(false))
	pause_overlay.guide_requested.connect(func() -> void: _set_guide_visible(true))
	pause_overlay.settings_requested.connect(_open_settings_overlay)
	pause_overlay.toggle_mute_requested.connect(func() -> void:
		sfx.muted = not sfx.muted
		user_cfg["sfx_enabled"] = not sfx.muted
		UserSettings.set_value("sfx_enabled", user_cfg["sfx_enabled"])
		pause_overlay.set_muted(sfx.muted)
	)
	pause_overlay.return_title_requested.connect(_request_leave_from_pause)
	pause_overlay.peer_mute_toggled.connect(_on_peer_mute_toggled)
	pause_overlay.peer_kick_requested.connect(_request_kick_peer_confirm)
	pause_overlay.copy_address_requested.connect(_on_copy_room_code_toast)
	pause_overlay.streamer_mode_toggled.connect(_on_streamer_mode_toggled)
	pause_overlay.ui_sfx.connect(_on_ui_sfx)

	guide_overlay.close_requested.connect(func() -> void:
		sfx.play_varied("ui_back", -3.0, 0.04)
		_set_guide_visible(false)
	)
	guide_overlay.ui_sfx.connect(_on_ui_sfx)

	settings_overlay.settings_changed.connect(func(cfg: Dictionary) -> void: _apply_user_settings(cfg, true))
	settings_overlay.closed.connect(_on_settings_closed)
	settings_overlay.ui_sfx.connect(_on_ui_sfx)

	confirm_dialog.confirmed.connect(_on_confirm_dialog_confirmed)
	confirm_dialog.cancelled.connect(_on_confirm_dialog_cancelled)
	confirm_dialog.ui_sfx.connect(_on_ui_sfx)

	update_dialog.check_again_requested.connect(_trigger_manual_update_check)
	update_dialog.start_patch_requested.connect(func() -> void: updater.start_patch_download())
	update_dialog.cancel_download_requested.connect(func() -> void: updater.cancel_download())
	update_dialog.open_download_requested.connect(func() -> void:
		if not updater.open_full_download():
			toast_stack.push_toast(L10n.pick("无法打开浏览器下载链接", "Could not open download link in browser"), "warn", 2.8)
	)
	update_dialog.restart_requested.connect(func() -> void: updater.restart_to_apply_update())
	update_dialog.closed.connect(func() -> void: _update_mouse_capture())
	update_dialog.ui_sfx.connect(_on_ui_sfx)

	updater.check_finished.connect(_on_update_check_finished)
	updater.download_started.connect(func(ver: String, total: int) -> void:
		update_dialog.set_downloading(ver, total)
	)
	updater.download_progress.connect(func(dl: int, total: int, ratio: float) -> void:
		update_dialog.set_download_progress(dl, total, ratio)
	)
	updater.download_finished.connect(func(ok: bool, msg: String) -> void:
		update_dialog.set_download_finished(ok, msg)
		toast_stack.push_toast(msg, "safe" if ok else "warn", 3.5)
	)

	rent_overlay.advance_requested.connect(_do_advance_rent)

	gameover_overlay.rematch_requested.connect(_on_rematch_requested)
	gameover_overlay.return_to_lobby_requested.connect(_on_return_to_lobby_requested)
	gameover_overlay.return_title_requested.connect(_request_return_title_from_gameover)

	match_hud.action_requested.connect(_on_hud_action_requested)

func _connect_world_signals() -> void:
	world.deal_card_launched.connect(func(card_idx: int) -> void:
		sfx.play("card_whoosh", -2.0, 1.0 + float(card_idx) * 0.05)
	)
	world.deal_card_landed.connect(func(card_idx: int) -> void:
		sfx.play("card_deal", -1.0, 1.0 + float(card_idx) * 0.04)
	)
	world.lineup_prop_sfx.connect(func(_cid: String, sfx_key: String) -> void:
		if _is_in_home() and not _is_any_modal_open():
			sfx.play_varied(sfx_key, -10.5, 0.03)
	)
	# Keep Home idle animations quiet & classy (prop Foley only); animal calls play on active character pick!

func _connect_net_and_voice_signals() -> void:
	net.lobby_updated.connect(_on_net_lobby_updated)
	net.room_state_changed.connect(_on_net_room_state_changed)
	net.connection_state_changed.connect(_on_net_connection_state_changed)
	net.countdown_changed.connect(_on_net_countdown_changed)
	net.room_notice.connect(func(level: String, text: String) -> void:
		toast_stack.push_toast(text, level, 3.2)
	)
	net.returned_to_lobby.connect(_on_net_returned_to_lobby)
	net.match_started.connect(_on_net_match_started)
	net.state_snapshot_received.connect(_on_net_state_snapshot)
	net.turn_timer_updated.connect(_on_net_turn_timer_updated)
	net.ai_cue_received.connect(_on_net_ai_cue_received)
	net.remote_emote_received.connect(_on_net_remote_emote)
	net.remote_look_received.connect(_on_net_remote_look)
	net.action_rejected.connect(func(reason: String) -> void:
		if not reason.is_empty():
			toast_stack.push_toast(reason, "warn", 2.8)
	)

	voice.speaker_rms_changed.connect(func(pid: String, rms: float) -> void:
		var wpid := _net_to_world_pid(pid)
		world.set_player_voice_level(wpid, rms)
		match_hud.set_speaker_voice_level(pid, rms)
		if _is_in_room_stage():
			var seat_i := _pid_str_to_int(pid)
			if seat_i >= 0:
				room_stage_screen.set_voice_rms(seat_i, rms)
				world.set_lobby_speaker_rms(seat_i, rms)
	)
	voice.local_rms_changed.connect(func(rms: float) -> void:
		if show_settings and settings_overlay.is_open():
			settings_overlay.set_mic_rms(rms)
	)

# --- ScreenRouter Helpers & Boot Auth Flow ---

func _is_in_login() -> bool:
	return router.current_screen == ScreenRouter.Screen.LOGIN

func _is_in_home() -> bool:
	return router.current_screen == ScreenRouter.Screen.HOME

func _is_in_lobby_hub() -> bool:
	return router.current_screen == ScreenRouter.Screen.LOBBY_HUB

func _is_in_room_stage() -> bool:
	return router.current_screen == ScreenRouter.Screen.ROOM_STAGE

func _is_in_pre_match_screen() -> bool:
	return (
		router.current_screen == ScreenRouter.Screen.LOGIN
		or router.current_screen == ScreenRouter.Screen.HOME
		or router.current_screen == ScreenRouter.Screen.LOBBY_HUB
		or router.current_screen == ScreenRouter.Screen.ROOM_STAGE
	)

func _on_ui_sfx(key: String) -> void:
	match key:
		"click":
			sfx.play_varied("ui_click", -2.5, 0.045)
		"hover":
			sfx.play_varied("ui_hover", -5.5, 0.04)
		"confirm":
			sfx.play_varied("ui_confirm", -2.0, 0.03)
		"back":
			sfx.play_varied("ui_back", -2.5, 0.04)
		"error":
			sfx.play("ui_error", -2.0)
		"slide":
			sfx.play_varied("slide", -3.0, 0.05)
		_:
			sfx.play_varied(key, -2.0, 0.04)

func _sync_ambient_audio() -> void:
	if _is_in_pre_match_screen():
		sfx.set_ambient_mode("menu")
		return
	match core.phase:
		"ROULETTE", "SNIPE_TARGET":
			sfx.set_ambient_mode("tension")
		"RENT_COLLECTION":
			sfx.set_ambient_mode("rent")
		"GAME_OVER":
			sfx.set_ambient_mode("gameover")
		_:
			sfx.set_ambient_mode("match")

func _on_router_screen_changed(prev_screen: int, next_screen: int) -> void:
	var instant_cam: bool = (prev_screen < 0)
	match next_screen:
		ScreenRouter.Screen.LOGIN:
			voice.set_lobby_mic_test(false)
			world.set_stage_preset(TavernWorld.StagePreset.AMBIENT, [], instant_cam)
			sfx.set_ambient_mode("menu")
		ScreenRouter.Screen.HOME:
			voice.set_lobby_mic_test(false)
			var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
			world.set_title_selected_character(cid, false)
			world.set_stage_preset(TavernWorld.StagePreset.HOME_HERO, [], instant_cam)
			title_screen.set_selected_character(selected_char_idx, false)
			core.phase = "TITLE"
			sfx.set_ambient_mode("menu")
		ScreenRouter.Screen.LOBBY_HUB:
			voice.set_lobby_mic_test(false)
			world.set_stage_preset(TavernWorld.StagePreset.TABLE_WIDE, [], false)
			core.phase = "TITLE"
			sfx.set_ambient_mode("menu")
		ScreenRouter.Screen.ROOM_STAGE:
			var snap: Dictionary = net.get_room_snapshot()
			var seats: Array = snap.get("seats", []) if bool(snap.get("in_room", false)) else []
			world.set_stage_preset(TavernWorld.StagePreset.ROOM_STAGE, seats, false)
			voice.set_lobby_mic_test(true)
			room_stage_screen.set_streamer_mode(bool(user_cfg.get("streamer_mode", false)))
			room_stage_screen.set_muted_pids(voice.get_muted_peers())
			room_stage_screen.set_mic_state(voice.get_mic_mode(), voice.is_muted())
			room_stage_screen.sync_room_state(snap)
			room_stage_screen.update_seat_anchors(world.get_lobby_slot_screen_anchors())
			core.phase = "TITLE"
			sfx.set_ambient_mode("menu")
		ScreenRouter.Screen.IN_MATCH, ScreenRouter.Screen.RENT_SHOWDOWN, ScreenRouter.Screen.GAME_OVER:
			voice.set_lobby_mic_test(false)
			_sync_ambient_audio()
	_sync_hud_visibility()
	_update_mouse_capture()

func _boot_session_and_health() -> void:
	var health: Dictionary = await backend.check_health()
	if bool(health.get("ok", false)):
		_server_online = true
		var hdata: Dictionary = health.get("data", {}) if health.get("data") is Dictionary else {}
		var online_n: int = int(hdata.get("online_users", 0))
		login_screen.set_server_status(true, L10n.pick("服务在线 · %d人在线", "Online · %d playing", [online_n]))
	else:
		_server_online = false
		login_screen.set_server_status(false, L10n.pick("服务离线", "Server Offline"))

	# Non-blocking background update check (zero-CDN /updates/manifest.json on game server)
	updater.check_for_updates(backend.server_url)

	var saved_token: String = str(session_cfg.get("access_token", "")).strip_edges()
	var saved_remember: bool = bool(session_cfg.get("remember_me", true))
	if not saved_token.is_empty() and saved_remember:
		login_screen.set_busy(true, L10n.pick("正在校验通行证…", "Verifying session…"))
		var me_res: Dictionary = await backend.fetch_me()
		login_screen.set_busy(false)
		if bool(me_res.get("ok", false)):
			var user: Dictionary = backend.current_user
			_apply_authenticated_user(user, true, backend.server_url, false)
			if _is_in_login():
				router.go_to(ScreenRouter.Screen.HOME, true)
				var nick: String = str(user.get("nickname", user.get("username", L10n.t("common.guest"))))
				toast_stack.push_toast(L10n.pick("欢迎回到奸商酒馆，%s", "Welcome back to Crook's Bar, %s", [nick]), "safe", 2.8)
		else:
			var status_code: int = int(me_res.get("status", 0))
			if status_code == 401:
				backend.clear_auth()
				session_cfg = SessionStore.clear_auth()
				login_screen.set_error(L10n.pick("通行证已过期，请重新登录", "Session expired. Please sign in again."))
			else:
				login_screen.set_error(str(me_res.get("message", L10n.server_error("NETWORK_UNREACHABLE"))))
			if not _is_in_login():
				router.go_to(ScreenRouter.Screen.LOGIN, false)

func _apply_authenticated_user(user: Dictionary, remember: bool, server_url: String, save_token: bool = true) -> void:
	var cid: String = str(user.get("preferred_char_id", "")).strip_edges()
	var idx: int = GameCore.CHARACTER_ORDER.find(cid)
	if idx >= 0:
		selected_char_idx = idx
	var chosen_cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var user_copy: Dictionary = user.duplicate(true)
	user_copy["preferred_char_id"] = chosen_cid

	title_screen.set_user(user_copy, true)
	lobby_hub_screen.set_user(user_copy, true)

	var to_save: Dictionary = {
		"server_url": SessionStore.normalize_server_url(server_url),
		"remember_me": remember,
		"username": str(user_copy.get("username", "")),
		"preferred_char_id": chosen_cid,
	}
	if save_token:
		if remember:
			to_save["access_token"] = backend.access_token
			to_save["user_id"] = str(user_copy.get("id", ""))
			to_save["nickname"] = str(user_copy.get("nickname", ""))
			to_save["tag"] = str(user_copy.get("tag", ""))
		else:
			to_save["access_token"] = ""
			to_save["user_id"] = ""
			to_save["nickname"] = ""
			to_save["tag"] = ""
	else:
		to_save["user_id"] = str(user_copy.get("id", ""))
		to_save["nickname"] = str(user_copy.get("nickname", ""))
		to_save["tag"] = str(user_copy.get("tag", ""))
	SessionStore.save_session(to_save)
	session_cfg = SessionStore.load_session()

func _on_login_submitted(username: String, password: String, remember: bool, server_url: String) -> void:
	backend.set_server_url(server_url)
	login_screen.set_busy(true, L10n.pick("验证通行证…", "Signing in…"))
	var res: Dictionary = await backend.login_account(username, password)
	login_screen.set_busy(false)
	if bool(res.get("ok", false)):
		_server_online = true
		login_screen.set_server_status(true, L10n.pick("服务在线", "Server Online"))
		_apply_authenticated_user(backend.current_user, remember, server_url, true)
		sfx.play("bell", -6.0)
		router.go_to(ScreenRouter.Screen.HOME, true)
		var nick: String = str(backend.current_user.get("nickname", backend.current_user.get("username", L10n.t("common.guest"))))
		toast_stack.push_toast(L10n.pick("欢迎回到奸商酒馆，%s", "Welcome back to Crook's Bar, %s", [nick]), "safe", 3.0)
	else:
		login_screen.set_error(str(res.get("message", L10n.pick("登录失败，请检查账号或密码", "Sign-in failed. Check username or password."))))

func _on_register_submitted(username: String, nickname: String, password: String, remember: bool, server_url: String) -> void:
	backend.set_server_url(server_url)
	login_screen.set_busy(true, L10n.pick("正在办理通行证…", "Creating account…"))
	var res: Dictionary = await backend.register_account(username, password, nickname)
	login_screen.set_busy(false)
	if bool(res.get("ok", false)):
		_server_online = true
		login_screen.set_server_status(true, L10n.pick("服务在线", "Server Online"))
		_apply_authenticated_user(backend.current_user, remember, server_url, true)
		sfx.play("bell", -6.0)
		router.go_to(ScreenRouter.Screen.HOME, true)
		var nick: String = str(backend.current_user.get("nickname", backend.current_user.get("username", L10n.t("common.guest"))))
		toast_stack.push_toast(L10n.pick("欢迎入馆，%s！", "Welcome to Crook's Bar, %s!", [nick]), "safe", 3.0)
	else:
		login_screen.set_error(str(res.get("message", L10n.pick("注册失败，请检查输入信息", "Registration failed. Please check your input."))))

func _on_server_health_retry(server_url: String) -> void:
	backend.set_server_url(server_url)
	SessionStore.save_session({"server_url": backend.server_url})
	session_cfg = SessionStore.load_session()
	login_screen.set_server_status(false, L10n.pick("检查连接…", "Checking…"))
	var res: Dictionary = await backend.check_health()
	if bool(res.get("ok", false)):
		_server_online = true
		var hdata: Dictionary = res.get("data", {}) if res.get("data") is Dictionary else {}
		login_screen.set_server_status(true, L10n.pick("服务在线 · %d人在线", "Online · %d playing", [int(hdata.get("online_users", 0))]))
		login_screen.set_error("")
		toast_stack.push_toast(L10n.pick("已连接到酒馆服务器", "Connected to tavern server"), "safe", 2.2)
	else:
		_server_online = false
		login_screen.set_server_status(false, L10n.pick("服务离线", "Server Offline"))
		login_screen.set_error(str(res.get("message", L10n.server_error("NETWORK_UNREACHABLE"))))

func _handle_auth_expired() -> void:
	backend.clear_auth()
	session_cfg = SessionStore.clear_auth()
	title_screen.set_user({}, false)
	lobby_hub_screen.set_user({}, false)
	login_screen.prefill(str(session_cfg.get("username", "")), backend.server_url, bool(session_cfg.get("remember_me", true)))
	login_screen.set_error(L10n.pick("通行证已失效，请重新登录", "Session expired. Please sign in again."))
	router.go_to(ScreenRouter.Screen.LOGIN, true)
	toast_stack.push_toast(L10n.pick("登录状态已失效，请重新登录", "Session expired. Please sign in again."), "warn", 3.0)

func _request_logout_confirm() -> void:
	confirm_dialog.ask(
		"logout_account",
		L10n.pick("切换酒馆账号？", "Switch Account?"),
		L10n.pick("确定退出当前账号并返回登录界面吗？", "Sign out of the current account and return to Login?"),
		L10n.pick("退出登录", "Sign Out"),
		L10n.t("common.cancel"),
		false
	)
	_update_mouse_capture()

func _perform_logout() -> void:
	if net.is_online():
		if net.is_room_host() and net.is_relay_mode():
			var code: String = net.get_room_code()
			if not code.is_empty() and backend.is_authenticated():
				await backend.delete_room(code)
		net.leave_room()
	await backend.logout()
	session_cfg = SessionStore.clear_auth()
	title_screen.set_user({}, false)
	lobby_hub_screen.set_user({}, false)
	login_screen.prefill("", backend.server_url, bool(session_cfg.get("remember_me", true)))
	login_screen.set_error("")
	router.go_to(ScreenRouter.Screen.LOGIN, true)
	toast_stack.push_toast(L10n.pick("已退出当前账号", "Signed out"), "info", 2.4)

func _on_home_character_selected(idx: int) -> void:
	selected_char_idx = clampi(idx, 0, GameCore.CHARACTER_ORDER.size() - 1)
	sfx.play("slide")
	_preview_selected_character(true)

func _sync_preferred_char_to_server(cid: String) -> void:
	if not backend.is_authenticated():
		return
	await backend.update_profile("", cid)

# --- Lobby Hub & LAN Fallback Flow ---

func _enter_lobby_hub() -> void:
	lobby_hub_screen.set_user(backend.current_user, backend.is_authenticated())
	lobby_hub_screen.set_error("")
	router.go_to(ScreenRouter.Screen.LOBBY_HUB, true)
	_fetch_lobby_rooms(_last_lobby_filters)

func _fetch_lobby_rooms(filters: Dictionary = {}) -> void:
	_last_lobby_filters = filters.duplicate(true)
	if not backend.is_authenticated():
		lobby_hub_screen.set_rooms([], {"online_users": 0, "active_rooms": 0})
		return
	lobby_hub_screen.set_busy(true, L10n.pick("刷新公开牌桌…", "Refreshing tables…"))
	var res: Dictionary = await backend.list_rooms(filters)
	lobby_hub_screen.set_busy(false)
	if bool(res.get("ok", false)):
		var data: Dictionary = res.get("data", {}) if res.get("data") is Dictionary else {}
		var rooms: Array = data.get("rooms", []) if data.get("rooms") is Array else []
		var stats: Dictionary = data.get("stats", {}) if data.get("stats") is Dictionary else {}
		lobby_hub_screen.set_rooms(rooms, stats)
	elif int(res.get("status", 0)) == 401:
		_handle_auth_expired()
	else:
		lobby_hub_screen.set_error(str(res.get("message", L10n.pick("获取牌桌列表失败", "Failed to fetch room list."))))

func _on_hub_create_room(opts: Dictionary) -> void:
	if not backend.is_authenticated():
		_handle_auth_expired()
		return
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var req_opts: Dictionary = opts.duplicate(true)
	req_opts["host_char_id"] = cid
	req_opts["protocol_version"] = NetManager.PROTOCOL_VERSION

	lobby_hub_screen.set_busy(true, L10n.pick("正在开设牌桌…", "Creating table…"))
	var res: Dictionary = await backend.create_room(req_opts)
	lobby_hub_screen.set_busy(false)
	if bool(res.get("ok", false)):
		var data: Dictionary = res.get("data", {}) if res.get("data") is Dictionary else {}
		var room_info: Dictionary = data.get("room", {}) if data.get("room") is Dictionary else {}
		var ws_full_url: String = str(data.get("ws_full_url", "")).strip_edges()
		if ws_full_url.is_empty():
			ws_full_url = backend.build_ws_url(str(data.get("ws_url", "")))
		var err: Error = net.host_online_room(room_info, ws_full_url, backend.current_user, cid)
		if err == OK:
			sfx.play("bell", -6.0)
			router.go_to(ScreenRouter.Screen.ROOM_STAGE, true)
			toast_stack.push_toast(L10n.pick("牌桌已开设 · 房间码 %s", "Table opened · Code %s", [net.get_room_display_code()]), "safe", 3.0)
		else:
			lobby_hub_screen.set_error(L10n.pick("无法建立实时房间连接 (err=%d)", "Failed to open live room connection (err=%d)", [err]))
	elif int(res.get("status", 0)) == 401:
		_handle_auth_expired()
	else:
		lobby_hub_screen.set_error(str(res.get("message", L10n.pick("创建牌桌失败", "Failed to create table."))))

func _on_hub_join_by_code(code: String, password: String) -> void:
	if not backend.is_authenticated():
		_handle_auth_expired()
		return
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	lobby_hub_screen.set_busy(true, L10n.pick("正在加入牌桌…", "Joining table…"))
	var res: Dictionary = await backend.join_room_by_code(code, password, cid, NetManager.PROTOCOL_VERSION)
	lobby_hub_screen.set_busy(false)
	if bool(res.get("ok", false)):
		var data: Dictionary = res.get("data", {}) if res.get("data") is Dictionary else {}
		var room_info: Dictionary = data.get("room", {}) if data.get("room") is Dictionary else {}
		var ws_full_url: String = str(data.get("ws_full_url", "")).strip_edges()
		if ws_full_url.is_empty():
			ws_full_url = backend.build_ws_url(str(data.get("ws_url", "")))
		var err: Error = net.join_online_room(room_info, ws_full_url, backend.current_user, cid)
		if err == OK:
			router.go_to(ScreenRouter.Screen.ROOM_STAGE, true)
		else:
			lobby_hub_screen.set_error(L10n.pick("无法建立实时房间连接 (err=%d)", "Failed to open live room connection (err=%d)", [err]))
	elif int(res.get("status", 0)) == 401:
		_handle_auth_expired()
	else:
		lobby_hub_screen.set_error(str(res.get("message", L10n.pick("加入房间失败", "Failed to join room."))))

func _open_lan_fallback_dialog() -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var default_nick: String = str(backend.current_user.get("nickname", backend.current_user.get("username", ""))).strip_edges()
	lan_fallback_dialog.open_dialog(net.get_local_ip(), default_nick, cid, true)
	_update_mouse_capture()

func _on_lan_host_room(player_name: String, port: int, char_id: String) -> void:
	var err: int = net.host_room(player_name, char_id, port)
	if err == OK:
		_pending_lan_join = false
		lan_fallback_dialog.set_connecting(false, "")
		lan_fallback_dialog.close_dialog(false)
		sfx.play("bell", -6.0)
		router.go_to(ScreenRouter.Screen.ROOM_STAGE, true)
	else:
		lan_fallback_dialog.set_error(L10n.pick("创建局域网房间失败（端口 %d 可能被占用）", "Failed to host LAN room (port %d may be in use)", [port]))

func _on_lan_join_room(host_ip: String, port: int, player_name: String, char_id: String) -> void:
	_pending_lan_join = true
	var err: int = net.join_room(host_ip, port, player_name, char_id)
	if err != OK:
		_pending_lan_join = false
		lan_fallback_dialog.set_error(L10n.pick("无法发起连接：%s:%d", "Unable to connect to %s:%d", [host_ip, port]))

# --- UserSettings, Confirmation & Helper Utilities ---

func _phase_to_int(p: String) -> int:
	return int(PHASE_IDS.get(p, 0))

func _pid_str_to_int(pid: String) -> int:
	var clean := pid.strip_edges().to_lower()
	if clean.begins_with("p") and clean.length() > 1 and clean.substr(1).is_valid_int():
		return int(clean.substr(1))
	if clean.is_valid_int():
		return int(clean)
	return -1

func _is_any_modal_open() -> bool:
	return is_paused or show_rules or show_settings or confirm_dialog.is_open() or lan_fallback_dialog.is_open() or update_dialog.is_open()

func _open_update_dialog() -> void:
	update_dialog.open_dialog(true)
	var last := updater.get_last_result()
	if last.is_empty():
		_trigger_manual_update_check()
	else:
		update_dialog.apply_check_result(last)
	_update_mouse_capture()

func _trigger_manual_update_check() -> void:
	update_dialog.set_checking()
	updater.check_for_updates(backend.server_url)

func _on_update_check_finished(res: Dictionary) -> void:
	var has_upd := bool(res.get("has_update", false))
	var latest := str(res.get("latest_version", ""))
	var mandatory := bool(res.get("mandatory", false))
	title_screen.set_update_badge(has_upd, latest, mandatory)
	if update_dialog.is_open():
		update_dialog.apply_check_result(res)
	elif has_upd:
		if mandatory and _is_in_home():
			update_dialog.apply_check_result(res)
			update_dialog.open_dialog(true)
			_update_mouse_capture()
		elif not _is_in_login():
			toast_stack.push_toast(L10n.pick("发现酒馆新版本 v%s，可在主界面左下角一键更新", "Update v%s available! Click bottom-left on Home to update.", [latest]), "info", 4.0)

func _count_other_human_peers() -> int:
	if not net.is_online():
		return 0
	var count := 0
	for s in net.get_lobby_seats():
		if bool(s.get("is_human", false)) and str(s.get("pid", "")) != net.get_local_pid():
			count += 1
	return count

func _apply_user_settings(cfg: Dictionary, save_to_disk := true) -> void:
	user_cfg = UserSettings.sanitize(cfg)
	if save_to_disk:
		UserSettings.save_settings(user_cfg)
	UserSettings.apply_display(user_cfg)

	var master_v := float(user_cfg.get("master_vol", 0.85))
	var sfx_v := float(user_cfg.get("sfx_vol", 0.85))
	var voice_v := float(user_cfg.get("voice_vol", 0.90))
	var sfx_en := bool(user_cfg.get("sfx_enabled", true))

	sfx.set_master_volume(master_v)
	sfx.set_sfx_volume(sfx_v)
	sfx.muted = not sfx_en
	pause_overlay.set_muted(sfx.muted)
	voice.set_voice_master_volume(master_v * voice_v)

	voice.set_input_device(str(user_cfg.get("mic_device", "")))
	voice.set_vad_threshold(float(user_cfg.get("vad_threshold", 0.045)))
	var vm := str(user_cfg.get("voice_mode", "vad"))
	if vm == "muted":
		voice.set_muted(true)
	else:
		voice.set_muted(false)
		voice.set_mic_mode(vm)

	world.set_mouse_sensitivity(float(user_cfg.get("mouse_sensitivity", 1.0)))

	var sm := bool(user_cfg.get("streamer_mode", false))
	room_stage_screen.set_streamer_mode(sm)
	if is_paused and is_online_match:
		_sync_pause_network_context()
	_sync_mic_ui_state()

func _open_settings_overlay() -> void:
	if show_settings:
		return
	show_settings = true
	_settings_return_to_pause = is_paused
	if is_paused:
		pause_overlay.visible = false
	if _is_in_home():
		world.set_lineup_hovered("")
		title_screen.set_hovered_character("")
	voice.set_lobby_mic_test(true)
	settings_overlay.open_settings(user_cfg, voice.get_input_devices(), voice.get_local_rms())
	_sync_hud_visibility()
	_update_mouse_capture()

func _on_settings_closed() -> void:
	show_settings = false
	if not _is_in_room_stage():
		voice.set_lobby_mic_test(false)
	if _settings_return_to_pause and is_paused:
		pause_overlay.visible = true
		pause_overlay.modulate.a = 1.0
		_sync_pause_network_context()
		pause_overlay.focus_default()
	elif _is_in_home() and not show_rules:
		title_screen.focus_default()
	_settings_return_to_pause = false
	_sync_hud_visibility()
	_update_mouse_capture()

func _on_locale_changed() -> void:
	if not _is_in_pre_match_screen() and not core.players.is_empty():
		world.sync_from_core(_get_world_core(), draft_use_swap)
		if is_spectating:
			match_hud.set_spectator_mode(true, world.get_spectator_label())

func _on_copy_room_code_toast() -> void:
	var code: String = net.get_room_display_code()
	if not code.is_empty():
		toast_stack.push_toast(L10n.pick("房间码 %s 已复制到剪贴板", "Room code %s copied!", [code]), "safe", 2.2)
	else:
		toast_stack.push_toast(L10n.pick("房间地址已复制到剪贴板", "Room address copied!"), "safe", 2.2)

func _on_streamer_mode_toggled(enabled: bool) -> void:
	user_cfg["streamer_mode"] = enabled
	UserSettings.set_value("streamer_mode", enabled)
	room_stage_screen.set_streamer_mode(enabled)
	if is_paused and is_online_match:
		_sync_pause_network_context()
	toast_stack.push_toast(L10n.pick("已开启主播模式（隐藏房间码）", "Streamer Mode ON (code masked)") if enabled else L10n.pick("已关闭主播模式", "Streamer Mode OFF"), "info", 2.0)

func _on_peer_mute_toggled(pid: int, muted: bool) -> void:
	voice.set_peer_muted(pid, muted)
	var muted_map := voice.get_muted_peers()
	room_stage_screen.set_muted_pids(muted_map)
	if is_paused and is_online_match:
		_sync_pause_network_context()
	var pname := L10n.pick("玩家 %d", "Player %d", [pid + 1])
	var pid_str := "p%d" % pid
	if is_online_match:
		var p := core.get_player(pid_str)
		if not p.is_empty():
			pname = L10n.player_name(p)
	else:
		for s in net.get_lobby_seats():
			if str(s.get("pid", "")) == pid_str:
				pname = str(s.get("name", pname))
				break
	toast_stack.push_toast(L10n.pick("已静音 %s", "Muted %s", [pname]) if muted else L10n.pick("已取消静音 %s", "Unmuted %s", [pname]), "info", 2.2)

func _request_kick_peer_confirm(peer_id: int, player_name: String) -> void:
	if not net.is_room_host() or peer_id <= 1:
		return
	var clean_name := player_name.strip_edges()
	if clean_name.is_empty():
		clean_name = L10n.pick("该玩家", "this player")
	_pending_confirm_payload = {"peer_id": peer_id, "player_name": clean_name}
	confirm_dialog.ask(
		"kick_peer",
		L10n.pick("移出玩家？", "Kick Player?"),
		L10n.pick("确定将「%s」移出当前房间吗？", "Remove \"%s\" from this room?", [clean_name]),
		L10n.pick("确认移出", "Kick"),
		L10n.t("common.cancel"),
		true
	)
	_update_mouse_capture()

func _request_leave_from_pause() -> void:
	if is_online_match:
		if net.is_room_host():
			confirm_dialog.ask(
				"leave_online_match",
				L10n.pick("解散进行中的牌局？", "Disband Live Match?"),
				L10n.pick("你是房主，现在退出将立即解散房间并中断全员牌局。", "You are the host. Leaving now disbands the room and ends the match for everyone."),
				L10n.pick("解散退出", "Disband"),
				L10n.pick("继续牌局", "Stay"),
				true
			)
		else:
			confirm_dialog.ask(
				"leave_online_match",
				L10n.pick("离开进行中的联机局？", "Leave Live Match?"),
				L10n.pick("中途离开后，你的座位将由 AI 接管。", "If you leave mid-match, an AI bot will take over your seat."),
				L10n.pick("确认离开", "Leave"),
				L10n.pick("继续牌局", "Stay"),
				true
			)
		_update_mouse_capture()
	else:
		_enter_title_screen(true)

func _request_return_title_from_gameover() -> void:
	if is_online_match:
		if net.is_room_host():
			var others := _count_other_human_peers()
			if others > 0:
				confirm_dialog.ask(
					"leave_online_gameover",
					L10n.pick("解散房间并返回广场？", "Disband Room?"),
					L10n.pick("房内还有 %d 位牌友，解散将断开全员连接；你也可选择「返回房间候场」保留语聊。", "%d player(s) are still here. Disbanding disconnects everyone—or choose Back to Lobby to keep voice chat open.", [others]),
					L10n.pick("解散房间", "Disband"),
					L10n.t("common.cancel"),
					true
				)
				_update_mouse_capture()
				return
		_exit_online_match_to_hub()
		return
	_enter_title_screen(true)

func _on_confirm_dialog_confirmed(action_id: String) -> void:
	var payload := _pending_confirm_payload.duplicate(true)
	_pending_confirm_payload.clear()
	match action_id:
		"logout_account":
			_perform_logout()
		"disband_room_stage", "leave_room_stage":
			_perform_leave_room_to_hub()
		"leave_online_match", "leave_online_gameover":
			_exit_online_match_to_hub()
		"kick_peer":
			var pid_to_kick := int(payload.get("peer_id", 0))
			if pid_to_kick > 1:
				net.kick_peer(pid_to_kick)
			if is_paused and is_online_match:
				_sync_pause_network_context()
	_update_mouse_capture()

func _on_confirm_dialog_cancelled(_action_id: String) -> void:
	_pending_confirm_payload.clear()
	if is_paused and pause_overlay.visible:
		pause_overlay.focus_default()
	_update_mouse_capture()

func _build_pause_network_context() -> Dictionary:
	var snap := net.get_room_snapshot() if net.is_online() else {}
	var seats_out: Array = []
	var raw_seats: Array = snap.get("seats", [])
	for i in range(raw_seats.size()):
		var s: Dictionary = (raw_seats[i] as Dictionary).duplicate(true)
		var pid_s := str(s.get("pid", "p%d" % i))
		var p := core.get_player(pid_s)
		if not p.is_empty():
			s["alive"] = bool(p.get("alive", true))
		seats_out.append(s)
	var actor := core.get_active_actor_id()
	return {
		"is_network": is_online_match,
		"is_host": net.is_room_host(),
		"room_code": net.get_room_code(),
		"room_address": str(snap.get("address", "")),
		"streamer_mode": bool(user_cfg.get("streamer_mode", false)),
		"seats": seats_out,
		"muted_pids": voice.get_muted_peers(),
		"turn_remaining": online_turn_timer,
		"is_my_turn": is_online_match and (actor == local_pid),
		"local_pid": local_pid,
		"local_seat": local_seat,
		"local_peer_id": net.get_peer_for_pid(local_pid) if net.is_online() else -1,
	}

func _sync_pause_network_context() -> void:
	pause_overlay.set_network_context(_build_pause_network_context())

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

# --- Room Stage & Network Callbacks ---

func _on_room_stage_leave_requested() -> void:
	if net.is_room_host():
		var others := _count_other_human_peers()
		var body_txt := L10n.pick("房内还有 %d 位牌友，解散将关闭房间并断开全员连接。", "%d player(s) are still here. Disbanding will close the room for everyone.", [others]) if others > 0 else L10n.pick("确定解散当前牌桌并返回联机酒馆广场吗？", "Disband this table and return to the Online Lounge?")
		confirm_dialog.ask(
			"disband_room_stage",
			L10n.pick("解散当前牌桌？", "Disband Table?"),
			body_txt,
			L10n.pick("解散离开", "Disband"),
			L10n.pick("留下", "Stay"),
			others > 0
		)
		_update_mouse_capture()
		return
	if net.is_online():
		confirm_dialog.ask(
			"leave_room_stage",
			L10n.pick("离开当前房间？", "Leave Room?"),
			L10n.pick("确定离开当前候场房间并返回联机酒馆广场吗？", "Leave this room and return to the Online Lounge?"),
			L10n.pick("离开房间", "Leave"),
			L10n.pick("留下", "Stay"),
			false
		)
		_update_mouse_capture()
		return
	_perform_leave_room_to_hub()

func _perform_leave_room_to_hub() -> void:
	if net.is_room_host() and net.is_relay_mode():
		var code: String = net.get_room_code()
		if not code.is_empty() and backend.is_authenticated():
			await backend.delete_room(code)
	net.leave_room()
	voice.set_lobby_mic_test(false)
	if backend.is_authenticated():
		_enter_lobby_hub()
	else:
		router.go_to(ScreenRouter.Screen.HOME, true)

func _exit_online_match_to_hub() -> void:
	if net.is_room_host() and net.is_relay_mode():
		var code: String = net.get_room_code()
		if not code.is_empty() and backend.is_authenticated():
			await backend.delete_room(code)
	net.leave_room()
	voice.unbind_remote_speakers()
	voice.set_lobby_mic_test(false)
	is_online_match = false
	_seat_transition_busy = false
	local_pid = "p0"
	local_seat = 0
	show_settings = false
	_settings_return_to_pause = false
	world.hold_roulette_visuals = false
	_reset_match_runtime_state()
	_last_phase = "TITLE"

	match_hud.visible = false
	match_hud.reset_state()
	match_hud.set_network_match(false)
	match_hud.set_local_pid("p0")
	rent_overlay.set_advance_permission(true)
	gameover_overlay.set_network_mode(false, false)
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	settings_overlay.close_settings()
	confirm_dialog.close_dialog()
	lan_fallback_dialog.set_connecting(false, "")
	lan_fallback_dialog.visible = false

	if backend.is_authenticated():
		_enter_lobby_hub()
	else:
		router.go_to(ScreenRouter.Screen.HOME, true)

func _on_room_stage_char_changed(char_id: String) -> void:
	var idx := GameCore.CHARACTER_ORDER.find(char_id)
	if idx >= 0:
		selected_char_idx = idx
		sfx.play_char_bark(char_id, "pick", -3.0)
		SessionStore.save_session({"preferred_char_id": char_id})
		if backend.is_authenticated():
			backend.current_user["preferred_char_id"] = char_id
			title_screen.set_user(backend.current_user, true)
			lobby_hub_screen.set_user(backend.current_user, true)
			_sync_preferred_char_to_server(char_id)
	if net.is_online():
		net.request_change_character(char_id)

func _on_net_lobby_updated(_seats: Array) -> void:
	# Room snapshot handler (_on_net_room_state_changed) keeps seats, rules, countdown & 3D stage in sync.
	pass

func _on_net_room_state_changed(snapshot: Dictionary) -> void:
	if not is_online_match:
		var in_room: bool = bool(snapshot.get("in_room", false))
		if _pending_lan_join and in_room:
			_pending_lan_join = false
			if lan_fallback_dialog.is_open():
				lan_fallback_dialog.set_connecting(false, "")
				lan_fallback_dialog.close_dialog(false)
			if not _is_in_room_stage():
				router.go_to(ScreenRouter.Screen.ROOM_STAGE, true)
		if _is_in_room_stage():
			room_stage_screen.sync_room_state(snapshot)
			var seats: Array = snapshot.get("seats", []) if in_room else []
			world.set_stage_preset(TavernWorld.StagePreset.ROOM_STAGE, seats, false)
			room_stage_screen.update_seat_anchors(world.get_lobby_slot_screen_anchors())
	elif is_paused:
		_sync_pause_network_context()

func _on_net_countdown_changed(seconds_left: int) -> void:
	room_stage_screen.set_countdown(seconds_left)
	if seconds_left > 0:
		var pitch := 1.0 + float(maxi(0, 3 - seconds_left)) * 0.12
		sfx.play("ui_confirm" if seconds_left == 1 else "ui_click", -1.5, pitch)

func _on_net_connection_state_changed(state: String, detail: String) -> void:
	if state == "connected" and not net.is_room_host():
		if _pending_lan_join and lan_fallback_dialog.is_open():
			lan_fallback_dialog.set_connecting(true, detail if not detail.is_empty() else L10n.pick("已连接房主，正在入座…", "Connected to host, taking a seat…"))
		if _is_in_room_stage():
			room_stage_screen.sync_room_state(net.get_room_snapshot())
	elif state == "peer_left":
		if is_online_match and is_paused:
			_sync_pause_network_context()
	elif state == "disconnected" or state == "error":
		if _pending_lan_join or lan_fallback_dialog.is_open():
			_pending_lan_join = false
			lan_fallback_dialog.set_error(detail if not detail.is_empty() else L10n.pick("连接已断开", "Connection closed"))
		elif is_online_match:
			is_online_match = false
			_exit_online_match_to_hub()
		elif _is_in_room_stage():
			voice.set_lobby_mic_test(false)
			if backend.is_authenticated():
				_enter_lobby_hub()
			else:
				router.go_to(ScreenRouter.Screen.HOME, true)

func _on_net_returned_to_lobby() -> void:
	is_online_match = false
	_seat_transition_busy = false
	world.hold_roulette_visuals = false
	voice.unbind_remote_speakers()
	_reset_match_runtime_state()
	_last_phase = "TITLE"

	match_hud.visible = false
	match_hud.reset_state()
	match_hud.set_network_match(false)
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	settings_overlay.close_settings()
	confirm_dialog.close_dialog()
	show_settings = false

	router.go_to(ScreenRouter.Screen.ROOM_STAGE, false)
	_sync_mic_ui_state()
	_update_mouse_capture()

func _on_net_match_started(init_payload: Dictionary) -> void:
	is_online_match = true
	local_pid = str(init_payload.get("local_pid", net.get_local_pid()))
	local_seat = int(init_payload.get("local_seat", net.get_local_seat()))
	if not net.is_room_host():
		var snap: Dictionary = init_payload.get("snapshot", {})
		if not snap.is_empty():
			core.apply_network_snapshot(snap)

	_reset_match_runtime_state()
	show_settings = false
	voice.set_lobby_mic_test(false)
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	settings_overlay.close_settings()
	confirm_dialog.close_dialog()
	lan_fallback_dialog.set_connecting(false, "")
	lan_fallback_dialog.visible = false
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	match_hud.reset_state()
	match_hud.set_network_match(true)
	match_hud.set_local_pid(local_pid)
	rent_overlay.set_advance_permission(net.is_room_host())
	gameover_overlay.set_network_mode(true, net.is_room_host())

	var was_pre_match: bool = _is_in_pre_match_screen()
	router.go_to(ScreenRouter.Screen.IN_MATCH, false)

	var finish_enter := func() -> void:
		_seat_transition_busy = false
		world.set_stage_preset(TavernWorld.StagePreset.SEATED_FPS, [], true)
		world.hold_roulette_visuals = false
		var enter_local_cid := _get_player_char_id(local_pid)
		if enter_local_cid.is_empty():
			enter_local_cid = GameCore.CHARACTER_ORDER[clampi(selected_char_idx, 0, GameCore.CHARACTER_ORDER.size() - 1)]
		world.set_local_character(enter_local_cid)
		world.setup_players(_get_world_core().players)
		_bind_voice_spatial_heads()
		match_hud.visible = true
		_sync_mic_ui_state()
		sfx.play("bell", -4.0)
		_update_mouse_capture()
		_sync_all()
		_flush_pending_ai_cues()

	if was_pre_match:
		_seat_transition_busy = true
		match_hud.visible = false
		world.begin_seat_transition(finish_enter)
	else:
		finish_enter.call()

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
	if _seat_transition_busy:
		return
	match_hud.set_turn_timer(online_turn_timer, online_turn_total)
	if is_paused:
		pause_overlay.update_turn_countdown(online_turn_timer, core.get_active_actor_id() == local_pid)
	_sync_all()

func _on_net_turn_timer_updated(remaining_sec: float, phase_id: int) -> void:
	if not is_online_match:
		return
	if phase_id != _phase_to_int(core.phase):
		return
	online_turn_timer = maxf(0.0, remaining_sec)
	if online_turn_total < online_turn_timer:
		online_turn_total = maxf(online_turn_timer, core.get_phase_timeout(core.phase))
	match_hud.update_turn_timer(online_turn_timer)
	if is_paused:
		pause_overlay.update_turn_countdown(online_turn_timer, core.get_active_actor_id() == local_pid)

func _on_net_ai_cue_received(kind: String, pid_int: int, payload: String) -> void:
	if not is_online_match or net.is_room_host():
		return
	if _seat_transition_busy:
		_pending_ai_cues.append({"kind": kind, "pid_int": pid_int, "payload": payload})
		return
	_apply_net_ai_cue(kind, pid_int, payload)

func _flush_pending_ai_cues() -> void:
	if _pending_ai_cues.is_empty():
		return
	var queued := _pending_ai_cues.duplicate(true)
	_pending_ai_cues.clear()
	for cue in queued:
		_apply_net_ai_cue(
			str(cue.get("kind", "")),
			int(cue.get("pid_int", 0)),
			str(cue.get("payload", ""))
		)

func _apply_net_ai_cue(kind: String, pid_int: int, payload: String) -> void:
	if not is_online_match or net.is_room_host():
		return
	var net_pid := "p%d" % pid_int
	var wpid := _net_to_world_pid(net_pid)
	match kind:
		"roulette_stage":
			world.set_ai_roulette_stage(wpid, payload)
			if payload == "aim_temple":
				sfx.play("spin")
				sfx.play("cock")
				world.trigger_spin()
				world.trigger_cock(true)
		"human_roulette_stage":
			if net_pid == local_pid:
				return
			if payload == "cock":
				sfx.play("spin")
				sfx.play("cock")
				world.trigger_spin()
				world.trigger_cock(true)
				world.set_ai_roulette_stage(wpid, "raise_mid")
			elif payload == "temple":
				sfx.play("slide", -4.0)
				world.set_ai_roulette_stage(wpid, "aim_temple")
		"snipe_highlight":
			var w_target := _net_to_world_pid(payload) if not payload.is_empty() else ""
			world.set_snipe_highlight(w_target)
			if not payload.is_empty():
				var tp := core.get_player(payload)
				if not tp.is_empty():
					world.set_table_projection(L10n.pick("借刀杀人", "HIRED GUN"), L10n.pick("锁定 %s", "LOCKED %s", [L10n.player_name(tp)]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(tp.get("seat", 0))))
					sfx.play("tick", -5.0)
		"ai_emote":
			if not payload.is_empty():
				world.play_social_emote(wpid, payload, 0.0)
				_play_emote_sfx(payload, -6.5, _get_player_char_id(net_pid))
		"handoff_consider":
			world.set_mood(wpid, "consider", 1.25)
			match_hud.set_handoff_prompt(payload, CrooksTheme.BRASS_HOT)
		"handoff_merchant":
			match_hud.set_handoff_prompt(payload, CrooksTheme.PARCHMENT)
		"handoff_buy":
			world.set_mood(wpid, "buy", 1.0)
			sfx.play("tick")
			match_hud.set_handoff_prompt(payload, CrooksTheme.FELT_SAFE)
		"handoff_pass":
			world.set_mood(wpid, "pass", 1.1)
			sfx.play("tick", -4.0)
			var col := CrooksTheme.BLOOD_DANGER if (payload.contains("流拍") or payload.contains("退回") or payload.contains("returns")) else CrooksTheme.BRASS_GOLD
			match_hud.set_handoff_prompt(payload, col)
		"handoff_peek":
			# Stealth rule: never reveal another player's PEEK card usage!
			pass
		_:
			if not payload.is_empty():
				match_hud.set_handoff_prompt(payload, CrooksTheme.BRASS_GOLD)

func _on_net_remote_emote(pid: String, emote_id: String, target_yaw: float) -> void:
	if _is_in_pre_match_screen() or pid == local_pid:
		return
	var wpid := _net_to_world_pid(pid)
	world.play_social_emote(wpid, emote_id, target_yaw)
	_play_emote_sfx(emote_id, -4.5, _get_player_char_id(pid))

func _on_net_remote_look(pid: String, yaw: float, pitch: float) -> void:
	if _is_in_pre_match_screen() or pid == local_pid:
		return
	world.set_remote_look(_net_to_world_pid(pid), yaw, pitch)

func _sync_mic_ui_state() -> void:
	var mode := voice.get_mic_mode()
	var muted := voice.is_muted()
	var speaking := voice.is_speaking()
	var rms := voice.get_local_rms()
	match_hud.set_mic_status(mode, muted, speaking, rms)
	if _is_in_room_stage():
		room_stage_screen.set_mic_state(mode, muted)
		room_stage_screen.set_local_mic_level(rms, speaking)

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
	var tkey := "%s|%s|%d|%d|%d" % [core.phase, actor, core.night, core.total_round, core.buyer_queue.size()]
	if tkey == _last_turn_key:
		return
	_last_turn_key = tkey
	_timer_sync_accum = 0.0
	if core.phase == "RENT_COLLECTION":
		online_turn_total = maxf(12.0, core.get_phase_timeout("RENT_COLLECTION"))
		online_turn_timer = online_turn_total
		return
	var p := core.get_player(actor)
	var is_human_turn := (not p.is_empty()) and bool(p.get("is_human", false))
	if is_human_turn and (core.phase == "MERCHANT_PEEK_AND_PRICE" or core.phase == "BUYER_DECISION" or core.phase == "SNIPE_TARGET" or core.phase == "ROULETTE"):
		online_turn_total = core.get_phase_timeout(core.phase)
		online_turn_timer = online_turn_total
	else:
		online_turn_total = 0.0
		online_turn_timer = 0.0

func _is_editing_text() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit

func _update_mouse_capture() -> void:
	var need_cursor := _is_in_pre_match_screen() or _is_any_modal_open() or core.phase == "GAME_OVER" or (core.phase == "RENT_COLLECTION" and not is_spectating)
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
	match_hud.set_spectator_mode(true, lbl if not lbl.is_empty() else L10n.pick("全局赌桌", "Full Table"))
	_sync_hud_visibility()
	_update_mouse_capture()

func _exit_spectator_mode() -> void:
	is_spectating = false
	spectator_target_pid = ""
	spectator_rent_timer = 0.0
	world.set_spectator_mode(false, "")
	match_hud.set_spectator_mode(false)

func _set_paused(paused: bool) -> void:
	if _is_in_pre_match_screen():
		return
	is_paused = paused
	if is_paused:
		_sync_pause_network_context()
		pause_overlay.show_overlay(sfx.muted, true)
	else:
		pause_overlay.hide_overlay(true)
	_sync_hud_visibility()
	_update_mouse_capture()

func _set_guide_visible(open: bool) -> void:
	show_rules = open
	if show_rules:
		if _is_in_home():
			world.set_lineup_hovered("")
			title_screen.set_hovered_character("")
		if is_paused:
			pause_overlay.visible = false
		guide_overlay.show_overlay(true)
	else:
		guide_overlay.hide_overlay(true)
		if _is_in_home() and not show_settings:
			title_screen.focus_default()
		elif is_paused:
			pause_overlay.visible = true
			pause_overlay.modulate.a = 1.0
			_sync_pause_network_context()
			pause_overlay.focus_default()
	_sync_hud_visibility()
	_update_mouse_capture()

func _sync_hud_visibility() -> void:
	var hide_hud := _is_in_pre_match_screen() or show_rules or is_paused or show_settings or _seat_transition_busy or core.phase == "RENT_COLLECTION" or core.phase == "GAME_OVER"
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
	ai_price_pause_pending = false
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
	ai_social_timer = randf_range(5.5, 10.0)
	_ai_roulette_hb_timer = 0.0
	_reactive_emote_timer = 0.0
	_reactive_emote_pid = ""
	_reactive_emote_id = ""
	online_turn_timer = 0.0
	online_turn_total = 0.0
	_last_turn_key = ""
	_timer_sync_accum = 0.0
	_last_phase = ""
	_last_synced_phase = ""
	_last_roulette_spin_key = ""
	_last_broadcast_snipe_target = ""
	_pending_deal_event.clear()
	_pending_ai_cues.clear()
	if _reveal_sfx_tw != null and _reveal_sfx_tw.is_valid():
		_reveal_sfx_tw.kill()
		_reveal_sfx_tw = null
	world.set_local_voice_rms(0.0)

func _enter_title_screen(animate := true) -> void:
	if net.is_online():
		net.leave_room()
	voice.unbind_remote_speakers()
	voice.set_lobby_mic_test(false)
	is_online_match = false
	_seat_transition_busy = false
	local_pid = "p0"
	local_seat = 0
	show_settings = false
	_settings_return_to_pause = false
	world.hold_roulette_visuals = false
	_reset_match_runtime_state()
	_last_phase = "TITLE"

	match_hud.visible = false
	match_hud.reset_state()
	match_hud.set_network_match(false)
	match_hud.set_local_pid("p0")
	rent_overlay.set_advance_permission(true)
	gameover_overlay.set_network_mode(false, false)
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	settings_overlay.close_settings()
	confirm_dialog.close_dialog()
	lan_fallback_dialog.set_connecting(false, "")
	lan_fallback_dialog.visible = false

	router.go_to(ScreenRouter.Screen.HOME, animate)
	_preview_selected_character(false)

func _preview_selected_character(trigger_reaction := true) -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	title_screen.set_selected_character(selected_char_idx, trigger_reaction)
	core.phase = "TITLE"
	world.set_title_selected_character(cid, trigger_reaction)
	world.set_local_character(cid)
	if trigger_reaction:
		sfx.play_char_bark(cid, "pick", -3.0)
		SessionStore.save_session({"preferred_char_id": cid})
		if backend.is_authenticated():
			backend.current_user["preferred_char_id"] = cid
			title_screen.set_user(backend.current_user, true)
			lobby_hub_screen.set_user(backend.current_user, true)
			_sync_preferred_char_to_server(cid)

func _on_rematch_requested() -> void:
	if is_online_match:
		if net.is_room_host():
			net.bind_host_core(core)
			net.start_network_match()
		else:
			toast_stack.push_toast(L10n.pick("等待房主开启下一局…", "Waiting for host to start rematch…"), "info", 2.0)
	else:
		_start_new_match()

func _on_return_to_lobby_requested() -> void:
	if is_online_match and net.is_room_host():
		net.return_to_lobby()

func _start_new_match() -> void:
	if _seat_transition_busy:
		return
	if net.is_online():
		net.leave_room()
	voice.unbind_remote_speakers()
	voice.set_lobby_mic_test(false)
	is_online_match = false
	local_pid = "p0"
	local_seat = 0
	show_settings = false
	_settings_return_to_pause = false

	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	_reset_match_runtime_state()
	core.reset_with_rules(GameCore.get_default_rules())
	core.start_game(cid)

	pause_overlay.hide_overlay(false)
	guide_overlay.hide_overlay(false)
	settings_overlay.close_settings()
	confirm_dialog.close_dialog()
	lan_fallback_dialog.set_connecting(false, "")
	lan_fallback_dialog.visible = false
	tension_vignette.reset_effects()
	cinema_banner.clear_immediately()
	match_hud.reset_state()
	match_hud.set_network_match(false)
	match_hud.set_local_pid("p0")
	match_hud.set_turn_timer(0.0, 0.0)
	rent_overlay.set_advance_permission(true)
	gameover_overlay.set_network_mode(false, false)

	var was_pre_match: bool = _is_in_pre_match_screen()
	router.go_to(ScreenRouter.Screen.IN_MATCH, false)

	var finish_start := func() -> void:
		_seat_transition_busy = false
		world.set_stage_preset(TavernWorld.StagePreset.SEATED_FPS, [], true)
		world.hold_roulette_visuals = false
		world.set_local_character(cid)
		world.setup_players(core.players)
		match_hud.visible = true
		_sync_mic_ui_state()
		sfx.play("bell", -4.0)
		_update_mouse_capture()
		_sync_all()

	if was_pre_match:
		_seat_transition_busy = true
		match_hud.visible = false
		world.begin_seat_transition(finish_start)
	else:
		finish_start.call()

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
	return L10n.player_name(cands[clampi(snipe_target_idx, 0, cands.size() - 1)])

func _play_item_reveal_sfx(item: String) -> void:
	if _reveal_sfx_tw != null and _reveal_sfx_tw.is_valid():
		_reveal_sfx_tw.kill()
		_reveal_sfx_tw = null
	sfx.play("box_latch", -0.5)
	if item == "BOMB":
		tension_vignette.trigger_impact_punch(false)
	var play_pop := func() -> void:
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
	if is_inside_tree():
		_reveal_sfx_tw = create_tween()
		_reveal_sfx_tw.tween_interval(0.15)
		_reveal_sfx_tw.tween_callback(play_pop)
	else:
		play_pop.call()

func _merge_pending_deal_event(ev: Dictionary) -> void:
	var new_deals: Array = ev.get("deals", [])
	if new_deals.is_empty():
		return
	if _pending_deal_event.is_empty():
		_pending_deal_event = {"deals": new_deals.duplicate(true)}
	else:
		var merged: Array = (_pending_deal_event.get("deals", []) as Array).duplicate(true)
		for d in new_deals:
			merged.append(d.duplicate(true))
		_pending_deal_event["deals"] = merged

func _play_cards_dealt_visuals(ev: Dictionary) -> void:
	var deals: Array = ev.get("deals", [])
	if deals.is_empty():
		return
	var pid_totals: Dictionary = {}
	for d in deals:
		var dp := str(d.get("pid", ""))
		pid_totals[dp] = int(pid_totals.get(dp, 0)) + 1
	var pid_seen: Dictionary = {}
	var rot_deals: Array = []
	for d in deals:
		var dc: Dictionary = d.duplicate()
		var dp := str(d.get("pid", ""))
		var k := int(pid_seen.get(dp, 0))
		pid_seen[dp] = k + 1
		var p := core.get_player(dp)
		var total_cards := 1
		if not p.is_empty():
			if dp == local_pid:
				total_cards = (p.get("cheat_cards", []) as Array).size()
			else:
				total_cards = int(p.get("cheat_card_count", (p.get("cheat_cards", []) as Array).size()))
		var batch_n := int(pid_totals.get(dp, 1))
		dc["pid"] = _net_to_world_pid(dp)
		dc["seat"] = _net_to_world_seat(int(d.get("seat", 0)))
		dc["slot_idx"] = clampi(total_cards - batch_n + k, 0, 1)
		rot_deals.append(dc)
		if dp == local_pid:
			var ctype := str(d.get("card_type", "PEEK"))
			if ctype != "HIDDEN":
				match_hud.play_card_deal_animation(ctype)
	world.play_deal_cards_animation(rot_deals)

func _maybe_trigger_roulette_entry_fx() -> void:
	if core.phase != "ROULETTE" or core.roulette_target_id.is_empty():
		return
	var tp := core.get_player(core.roulette_target_id)
	var shots_n := int(tp.get("shots_fired", 0))
	var rkey := "%d|%d|%s|%s|%d" % [core.night, core.total_round, core.roulette_target_id, core.roulette_reason, shots_n]
	if rkey == _last_roulette_spin_key:
		return
	_last_roulette_spin_key = rkey
	sfx.play("spin")
	world.trigger_spin()
	if core.roulette_target_id == local_pid:
		match_hud.pulse_cylinder_spin()

func _get_player_char_id(pid: String) -> String:
	var p := core.get_player(pid)
	if not p.is_empty():
		return str(p.get("character_id", ""))
	return ""

func _play_emote_sfx(emote_id: String, vol_db := 0.0, char_id: String = "") -> void:
	match emote_id:
		"drink":
			sfx.play_varied("drink", vol_db, 0.04)
		"smoke":
			sfx.play_varied("smoke", vol_db, 0.04)
		"slam_point":
			sfx.play_varied("table_slam", vol_db, 0.05)
			if not char_id.is_empty():
				sfx.play_char_bark_delayed(char_id, "angry", 0.08, vol_db - 5.5)
		"laugh":
			if not char_id.is_empty():
				sfx.play_char_bark(char_id, "laugh", vol_db - 3.5)
			else:
				sfx.play_varied("emote_laugh", vol_db, 0.05)
		"coin_flip":
			sfx.play_varied("coin_flip", vol_db, 0.04)

func _queue_reactive_ai_emote(pid: String, emote_id: String, delay_sec := 0.85) -> void:
	if is_online_match and not net.is_room_host():
		return
	var p := core.get_player(pid)
	if p.is_empty() or bool(p.get("is_human", false)) or not bool(p.get("alive", false)):
		return
	if world.is_social_action_busy(_net_to_world_pid(pid)):
		return
	_reactive_emote_pid = pid
	_reactive_emote_id = emote_id
	_reactive_emote_timer = delay_sec

func _sync_all() -> void:
	var is_client_online := is_online_match and not net.is_room_host()
	var reveal_mood_override: Dictionary = {}
	for ev in core.event_log:
		if int(ev["id"]) <= last_event_id:
			continue
		last_event_id = int(ev["id"])
		var t: String = str(ev.get("type", ""))
		var actor_id: String = str(ev.get("actor_id", ""))
		var w_actor := _net_to_world_pid(actor_id)
		var w_merch := _net_to_world_pid(core.merchant_id)
		var actor_is_human := bool(core.get_player(actor_id).get("is_human", false))
		var is_remote_or_client_ai := (actor_id != local_pid) and (is_client_online or (is_online_match and actor_is_human))

		if t == "MERCHANT_PRICED":
			if is_remote_or_client_ai:
				sfx.play("slam", -2.0)
				sfx.play("box_slide", -2.0)
				world.trigger_slam()
				world.set_mood(w_actor, "slam", 1.0)
		elif t == "BUYER_PASSED":
			if is_remote_or_client_ai:
				sfx.play("box_slide", -2.5)
				world.set_mood(w_actor, "pass", 1.35)
		elif t == "CHEAT_PEEK":
			# Stealth rule: cheat card usage is strictly private to the actor — zero VFX/SFX leak to other players!
			pass
		elif t == "BOX_BOUGHT":
			var it: String = str(core.last_resolution.get("item", "GOLD"))
			var ev_txt: String = L10n.format_event(ev, core)
			sfx.play_varied("chip_clink", -2.5, 0.05)
			_play_item_reveal_sfx(it)
			if it == "BOMB":
				cinema_banner.show_impact(L10n.pick("定时炸弹！", "TIME BOMB!"), ev_txt, CrooksTheme.BLOOD_DANGER, 2.7)
				sfx.play_char_bark(_get_player_char_id(actor_id), "shock", -4.5)
				if core.merchant_id != actor_id and not core.merchant_id.is_empty():
					sfx.play_char_bark_delayed(_get_player_char_id(core.merchant_id), "laugh", 0.35, -6.5)
					reveal_mood_override[w_merch] = {"mood": "smug", "dur": 2.4}
					_queue_reactive_ai_emote(core.merchant_id, "laugh" if randf() < 0.72 else "smoke", 0.75)
			elif it == "SNIPE":
				cinema_banner.show_impact(L10n.pick("借刀杀人！", "HIRED GUN!"), ev_txt, CrooksTheme.BLOOD_DANGER, 2.5)
			elif it == "ROBIN_HOOD":
				cinema_banner.show_banner(ev_txt, CrooksTheme.FELT_SAFE, 2.9)
				sfx.play_char_bark(_get_player_char_id(actor_id), "laugh", -6.0)
				reveal_mood_override[w_actor] = {"mood": "smug", "dur": 2.5}
				_queue_reactive_ai_emote(actor_id, "coin_flip", 0.85)
			else:
				cinema_banner.show_banner(ev_txt, CrooksTheme.BRASS_HOT, 2.9)
				reveal_mood_override[w_actor] = {"mood": "smug", "dur": 2.5}
				_queue_reactive_ai_emote(actor_id, "coin_flip" if randf() < 0.65 else "drink", 0.80)
				if core.merchant_id != actor_id:
					reveal_mood_override[w_merch] = {"mood": "pass", "dur": 1.8}
		elif t == "BOX_UNSOLD":
			var it: String = str(core.last_resolution.get("item", "GOLD"))
			var ev_txt: String = L10n.format_event(ev, core)
			_play_item_reveal_sfx(it)
			if it == "BOMB":
				cinema_banner.show_impact(L10n.pick("自作自受！", "BACKFIRE!"), ev_txt, CrooksTheme.BLOOD_DANGER, 2.7)
				sfx.play_char_bark(_get_player_char_id(core.merchant_id), "shock", -4.5)
			else:
				cinema_banner.show_banner(ev_txt, CrooksTheme.BRASS_HOT, 2.8)
				if it != "SNIPE":
					reveal_mood_override[w_merch] = {"mood": "pass", "dur": 1.8}
		elif t == "RENT_DEFAULTED":
			world.set_mood(w_actor, "shock", 3.0)
			sfx.play_char_bark(_get_player_char_id(actor_id), "shock", -2.5)
		elif t == "BLACK_MARKET_BAILOUT" or t == "TURN_TIMEOUT":
			cinema_banner.show_banner(L10n.format_event(ev, core), CrooksTheme.BRASS_GOLD, 2.5)
		elif t == "ROULETTE_BANG":
			if actor_id == local_pid:
				cinema_banner.show_impact(L10n.pick("实弹击发！", "BANG!!"), L10n.pick("你出局了", "You're Out"), CrooksTheme.BLOOD_DANGER, 2.7)
				if is_online_match:
					world.hold_roulette_visuals = true
					post_shot_hold = 2.6
					sfx.play("bang")
					world.trigger_fp_shot(true)
					world.trigger_nearby_flinch("p0")
					world.trigger_table_jolt(1.0)
					tension_vignette.trigger_impact_punch(true)
					tension_vignette.trigger_death_burst(2.2)
			else:
				var pname := L10n.player_name(core.get_player(actor_id))
				cinema_banner.show_impact(L10n.pick("实弹！", "BANG!"), L10n.pick("%s 出局", "%s Eliminated", [pname]), CrooksTheme.BLOOD_DANGER, 2.6)
				if is_client_online or (is_online_match and actor_is_human):
					world.hold_roulette_visuals = true
					post_shot_hold = 2.5
					sfx.play("bang")
					world.trigger_ai_shot(w_actor, true)
					world.trigger_nearby_flinch(w_actor)
					world.trigger_table_jolt(1.0)
					tension_vignette.trigger_impact_punch(true)
		elif t == "ROULETTE_CLICK":
			if actor_id == local_pid:
				cinema_banner.show_impact(L10n.pick("空 枪 ！", "CLICK!"), L10n.pick("惊险逃生", "Empty Chamber — Survived"), CrooksTheme.FELT_SAFE, 2.3)
				if is_online_match:
					world.hold_roulette_visuals = true
					post_shot_hold = 2.2
					sfx.play("click")
					sfx.play("relief", -3.0)
					sfx.play_char_bark_delayed(_get_player_char_id(local_pid), "relief", 0.28, -6.5)
					world.trigger_fp_shot(false)
					world.trigger_blank_relief("p0")
					tension_vignette.trigger_spike(0.32)
					tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.24)
			else:
				var pname := L10n.player_name(core.get_player(actor_id))
				cinema_banner.show_impact(L10n.pick("空 枪 ！", "CLICK!"), L10n.pick("%s 逃生", "%s Survived", [pname]), CrooksTheme.FELT_SAFE, 2.3)
				if is_client_online or (is_online_match and actor_is_human):
					world.hold_roulette_visuals = true
					post_shot_hold = 2.2
					sfx.play("click")
					sfx.play("relief", -4.0)
					sfx.play_char_bark_delayed(_get_player_char_id(actor_id), "relief", 0.28, -6.5)
					world.trigger_ai_shot(w_actor, false)
					world.trigger_blank_relief(w_actor)
		elif t == "SNIPE_CHOSEN":
			cinema_banner.show_impact(L10n.pick("借刀锁定！", "TARGET LOCKED!"), L10n.format_event(ev, core), CrooksTheme.BLOOD_DANGER, 2.3)
			sfx.play("snipe")
			world.set_mood(w_actor, "point", 2.4)
			if core.roulette_target_id != "":
				world.set_mood(_net_to_world_pid(core.roulette_target_id), "shock", 2.4)
				sfx.play_char_bark(_get_player_char_id(core.roulette_target_id), "shock", -2.5)
		elif t == "CARDS_DEALT":
			var deals: Array = ev.get("deals", [])
			if not deals.is_empty():
				if post_shot_hold > 0.0 or world.hold_roulette_visuals:
					_merge_pending_deal_event(ev)
				else:
					_play_cards_dealt_visuals(ev)

	if core.phase == "SNIPE_TARGET":
		if core.snipe_shooter_id == local_pid:
			var cands := _get_snipe_candidates()
			snipe_target_idx = clampi(snipe_target_idx, 0, maxi(0, cands.size() - 1))
			var cand_id := str(cands[snipe_target_idx]["id"]) if not cands.is_empty() else ""
			world.set_snipe_highlight(_net_to_world_pid(cand_id) if not cand_id.is_empty() else "")
			if is_online_match and not cand_id.is_empty() and cand_id != _last_broadcast_snipe_target:
				_last_broadcast_snipe_target = cand_id
				net.broadcast_ai_cue("snipe_highlight", _pid_str_to_int(local_pid), cand_id)
	else:
		_last_broadcast_snipe_target = ""
		if not world.snipe_highlight_id.is_empty():
			world.set_snipe_highlight("")

	var wcore := _get_world_core()
	var local_sync_cid := _get_player_char_id(local_pid)
	if not local_sync_cid.is_empty():
		world.set_local_character(local_sync_cid)
	world.sync_from_core(wcore, draft_use_swap)
	for wpid_key in reveal_mood_override.keys():
		var mood_entry: Dictionary = reveal_mood_override[wpid_key]
		world.set_mood(str(wpid_key), str(mood_entry["mood"]), float(mood_entry["dur"]))

	var prev_synced_phase := _last_synced_phase
	_last_synced_phase = core.phase
	if core.phase == "SNIPE_TARGET" and prev_synced_phase != "SNIPE_TARGET":
		sfx.play("tension_drone", -2.0)
		if core.snipe_shooter_id == local_pid:
			cinema_banner.show_impact(L10n.pick("借刀锁定！", "HIRED GUN!"), L10n.pick("选一人立刻开枪", "Pick someone to pull the trigger"), CrooksTheme.BLOOD_DANGER, 2.3)
	if not world.hold_roulette_visuals:
		_maybe_trigger_roulette_entry_fx()
	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
		var hname := L10n.player_name(core.get_player(local_pid))
		if hname.is_empty():
			hname = L10n.t("common.you")
		world.set_table_projection(
			L10n.pick("%s 坐庄", "%s DEALS", [hname]),
			L10n.pick("暗换炸弹 · %s", "BOMB SWAPPED · %s", [CrooksTheme.format_dollars(draft_price)]) if draft_use_swap else L10n.pick("报价 %s", "ASK %s", [CrooksTheme.format_dollars(draft_price)]),
			CrooksTheme.BLOOD_DANGER if draft_use_swap else CrooksTheme.BRASS_HOT,
			0
		)
	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
		var cands := _get_snipe_candidates()
		if not cands.is_empty():
			var cand: Dictionary = cands[clampi(snipe_target_idx, 0, cands.size() - 1)]
			world.set_table_projection(L10n.pick("借刀杀人", "HIRED GUN"), L10n.pick("锁定 %s", "LOCKED %s", [L10n.player_name(cand)]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(cand["seat"])))

	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), human_shot_stage, _is_human_social_on_cooldown(), emote_cooldowns)
	if is_online_match:
		_refresh_online_turn_timer_if_changed()
		match_hud.set_turn_timer(online_turn_timer, online_turn_total)
		if is_paused:
			_sync_pause_network_context()
	if not world.hold_roulette_visuals:
		_sync_phase_overlays()
	_sync_ambient_audio()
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
				"name": L10n.player_name(p) if not p.is_empty() else pid,
				"is_human": (pid == local_pid),
				"paid": bool(o["paid"]),
				"amount": int(o["amount"]),
				"chips_left": int(p.get("chips", 0)),
				"odds": GameCore.get_odds_text(p) if not p.is_empty() else "1/6",
			})
		if phase_changed:
			sfx.play("owl_hoot", -1.5)
			sfx.play("bell", -3.0)
			sfx.play("tension_drone", -3.0)
			var any_paid := false
			for o in outcomes:
				if bool(o.get("paid", false)):
					any_paid = true
					break
			if any_paid:
				sfx.play("chip_clink", -3.5)
		if router.current_screen != ScreenRouter.Screen.RENT_SHOWDOWN:
			router.go_to(ScreenRouter.Screen.RENT_SHOWDOWN, false)
		rent_overlay.set_advance_permission(not is_online_match or net.is_room_host())
		rent_overlay.show_rent(core.night, core.rent_amount, human_paid, not core.rent_queue.is_empty(), phase_changed, outcomes)
	elif router.current_screen == ScreenRouter.Screen.RENT_SHOWDOWN and core.phase != "GAME_OVER":
		router.go_to(ScreenRouter.Screen.IN_MATCH, false)

	if core.phase == "GAME_OVER":
		if is_spectating:
			is_spectating = false
			spectator_rent_timer = 0.0
			match_hud.set_spectator_mode(false)
		if is_online_match and phase_changed and net.is_room_host():
			net.mark_match_ended()
		if router.current_screen != ScreenRouter.Screen.GAME_OVER:
			router.go_to(ScreenRouter.Screen.GAME_OVER, false)
		gameover_overlay.set_network_mode(is_online_match, is_online_match and net.is_room_host())
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and (str(w.get("id", "")) == local_pid)
		var wname: String = L10n.player_name(w) if not w.is_empty() else ""
		if phase_changed:
			if won:
				sfx.play("victory", -2.0)
			else:
				sfx.play("tension_drone", -3.0)
				if core.winner_id != "" and core.winner_id != local_pid:
					world.set_mood(_net_to_world_pid(core.winner_id), "smug", 6.0)
		gameover_overlay.show_result(won, wname, core.night, core.get_player(local_pid), phase_changed)
	else:
		if router.current_screen == ScreenRouter.Screen.GAME_OVER:
			router.go_to(ScreenRouter.Screen.IN_MATCH, false)
		var human_p := core.get_player(local_pid)
		if not _is_in_pre_match_screen() and not human_p.is_empty() and not bool(human_p.get("alive", true)) and core.get_alive_players().size() >= 2:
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
	ai_price_pause_pending = false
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
		reveal_cooldown = 3.5 if not is_online_match else 2.9
		return
	var ai_act := core.decide_ai_action()
	var sp := not is_online_match
	if not ai_act.is_empty():
		var act_pid := str(ai_act["player_id"])
		if ai_act["type"] == "PULL_TRIGGER":
			roulette_stage = 0
			world.set_ai_roulette_stage(_net_to_world_pid(act_pid), "raise_mid")
			if is_online_match:
				net.broadcast_ai_cue("roulette_stage", _pid_str_to_int(act_pid), "raise_mid")
			ai_cooldown = 1.40 if sp else 1.10
		elif core.phase == "BUYER_DECISION":
			var bname: String = L10n.player_name(core.get_player(act_pid))
			var mname: String = L10n.player_name(core.get_player(core.merchant_id))
			var consider_txt := ""
			if ai_price_pause_pending:
				ai_price_pause_pending = false
				consider_txt = L10n.pick("%s 报价 %s → %s", "%s asks %s → %s", [mname, CrooksTheme.format_dollars(core.asking_price), bname])
				ai_cooldown = 2.15 if sp else 1.35
			else:
				consider_txt = L10n.pick("%s 验价 %s…", "%s inspects %s…", [bname, CrooksTheme.format_dollars(core.asking_price)])
				ai_cooldown = 1.55 if sp else 1.05
			world.set_mood(_net_to_world_pid(act_pid), "consider", ai_cooldown)
			match_hud.set_handoff_prompt(consider_txt, CrooksTheme.BRASS_HOT)
			if is_online_match:
				net.broadcast_ai_cue("handoff_consider", _pid_str_to_int(act_pid), consider_txt)
		elif core.phase == "MERCHANT_PEEK_AND_PRICE":
			ai_price_pause_pending = false
			var mname: String = L10n.player_name(core.get_player(core.merchant_id))
			var merch_txt := L10n.pick("%s 定价中…", "%s is pricing…", [mname])
			match_hud.set_handoff_prompt(merch_txt, CrooksTheme.PARCHMENT)
			if is_online_match:
				net.broadcast_ai_cue("handoff_merchant", _pid_str_to_int(core.merchant_id), merch_txt)
			ai_cooldown = 1.65 if sp else 1.10
		elif ai_act["type"] == "CHOOSE_SNIPE":
			var tid := str(ai_act.get("target_id", ""))
			if not tid.is_empty():
				world.set_snipe_highlight(_net_to_world_pid(tid))
				if is_online_match:
					net.broadcast_ai_cue("snipe_highlight", _pid_str_to_int(act_pid), tid)
			ai_cooldown = 1.85 if sp else 1.30
		else:
			ai_cooldown = 1.55 if sp else 1.25

func _adjust_price(delta: int) -> void:
	draft_price = clampi(draft_price + delta, GameCore.MIN_ASKING_PRICE, GameCore.MAX_ASKING_PRICE)
	var price_u := float(draft_price - GameCore.MIN_ASKING_PRICE) / float(maxi(1, GameCore.MAX_ASKING_PRICE - GameCore.MIN_ASKING_PRICE))
	sfx.play("ui_click", -3.5, 0.88 + price_u * 0.30)
	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
	match_hud.pulse_dial(-1 if delta < 0 else 1)
	match_hud.flash_keycap("ADJUST")
	world.notify_price_adjusted(draft_price, delta)
	var hname := L10n.player_name(core.get_player(local_pid))
	if hname.is_empty():
		hname = L10n.t("common.you")
	world.set_table_projection(
		L10n.pick("%s 坐庄", "%s DEALS", [hname]),
		L10n.pick("暗换炸弹 · %s", "BOMB SWAPPED · %s", [CrooksTheme.format_dollars(draft_price)]) if draft_use_swap else L10n.pick("报价 %s", "ASK %s", [CrooksTheme.format_dollars(draft_price)]),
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
			world.trigger_card_flick("SWAP", "p0")
			world.play_fp_card_flick("SWAP")
		else:
			world.play_fp_box_push(true)
		world.trigger_slam()
		draft_use_swap = false
		net.submit_player_action("set_price", {"price": draft_price, "use_swap": used_swap})
		return
	if core.act_set_price(local_pid, draft_price, draft_use_swap):
		sfx.play("slam")
		sfx.play("box_slide")
		if used_swap:
			sfx.play("card_flick")
			world.trigger_card_flick("SWAP", "p0")
			world.play_fp_card_flick("SWAP")
		else:
			world.play_fp_box_push(true)
		world.trigger_slam()
		draft_use_swap = false
		ai_price_pause_pending = true
		_sync_all()

func _do_human_buy() -> void:
	match_hud.flash_keycap("BUY")
	if is_online_match:
		net.submit_player_action("buy")
		return
	if core.act_buy_box(local_pid):
		_sync_all()

func _do_human_pass() -> void:
	if pending_human_pass_timer > 0.0:
		return
	match_hud.flash_keycap("PASS")
	if is_online_match:
		sfx.play("box_slide")
		world.play_fp_box_push(false)
		net.submit_player_action("pass")
		return
	if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid and core.buyer_queue.size() <= 1:
		var mname := L10n.player_name(core.get_player(core.merchant_id))
		if mname.is_empty():
			mname = L10n.pick("掌柜", "Dealer")
		sfx.play("box_slide")
		world.play_fp_box_push(false)
		match_hud.set_handoff_prompt(L10n.pick("全员过牌 · 退回 %s", "All passed · Back to %s", [mname]), CrooksTheme.BRASS_GOLD)
		pending_human_pass_timer = 0.85
		return
	if core.act_pass_box(local_pid):
		sfx.play("box_slide")
		world.play_fp_box_push(false)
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
			if draft_use_swap:
				sfx.play("swap", -3.0)
				tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
			else:
				sfx.play("tick", -2.0)
			_sync_all()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid:
		var already_peeked: bool = core.box.get("known_by", []).has(local_pid)
		if cards.has("PEEK") and not already_peeked:
			sfx.play("card_flick")
			sfx.play("peek")
			sfx.play("box_open", -4.0)
			world.trigger_card_flick("PEEK", "p0")
			world.play_fp_card_flick("PEEK")
			tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.18)
			if is_online_match:
				net.submit_player_action("use_peek")
			elif core.act_use_peek(local_pid):
				_sync_all()
		elif cards.has("SWAP"):
			sfx.play("card_flick")
			sfx.play("swap")
			world.trigger_card_flick("SWAP", "p0")
			world.play_fp_card_flick("SWAP")
			tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
			if is_online_match:
				net.submit_player_action("use_swap")
			elif core.act_use_swap(local_pid):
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
		world.trigger_card_flick("SWAP", "p0")
		world.play_fp_card_flick("SWAP")
		tension_vignette.trigger_flash(CrooksTheme.BLOOD_DANGER, 0.16)
		if is_online_match:
			net.submit_player_action("use_swap")
		elif core.act_use_swap(local_pid):
			_sync_all()

func _do_snipe_confirm() -> void:
	var cands := _get_snipe_candidates()
	if cands.is_empty():
		return
	match_hud.flash_keycap("CONFIRM")
	var tid: String = str(cands[clampi(snipe_target_idx, 0, cands.size() - 1)]["id"])
	if is_online_match:
		net.submit_player_action("snipe", {"target_id": tid})
		return
	if core.act_choose_snipe(local_pid, tid):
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
	if is_online_match:
		net.broadcast_ai_cue("human_roulette_stage", _pid_str_to_int(local_pid), "cock")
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
			world.trigger_table_jolt(1.0)
			tension_vignette.trigger_impact_punch(true)
			tension_vignette.trigger_death_burst(2.2)
			post_shot_hold = 2.4
		else:
			sfx.play("click")
			sfx.play("relief", -3.0)
			sfx.play_char_bark_delayed(_get_player_char_id(local_pid), "relief", 0.28, -6.5)
			world.trigger_fp_shot(false)
			world.trigger_blank_relief("p0")
			tension_vignette.trigger_spike(0.32)
			tension_vignette.trigger_flash(CrooksTheme.BRASS_HOT, 0.24)
			post_shot_hold = 1.75
		_sync_all()
	else:
		world.hold_roulette_visuals = false

func _cycle_snipe_target(step: int) -> void:
	var cands := _get_snipe_candidates()
	if cands.is_empty():
		return
	snipe_target_idx = (snipe_target_idx + step + cands.size()) % cands.size()
	sfx.play("tick")
	var cand: Dictionary = cands[snipe_target_idx]
	var cand_id := str(cand["id"])
	world.set_snipe_highlight(_net_to_world_pid(cand_id))
	if is_online_match:
		_last_broadcast_snipe_target = cand_id
		net.broadcast_ai_cue("snipe_highlight", _pid_str_to_int(local_pid), cand_id)
	world.set_table_projection(L10n.pick("借刀杀人", "HIRED GUN"), L10n.pick("锁定 %s", "LOCKED %s", [L10n.player_name(cand)]), CrooksTheme.BLOOD_DANGER, _net_to_world_seat(int(cand["seat"])))
	match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
	match_hud.pulse_dial(-1 if step < 0 else 1)
	match_hud.flash_keycap("ADJUST")

func _on_hud_action_requested(action_id: String) -> void:
	if _is_in_pre_match_screen() or _is_any_modal_open() or is_spectating:
		return
	if post_shot_hold > 0.0 or human_shot_stage > 0 or pending_human_pass_timer > 0.0:
		return
	match action_id:
		"DRINK", "SMOKE", "SLAM_POINT", "LAUGH", "COIN_FLIP":
			_try_human_social_action(action_id)
		"ADJUST_DEC":
			if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
				_adjust_price(-GameCore.PRICE_STEP)
			elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
				_cycle_snipe_target(-1)
		"ADJUST_INC":
			if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
				_adjust_price(GameCore.PRICE_STEP)
			elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
				_cycle_snipe_target(1)
		"CONFIRM":
			if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == local_pid:
				_confirm_merchant_price()
			elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == local_pid:
				_do_snipe_confirm()
		"BUY":
			if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid:
				_do_human_buy()
		"PASS":
			if core.phase == "BUYER_DECISION" and core.current_buyer_id == local_pid:
				_do_human_pass()
		"CHEAT":
			_do_human_cheat()
		"SWAP":
			_do_human_swap_direct()
		"PULL":
			if core.phase == "ROULETTE" and core.roulette_target_id == local_pid:
				_begin_human_pull()

func _do_advance_rent() -> void:
	if core.phase != "RENT_COLLECTION":
		return
	if is_online_match:
		if net.is_room_host():
			sfx.play("tick")
			net.submit_player_action("next_night")
		return
	sfx.play("tick")
	core.act_advance_rent()
	_sync_all()

func _input(event: InputEvent) -> void:
	if not _is_in_home() or _is_any_modal_open() or _is_editing_text():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).keycode
		if k == KEY_Q:
			selected_char_idx = (selected_char_idx - 1 + 4) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character(true)
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_E:
			selected_char_idx = (selected_char_idx + 1) % 4
			sfx.play("slide")
			title_screen.flash_keycap("CHAR")
			_preview_selected_character(true)
			get_viewport().set_input_as_handled()
			return

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if router.current_screen == ScreenRouter.Screen.IN_MATCH and not _is_any_modal_open() and core.phase != "GAME_OVER" and core.phase != "RENT_COLLECTION":
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.keycode

	# Never hijack keys while user is typing in Login / LobbyHub / LAN / Settings inputs!
	if _is_editing_text():
		if k == KEY_ESCAPE:
			get_viewport().gui_release_focus()
		return

	# Topmost modals (ConfirmDialog / SettingsOverlay / UpdateDialog / LanFallbackDialog) suppress background shortcuts
	if confirm_dialog.is_open() or show_settings or update_dialog.is_open():
		return
	if lan_fallback_dialog.is_open():
		if k == KEY_ESCAPE:
			lan_fallback_dialog.close_dialog(true)
		return

	# Global Microphone Mute toggle [M] (active in Room Stage and Match!)
	if k == KEY_M and (_is_in_room_stage() or not _is_in_pre_match_screen()):
		voice.set_muted(not voice.is_muted())
		var now_muted := voice.is_muted()
		sfx.play("tick", -4.0)
		_sync_mic_ui_state()
		toast_stack.push_toast(L10n.pick("麦克风已关闭", "Mic muted") if now_muted else L10n.pick("麦克风已开启", "Mic unmuted"), "warn" if now_muted else "safe", 1.8)
		return

	if _is_in_login():
		return

	if _is_in_lobby_hub():
		if k == KEY_ESCAPE:
			router.go_to(ScreenRouter.Screen.HOME, true)
		return

	if _is_in_room_stage():
		if k == KEY_ESCAPE:
			_on_room_stage_leave_requested()
		return

	if _is_in_home():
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
		if k == KEY_SPACE:
			_start_new_match()
		elif k == KEY_F1:
			_set_guide_visible(not show_rules)
		return

	if k == KEY_F1:
		match_hud.flash_utility_key("F1")
		_set_guide_visible(not show_rules)
		return

	if k == KEY_ESCAPE:
		if core.phase == "GAME_OVER":
			_request_return_title_from_gameover()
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
			if not is_online_match or net.is_room_host():
				_on_rematch_requested()
		elif k == KEY_R:
			if is_online_match and net.is_room_host():
				_on_return_to_lobby_requested()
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
		if (not is_online_match or net.is_room_host()) and (k == KEY_SPACE or k == KEY_E or k == KEY_ENTER):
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
				_cycle_snipe_target(-1)
			elif k == KEY_D or k == KEY_RIGHT:
				_cycle_snipe_target(1)
			elif k == KEY_E or k == KEY_SPACE or k == KEY_ENTER:
				_do_snipe_confirm()
	elif core.phase == "ROULETTE" and core.roulette_target_id == local_pid:
		if k == KEY_SPACE or k == KEY_E or k == KEY_ENTER:
			_begin_human_pull()

func _process(dt: float) -> void:
	# [V] Push-to-Talk hold handling (active in Room Stage, Settings mic test, and Match; skipped while typing!)
	var allow_ptt := (_is_in_room_stage() or show_settings or not _is_in_pre_match_screen()) and not _is_editing_text()
	var ptt_now := allow_ptt and Input.is_key_pressed(KEY_V)
	if ptt_now != _ptt_held:
		_ptt_held = ptt_now
		voice.set_ptt_active(_ptt_held)

	# Keep live mic meters, 3D seat foot-plates & HUD badge responsive
	if show_settings and settings_overlay.is_open():
		settings_overlay.set_mic_rms(voice.get_local_rms())
	if _is_in_room_stage():
		# Glue all 4 seat foot-plates 1:1 to projected 3D seat feet every frame with ZERO drift!
		room_stage_screen.update_seat_anchors(world.get_lobby_slot_screen_anchors())
		var local_rms := voice.get_local_rms()
		room_stage_screen.set_local_mic_level(local_rms, voice.is_speaking())
		var local_stage_seat := net.get_local_seat() if net.is_online() else 0
		if local_stage_seat >= 0:
			world.set_lobby_speaker_rms(local_stage_seat, 0.0 if voice.is_muted() else local_rms)
		world.set_local_voice_rms(0.0)
	elif not _is_in_pre_match_screen():
		var local_rms := voice.get_local_rms()
		world.set_local_voice_rms(0.0 if voice.is_muted() else local_rms)
		if match_hud.visible:
			match_hud.set_mic_status(voice.get_mic_mode(), voice.is_muted(), voice.is_speaking(), local_rms)
	else:
		world.set_local_voice_rms(0.0)

	var in_self_roulette := (not _is_in_pre_match_screen()) and ((core.phase == "ROULETTE" and core.roulette_target_id == local_pid) or human_shot_stage > 0)
	tension_vignette.step_effect(dt, in_self_roulette)

	# Audible heartbeat during human Roulette waiting beat (and subtle pulse during AI Roulette aim!)
	if in_self_roulette and human_shot_stage == 0 and (is_online_match or not _is_any_modal_open()):
		heartbeat_timer -= dt
		if heartbeat_timer <= 0.0:
			heartbeat_timer = 0.85
			sfx.play("heartbeat", -2.0)
		_ai_roulette_hb_timer = 0.35
	elif (not _is_in_pre_match_screen()) and core.phase == "ROULETTE" and core.roulette_target_id != local_pid and roulette_stage == 1 and post_shot_hold <= 0.0:
		_ai_roulette_hb_timer -= dt
		if _ai_roulette_hb_timer <= 0.0:
			_ai_roulette_hb_timer = 0.72
			sfx.play("heartbeat", -6.0, 1.06)
		heartbeat_timer = 0.25
	else:
		heartbeat_timer = 0.25
		_ai_roulette_hb_timer = 0.25

	var tab_now := (not _is_editing_text()) and (not _is_any_modal_open()) and Input.is_key_pressed(KEY_TAB)
	if tab_now != _tab_held:
		_tab_held = tab_now
		if match_hud.visible:
			if _tab_held:
				match_hud.update_ledger(core)
			match_hud.set_tab_held(_tab_held)

	if _is_in_pre_match_screen() or _seat_transition_busy:
		return

	# P0 Fix: ONLY single-player freezes on Pause / Rules / Settings / Confirm!
	# Online matches NEVER freeze timers, AI progression, BOX_REVEAL, post-shot hold, or network sync.
	if not is_online_match and _is_any_modal_open():
		return

	# Stream local camera head-look (~15 Hz throttled in NetManager) when online and not in a modal
	if is_online_match and not is_spectating and not _is_any_modal_open():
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

	# Online Turn Timer tick (Host authoritative AFK auto-action + lightweight RPC sync, zero full snapshot spam!)
	if is_online_match and online_turn_total > 0.0 and online_turn_timer > 0.0:
		online_turn_timer = maxf(0.0, online_turn_timer - dt)
		if match_hud.visible:
			match_hud.update_turn_timer(online_turn_timer)
		if is_paused:
			pause_overlay.update_turn_countdown(online_turn_timer, core.get_active_actor_id() == local_pid)
		if net.is_room_host():
			_timer_sync_accum += dt
			if online_turn_timer <= 0.0:
				var res := core.auto_act_timeout()
				if bool(res.get("handled", false)):
					_last_turn_key = ""
					net.broadcast_state_snapshot(_make_turn_timer_dict())
					_sync_all()
			elif _timer_sync_accum >= 0.75:
				_timer_sync_accum = 0.0
				net.broadcast_turn_timer(online_turn_timer, _phase_to_int(core.phase))

	# Human First-Person Trigger Pull Choreography (runs on both Solo & Online before firing!)
	if human_shot_stage > 0:
		human_shot_timer -= dt
		if human_shot_timer <= 0.0:
			if human_shot_stage == 1:
				human_shot_stage = 2
				human_shot_timer = 0.62
				world.set_fp_roulette_stage("temple")
				if is_online_match:
					net.broadcast_ai_cue("human_roulette_stage", _pid_str_to_int(local_pid), "temple")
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
			if not _pending_deal_event.is_empty():
				var pending_ev := _pending_deal_event.duplicate(true)
				_pending_deal_event.clear()
				_play_cards_dealt_visuals(pending_ev)
			world.sync_from_core(_get_world_core(), draft_use_swap)
			_maybe_trigger_roulette_entry_fx()
			match_hud.sync_from_core(core, draft_price, draft_use_swap, _current_snipe_target_name(), 0, _is_human_social_on_cooldown(), emote_cooldowns)
			_sync_phase_overlays()
			_sync_hud_visibility()
			_update_mouse_capture()
			_schedule_next_step()
		return

	# Online Clients wait for Host snapshots; do not run AI/reveal timers locally
	if is_online_match and not net.is_room_host():
		return

	# Reactive story-beat AI social emote (e.g., scammer laughing after bomb reveal, buyer flipping coin on gold!)
	if _reactive_emote_timer > 0.0 and human_shot_stage == 0 and post_shot_hold <= 0.0:
		_reactive_emote_timer -= dt
		if _reactive_emote_timer <= 0.0 and not _reactive_emote_pid.is_empty():
			var rpid := _reactive_emote_pid
			var rem := _reactive_emote_id
			_reactive_emote_pid = ""
			_reactive_emote_id = ""
			var rp := core.get_player(rpid)
			if not rp.is_empty() and bool(rp.get("alive", false)) and not bool(rp.get("is_human", false)):
				var wpid := _net_to_world_pid(rpid)
				if not world.is_social_action_busy(wpid):
					var can_pay := (rem != "drink" and rem != "smoke") or int(rp.get("chips", 0)) >= AI_SOCIAL_MIN_CHIPS
					var fired := true
					if rem == "drink":
						fired = can_pay and core.act_drink(rpid)
					elif rem == "smoke":
						fired = can_pay and core.act_smoke(rpid)
					if fired:
						_play_emote_sfx(rem, -6.5, _get_player_char_id(rpid))
						if rem == "drink" or rem == "smoke":
							_sync_player_chips_visual(rpid)
							match_hud.update_ledger(core)
						world.play_social_emote(wpid, rem, 0.0)
						if is_online_match:
							net.broadcast_ai_cue("ai_emote", _pid_str_to_int(rpid), rem)
							if rem == "drink" or rem == "smoke":
								net.broadcast_state_snapshot(_make_turn_timer_dict())

	# Lively autonomous AI drinking, smoking & table banter emotes during normal turns
	if human_shot_stage == 0 and post_shot_hold <= 0.0 and (core.phase == "MERCHANT_PEEK_AND_PRICE" or core.phase == "BUYER_DECISION"):
		ai_social_timer -= dt
		if ai_social_timer <= 0.0:
			ai_social_timer = randf_range(5.5, 10.5)
			_try_autonomous_ai_social_action()

	# Delayed handoff when solo human passes as the LAST buyer
	if pending_human_pass_timer > 0.0:
		pending_human_pass_timer -= dt
		if pending_human_pass_timer <= 0.0:
			match_hud.clear_handoff_prompt()
			if core.act_pass_box(local_pid):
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
			if is_online_match:
				net.broadcast_ai_cue("roulette_stage", _pid_str_to_int(shooter_id), "aim_temple")
			ai_cooldown = 1.45 if not is_online_match else 1.15
			return
		world.hold_roulette_visuals = true
		var res := core.act_pull_trigger(shooter_id)
		if not res.is_empty():
			var live := bool(res["live"])
			var w_shooter := _net_to_world_pid(shooter_id)
			if live:
				sfx.play("bang")
				world.trigger_ai_shot(w_shooter, true)
				world.trigger_nearby_flinch(w_shooter)
				world.trigger_table_jolt(1.0)
				tension_vignette.trigger_impact_punch(true)
				post_shot_hold = 2.85 if not is_online_match else 2.35
			else:
				sfx.play("click")
				sfx.play("relief", -4.0)
				sfx.play_char_bark_delayed(_get_player_char_id(shooter_id), "relief", 0.28, -6.5)
				world.trigger_ai_shot(w_shooter, false)
				world.trigger_blank_relief(w_shooter)
				post_shot_hold = 2.35 if not is_online_match else 1.95
		if is_online_match:
			net.broadcast_state_snapshot(_make_turn_timer_dict())
		_sync_all()
		return

	# Beat 2 of AI Buyer Decision: clearly announce BUY / PASS so single-player can read every move!
	# P0 Anti-Spoiler: USE_SWAP MUST present identically to a normal PASS_BOX (zero leak!).
	if core.phase == "BUYER_DECISION" and ai_decision_stage == 0:
		ai_pending_action = act
		ai_decision_stage = 1
		var sp := not is_online_match
		var pid: String = str(act["player_id"])
		var bname: String = L10n.player_name(core.get_player(pid))
		match act["type"]:
			"BUY_BOX":
				var buy_txt := L10n.pick("%s 买下 %s！", "%s BUYS for %s!", [bname, CrooksTheme.format_dollars(core.asking_price)])
				match_hud.set_handoff_prompt(buy_txt, CrooksTheme.FELT_SAFE)
				world.set_mood(_net_to_world_pid(pid), "buy", 1.35)
				sfx.play("tick")
				if is_online_match:
					net.broadcast_ai_cue("handoff_buy", _pid_str_to_int(pid), buy_txt)
				ai_cooldown = 1.30 if sp else 0.85
				return
			"PASS_BOX", "USE_SWAP":
				var pass_txt := ""
				var pass_col := CrooksTheme.BRASS_GOLD
				if core.buyer_queue.size() > 1:
					var next_p := maxi(GameCore.MIN_PASSED_PRICE, core.asking_price - GameCore.PASS_DISCOUNT)
					pass_txt = L10n.pick("%s 过牌 → %s", "%s passes → %s", [bname, CrooksTheme.format_dollars(next_p)])
				else:
					var mname: String = L10n.player_name(core.get_player(core.merchant_id))
					if mname.is_empty():
						mname = L10n.pick("掌柜", "Dealer")
					pass_txt = L10n.pick("%s 过牌 · 退回 %s", "%s passes · Back to %s", [bname, mname])
					pass_col = CrooksTheme.BLOOD_DANGER
				match_hud.set_handoff_prompt(pass_txt, pass_col)
				world.set_mood(_net_to_world_pid(pid), "pass", 1.35)
				sfx.play("tick", -4.0)
				if is_online_match:
					net.broadcast_ai_cue("handoff_pass", _pid_str_to_int(pid), pass_txt)
				ai_cooldown = 1.30 if sp else 0.85
				return
			"USE_PEEK":
				# Stealth rule: AI PEEK must NEVER announce, flash a card, or play peek SFX to other players!
				world.set_mood(_net_to_world_pid(pid), "consider", 1.0)
				ai_cooldown = 0.85 if sp else 0.55
				return

	ai_decision_stage = 0
	ai_pending_action = {}
	match_hud.clear_handoff_prompt()

	match act["type"]:
		"SET_PRICE":
			core.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
			sfx.play("slam")
			sfx.play("box_slide")
			world.trigger_slam()
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "slam", 1.2)
			ai_price_pause_pending = true
		"USE_PEEK":
			# Stealth execution: zero card-flick VFX or peek SFX visible to other players!
			core.act_use_peek(act["player_id"])
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "consider", 0.85)
		"USE_SWAP":
			# Stealth execution: identical audio & body language to PASS_BOX so zero spoiler leaks!
			core.act_use_swap(act["player_id"])
			sfx.play("box_slide")
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "pass", 1.45)
		"BUY_BOX":
			core.act_buy_box(act["player_id"])
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "buy", 1.1)
		"PASS_BOX":
			core.act_pass_box(act["player_id"])
			sfx.play("box_slide")
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "pass", 1.45)
		"CHOOSE_SNIPE":
			core.act_choose_snipe(act["player_id"], act["target_id"])
			world.set_mood(_net_to_world_pid(str(act["player_id"])), "point", 2.4)
			world.set_mood(_net_to_world_pid(str(act["target_id"])), "shock", 2.4)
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
			var prefix := "· " if pid == core.merchant_id else ""
			tag.text = "%s%s   $%d   %s" % [prefix, p["name"], int(p["chips"]), odds]

func _try_human_social_action(kind: String) -> void:
	if _is_in_pre_match_screen() or _is_any_modal_open():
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
		_play_emote_sfx(emote_id, 0.0, _get_player_char_id(local_pid))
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
		_play_emote_sfx(emote_id, 0.0, _get_player_char_id(local_pid))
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
		if world.is_social_action_busy(_net_to_world_pid(pid)):
			continue
		candidates.append(pid)
	if candidates.is_empty():
		return

	var chosen_pid: String = str(candidates[randi() % candidates.size()])
	var chosen_p := core.get_player(chosen_pid)
	var cid: String = str(chosen_p.get("character_id", ""))
	var can_spend: bool = int(chosen_p.get("chips", 0)) >= AI_SOCIAL_MIN_CHIPS
	var wpid := _net_to_world_pid(chosen_pid)

	# Character-weighted personality emote preferences!
	var roll := randf()
	var picked := "coin_flip"
	match cid:
		"don-porky":
			if can_spend and roll < 0.44:
				picked = "smoke"
			elif roll < 0.72:
				picked = "laugh"
			elif can_spend and roll < 0.90:
				picked = "drink"
			else:
				picked = "coin_flip"
		"clucky":
			if can_spend and roll < 0.48:
				picked = "drink"
			elif roll < 0.74:
				picked = "slam_point"
			elif roll < 0.90:
				picked = "laugh"
			else:
				picked = "coin_flip"
		"madame-foxy":
			if can_spend and roll < 0.42:
				picked = "drink"
			elif roll < 0.70:
				picked = "coin_flip"
			elif can_spend and roll < 0.88:
				picked = "smoke"
			else:
				picked = "laugh"
		"deadpan-shiba":
			if can_spend and roll < 0.45:
				picked = "smoke"
			elif roll < 0.78:
				picked = "coin_flip"
			elif can_spend and roll < 0.94:
				picked = "drink"
			else:
				picked = "laugh"
		_:
			picked = "drink" if (can_spend and roll < 0.4) else "coin_flip"

	if picked == "drink":
		if core.act_drink(chosen_pid):
			_play_emote_sfx("drink", -6.5, cid)
			_sync_player_chips_visual(chosen_pid)
			match_hud.update_ledger(core)
			world.play_social_emote(wpid, "drink", 0.0)
			if is_online_match:
				net.broadcast_ai_cue("ai_emote", _pid_str_to_int(chosen_pid), "drink")
				net.broadcast_state_snapshot(_make_turn_timer_dict())
	elif picked == "smoke":
		if core.act_smoke(chosen_pid):
			_play_emote_sfx("smoke", -6.5, cid)
			_sync_player_chips_visual(chosen_pid)
			match_hud.update_ledger(core)
			world.play_social_emote(wpid, "smoke", 0.0)
			if is_online_match:
				net.broadcast_ai_cue("ai_emote", _pid_str_to_int(chosen_pid), "smoke")
				net.broadcast_state_snapshot(_make_turn_timer_dict())
	else:
		_play_emote_sfx(picked, -7.0, cid)
		world.play_social_emote(wpid, picked, 0.0)
		if is_online_match:
			net.broadcast_ai_cue("ai_emote", _pid_str_to_int(chosen_pid), picked)


func _exit_tree() -> void:
	L10n.clear_listeners()
