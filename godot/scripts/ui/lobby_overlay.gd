class_name LobbyOverlay
extends Control

## 3D Tavern Stage Multiplayer Lobby Overlay (`联机候场厅`).
## - ZERO opaque 0.84 blackout scrims or huge center modal forms!
## - Top & Bottom feathered dark-ink scrims leave the center 58%~65% completely unobstructed
##   so all 4 full-body standing 3D characters shine on the tavern stage.
## - Entry Mode (not in room): sleek bottom Noir entry dock (Create / Join, Nickname, IP/Port,
##   Connecting state + Cancel Connect button, character picker, live mic test strip, Return button).
## - Room Stage Mode (in room):
##   * Thin Top Bar: status pill, Host rule summary chip, Room Address with Streamer Mode hide/show
##     mask (`•••.•••.•••:PORT`) + 1-click Copy, and collapsible「赌桌规矩」drawer button.
##   * Lower-Center 4 Compact Seat Foot-Plates aligned cleanly below the 3D characters: portrait badge,
##     host crown, player/character name, Ready status seal, live voice RMS bar, per-peer Mute, Host Kick.
##   * Collapsible Right「赌桌规矩」Drawer (collapsed by default, slides in via Tween): 3 presets
##     (`标准酒馆` / `极速收租` / `疯狂老千`) + 6 core parameters (read-only for non-host).
##   * Bottom Action Dock: single「离开房间」button (fixes duplicate Leave bug), 4 character buttons
##     with occupied badges, compact mic test strip, and Primary CTA (Host Ready check + 3s cancellable
##     countdown / Client Ready toggle).

signal close_requested
signal host_room_requested(player_name: String, port: int, char_id: String)
signal join_room_requested(host_ip: String, port: int, player_name: String, char_id: String)
signal leave_room_requested
signal character_change_requested(char_id: String)
signal toggle_ready_requested
signal start_match_requested
signal mic_mode_changed(mode: String)
signal mic_mute_toggled(muted: bool)
signal ui_sfx(key: String)

# Wave 1 extended lobby contracts
signal cancel_connect_requested
signal start_countdown_requested
signal cancel_countdown_requested
signal rule_preset_selected(preset_id: String)
signal room_rules_updated(rules: Dictionary)
signal kick_peer_requested(peer_id: int, player_name: String)
signal peer_mute_toggled(pid: int, muted: bool)
signal copy_address_requested
signal streamer_mode_toggled(enabled: bool)

const DEFAULT_PORT := 24567
const TURN_TIMEOUT_CHOICES := [15, 20, 30, 45]

const PRESET_DEFINITIONS := {
	"standard": {
		"label": "标准酒馆",
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 20,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"blitz": {
		"label": "极速收租",
		"starting_chips": 800,
		"base_rent": 800,
		"rounds_per_night": 2,
		"turn_timeout_sec": 15,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"chaos": {
		"label": "疯狂老千",
		"starting_chips": 1500,
		"base_rent": 1200,
		"rounds_per_night": 3,
		"turn_timeout_sec": 20,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
}

## Custom etched brass vintage studio microphone icon (zero emojis!)
class _MicGlyph extends Control:
	var active := false:
		set(v):
			if active != v:
				active = v
				queue_redraw()
	var muted := false:
		set(v):
			if muted != v:
				muted = v
				queue_redraw()

	func _init(p_size := Vector2(20, 20)) -> void:
		custom_minimum_size = p_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y) / 22.0
		var col := CrooksTheme.BLOOD_DANGER if muted else (CrooksTheme.FELT_SAFE if active else CrooksTheme.BRASS_GOLD)
		var cap := Rect2(Vector2(c.x - 3.6 * s, c.y - 8.2 * s), Vector2(7.2 * s, 10.0 * s))
		draw_rect(cap, Color(col.r, col.g, col.b, 0.25), true)
		draw_rect(cap, col, false, 1.4)
		draw_arc(Vector2(c.x, c.y - 0.8 * s), 6.4 * s, 0.15, PI - 0.15, 16, col, 1.3, true)
		draw_line(Vector2(c.x, c.y + 5.6 * s), Vector2(c.x, c.y + 8.6 * s), col, 1.4, true)
		draw_line(Vector2(c.x - 4.0 * s, c.y + 8.6 * s), Vector2(c.x + 4.0 * s, c.y + 8.6 * s), col, 1.5, true)
		if muted:
			draw_line(Vector2(c.x - 8.0 * s, c.y - 7.6 * s), Vector2(c.x + 8.0 * s, c.y + 7.6 * s), CrooksTheme.BLOOD_DANGER, 1.8, true)

## Custom etched brass vintage eye glyph for Streamer Mode address toggle (zero emojis!)
class _EyeGlyph extends Control:
	var is_masked: bool = false:
		set(v):
			if is_masked != v:
				is_masked = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(18, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_HOT if is_masked else CrooksTheme.BRASS_GOLD
		var pts_top := PackedVector2Array()
		var pts_bot := PackedVector2Array()
		for i in range(9):
			var t := float(i) / 8.0
			var x := lerpf(1.5, size.x - 1.5, t)
			var arch := sin(t * PI) * 4.8
			pts_top.append(Vector2(x, c.y - arch))
			pts_bot.append(Vector2(x, c.y + arch))
		draw_polyline(pts_top, col, 1.4, true)
		draw_polyline(pts_bot, col, 1.4, true)
		draw_circle(c, 2.3, col)
		if is_masked:
			draw_line(Vector2(2.0, size.y - 2.0), Vector2(size.x - 2.0, 2.0), CrooksTheme.BLOOD_DANGER, 1.7, true)

## Segmented real-time RMS voice level meter (configurable segment count & width)
class _MicLevelMeter extends Control:
	var segs := 14
	var level := 0.0:
		set(v):
			var clamped := clampf(v, 0.0, 1.0)
			if not is_equal_approx(level, clamped):
				level = clamped
				queue_redraw()
	var muted := false:
		set(v):
			if muted != v:
				muted = v
				queue_redraw()

	func _init(p_segs := 14, p_size := Vector2(128, 14)) -> void:
		segs = maxi(4, p_segs)
		custom_minimum_size = p_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gap := 2.0
		var seg_w := maxf(2.0, (size.x - gap * float(segs - 1)) / float(segs))
		var lit := 0 if muted else int(round(level * float(segs)))
		var hi_gold := int(round(float(segs) * 0.62))
		var hi_red := int(round(float(segs) * 0.84))
		for i in range(segs):
			var x := float(i) * (seg_w + gap)
			var h := maxf(4.0, size.y - 4.0)
			var rect := Rect2(Vector2(x, 2.0), Vector2(seg_w, h))
			if i < lit:
				var col := CrooksTheme.FELT_SAFE
				if i >= hi_red:
					col = CrooksTheme.BLOOD_DANGER
				elif i >= hi_gold:
					col = CrooksTheme.BRASS_HOT
				draw_rect(rect, col, true)
			else:
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.20), true)
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.34), false, 1.0)

# Root & top/bottom stage frames
var _top_bar: PanelContainer
var _status_pill: PanelContainer
var _status_lbl: Label
var _rules_chip_btn: Button
var _addr_group: HBoxContainer
var _addr_lbl: Label
var _streamer_btn: Button
var _streamer_eye: _EyeGlyph
var _top_copy_btn: Button
var _rules_toggle_btn: Button

# Entry Mode (not in room) bottom Noir dock
var _entry_dock: PanelContainer
var _tab_host_btn: Button
var _tab_join_btn: Button
var _mode := "host"  # "host" or "join"
var _entry_char_btns: Array[Button] = []
var _nick_edit: LineEdit
var _ip_label: Label
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _entry_copy_btn: Button
var _room_action_btn: Button
var _cancel_connect_btn: Button
var _entry_back_btn: Button
var _entry_mic_icon: _MicGlyph
var _entry_mic_meter: _MicLevelMeter
var _entry_mic_mode_btn: Button
var _entry_mic_mute_btn: Button
var _entry_mic_hint_lbl: Label

# Room Stage Mode (in room) lower-center 4 seats + bottom action dock
var _room_bottom_dock: VBoxContainer
var _seats_row: HBoxContainer
var _seat_cards: Array[Dictionary] = []
var _action_dock: PanelContainer
var _room_leave_btn: Button
var _room_char_btns: Array[Button] = []
var _room_mic_icon: _MicGlyph
var _room_mic_meter: _MicLevelMeter
var _room_mic_mode_btn: Button
var _room_mic_mute_btn: Button
var _start_reason_lbl: Label
var _primary_cta_btn: Button

# Collapsible Right「赌桌规矩」Drawer
var _rules_drawer: PanelContainer
var _rules_drawer_open := false
var _rules_drawer_tw: Tween = null
var _rules_readonly_lbl: Label
var _preset_btns: Dictionary = {}  # preset_id -> Button
var _rule_val_lbls: Dictionary = {}
var _rule_step_btns: Array[Button] = []
var _rule_toggle_btns: Dictionary = {}

# Internal state
var _local_ip := "127.0.0.1"
var _selected_char_id := "deadpan-shiba"
var _in_room := false
var _is_host := false
var _is_connecting := false
var _local_pid := "p0"
var _local_ready := false
var _room_address_text := "127.0.0.1:24567"
var _streamer_mode := false
var _mic_mode := "ptt"
var _mic_muted := false
var _mic_available := true
var _mic_speaking := false
var _mic_rms := 0.0
var _countdown_seconds := 0
var _can_start := {"ok": true, "reason": ""}
var _active_preset := "standard"
var _rules: Dictionary = {}
var _current_seats: Array = []
var _muted_pids: Dictionary = {}   # int seat or String pid -> bool
var _speaker_rms: Dictionary = {}  # int seat -> float
var _copy_reset_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_rules = _default_rules_copy()
	_build_ui()
	resized.connect(_sync_rules_drawer_bounds)

func _default_rules_copy() -> Dictionary:
	return {
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 20,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	}

func _make_input_style(focused := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.86)
	sb.border_color = CrooksTheme.BRASS_HOT if focused else Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb

func _make_line_edit(default_text: String, placeholder: String, min_w: float, use_num := false) -> LineEdit:
	var le := LineEdit.new()
	le.text = default_text
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(min_w, 32)
	le.focus_mode = Control.FOCUS_ALL
	le.add_theme_font_override("font", CrooksTheme.display_num() if use_num else CrooksTheme.zh_regular())
	le.add_theme_font_size_override("font_size", 13)
	le.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	le.add_theme_color_override("font_placeholder_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.58))
	le.add_theme_stylebox_override("normal", _make_input_style(false))
	le.add_theme_stylebox_override("focus", _make_input_style(true))
	le.add_theme_stylebox_override("read_only", _make_input_style(false))
	return le

func _build_ui() -> void:
	_build_feathered_scrims()
	_build_top_bar()
	_build_entry_dock()
	_build_room_stage_docks()
	_build_rules_drawer()

	_set_mode("host", false)
	_refresh_char_buttons()
	_refresh_rules_ui()
	_refresh_mic_ui()
	_populate_default_preview_seats()
	_sync_layout_mode()

func _build_feathered_scrims() -> void:
	# Light Top & Bottom feathered ink scrims — Center 58%~65% stays 100% open to showcase the 3D standing characters!
	var top_scrim := TextureRect.new()
	top_scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_scrim.offset_bottom = 112
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tgrad := Gradient.new()
	tgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.82),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.36),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
	])
	tgrad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var tgtex := GradientTexture2D.new()
	tgtex.gradient = tgrad
	tgtex.fill_from = Vector2(0.5, 0.0)
	tgtex.fill_to = Vector2(0.5, 1.0)
	tgtex.width = 16
	tgtex.height = 96
	top_scrim.texture = tgtex
	add_child(top_scrim)

	var bot_scrim := TextureRect.new()
	bot_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_scrim.offset_top = -246
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var bgrad := Gradient.new()
	bgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.54),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.90),
	])
	bgrad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var bgtex := GradientTexture2D.new()
	bgtex.gradient = bgrad
	bgtex.fill_from = Vector2(0.5, 0.0)
	bgtex.fill_to = Vector2(0.5, 1.0)
	bgtex.width = 16
	bgtex.height = 128
	bot_scrim.texture = bgtex
	add_child(bot_scrim)

func _apply_compact_btn_style(btn: Button, accent: Color, pad_x: float = 10.0, pad_y: float = 3.0, focused := false) -> void:
	btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if focused else "normal", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("disabled", CrooksTheme.make_noir_button_style("disabled", CrooksTheme.BRASS_DIM, pad_x, pad_y))

func _make_seat_card_style(accent: Color, highlighted := false) -> StyleBoxFlat:
	var sb := CrooksTheme.make_tarot_card_style(accent, highlighted)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb

func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 18
	_top_bar.offset_right = -18
	_top_bar.offset_top = 10
	_top_bar.offset_bottom = 54
	_top_bar.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(14.0, 5.0, CrooksTheme.BRASS_GOLD, 0.78))
	add_child(_top_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(row)

	# Left: Brand title + Connection status capsule
	var title_lbl := CrooksTheme.make_label("私人牌桌", 17, CrooksTheme.BRASS_HOT, false, true)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title_lbl)

	var dia := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(8, 8))
	dia.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dia)

	_status_pill = PanelContainer.new()
	_status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	_status_lbl = CrooksTheme.make_label("联机候场 · 请建房或加入", 12, CrooksTheme.PARCHMENT, false, true)
	_status_pill.add_child(_status_lbl)
	row.add_child(_status_pill)

	# Center: Rules summary chip (visible in room, highlights when custom/non-standard)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	_rules_chip_btn = CrooksTheme.make_noir_button("标准酒馆 · $1,000 · 3轮", 12, Vector2(180, 26), CrooksTheme.BRASS_DIM)
	_apply_compact_btn_style(_rules_chip_btn, CrooksTheme.BRASS_DIM, 10.0, 2.0)
	_rules_chip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rules_chip_btn.pressed.connect(func() -> void: _set_rules_drawer_open(not _rules_drawer_open, true))
	_rules_chip_btn.visible = false
	row.add_child(_rules_chip_btn)

	# Right: Room Address + Streamer Mode mask toggle + 1-click Copy + Rules Drawer toggle
	_addr_group = HBoxContainer.new()
	_addr_group.add_theme_constant_override("separation", 6)
	_addr_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_addr_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_addr_group.visible = false
	row.add_child(_addr_group)

	var addr_pill := PanelContainer.new()
	addr_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	addr_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	addr_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	_addr_lbl = CrooksTheme.make_label("127.0.0.1:24567", 12, CrooksTheme.PARCHMENT, true, true)
	addr_pill.add_child(_addr_lbl)
	_addr_group.add_child(addr_pill)

	_streamer_btn = CrooksTheme.make_noir_button("", 12, Vector2(34, 26), CrooksTheme.BRASS_DIM)
	_apply_compact_btn_style(_streamer_btn, CrooksTheme.BRASS_DIM, 6.0, 2.0)
	_streamer_btn.tooltip_text = "主播模式：隐藏/显示房间地址"
	var eye_center := CenterContainer.new()
	eye_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eye_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streamer_eye = _EyeGlyph.new()
	eye_center.add_child(_streamer_eye)
	_streamer_btn.add_child(eye_center)
	_streamer_btn.pressed.connect(_on_streamer_toggle_pressed)
	_addr_group.add_child(_streamer_btn)

	_top_copy_btn = CrooksTheme.make_noir_button("复制地址", 12, Vector2(74, 26), CrooksTheme.BRASS_GOLD)
	_apply_compact_btn_style(_top_copy_btn, CrooksTheme.BRASS_GOLD, 8.0, 2.0)
	_top_copy_btn.pressed.connect(_on_copy_address)
	_addr_group.add_child(_top_copy_btn)

	_rules_toggle_btn = CrooksTheme.make_noir_button("赌桌规矩", 12, Vector2(82, 26), CrooksTheme.BRASS_HOT)
	_apply_compact_btn_style(_rules_toggle_btn, CrooksTheme.BRASS_HOT, 8.0, 2.0)
	_rules_toggle_btn.pressed.connect(func() -> void: _set_rules_drawer_open(not _rules_drawer_open, true))
	_addr_group.add_child(_rules_toggle_btn)

func _build_entry_dock() -> void:
	# Compact bottom Noir dock for Create / Join before entering a room (never blocks 3D characters!)
	_entry_dock = PanelContainer.new()
	_entry_dock.anchor_left = 0.5
	_entry_dock.anchor_right = 0.5
	_entry_dock.anchor_top = 1.0
	_entry_dock.anchor_bottom = 1.0
	_entry_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_entry_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_entry_dock.offset_left = -456
	_entry_dock.offset_right = 456
	_entry_dock.offset_top = -188
	_entry_dock.offset_bottom = -14
	_entry_dock.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(20.0, 14.0, CrooksTheme.BRASS_GOLD, 0.86))
	add_child(_entry_dock)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entry_dock.add_child(v)

	# Row 1: Mode Switch (Create / Join) + Character Quick Picker
	var r1 := HBoxContainer.new()
	r1.alignment = BoxContainer.ALIGNMENT_CENTER
	r1.add_theme_constant_override("separation", 8)
	r1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(r1)

	_tab_host_btn = CrooksTheme.make_noir_button("创建房间", 14, Vector2(118, 32), CrooksTheme.BRASS_HOT)
	_tab_host_btn.pressed.connect(func() -> void: _set_mode("host", true))
	r1.add_child(_tab_host_btn)

	_tab_join_btn = CrooksTheme.make_noir_button("加入房间", 14, Vector2(112, 32), CrooksTheme.BRASS_DIM)
	_tab_join_btn.pressed.connect(func() -> void: _set_mode("join", true))
	r1.add_child(_tab_join_btn)

	var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.45)
	vsep.custom_minimum_size = Vector2(1, 24)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(vsep)

	var char_cap := CrooksTheme.make_label("角色", 12, CrooksTheme.ASH_MUTED, false, false)
	char_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(char_cap)

	_entry_char_btns.clear()
	for cid in GameCore.CHARACTER_ORDER:
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var cb := CrooksTheme.make_noir_button(str(prof["name"]), 13, Vector2(92, 30), CrooksTheme.BRASS_DIM)
		cb.set_meta("_char_id", cid)
		var this_cid: String = cid
		cb.pressed.connect(func() -> void: _on_char_btn_pressed(this_cid))
		r1.add_child(cb)
		_entry_char_btns.append(cb)

	# Row 2: Connection Form (Nickname, IP, Port, Copy, Create/Join, Cancel Connect)
	var r2 := HBoxContainer.new()
	r2.alignment = BoxContainer.ALIGNMENT_CENTER
	r2.add_theme_constant_override("separation", 8)
	r2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(r2)

	var nick_lbl := CrooksTheme.make_label("昵称", 12, CrooksTheme.ASH_MUTED, false, false)
	nick_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(nick_lbl)
	_nick_edit = _make_line_edit("柴探长", "输入昵称", 124.0, false)
	r2.add_child(_nick_edit)

	_ip_label = CrooksTheme.make_label("本机地址", 12, CrooksTheme.ASH_MUTED, false, false)
	_ip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(_ip_label)
	_ip_edit = _make_line_edit("127.0.0.1", "房主 IP", 162.0, true)
	r2.add_child(_ip_edit)

	var port_lbl := CrooksTheme.make_label("端口", 12, CrooksTheme.ASH_MUTED, false, false)
	port_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(port_lbl)
	_port_edit = _make_line_edit(str(DEFAULT_PORT), "24567", 72.0, true)
	r2.add_child(_port_edit)

	_entry_copy_btn = CrooksTheme.make_noir_button("复制", 12, Vector2(64, 32), CrooksTheme.BRASS_GOLD)
	_entry_copy_btn.pressed.connect(_on_copy_address)
	r2.add_child(_entry_copy_btn)

	_room_action_btn = CrooksTheme.make_noir_button("创建房间", 14, Vector2(120, 34), CrooksTheme.FELT_SAFE)
	_room_action_btn.pressed.connect(_on_room_action_pressed)
	r2.add_child(_room_action_btn)

	_cancel_connect_btn = CrooksTheme.make_noir_button("取消连接", 14, Vector2(120, 34), CrooksTheme.BLOOD_DANGER)
	_cancel_connect_btn.visible = false
	_cancel_connect_btn.pressed.connect(_on_cancel_connect_pressed)
	r2.add_child(_cancel_connect_btn)

	# Row 3: Back to Title + Compact Live Mic Test Strip
	var r3 := HBoxContainer.new()
	r3.alignment = BoxContainer.ALIGNMENT_CENTER
	r3.add_theme_constant_override("separation", 10)
	r3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(r3)

	_entry_back_btn = CrooksTheme.make_noir_button("返回标题", 13, Vector2(138, 34), CrooksTheme.BRASS_DIM, "ESC")
	_entry_back_btn.pressed.connect(_on_back_or_leave_pressed)
	r3.add_child(_entry_back_btn)

	var vsep2 := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.40)
	vsep2.custom_minimum_size = Vector2(1, 24)
	vsep2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r3.add_child(vsep2)

	_entry_mic_icon = _MicGlyph.new(Vector2(18, 18))
	r3.add_child(_entry_mic_icon)

	_entry_mic_meter = _MicLevelMeter.new(14, Vector2(130, 14))
	r3.add_child(_entry_mic_meter)

	_entry_mic_mode_btn = CrooksTheme.make_noir_button("[V 按键]", 12, Vector2(92, 30), CrooksTheme.BRASS_GOLD)
	_entry_mic_mode_btn.pressed.connect(_on_toggle_mic_mode)
	r3.add_child(_entry_mic_mode_btn)

	_entry_mic_mute_btn = CrooksTheme.make_noir_button("静音 [M]", 12, Vector2(82, 30), CrooksTheme.BRASS_DIM)
	_entry_mic_mute_btn.pressed.connect(_on_toggle_mic_mute)
	r3.add_child(_entry_mic_mute_btn)

	_entry_mic_hint_lbl = CrooksTheme.make_label("按住 V 说话试麦", 12, CrooksTheme.ASH_MUTED, false, false)
	_entry_mic_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry_mic_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_entry_mic_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r3.add_child(_entry_mic_hint_lbl)

func _build_room_stage_docks() -> void:
	# Lower-center 4 compact seat foot-plates + Bottom Action Dock (keeps upper 60%+ 3D stage unobstructed!)
	_room_bottom_dock = VBoxContainer.new()
	_room_bottom_dock.anchor_left = 0.5
	_room_bottom_dock.anchor_right = 0.5
	_room_bottom_dock.anchor_top = 1.0
	_room_bottom_dock.anchor_bottom = 1.0
	_room_bottom_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_room_bottom_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_room_bottom_dock.offset_left = -486
	_room_bottom_dock.offset_right = 486
	_room_bottom_dock.offset_top = -172
	_room_bottom_dock.offset_bottom = -10
	_room_bottom_dock.alignment = BoxContainer.ALIGNMENT_END
	_room_bottom_dock.add_theme_constant_override("separation", 6)
	_room_bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_bottom_dock.visible = false
	add_child(_room_bottom_dock)

	# 1. 4 Compact Seat Foot-Plates
	_seats_row = HBoxContainer.new()
	_seats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_seats_row.add_theme_constant_override("separation", 10)
	_seats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_bottom_dock.add_child(_seats_row)

	_seat_cards.clear()
	for i in range(4):
		var seat_entry := _build_seat_card(i)
		_seats_row.add_child(seat_entry["card"])
		_seat_cards.append(seat_entry)

	# 2. Bottom Action Dock (Single Leave button + 4 Char buttons + Compact Mic Strip + Primary CTA)
	_action_dock = PanelContainer.new()
	_action_dock.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 5.0, CrooksTheme.BRASS_GOLD, 0.86))
	_room_bottom_dock.add_child(_action_dock)

	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_CENTER
	arow.add_theme_constant_override("separation", 8)
	arow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock.add_child(arow)

	# Left: THE ONLY Leave Room button (fixes P0 duplicate Leave button bug!)
	_room_leave_btn = CrooksTheme.make_noir_button("离开房间", 13, Vector2(122, 30), CrooksTheme.BLOOD_DANGER, "ESC")
	_apply_compact_btn_style(_room_leave_btn, CrooksTheme.BLOOD_DANGER, 10.0, 3.0)
	_room_leave_btn.pressed.connect(_on_back_or_leave_pressed)
	arow.add_child(_room_leave_btn)

	var sep_l := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.40)
	sep_l.custom_minimum_size = Vector2(1, 22)
	sep_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(sep_l)

	# Center-Left: 4 compact character switch buttons (showing occupied indicator)
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 5)
	char_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	char_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(char_row)

	_room_char_btns.clear()
	for cid in GameCore.CHARACTER_ORDER:
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var cb := CrooksTheme.make_noir_button(str(prof["name"]), 12, Vector2(70, 28), CrooksTheme.BRASS_DIM)
		_apply_compact_btn_style(cb, CrooksTheme.BRASS_DIM, 8.0, 2.0)
		cb.set_meta("_char_id", cid)
		cb.set_meta("_base_name", str(prof["name"]))
		var this_cid: String = cid
		cb.pressed.connect(func() -> void: _on_char_btn_pressed(this_cid))
		char_row.add_child(cb)
		_room_char_btns.append(cb)

	var sep_m := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.40)
	sep_m.custom_minimum_size = Vector2(1, 22)
	sep_m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(sep_m)

	# Center-Right: Compact Live Mic Strip ([V] / 自由麦 / [M])
	var mic_row := HBoxContainer.new()
	mic_row.add_theme_constant_override("separation", 5)
	mic_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(mic_row)

	_room_mic_icon = _MicGlyph.new(Vector2(16, 16))
	mic_row.add_child(_room_mic_icon)

	_room_mic_meter = _MicLevelMeter.new(8, Vector2(60, 12))
	mic_row.add_child(_room_mic_meter)

	_room_mic_mode_btn = CrooksTheme.make_noir_button("[V]", 12, Vector2(54, 26), CrooksTheme.BRASS_GOLD)
	_apply_compact_btn_style(_room_mic_mode_btn, CrooksTheme.BRASS_GOLD, 6.0, 2.0)
	_room_mic_mode_btn.tooltip_text = "切换按键说话 [V] / 自由麦"
	_room_mic_mode_btn.pressed.connect(_on_toggle_mic_mode)
	mic_row.add_child(_room_mic_mode_btn)

	_room_mic_mute_btn = CrooksTheme.make_noir_button("[M]", 12, Vector2(44, 26), CrooksTheme.BRASS_DIM)
	_apply_compact_btn_style(_room_mic_mute_btn, CrooksTheme.BRASS_DIM, 6.0, 2.0)
	_room_mic_mute_btn.tooltip_text = "麦克风静音 [M]"
	_room_mic_mute_btn.pressed.connect(_on_toggle_mic_mute)
	mic_row.add_child(_room_mic_mute_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(spacer)

	# Right: Optional Start Reason hint + Primary Action CTA
	var cta_col := VBoxContainer.new()
	cta_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_col.add_theme_constant_override("separation", 1)
	cta_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(cta_col)

	_start_reason_lbl = CrooksTheme.make_label("", 11, CrooksTheme.BRASS_GOLD, false, false)
	_start_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_start_reason_lbl.visible = false
	cta_col.add_child(_start_reason_lbl)

	_primary_cta_btn = CrooksTheme.make_noir_button("开始牌局", 14, Vector2(180, 30), CrooksTheme.FELT_SAFE)
	_apply_compact_btn_style(_primary_cta_btn, CrooksTheme.FELT_SAFE, 14.0, 3.0)
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	cta_col.add_child(_primary_cta_btn)

func _build_seat_card(seat_idx: int) -> Dictionary:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(224, 92)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_seat_card_style(CrooksTheme.BRASS_DIM, false))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 3)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(root_v)

	# Top row: Mini portrait badge + Crown/Name/Char
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top)

	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(32, 34)
	pframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = CrooksTheme.WOOD_DARK
	psb.border_color = CrooksTheme.BRASS_DIM
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(3)
	psb.set_content_margin_all(1)
	pframe.add_theme_stylebox_override("panel", psb)

	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(portrait)
	top.add_child(pframe)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.alignment = BoxContainer.ALIGNMENT_CENTER
	info_v.add_theme_constant_override("separation", 0)
	info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(info_v)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 5)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(name_row)

	var crown := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT, Vector2(13, 10))
	crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crown.visible = false
	name_row.add_child(crown)

	var name_lbl := CrooksTheme.make_label("AI 补位", 13, CrooksTheme.PARCHMENT, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_lbl)

	var char_lbl := CrooksTheme.make_label("SEAT %d" % [seat_idx + 1], 11, CrooksTheme.ASH_MUTED, false, false)
	char_lbl.clip_text = true
	info_v.add_child(char_lbl)

	# Middle row: Ready status seal + Live Voice RMS bar
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 6)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(mid)

	var badge_pill := PanelContainer.new()
	badge_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	var badge_lbl := CrooksTheme.make_label("AI 补位", 10, CrooksTheme.ASH_MUTED, false, true)
	badge_pill.add_child(badge_lbl)
	mid.add_child(badge_pill)

	var voice_bar := _MicLevelMeter.new(10, Vector2(86, 11))
	voice_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(voice_bar)

	# Bottom row: Per-peer Mute & Host Kick buttons (compact, only on non-self humans)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 5)
	act_row.custom_minimum_size = Vector2(0, 22)
	act_row.alignment = BoxContainer.ALIGNMENT_END
	act_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(act_row)

	var seat_tag := CrooksTheme.make_label("SEAT %d" % [seat_idx + 1], 10, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72), true, true)
	seat_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seat_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	act_row.add_child(seat_tag)

	var mute_btn := CrooksTheme.make_noir_button("静音", 11, Vector2(52, 22), CrooksTheme.BRASS_DIM)
	_apply_compact_btn_style(mute_btn, CrooksTheme.BRASS_DIM, 6.0, 1.0)
	mute_btn.visible = false
	var this_seat := seat_idx
	mute_btn.pressed.connect(func() -> void: _on_seat_mute_pressed(this_seat))
	act_row.add_child(mute_btn)

	var kick_btn := CrooksTheme.make_noir_button("踢出", 11, Vector2(48, 22), CrooksTheme.BLOOD_DANGER)
	_apply_compact_btn_style(kick_btn, CrooksTheme.BLOOD_DANGER, 6.0, 1.0)
	kick_btn.visible = false
	kick_btn.pressed.connect(func() -> void: _on_seat_kick_pressed(this_seat))
	act_row.add_child(kick_btn)

	return {
		"seat_idx": seat_idx,
		"card": card,
		"crown": crown,
		"pframe": pframe,
		"portrait": portrait,
		"name_lbl": name_lbl,
		"char_lbl": char_lbl,
		"badge_pill": badge_pill,
		"badge_lbl": badge_lbl,
		"voice_bar": voice_bar,
		"mute_btn": mute_btn,
		"kick_btn": kick_btn,
		"peer_id": 0,
		"pid": "p%d" % seat_idx,
		"player_name": "",
	}

func _build_rules_drawer() -> void:
	# Right collapsible「赌桌规矩」drawer anchored strictly in the safe vertical band between _top_bar and _room_bottom_dock!
	_rules_drawer = PanelContainer.new()
	_rules_drawer.anchor_left = 1.0
	_rules_drawer.anchor_right = 1.0
	_rules_drawer.anchor_top = 0.0
	_rules_drawer.anchor_bottom = 1.0
	_rules_drawer.offset_left = -326
	_rules_drawer.offset_right = -16
	_rules_drawer.offset_top = 74
	_rules_drawer.offset_bottom = -268
	_rules_drawer.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(14.0, 10.0, CrooksTheme.BRASS_GOLD, 0.92))
	_rules_drawer.visible = false
	add_child(_rules_drawer)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(280, 60)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rules_drawer.add_child(scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 7)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(v)

	# Drawer header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hdr)

	var title := CrooksTheme.make_label("赌桌规矩", 16, CrooksTheme.BRASS_HOT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_rules_readonly_lbl = CrooksTheme.make_label("只读", 11, CrooksTheme.ASH_MUTED, false, false)
	_rules_readonly_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_rules_readonly_lbl)

	var close_btn := CrooksTheme.make_noir_button("收起", 11, Vector2(48, 24), CrooksTheme.BRASS_DIM)
	_apply_compact_btn_style(close_btn, CrooksTheme.BRASS_DIM, 6.0, 2.0)
	close_btn.pressed.connect(func() -> void: _set_rules_drawer_open(false, true))
	hdr.add_child(close_btn)

	var rule_line := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 268.0, 1.0, true, true, 0.50)
	rule_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rule_line)

	# 3 Preset Buttons
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 5)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(p_row)

	_preset_btns.clear()
	for pid_key in ["standard", "blitz", "chaos"]:
		var pinfo: Dictionary = PRESET_DEFINITIONS[pid_key]
		var pb := CrooksTheme.make_noir_button(str(pinfo["label"]), 12, Vector2(80, 26), CrooksTheme.BRASS_DIM)
		_apply_compact_btn_style(pb, CrooksTheme.BRASS_DIM, 6.0, 2.0)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var this_pid: String = pid_key
		pb.pressed.connect(func() -> void: _on_preset_pressed(this_pid))
		p_row.add_child(pb)
		_preset_btns[pid_key] = pb

	# Core parameter steppers & toggles
	_rule_val_lbls.clear()
	_rule_step_btns.clear()
	_rule_toggle_btns.clear()

	v.add_child(_build_stepper_row("初始筹码", "starting_chips", -100, 100))
	v.add_child(_build_stepper_row("基础房租", "base_rent", -100, 100))
	v.add_child(_build_stepper_row("每夜轮数", "rounds_per_night", -1, 1))
	v.add_child(_build_stepper_row("回合限时", "turn_timeout_sec", -1, 1))
	v.add_child(_build_toggle_row("老千牌开关", "cheat_cards_enabled"))
	v.add_child(_build_toggle_row("死亡观众语音隔离", "spectator_voice_isolation"))

func _build_stepper_row(label_text: String, key: String, dec_step: int, inc_step: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := CrooksTheme.make_label(label_text, 12, CrooksTheme.PARCHMENT, false, false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var minus_btn := CrooksTheme.make_noir_button("-", 13, Vector2(28, 24), CrooksTheme.BRASS_DIM)
	minus_btn.add_theme_font_override("font", CrooksTheme.display_num())
	_apply_compact_btn_style(minus_btn, CrooksTheme.BRASS_DIM, 4.0, 1.0)
	minus_btn.pressed.connect(func() -> void: _step_rule_value(key, dec_step))
	row.add_child(minus_btn)
	_rule_step_btns.append(minus_btn)

	var val_lbl := CrooksTheme.make_label("", 12, CrooksTheme.BRASS_HOT, true, true)
	val_lbl.custom_minimum_size = Vector2(64, 24)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val_lbl)
	_rule_val_lbls[key] = val_lbl

	var plus_btn := CrooksTheme.make_noir_button("+", 13, Vector2(28, 24), CrooksTheme.BRASS_DIM)
	plus_btn.add_theme_font_override("font", CrooksTheme.display_num())
	_apply_compact_btn_style(plus_btn, CrooksTheme.BRASS_DIM, 4.0, 1.0)
	plus_btn.pressed.connect(func() -> void: _step_rule_value(key, inc_step))
	row.add_child(plus_btn)
	_rule_step_btns.append(plus_btn)

	return row

func _build_toggle_row(label_text: String, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := CrooksTheme.make_label(label_text, 12, CrooksTheme.PARCHMENT, false, false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var tbtn := CrooksTheme.make_noir_button("开启", 12, Vector2(80, 24), CrooksTheme.FELT_SAFE)
	_apply_compact_btn_style(tbtn, CrooksTheme.FELT_SAFE, 8.0, 1.0)
	tbtn.pressed.connect(func() -> void: _toggle_rule_bool(key))
	row.add_child(tbtn)
	_rule_toggle_btns[key] = tbtn

	return row

func _sync_rules_drawer_bounds() -> void:
	if _rules_drawer == null:
		return
	var vp_h: float = size.y
	if vp_h <= 10.0:
		vp_h = get_viewport_rect().size.y
	if vp_h <= 10.0:
		return
	var safe_top: float = 74.0
	if _top_bar != null and _top_bar.size.y > 0.0:
		safe_top = maxf(safe_top, _top_bar.get_rect().end.y + 8.0)
	var safe_bot_y: float = vp_h - 268.0
	if _room_bottom_dock != null and _room_bottom_dock.visible and _room_bottom_dock.size.y > 0.0:
		safe_bot_y = minf(safe_bot_y, _room_bottom_dock.get_rect().position.y - 8.0)
	safe_bot_y = maxf(safe_top + 120.0, safe_bot_y)
	_rules_drawer.offset_top = safe_top
	_rules_drawer.offset_bottom = safe_bot_y - vp_h

func _set_rules_drawer_open(open: bool, animate := true) -> void:
	if not _in_room and open:
		return
	_rules_drawer_open = open
	if open:
		_sync_rules_drawer_bounds()
	if animate:
		ui_sfx.emit("click")
	if _rules_drawer_tw != null and _rules_drawer_tw.is_valid():
		_rules_drawer_tw.kill()

	var open_l := -326.0
	var open_r := -16.0
	var closed_l := 16.0
	var closed_r := 326.0

	if not animate or not is_inside_tree():
		_rules_drawer.visible = open
		_rules_drawer.offset_left = open_l if open else closed_l
		_rules_drawer.offset_right = open_r if open else closed_r
		_rules_drawer.modulate.a = 1.0 if open else 0.0
		return

	if open:
		_rules_drawer.visible = true
		_rules_drawer.offset_left = closed_l
		_rules_drawer.offset_right = closed_r
		_rules_drawer.modulate.a = 0.0
		_rules_drawer_tw = create_tween().set_parallel(true)
		_rules_drawer_tw.tween_property(_rules_drawer, "offset_left", open_l, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_rules_drawer_tw.tween_property(_rules_drawer, "offset_right", open_r, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_rules_drawer_tw.tween_property(_rules_drawer, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		if not _rules_drawer.visible:
			return
		_rules_drawer_tw = create_tween().set_parallel(true)
		_rules_drawer_tw.tween_property(_rules_drawer, "offset_left", closed_l, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_rules_drawer_tw.tween_property(_rules_drawer, "offset_right", closed_r, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_rules_drawer_tw.tween_property(_rules_drawer, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_rules_drawer_tw.chain().tween_callback(func() -> void:
			_rules_drawer.visible = false
		)

func _sync_layout_mode() -> void:
	_entry_dock.visible = not _in_room
	_room_bottom_dock.visible = _in_room
	_rules_chip_btn.visible = _in_room
	_addr_group.visible = _in_room
	if not _in_room:
		_set_rules_drawer_open(false, false)
	_refresh_connecting_ui()
	_refresh_address_display()
	_refresh_rules_ui()
	_refresh_primary_cta()
	_sync_rules_drawer_bounds()

func _refresh_connecting_ui() -> void:
	var connecting := (not _in_room) and _is_connecting
	_tab_host_btn.disabled = connecting
	_tab_join_btn.disabled = connecting
	_nick_edit.editable = not connecting
	_port_edit.editable = not connecting
	_ip_edit.editable = (not connecting) and (_mode == "join")
	_room_action_btn.visible = not connecting
	_cancel_connect_btn.visible = connecting
	for b in _entry_char_btns:
		b.disabled = connecting

func _set_mode(new_mode: String, play_sfx := false) -> void:
	if _in_room:
		return
	_mode = new_mode
	if play_sfx:
		ui_sfx.emit("click")
	var is_h := (_mode == "host")
	_tab_host_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if is_h else "normal", CrooksTheme.BRASS_HOT if is_h else CrooksTheme.BRASS_DIM, 14.0, 6.0))
	_tab_join_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if not is_h else "normal", CrooksTheme.BRASS_HOT if not is_h else CrooksTheme.BRASS_DIM, 14.0, 6.0))

	_ip_label.text = "本机地址" if is_h else "房主 IP"
	_ip_edit.editable = (not is_h) and (not _is_connecting)
	if is_h:
		_ip_edit.text = _local_ip
		_entry_copy_btn.visible = true
		_room_action_btn.text = "创建房间"
	else:
		if _ip_edit.text.is_empty() or _ip_edit.text == _local_ip:
			_ip_edit.text = "127.0.0.1"
		_entry_copy_btn.visible = false
		_room_action_btn.text = "加入房间"

func _on_char_btn_pressed(cid: String) -> void:
	ui_sfx.emit("click")
	_selected_char_id = cid
	_refresh_char_buttons()
	if not _in_room:
		_populate_default_preview_seats()
	character_change_requested.emit(cid)

func _get_occupied_chars_by_others() -> Dictionary:
	var occ: Dictionary = {}
	if not _in_room:
		return occ
	for s in _current_seats:
		if not bool(s.get("is_human", false)):
			continue
		var pid_s := str(s.get("pid", ""))
		if pid_s == _local_pid:
			continue
		var cid := str(s.get("char_id", ""))
		if not cid.is_empty():
			occ[cid] = str(s.get("name", "牌友"))
	return occ

func _refresh_char_buttons() -> void:
	for b in _entry_char_btns:
		var cid: String = str(b.get_meta("_char_id"))
		var sel := (cid == _selected_char_id)
		var acc := CrooksTheme.BRASS_HOT if sel else CrooksTheme.BRASS_DIM
		b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if sel else "normal", acc, 10.0, 4.0))
		b.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else CrooksTheme.ASH_MUTED)

	var occ := _get_occupied_chars_by_others()
	for b in _room_char_btns:
		var cid: String = str(b.get_meta("_char_id"))
		var base_name: String = str(b.get_meta("_base_name"))
		var sel := (cid == _selected_char_id)
		var taken := occ.has(cid)
		if sel:
			b.text = base_name
			b.tooltip_text = "当前已选：%s" % base_name
			b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BRASS_HOT, 8.0, 4.0))
			b.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
		elif taken:
			b.text = "%s·占" % base_name.substr(0, 2)
			b.tooltip_text = "%s 已被 %s 占用" % [base_name, str(occ[cid])]
			b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("disabled", CrooksTheme.BRASS_DIM, 6.0, 4.0))
			b.add_theme_color_override("font_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.52))
		else:
			b.text = base_name
			b.tooltip_text = "切换为 %s" % base_name
			b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_DIM, 8.0, 4.0))
			b.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)

func _mask_address(addr: String) -> String:
	var parts := addr.split(":")
	if parts.size() >= 2:
		return "•••.•••.•••:%s" % parts[parts.size() - 1]
	return "•••.•••.•••:%d" % DEFAULT_PORT

func _refresh_address_display() -> void:
	if _addr_lbl == null:
		return
	var raw_addr := _room_address_text if not _room_address_text.is_empty() else ("%s:%d" % [_local_ip, _parse_port()])
	_addr_lbl.text = _mask_address(raw_addr) if _streamer_mode else raw_addr
	_addr_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED if _streamer_mode else CrooksTheme.PARCHMENT)
	if _streamer_eye != null:
		_streamer_eye.is_masked = _streamer_mode
	if _streamer_btn != null:
		_apply_compact_btn_style(_streamer_btn, CrooksTheme.BRASS_HOT if _streamer_mode else CrooksTheme.BRASS_DIM, 6.0, 2.0, _streamer_mode)

func _on_streamer_toggle_pressed() -> void:
	ui_sfx.emit("click")
	_streamer_mode = not _streamer_mode
	_refresh_address_display()
	streamer_mode_toggled.emit(_streamer_mode)

func _on_copy_address() -> void:
	ui_sfx.emit("click")
	var port := _parse_port()
	var addr := _room_address_text if _in_room else "%s:%d" % [_local_ip, port]
	DisplayServer.clipboard_set(addr)
	copy_address_requested.emit()
	var btn := _top_copy_btn if _in_room else _entry_copy_btn
	var orig := "复制地址" if _in_room else "复制"
	btn.text = "已复制!"
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.6)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(btn):
				btn.text = orig
		)

func _parse_port() -> int:
	var p := int(_port_edit.text.strip_edges())
	if p < 1024 or p > 65535:
		p = DEFAULT_PORT
	return p

func _on_room_action_pressed() -> void:
	ui_sfx.emit("click")
	if _in_room:
		return
	var nick := _nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = str(GameCore.CHARACTERS.get(_selected_char_id, {}).get("name", "赌客"))
	var port := _parse_port()
	if _mode == "host":
		host_room_requested.emit(nick, port, _selected_char_id)
	else:
		var ip := _ip_edit.text.strip_edges()
		if ip.is_empty():
			ip = "127.0.0.1"
		_is_connecting = true
		set_connection_state("connecting", "正在连接 %s:%d…" % [ip, port])
		join_room_requested.emit(ip, port, nick, _selected_char_id)

func _on_cancel_connect_pressed() -> void:
	ui_sfx.emit("click")
	_is_connecting = false
	_refresh_connecting_ui()
	set_connection_state("offline", "已取消连接")
	cancel_connect_requested.emit()

func _on_back_or_leave_pressed() -> void:
	ui_sfx.emit("click")
	if _in_room:
		leave_room_requested.emit()
	else:
		if _is_connecting:
			_is_connecting = false
			cancel_connect_requested.emit()
		close_requested.emit()

func _on_primary_cta_pressed() -> void:
	ui_sfx.emit("click")
	if not _in_room:
		return
	if _is_host:
		if _countdown_seconds > 0:
			cancel_countdown_requested.emit()
		else:
			start_countdown_requested.emit()
	else:
		toggle_ready_requested.emit()

func _on_preset_pressed(preset_id: String) -> void:
	if not _is_host or not PRESET_DEFINITIONS.has(preset_id):
		return
	ui_sfx.emit("click")
	_active_preset = preset_id
	var p: Dictionary = PRESET_DEFINITIONS[preset_id]
	for k in ["starting_chips", "base_rent", "rounds_per_night", "turn_timeout_sec", "cheat_cards_enabled", "spectator_voice_isolation"]:
		_rules[k] = p[k]
	_refresh_rules_ui()
	rule_preset_selected.emit(preset_id)

func _step_rule_value(key: String, delta: int) -> void:
	if not _is_host:
		return
	ui_sfx.emit("click")
	match key:
		"starting_chips":
			_rules[key] = clampi(int(_rules.get(key, 1000)) + delta, 500, 3000)
		"base_rent":
			_rules[key] = clampi(int(_rules.get(key, 1000)) + delta, 500, 2500)
		"rounds_per_night":
			_rules[key] = clampi(int(_rules.get(key, 3)) + delta, 2, 5)
		"turn_timeout_sec":
			var cur := int(_rules.get(key, 20))
			var idx := TURN_TIMEOUT_CHOICES.find(cur)
			if idx < 0:
				idx = 1
			idx = clampi(idx + delta, 0, TURN_TIMEOUT_CHOICES.size() - 1)
			_rules[key] = TURN_TIMEOUT_CHOICES[idx]
	_active_preset = _detect_matching_preset()
	_refresh_rules_ui()
	room_rules_updated.emit(_rules.duplicate(true))

func _toggle_rule_bool(key: String) -> void:
	if not _is_host:
		return
	ui_sfx.emit("click")
	_rules[key] = not bool(_rules.get(key, false))
	_active_preset = _detect_matching_preset()
	_refresh_rules_ui()
	room_rules_updated.emit(_rules.duplicate(true))

func _detect_matching_preset() -> String:
	for pid_key in ["standard", "blitz", "chaos"]:
		var p: Dictionary = PRESET_DEFINITIONS[pid_key]
		var same := true
		for k in ["starting_chips", "base_rent", "rounds_per_night", "turn_timeout_sec", "cheat_cards_enabled", "spectator_voice_isolation"]:
			if _rules.get(k) != p[k]:
				same = false
				break
		if same:
			return pid_key
	return "custom"

func _refresh_rules_ui() -> void:
	if _rules_chip_btn == null:
		return
	var chips := int(_rules.get("starting_chips", 1000))
	var rent := int(_rules.get("base_rent", 1000))
	var rounds := int(_rules.get("rounds_per_night", 3))
	var timeout_s := int(_rules.get("turn_timeout_sec", 20))
	var cheat_on := bool(_rules.get("cheat_cards_enabled", true))
	var spec_iso := bool(_rules.get("spectator_voice_isolation", false))

	var is_custom := (_active_preset != "standard")
	var preset_name := "自定义规矩"
	if PRESET_DEFINITIONS.has(_active_preset):
		preset_name = str(PRESET_DEFINITIONS[_active_preset]["label"])

	var chip_txt := "%s · %s · 租%s · %d轮" % [
		preset_name,
		CrooksTheme.format_dollars(chips),
		CrooksTheme.format_dollars(rent),
		rounds,
	]
	if not cheat_on:
		chip_txt += " · 无千术"
	if spec_iso:
		chip_txt += " · 观众隔离"
	_rules_chip_btn.text = chip_txt
	var chip_acc := CrooksTheme.BRASS_HOT if is_custom else CrooksTheme.BRASS_DIM
	_apply_compact_btn_style(_rules_chip_btn, chip_acc, 10.0, 2.0, is_custom)
	_rules_chip_btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if is_custom else CrooksTheme.PARCHMENT)

	if _rules_toggle_btn != null:
		_rules_toggle_btn.text = "赌桌规矩" if _is_host else "查看规矩"
		_apply_compact_btn_style(_rules_toggle_btn, CrooksTheme.BRASS_HOT if _is_host else CrooksTheme.BRASS_DIM, 8.0, 2.0, false)

	if _rules_readonly_lbl != null:
		_rules_readonly_lbl.visible = not _is_host
		_rules_readonly_lbl.text = "仅房主可改"

	for pid_key in _preset_btns.keys():
		var pb: Button = _preset_btns[pid_key]
		var sel: bool = str(pid_key) == _active_preset
		pb.disabled = not _is_host
		pb.add_theme_stylebox_override(
			"normal",
			CrooksTheme.make_noir_button_style("focus" if sel else "normal", CrooksTheme.BRASS_HOT if sel else CrooksTheme.BRASS_DIM, 8.0, 4.0)
		)
		pb.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else CrooksTheme.PARCHMENT)

	if _rule_val_lbls.has("starting_chips"):
		_rule_val_lbls["starting_chips"].text = CrooksTheme.format_dollars(chips)
	if _rule_val_lbls.has("base_rent"):
		_rule_val_lbls["base_rent"].text = CrooksTheme.format_dollars(rent)
	if _rule_val_lbls.has("rounds_per_night"):
		_rule_val_lbls["rounds_per_night"].text = "%d 轮" % rounds
	if _rule_val_lbls.has("turn_timeout_sec"):
		_rule_val_lbls["turn_timeout_sec"].text = "%ds" % timeout_s

	for sb in _rule_step_btns:
		sb.disabled = not _is_host

	for k in _rule_toggle_btns.keys():
		var tb: Button = _rule_toggle_btns[k]
		var on := bool(_rules.get(k, false))
		tb.disabled = not _is_host
		tb.text = "开启" if on else "关闭"
		var acc := CrooksTheme.FELT_SAFE if on else CrooksTheme.BRASS_DIM
		tb.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if on else "normal", acc, 10.0, 3.0))
		tb.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE if on else CrooksTheme.ASH_MUTED)

func _refresh_primary_cta() -> void:
	if _primary_cta_btn == null:
		return
	if not _in_room:
		_primary_cta_btn.disabled = true
		_start_reason_lbl.visible = false
		return

	if _is_host:
		if _countdown_seconds > 0:
			_primary_cta_btn.disabled = false
			_primary_cta_btn.text = "即将开局 %d…（点击取消）" % _countdown_seconds
			_apply_compact_btn_style(_primary_cta_btn, CrooksTheme.BLOOD_DANGER, 12.0, 3.0, true)
			_primary_cta_btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
			_start_reason_lbl.visible = false
		else:
			var can_ok := bool(_can_start.get("ok", true))
			var reason := str(_can_start.get("reason", ""))
			_primary_cta_btn.disabled = not can_ok
			_primary_cta_btn.text = "开始牌局"
			var acc := CrooksTheme.FELT_SAFE if can_ok else CrooksTheme.BRASS_DIM
			_apply_compact_btn_style(_primary_cta_btn, acc, 14.0, 3.0, false)
			_primary_cta_btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if can_ok else CrooksTheme.ASH_MUTED)
			_start_reason_lbl.visible = (not can_ok) and (not reason.is_empty())
			_start_reason_lbl.text = reason
	else:
		_primary_cta_btn.disabled = false
		_start_reason_lbl.visible = _countdown_seconds > 0
		if _countdown_seconds > 0:
			_start_reason_lbl.text = "房主即将发牌：%d…" % _countdown_seconds
		if _local_ready:
			_primary_cta_btn.text = "已准备（取消）"
			_apply_compact_btn_style(_primary_cta_btn, CrooksTheme.BRASS_GOLD, 12.0, 3.0, true)
			_primary_cta_btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
		else:
			_primary_cta_btn.text = "准备就绪"
			_apply_compact_btn_style(_primary_cta_btn, CrooksTheme.FELT_SAFE, 14.0, 3.0, false)
			_primary_cta_btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)

func _on_seat_mute_pressed(seat_idx: int) -> void:
	if seat_idx < 0 or seat_idx >= _seat_cards.size():
		return
	ui_sfx.emit("click")
	var entry: Dictionary = _seat_cards[seat_idx]
	var cur := _is_seat_muted(seat_idx, str(entry.get("pid", "")), int(entry.get("peer_id", 0)))
	var next := not cur
	_muted_pids[seat_idx] = next
	_refresh_seat_audio_controls(seat_idx)
	peer_mute_toggled.emit(seat_idx, next)

func _on_seat_kick_pressed(seat_idx: int) -> void:
	if not _is_host or seat_idx < 0 or seat_idx >= _seat_cards.size():
		return
	ui_sfx.emit("click")
	var entry: Dictionary = _seat_cards[seat_idx]
	var peer_id := int(entry.get("peer_id", 0))
	var pname := str(entry.get("player_name", ""))
	if peer_id > 1:
		kick_peer_requested.emit(peer_id, pname)

func _is_seat_muted(seat_idx: int, pid_str: String, peer_id: int) -> bool:
	if bool(_muted_pids.get(seat_idx, false)):
		return true
	if not pid_str.is_empty() and bool(_muted_pids.get(pid_str, false)):
		return true
	if peer_id > 3 and bool(_muted_pids.get(peer_id, false)):
		return true
	return false

func _refresh_seat_audio_controls(seat_idx: int) -> void:
	if seat_idx < 0 or seat_idx >= _seat_cards.size():
		return
	var entry: Dictionary = _seat_cards[seat_idx]
	var pid_str := str(entry.get("pid", ""))
	var peer_id := int(entry.get("peer_id", 0))
	var muted := _is_seat_muted(seat_idx, pid_str, peer_id)
	var mute_btn: Button = entry["mute_btn"]
	var vbar: _MicLevelMeter = entry["voice_bar"]
	vbar.muted = muted
	mute_btn.text = "已静音" if muted else "静音"
	var acc := CrooksTheme.BLOOD_DANGER if muted else CrooksTheme.BRASS_DIM
	mute_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if muted else "normal", acc, 8.0, 2.0))
	mute_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if muted else CrooksTheme.PARCHMENT)

func _on_toggle_mic_mode() -> void:
	ui_sfx.emit("click")
	_mic_mode = "open" if _mic_mode == "ptt" else "ptt"
	_refresh_mic_ui()
	mic_mode_changed.emit(_mic_mode)

func _on_toggle_mic_mute() -> void:
	ui_sfx.emit("click")
	_mic_muted = not _mic_muted
	_refresh_mic_ui()
	mic_mute_toggled.emit(_mic_muted)

func _refresh_mic_ui() -> void:
	var is_ptt := (_mic_mode == "ptt")
	var mode_acc := CrooksTheme.BRASS_GOLD if is_ptt else CrooksTheme.FELT_SAFE
	var mute_acc := CrooksTheme.BLOOD_DANGER if _mic_muted else CrooksTheme.BRASS_DIM

	_entry_mic_mode_btn.text = "[V 按键]" if is_ptt else "[自由麦]"
	_entry_mic_mode_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", mode_acc, 10.0, 4.0))
	_entry_mic_mute_btn.text = "已静音" if _mic_muted else "静音 [M]"
	_entry_mic_mute_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if _mic_muted else "normal", mute_acc, 10.0, 4.0))
	_entry_mic_icon.muted = _mic_muted
	_entry_mic_icon.active = _mic_speaking and not _mic_muted
	_entry_mic_meter.muted = _mic_muted
	_entry_mic_meter.level = _mic_rms

	_room_mic_mode_btn.text = "[V]" if is_ptt else "自由麦"
	_room_mic_mode_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", mode_acc, 8.0, 4.0))
	_room_mic_mute_btn.text = "闭麦" if _mic_muted else "[M]"
	_room_mic_mute_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if _mic_muted else "normal", mute_acc, 8.0, 4.0))
	_room_mic_icon.muted = _mic_muted
	_room_mic_icon.active = _mic_speaking and not _mic_muted
	_room_mic_meter.muted = _mic_muted
	_room_mic_meter.level = _mic_rms

	if not _mic_available:
		_entry_mic_hint_lbl.text = "未检测到麦克风（仅收听）"
		_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
	elif _mic_muted:
		_entry_mic_hint_lbl.text = "麦克风已静音"
		_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	elif _mic_speaking:
		_entry_mic_hint_lbl.text = "正在拾音传输…"
		_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
	elif is_ptt:
		_entry_mic_hint_lbl.text = "按住 V 说话试麦"
		_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	else:
		_entry_mic_hint_lbl.text = "自由麦监听中"
		_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)

## Fixes P0 duplicate preview character bug: strictly excludes player's chosen char_id for seats 1..3!
func _populate_default_preview_seats() -> void:
	var remaining: Array[String] = []
	for c in GameCore.CHARACTER_ORDER:
		if c != _selected_char_id:
			remaining.append(c)

	var preview: Array = []
	for i in range(4):
		var cid: String = _selected_char_id if i == 0 else remaining[(i - 1) % remaining.size()]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		preview.append({
			"seat": i,
			"pid": "p%d" % i,
			"peer_id": 1 if i == 0 else 0,
			"name": (_nick_edit.text.strip_edges() if not _nick_edit.text.strip_edges().is_empty() else str(prof["name"])) if i == 0 else "AI 补位",
			"char_id": cid,
			"is_human": (i == 0),
			"ready": (i == 0),
			"is_host": (i == 0),
		})
	update_seats(preview)

func _resolve_seat_index(pid: Variant) -> int:
	if pid is String:
		var s_pid: String = str(pid)
		for i in range(_seat_cards.size()):
			if str(_seat_cards[i].get("pid", "")) == s_pid:
				return i
		if s_pid.begins_with("p"):
			var parsed := int(s_pid.substr(1))
			if parsed >= 0 and parsed < _seat_cards.size():
				return parsed
		return -1
	var int_pid := int(pid)
	if int_pid >= 0 and int_pid < _seat_cards.size():
		return int_pid
	for i in range(_seat_cards.size()):
		if int(_seat_cards[i].get("peer_id", 0)) == int_pid:
			return i
	return -1

# --- Public API ---

func show_overlay(local_ip: String, char_id: String, animate := true) -> void:
	_local_ip = local_ip if not local_ip.is_empty() else "127.0.0.1"
	_selected_char_id = char_id if GameCore.CHARACTERS.has(char_id) else "deadpan-shiba"
	if _nick_edit.text.strip_edges().is_empty():
		_nick_edit.text = str(GameCore.CHARACTERS[_selected_char_id]["name"])
	if not _in_room:
		_set_mode(_mode, false)
		_populate_default_preview_seats()
	_refresh_char_buttons()
	_refresh_mic_ui()
	_sync_layout_mode()

	var target_dock: Control = _room_bottom_dock if _in_room else _entry_dock
	if animate:
		CrooksTheme.animate_overlay(self, true, target_dock, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	if _in_room:
		if not _primary_cta_btn.disabled:
			_primary_cta_btn.grab_focus()
		else:
			_room_leave_btn.grab_focus()
	else:
		if _cancel_connect_btn.visible:
			_cancel_connect_btn.grab_focus()
		else:
			_room_action_btn.grab_focus()

func hide_overlay(animate := true) -> void:
	_set_rules_drawer_open(false, false)
	var target_dock: Control = _room_bottom_dock if _in_room else _entry_dock
	if animate and visible:
		CrooksTheme.animate_overlay(self, false, target_dock, 10.0)
	else:
		visible = false

func set_connection_state(state: String, detail: String = "") -> void:
	var txt := detail if not detail.is_empty() else state
	var col := CrooksTheme.BRASS_DIM
	match state:
		"hosting":
			_is_connecting = false
			txt = "房主候场 · 等待牌友" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_GOLD
		"connected":
			_is_connecting = false
			txt = "已加入私人牌桌" if detail.is_empty() else detail
			col = CrooksTheme.FELT_SAFE
		"connecting":
			_is_connecting = true
			txt = "连接中…" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_HOT
		"error", "disconnected":
			_is_connecting = false
			txt = "连接已断开" if detail.is_empty() else detail
			col = CrooksTheme.BLOOD_DANGER
		_:
			_is_connecting = false
			txt = "联机候场 · 请建房或加入" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_DIM
	_status_lbl.text = txt
	_status_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if col == CrooksTheme.BLOOD_DANGER else col)
	_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(col))
	_refresh_connecting_ui()

func set_room_info(is_in_room: bool, is_host: bool, address_text: String, local_pid: String = "p0") -> void:
	_in_room = is_in_room
	_is_host = is_host
	_local_pid = local_pid if not local_pid.is_empty() else "p0"
	_room_address_text = address_text
	if is_in_room:
		_is_connecting = false
	else:
		_local_ready = false
		_countdown_seconds = 0
		_can_start = {"ok": true, "reason": ""}
		_set_mode(_mode, false)
		_populate_default_preview_seats()

	_sync_layout_mode()
	if visible:
		if _in_room:
			if not _primary_cta_btn.disabled:
				_primary_cta_btn.grab_focus()
			else:
				_room_leave_btn.grab_focus()
		else:
			_room_action_btn.grab_focus()

## Unified room snapshot synchronizer (compatible with both legacy keys and Wave 1 rules/preset/countdown/can_start)
func sync_room_state(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	if snapshot.has("in_room") or snapshot.has("is_in_room"):
		var in_r := bool(snapshot.get("in_room", snapshot.get("is_in_room", _in_room)))
		var is_h := bool(snapshot.get("is_host", _is_host))
		var addr := str(snapshot.get("address", snapshot.get("room_address", _room_address_text)))
		var lpid := str(snapshot.get("local_pid", _local_pid))
		set_room_info(in_r, is_h, addr, lpid)
	elif snapshot.has("is_host"):
		_is_host = bool(snapshot["is_host"])
		if snapshot.has("local_pid"):
			_local_pid = str(snapshot["local_pid"])
		if snapshot.has("address") or snapshot.has("room_address"):
			_room_address_text = str(snapshot.get("address", snapshot.get("room_address", _room_address_text)))

	if snapshot.has("connection_state"):
		set_connection_state(str(snapshot["connection_state"]), str(snapshot.get("detail", "")))

	if snapshot.has("rules") and snapshot["rules"] is Dictionary:
		var incoming_rules: Dictionary = snapshot["rules"]
		for k in incoming_rules.keys():
			_rules[k] = incoming_rules[k]

	if snapshot.has("preset"):
		_active_preset = str(snapshot["preset"])
	elif snapshot.has("rules"):
		_active_preset = _detect_matching_preset()

	if snapshot.has("can_start") and snapshot["can_start"] is Dictionary:
		_can_start = snapshot["can_start"]

	if snapshot.has("countdown"):
		_countdown_seconds = maxi(0, int(snapshot["countdown"]))

	if snapshot.has("seats") and snapshot["seats"] is Array:
		update_seats(snapshot["seats"])

	_refresh_address_display()
	_refresh_rules_ui()
	_refresh_primary_cta()
	_sync_rules_drawer_bounds()

func update_seats(seats: Array) -> void:
	_current_seats = seats.duplicate(true)
	for i in range(mini(seats.size(), _seat_cards.size())):
		var s: Dictionary = seats[i]
		var entry: Dictionary = _seat_cards[i]
		var is_human: bool = bool(s.get("is_human", false))
		var is_host: bool = bool(s.get("is_host", false))
		var is_ready: bool = bool(s.get("ready", false))
		var pid: String = str(s.get("pid", "p%d" % i))
		var peer_id: int = int(s.get("peer_id", 0))
		var cid: String = str(s.get("char_id", GameCore.CHARACTER_ORDER[i % 4]))
		var prof: Dictionary = GameCore.CHARACTERS.get(cid, GameCore.CHARACTERS["deadpan-shiba"])

		entry["pid"] = pid
		entry["peer_id"] = peer_id
		var raw_name := str(s.get("name", ""))
		entry["player_name"] = raw_name

		var is_self := (pid == _local_pid and is_human)
		if is_self:
			_local_ready = is_ready
			_selected_char_id = cid

		var card: PanelContainer = entry["card"]
		var crown: Control = entry["crown"]
		var portrait: TextureRect = entry["portrait"]
		var name_lbl: Label = entry["name_lbl"]
		var char_lbl: Label = entry["char_lbl"]
		var badge_pill: PanelContainer = entry["badge_pill"]
		var badge_lbl: Label = entry["badge_lbl"]
		var voice_bar: _MicLevelMeter = entry["voice_bar"]
		var mute_btn: Button = entry["mute_btn"]
		var kick_btn: Button = entry["kick_btn"]

		crown.visible = is_host
		portrait.texture = CrooksTheme.load_tex(str(prof["portrait"]))
		portrait.modulate = Color.WHITE if is_human else Color(0.58, 0.54, 0.50, 0.68)

		if is_human:
			var disp_name := raw_name
			if is_self and _in_room and not disp_name.ends_with("(你)"):
				disp_name += " (你)"
			name_lbl.text = disp_name
			name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if is_self else CrooksTheme.PARCHMENT)
			char_lbl.text = str(prof["name"])
		else:
			name_lbl.text = "AI 补位"
			name_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			char_lbl.text = "%s · 自动入座" % str(prof["name"])

		var card_acc := CrooksTheme.BRASS_GOLD if is_host else (CrooksTheme.FELT_SAFE if (is_human and is_ready) else CrooksTheme.BRASS_DIM)
		card.add_theme_stylebox_override("panel", _make_seat_card_style(card_acc, is_human and (is_host or is_ready)))

		if is_host:
			badge_lbl.text = "房主"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.BRASS_GOLD, false))
		elif is_human and is_ready:
			badge_lbl.text = "已准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.FELT_SAFE, false))
		elif is_human:
			badge_lbl.text = "等待准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
		else:
			badge_lbl.text = "AI 补位"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))

		voice_bar.visible = is_human
		voice_bar.level = float(_speaker_rms.get(i, 0.0)) if is_human else 0.0

		var show_peer_controls := _in_room and is_human and not is_self
		mute_btn.visible = show_peer_controls
		kick_btn.visible = show_peer_controls and _is_host and (not is_host) and (peer_id > 1)
		if show_peer_controls:
			_refresh_seat_audio_controls(i)

	_refresh_char_buttons()
	_refresh_primary_cta()

func set_speaker_rms(pid: Variant, rms: float) -> void:
	var seat_idx := _resolve_seat_index(pid)
	if seat_idx < 0 or seat_idx >= _seat_cards.size():
		return
	var clamped := clampf(rms, 0.0, 1.0)
	_speaker_rms[seat_idx] = clamped
	var entry: Dictionary = _seat_cards[seat_idx]
	var vbar: _MicLevelMeter = entry["voice_bar"]
	vbar.level = clamped

func set_countdown(seconds_left: int) -> void:
	var was_counting := _countdown_seconds > 0
	_countdown_seconds = maxi(0, seconds_left)
	if _countdown_seconds > 0:
		set_connection_state("hosting" if _is_host else "connected", "即将开局 · 倒计时 %d 秒" % _countdown_seconds)
	elif was_counting and _in_room:
		set_connection_state("hosting" if _is_host else "connected", "")
	_refresh_primary_cta()

func set_streamer_mode(enabled: bool) -> void:
	_streamer_mode = enabled
	_refresh_address_display()

func set_muted_pids(muted_pids: Dictionary) -> void:
	_muted_pids = muted_pids.duplicate(true)
	for i in range(_seat_cards.size()):
		_refresh_seat_audio_controls(i)

func set_mic_state(mode: String, muted: bool, speaking: bool, rms: float, available := true) -> void:
	_mic_mode = mode if (mode == "ptt" or mode == "open") else "ptt"
	_mic_muted = muted
	_mic_speaking = speaking
	_mic_available = available
	_mic_rms = clampf(rms, 0.0, 1.0)
	_refresh_mic_ui()
	if _in_room:
		set_speaker_rms(_local_pid, 0.0 if muted else _mic_rms)

func set_mic_level(rms: float, speaking := false) -> void:
	_mic_speaking = speaking
	_mic_rms = clampf(rms, 0.0, 1.0)
	_entry_mic_meter.level = _mic_rms
	_entry_mic_icon.active = speaking and not _mic_muted
	_room_mic_meter.level = _mic_rms
	_room_mic_icon.active = speaking and not _mic_muted
	if _in_room:
		set_speaker_rms(_local_pid, 0.0 if _mic_muted else _mic_rms)
	if _mic_available and not _mic_muted:
		if speaking:
			_entry_mic_hint_lbl.text = "正在拾音传输…"
			_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		elif _mic_mode == "ptt":
			_entry_mic_hint_lbl.text = "按住 V 说话试麦"
			_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
		else:
			_entry_mic_hint_lbl.text = "自由麦监听中"
			_entry_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)

## Clean deterministic QA preview state for `test_ui_layout.gd` and visual verification
func qa_show_preview() -> void:
	_local_ip = "192.168.1.42"
	_nick_edit.text = "柴探长"
	_port_edit.text = str(DEFAULT_PORT)
	sync_room_state({
		"in_room": true,
		"is_host": true,
		"address": "192.168.1.42:%d" % DEFAULT_PORT,
		"local_pid": "p0",
		"connection_state": "hosting",
		"detail": "房主候场 · 2/4 牌友已入座",
		"preset": "standard",
		"rules": _default_rules_copy(),
		"countdown": 0,
		"can_start": {"ok": true, "reason": ""},
		"seats": [
			{"seat": 0, "pid": "p0", "peer_id": 1, "name": "柴探长", "char_id": "deadpan-shiba", "is_human": true, "ready": true, "is_host": true},
			{"seat": 1, "pid": "p1", "peer_id": 2, "name": "阿狐", "char_id": "madame-foxy", "is_human": true, "ready": true, "is_host": false},
			{"seat": 2, "pid": "p2", "peer_id": 0, "name": "AI 补位", "char_id": "don-porky", "is_human": false, "ready": true, "is_host": false},
			{"seat": 3, "pid": "p3", "peer_id": 0, "name": "AI 补位", "char_id": "clucky", "is_human": false, "ready": true, "is_host": false},
		],
	})
	set_mic_state("ptt", false, true, 0.64, true)
	set_speaker_rms(1, 0.52)
	visible = true
	modulate.a = 1.0
	_primary_cta_btn.grab_focus()
