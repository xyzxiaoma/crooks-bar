class_name RoomStageScreen
extends Control

## Focused 3D Room Waiting Stage (`3D 牌桌候场室`) for Crook's Bar.
## - ONLY shown inside an active room (replaces the old mixed LobbyOverlay Room Stage).
## - Center ~62% completely open for the 4 standing 3D characters at LOBBY_SLOT_TRANSFORMS[0..3].
## - Floating Top Bar (feathered scrim, zero ugly solid bar): Leave button, Room Name, Visibility & Preset,
##   6-char Cinzel Room Code Pill with Streamer Mask + Copy, and sliding right Rules Drawer toggle.
## - 4 Seat Foot-Plates positioned directly by update_seat_anchors(anchors) indexed strictly by seat_idx (0..3),
##   permanently eliminating any seat-label misalignment!
## - Clean Bottom Action Dock: 4 framed characters/*.jpg portrait buttons with occupied badges,
##   custom-drawn MicGlyph + RMS bar + [V]/[M], and carved-brass Primary CTA (button-brass.png).

signal leave_room_requested
signal character_change_requested(char_id: String)
signal toggle_ready_requested
signal start_countdown_requested
signal cancel_countdown_requested
signal rule_preset_selected(preset_id: String)
signal room_rules_updated(rules: Dictionary)
signal kick_peer_requested(peer_id: int, player_name: String)
signal peer_mute_toggled(pid: int, muted: bool)
signal copy_code_requested
signal streamer_mode_toggled(enabled: bool)
signal mic_mode_changed(mode: String)
signal mic_mute_toggled(muted: bool)
signal ui_sfx(key: String)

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

## Custom etched brass studio microphone icon (zero emojis!)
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

## Custom etched brass vintage eye icon for Streamer Mask toggle (zero emojis!)
class _EyeGlyph extends Control:
	var is_masked := false:
		set(v):
			if is_masked != v:
				is_masked = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(16, 14)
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
			var arch := sin(t * PI) * 4.4
			pts_top.append(Vector2(x, c.y - arch))
			pts_bot.append(Vector2(x, c.y + arch))
		draw_polyline(pts_top, col, 1.4, true)
		draw_polyline(pts_bot, col, 1.4, true)
		draw_circle(c, 2.1, col)
		if is_masked:
			draw_line(Vector2(2.0, size.y - 2.0), Vector2(size.x - 2.0, 2.0), CrooksTheme.BLOOD_DANGER, 1.7, true)

## Segmented real-time RMS voice level meter
class _MicLevelMeter extends Control:
	var segs := 10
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

	func _init(p_segs := 10, p_size := Vector2(80, 11)) -> void:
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
			var h := maxf(4.0, size.y - 3.0)
			var rect := Rect2(Vector2(x, 1.5), Vector2(seg_w, h))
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

# Top Floating Bar
var _top_bar: HBoxContainer
var _leave_btn: Button
var _room_name_lbl: Label
var _room_meta_pill: PanelContainer
var _room_meta_lbl: Label
var _code_caption_lbl: Label
var _code_lbl: Label
var _streamer_btn: Button
var _streamer_eye: _EyeGlyph
var _streamer_lbl: Label
var _copy_code_btn: Button
var _rules_toggle_btn: Button

# Non-blocking Seat Foot-Plates Layer (4 plates positioned by 3D anchors)
var _seat_layer: Control
var _seat_plates: Array[PanelContainer] = []
var _seat_entries: Array[Dictionary] = []
var _last_anchors: Array = []

# Bottom Action Dock
var _bottom_dock: PanelContainer
var _char_btns: Array[Dictionary] = []  # { cid, btn, frame, occ_badge, name_lbl }
var _mic_glyph: _MicGlyph
var _mic_meter: _MicLevelMeter
var _mic_mode_btn: Button
var _mic_mute_btn: Button
var _start_reason_lbl: Label
var _primary_cta_btn: Button

# Sliding Right Rules Drawer (320px wide, dynamically clamped between top bar and bottom dock)
var _rules_drawer: PanelContainer
var _rules_drawer_open := false
var _rules_drawer_tw: Tween = null
var _rules_readonly_lbl: Label
var _preset_btns: Dictionary = {}
var _rule_val_lbls: Dictionary = {}
var _rule_step_btns: Array[Button] = []
var _rule_toggle_btns: Dictionary = {}

# State
var _is_host := false
var _local_pid := "p0"
var _local_ready := false
var _selected_char_id := "deadpan-shiba"
var _room_name := "私人牌桌"
var _room_code := ""
var _room_address := ""
var _is_public := true
var _streamer_mode := false
var _mic_mode := "ptt"
var _mic_muted := false
var _mic_transmitting := false
var _mic_rms := 0.0
var _countdown_sec := 0
var _can_start := {"ok": true, "reason": ""}
var _active_preset := "standard"
var _rules: Dictionary = {}
var _current_seats: Array = []
var _muted_pids: Dictionary = {}   # int seat_idx or peer_id -> bool
var _speaker_rms: Dictionary = {}  # int seat_idx -> float
var _copy_reset_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme = CrooksTheme.get_theme()
	_rules = _default_rules_copy()
	_build_ui()
	resized.connect(_on_viewport_resized)

func _default_rules_copy() -> Dictionary:
	return {
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 20,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	}

func _build_ui() -> void:
	_build_feathered_scrims()
	_build_seat_plates_layer()
	_build_floating_top_bar()
	_build_bottom_action_dock()
	_build_rules_drawer()
	_refresh_code_display()
	_refresh_rules_ui()
	_refresh_char_buttons()
	_refresh_mic_ui()
	_refresh_primary_cta()
	_layout_fallback_seat_plates()

func _build_feathered_scrims() -> void:
	var top_scrim := TextureRect.new()
	top_scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_scrim.offset_bottom = 104
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tgrad := Gradient.new()
	tgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.80),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.34),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
	])
	tgrad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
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
	bot_scrim.offset_top = -172
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var bgrad := Gradient.new()
	bgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.50),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88),
	])
	bgrad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var bgtex := GradientTexture2D.new()
	bgtex.gradient = bgrad
	bgtex.fill_from = Vector2(0.5, 0.0)
	bgtex.fill_to = Vector2(0.5, 1.0)
	bgtex.width = 16
	bgtex.height = 128
	bot_scrim.texture = bgtex
	add_child(bot_scrim)

func _apply_compact_btn(btn: Button, accent: Color, pad_x: float = 10.0, pad_y: float = 4.0, focused := false) -> void:
	btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if focused else "normal", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("disabled", CrooksTheme.make_noir_button_style("disabled", CrooksTheme.BRASS_DIM, pad_x, pad_y))

func _build_floating_top_bar() -> void:
	# Floating pill cluster over feathered top scrim (NO ugly full-width opaque strip!)
	_top_bar = HBoxContainer.new()
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 20.0
	_top_bar.offset_right = -20.0
	_top_bar.offset_top = 14.0
	_top_bar.offset_bottom = 58.0
	_top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_bar.add_theme_constant_override("separation", 10)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	# Left Cluster: Leave Button + Room Title & Visibility/Preset Pill
	_leave_btn = CrooksTheme.make_noir_button("← 离开房间", 13, Vector2(138, 36), CrooksTheme.BLOOD_DANGER, "ESC")
	_apply_compact_btn(_leave_btn, CrooksTheme.BLOOD_DANGER, 10.0, 4.0)
	_leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leave_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_leave_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		leave_room_requested.emit()
	)
	_top_bar.add_child(_leave_btn)

	var room_pill := PanelContainer.new()
	room_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	room_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(14.0, 6.0, CrooksTheme.BRASS_DIM, 0.76))
	_top_bar.add_child(room_pill)

	var rinfo := HBoxContainer.new()
	rinfo.alignment = BoxContainer.ALIGNMENT_CENTER
	rinfo.add_theme_constant_override("separation", 10)
	rinfo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_pill.add_child(rinfo)

	_room_name_lbl = CrooksTheme.make_label("私人牌桌", 16, CrooksTheme.BRASS_HOT, false, true)
	_room_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rinfo.add_child(_room_name_lbl)

	_room_meta_pill = PanelContainer.new()
	_room_meta_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_room_meta_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_meta_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	_room_meta_lbl = CrooksTheme.make_label("公开 · 标准酒馆", 11, CrooksTheme.PARCHMENT, false, true)
	_room_meta_pill.add_child(_room_meta_lbl)
	rinfo.add_child(_room_meta_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(spacer)

	# Right Cluster: Room Code Pill (A7K-9P2 / ••••••, [隐藏]/[显示], [复制码]) + [赌桌规矩]
	var code_pill := PanelContainer.new()
	code_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 5.0, CrooksTheme.BRASS_GOLD, 0.84))
	_top_bar.add_child(code_pill)

	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 8)
	crow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_pill.add_child(crow)

	_code_caption_lbl = CrooksTheme.make_label("房间码", 12, CrooksTheme.ASH_MUTED, false, true)
	_code_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crow.add_child(_code_caption_lbl)

	_code_lbl = CrooksTheme.make_label("---", 17, CrooksTheme.BRASS_HOT, true, true)
	_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crow.add_child(_code_lbl)

	_streamer_btn = CrooksTheme.make_noir_button("", 12, Vector2(62, 26), CrooksTheme.BRASS_DIM)
	_apply_compact_btn(_streamer_btn, CrooksTheme.BRASS_DIM, 7.0, 2.0)
	_streamer_btn.tooltip_text = "主播模式：隐藏/显示房间码"
	_streamer_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sbtn_row := HBoxContainer.new()
	sbtn_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sbtn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sbtn_row.add_theme_constant_override("separation", 4)
	sbtn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streamer_eye = _EyeGlyph.new()
	_streamer_lbl = CrooksTheme.make_label("隐藏", 11, CrooksTheme.PARCHMENT, false, true)
	_streamer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sbtn_row.add_child(_streamer_eye)
	sbtn_row.add_child(_streamer_lbl)
	_streamer_btn.add_child(sbtn_row)
	_streamer_btn.pressed.connect(_on_streamer_toggle_pressed)
	crow.add_child(_streamer_btn)

	_copy_code_btn = CrooksTheme.make_noir_button("复制码", 12, Vector2(66, 26), CrooksTheme.BRASS_GOLD)
	_apply_compact_btn(_copy_code_btn, CrooksTheme.BRASS_GOLD, 8.0, 2.0)
	_copy_code_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_copy_code_btn.pressed.connect(_on_copy_code_pressed)
	crow.add_child(_copy_code_btn)

	_rules_toggle_btn = CrooksTheme.make_noir_button("赌桌规矩", 13, Vector2(92, 36), CrooksTheme.BRASS_HOT)
	_apply_compact_btn(_rules_toggle_btn, CrooksTheme.BRASS_HOT, 12.0, 4.0)
	_rules_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rules_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rules_toggle_btn.pressed.connect(func() -> void: _set_rules_drawer_open(not _rules_drawer_open, true))
	_top_bar.add_child(_rules_toggle_btn)

func _build_seat_plates_layer() -> void:
	_seat_layer = Control.new()
	_seat_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seat_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_seat_layer)

	_seat_plates.clear()
	_seat_entries.clear()
	for i in range(4):
		var entry := _build_seat_plate(i)
		var plate: PanelContainer = entry["plate"]
		_seat_layer.add_child(plate)
		_seat_plates.append(plate)
		_seat_entries.append(entry)

func _build_seat_plate(seat_idx: int) -> Dictionary:
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(210, 92)
	plate.size = Vector2(210, 92)
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.add_theme_stylebox_override("panel", _make_plate_style(CrooksTheme.BRASS_DIM, false))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 4)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(root_v)

	# Row 1: Framed Portrait + Crown/Player Name/Char
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top)

	var default_cid: String = GameCore.CHARACTER_ORDER[seat_idx % GameCore.CHARACTER_ORDER.size()]
	var portrait_frame := CrooksTheme.make_portrait_frame(default_cid, Vector2(34, 36), false)
	top.add_child(portrait_frame)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.alignment = BoxContainer.ALIGNMENT_CENTER
	info_v.add_theme_constant_override("separation", 1)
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

	var name_lbl := CrooksTheme.make_label("AI 自动补位", 13, CrooksTheme.ASH_MUTED, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_lbl)

	var char_lbl := CrooksTheme.make_label(str(GameCore.CHARACTERS[default_cid]["name"]), 11, CrooksTheme.ASH_MUTED, false, false)
	char_lbl.clip_text = true
	info_v.add_child(char_lbl)

	# Row 2: Ready Seal + Voice RMS + Compact Mute/Kick buttons
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 6)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bot)

	var badge_pill := PanelContainer.new()
	badge_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	var badge_lbl := CrooksTheme.make_label("AI 补位", 10, CrooksTheme.ASH_MUTED, false, true)
	badge_pill.add_child(badge_lbl)
	bot.add_child(badge_pill)

	var voice_bar := _MicLevelMeter.new(8, Vector2(56, 10))
	voice_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot.add_child(voice_bar)

	var mute_btn := CrooksTheme.make_noir_button("静音", 10, Vector2(44, 22), CrooksTheme.BRASS_DIM)
	_apply_compact_btn(mute_btn, CrooksTheme.BRASS_DIM, 5.0, 1.0)
	mute_btn.visible = false
	mute_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var this_seat := seat_idx
	mute_btn.pressed.connect(func() -> void: _on_seat_mute_pressed(this_seat))
	bot.add_child(mute_btn)

	var kick_btn := CrooksTheme.make_noir_button("踢", 10, Vector2(28, 22), CrooksTheme.BLOOD_DANGER)
	_apply_compact_btn(kick_btn, CrooksTheme.BLOOD_DANGER, 5.0, 1.0)
	kick_btn.tooltip_text = "请离牌桌"
	kick_btn.visible = false
	kick_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	kick_btn.pressed.connect(func() -> void: _on_seat_kick_pressed(this_seat))
	bot.add_child(kick_btn)

	return {
		"seat_idx": seat_idx,
		"plate": plate,
		"portrait_frame": portrait_frame,
		"crown": crown,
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

func _make_plate_style(accent: Color, highlighted := false) -> StyleBoxFlat:
	var sb := CrooksTheme.make_tarot_card_style(accent, highlighted)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb

func _build_bottom_action_dock() -> void:
	_bottom_dock = PanelContainer.new()
	_bottom_dock.anchor_left = 0.5
	_bottom_dock.anchor_right = 0.5
	_bottom_dock.anchor_top = 1.0
	_bottom_dock.anchor_bottom = 1.0
	_bottom_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bottom_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom_dock.offset_left = -520.0
	_bottom_dock.offset_right = 520.0
	_bottom_dock.offset_top = -94.0
	_bottom_dock.offset_bottom = -12.0
	_bottom_dock.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(16.0, 8.0, CrooksTheme.BRASS_GOLD, 0.88))
	add_child(_bottom_dock)

	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_CENTER
	arow.add_theme_constant_override("separation", 12)
	arow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock.add_child(arow)

	# Left: 4 Framed Portrait Character Selector Buttons
	var chars_row := HBoxContainer.new()
	chars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chars_row.add_theme_constant_override("separation", 8)
	chars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(chars_row)

	_char_btns.clear()
	for cid in GameCore.CHARACTER_ORDER:
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(58, 62)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = str(prof.get("name", cid))
		var empty_sb := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)

		var frame := CrooksTheme.make_portrait_frame(cid, Vector2(58, 62), false)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		btn.add_child(frame)

		# Subtle bottom name bar inside portrait
		var name_bar := PanelContainer.new()
		name_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_bar.offset_top = -17.0
		name_bar.offset_left = 2.0
		name_bar.offset_right = -2.0
		name_bar.offset_bottom = -2.0
		name_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nbsb := StyleBoxFlat.new()
		nbsb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.78)
		nbsb.set_content_margin_all(0.0)
		name_bar.add_theme_stylebox_override("panel", nbsb)
		var name_lbl := CrooksTheme.make_label(str(prof["name"]), 10, CrooksTheme.PARCHMENT, false, true)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_bar.add_child(name_lbl)
		btn.add_child(name_bar)

		# Subtle Occupied Badge (top-right corner when taken by another human)
		var occ_badge := PanelContainer.new()
		occ_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		occ_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		occ_badge.offset_top = 2.0
		occ_badge.offset_right = -2.0
		occ_badge.offset_left = -30.0
		occ_badge.offset_bottom = 17.0
		occ_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		occ_badge.visible = false
		occ_badge.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BLOOD_DANGER))
		var occ_lbl := CrooksTheme.make_label("占", 9, CrooksTheme.BRASS_HOT, false, true)
		occ_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		occ_badge.add_child(occ_lbl)
		btn.add_child(occ_badge)

		var this_cid: String = cid
		btn.pressed.connect(func() -> void: _on_char_btn_pressed(this_cid))
		chars_row.add_child(btn)
		_char_btns.append({
			"cid": cid,
			"base_name": str(prof["name"]),
			"btn": btn,
			"frame": frame,
			"name_lbl": name_lbl,
			"occ_badge": occ_badge,
		})

	var sep1 := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.45)
	sep1.custom_minimum_size = Vector2(1, 44)
	sep1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(sep1)

	# Center: MicGlyph + RMS Meter + [V 按键/自由麦] + [M 静音]
	var mic_row := HBoxContainer.new()
	mic_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mic_row.add_theme_constant_override("separation", 7)
	mic_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(mic_row)

	_mic_glyph = _MicGlyph.new(Vector2(20, 20))
	mic_row.add_child(_mic_glyph)

	_mic_meter = _MicLevelMeter.new(10, Vector2(78, 13))
	mic_row.add_child(_mic_meter)

	_mic_mode_btn = CrooksTheme.make_noir_button("[V 按键]", 12, Vector2(82, 32), CrooksTheme.BRASS_GOLD)
	_apply_compact_btn(_mic_mode_btn, CrooksTheme.BRASS_GOLD, 8.0, 4.0)
	_mic_mode_btn.tooltip_text = "切换按键说话 [V] / 自由麦"
	_mic_mode_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_mic_mode_btn.pressed.connect(_on_toggle_mic_mode)
	mic_row.add_child(_mic_mode_btn)

	_mic_mute_btn = CrooksTheme.make_noir_button("[M 静音]", 12, Vector2(78, 32), CrooksTheme.BRASS_DIM)
	_apply_compact_btn(_mic_mute_btn, CrooksTheme.BRASS_DIM, 8.0, 4.0)
	_mic_mute_btn.tooltip_text = "麦克风静音 [M]"
	_mic_mute_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_mic_mute_btn.pressed.connect(_on_toggle_mic_mute)
	mic_row.add_child(_mic_mute_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(sp)

	# Right: Unready Hint + Primary Brass CTA (button-brass.png)
	var cta_col := VBoxContainer.new()
	cta_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_col.add_theme_constant_override("separation", 2)
	cta_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(cta_col)

	_start_reason_lbl = CrooksTheme.make_label("", 11, CrooksTheme.BRASS_GOLD, false, false)
	_start_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_start_reason_lbl.visible = false
	cta_col.add_child(_start_reason_lbl)

	_primary_cta_btn = CrooksTheme.make_primary_brass_cta("开始牌局", Vector2(214, 48))
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	cta_col.add_child(_primary_cta_btn)

func _build_rules_drawer() -> void:
	_rules_drawer = PanelContainer.new()
	_rules_drawer.anchor_left = 1.0
	_rules_drawer.anchor_right = 1.0
	_rules_drawer.anchor_top = 0.0
	_rules_drawer.anchor_bottom = 1.0
	_rules_drawer.offset_left = -336.0
	_rules_drawer.offset_right = -16.0
	_rules_drawer.offset_top = 72.0
	_rules_drawer.offset_bottom = -112.0
	_rules_drawer.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(14.0, 12.0, CrooksTheme.BRASS_GOLD, 0.92))
	_rules_drawer.visible = false
	add_child(_rules_drawer)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(288, 60)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rules_drawer.add_child(scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hdr)

	var title := CrooksTheme.make_label("赌桌规矩", 16, CrooksTheme.BRASS_HOT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_rules_readonly_lbl = CrooksTheme.make_label("仅房主可改", 11, CrooksTheme.ASH_MUTED, false, false)
	_rules_readonly_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_rules_readonly_lbl)

	var close_btn := CrooksTheme.make_noir_button("收起", 11, Vector2(48, 24), CrooksTheme.BRASS_DIM)
	_apply_compact_btn(close_btn, CrooksTheme.BRASS_DIM, 6.0, 2.0)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.pressed.connect(func() -> void: _set_rules_drawer_open(false, true))
	hdr.add_child(close_btn)

	var rule_line := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 276.0, 1.0, true, true, 0.50)
	rule_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rule_line)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 5)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(p_row)

	_preset_btns.clear()
	for pid_key in ["standard", "blitz", "chaos"]:
		var pinfo: Dictionary = PRESET_DEFINITIONS[pid_key]
		var pb := CrooksTheme.make_noir_button(str(pinfo["label"]), 12, Vector2(82, 26), CrooksTheme.BRASS_DIM)
		_apply_compact_btn(pb, CrooksTheme.BRASS_DIM, 6.0, 2.0)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var this_pid: String = pid_key
		pb.pressed.connect(func() -> void: _on_preset_pressed(this_pid))
		p_row.add_child(pb)
		_preset_btns[pid_key] = pb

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
	_apply_compact_btn(minus_btn, CrooksTheme.BRASS_DIM, 4.0, 1.0)
	minus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
	_apply_compact_btn(plus_btn, CrooksTheme.BRASS_DIM, 4.0, 1.0)
	plus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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

	var tbtn := CrooksTheme.make_noir_button("开启", 12, Vector2(78, 24), CrooksTheme.FELT_SAFE)
	_apply_compact_btn(tbtn, CrooksTheme.FELT_SAFE, 8.0, 1.0)
	tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tbtn.pressed.connect(func() -> void: _toggle_rule_bool(key))
	row.add_child(tbtn)
	_rule_toggle_btns[key] = tbtn
	return row

func _on_viewport_resized() -> void:
	_sync_rules_drawer_bounds()
	if _last_anchors.is_empty():
		_layout_fallback_seat_plates()
	else:
		update_seat_anchors(_last_anchors)

func _sync_rules_drawer_bounds() -> void:
	if _rules_drawer == null:
		return
	var vp_h: float = size.y
	if vp_h <= 10.0:
		vp_h = get_viewport_rect().size.y
	if vp_h <= 10.0:
		return
	var safe_top: float = 70.0
	if _top_bar != null and _top_bar.size.y > 0.0:
		safe_top = maxf(safe_top, _top_bar.get_rect().end.y + 8.0)
	var safe_bot_y: float = vp_h - 112.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		safe_bot_y = minf(safe_bot_y, _bottom_dock.get_rect().position.y - 10.0)
	safe_bot_y = maxf(safe_top + 120.0, safe_bot_y)
	_rules_drawer.offset_top = safe_top
	_rules_drawer.offset_bottom = safe_bot_y - vp_h

func _set_rules_drawer_open(open: bool, animate := true) -> void:
	_rules_drawer_open = open
	if open:
		_sync_rules_drawer_bounds()
	if animate:
		ui_sfx.emit("click")
	if _rules_drawer_tw != null and _rules_drawer_tw.is_valid():
		_rules_drawer_tw.kill()

	var open_l := -336.0
	var open_r := -16.0
	var closed_l := 16.0
	var closed_r := 336.0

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

func _layout_fallback_seat_plates() -> void:
	var vp := size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = Vector2(1600.0, 900.0)
	var xs := [0.18, 0.39, 0.61, 0.82]
	var dock_top := vp.y - 110.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		dock_top = minf(dock_top, _bottom_dock.get_rect().position.y - 10.0)
	for i in range(_seat_plates.size()):
		var plate: PanelContainer = _seat_plates[i]
		var pw: float = maxf(plate.size.x, plate.custom_minimum_size.x)
		var ph: float = maxf(plate.size.y, plate.custom_minimum_size.y)
		var px := clampf(vp.x * float(xs[i]) - pw * 0.5, 16.0, vp.x - pw - 16.0)
		var py := clampf(dock_top - ph, vp.y * 0.52, dock_top - ph)
		plate.position = Vector2(px, py)
		plate.visible = true

func _get_occupied_chars_by_others() -> Dictionary:
	var occ: Dictionary = {}
	for raw_s in _current_seats:
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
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
	var occ := _get_occupied_chars_by_others()
	for entry in _char_btns:
		var cid: String = str(entry["cid"])
		var base_name: String = str(entry["base_name"])
		var btn: Button = entry["btn"]
		var frame: Control = entry["frame"]
		var name_lbl: Label = entry["name_lbl"]
		var occ_badge: PanelContainer = entry["occ_badge"]
		var sel := (cid == _selected_char_id)
		var taken := occ.has(cid)

		CrooksTheme.update_portrait_frame(frame, cid, sel)
		occ_badge.visible = taken and not sel
		frame.modulate = Color(0.55, 0.52, 0.48, 0.72) if (taken and not sel) else Color.WHITE
		name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else (CrooksTheme.ASH_MUTED if taken else CrooksTheme.PARCHMENT))
		if sel:
			btn.tooltip_text = "当前角色：%s" % base_name
		elif taken:
			btn.tooltip_text = "%s 已被 %s 选用" % [base_name, str(occ[cid])]
		else:
			btn.tooltip_text = "切换角色：%s" % base_name

func _mask_address(addr: String) -> String:
	var parts := addr.split(":")
	if parts.size() >= 2:
		return "•••.•••.•••:%s" % parts[parts.size() - 1]
	return "•••.•••.•••"

func _refresh_code_display() -> void:
	if _code_lbl == null:
		return
	var has_code := not _room_code.strip_edges().is_empty()
	if has_code:
		_code_caption_lbl.text = "房间码"
		_code_lbl.text = "••••••" if _streamer_mode else CrooksTheme.format_room_code(_room_code)
	else:
		_code_caption_lbl.text = "局域网"
		var raw_addr := _room_address.strip_edges()
		if raw_addr.is_empty():
			_code_lbl.text = "---"
		else:
			_code_lbl.text = _mask_address(raw_addr) if _streamer_mode else raw_addr
	_code_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED if _streamer_mode else CrooksTheme.BRASS_HOT)
	_streamer_eye.is_masked = _streamer_mode
	_streamer_lbl.text = "显示" if _streamer_mode else "隐藏"
	_apply_compact_btn(_streamer_btn, CrooksTheme.BRASS_HOT if _streamer_mode else CrooksTheme.BRASS_DIM, 7.0, 2.0, _streamer_mode)

func _refresh_room_header() -> void:
	if _room_name_lbl == null:
		return
	_room_name_lbl.text = _room_name if not _room_name.strip_edges().is_empty() else "私人牌桌"
	var vis_txt := "公开" if _is_public else "私密"
	var preset_txt := "自定义"
	if PRESET_DEFINITIONS.has(_active_preset):
		preset_txt = str(PRESET_DEFINITIONS[_active_preset]["label"])
	_room_meta_lbl.text = "%s · %s" % [vis_txt, preset_txt]

func _on_streamer_toggle_pressed() -> void:
	ui_sfx.emit("click")
	_streamer_mode = not _streamer_mode
	_refresh_code_display()
	streamer_mode_toggled.emit(_streamer_mode)

func _on_copy_code_pressed() -> void:
	ui_sfx.emit("click")
	var to_copy := _room_code.strip_edges().to_upper() if not _room_code.strip_edges().is_empty() else _room_address.strip_edges()
	if not to_copy.is_empty():
		DisplayServer.clipboard_set(to_copy)
	copy_code_requested.emit()
	_copy_code_btn.text = "已复制!"
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.5)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_code_btn):
				_copy_code_btn.text = "复制码"
		)

func _on_char_btn_pressed(cid: String) -> void:
	ui_sfx.emit("click")
	_selected_char_id = cid
	_refresh_char_buttons()
	character_change_requested.emit(cid)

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
	if _mic_mode_btn == null:
		return
	var is_ptt := (_mic_mode == "ptt")
	var mode_acc := CrooksTheme.BRASS_GOLD if is_ptt else CrooksTheme.FELT_SAFE
	var mute_acc := CrooksTheme.BLOOD_DANGER if _mic_muted else CrooksTheme.BRASS_DIM
	_mic_mode_btn.text = "[V 按键]" if is_ptt else "[自由麦]"
	_apply_compact_btn(_mic_mode_btn, mode_acc, 8.0, 4.0, not is_ptt)
	_mic_mute_btn.text = "[M 已静音]" if _mic_muted else "[M 静音]"
	_apply_compact_btn(_mic_mute_btn, mute_acc, 8.0, 4.0, _mic_muted)
	_mic_mute_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if _mic_muted else CrooksTheme.PARCHMENT)
	_mic_glyph.muted = _mic_muted
	_mic_glyph.active = _mic_transmitting and not _mic_muted
	_mic_meter.muted = _mic_muted
	_mic_meter.level = _mic_rms

func _on_primary_cta_pressed() -> void:
	ui_sfx.emit("click")
	if _is_host:
		if _countdown_sec > 0:
			cancel_countdown_requested.emit()
		else:
			start_countdown_requested.emit()
	else:
		toggle_ready_requested.emit()

func _refresh_primary_cta() -> void:
	if _primary_cta_btn == null:
		return
	if _is_host:
		if _countdown_sec > 0:
			_primary_cta_btn.disabled = false
			_primary_cta_btn.text = "取消倒计时 (%ds)" % _countdown_sec
			_primary_cta_btn.tooltip_text = "点击取消开局倒计时"
			_start_reason_lbl.visible = false
		else:
			var can_ok := bool(_can_start.get("ok", true))
			var reason := str(_can_start.get("reason", ""))
			_primary_cta_btn.disabled = not can_ok
			_primary_cta_btn.text = "开始牌局"
			_primary_cta_btn.tooltip_text = reason if not can_ok else "开始本局牌桌"
			_start_reason_lbl.visible = (not can_ok) and (not reason.is_empty())
			_start_reason_lbl.text = reason
	else:
		_primary_cta_btn.disabled = false
		_start_reason_lbl.visible = _countdown_sec > 0
		if _countdown_sec > 0:
			_start_reason_lbl.text = "即将发牌：%ds…" % _countdown_sec
		_primary_cta_btn.text = "取消准备" if _local_ready else "准备就绪"
		_primary_cta_btn.tooltip_text = "切换准备状态"

func _on_preset_pressed(preset_id: String) -> void:
	if not _is_host or not PRESET_DEFINITIONS.has(preset_id):
		return
	ui_sfx.emit("click")
	_active_preset = preset_id
	var p: Dictionary = PRESET_DEFINITIONS[preset_id]
	for k in ["starting_chips", "base_rent", "rounds_per_night", "turn_timeout_sec", "cheat_cards_enabled", "spectator_voice_isolation"]:
		_rules[k] = p[k]
	_refresh_rules_ui()
	_refresh_room_header()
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
	_refresh_room_header()
	room_rules_updated.emit(_rules.duplicate(true))

func _toggle_rule_bool(key: String) -> void:
	if not _is_host:
		return
	ui_sfx.emit("click")
	_rules[key] = not bool(_rules.get(key, false))
	_active_preset = _detect_matching_preset()
	_refresh_rules_ui()
	_refresh_room_header()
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
	if _rules_toggle_btn == null:
		return
	var chips := int(_rules.get("starting_chips", 1000))
	var rent := int(_rules.get("base_rent", 1000))
	var rounds := int(_rules.get("rounds_per_night", 3))
	var timeout_s := int(_rules.get("turn_timeout_sec", 20))

	_rules_toggle_btn.text = "赌桌规矩" if _is_host else "查看规矩"
	_rules_readonly_lbl.visible = not _is_host

	for raw_key in _preset_btns.keys():
		var k: String = str(raw_key)
		var pb: Button = _preset_btns[k]
		var sel: bool = (k == _active_preset)
		pb.disabled = not _is_host
		_apply_compact_btn(pb, CrooksTheme.BRASS_HOT if sel else CrooksTheme.BRASS_DIM, 6.0, 2.0, sel)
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

	for raw_k in _rule_toggle_btns.keys():
		var k: String = str(raw_k)
		var tb: Button = _rule_toggle_btns[k]
		var on := bool(_rules.get(k, false))
		tb.disabled = not _is_host
		tb.text = "开启" if on else "关闭"
		var acc := CrooksTheme.FELT_SAFE if on else CrooksTheme.BRASS_DIM
		_apply_compact_btn(tb, acc, 8.0, 1.0, on)
		tb.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE if on else CrooksTheme.ASH_MUTED)

func _is_seat_muted(seat_idx: int, pid_str: String, peer_id: int) -> bool:
	if bool(_muted_pids.get(seat_idx, false)):
		return true
	if not pid_str.is_empty() and bool(_muted_pids.get(pid_str, false)):
		return true
	if peer_id > 3 and bool(_muted_pids.get(peer_id, false)):
		return true
	return false

func _on_seat_mute_pressed(seat_idx: int) -> void:
	if seat_idx < 0 or seat_idx >= _seat_entries.size():
		return
	ui_sfx.emit("click")
	var entry: Dictionary = _seat_entries[seat_idx]
	var cur := _is_seat_muted(seat_idx, str(entry.get("pid", "")), int(entry.get("peer_id", 0)))
	var next := not cur
	_muted_pids[seat_idx] = next
	_refresh_seat_audio_controls(seat_idx)
	peer_mute_toggled.emit(seat_idx, next)

func _on_seat_kick_pressed(seat_idx: int) -> void:
	if not _is_host or seat_idx < 0 or seat_idx >= _seat_entries.size():
		return
	ui_sfx.emit("click")
	var entry: Dictionary = _seat_entries[seat_idx]
	var peer_id := int(entry.get("peer_id", 0))
	var pname := str(entry.get("player_name", ""))
	if peer_id > 1:
		kick_peer_requested.emit(peer_id, pname)

func _refresh_seat_audio_controls(seat_idx: int) -> void:
	if seat_idx < 0 or seat_idx >= _seat_entries.size():
		return
	var entry: Dictionary = _seat_entries[seat_idx]
	var muted := _is_seat_muted(seat_idx, str(entry.get("pid", "")), int(entry.get("peer_id", 0)))
	var mute_btn: Button = entry["mute_btn"]
	var vbar: _MicLevelMeter = entry["voice_bar"]
	vbar.muted = muted
	mute_btn.text = "已静" if muted else "静音"
	var acc := CrooksTheme.BLOOD_DANGER if muted else CrooksTheme.BRASS_DIM
	_apply_compact_btn(mute_btn, acc, 5.0, 1.0, muted)
	mute_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if muted else CrooksTheme.PARCHMENT)

func _update_seats(seats: Array) -> void:
	_current_seats = seats.duplicate(true)
	for i in range(mini(seats.size(), _seat_entries.size())):
		var raw_s: Variant = seats[i]
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var entry: Dictionary = _seat_entries[i]
		var is_human: bool = bool(s.get("is_human", false))
		var seat_is_host: bool = bool(s.get("is_host", false))
		var is_ready: bool = bool(s.get("ready", false))
		var pid: String = str(s.get("pid", "p%d" % i))
		var peer_id: int = int(s.get("peer_id", 0))
		var cid: String = str(s.get("char_id", GameCore.CHARACTER_ORDER[i % 4]))
		if not GameCore.CHARACTERS.has(cid):
			cid = GameCore.CHARACTER_ORDER[i % 4]
		var prof: Dictionary = GameCore.CHARACTERS[cid]

		entry["pid"] = pid
		entry["peer_id"] = peer_id
		var raw_name := str(s.get("name", "")).strip_edges()
		entry["player_name"] = raw_name

		var is_self := (pid == _local_pid and is_human)
		if is_self:
			_local_ready = is_ready
			_selected_char_id = cid

		var plate: PanelContainer = entry["plate"]
		var pframe: Control = entry["portrait_frame"]
		var crown: Control = entry["crown"]
		var name_lbl: Label = entry["name_lbl"]
		var char_lbl: Label = entry["char_lbl"]
		var badge_pill: PanelContainer = entry["badge_pill"]
		var badge_lbl: Label = entry["badge_lbl"]
		var voice_bar: _MicLevelMeter = entry["voice_bar"]
		var mute_btn: Button = entry["mute_btn"]
		var kick_btn: Button = entry["kick_btn"]

		crown.visible = seat_is_host
		CrooksTheme.update_portrait_frame(pframe, cid, is_human and (seat_is_host or is_self))
		pframe.modulate = Color.WHITE if is_human else Color(0.60, 0.56, 0.52, 0.68)

		if is_human:
			var disp := raw_name if not raw_name.is_empty() else str(prof["name"])
			if is_self and not disp.ends_with("(你)"):
				disp += " (你)"
			name_lbl.text = disp
			name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if is_self else CrooksTheme.PARCHMENT)
			char_lbl.text = str(prof["name"])
		else:
			name_lbl.text = "AI 自动补位"
			name_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			char_lbl.text = str(prof["name"])

		var acc := CrooksTheme.BRASS_GOLD if seat_is_host else (CrooksTheme.FELT_SAFE if (is_human and is_ready) else CrooksTheme.BRASS_DIM)
		plate.add_theme_stylebox_override("panel", _make_plate_style(acc, is_human and (seat_is_host or is_ready)))

		if seat_is_host:
			badge_lbl.text = "房主"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.BRASS_GOLD, false))
		elif is_human and is_ready:
			badge_lbl.text = "已准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.FELT_SAFE, false))
		elif is_human:
			badge_lbl.text = "未准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
		else:
			badge_lbl.text = "AI 补位"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))

		voice_bar.visible = is_human
		voice_bar.level = float(_speaker_rms.get(i, 0.0)) if is_human else 0.0

		var show_remote := is_human and not is_self
		mute_btn.visible = show_remote
		kick_btn.visible = show_remote and _is_host and (not seat_is_host) and (peer_id > 1)
		if show_remote:
			_refresh_seat_audio_controls(i)

	_refresh_char_buttons()
	_refresh_primary_cta()

# --- Public API ---

func show_screen(animate := true) -> void:
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _bottom_dock, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	_sync_rules_drawer_bounds()
	if _last_anchors.is_empty():
		_layout_fallback_seat_plates()
	if is_inside_tree():
		if not _primary_cta_btn.disabled:
			_primary_cta_btn.grab_focus()
		else:
			_leave_btn.grab_focus()

func hide_screen(animate := true) -> void:
	_set_rules_drawer_open(false, false)
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _bottom_dock, 10.0)
	else:
		visible = false

func sync_room_state(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	if snapshot.has("is_host"):
		_is_host = bool(snapshot["is_host"])
	if snapshot.has("local_pid"):
		var lp := str(snapshot["local_pid"])
		if not lp.is_empty():
			_local_pid = lp
	if snapshot.has("room_code"):
		_room_code = str(snapshot["room_code"])
	if snapshot.has("room_name"):
		var rn := str(snapshot["room_name"]).strip_edges()
		if not rn.is_empty():
			_room_name = rn
	if snapshot.has("is_public"):
		_is_public = bool(snapshot["is_public"])
	if snapshot.has("address") or snapshot.has("room_address"):
		_room_address = str(snapshot.get("address", snapshot.get("room_address", _room_address)))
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
		_countdown_sec = maxi(0, int(snapshot["countdown"]))
	if snapshot.has("seats") and snapshot["seats"] is Array:
		_update_seats(snapshot["seats"])

	_refresh_room_header()
	_refresh_code_display()
	_refresh_rules_ui()
	_refresh_primary_cta()
	_sync_rules_drawer_bounds()

## Positions the 4 seat foot-plates strictly by seat_idx (0..3) from TavernWorld.get_lobby_slot_screen_anchors()!
func update_seat_anchors(anchors: Array) -> void:
	if anchors.is_empty():
		_layout_fallback_seat_plates()
		return
	_last_anchors = anchors
	var vp := size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return

	var dock_top := vp.y - 108.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		dock_top = minf(dock_top, _bottom_dock.get_rect().position.y - 10.0)
	var min_plate_y := 74.0

	for i in range(mini(anchors.size(), _seat_plates.size())):
		var plate: PanelContainer = _seat_plates[i]
		var raw_a: Variant = anchors[i]
		if not (raw_a is Dictionary):
			plate.visible = false
			continue
		var a: Dictionary = raw_a as Dictionary
		if not bool(a.get("visible", false)):
			plate.visible = false
			continue
		plate.visible = true
		var foot: Vector2 = a.get("foot", Vector2(vp.x * (0.18 + 0.21 * float(i)), dock_top - 96.0))
		var pw: float = maxf(plate.size.x, plate.custom_minimum_size.x)
		var ph: float = maxf(plate.size.y, plate.custom_minimum_size.y)
		var max_py := maxf(min_plate_y, dock_top - ph)
		var px := clampf(foot.x - pw * 0.5, 16.0, vp.x - pw - 16.0)
		var py := clampf(foot.y + 8.0, maxf(min_plate_y, vp.y * 0.50), max_py)
		plate.position = Vector2(px, py)

func set_voice_rms(seat_idx: int, rms: float) -> void:
	if seat_idx < 0 or seat_idx >= _seat_entries.size():
		return
	var clamped := clampf(rms, 0.0, 1.0)
	_speaker_rms[seat_idx] = clamped
	var vbar: _MicLevelMeter = _seat_entries[seat_idx]["voice_bar"]
	if vbar != null:
		vbar.level = clamped

func set_local_mic_level(rms: float, transmitting: bool) -> void:
	_mic_rms = clampf(rms, 0.0, 1.0)
	_mic_transmitting = transmitting
	if _mic_meter != null:
		_mic_meter.level = _mic_rms
	if _mic_glyph != null:
		_mic_glyph.active = transmitting and not _mic_muted
	# Mirror local mic RMS onto local seat plate too
	for i in range(_seat_entries.size()):
		if str(_seat_entries[i].get("pid", "")) == _local_pid:
			set_voice_rms(i, 0.0 if _mic_muted else _mic_rms)
			break

func set_mic_state(mode: String, muted: bool) -> void:
	_mic_mode = mode if (mode == "ptt" or mode == "open") else "ptt"
	_mic_muted = muted
	_refresh_mic_ui()

func set_streamer_mode(enabled: bool) -> void:
	_streamer_mode = enabled
	_refresh_code_display()

func set_peer_muted(pid: int, muted: bool) -> void:
	_muted_pids[pid] = muted
	for i in range(_seat_entries.size()):
		_refresh_seat_audio_controls(i)

func set_muted_pids(muted_pids: Dictionary) -> void:
	_muted_pids = muted_pids.duplicate(true)
	for i in range(_seat_entries.size()):
		_refresh_seat_audio_controls(i)

func set_countdown(sec: int) -> void:
	_countdown_sec = maxi(0, sec)
	_refresh_primary_cta()
