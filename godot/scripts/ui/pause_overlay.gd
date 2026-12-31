class_name PauseOverlay
extends Control

## Left-Curtain Style C Pause & Multiplayer Active Menu for Crook's Bar.
## - Single-Player Mode: Left-curtain pause menu with crimson-gold 3D primary Resume CTA
##   and chunky beveled charcoal/brass menu buttons (继续牌局 / 酒馆法则 / 设置 / 音效·开/关 / 返回主菜单).
## - Multiplayer Active Menu Mode:
##   * Prominent top burgundy-velvet riveted live pill ("联机进行中 · 计时未暂停") + urgent turn countdown
##   * Left menu (继续牌局 / 酒馆法则 / 设置 / 离开房间 or 解散房间)
##   * Right riveted poker "本桌玩家与房间" card (`make_poker_velvet_style` + `attach_poker_frame`)
##     with burgundy room-code strip, Streamer Mode mask, copy button, and 4 comic-bordered seat rows.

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

const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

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
		draw_circle(c, 5.4, Color(accent.r, accent.g, accent.b, 0.30))
		draw_circle(c, 3.2, accent)
		draw_arc(c, 3.2, 0.0, TAU, 16, Color(0.05, 0.02, 0.02, 0.9), 1.0, true)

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
		draw_polyline(top_pts, col, 1.5, true)
		draw_polyline(bot_pts, col, 1.5, true)
		draw_circle(c, 2.2, col)
		if hidden_mode:
			draw_line(c + Vector2(-6.5, -5.5), c + Vector2(6.5, 5.5), CrooksTheme.BLOOD_DANGER, 1.9, true)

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
var _room_card_title_lbl: Label
var _addr_cap_lbl: Label
var _addr_lbl: Label
var _eye_btn: Button
var _eye_glyph: _EyeGlyph
var _copy_btn: Button
var _copy_reset_tw: Tween = null
var _seats_box: VBoxContainer
var _keycap_labels: Dictionary = {}
var _last_muted := false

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
	L10n.on_change(Callable(self, "refresh_locale"))

func _make_comic_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT, outline_px := 4) -> Label:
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
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l

func _build_ui() -> void:
	var veil := TextureRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.068, 0.025, 0.030, 0.94),
		Color(0.055, 0.026, 0.024, 0.78),
		Color(0.045, 0.024, 0.020, 0.54),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.44, 1.0])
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
	_live_banner.offset_top = 20.0
	_live_banner.offset_bottom = 62.0
	_live_banner.offset_left = -224.0
	_live_banner.offset_right = 224.0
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

	_live_main_lbl = CrooksTheme.make_label(L10n.pick("联机进行中 · 计时未暂停", "Live Match · Timer Running"), 14, CrooksTheme.BRASS_HOT, false, true)
	_live_main_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_live_main_lbl)

	_live_timer_sep = ColorRect.new()
	_live_timer_sep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.36)
	_live_timer_sep.custom_minimum_size = Vector2(2, 16)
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
	var is_danger := (accent == CrooksTheme.BLOOD_DANGER)
	sb.bg_color = Color(0.42, 0.08, 0.11, 0.96) if is_danger else Color(0.27, 0.075, 0.11, 0.95)
	sb.border_color = CrooksTheme.BLOOD_DANGER if is_danger else CrooksTheme.BRASS_GOLD
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.03, 0.012, 0.015, 0.78)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb

func _build_left_menu() -> void:
	_col = VBoxContainer.new()
	_col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_col.offset_left = 74.0
	_col.offset_right = 426.0
	_col.offset_top = -184.0
	_col.offset_bottom = 184.0
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", 9)
	add_child(_col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var seal := TextureRect.new()
		seal.texture = crest_tex
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.custom_minimum_size = Vector2(46, 46)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(seal)

	var hstack := VBoxContainer.new()
	hstack.alignment = BoxContainer.ALIGNMENT_CENTER
	hstack.add_theme_constant_override("separation", 4)
	_title_lbl = _make_comic_title(L10n.pick("暂 停", "PAUSED"), 32, Color(0.988, 0.878, 0.545), 4)
	hstack.add_child(_title_lbl)

	var sub_plaque := PanelContainer.new()
	sub_plaque.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sub_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.56, 0.12, 0.16, 0.96)
	sp_sb.border_color = CrooksTheme.BRASS_GOLD
	sp_sb.set_border_width_all(1)
	sp_sb.border_width_bottom = 2
	sp_sb.set_corner_radius_all(4)
	sp_sb.content_margin_left = 8.0
	sp_sb.content_margin_right = 8.0
	sp_sb.content_margin_top = 2.0
	sp_sb.content_margin_bottom = 2.0
	sub_plaque.add_theme_stylebox_override("panel", sp_sb)
	_sub_lbl = CrooksTheme.make_label("TAVERN PAUSED", 11, CrooksTheme.BRASS_HOT, true, true)
	sub_plaque.add_child(_sub_lbl)
	hstack.add_child(sub_plaque)

	head.add_child(hstack)
	_col.add_child(head)

	var rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 260.0, 2.0, false, true, 0.65)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_col.add_child(rule)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	_col.add_child(sp)

	var defs := [
		{"id": "resume", "text": L10n.pick("继续牌局", "Resume Match"), "primary": true, "cb": func() -> void: resume_requested.emit()},
		{"id": "guide", "text": L10n.pick("酒馆法则", "House Rules"), "primary": false, "cb": func() -> void: guide_requested.emit()},
		{"id": "settings", "text": L10n.pick("设置", "Settings"), "primary": false, "cb": func() -> void: settings_requested.emit()},
		{"id": "mute", "text": L10n.pick("音效 · 开启", "SFX · On"), "primary": false, "cb": func() -> void: toggle_mute_requested.emit()},
		{"id": "leave", "text": L10n.pick("返回主菜单", "Main Menu"), "primary": false, "cb": func() -> void: return_title_requested.emit()},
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
	_room_card.offset_left = -526.0
	_room_card.offset_right = -62.0
	_room_card.offset_top = -196.0
	_room_card.offset_bottom = 196.0
	_room_card.visible = false
	_room_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(22.0, 18.0, false))
	CrooksTheme.attach_poker_frame(_room_card, CrooksTheme.BRASS_GOLD)
	add_child(_room_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_card.add_child(rv)

	# Card Title
	var card_head := HBoxContainer.new()
	card_head.alignment = BoxContainer.ALIGNMENT_CENTER
	card_head.add_theme_constant_override("separation", 8)
	card_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_card_title_lbl = _make_comic_title(L10n.pick("本桌玩家与房间", "Table & Room"), 18, CrooksTheme.BRASS_HOT, 3)
	card_head.add_child(_room_card_title_lbl)
	var ch_sp := Control.new()
	ch_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_head.add_child(ch_sp)
	card_head.add_child(CrooksTheme.make_gold_pill_badge("TABLE ROSTER", CRIMSON_BADGE, true))
	rv.add_child(card_head)

	# Burgundy-Velvet Room Code / Address Strip
	var addr_panel := PanelContainer.new()
	addr_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(12.0, 6.0, true))
	rv.add_child(addr_panel)

	var addr_row := HBoxContainer.new()
	addr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	addr_row.add_theme_constant_override("separation", 8)
	addr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	addr_panel.add_child(addr_row)

	_addr_cap_lbl = CrooksTheme.make_label(L10n.pick("房间", "Room"), 12, CrooksTheme.PARCHMENT, false, true)
	_addr_cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	addr_row.add_child(_addr_cap_lbl)

	_addr_lbl = CrooksTheme.make_label("127.0.0.1:24567", 15, CrooksTheme.BRASS_HOT, true, true)
	_addr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_addr_lbl.clip_text = true
	addr_row.add_child(_addr_lbl)

	_eye_btn = CrooksTheme.make_ghost_button("", 12, Vector2(34, 28), CrooksTheme.BRASS_GOLD)
	_eye_btn.tooltip_text = L10n.pick("切换主播模式隐藏/显示房间地址", "Toggle Streamer Mode mask")
	var eye_center := CenterContainer.new()
	eye_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eye_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye_glyph = _EyeGlyph.new()
	eye_center.add_child(_eye_glyph)
	_eye_btn.add_child(eye_center)
	_eye_btn.pressed.connect(_on_toggle_streamer_mode)
	addr_row.add_child(_eye_btn)

	_copy_btn = CrooksTheme.make_ghost_button(L10n.pick("复制", "Copy"), 12, Vector2(64, 28), CrooksTheme.BRASS_GOLD)
	_copy_btn.pressed.connect(_on_copy_address_pressed)
	addr_row.add_child(_copy_btn)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.24)
	mid_rule.custom_minimum_size = Vector2(0, 2)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(mid_rule)

	_seats_box = VBoxContainer.new()
	_seats_box.add_theme_constant_override("separation", 6)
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
	var k_ws := CrooksTheme.make_keycap_row("W / S", L10n.pick("选择", "Select"), CrooksTheme.BRASS_GOLD, false)
	var k_ent := CrooksTheme.make_keycap_row("ENTER", L10n.t("common.ok"), CrooksTheme.BRASS_HOT, true)
	var k_esc := CrooksTheme.make_keycap_row("ESC", L10n.pick("继续牌局", "Resume"), CrooksTheme.BRASS_DIM, false)
	_keycap_labels["ws"] = k_ws.get("label")
	_keycap_labels["enter"] = k_ent.get("label")
	_keycap_labels["esc"] = k_esc.get("label")
	pkeys.add_child(k_ws["row"])
	pkeys.add_child(k_ent["row"])
	pkeys.add_child(k_esc["row"])
	add_child(pkeys)

func _make_pause_item(item_id: String, label_text: String, primary: bool, idx: int, callback: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 1)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var bar := ColorRect.new()
	bar.color = CrooksTheme.BRASS_HOT
	bar.custom_minimum_size = Vector2(4, 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if primary:
		bar.visible = false
	row.add_child(bar)

	var diamond := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(10, 10))
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diamond.modulate.a = 0.0
	if primary:
		diamond.visible = false
	row.add_child(diamond)

	var btn: Button
	if primary:
		# Iconic crimson-gold 3D beveled poker CTA (do NOT override styleboxes!)
		btn = CrooksTheme.make_primary_brass_cta(label_text, Vector2(256, 46))
	else:
		btn = CrooksTheme.make_ghost_button(label_text, 17, Vector2(246, 38), CrooksTheme.BRASS_GOLD)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	var is_primary := bool(item["primary"])
	if btn.has_meta("_focus_tw"):
		var prev: Tween = btn.get_meta("_focus_tw")
		if prev != null and prev.is_valid():
			prev.kill()
	if btn.is_inside_tree():
		var tw := btn.create_tween().set_parallel(true)
		btn.set_meta("_focus_tw", tw)
		var slide_target := (5.0 if is_primary else 8.0) if focused else 0.0
		tw.tween_property(spacer, "custom_minimum_size:x", slide_target, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if not is_primary:
			tw.tween_property(bar, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(diamond, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		spacer.custom_minimum_size.x = (5.0 if is_primary else 8.0) if focused else 0.0
		if not is_primary:
			bar.modulate.a = 1.0 if focused else 0.0
			diamond.modulate.a = 1.0 if focused else 0.0
	if not is_primary:
		var is_danger_leave := (_is_network and str(item["id"]) == "leave")
		var base_col := CrooksTheme.BLOOD_DANGER if is_danger_leave else CrooksTheme.PARCHMENT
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
		_title_lbl.text = L10n.pick("牌桌菜单", "TABLE MENU")
		_sub_lbl.text = "LIVE TABLE MENU · UNPAUSED"
	else:
		_title_lbl.text = L10n.pick("暂 停", "PAUSED")
		_sub_lbl.text = "TAVERN PAUSED"

	for item in _items:
		var id_str: String = str(item["id"])
		var row: Control = item["row"]
		var btn: Button = item["btn"]
		if id_str == "resume":
			btn.text = L10n.pick("继续牌局", "Resume Match")
		elif id_str == "guide":
			btn.text = L10n.pick("酒馆法则", "House Rules")
		elif id_str == "settings":
			btn.text = L10n.pick("设置", "Settings")
		elif id_str == "mute":
			row.visible = not _is_network
			btn.text = L10n.pick("音效 · 关闭", "SFX · Off") if _last_muted else L10n.pick("音效 · 开启", "SFX · On")
		elif id_str == "leave":
			if _is_network:
				_leave_btn.text = L10n.pick("解散房间", "Disband Room") if _is_host else L10n.pick("离开房间", "Leave Room")
				_leave_btn.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
			else:
				_leave_btn.text = L10n.pick("返回主菜单", "Main Menu")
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
			_addr_cap_lbl.text = L10n.pick("房间码", "Code")
		_addr_lbl.text = "••••••" if _streamer_mode else CrooksTheme.format_room_code(code)
	else:
		if _addr_cap_lbl != null:
			_addr_cap_lbl.text = L10n.pick("房间", "Room")
		var raw := _room_address.strip_edges()
		if raw.is_empty():
			_addr_lbl.text = L10n.pick("未获取房间地址", "No address")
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
	_copy_btn.text = L10n.pick("已复制", "Copied")
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.4)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_btn):
				_copy_btn.text = L10n.pick("复制", "Copy")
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
			_live_timer_lbl.text = L10n.pick("轮到你行动  %ds", "Your Turn  %ds", [secs])
			_live_timer_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if urgent else CrooksTheme.BRASS_HOT)
		else:
			_live_timer_lbl.text = L10n.pick("回合倒计时  %ds", "Turn Timer  %ds", [secs])
			_live_timer_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	else:
		_live_timer_sep.visible = _is_my_turn
		_live_timer_lbl.visible = _is_my_turn
		if _is_my_turn:
			_live_timer_lbl.text = L10n.pick("轮到你行动！", "Your Turn!")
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

func _make_seat_strip_style(is_local: bool, is_human: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if is_local:
		sb.bg_color = Color(0.24, 0.085, 0.115, 0.94)
		sb.border_color = CrooksTheme.BRASS_GOLD
	else:
		sb.bg_color = Color(0.15, 0.11, 0.125, 0.94) if is_human else Color(0.115, 0.092, 0.102, 0.72)
		sb.border_color = Color(0.055, 0.032, 0.038, 1.0)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb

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
		var pname := L10n.player_name(s) if not s.is_empty() else ""
		if pname.is_empty():
			pname = L10n.pick("AI 补位", "AI Bot") if not is_human else L10n.pick("玩家 %d", "Player %d", [seat_idx + 1])

		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _make_seat_strip_style(is_local, is_human))
		_seats_box.add_child(row_panel)

		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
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

		var display_name := L10n.pick("%s (你)", "%s (You)", [pname]) if (is_local and not pname.contains("你") and not pname.contains("You")) else pname
		var name_c := CrooksTheme.BRASS_HOT if is_local else (CrooksTheme.PARCHMENT if is_human else CrooksTheme.ASH_MUTED)
		var name_lbl := CrooksTheme.make_label(display_name, 14, name_c, false, true)
		name_lbl.clip_text = true
		name_col.add_child(name_lbl)

		var role_tags: Array[String] = []
		if seat_is_host:
			role_tags.append(L10n.pick("房主", "Host"))
		elif is_human:
			role_tags.append(L10n.pick("真人", "Player"))
		else:
			role_tags.append(L10n.pick("AI 补位", "AI Bot"))
		if not alive:
			role_tags.append(L10n.pick("已出局", "Out"))
		var sub_lbl := CrooksTheme.make_label(" · ".join(role_tags), 11, CrooksTheme.BLOOD_DANGER if not alive else CrooksTheme.ASH_MUTED, false, false)
		name_col.add_child(sub_lbl)

		# Per-player Mute Toggle (human non-local seats)
		if is_human and not is_local:
			var muted_now := _is_pid_muted(pid_int, raw_pid)
			var m_btn := CrooksTheme.make_ghost_button(L10n.pick("已静音", "Muted") if muted_now else L10n.pick("静音", "Mute"), 12, Vector2(62, 26), CrooksTheme.BLOOD_DANGER if muted_now else CrooksTheme.BRASS_GOLD)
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
				var k_btn := CrooksTheme.make_ghost_button(L10n.pick("踢出", "Kick"), 12, Vector2(54, 26), CrooksTheme.BLOOD_DANGER)
				var cap_peer: int = peer_id
				var cap_name: String = pname
				k_btn.pressed.connect(func() -> void:
					ui_sfx.emit("click")
					peer_kick_requested.emit(cap_peer, cap_name)
				)
				hbox.add_child(k_btn)
		elif is_local:
			var self_badge := CrooksTheme.make_gold_pill_badge(L10n.pick("本机", "You"), CrooksTheme.BRASS_GOLD, false)
			self_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hbox.add_child(self_badge)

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
	_last_muted = muted
	if _mute_btn != null:
		_mute_btn.text = L10n.pick("音效 · 关闭", "SFX · Off") if muted else L10n.pick("音效 · 开启", "SFX · On")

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

func refresh_locale() -> void:
	if _live_main_lbl != null:
		_live_main_lbl.text = L10n.pick("联机进行中 · 计时未暂停", "Live Match · Timer Running")
	if _room_card_title_lbl != null:
		_room_card_title_lbl.text = L10n.pick("本桌玩家与房间", "Table & Room")
	if _copy_btn != null:
		_copy_btn.text = L10n.pick("复制", "Copy")
	if _eye_btn != null:
		_eye_btn.tooltip_text = L10n.pick("切换主播模式隐藏/显示房间地址", "Toggle Streamer Mode mask")
	if _keycap_labels.get("ws") is Label:
		(_keycap_labels["ws"] as Label).text = L10n.pick("选择", "Select")
	if _keycap_labels.get("enter") is Label:
		(_keycap_labels["enter"] as Label).text = L10n.t("common.ok")
	if _keycap_labels.get("esc") is Label:
		(_keycap_labels["esc"] as Label).text = L10n.pick("继续牌局", "Resume")
	_apply_mode_layout()
