class_name PauseOverlay
extends Control

## Left-Curtain 1920s Art-Deco Noir Pause & Multiplayer Active Menu for Crook's Bar.
## - Single-Player Mode: Classic left-curtain pause menu (继续牌局 / 酒馆法则 / 设置 / 音效·开/关 / 返回主菜单).
## - Multiplayer Active Menu Mode:
##   * Prominent top live banner ("联机进行中 · 计时未暂停") + urgent turn countdown indicator
##   * Left menu (继续牌局 / 酒馆法则 / 设置 / 离开房间 or 解散房间)
##   * Right compact "本桌玩家与房间" card with Streamer Mode masked address + copy button
##     and 4 seat strips with per-player Mute toggle and Host-only Kick button.

signal resume_requested
signal guide_requested
signal toggle_mute_requested
signal return_title_requested
signal settings_requested()
signal peer_mute_toggled(pid: int, muted: bool)
signal peer_kick_requested(peer_id: int, player_name: String)
signal copy_address_requested()
signal streamer_mode_toggled(enabled: bool)
signal ui_sfx(key: String)

## Pulsing live status beacon dot for multiplayer banner (zero emojis!)
class _LiveBeacon extends Control:
	var accent := CrooksTheme.BRASS_HOT:
		set(v):
			accent = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(12, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 5.2, Color(accent.r, accent.g, accent.b, 0.28))
		draw_circle(c, 3.0, accent)

## Custom etched open / slashed eye icon for Streamer Mode address toggle (zero emojis!)
class _EyeGlyph extends Control:
	var hidden_mode := false:
		set(v):
			hidden_mode = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(18, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD if hidden_mode else CrooksTheme.BRASS_HOT
		# Almond eye contour
		var top_pts := PackedVector2Array([
			c + Vector2(-7.0, 0.0),
			c + Vector2(-3.2, -4.0),
			c + Vector2(3.2, -4.0),
			c + Vector2(7.0, 0.0),
		])
		var bot_pts := PackedVector2Array([
			c + Vector2(-7.0, 0.0),
			c + Vector2(-3.2, 4.0),
			c + Vector2(3.2, 4.0),
			c + Vector2(7.0, 0.0),
		])
		draw_polyline(top_pts, col, 1.4, true)
		draw_polyline(bot_pts, col, 1.4, true)
		draw_circle(c, 2.2, col)
		if hidden_mode:
			draw_line(c + Vector2(-6.5, -5.5), c + Vector2(6.5, 5.5), CrooksTheme.BLOOD_DANGER, 1.8, true)

var _col: VBoxContainer
var _title_lbl: Label
var _sub_lbl: Label
var _items: Array[Dictionary] = []
var _mute_btn: Button
var _leave_btn: Button
var _selected_idx := 0

# Multiplayer Active Menu widgets
var _live_banner: PanelContainer
var _live_beacon: _LiveBeacon
var _live_main_lbl: Label
var _live_timer_sep: ColorRect
var _live_timer_lbl: Label
var _live_pulse_tw: Tween = null

var _room_card: PanelContainer
var _addr_cap_lbl: Label
var _addr_lbl: Label
var _eye_btn: Button
var _eye_glyph: _EyeGlyph
var _copy_btn: Button
var _copy_reset_tw: Tween = null
var _seats_box: VBoxContainer

# Network context state
var _is_network := false
var _is_host := false
var _room_code := ""
var _room_address := ""
var _streamer_mode := false
var _seats: Array = []
var _muted_pids: Dictionary = {}
var _turn_remaining := 0.0
var _is_my_turn := false
var _ctx_local_pid := ""
var _ctx_local_seat := -1
var _ctx_local_peer_id := -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	var veil := TextureRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.92),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.74),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.48),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.40, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	veil.texture = gtex
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(veil)

	_build_live_banner()
	_build_left_menu()
	_build_room_card()
	_build_keycap_hints()
	_apply_mode_layout()

func _build_live_banner() -> void:
	_live_banner = PanelContainer.new()
	_live_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_live_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_live_banner.offset_top = 24.0
	_live_banner.offset_bottom = 62.0
	_live_banner.offset_left = -220.0
	_live_banner.offset_right = 220.0
	_live_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_banner.visible = false
	_live_banner.add_theme_stylebox_override("panel", _make_live_pill_style(CrooksTheme.BRASS_GOLD))
	add_child(_live_banner)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_banner.add_child(row)

	_live_beacon = _LiveBeacon.new()
	row.add_child(_live_beacon)

	_live_main_lbl = CrooksTheme.make_label("联机进行中 · 计时未暂停", 14, CrooksTheme.BRASS_HOT, false, true)
	_live_main_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_live_main_lbl)

	_live_timer_sep = ColorRect.new()
	_live_timer_sep.color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55)
	_live_timer_sep.custom_minimum_size = Vector2(1, 16)
	_live_timer_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_live_timer_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_timer_sep.visible = false
	row.add_child(_live_timer_sep)

	_live_timer_lbl = CrooksTheme.make_label("", 14, CrooksTheme.BRASS_HOT, true, true)
	_live_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_live_timer_lbl.visible = false
	row.add_child(_live_timer_lbl)

func _make_live_pill_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(CrooksTheme.INK_DEEP.r, accent.r, 0.18),
		lerpf(CrooksTheme.INK_DEEP.g, accent.g, 0.18),
		lerpf(CrooksTheme.INK_DEEP.b, accent.b, 0.18),
		0.92
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.88)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.72)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb

func _build_left_menu() -> void:
	_col = VBoxContainer.new()
	_col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_col.offset_left = 78.0
	_col.offset_right = 426.0
	_col.offset_top = -170.0
	_col.offset_bottom = 170.0
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", 6)
	add_child(_col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var seal := TextureRect.new()
		seal.texture = crest_tex
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.custom_minimum_size = Vector2(40, 40)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(seal)

	var hstack := VBoxContainer.new()
	hstack.alignment = BoxContainer.ALIGNMENT_CENTER
	hstack.add_theme_constant_override("separation", 1)
	_title_lbl = CrooksTheme.make_label("暂 停", 30, CrooksTheme.BRASS_HOT, false, true)
	_sub_lbl = CrooksTheme.make_label("TAVERN PAUSED", 11, CrooksTheme.BRASS_GOLD, true, true)
	hstack.add_child(_title_lbl)
	hstack.add_child(_sub_lbl)
	head.add_child(hstack)
	_col.add_child(head)

	var rule := CrooksTheme.ArtDecoDivider.new(260.0, CrooksTheme.BRASS_GOLD, true, true)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_col.add_child(rule)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	_col.add_child(sp)

	var defs := [
		{"id": "resume", "text": "继续牌局", "primary": true, "cb": func() -> void: resume_requested.emit()},
		{"id": "guide", "text": "酒馆法则", "primary": false, "cb": func() -> void: guide_requested.emit()},
		{"id": "settings", "text": "设置", "primary": false, "cb": func() -> void: settings_requested.emit()},
		{"id": "mute", "text": "音效 · 开启", "primary": false, "cb": func() -> void: toggle_mute_requested.emit()},
		{"id": "leave", "text": "返回主菜单", "primary": false, "cb": func() -> void: return_title_requested.emit()},
	]

	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var item := _make_pause_item(str(d["id"]), str(d["text"]), bool(d["primary"]), i, d["cb"])
		_col.add_child(item["row"])
		_items.append(item)
		if d["id"] == "mute":
			_mute_btn = item["btn"]
		elif d["id"] == "leave":
			_leave_btn = item["btn"]

	_rebuild_focus_neighbors()

func _build_room_card() -> void:
	_room_card = PanelContainer.new()
	_room_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_room_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_room_card.offset_left = -520.0
	_room_card.offset_right = -64.0
	_room_card.offset_top = -188.0
	_room_card.offset_bottom = 188.0
	_room_card.visible = false
	_room_card.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(18.0, 12.0, CrooksTheme.BRASS_GOLD, 0.90))
	add_child(_room_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 7)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_card.add_child(rv)

	# Card Title
	var card_head := VBoxContainer.new()
	card_head.add_theme_constant_override("separation", 0)
	card_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_head.add_child(CrooksTheme.make_label("本桌玩家与房间", 18, CrooksTheme.BRASS_HOT, false, true))
	card_head.add_child(CrooksTheme.make_label("TABLE ROSTER  ·  ROOM ADDRESS", 10, CrooksTheme.BRASS_GOLD, true, true))
	rv.add_child(card_head)

	# Room Address Bar (Streamer Mode Eye Toggle + Copy)
	var addr_panel := PanelContainer.new()
	addr_panel.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(10.0, 5.0, CrooksTheme.BRASS_DIM, 0.72))
	rv.add_child(addr_panel)

	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 8)
	addr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	addr_panel.add_child(addr_row)

	_addr_cap_lbl = CrooksTheme.make_label("房间", 12, CrooksTheme.ASH_MUTED, false, true)
	_addr_cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	addr_row.add_child(_addr_cap_lbl)

	_addr_lbl = CrooksTheme.make_label("127.0.0.1:24567", 13, CrooksTheme.PARCHMENT, true, true)
	_addr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_addr_lbl.clip_text = true
	addr_row.add_child(_addr_lbl)

	_eye_btn = Button.new()
	_eye_btn.focus_mode = Control.FOCUS_ALL
	_eye_btn.custom_minimum_size = Vector2(32, 26)
	_eye_btn.tooltip_text = "切换主播模式隐藏/显示房间地址"
	_eye_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_DIM, 5.0, 2.0))
	_eye_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.BRASS_GOLD, 5.0, 2.0))
	_eye_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BRASS_GOLD, 5.0, 2.0))
	_eye_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", CrooksTheme.BRASS_GOLD, 5.0, 2.0))
	var eye_center := CenterContainer.new()
	eye_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eye_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye_glyph = _EyeGlyph.new()
	eye_center.add_child(_eye_glyph)
	_eye_btn.add_child(eye_center)
	_eye_btn.pressed.connect(_on_toggle_streamer_mode)
	addr_row.add_child(_eye_btn)

	_copy_btn = CrooksTheme.make_noir_button("复制", 12, Vector2(64, 26), CrooksTheme.BRASS_GOLD)
	_copy_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_GOLD, 8.0, 2.0))
	_copy_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.BRASS_GOLD, 8.0, 2.0))
	_copy_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BRASS_GOLD, 8.0, 2.0))
	_copy_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", CrooksTheme.BRASS_GOLD, 8.0, 2.0))
	_copy_btn.pressed.connect(_on_copy_address_pressed)
	addr_row.add_child(_copy_btn)

	var mid_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 390.0, 1.0, true, true, 0.46)
	mid_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_child(mid_rule)

	_seats_box = VBoxContainer.new()
	_seats_box.add_theme_constant_override("separation", 5)
	_seats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_seats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(_seats_box)

func _build_keycap_hints() -> void:
	var pkeys := VBoxContainer.new()
	pkeys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pkeys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pkeys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pkeys.offset_left = -280
	pkeys.offset_right = -34
	pkeys.offset_top = -108
	pkeys.offset_bottom = -16
	pkeys.alignment = BoxContainer.ALIGNMENT_END
	pkeys.add_theme_constant_override("separation", 5)
	pkeys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pkeys.add_child(CrooksTheme.make_keycap_row("W / S", "选择", CrooksTheme.BRASS_GOLD, false)["row"])
	pkeys.add_child(CrooksTheme.make_keycap_row("ENTER", "确认", CrooksTheme.BRASS_HOT, true)["row"])
	pkeys.add_child(CrooksTheme.make_keycap_row("ESC", "继续牌局", CrooksTheme.BRASS_DIM, false)["row"])
	add_child(pkeys)

func _make_pause_item(item_id: String, label_text: String, primary: bool, idx: int, callback: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 1)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var bar := ColorRect.new()
	bar.color = CrooksTheme.BRASS_HOT
	bar.custom_minimum_size = Vector2(3, 24 if primary else 20)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	var diamond := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(9, 9))
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diamond.modulate.a = 0.0
	row.add_child(diamond)

	var btn := Button.new()
	btn.text = label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(252, 36 if primary else 32)
	btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	btn.add_theme_font_size_override("font_size", 22 if primary else 19)
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if primary else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)

	var norm := StyleBoxEmpty.new()
	norm.content_margin_left = 10
	norm.content_margin_right = 20
	norm.content_margin_top = 2
	norm.content_margin_bottom = 2

	var active_sb := CrooksTheme.make_hover_sheen_style(CrooksTheme.BRASS_GOLD)
	active_sb.content_margin_left = 10
	active_sb.content_margin_top = 2
	active_sb.content_margin_bottom = 2

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", active_sb)
	btn.add_theme_stylebox_override("focus", active_sb)
	btn.add_theme_stylebox_override("pressed", active_sb)
	row.add_child(btn)

	var item := {
		"id": item_id,
		"row": row,
		"spacer": spacer,
		"bar": bar,
		"diamond": diamond,
		"btn": btn,
		"primary": primary,
		"idx": idx,
	}

	btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		callback.call()
	)
	btn.focus_entered.connect(func() -> void:
		_selected_idx = idx
		_animate_item(item, true)
		ui_sfx.emit("click")
	)
	btn.focus_exited.connect(func() -> void:
		_animate_item(item, false)
	)
	btn.mouse_entered.connect(func() -> void:
		btn.grab_focus()
	)
	return item

func _animate_item(item: Dictionary, focused: bool) -> void:
	var btn: Button = item["btn"]
	var spacer: Control = item["spacer"]
	var bar: ColorRect = item["bar"]
	var diamond: Control = item["diamond"]
	if btn.has_meta("_focus_tw"):
		var prev: Tween = btn.get_meta("_focus_tw")
		if prev != null and prev.is_valid():
			prev.kill()
	if btn.is_inside_tree():
		var tw := btn.create_tween().set_parallel(true)
		btn.set_meta("_focus_tw", tw)
		tw.tween_property(spacer, "custom_minimum_size:x", 8.0 if focused else 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(bar, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(diamond, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		spacer.custom_minimum_size.x = 8.0 if focused else 0.0
		bar.modulate.a = 1.0 if focused else 0.0
		diamond.modulate.a = 1.0 if focused else 0.0
	var is_danger_leave := (_is_network and str(item["id"]) == "leave")
	var base_col := CrooksTheme.BLOOD_DANGER if is_danger_leave else (CrooksTheme.BRASS_GOLD if bool(item["primary"]) else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if focused else base_col)

func _visible_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _items:
		var row: Control = item["row"]
		if row != null and row.visible:
			out.append(item)
	return out

func _rebuild_focus_neighbors() -> void:
	var vis := _visible_items()
	if vis.is_empty():
		return
	for i in range(vis.size()):
		var b: Button = vis[i]["btn"]
		var prev_b: Button = vis[(i - 1 + vis.size()) % vis.size()]["btn"]
		var next_b: Button = vis[(i + 1) % vis.size()]["btn"]
		b.focus_neighbor_top = prev_b.get_path()
		b.focus_neighbor_bottom = next_b.get_path()

func _apply_mode_layout() -> void:
	if _title_lbl == null:
		return
	if _is_network:
		_title_lbl.text = "牌桌菜单"
		_sub_lbl.text = "LIVE TABLE MENU  ·  UNPAUSED"
	else:
		_title_lbl.text = "暂 停"
		_sub_lbl.text = "TAVERN PAUSED"

	for item in _items:
		var id_str: String = str(item["id"])
		var row: Control = item["row"]
		if id_str == "mute":
			row.visible = not _is_network
		elif id_str == "leave":
			if _is_network:
				_leave_btn.text = "解散房间" if _is_host else "离开房间"
				_leave_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
			else:
				_leave_btn.text = "返回主菜单"
				_leave_btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)

	_live_banner.visible = _is_network
	_room_card.visible = _is_network
	_rebuild_focus_neighbors()
	_refresh_address_display()
	_refresh_live_banner()
	_rebuild_seat_rows()

func _mask_address(raw: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty():
		return "•••.•••.•••"
	var colon := s.rfind(":")
	if colon > 0 and colon < s.length() - 1:
		return "•••.•••.•••:%s" % s.substr(colon + 1)
	return "•••.•••.•••"

func _refresh_address_display() -> void:
	if _addr_lbl == null:
		return
	var code := _room_code.strip_edges().to_upper()
	if not code.is_empty():
		if _addr_cap_lbl != null:
			_addr_cap_lbl.text = "房间码"
		_addr_lbl.text = "••••••" if _streamer_mode else CrooksTheme.format_room_code(code)
	else:
		if _addr_cap_lbl != null:
			_addr_cap_lbl.text = "房间"
		var raw := _room_address.strip_edges()
		if raw.is_empty():
			_addr_lbl.text = "未获取房间地址"
		elif _streamer_mode:
			_addr_lbl.text = _mask_address(raw)
		else:
			_addr_lbl.text = raw
	if _eye_glyph != null:
		_eye_glyph.hidden_mode = _streamer_mode

func _on_toggle_streamer_mode() -> void:
	ui_sfx.emit("click")
	_streamer_mode = not _streamer_mode
	_refresh_address_display()
	streamer_mode_toggled.emit(_streamer_mode)

func _on_copy_address_pressed() -> void:
	ui_sfx.emit("click")
	var code := _room_code.strip_edges().to_upper()
	if not code.is_empty():
		DisplayServer.clipboard_set(code)
	elif not _room_address.strip_edges().is_empty():
		DisplayServer.clipboard_set(_room_address.strip_edges())
	copy_address_requested.emit()
	_copy_btn.text = "已复制"
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.4)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_btn):
				_copy_btn.text = "复制"
		)

func _stop_live_pulse() -> void:
	if _live_pulse_tw != null and _live_pulse_tw.is_valid():
		_live_pulse_tw.kill()
	_live_pulse_tw = null

func _refresh_live_banner() -> void:
	if _live_banner == null:
		return
	_stop_live_pulse()
	if not _is_network:
		_live_banner.visible = false
		return
	_live_banner.visible = true

	var urgent := _is_my_turn and _turn_remaining > 0.0 and _turn_remaining <= 8.0
	var accent := CrooksTheme.BLOOD_DANGER if (_is_my_turn and (urgent or _turn_remaining > 0.0)) else CrooksTheme.BRASS_GOLD
	if _is_my_turn and not urgent:
		accent = CrooksTheme.BRASS_HOT

	_live_banner.add_theme_stylebox_override("panel", _make_live_pill_style(CrooksTheme.BLOOD_DANGER if urgent else accent))
	_live_beacon.accent = CrooksTheme.BLOOD_DANGER if _is_my_turn else CrooksTheme.BRASS_HOT

	if _turn_remaining > 0.05:
		var secs := int(ceil(_turn_remaining))
		_live_timer_sep.visible = true
		_live_timer_lbl.visible = true
		if _is_my_turn:
			_live_timer_lbl.text = "轮到你行动  %ds" % secs
			_live_timer_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if urgent else CrooksTheme.BRASS_HOT)
		else:
			_live_timer_lbl.text = "回合倒计时  %ds" % secs
			_live_timer_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	else:
		_live_timer_sep.visible = _is_my_turn
		_live_timer_lbl.visible = _is_my_turn
		if _is_my_turn:
			_live_timer_lbl.text = "轮到你行动！"
			_live_timer_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)

	if visible and is_inside_tree() and _is_my_turn:
		_live_pulse_tw = create_tween().set_loops()
		var period := 0.42 if urgent else 0.78
		_live_pulse_tw.tween_property(_live_beacon, "modulate:a", 0.35, period).set_trans(Tween.TRANS_SINE)
		_live_pulse_tw.tween_property(_live_beacon, "modulate:a", 1.0, period).set_trans(Tween.TRANS_SINE)
	else:
		_live_beacon.modulate.a = 1.0

func _parse_pid_int(raw: Variant, fallback: int) -> int:
	if raw is int:
		return int(raw)
	var s := str(raw).strip_edges()
	if s.begins_with("p") and s.substr(1).is_valid_int():
		return int(s.substr(1))
	if s.is_valid_int():
		return int(s)
	return fallback

func _is_seat_local(seat_dict: Dictionary, seat_idx: int, pid_int: int, peer_id: int) -> bool:
	if seat_dict.has("is_local"):
		return bool(seat_dict["is_local"])
	if _ctx_local_seat >= 0:
		return seat_idx == _ctx_local_seat
	if _ctx_local_peer_id > 0 and peer_id > 0:
		return peer_id == _ctx_local_peer_id
	if not _ctx_local_pid.is_empty():
		var raw_pid := str(seat_dict.get("pid", ""))
		if raw_pid == _ctx_local_pid or ("p%d" % pid_int) == _ctx_local_pid:
			return true
		if _parse_pid_int(_ctx_local_pid, -1) == pid_int:
			return true
	if _is_host and bool(seat_dict.get("is_host", false)):
		return true
	return false

func _is_pid_muted(pid_int: int, raw_pid: Variant) -> bool:
	if _muted_pids.has(pid_int):
		return bool(_muted_pids[pid_int])
	var p_key := "p%d" % pid_int
	if _muted_pids.has(p_key):
		return bool(_muted_pids[p_key])
	var r_key := str(raw_pid)
	if _muted_pids.has(r_key):
		return bool(_muted_pids[r_key])
	return false

func _rebuild_seat_rows() -> void:
	if _seats_box == null:
		return
	for ch in _seats_box.get_children():
		_seats_box.remove_child(ch)
		ch.queue_free()

	if not _is_network:
		return

	var count := maxi(_seats.size(), 4)
	for i in range(mini(count, 4)):
		var s: Dictionary = _seats[i] if i < _seats.size() and _seats[i] is Dictionary else {}
		var seat_idx := int(s.get("seat", i))
		var raw_pid: Variant = s.get("pid", seat_idx)
		var pid_int := _parse_pid_int(raw_pid, seat_idx)
		var peer_id := int(s.get("peer_id", 0))
		var is_human := bool(s.get("is_human", false))
		var seat_is_host := bool(s.get("is_host", false))
		var alive := bool(s.get("alive", true))
		var is_local := _is_seat_local(s, seat_idx, pid_int, peer_id)
		var pname := str(s.get("name", "AI 补位" if not is_human else ("玩家 %d" % [seat_idx + 1]))).strip_edges()
		if pname.is_empty():
			pname = "AI 补位" if not is_human else ("玩家 %d" % [seat_idx + 1])

		var row_panel := PanelContainer.new()
		var row_accent := CrooksTheme.BRASS_HOT if is_local else (CrooksTheme.BRASS_GOLD if is_human else CrooksTheme.BRASS_DIM)
		row_panel.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(10.0, 5.0, row_accent, 0.72 if is_human else 0.46))
		_seats_box.add_child(row_panel)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_panel.add_child(hbox)

		var idx_lbl := CrooksTheme.make_label("%02d" % [seat_idx + 1], 12, CrooksTheme.BRASS_GOLD if is_human else CrooksTheme.ASH_MUTED, true, true)
		idx_lbl.custom_minimum_size = Vector2(22, 20)
		idx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hbox.add_child(idx_lbl)

		if seat_is_host:
			var crown := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT, Vector2(14, 12))
			crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hbox.add_child(crown)

		var name_col := VBoxContainer.new()
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_col.add_theme_constant_override("separation", 0)
		name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(name_col)

		var display_name := "%s (你)" % pname if (is_local and not pname.contains("你")) else pname
		var name_c := CrooksTheme.BRASS_HOT if is_local else (CrooksTheme.PARCHMENT if is_human else CrooksTheme.ASH_MUTED)
		var name_lbl := CrooksTheme.make_label(display_name, 14, name_c, false, true)
		name_lbl.clip_text = true
		name_col.add_child(name_lbl)

		var role_tags: Array[String] = []
		if seat_is_host:
			role_tags.append("房主")
		elif is_human:
			role_tags.append("真人")
		else:
			role_tags.append("AI 补位")
		if not alive:
			role_tags.append("已出局")
		var sub_lbl := CrooksTheme.make_label(" · ".join(role_tags), 11, CrooksTheme.BLOOD_DANGER if not alive else CrooksTheme.ASH_MUTED, false, false)
		name_col.add_child(sub_lbl)

		# Per-player Mute Toggle (human non-local seats)
		if is_human and not is_local:
			var muted_now := _is_pid_muted(pid_int, raw_pid)
			var m_acc := CrooksTheme.BLOOD_DANGER if muted_now else CrooksTheme.BRASS_DIM
			var m_btn := CrooksTheme.make_noir_button("已静音" if muted_now else "静音", 12, Vector2(60, 24), m_acc)
			m_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if muted_now else "normal", m_acc, 6.0, 2.0))
			m_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", m_acc, 6.0, 2.0))
			m_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", m_acc, 6.0, 2.0))
			m_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", m_acc, 6.0, 2.0))
			m_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if muted_now else CrooksTheme.PARCHMENT)
			var cap_pid: int = pid_int
			var cap_raw: Variant = raw_pid
			m_btn.pressed.connect(func() -> void:
				ui_sfx.emit("click")
				var next_muted := not _is_pid_muted(cap_pid, cap_raw)
				_muted_pids[cap_pid] = next_muted
				_muted_pids["p%d" % cap_pid] = next_muted
				peer_mute_toggled.emit(cap_pid, next_muted)
				_rebuild_seat_rows()
			)
			hbox.add_child(m_btn)

			# Host-only Kick button for non-self human players
			if _is_host and peer_id > 0:
				var k_btn := CrooksTheme.make_noir_button("踢出", 12, Vector2(52, 24), CrooksTheme.BLOOD_DANGER)
				k_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BLOOD_DANGER, 6.0, 2.0))
				k_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.BLOOD_DANGER, 6.0, 2.0))
				k_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BLOOD_DANGER, 6.0, 2.0))
				k_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", CrooksTheme.BLOOD_DANGER, 6.0, 2.0))
				k_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
				var cap_peer: int = peer_id
				var cap_name: String = pname
				k_btn.pressed.connect(func() -> void:
					ui_sfx.emit("click")
					peer_kick_requested.emit(cap_peer, cap_name)
				)
				hbox.add_child(k_btn)
		elif is_local:
			var self_pill := PanelContainer.new()
			self_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			self_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			self_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
			self_pill.add_child(CrooksTheme.make_label("本机", 11, CrooksTheme.BRASS_HOT, false, true))
			hbox.add_child(self_pill)

# --- Public API ---

func set_network_context(ctx: Dictionary) -> void:
	_is_network = bool(ctx.get("is_network", false))
	_is_host = bool(ctx.get("is_host", false))
	_room_code = str(ctx.get("room_code", ""))
	_room_address = str(ctx.get("room_address", ""))
	_streamer_mode = bool(ctx.get("streamer_mode", false))
	var raw_seats: Variant = ctx.get("seats", [])
	_seats = (raw_seats as Array).duplicate(true) if raw_seats is Array else []
	var raw_muted: Variant = ctx.get("muted_pids", {})
	_muted_pids = (raw_muted as Dictionary).duplicate(true) if raw_muted is Dictionary else {}
	_turn_remaining = float(ctx.get("turn_remaining", 0.0))
	_is_my_turn = bool(ctx.get("is_my_turn", false))
	_ctx_local_pid = str(ctx.get("local_pid", ""))
	_ctx_local_seat = int(ctx.get("local_seat", -1))
	_ctx_local_peer_id = int(ctx.get("local_peer_id", -1))
	_apply_mode_layout()

func update_turn_countdown(remaining_sec: float, is_my_turn: bool) -> void:
	_turn_remaining = maxf(0.0, remaining_sec)
	_is_my_turn = is_my_turn
	_refresh_live_banner()

func set_muted(muted: bool) -> void:
	if _mute_btn != null:
		_mute_btn.text = "音效 · 关闭" if muted else "音效 · 开启"

func move_selection(delta: int) -> void:
	var vis := _visible_items()
	if vis.is_empty():
		return
	var cur_pos := 0
	for i in range(vis.size()):
		if int(vis[i]["idx"]) == _selected_idx:
			cur_pos = i
			break
	var next_pos := (cur_pos + delta + vis.size()) % vis.size()
	var target := vis[next_pos]
	_selected_idx = int(target["idx"])
	if is_inside_tree():
		(target["btn"] as Button).grab_focus()

func activate_selected() -> void:
	var vis := _visible_items()
	if vis.is_empty():
		return
	for item in vis:
		if int(item["idx"]) == _selected_idx:
			(item["btn"] as Button).emit_signal("pressed")
			return
	(vis[0]["btn"] as Button).emit_signal("pressed")

func show_overlay(muted: bool, animate := true) -> void:
	set_muted(muted)
	_selected_idx = 0
	_apply_mode_layout()
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _col, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	_refresh_live_banner()
	focus_default()

func hide_overlay(animate := true) -> void:
	_stop_live_pulse()
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _col, 10.0)
	else:
		visible = false

func focus_default() -> void:
	var vis := _visible_items()
	if vis.is_empty():
		return
	var chosen := vis[0]
	for item in vis:
		if int(item["idx"]) == _selected_idx:
			chosen = item
			break
	_selected_idx = int(chosen["idx"])
	var b: Button = chosen["btn"]
	if is_inside_tree():
		b.grab_focus()
	_animate_item(chosen, true)
