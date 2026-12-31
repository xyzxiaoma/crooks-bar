class_name LanFallbackDialog
extends Control

## Layer-40 Style C riveted poker modal for developer / offline LAN direct ENet host & join.
## Styled with thick-ink dark charcoal riveted card, wine-burgundy local address ticket strip,
## recessed charcoal input slots, chunky beveled buttons, and iconic crimson-gold 3D CTA.
## Keeps raw IP addresses and port numbers completely isolated from normal player UI.

signal host_lan_requested(player_name: String, port: int, char_id: String)
signal join_lan_requested(host_ip: String, port: int, player_name: String, char_id: String)
signal cancel_connect_requested
signal closed
signal ui_sfx(key: String)

const DEFAULT_PORT := 24567

var _sheet: PanelContainer
var _title_lbl: Label
var _note_lbl: Label
var _local_cap_lbl: Label
var _local_ip_lbl: Label
var _copy_ip_btn: Button
var _nick_cap_lbl: Label
var _nick_edit: LineEdit
var _ip_cap_lbl: Label
var _ip_edit: LineEdit
var _port_cap_lbl: Label
var _port_edit: LineEdit
var _status_lbl: Label
var _host_btn: Button
var _join_btn: Button
var _cancel_btn: Button
var _close_btn: Button

var _local_ip := "127.0.0.1"
var _char_id := "deadpan-shiba"
var _connecting := false
var _copy_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.COMIC_INK.r, CrooksTheme.COMIC_INK.g, CrooksTheme.COMIC_INK.b, 0.78)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_sheet = PanelContainer.new()
	_sheet.custom_minimum_size = Vector2(484, 0)
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(26.0, 22.0, false))
	CrooksTheme.attach_poker_frame(_sheet, CrooksTheme.BRASS_GOLD)
	center.add_child(_sheet)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(v)

	# Style C Bold Graphic Modal Header
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title_lbl = Label.new()
	_title_lbl.text = L10n.pick("局域网 / IP 直连", "LAN / Direct IP")
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_font_override("font", CrooksTheme.zh_black())
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(0.988, 0.878, 0.545))
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.078, 0.043, 0.027, 1.0))
	_title_lbl.add_theme_constant_override("outline_size", 3)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.015, 0.015, 0.94))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	head.add_child(_title_lbl)

	var sub_badge := CrooksTheme.make_gold_pill_badge("OFFLINE LAN  ·  DIRECT ENET", Color(0.76, 0.19, 0.14), true)
	sub_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	head.add_child(sub_badge)
	v.add_child(head)

	_note_lbl = CrooksTheme.make_label(L10n.pick("供离线局域网或开发调试使用；公网好友开黑请返回大厅使用 6 位房间码。", "For offline LAN or dev testing. For online play with friends, use a 6-character room code in the Lobby."), 12, Color(0.86, 0.80, 0.72), false, false)
	_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_note_lbl)

	var top_rule := ColorRect.new()
	top_rule.custom_minimum_size = Vector2(0, 2)
	top_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_rule.color = Color(0.878, 0.706, 0.353, 0.28)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top_rule)

	# Local Address Wine-Burgundy Ticket Strip
	var local_strip := PanelContainer.new()
	var lsb := CrooksTheme.make_poker_velvet_style(14.0, 9.0, true)
	lsb.border_width_left = 2
	lsb.border_width_right = 2
	lsb.border_width_top = 2
	lsb.border_width_bottom = 3
	lsb.corner_radius_top_left = 6
	lsb.corner_radius_top_right = 6
	lsb.corner_radius_bottom_left = 6
	lsb.corner_radius_bottom_right = 6
	lsb.shadow_size = 5
	lsb.shadow_offset = Vector2(0, 2)
	local_strip.add_theme_stylebox_override("panel", lsb)
	v.add_child(local_strip)

	var local_row := HBoxContainer.new()
	local_row.add_theme_constant_override("separation", 10)
	local_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	local_strip.add_child(local_row)

	var local_info := VBoxContainer.new()
	local_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	local_info.add_theme_constant_override("separation", 1)
	local_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	local_row.add_child(local_info)

	_local_cap_lbl = CrooksTheme.make_label(L10n.pick("本机地址", "Local Address"), 11, Color(0.92, 0.84, 0.72), false, true)
	local_info.add_child(_local_cap_lbl)
	_local_ip_lbl = CrooksTheme.make_label("127.0.0.1:24567", 15, CrooksTheme.BRASS_HOT, true, true)
	local_info.add_child(_local_ip_lbl)

	_copy_ip_btn = CrooksTheme.make_ghost_button(L10n.pick("复制地址", "Copy IP"), 12, Vector2(88, 30), CrooksTheme.BRASS_GOLD)
	_copy_ip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_ip_btn.pressed.connect(_on_copy_local_ip)
	local_row.add_child(_copy_ip_btn)

	# Stacked-Label Recessed Charcoal Form Fields
	_nick_edit = CrooksTheme.make_input_field(L10n.pick("输入局域网昵称", "Enter LAN nickname"), Vector2(360, 38), false, false)
	_nick_edit.max_length = 16
	var nick_box := _make_stacked_field(L10n.pick("昵称", "Nickname"), _nick_edit)
	_nick_cap_lbl = nick_box.get_child(0) as Label
	v.add_child(nick_box)

	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 12)
	net_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(net_row)

	_ip_edit = CrooksTheme.make_input_field(L10n.pick("例如 192.168.1.10", "e.g. 192.168.1.10"), Vector2(220, 38), true, false)
	_ip_edit.text = "127.0.0.1"
	var ip_box := _make_stacked_field(L10n.pick("房主 IP", "Host IP"), _ip_edit)
	_ip_cap_lbl = ip_box.get_child(0) as Label
	ip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_box.size_flags_stretch_ratio = 2.2
	net_row.add_child(ip_box)

	_port_edit = CrooksTheme.make_input_field(str(DEFAULT_PORT), Vector2(100, 38), true, false)
	_port_edit.text = str(DEFAULT_PORT)
	_port_edit.text_changed.connect(func(_t: String) -> void: _refresh_local_addr_label())
	var port_box := _make_stacked_field(L10n.pick("端口", "Port"), _port_edit)
	_port_cap_lbl = port_box.get_child(0) as Label
	port_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_box.size_flags_stretch_ratio = 1.0
	net_row.add_child(port_box)

	_status_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BRASS_HOT, false, true)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	v.add_child(_status_lbl)

	var bot_rule := ColorRect.new()
	bot_rule.custom_minimum_size = Vector2(0, 2)
	bot_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_rule.color = Color(0.878, 0.706, 0.353, 0.28)
	bot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bot_rule)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(btn_row)

	_close_btn = CrooksTheme.make_ghost_button(L10n.t("common.close"), 14, Vector2(82, 42), CrooksTheme.ASH_MUTED)
	_close_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		close_dialog(true)
	)
	btn_row.add_child(_close_btn)

	var btn_spacer := Control.new()
	btn_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_row.add_child(btn_spacer)

	_join_btn = CrooksTheme.make_ghost_button(L10n.pick("局域网加入", "Join LAN"), 14, Vector2(120, 42), CrooksTheme.BRASS_GOLD)
	_join_btn.pressed.connect(_on_join_pressed)
	btn_row.add_child(_join_btn)

	_host_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("局域网建房", "Host LAN"), Vector2(148, 42))
	_host_btn.pressed.connect(_on_host_pressed)
	btn_row.add_child(_host_btn)

	_cancel_btn = CrooksTheme.make_ghost_button(L10n.pick("取消连接", "Cancel"), 14, Vector2(120, 42), CrooksTheme.BLOOD_DANGER)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(_on_cancel_connect)
	btn_row.add_child(_cancel_btn)

func _make_stacked_field(cap: String, field: LineEdit) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(cap, 12, Color(0.92, 0.85, 0.74), false, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(lbl)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(field)
	return box

func _parse_port() -> int:
	var p := int(_port_edit.text.strip_edges())
	if p < 1024 or p > 65535:
		p = DEFAULT_PORT
	return p

func _refresh_local_addr_label() -> void:
	if _local_ip_lbl != null:
		_local_ip_lbl.text = "%s:%d" % [_local_ip, _parse_port()]

func _on_copy_local_ip() -> void:
	ui_sfx.emit("click")
	DisplayServer.clipboard_set("%s:%d" % [_local_ip, _parse_port()])
	_copy_ip_btn.text = L10n.pick("已复制!", "Copied!")
	if _copy_tw != null and _copy_tw.is_valid():
		_copy_tw.kill()
	if is_inside_tree():
		_copy_tw = create_tween()
		_copy_tw.tween_interval(1.4)
		_copy_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_ip_btn):
				_copy_ip_btn.text = L10n.pick("复制地址", "Copy IP")
		)

func _on_host_pressed() -> void:
	if _connecting:
		return
	ui_sfx.emit("click")
	var nick := _nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = L10n.char_name(_char_id)
	host_lan_requested.emit(nick, _parse_port(), _char_id)

func _on_join_pressed() -> void:
	if _connecting:
		return
	ui_sfx.emit("click")
	var nick := _nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = L10n.char_name(_char_id)
	var ip := _ip_edit.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	var port := _parse_port()
	set_connecting(true, L10n.pick("正在连接 %s:%d…", "Connecting to %s:%d…", [ip, port]))
	join_lan_requested.emit(ip, port, nick, _char_id)

func _on_cancel_connect() -> void:
	ui_sfx.emit("click")
	set_connecting(false, L10n.pick("已取消连接", "Connection canceled"))
	cancel_connect_requested.emit()

# --- Public API ---

func open_dialog(local_ip: String, default_nick: String = "", char_id: String = "deadpan-shiba", animate := true) -> void:
	_local_ip = local_ip if not local_ip.strip_edges().is_empty() else "127.0.0.1"
	_char_id = char_id if GameCore.CHARACTERS.has(char_id) else "deadpan-shiba"
	if not default_nick.strip_edges().is_empty():
		_nick_edit.text = default_nick.strip_edges()
	elif _nick_edit.text.strip_edges().is_empty():
		_nick_edit.text = L10n.char_name(_char_id)
	_refresh_local_addr_label()
	set_connecting(false, "")
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _sheet, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	if is_inside_tree():
		_host_btn.grab_focus()

func close_dialog(animate := true) -> void:
	if _connecting:
		_connecting = false
		cancel_connect_requested.emit()
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _sheet, 10.0)
	else:
		visible = false
	closed.emit()

func set_connecting(connecting: bool, detail: String = "") -> void:
	_connecting = connecting
	_nick_edit.editable = not connecting
	_ip_edit.editable = not connecting
	_port_edit.editable = not connecting
	_host_btn.visible = not connecting
	_join_btn.visible = not connecting
	_cancel_btn.visible = connecting
	var trimmed := detail.strip_edges()
	_status_lbl.text = trimmed
	_status_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_status_lbl.visible = not trimmed.is_empty()

func set_error(msg: String) -> void:
	_connecting = false
	_nick_edit.editable = true
	_ip_edit.editable = true
	_port_edit.editable = true
	_host_btn.visible = true
	_join_btn.visible = true
	_cancel_btn.visible = false
	var trimmed := msg.strip_edges()
	_status_lbl.text = trimmed
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
	_status_lbl.visible = not trimmed.is_empty()

func is_open() -> bool:
	return visible

func refresh_locale() -> void:
	if _title_lbl != null:
		_title_lbl.text = L10n.pick("局域网 / IP 直连", "LAN / Direct IP")
	if _note_lbl != null:
		_note_lbl.text = L10n.pick("供离线局域网或开发调试使用；公网好友开黑请返回大厅使用 6 位房间码。", "For offline LAN or dev testing. For online play with friends, use a 6-character room code in the Lobby.")
	if _local_cap_lbl != null:
		_local_cap_lbl.text = L10n.pick("本机地址", "Local Address")
	if _copy_ip_btn != null:
		_copy_ip_btn.text = L10n.pick("复制地址", "Copy IP")
	if _nick_cap_lbl != null:
		_nick_cap_lbl.text = L10n.pick("昵称", "Nickname")
	if _nick_edit != null:
		_nick_edit.placeholder_text = L10n.pick("输入局域网昵称", "Enter LAN nickname")
	if _ip_cap_lbl != null:
		_ip_cap_lbl.text = L10n.pick("房主 IP", "Host IP")
	if _ip_edit != null:
		_ip_edit.placeholder_text = L10n.pick("例如 192.168.1.10", "e.g. 192.168.1.10")
	if _port_cap_lbl != null:
		_port_cap_lbl.text = L10n.pick("端口", "Port")
	if _close_btn != null:
		_close_btn.text = L10n.t("common.close")
	if _join_btn != null:
		_join_btn.text = L10n.pick("局域网加入", "Join LAN")
	if _host_btn != null:
		_host_btn.text = L10n.pick("局域网建房", "Host LAN")
	if _cancel_btn != null:
		_cancel_btn.text = L10n.pick("取消连接", "Cancel")
