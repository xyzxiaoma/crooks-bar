class_name RoomStageScreen
extends Control

## Focused 3D Room Waiting Stage (`3D 牌桌候场室`) for Crook's Bar — Style C Graphic Flair + 80%+ Open 3D Stage!
## - Keeps middle 80%+ wide open for the 4 standing 3D characters at LOBBY_SLOT_TRANSFORMS[0..3].
## - Floating Top Bar: chunky beveled `[← 离开房间]` + bold `zh_black()` Room Name + crimson/gold mode badge
##   + burgundy-velvet riveted Room Code Ticket + beveled `[赌桌规矩]`.
## - 4 Floating 1:1 Anchored Seat Plates (`_seat_plates`, positioned via `update_seat_anchors`):
##   Style C thick comic-ink border + warm gold rim when Ready/Speaking + rich dark charcoal/burgundy fill
##   + emerald/gold ready seal + live 3px RMS bar + chunky micro `[静音]` / `[踢]`.
## - Floating Bottom Dock: 4 thick-ink gold-bordered 46x48 portrait slots + chunky riveted voice control pill
##   + iconic crimson-gold 3D `make_primary_brass_cta("开始牌局", Vector2(210, 46))`.
## - Sliding Right Rules Drawer: `make_poker_velvet_style` + `attach_poker_frame`, clamped between top bar & bottom dock.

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

const TURN_TIMEOUT_CHOICES := [30, 45, 60, 90]
const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

static func _preset_label(preset: String) -> String:
	match preset:
		"standard":
			return L10n.pick("标准酒馆", "Standard")
		"blitz":
			return L10n.pick("极速收租", "Blitz Rent")
		"chaos":
			return L10n.pick("疯狂老千", "Chaos Cheats")
		_:
			return L10n.pick("自定义", "Custom")

const PRESET_DEFINITIONS := {
	"standard": {
		"label": "标准酒馆",
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 60,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"blitz": {
		"label": "极速收租",
		"starting_chips": 800,
		"base_rent": 800,
		"rounds_per_night": 2,
		"turn_timeout_sec": 30,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"chaos": {
		"label": "疯狂老千",
		"starting_chips": 1500,
		"base_rent": 1200,
		"rounds_per_night": 3,
		"turn_timeout_sec": 60,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
}

## Style C emerald / gold wax-seal status glyph with dark comic rim (zero emojis!)
class _ReadyStatusGlyph extends Control:
	var state := "ai":  # "ready" | "host" | "unready" | "ai"
		set(v):
			if state != v:
				state = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := 6.4
		match state:
			"ready":
				draw_circle(c, r, Color(0.11, 0.44, 0.28, 0.96))
				draw_arc(c, r, 0.0, TAU, 20, Color(0.05, 0.03, 0.03), 1.8, true)
				draw_arc(c, r - 1.2, 0.0, TAU, 20, CrooksTheme.FELT_SAFE, 1.2, true)
				var chk := PackedVector2Array([
					c + Vector2(-2.9, 0.1),
					c + Vector2(-0.6, 2.5),
					c + Vector2(3.3, -2.3),
				])
				draw_polyline(chk, CrooksTheme.BRASS_HOT, 2.0, true)
			"host":
				draw_circle(c, r, Color(0.64, 0.15, 0.18, 0.98))
				draw_arc(c, r, 0.0, TAU, 20, Color(0.05, 0.03, 0.03), 1.8, true)
				draw_arc(c, r - 1.2, 0.0, TAU, 20, CrooksTheme.BRASS_HOT, 1.3, true)
				draw_circle(c, 2.5, CrooksTheme.BRASS_HOT)
			"unready":
				draw_circle(c, r - 0.5, Color(0.12, 0.09, 0.10, 0.90))
				draw_arc(c, r - 0.5, 0.0, TAU, 20, CrooksTheme.BRASS_GOLD, 1.5, true)
			_:
				draw_circle(c, 3.2, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.52))
				draw_arc(c, 3.2, 0.0, TAU, 14, Color(0.05, 0.03, 0.03, 0.85), 1.0, true)

## Slim 3px live voice RMS bar along bottom edge of each seat plate
class _SlimVoiceBar extends Control:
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

	func _init() -> void:
		custom_minimum_size = Vector2(0, 3)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var track := Rect2(Vector2.ZERO, Vector2(size.x, 3.0))
		draw_rect(track, Color(0.04, 0.025, 0.028, 0.90), true)
		if muted or level <= 0.01:
			return
		var fill_w := clampf(sqrt(level * 2.2), 0.0, 1.0) * size.x
		var col := CrooksTheme.FELT_SAFE
		if level > 0.72:
			col = CrooksTheme.BLOOD_DANGER
		elif level > 0.42:
			col = CrooksTheme.BRASS_HOT
		draw_rect(Rect2(Vector2.ZERO, Vector2(fill_w, 3.0)), col, true)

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

	func _init(p_size := Vector2(18, 18)) -> void:
		custom_minimum_size = p_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y) / 22.0
		var col := CrooksTheme.BLOOD_DANGER if muted else (CrooksTheme.FELT_SAFE if active else CrooksTheme.BRASS_HOT)
		var cap := Rect2(Vector2(c.x - 3.6 * s, c.y - 8.2 * s), Vector2(7.2 * s, 10.0 * s))
		draw_rect(cap, Color(col.r, col.g, col.b, 0.30), true)
		draw_rect(cap, col, false, 1.6)
		draw_arc(Vector2(c.x, c.y - 0.8 * s), 6.4 * s, 0.15, PI - 0.15, 16, col, 1.5, true)
		draw_line(Vector2(c.x, c.y + 5.6 * s), Vector2(c.x, c.y + 8.6 * s), col, 1.6, true)
		draw_line(Vector2(c.x - 4.0 * s, c.y + 8.6 * s), Vector2(c.x + 4.0 * s, c.y + 8.6 * s), col, 1.7, true)
		if muted:
			draw_line(Vector2(c.x - 8.0 * s, c.y - 7.6 * s), Vector2(c.x + 8.0 * s, c.y + 7.6 * s), CrooksTheme.BLOOD_DANGER, 2.0, true)

## Custom etched brass vintage eye icon for Streamer Mask toggle (zero emojis!)
class _EyeGlyph extends Control:
	var is_masked := false:
		set(v):
			if is_masked != v:
				is_masked = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(15, 13)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_HOT if is_masked else CrooksTheme.PARCHMENT
		var pts_top := PackedVector2Array()
		var pts_bot := PackedVector2Array()
		for i in range(9):
			var t := float(i) / 8.0
			var x := lerpf(1.5, size.x - 1.5, t)
			var arch := sin(t * PI) * 4.0
			pts_top.append(Vector2(x, c.y - arch))
			pts_bot.append(Vector2(x, c.y + arch))
		draw_polyline(pts_top, col, 1.4, true)
		draw_polyline(pts_bot, col, 1.4, true)
		draw_circle(c, 2.0, col)
		if is_masked:
			draw_line(Vector2(2.0, size.y - 2.0), Vector2(size.x - 2.0, 2.0), CrooksTheme.BLOOD_DANGER, 1.8, true)

## Segmented real-time RMS voice level meter for local mic dock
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

	func _init(p_segs := 10, p_size := Vector2(68, 10)) -> void:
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
			var h := maxf(4.0, size.y - 2.0)
			var rect := Rect2(Vector2(x, 1.0), Vector2(seg_w, h))
			if i < lit:
				var col := CrooksTheme.FELT_SAFE
				if i >= hi_red:
					col = CrooksTheme.BLOOD_DANGER
				elif i >= hi_gold:
					col = CrooksTheme.BRASS_HOT
				draw_rect(rect, col, true)
			else:
				draw_rect(rect, Color(0.05, 0.035, 0.04, 0.85), true)
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.25), false, 1.0)

# Top Floating Bar
var _top_bar: HBoxContainer
var _leave_btn: Button
var _room_name_lbl: Label
var _room_meta_badge: PanelContainer
var _room_meta_lbl: Label
var _code_caption_lbl: Label
var _code_lbl: Label
var _streamer_btn: Button
var _streamer_eye: _EyeGlyph
var _streamer_lbl: Label
var _copy_code_btn: Button
var _rules_toggle_btn: Button

# Non-blocking Seat Foot-Plates Layer (4 floating plates positioned by 3D anchors)
var _seat_layer: Control
var _seat_plates: Array[PanelContainer] = []
var _seat_entries: Array[Dictionary] = []
var _last_anchors: Array = []

# Minimal Floating Bottom Dock
var _bottom_dock: PanelContainer
var _char_btns: Array[Dictionary] = []  # { cid, btn, frame, outer_box, taken_veil, name_lbl }
var _mic_glyph: _MicGlyph
var _mic_meter: _MicLevelMeter
var _mic_mute_btn: Button
var _mic_btn_tw: Tween = null
var _start_reason_lbl: Label
var _primary_cta_btn: Button

# Sliding Right Rules Drawer (320px wide, dynamically clamped between top bar and bottom dock)
var _rules_drawer: PanelContainer
var _rules_drawer_open := false
var _rules_drawer_tw: Tween = null
var _rules_title_lbl: Label
var _rules_readonly_lbl: Label
var _rules_close_btn: Button
var _rule_row_lbls: Dictionary = {}
var _preset_btns: Dictionary = {}
var _rule_val_lbls: Dictionary = {}
var _rule_step_btns: Array[Button] = []
var _rule_toggle_btns: Dictionary = {}

# State
var _is_host := false
var _local_pid := "p0"
var _local_ready := false
var _selected_char_id := "deadpan-shiba"
var _room_name := ""
var _room_code := ""
var _room_address := ""
var _is_public := true
var _streamer_mode := false
var _mic_mode := "open"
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
	L10n.on_change(Callable(self, "refresh_locale"))
	resized.connect(_on_viewport_resized)

func _default_rules_copy() -> Dictionary:
	return {
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 60,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	}

func _make_comic_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT, outline_px := 3) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", CrooksTheme.zh_black())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK_OUTLINE)
	l.add_theme_constant_override("outline_size", outline_px)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.012, 0.96))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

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
	# Soft 90px feathered top gradient scrim keeping middle 80%+ completely open!
	var top_scrim := TextureRect.new()
	top_scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_scrim.offset_bottom = 90.0
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tgrad := Gradient.new()
	tgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.80),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.30),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
	])
	tgrad.offsets = PackedFloat32Array([0.0, 0.54, 1.0])
	var tgtex := GradientTexture2D.new()
	tgtex.gradient = tgrad
	tgtex.fill_from = Vector2(0.5, 0.0)
	tgtex.fill_to = Vector2(0.5, 1.0)
	tgtex.width = 16
	tgtex.height = 90
	top_scrim.texture = tgtex
	add_child(top_scrim)

	# Soft 136px feathered bottom gradient scrim
	var bot_scrim := TextureRect.new()
	bot_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_scrim.offset_top = -136.0
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var bgrad := Gradient.new()
	bgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.44),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.86),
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

func _style_micro_ghost(btn: Button, accent: Color, active := false) -> void:
	if btn == null:
		return
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(accent.r * 0.45, accent.g * 0.45, accent.b * 0.45, 0.92) if active else Color(0.16, 0.12, 0.135, 0.94)
	norm.border_color = accent if active else Color(0.055, 0.032, 0.038, 1.0)
	norm.border_width_left = 1
	norm.border_width_right = 1
	norm.border_width_top = 1
	norm.border_width_bottom = 2
	norm.set_corner_radius_all(4)
	norm.content_margin_left = 5.0
	norm.content_margin_right = 5.0
	norm.content_margin_top = 1.0
	norm.content_margin_bottom = 2.0

	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.96)
	hov.border_color = CrooksTheme.BRASS_HOT if accent == CrooksTheme.BRASS_GOLD else accent

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if active else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)

func _style_drawer_pill(btn: Button, active: bool, accent: Color = CrooksTheme.BRASS_GOLD) -> void:
	if btn == null:
		return
	var norm := StyleBoxFlat.new()
	norm.set_corner_radius_all(6)
	norm.border_width_left = 2
	norm.border_width_right = 2
	norm.border_width_top = 2
	norm.border_width_bottom = 3
	norm.content_margin_left = 8.0
	norm.content_margin_right = 8.0
	norm.content_margin_top = 3.0
	norm.content_margin_bottom = 3.0
	if active:
		if accent == CrooksTheme.BRASS_GOLD:
			norm.bg_color = Color(0.84, 0.62, 0.22, 1.0)
			norm.border_color = Color(0.08, 0.04, 0.03, 1.0)
		else:
			norm.bg_color = Color(accent.r * 0.72, accent.g * 0.72, accent.b * 0.72, 0.96)
			norm.border_color = Color(0.06, 0.03, 0.03, 1.0)
	else:
		norm.bg_color = Color(0.15, 0.115, 0.128, 0.95)
		norm.border_color = Color(0.055, 0.032, 0.038, 1.0)

	var hov := norm.duplicate() as StyleBoxFlat
	hov.border_color = CrooksTheme.BRASS_GOLD if not active else Color(0.12, 0.06, 0.03, 1.0)
	if not active:
		hov.bg_color = Color(0.22, 0.16, 0.18, 0.98)

	var dis := norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.11, 0.09, 0.10, 0.58)
	dis.border_color = Color(0.06, 0.04, 0.045, 0.60)

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("disabled", dis)

	var dark_ink := Color(0.09, 0.045, 0.025)
	var active_txt_col := dark_ink if (active and accent == CrooksTheme.BRASS_GOLD) else CrooksTheme.PARCHMENT
	btn.add_theme_color_override("font_color", active_txt_col if active else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", active_txt_col if active else CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_disabled_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.55))

func _build_floating_top_bar() -> void:
	_top_bar = HBoxContainer.new()
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 22.0
	_top_bar.offset_right = -22.0
	_top_bar.offset_top = 12.0
	_top_bar.offset_bottom = 56.0
	_top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_bar.add_theme_constant_override("separation", 12)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	# Left: Chunky beveled Leave Button + bold zh_black() Room Name + crimson/gold mode badge
	_leave_btn = CrooksTheme.make_ghost_button(L10n.pick("← 离开房间", "← Leave"), 13, Vector2(106, 36), CrooksTheme.BLOOD_DANGER)
	_leave_btn.focus_mode = Control.FOCUS_ALL
	_leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leave_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		leave_room_requested.emit()
	)
	_top_bar.add_child(_leave_btn)

	var vsep := ColorRect.new()
	vsep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.36)
	vsep.custom_minimum_size = Vector2(2, 22)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(vsep)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_row.add_theme_constant_override("separation", 10)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(title_row)

	_room_name_lbl = _make_comic_title(L10n.pick("私人牌桌", "Private Table"), 21, Color(0.988, 0.878, 0.545), 3)
	_room_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(_room_name_lbl)

	# Crimson/Gold Mode Badge
	_room_meta_badge = PanelContainer.new()
	_room_meta_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_room_meta_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mb_sb := StyleBoxFlat.new()
	mb_sb.bg_color = Color(0.56, 0.12, 0.16, 0.96)
	mb_sb.border_color = CrooksTheme.BRASS_GOLD
	mb_sb.border_width_left = 2
	mb_sb.border_width_right = 2
	mb_sb.border_width_top = 1
	mb_sb.border_width_bottom = 2
	mb_sb.set_corner_radius_all(5)
	mb_sb.content_margin_left = 9.0
	mb_sb.content_margin_right = 9.0
	mb_sb.content_margin_top = 3.0
	mb_sb.content_margin_bottom = 3.0
	_room_meta_badge.add_theme_stylebox_override("panel", mb_sb)
	_room_meta_lbl = CrooksTheme.make_label(L10n.pick("公开 · 标准酒馆", "Public · Standard"), 12, CrooksTheme.BRASS_HOT, false, true)
	_room_meta_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_meta_badge.add_child(_room_meta_lbl)
	title_row.add_child(_room_meta_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(spacer)

	# Right: Burgundy-Velvet Riveted Room Code Ticket + Beveled Rules Drawer Button
	var code_pill := PanelContainer.new()
	code_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_pill.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(12.0, 4.0, true))
	CrooksTheme.attach_poker_frame(code_pill, CrooksTheme.BRASS_GOLD)
	_top_bar.add_child(code_pill)

	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 8)
	crow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_pill.add_child(crow)

	_code_caption_lbl = CrooksTheme.make_label(L10n.pick("房间码", "Code"), 11, CrooksTheme.PARCHMENT, false, true)
	_code_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crow.add_child(_code_caption_lbl)

	_code_lbl = CrooksTheme.make_label("---", 17, CrooksTheme.BRASS_HOT, true, true)
	_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crow.add_child(_code_lbl)

	_streamer_btn = CrooksTheme.make_ghost_button("", 11, Vector2(64, 26), CrooksTheme.BRASS_GOLD)
	_streamer_btn.tooltip_text = L10n.pick("主播模式：隐藏/显示房间码", "Streamer Mode: Hide/Show room code")
	var sbtn_row := HBoxContainer.new()
	sbtn_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sbtn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sbtn_row.add_theme_constant_override("separation", 3)
	sbtn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streamer_eye = _EyeGlyph.new()
	_streamer_lbl = CrooksTheme.make_label(L10n.pick("隐藏", "Hide"), 11, CrooksTheme.PARCHMENT, false, true)
	_streamer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sbtn_row.add_child(_streamer_eye)
	sbtn_row.add_child(_streamer_lbl)
	_streamer_btn.add_child(sbtn_row)
	_streamer_btn.pressed.connect(_on_streamer_toggle_pressed)
	crow.add_child(_streamer_btn)

	_copy_code_btn = CrooksTheme.make_ghost_button(L10n.pick("复制", "Copy"), 11, Vector2(56, 26), CrooksTheme.BRASS_GOLD)
	_copy_code_btn.pressed.connect(_on_copy_code_pressed)
	crow.add_child(_copy_code_btn)

	_rules_toggle_btn = CrooksTheme.make_ghost_button(L10n.pick("赌桌规矩", "Rules"), 13, Vector2(96, 36), CrooksTheme.BRASS_GOLD)
	_rules_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	# Style C floating comic-bordered seat plate with warm gold rim when Ready/Speaking
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(198, 66)
	plate.size = Vector2(198, 66)
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.add_theme_stylebox_override("panel", _make_plate_style(false, false, false))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 4)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(root_v)

	# Row 1: Emerald/Gold Ready Seal + Host Crown + Bold Name + Chunky Micro Mute/Kick
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top)

	var status_glyph := _ReadyStatusGlyph.new()
	top.add_child(status_glyph)

	var crown := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT, Vector2(14, 11))
	crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crown.visible = false
	top.add_child(crown)

	var name_lbl := CrooksTheme.make_label(L10n.pick("AI 补位", "AI Bot"), 14, CrooksTheme.ASH_MUTED, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)

	var mute_btn := Button.new()
	mute_btn.text = L10n.pick("静音", "Mute")
	mute_btn.focus_mode = Control.FOCUS_NONE
	mute_btn.custom_minimum_size = Vector2(40, 20)
	mute_btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	mute_btn.add_theme_font_size_override("font_size", 10)
	_style_micro_ghost(mute_btn, CrooksTheme.BRASS_GOLD, false)
	mute_btn.visible = false
	mute_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var this_seat := seat_idx
	mute_btn.pressed.connect(func() -> void: _on_seat_mute_pressed(this_seat))
	top.add_child(mute_btn)

	var kick_btn := Button.new()
	kick_btn.text = L10n.pick("踢", "Kick")
	kick_btn.focus_mode = Control.FOCUS_NONE
	kick_btn.custom_minimum_size = Vector2(30, 20)
	kick_btn.tooltip_text = L10n.pick("请离牌桌", "Kick from table")
	kick_btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	kick_btn.add_theme_font_size_override("font_size", 10)
	_style_micro_ghost(kick_btn, CrooksTheme.BLOOD_DANGER, false)
	kick_btn.visible = false
	kick_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	kick_btn.pressed.connect(func() -> void: _on_seat_kick_pressed(this_seat))
	top.add_child(kick_btn)

	# Row 2: Role / Ready subtag
	var default_cid: String = GameCore.CHARACTER_ORDER[seat_idx % GameCore.CHARACTER_ORDER.size()]
	var sub_lbl := CrooksTheme.make_label(L10n.pick("AI 补位 · %s", "AI Bot · %s", [L10n.char_name(default_cid)]), 11, CrooksTheme.ASH_MUTED, false, false)
	sub_lbl.clip_text = true
	root_v.add_child(sub_lbl)

	# Row 3: Live 3px RMS voice bar
	var voice_bar := _SlimVoiceBar.new()
	root_v.add_child(voice_bar)

	return {
		"seat_idx": seat_idx,
		"plate": plate,
		"status_glyph": status_glyph,
		"crown": crown,
		"name_lbl": name_lbl,
		"sub_lbl": sub_lbl,
		"voice_bar": voice_bar,
		"mute_btn": mute_btn,
		"kick_btn": kick_btn,
		"peer_id": 0,
		"pid": "p%d" % seat_idx,
		"player_name": "",
		"is_highlighted": false,
		"is_speaking": false,
		"is_host_seat": false,
	}

func _make_plate_style(bright := false, speaking := false, burgundy := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if burgundy:
		sb.bg_color = Color(0.245, 0.068, 0.102, 0.94)
	else:
		sb.bg_color = Color(0.115, 0.088, 0.098, 0.92)
	if speaking:
		sb.border_color = CrooksTheme.BRASS_HOT
	elif bright:
		sb.border_color = CrooksTheme.BRASS_GOLD
	else:
		sb.border_color = Color(0.052, 0.032, 0.036, 1.0)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(7)
	sb.shadow_color = Color(CrooksTheme.BRASS_GOLD.r * 0.40, CrooksTheme.BRASS_GOLD.g * 0.28, 0.08, 0.58) if speaking else Color(0.03, 0.015, 0.018, 0.72)
	sb.shadow_size = 8 if speaking else 6
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 11.0
	sb.content_margin_right = 11.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 5.0
	return sb

func _make_portrait_comic_shell(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.035, 0.04, 1.0)
	sb.border_color = CrooksTheme.BRASS_HOT if selected else Color(0.055, 0.032, 0.038, 1.0)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(1.0)
	sb.shadow_color = Color(CrooksTheme.BRASS_GOLD.r * 0.5, CrooksTheme.BRASS_GOLD.g * 0.35, 0.1, 0.65) if selected else Color(0.03, 0.015, 0.015, 0.72)
	sb.shadow_size = 8 if selected else 5
	sb.shadow_offset = Vector2(0, 3)
	return sb

func _build_bottom_action_dock() -> void:
	_bottom_dock = PanelContainer.new()
	_bottom_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_dock.offset_left = 24.0
	_bottom_dock.offset_right = -24.0
	_bottom_dock.offset_top = -76.0
	_bottom_dock.offset_bottom = -12.0
	_bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_bottom_dock)

	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_CENTER
	arow.add_theme_constant_override("separation", 14)
	arow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock.add_child(arow)

	# Left: 4 thick-ink gold-bordered 46x48 portrait slots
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
		btn.custom_minimum_size = Vector2(46, 48)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = str(prof.get("name", cid))
		var empty_sb := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)

		var outer_box := PanelContainer.new()
		outer_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		outer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer_box.add_theme_stylebox_override("panel", _make_portrait_comic_shell(false))
		btn.add_child(outer_box)

		var frame := CrooksTheme.make_portrait_frame(cid, Vector2(42, 42), false)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		outer_box.add_child(frame)

		# Subtle muted overlay when taken by another human
		var taken_veil := ColorRect.new()
		taken_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		taken_veil.offset_left = 2.0
		taken_veil.offset_top = 2.0
		taken_veil.offset_right = -2.0
		taken_veil.offset_bottom = -3.0
		taken_veil.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.62)
		taken_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		taken_veil.visible = false
		btn.add_child(taken_veil)

		# Bottom name strip inside portrait
		var name_bar := ColorRect.new()
		name_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_bar.offset_top = -15.0
		name_bar.offset_left = 2.0
		name_bar.offset_right = -2.0
		name_bar.offset_bottom = -3.0
		name_bar.color = Color(0.06, 0.03, 0.035, 0.84)
		name_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(name_bar)

		var name_lbl := CrooksTheme.make_label(L10n.char_name(cid), 9, CrooksTheme.PARCHMENT, false, true)
		name_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_top = -15.0
		name_lbl.offset_bottom = -2.0
		name_lbl.clip_text = true
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.add_child(name_lbl)

		var this_cid: String = cid
		btn.pressed.connect(func() -> void: _on_char_btn_pressed(this_cid))
		chars_row.add_child(btn)
		_char_btns.append({
			"cid": cid,
			"base_name": L10n.char_name(cid),
			"btn": btn,
			"outer_box": outer_box,
			"frame": frame,
			"taken_veil": taken_veil,
			"name_lbl": name_lbl,
		})

	var sp_l := Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(sp_l)

	# Center: Chunky riveted voice control pill
	var mic_pill := PanelContainer.new()
	mic_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_pill.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(12.0, 5.0, false))
	CrooksTheme.attach_poker_frame(mic_pill, CrooksTheme.BRASS_GOLD)
	arow.add_child(mic_pill)

	var mic_row := HBoxContainer.new()
	mic_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mic_row.add_theme_constant_override("separation", 8)
	mic_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mic_pill.add_child(mic_row)

	_mic_glyph = _MicGlyph.new(Vector2(18, 18))
	mic_row.add_child(_mic_glyph)

	_mic_meter = _MicLevelMeter.new(10, Vector2(68, 10))
	mic_row.add_child(_mic_meter)

	_mic_mute_btn = Button.new()
	_mic_mute_btn.text = L10n.pick("麦克风：开 [M]", "Mic: ON [M]")
	_mic_mute_btn.focus_mode = Control.FOCUS_ALL
	_mic_mute_btn.custom_minimum_size = Vector2(130, 30)
	_mic_mute_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mic_mute_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_mic_mute_btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	_mic_mute_btn.add_theme_font_size_override("font_size", 12)
	_mic_mute_btn.tooltip_text = L10n.pick("点击关闭麦克风 [M]", "Click to mute mic [M]")
	_mic_mute_btn.pressed.connect(_on_toggle_mic_mute)
	mic_row.add_child(_mic_mute_btn)

	var sp_r := Control.new()
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(sp_r)

	# Right: Unready reason whisper + Iconic crimson-gold 3D Primary CTA (do NOT override styleboxes!)
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_END
	cta_row.add_theme_constant_override("separation", 12)
	cta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(cta_row)

	_start_reason_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BRASS_HOT, false, true)
	_start_reason_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_start_reason_lbl.visible = false
	cta_row.add_child(_start_reason_lbl)

	_primary_cta_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("开始牌局", "START MATCH"), Vector2(210, 46))
	_primary_cta_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	cta_row.add_child(_primary_cta_btn)

func _build_rules_drawer() -> void:
	_rules_drawer = PanelContainer.new()
	_rules_drawer.anchor_left = 1.0
	_rules_drawer.anchor_right = 1.0
	_rules_drawer.anchor_top = 0.0
	_rules_drawer.anchor_bottom = 1.0
	_rules_drawer.offset_left = -336.0
	_rules_drawer.offset_right = -16.0
	_rules_drawer.offset_top = 64.0
	_rules_drawer.offset_bottom = -88.0
	_rules_drawer.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0, 14.0, false))
	CrooksTheme.attach_poker_frame(_rules_drawer, CrooksTheme.BRASS_GOLD)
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
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hdr)

	_rules_title_lbl = _make_comic_title(L10n.pick("赌桌规矩", "TABLE RULES"), 18, CrooksTheme.BRASS_HOT, 3)
	_rules_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_rules_title_lbl)

	_rules_readonly_lbl = CrooksTheme.make_label(L10n.pick("仅房主可改", "Host only"), 11, CrooksTheme.ASH_MUTED, false, true)
	_rules_readonly_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_rules_readonly_lbl)

	_rules_close_btn = CrooksTheme.make_ghost_button(L10n.pick("收起", "Hide"), 11, Vector2(54, 26), CrooksTheme.ASH_MUTED)
	_rules_close_btn.pressed.connect(func() -> void: _set_rules_drawer_open(false, true))
	hdr.add_child(_rules_close_btn)

	var rule_line := ColorRect.new()
	rule_line.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.30)
	rule_line.custom_minimum_size = Vector2(0, 2)
	rule_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule_line)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(p_row)

	_preset_btns.clear()
	for pid_key in ["standard", "blitz", "chaos"]:
		var pb := Button.new()
		pb.text = _preset_label(pid_key)
		pb.focus_mode = Control.FOCUS_ALL
		pb.custom_minimum_size = Vector2(78, 30)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pb.add_theme_font_override("font", CrooksTheme.zh_bold())
		pb.add_theme_font_size_override("font_size", 12)
		_style_drawer_pill(pb, false)
		var this_pid: String = pid_key
		pb.pressed.connect(func() -> void: _on_preset_pressed(this_pid))
		p_row.add_child(pb)
		_preset_btns[pid_key] = pb

	_rule_val_lbls.clear()
	_rule_step_btns.clear()
	_rule_toggle_btns.clear()

	v.add_child(_build_stepper_row(L10n.pick("初始筹码", "Starting Chips"), "starting_chips", -100, 100))
	v.add_child(_build_stepper_row(L10n.pick("基础房租", "Base Rent"), "base_rent", -100, 100))
	v.add_child(_build_stepper_row(L10n.pick("每夜轮数", "Rounds / Night"), "rounds_per_night", -1, 1))
	v.add_child(_build_stepper_row(L10n.pick("回合限时", "Turn Timer"), "turn_timeout_sec", -1, 1))
	v.add_child(_build_toggle_row(L10n.pick("老千牌开关", "Cheat Cards"), "cheat_cards_enabled"))
	v.add_child(_build_toggle_row(L10n.pick("死亡观众语音隔离", "Dead Voice Isolation"), "spectator_voice_isolation"))

func _build_stepper_row(label_text: String, key: String, dec_step: int, inc_step: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := CrooksTheme.make_label(label_text, 13, CrooksTheme.PARCHMENT, false, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rule_row_lbls[key] = lbl
	row.add_child(lbl)

	var minus_btn := CrooksTheme.make_ghost_button("-", 13, Vector2(30, 28), CrooksTheme.BRASS_GOLD)
	minus_btn.add_theme_font_override("font", CrooksTheme.display_num())
	minus_btn.pressed.connect(func() -> void: _step_rule_value(key, dec_step))
	row.add_child(minus_btn)
	_rule_step_btns.append(minus_btn)

	var val_lbl := CrooksTheme.make_label("", 13, CrooksTheme.BRASS_HOT, true, true)
	val_lbl.custom_minimum_size = Vector2(64, 28)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val_lbl)
	_rule_val_lbls[key] = val_lbl

	var plus_btn := CrooksTheme.make_ghost_button("+", 13, Vector2(30, 28), CrooksTheme.BRASS_GOLD)
	plus_btn.add_theme_font_override("font", CrooksTheme.display_num())
	plus_btn.pressed.connect(func() -> void: _step_rule_value(key, inc_step))
	row.add_child(plus_btn)
	_rule_step_btns.append(plus_btn)
	return row

func _build_toggle_row(label_text: String, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := CrooksTheme.make_label(label_text, 13, CrooksTheme.PARCHMENT, false, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rule_row_lbls[key] = lbl
	row.add_child(lbl)

	var tbtn := Button.new()
	tbtn.text = L10n.t("common.on")
	tbtn.focus_mode = Control.FOCUS_ALL
	tbtn.custom_minimum_size = Vector2(74, 28)
	tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tbtn.add_theme_font_override("font", CrooksTheme.zh_bold())
	tbtn.add_theme_font_size_override("font_size", 12)
	_style_drawer_pill(tbtn, true, CrooksTheme.FELT_SAFE)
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
	var safe_top: float = 64.0
	if _top_bar != null and _top_bar.size.y > 0.0:
		safe_top = maxf(safe_top, _top_bar.get_rect().end.y + 10.0)
	var safe_bot_y: float = vp_h - 88.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		safe_bot_y = minf(safe_bot_y, _bottom_dock.get_rect().position.y - 10.0)
	safe_bot_y = maxf(safe_top + 120.0, safe_bot_y)
	_rules_drawer.offset_top = safe_top
	_rules_drawer.offset_bottom = safe_bot_y - vp_h

func set_rules_drawer_open(open: bool, animate := true) -> void:
	_set_rules_drawer_open(open, animate)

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
	var xs := [0.19, 0.40, 0.60, 0.81]
	var dock_top := vp.y - 88.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		dock_top = minf(dock_top, _bottom_dock.get_rect().position.y - 12.0)
	for i in range(_seat_plates.size()):
		var plate: PanelContainer = _seat_plates[i]
		var pw: float = maxf(plate.size.x, plate.custom_minimum_size.x)
		var ph: float = maxf(plate.size.y, plate.custom_minimum_size.y)
		var px := clampf(vp.x * float(xs[i]) - pw * 0.5, 16.0, vp.x - pw - 16.0)
		var py := clampf(dock_top - ph, vp.y * 0.54, dock_top - ph)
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
			occ[cid] = str(s.get("name", L10n.pick("牌友", "Player")))
	return occ

func _refresh_char_buttons() -> void:
	var occ := _get_occupied_chars_by_others()
	for entry in _char_btns:
		var cid: String = str(entry["cid"])
		var base_name: String = L10n.char_name(cid)
		entry["base_name"] = base_name
		var btn: Button = entry["btn"]
		var outer_box: PanelContainer = entry["outer_box"]
		var frame: Control = entry["frame"]
		var taken_veil: ColorRect = entry["taken_veil"]
		var name_lbl: Label = entry["name_lbl"]
		name_lbl.text = base_name
		var sel := (cid == _selected_char_id)
		var taken := occ.has(cid)

		outer_box.add_theme_stylebox_override("panel", _make_portrait_comic_shell(sel))
		CrooksTheme.update_portrait_frame(frame, cid, sel)
		taken_veil.visible = taken and not sel
		frame.modulate = Color(0.70, 0.66, 0.62, 0.78) if (taken and not sel) else Color.WHITE
		name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else (CrooksTheme.ASH_MUTED if taken else CrooksTheme.PARCHMENT))
		if sel:
			btn.tooltip_text = L10n.pick("当前角色：%s", "Selected: %s", [base_name])
		elif taken:
			btn.tooltip_text = L10n.pick("%s 已被 %s 选用", "%s is taken by %s", [base_name, str(occ[cid])])
		else:
			btn.tooltip_text = L10n.pick("切换角色：%s", "Pick %s", [base_name])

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
		_code_caption_lbl.text = L10n.pick("房间码", "Code")
		_code_lbl.text = "••••••" if _streamer_mode else CrooksTheme.format_room_code(_room_code)
	else:
		_code_caption_lbl.text = L10n.pick("局域网", "LAN")
		var raw_addr := _room_address.strip_edges()
		if raw_addr.is_empty():
			_code_lbl.text = "---"
		else:
			_code_lbl.text = _mask_address(raw_addr) if _streamer_mode else raw_addr
	_code_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED if _streamer_mode else CrooksTheme.BRASS_HOT)
	_streamer_eye.is_masked = _streamer_mode
	_streamer_lbl.text = L10n.pick("显示", "Show") if _streamer_mode else L10n.pick("隐藏", "Hide")
	_streamer_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if _streamer_mode else CrooksTheme.PARCHMENT)

func _refresh_room_header() -> void:
	if _room_name_lbl == null:
		return
	_room_name_lbl.text = _room_name if not _room_name.strip_edges().is_empty() else L10n.pick("私人牌桌", "Private Table")
	var vis_txt := L10n.pick("公开", "Public") if _is_public else L10n.pick("私密", "Private")
	var preset_txt := _preset_label(_active_preset)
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
	_copy_code_btn.text = L10n.pick("已复制", "Copied")
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.5)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_code_btn):
				_copy_code_btn.text = L10n.pick("复制", "Copy")
		)

func _on_char_btn_pressed(cid: String) -> void:
	ui_sfx.emit("click")
	_selected_char_id = cid
	_refresh_char_buttons()
	character_change_requested.emit(cid)

func _style_mic_toggle_btn(btn: Button, muted: bool) -> void:
	if btn == null:
		return
	var norm := StyleBoxFlat.new()
	norm.set_corner_radius_all(6)
	norm.border_width_left = 2
	norm.border_width_right = 2
	norm.border_width_top = 2
	norm.border_width_bottom = 3
	norm.content_margin_left = 10.0
	norm.content_margin_right = 10.0
	norm.content_margin_top = 3.0
	norm.content_margin_bottom = 4.0

	var hov := norm.duplicate() as StyleBoxFlat
	if muted:
		norm.bg_color = Color(0.30, 0.06, 0.08, 0.96)
		norm.border_color = CrooksTheme.BLOOD_DANGER
		norm.shadow_color = Color(0.04, 0.012, 0.015, 0.65)
		norm.shadow_size = 4
		norm.shadow_offset = Vector2(0, 2)
		hov.bg_color = Color(0.42, 0.085, 0.11, 0.98)
		hov.border_color = Color(0.96, 0.36, 0.30, 1.0)
	else:
		norm.bg_color = Color(0.10, 0.34, 0.22, 0.96)
		norm.border_color = CrooksTheme.FELT_SAFE
		norm.shadow_color = Color(0.08, 0.28, 0.16, 0.48)
		norm.shadow_size = 5
		norm.shadow_offset = Vector2(0, 2)
		hov.bg_color = Color(0.14, 0.44, 0.29, 0.98)
		hov.border_color = CrooksTheme.BRASS_HOT

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("pressed", hov)

	var txt_col := Color(1.0, 0.80, 0.76) if muted else CrooksTheme.BRASS_HOT
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if muted else CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", Color.WHITE if muted else CrooksTheme.BRASS_HOT)

func _on_toggle_mic_mute() -> void:
	ui_sfx.emit("click")
	_mic_muted = not _mic_muted
	_refresh_mic_ui()
	if _mic_mute_btn != null and is_inside_tree():
		_mic_mute_btn.pivot_offset = _mic_mute_btn.size * 0.5
		if _mic_btn_tw != null and _mic_btn_tw.is_valid():
			_mic_btn_tw.kill()
		_mic_btn_tw = create_tween()
		_mic_btn_tw.tween_property(_mic_mute_btn, "scale", Vector2(0.95, 0.95), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_mic_btn_tw.tween_property(_mic_mute_btn, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	mic_mute_toggled.emit(_mic_muted)

func _refresh_mic_ui() -> void:
	if _mic_mute_btn == null:
		return
	_mic_mute_btn.text = L10n.pick("麦克风：关 [M]", "Mic: OFF [M]") if _mic_muted else L10n.pick("麦克风：开 [M]", "Mic: ON [M]")
	_mic_mute_btn.tooltip_text = L10n.pick("点击开启麦克风 [M]", "Click to unmute mic [M]") if _mic_muted else L10n.pick("点击关闭麦克风 [M]", "Click to mute mic [M]")
	_style_mic_toggle_btn(_mic_mute_btn, _mic_muted)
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
			_primary_cta_btn.text = L10n.pick("取消倒计时 (%ds)", "Cancel (%ds)", [_countdown_sec])
			_primary_cta_btn.tooltip_text = L10n.pick("点击取消开局倒计时", "Cancel start countdown")
			_start_reason_lbl.visible = false
		else:
			var can_ok := bool(_can_start.get("ok", true))
			var reason := str(_can_start.get("reason", ""))
			_primary_cta_btn.disabled = not can_ok
			_primary_cta_btn.text = L10n.pick("开始牌局", "START MATCH")
			_primary_cta_btn.tooltip_text = reason if not can_ok else L10n.pick("开始本局牌桌", "Start this match")
			_start_reason_lbl.visible = (not can_ok) and (not reason.is_empty())
			_start_reason_lbl.text = reason
	else:
		_primary_cta_btn.disabled = false
		_start_reason_lbl.visible = _countdown_sec > 0
		if _countdown_sec > 0:
			_start_reason_lbl.text = L10n.pick("即将发牌：%ds…", "Dealing in %ds…", [_countdown_sec])
		_primary_cta_btn.text = L10n.pick("取消准备", "UNREADY") if _local_ready else L10n.pick("准备就绪", "READY UP")
		_primary_cta_btn.tooltip_text = L10n.pick("切换准备状态", "Toggle ready status")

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
	var timeout_s := int(_rules.get("turn_timeout_sec", 60))

	_rules_toggle_btn.text = L10n.pick("赌桌规矩", "Rules") if _is_host else L10n.pick("查看规矩", "View Rules")
	_rules_readonly_lbl.visible = not _is_host

	for raw_key in _preset_btns.keys():
		var k: String = str(raw_key)
		var pb: Button = _preset_btns[k]
		var sel: bool = (k == _active_preset)
		pb.text = _preset_label(k)
		pb.disabled = not _is_host
		_style_drawer_pill(pb, sel, CrooksTheme.BRASS_GOLD)

	if _rule_val_lbls.has("starting_chips"):
		_rule_val_lbls["starting_chips"].text = CrooksTheme.format_dollars(chips)
	if _rule_val_lbls.has("base_rent"):
		_rule_val_lbls["base_rent"].text = CrooksTheme.format_dollars(rent)
	if _rule_val_lbls.has("rounds_per_night"):
		_rule_val_lbls["rounds_per_night"].text = L10n.pick("%d 轮", "%d rds", [rounds])
	if _rule_val_lbls.has("turn_timeout_sec"):
		_rule_val_lbls["turn_timeout_sec"].text = "%ds" % timeout_s

	for sb in _rule_step_btns:
		sb.disabled = not _is_host

	for raw_k in _rule_toggle_btns.keys():
		var k: String = str(raw_k)
		var tb: Button = _rule_toggle_btns[k]
		var on := bool(_rules.get(k, false))
		tb.disabled = not _is_host
		tb.text = L10n.t("common.on") if on else L10n.t("common.off")
		_style_drawer_pill(tb, on, CrooksTheme.FELT_SAFE if on else CrooksTheme.ASH_MUTED)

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
	var vbar: _SlimVoiceBar = entry["voice_bar"]
	vbar.muted = muted
	mute_btn.text = L10n.pick("已静", "Muted") if muted else L10n.pick("静音", "Mute")
	_style_micro_ghost(mute_btn, CrooksTheme.BLOOD_DANGER if muted else CrooksTheme.BRASS_GOLD, muted)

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
		var char_name: String = L10n.char_name(cid)

		entry["pid"] = pid
		entry["peer_id"] = peer_id
		var raw_name := str(s.get("name", "")).strip_edges()
		entry["player_name"] = raw_name

		var is_self := (pid == _local_pid and is_human)
		if is_self:
			_local_ready = is_ready
			_selected_char_id = cid

		var plate: PanelContainer = entry["plate"]
		var status_glyph: _ReadyStatusGlyph = entry["status_glyph"]
		var crown: Control = entry["crown"]
		var name_lbl: Label = entry["name_lbl"]
		var sub_lbl: Label = entry["sub_lbl"]
		var voice_bar: _SlimVoiceBar = entry["voice_bar"]
		var mute_btn: Button = entry["mute_btn"]
		var kick_btn: Button = entry["kick_btn"]

		crown.visible = seat_is_host

		if is_human:
			var disp := raw_name if not raw_name.is_empty() else char_name
			if is_self and not disp.ends_with("(你)") and not disp.ends_with("(You)"):
				disp += L10n.pick(" (你)", " (You)")
			name_lbl.text = disp
			name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if is_self else CrooksTheme.PARCHMENT)
		else:
			name_lbl.text = char_name
			name_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)

		if seat_is_host:
			status_glyph.state = "host"
			sub_lbl.text = L10n.pick("房主 · %s", "Host · %s", [char_name])
			sub_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
		elif is_human and is_ready:
			status_glyph.state = "ready"
			sub_lbl.text = L10n.pick("已准备 · %s", "Ready · %s", [char_name])
			sub_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		elif is_human:
			status_glyph.state = "unready"
			sub_lbl.text = L10n.pick("未准备 · %s", "Not Ready · %s", [char_name])
			sub_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
		else:
			status_glyph.state = "ai"
			sub_lbl.text = L10n.pick("AI 自动补位", "AI Bot Fill")
			sub_lbl.add_theme_color_override("font_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.78))

		var rms_val: float = float(_speaker_rms.get(i, 0.0)) if is_human else 0.0
		var speaking := is_human and rms_val > 0.08 and not _is_seat_muted(i, pid, peer_id)
		var highlighted := is_human and (seat_is_host or is_ready)
		entry["is_highlighted"] = highlighted
		entry["is_speaking"] = speaking
		entry["is_host_seat"] = seat_is_host
		plate.add_theme_stylebox_override("panel", _make_plate_style(highlighted, speaking, seat_is_host))

		voice_bar.visible = is_human
		voice_bar.level = rms_val

		var show_remote := is_human and not is_self
		mute_btn.visible = show_remote
		kick_btn.visible = show_remote and _is_host and (not seat_is_host) and (peer_id > 1)
		if show_remote:
			_refresh_seat_audio_controls(i)

	_refresh_char_buttons()
	_refresh_primary_cta()

# --- Public API ---

func refresh_locale() -> void:
	if _leave_btn != null:
		_leave_btn.text = L10n.pick("← 离开房间", "← Leave")
	if _streamer_btn != null:
		_streamer_btn.tooltip_text = L10n.pick("主播模式：隐藏/显示房间码", "Streamer Mode: Hide/Show room code")
	if _copy_code_btn != null:
		_copy_code_btn.text = L10n.pick("复制", "Copy")
	if _rules_title_lbl != null:
		_rules_title_lbl.text = L10n.pick("赌桌规矩", "TABLE RULES")
	if _rules_readonly_lbl != null:
		_rules_readonly_lbl.text = L10n.pick("仅房主可改", "Host only")
	if _rules_close_btn != null:
		_rules_close_btn.text = L10n.pick("收起", "Hide")
	var row_map := {
		"starting_chips": L10n.pick("初始筹码", "Starting Chips"),
		"base_rent": L10n.pick("基础房租", "Base Rent"),
		"rounds_per_night": L10n.pick("每夜轮数", "Rounds / Night"),
		"turn_timeout_sec": L10n.pick("回合限时", "Turn Timer"),
		"cheat_cards_enabled": L10n.pick("老千牌开关", "Cheat Cards"),
		"spectator_voice_isolation": L10n.pick("死亡观众语音隔离", "Dead Voice Isolation"),
	}
	for k in row_map.keys():
		if _rule_row_lbls.has(k) and _rule_row_lbls[k] is Label:
			(_rule_row_lbls[k] as Label).text = str(row_map[k])
	for entry in _seat_entries:
		var kb: Button = entry["kick_btn"]
		kb.text = L10n.pick("踢", "Kick")
		kb.tooltip_text = L10n.pick("请离牌桌", "Kick from table")
	_refresh_code_display()
	_refresh_room_header()
	_refresh_rules_ui()
	_refresh_mic_ui()
	_refresh_char_buttons()
	_refresh_primary_cta()
	if not _current_seats.is_empty():
		_update_seats(_current_seats)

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
	if not _last_anchors.is_empty():
		update_seat_anchors(_last_anchors)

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

	var dock_top := vp.y - 88.0
	if _bottom_dock != null and _bottom_dock.size.y > 0.0:
		dock_top = minf(dock_top, _bottom_dock.get_rect().position.y - 12.0)
	var min_plate_y := 64.0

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
		var foot: Vector2 = a.get("foot", Vector2(vp.x * (0.19 + 0.205 * float(i)), dock_top - 66.0))
		var pw: float = maxf(plate.size.x, plate.custom_minimum_size.x)
		var ph: float = maxf(plate.size.y, plate.custom_minimum_size.y)
		var max_py := maxf(min_plate_y, dock_top - ph)
		var px := clampf(foot.x - pw * 0.5, 16.0, vp.x - pw - 16.0)
		var py := clampf(foot.y + 8.0, maxf(min_plate_y, vp.y * 0.52), max_py)
		plate.position = Vector2(px, py)

func set_voice_rms(seat_idx: int, rms: float) -> void:
	if seat_idx < 0 or seat_idx >= _seat_entries.size():
		return
	var clamped := clampf(rms, 0.0, 1.0)
	_speaker_rms[seat_idx] = clamped
	var entry: Dictionary = _seat_entries[seat_idx]
	var vbar: _SlimVoiceBar = entry["voice_bar"]
	if vbar != null:
		vbar.level = clamped
	var muted := _is_seat_muted(seat_idx, str(entry.get("pid", "")), int(entry.get("peer_id", 0)))
	var now_speaking := (clamped > 0.08) and (not muted)
	if bool(entry.get("is_speaking", false)) != now_speaking:
		entry["is_speaking"] = now_speaking
		var plate: PanelContainer = entry["plate"]
		plate.add_theme_stylebox_override(
			"panel",
			_make_plate_style(bool(entry.get("is_highlighted", false)), now_speaking, bool(entry.get("is_host_seat", false)))
		)

func set_local_mic_level(rms: float, transmitting: bool) -> void:
	_mic_rms = clampf(rms, 0.0, 1.0)
	_mic_transmitting = transmitting
	if _mic_meter != null:
		_mic_meter.level = _mic_rms
	if _mic_glyph != null:
		_mic_glyph.active = transmitting and not _mic_muted
	for i in range(_seat_entries.size()):
		if str(_seat_entries[i].get("pid", "")) == _local_pid:
			set_voice_rms(i, 0.0 if _mic_muted else _mic_rms)
			break

func set_mic_state(mode: String, muted: bool) -> void:
	var clean := mode.strip_edges().to_lower()
	_mic_mode = "ptt" if clean == "ptt" else "open"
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
