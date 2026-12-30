class_name LobbyOverlay
extends Control

## Minimalist 1920s Noir Multiplayer Room Lobby & Live Mic Test Overlay (`联机房间`).
## - Two clean modes: 创建房间 (房主) & 加入房间
## - Room IP & Port (24567), Copy/Readout address, Nickname input, live 4-Seat Roster (Human / AI补位)
## - Built-in Live Microphone RMS Meter + [V 按键说话] / [自由麦] + [静音] controls
## - Host gets `开始联机牌局`; Clients get `准备 / 取消准备` + `离开房间`
## - Zero system emojis, zero clunky baroque frames; fits 1280x720, 1600x900, 1920x1080 cleanly!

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

const DEFAULT_PORT := 24567

var _panel: PanelContainer
var _status_pill: PanelContainer
var _status_lbl: Label

# Mode tabs & config controls
var _tab_host_btn: Button
var _tab_join_btn: Button
var _mode := "host"  # "host" or "join"

var _nick_edit: LineEdit
var _ip_label: Label
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _copy_addr_btn: Button
var _room_action_btn: Button
var _char_btns: Array[Button] = []

# 4-Seat Roster
var _seats_row: HBoxContainer
var _seat_cards: Array[Dictionary] = []

# Live Microphone Test Strip
var _mic_icon: Control
var _mic_meter: Control
var _mic_mode_btn: Button
var _mic_mute_btn: Button
var _mic_hint_lbl: Label

# Footer CTAs
var _back_btn: Button
var _primary_cta_btn: Button

# Internal state
var _local_ip := "127.0.0.1"
var _selected_char_id := "deadpan-shiba"
var _in_room := false
var _is_host := false
var _local_pid := "p0"
var _local_ready := false
var _room_address_text := "127.0.0.1:24567"
var _mic_mode := "ptt"
var _mic_muted := false
var _mic_available := true
var _mic_speaking := false
var _copy_reset_tw: Tween = null

## Custom etched brass vintage studio microphone vector icon (zero emojis!)
class _MicGlyph extends Control:
	var active := false:
		set(v):
			active = v
			queue_redraw()
	var muted := false:
		set(v):
			muted = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(24, 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BLOOD_DANGER if muted else (CrooksTheme.FELT_SAFE if active else CrooksTheme.BRASS_GOLD)
		# Capsule head
		var cap := Rect2(Vector2(c.x - 4.0, c.y - 9.0), Vector2(8.0, 11.0))
		draw_rect(cap, Color(col.r, col.g, col.b, 0.25), true)
		draw_rect(cap, col, false, 1.5)
		# U-cradle arc + stand
		draw_arc(Vector2(c.x, c.y - 1.0), 7.2, 0.15, PI - 0.15, 16, col, 1.4, true)
		draw_line(Vector2(c.x, c.y + 6.2), Vector2(c.x, c.y + 9.5), col, 1.5, true)
		draw_line(Vector2(c.x - 4.5, c.y + 9.5), Vector2(c.x + 4.5, c.y + 9.5), col, 1.6, true)
		if muted:
			draw_line(Vector2(c.x - 9.0, c.y - 8.5), Vector2(c.x + 9.0, c.y + 8.5), CrooksTheme.BLOOD_DANGER, 2.0, true)

## Segmented real-time RMS green/brass voice level bar (18 crisp bars)
class _MicLevelMeter extends Control:
	var level := 0.0:
		set(v):
			level = clampf(v, 0.0, 1.0)
			queue_redraw()
	var muted := false:
		set(v):
			muted = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(188, 18)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var segs := 18
		var gap := 3.0
		var seg_w := (size.x - gap * float(segs - 1)) / float(segs)
		var lit := 0 if muted else int(round(level * float(segs)))
		for i in range(segs):
			var x := float(i) * (seg_w + gap)
			var h := size.y - 4.0
			var rect := Rect2(Vector2(x, 2.0), Vector2(seg_w, h))
			if i < lit:
				var col := CrooksTheme.FELT_SAFE
				if i >= 14:
					col = CrooksTheme.BLOOD_DANGER
				elif i >= 10:
					col = CrooksTheme.BRASS_HOT
				draw_rect(rect, col, true)
			else:
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.22), true)
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.34), false, 1.0)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

func _make_input_style(focused := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88)
	sb.border_color = CrooksTheme.BRASS_HOT if focused else Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb

func _make_line_edit(default_text: String, placeholder: String, min_w: float, use_num := false) -> LineEdit:
	var le := LineEdit.new()
	le.text = default_text
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(min_w, 34)
	le.focus_mode = Control.FOCUS_ALL
	le.add_theme_font_override("font", CrooksTheme.display_num() if use_num else CrooksTheme.zh_regular())
	le.add_theme_font_size_override("font_size", 14)
	le.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	le.add_theme_color_override("font_placeholder_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.60))
	le.add_theme_stylebox_override("normal", _make_input_style(false))
	le.add_theme_stylebox_override("focus", _make_input_style(true))
	le.add_theme_stylebox_override("read_only", _make_input_style(false))
	return le

func _build_ui() -> void:
	# Smoky dark backdrop
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.84)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Sleek minimalist noir sheet (fits 1280x720 with generous margin: ~860 x 598)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(852, 0)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(26.0, 20.0, CrooksTheme.BRASS_GOLD, 0.92))
	center.add_child(_panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(root_v)

	# 1. Header Row: Title + Connection Status Pill
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 12)
	head_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(head_row)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 1)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_child(CrooksTheme.make_label("联机房间 · 私人牌桌", 24, CrooksTheme.BRASS_HOT, false, true))
	title_col.add_child(CrooksTheme.make_label("PRIVATE TAVERN ROOM  ·  2–4 PLAYERS + AI FILL", 10, CrooksTheme.BRASS_GOLD, true, true))
	head_row.add_child(title_col)

	_status_pill = PanelContainer.new()
	_status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	_status_lbl = CrooksTheme.make_label("未连接", 13, CrooksTheme.PARCHMENT, false, true)
	_status_pill.add_child(_status_lbl)
	head_row.add_child(_status_pill)

	var top_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 780.0, 1.0, true, true, 0.56)
	top_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(top_rule)

	# 2A. Mode Switch + Compact Character Picker Strip (cleanly fits 852px!)
	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 10)
	mode_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(mode_row)

	_tab_host_btn = CrooksTheme.make_noir_button("创建房间 (房主)", 14, Vector2(146, 34), CrooksTheme.BRASS_HOT)
	_tab_host_btn.pressed.connect(func() -> void: _set_mode("host", true))
	mode_row.add_child(_tab_host_btn)

	_tab_join_btn = CrooksTheme.make_noir_button("加入房间", 14, Vector2(108, 34), CrooksTheme.BRASS_DIM)
	_tab_join_btn.pressed.connect(func() -> void: _set_mode("join", true))
	mode_row.add_child(_tab_join_btn)

	var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.45)
	vsep.custom_minimum_size = Vector2(1, 26)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_row.add_child(vsep)

	var char_cap := CrooksTheme.make_label("角色", 13, CrooksTheme.ASH_MUTED, false, false)
	char_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_row.add_child(char_cap)

	_char_btns.clear()
	for cid in GameCore.CHARACTER_ORDER:
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var cb := CrooksTheme.make_noir_button(str(prof["name"]), 13, Vector2(94, 30), CrooksTheme.BRASS_DIM)
		cb.set_meta("_char_id", cid)
		var this_cid: String = cid
		cb.pressed.connect(func() -> void:
			ui_sfx.emit("click")
			_selected_char_id = this_cid
			_refresh_char_buttons()
			character_change_requested.emit(this_cid)
		)
		mode_row.add_child(cb)
		_char_btns.append(cb)

	# 2B. Connection Form Strip (Nickname, IP, Port, Copy, Create/Join)
	var cfg_row := HBoxContainer.new()
	cfg_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cfg_row.add_theme_constant_override("separation", 10)
	cfg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(cfg_row)

	var nick_lbl := CrooksTheme.make_label("昵称", 13, CrooksTheme.ASH_MUTED, false, false)
	nick_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cfg_row.add_child(nick_lbl)
	_nick_edit = _make_line_edit("柴探长", "输入昵称", 128.0, false)
	cfg_row.add_child(_nick_edit)

	_ip_label = CrooksTheme.make_label("本机地址", 13, CrooksTheme.ASH_MUTED, false, false)
	_ip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cfg_row.add_child(_ip_label)
	_ip_edit = _make_line_edit("127.0.0.1", "局域网 IP", 164.0, true)
	cfg_row.add_child(_ip_edit)

	var port_lbl := CrooksTheme.make_label("端口", 13, CrooksTheme.ASH_MUTED, false, false)
	port_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cfg_row.add_child(port_lbl)
	_port_edit = _make_line_edit(str(DEFAULT_PORT), "24567", 76.0, true)
	cfg_row.add_child(_port_edit)

	_copy_addr_btn = CrooksTheme.make_noir_button("复制地址", 12, Vector2(90, 34), CrooksTheme.BRASS_GOLD)
	_copy_addr_btn.pressed.connect(_on_copy_address)
	cfg_row.add_child(_copy_addr_btn)

	_room_action_btn = CrooksTheme.make_noir_button("创建房间", 14, Vector2(114, 36), CrooksTheme.FELT_SAFE)
	_room_action_btn.pressed.connect(_on_room_action_pressed)
	cfg_row.add_child(_room_action_btn)

	# 4. Live 4-Seat Roster
	_seats_row = HBoxContainer.new()
	_seats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_seats_row.add_theme_constant_override("separation", 14)
	_seats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(_seats_row)

	_seat_cards.clear()
	for i in range(4):
		var seat_entry := _build_seat_card(i)
		_seats_row.add_child(seat_entry["card"])
		_seat_cards.append(seat_entry)

	# 5. Live Microphone Test Bar & Controls
	var mic_panel := PanelContainer.new()
	mic_panel.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(14.0, 9.0, CrooksTheme.BRASS_DIM, 0.72))
	root_v.add_child(mic_panel)

	var mic_row := HBoxContainer.new()
	mic_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mic_row.add_theme_constant_override("separation", 12)
	mic_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mic_panel.add_child(mic_row)

	_mic_icon = _MicGlyph.new()
	_mic_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.add_child(_mic_icon)

	var mic_title := CrooksTheme.make_label("麦克风测试", 14, CrooksTheme.BRASS_HOT, false, true)
	mic_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.add_child(mic_title)

	_mic_meter = _MicLevelMeter.new()
	mic_row.add_child(_mic_meter)

	_mic_mode_btn = CrooksTheme.make_noir_button("[V 按键说话]", 13, Vector2(132, 32), CrooksTheme.BRASS_GOLD)
	_mic_mode_btn.pressed.connect(_on_toggle_mic_mode)
	mic_row.add_child(_mic_mode_btn)

	_mic_mute_btn = CrooksTheme.make_noir_button("静音 [M]", 13, Vector2(102, 32), CrooksTheme.BRASS_DIM)
	_mic_mute_btn.pressed.connect(_on_toggle_mic_mute)
	mic_row.add_child(_mic_mute_btn)

	_mic_hint_lbl = CrooksTheme.make_label("按住 V 说话试麦", 12, CrooksTheme.ASH_MUTED, false, false)
	_mic_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mic_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mic_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mic_row.add_child(_mic_hint_lbl)

	# 6. Footer Action Row
	var foot_row := HBoxContainer.new()
	foot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	foot_row.add_theme_constant_override("separation", 18)
	foot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(foot_row)

	_back_btn = CrooksTheme.make_noir_button("返回主菜单", 15, Vector2(188, 42), CrooksTheme.BRASS_DIM, "ESC")
	_back_btn.pressed.connect(_on_back_or_leave_pressed)
	foot_row.add_child(_back_btn)

	_primary_cta_btn = CrooksTheme.make_noir_button("开始联机牌局", 16, Vector2(246, 42), CrooksTheme.FELT_SAFE, "ENTER")
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	_primary_cta_btn.visible = false
	foot_row.add_child(_primary_cta_btn)

	_set_mode("host", false)
	_refresh_char_buttons()
	_populate_default_preview_seats()

func _build_seat_card(seat_idx: int) -> Dictionary:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(188, 192)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CrooksTheme.make_tarot_card_style(CrooksTheme.BRASS_DIM, false))

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	# Seat index + Host Crown header
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crown := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT, Vector2(13, 11))
	crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crown.visible = false
	top.add_child(crown)
	var seat_lbl := CrooksTheme.make_label("SEAT %d" % [seat_idx + 1], 11, CrooksTheme.BRASS_GOLD, true, true)
	top.add_child(seat_lbl)
	v.add_child(top)

	# Portrait Frame
	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(74, 82)
	pframe.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = CrooksTheme.WOOD_DARK
	psb.border_color = CrooksTheme.BRASS_DIM
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(3)
	psb.set_content_margin_all(2)
	pframe.add_theme_stylebox_override("panel", psb)

	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(portrait)
	v.add_child(pframe)

	var name_lbl := CrooksTheme.make_label("AI 补位", 15, CrooksTheme.PARCHMENT, false, true)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.custom_minimum_size = Vector2(154, 22)
	v.add_child(name_lbl)

	var char_lbl := CrooksTheme.make_label("", 11, CrooksTheme.ASH_MUTED, false, false)
	char_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(char_lbl)

	var badge_pill := PanelContainer.new()
	badge_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
	var badge_lbl := CrooksTheme.make_label("AI 补位", 11, CrooksTheme.ASH_MUTED, false, true)
	badge_pill.add_child(badge_lbl)
	v.add_child(badge_pill)

	return {
		"card": card,
		"crown": crown,
		"pframe": pframe,
		"portrait": portrait,
		"name_lbl": name_lbl,
		"char_lbl": char_lbl,
		"badge_pill": badge_pill,
		"badge_lbl": badge_lbl,
	}

func _set_mode(new_mode: String, play_sfx := false) -> void:
	if _in_room:
		return
	_mode = new_mode
	if play_sfx:
		ui_sfx.emit("click")
	var is_h := (_mode == "host")
	_tab_host_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if is_h else "normal", CrooksTheme.BRASS_HOT if is_h else CrooksTheme.BRASS_DIM, 14.0, 7.0))
	_tab_join_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if not is_h else "normal", CrooksTheme.BRASS_HOT if not is_h else CrooksTheme.BRASS_DIM, 14.0, 7.0))

	_ip_label.text = "本机地址" if is_h else "房主 IP"
	_ip_edit.editable = not is_h
	if is_h:
		_ip_edit.text = _local_ip
		_copy_addr_btn.visible = true
		_room_action_btn.text = "创建房间"
	else:
		if _ip_edit.text.is_empty() or _ip_edit.text == _local_ip:
			_ip_edit.text = "127.0.0.1"
		_copy_addr_btn.visible = false
		_room_action_btn.text = "加入房间"

func _refresh_char_buttons() -> void:
	for b in _char_btns:
		var cid: String = str(b.get_meta("_char_id"))
		var sel := (cid == _selected_char_id)
		var acc := CrooksTheme.BRASS_HOT if sel else CrooksTheme.BRASS_DIM
		b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if sel else "normal", acc, 12.0, 5.0))
		b.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else CrooksTheme.ASH_MUTED)

func _on_copy_address() -> void:
	ui_sfx.emit("click")
	var port := _parse_port()
	var addr := _room_address_text if _in_room else "%s:%d" % [_local_ip, port]
	DisplayServer.clipboard_set(addr)
	_copy_addr_btn.text = "已复制!"
	if _copy_reset_tw != null and _copy_reset_tw.is_valid():
		_copy_reset_tw.kill()
	if is_inside_tree():
		_copy_reset_tw = create_tween()
		_copy_reset_tw.tween_interval(1.6)
		_copy_reset_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_addr_btn):
				_copy_addr_btn.text = "复制地址"
		)

func _parse_port() -> int:
	var p := int(_port_edit.text.strip_edges())
	if p < 1024 or p > 65535:
		p = DEFAULT_PORT
	return p

func _on_room_action_pressed() -> void:
	ui_sfx.emit("click")
	if _in_room:
		leave_room_requested.emit()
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
		join_room_requested.emit(ip, port, nick, _selected_char_id)

func _on_back_or_leave_pressed() -> void:
	ui_sfx.emit("click")
	if _in_room:
		leave_room_requested.emit()
	else:
		close_requested.emit()

func _on_primary_cta_pressed() -> void:
	ui_sfx.emit("click")
	if not _in_room:
		return
	if _is_host:
		start_match_requested.emit()
	else:
		toggle_ready_requested.emit()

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
	_mic_mode_btn.text = "[V 按键说话]" if is_ptt else "[自由麦]"
	_mic_mode_btn.add_theme_stylebox_override(
		"normal",
		CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_GOLD if is_ptt else CrooksTheme.FELT_SAFE, 12.0, 5.0)
	)
	_mic_mute_btn.text = "已静音 [M]" if _mic_muted else "静音 [M]"
	_mic_mute_btn.add_theme_stylebox_override(
		"normal",
		CrooksTheme.make_noir_button_style("focus" if _mic_muted else "normal", CrooksTheme.BLOOD_DANGER if _mic_muted else CrooksTheme.BRASS_DIM, 12.0, 5.0)
	)
	(_mic_icon as _MicGlyph).muted = _mic_muted
	(_mic_icon as _MicGlyph).active = _mic_speaking and not _mic_muted
	(_mic_meter as _MicLevelMeter).muted = _mic_muted
	if not _mic_available:
		_mic_hint_lbl.text = "未检测到麦克风（仅收听）"
		_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
	elif _mic_muted:
		_mic_hint_lbl.text = "麦克风已静音"
		_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	elif _mic_speaking:
		_mic_hint_lbl.text = "正在拾音传输…"
		_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
	elif is_ptt:
		_mic_hint_lbl.text = "按住 V 说话试麦"
		_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	else:
		_mic_hint_lbl.text = "自由麦监听中"
		_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)

func _populate_default_preview_seats() -> void:
	var order := GameCore.CHARACTER_ORDER
	var preview: Array = []
	for i in range(4):
		var cid: String = _selected_char_id if i == 0 else order[(i + 1) % order.size()]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		preview.append({
			"seat": i,
			"pid": "p%d" % i,
			"peer_id": 1 if i == 0 else 0,
			"name": (_nick_edit.text if not _nick_edit.text.is_empty() else str(prof["name"])) if i == 0 else "AI 补位",
			"char_id": cid,
			"is_human": (i == 0),
			"ready": (i == 0),
			"is_host": (i == 0),
		})
	update_seats(preview)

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
	if animate:
		CrooksTheme.animate_overlay(self, true, _panel, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	if _primary_cta_btn.visible:
		_primary_cta_btn.grab_focus()
	else:
		_room_action_btn.grab_focus()

func hide_overlay(animate := true) -> void:
	if animate and visible:
		CrooksTheme.animate_overlay(self, false, _panel, 10.0)
	else:
		visible = false

func set_connection_state(state: String, detail: String = "") -> void:
	var txt := detail if not detail.is_empty() else state
	var col := CrooksTheme.BRASS_DIM
	match state:
		"hosting":
			txt = "房主建房中 · 等待牌友" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_GOLD
		"connected":
			txt = "已加入私人牌桌" if detail.is_empty() else detail
			col = CrooksTheme.FELT_SAFE
		"connecting":
			txt = "正在连接房主…" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_HOT
		"error", "disconnected":
			txt = "连接已断开" if detail.is_empty() else detail
			col = CrooksTheme.BLOOD_DANGER
		_:
			txt = "未连接" if detail.is_empty() else detail
			col = CrooksTheme.BRASS_DIM
	_status_lbl.text = txt
	_status_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if col == CrooksTheme.BLOOD_DANGER else col)
	_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(col))

func set_room_info(is_in_room: bool, is_host: bool, address_text: String, local_pid: String = "p0") -> void:
	_in_room = is_in_room
	_is_host = is_host
	_local_pid = local_pid
	_room_address_text = address_text
	_tab_host_btn.disabled = is_in_room
	_tab_join_btn.disabled = is_in_room
	_nick_edit.editable = not is_in_room
	_port_edit.editable = not is_in_room

	if is_in_room:
		_ip_edit.editable = false
		_ip_edit.text = address_text
		_ip_label.text = "房间地址"
		_copy_addr_btn.visible = true
		_room_action_btn.text = "离开房间"
		_room_action_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BLOOD_DANGER, 14.0, 7.0))
		CrooksTheme.set_noir_button_text(_back_btn, "离开房间")
		_primary_cta_btn.visible = true
		if is_host:
			CrooksTheme.set_noir_button_text(_primary_cta_btn, "开始联机牌局")
			_primary_cta_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.FELT_SAFE, 18.0, 8.0))
		else:
			CrooksTheme.set_noir_button_text(_primary_cta_btn, "取消准备" if _local_ready else "准备就绪")
			_primary_cta_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_GOLD if _local_ready else CrooksTheme.FELT_SAFE, 18.0, 8.0))
		if visible:
			_primary_cta_btn.grab_focus()
	else:
		_local_ready = false
		_room_action_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.FELT_SAFE, 14.0, 7.0))
		CrooksTheme.set_noir_button_text(_back_btn, "返回主菜单")
		_primary_cta_btn.visible = false
		_set_mode(_mode, false)
		_populate_default_preview_seats()

func update_seats(seats: Array) -> void:
	for i in range(mini(seats.size(), _seat_cards.size())):
		var s: Dictionary = seats[i]
		var entry: Dictionary = _seat_cards[i]
		var is_human: bool = bool(s.get("is_human", false))
		var is_host: bool = bool(s.get("is_host", false))
		var is_ready: bool = bool(s.get("ready", false))
		var pid: String = str(s.get("pid", "p%d" % i))
		var cid: String = str(s.get("char_id", GameCore.CHARACTER_ORDER[i % 4]))
		var prof: Dictionary = GameCore.CHARACTERS.get(cid, GameCore.CHARACTERS["deadpan-shiba"])

		if pid == _local_pid and is_human:
			_local_ready = is_ready
			_selected_char_id = cid
			_refresh_char_buttons()
			if _in_room and not _is_host:
				CrooksTheme.set_noir_button_text(_primary_cta_btn, "取消准备" if _local_ready else "准备就绪")

		var card: PanelContainer = entry["card"]
		var crown: Control = entry["crown"]
		var portrait: TextureRect = entry["portrait"]
		var name_lbl: Label = entry["name_lbl"]
		var char_lbl: Label = entry["char_lbl"]
		var badge_pill: PanelContainer = entry["badge_pill"]
		var badge_lbl: Label = entry["badge_lbl"]

		crown.visible = is_host
		portrait.texture = CrooksTheme.load_tex(str(prof["portrait"]))
		portrait.modulate = Color.WHITE if is_human else Color(0.62, 0.58, 0.54, 0.72)

		var disp_name := str(s.get("name", ""))
		if is_human:
			if pid == _local_pid and _in_room and not disp_name.ends_with("(你)"):
				disp_name += " (你)"
			name_lbl.text = disp_name
			name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if (pid == _local_pid) else CrooksTheme.PARCHMENT)
			char_lbl.text = str(prof["name"])
		else:
			name_lbl.text = "AI 补位"
			name_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			char_lbl.text = "%s · 自动入座" % str(prof["name"])

		var card_acc := CrooksTheme.BRASS_GOLD if is_host else (CrooksTheme.FELT_SAFE if (is_human and is_ready) else CrooksTheme.BRASS_DIM)
		card.add_theme_stylebox_override("panel", CrooksTheme.make_tarot_card_style(card_acc, is_human))

		if is_host:
			badge_lbl.text = "房主"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
		elif is_human and is_ready:
			badge_lbl.text = "已准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.FELT_SAFE))
		elif is_human:
			badge_lbl.text = "等待准备"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))
		else:
			badge_lbl.text = "AI 补位"
			badge_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
			badge_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_DIM))

func set_mic_state(mode: String, muted: bool, speaking: bool, rms: float, available := true) -> void:
	_mic_mode = mode if (mode == "ptt" or mode == "open") else "ptt"
	_mic_muted = muted
	_mic_speaking = speaking
	_mic_available = available
	(_mic_meter as _MicLevelMeter).level = rms
	_refresh_mic_ui()

func set_mic_level(rms: float, speaking := false) -> void:
	_mic_speaking = speaking
	(_mic_meter as _MicLevelMeter).level = rms
	(_mic_icon as _MicGlyph).active = speaking and not _mic_muted
	if _mic_available and not _mic_muted:
		if speaking:
			_mic_hint_lbl.text = "正在拾音传输…"
			_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		elif _mic_mode == "ptt":
			_mic_hint_lbl.text = "按住 V 说话试麦"
			_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
		else:
			_mic_hint_lbl.text = "自由麦监听中"
			_mic_hint_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)

## Clean deterministic QA preview state for `test_ui_layout.gd` and `@wave5-qa` (`w5_05_lobby_overlay.png`)
func qa_show_preview() -> void:
	_local_ip = "192.168.1.42"
	_nick_edit.text = "柴探长"
	_port_edit.text = str(DEFAULT_PORT)
	set_room_info(true, true, "192.168.1.42:%d" % DEFAULT_PORT, "p0")
	set_connection_state("hosting", "房主建房中 · 2/4 牌友已入座")
	update_seats([
		{"seat": 0, "pid": "p0", "peer_id": 1, "name": "柴探长", "char_id": "deadpan-shiba", "is_human": true, "ready": true, "is_host": true},
		{"seat": 1, "pid": "p1", "peer_id": 2, "name": "阿狐", "char_id": "madame-foxy", "is_human": true, "ready": true, "is_host": false},
		{"seat": 2, "pid": "p2", "peer_id": 0, "name": "AI 补位", "char_id": "don-porky", "is_human": false, "ready": true, "is_host": false},
		{"seat": 3, "pid": "p3", "peer_id": 0, "name": "AI 补位", "char_id": "clucky", "is_human": false, "ready": true, "is_host": false},
	])
	set_mic_state("ptt", false, true, 0.64, true)
	visible = true
	modulate.a = 1.0
	_primary_cta_btn.grab_focus()
