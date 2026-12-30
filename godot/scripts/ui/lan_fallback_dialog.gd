class_name LanFallbackDialog
extends Control

## Layer-40 modal dialog for developer / offline LAN direct ENet host & join.
## Keeps raw IP addresses and port numbers completely isolated from normal player UI.

signal host_lan_requested(player_name: String, port: int, char_id: String)
signal join_lan_requested(host_ip: String, port: int, player_name: String, char_id: String)
signal cancel_connect_requested
signal closed
signal ui_sfx(key: String)

const DEFAULT_PORT := 24567

var _sheet: PanelContainer
var _local_ip_lbl: Label
var _copy_ip_btn: Button
var _nick_edit: LineEdit
var _ip_edit: LineEdit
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

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.78)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_sheet = PanelContainer.new()
	_sheet.custom_minimum_size = Vector2(492, 0)
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(26.0, 22.0, CrooksTheme.BRASS_GOLD, 0.94))
	center.add_child(_sheet)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(v)

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(CrooksTheme.make_label("局域网 / IP 直连", 22, CrooksTheme.BRASS_HOT, false, true))
	head.add_child(CrooksTheme.make_label("OFFLINE LAN  ·  DIRECT ENET FALLBACK", 11, CrooksTheme.BRASS_GOLD, true, true))
	v.add_child(head)

	var note := CrooksTheme.make_label("供离线局域网或开发调试使用；公网好友开黑请返回大厅使用 6 位房间码。", 12, CrooksTheme.ASH_MUTED, false, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)

	var div := CrooksTheme.ArtDecoDivider.new(380.0, CrooksTheme.BRASS_DIM, false, false)
	div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(div)

	# Local IP Display Row
	var local_row := HBoxContainer.new()
	local_row.add_theme_constant_override("separation", 10)
	local_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var local_cap := CrooksTheme.make_label("本机地址", 13, CrooksTheme.ASH_MUTED, false, true)
	local_cap.custom_minimum_size = Vector2(72, 0)
	local_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	local_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	local_row.add_child(local_cap)

	_local_ip_lbl = CrooksTheme.make_label("127.0.0.1:24567", 14, CrooksTheme.PARCHMENT, true, true)
	_local_ip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_ip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	local_row.add_child(_local_ip_lbl)

	_copy_ip_btn = CrooksTheme.make_noir_button("复制地址", 12, Vector2(80, 28), CrooksTheme.BRASS_GOLD)
	_copy_ip_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_GOLD, 8.0, 3.0))
	_copy_ip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_copy_ip_btn.pressed.connect(_on_copy_local_ip)
	local_row.add_child(_copy_ip_btn)
	v.add_child(local_row)

	# Form Rows
	_nick_edit = CrooksTheme.make_input_field("输入局域网昵称", Vector2(280, 34), false, false)
	_nick_edit.max_length = 16
	v.add_child(_make_row("昵称", _nick_edit))

	_ip_edit = CrooksTheme.make_input_field("例如 192.168.1.10", Vector2(280, 34), true, false)
	_ip_edit.text = "127.0.0.1"
	v.add_child(_make_row("房主 IP", _ip_edit))

	_port_edit = CrooksTheme.make_input_field(str(DEFAULT_PORT), Vector2(280, 34), true, false)
	_port_edit.text = str(DEFAULT_PORT)
	_port_edit.text_changed.connect(func(_t: String) -> void: _refresh_local_addr_label())
	v.add_child(_make_row("端口", _port_edit))

	_status_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BRASS_GOLD, false, false)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	v.add_child(_status_lbl)

	var bot_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 380.0, 1.0, true, true, 0.45)
	bot_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(bot_rule)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(btn_row)

	_host_btn = CrooksTheme.make_noir_button("局域网建房", 14, Vector2(120, 38), CrooksTheme.FELT_SAFE)
	_host_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_host_btn.pressed.connect(_on_host_pressed)
	btn_row.add_child(_host_btn)

	_join_btn = CrooksTheme.make_noir_button("局域网加入", 14, Vector2(120, 38), CrooksTheme.BRASS_GOLD)
	_join_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_join_btn.pressed.connect(_on_join_pressed)
	btn_row.add_child(_join_btn)

	_cancel_btn = CrooksTheme.make_noir_button("取消连接", 14, Vector2(120, 38), CrooksTheme.BLOOD_DANGER)
	_cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(_on_cancel_connect)
	btn_row.add_child(_cancel_btn)

	_close_btn = CrooksTheme.make_noir_button("关闭", 14, Vector2(86, 38), CrooksTheme.BRASS_DIM)
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		close_dialog(true)
	)
	btn_row.add_child(_close_btn)

func _make_row(cap: String, field: LineEdit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(cap, 13, CrooksTheme.ASH_MUTED, false, true)
	lbl.custom_minimum_size = Vector2(72, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row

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
	_copy_ip_btn.text = "已复制!"
	if _copy_tw != null and _copy_tw.is_valid():
		_copy_tw.kill()
	if is_inside_tree():
		_copy_tw = create_tween()
		_copy_tw.tween_interval(1.4)
		_copy_tw.tween_callback(func() -> void:
			if is_instance_valid(_copy_ip_btn):
				_copy_ip_btn.text = "复制地址"
		)

func _on_host_pressed() -> void:
	if _connecting:
		return
	ui_sfx.emit("click")
	var nick := _nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = str(GameCore.CHARACTERS.get(_char_id, {}).get("name", "赌客"))
	host_lan_requested.emit(nick, _parse_port(), _char_id)

func _on_join_pressed() -> void:
	if _connecting:
		return
	ui_sfx.emit("click")
	var nick := _nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = str(GameCore.CHARACTERS.get(_char_id, {}).get("name", "赌客"))
	var ip := _ip_edit.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	var port := _parse_port()
	set_connecting(true, "正在连接 %s:%d…" % [ip, port])
	join_lan_requested.emit(ip, port, nick, _char_id)

func _on_cancel_connect() -> void:
	ui_sfx.emit("click")
	set_connecting(false, "已取消连接")
	cancel_connect_requested.emit()

# --- Public API ---

func open_dialog(local_ip: String, default_nick: String = "", char_id: String = "deadpan-shiba", animate := true) -> void:
	_local_ip = local_ip if not local_ip.strip_edges().is_empty() else "127.0.0.1"
	_char_id = char_id if GameCore.CHARACTERS.has(char_id) else "deadpan-shiba"
	if not default_nick.strip_edges().is_empty():
		_nick_edit.text = default_nick.strip_edges()
	elif _nick_edit.text.strip_edges().is_empty():
		_nick_edit.text = str(GameCore.CHARACTERS[_char_id]["name"])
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
	_status_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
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
	_status_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	_status_lbl.visible = not trimmed.is_empty()

func is_open() -> bool:
	return visible
