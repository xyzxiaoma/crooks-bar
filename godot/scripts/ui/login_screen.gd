class_name LoginScreen
extends Control

## Standalone Account Login & Registration Screen for Crook's Bar.
## - Account + Password Login & Register ONLY (no guest mode).
## - Subtle radial vignette framing open 3D ambient tavern background.
## - Centered hanging logo-bilingual-sign.png + 9-Slice panel-ledger.png form card
##   + primary button-brass.png CTA.
## - Responsive layout verified cleanly at 1280x720, 1600x900, and 1920x1080.

signal login_submitted(username: String, password: String, remember: bool, server_url: String)
signal register_submitted(username: String, nickname: String, password: String, remember: bool, server_url: String)
signal server_health_retry_requested(server_url: String)
signal settings_requested
signal quit_requested
signal ui_sfx(key: String)

## Custom-drawn server health beacon dot (zero emojis!)
class _ServerStatusDot extends Control:
	var state := "checking":  # "online" | "checking" | "offline"
		set(v):
			if state != v:
				state = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD
		if state == "online":
			col = CrooksTheme.FELT_SAFE
		elif state == "offline":
			col = CrooksTheme.BLOOD_DANGER
		draw_circle(c, 4.6, Color(col.r, col.g, col.b, 0.28))
		draw_circle(c, 2.7, col)

const DEFAULT_SERVER_URL := "http://127.0.0.1:8080"

var _mode := "login"  # "login" | "register"
var _busy := false
var _server_expanded := false

var _center_stack: VBoxContainer
var _logo_rect: TextureRect
var _logo_sway_tw: Tween = null
var _ledger_panel: PanelContainer

var _status_pill: PanelContainer
var _status_dot: _ServerStatusDot
var _status_lbl: Label
var _retry_btn: Button

var _tab_login_btn: Button
var _tab_register_btn: Button

var _user_edit: LineEdit
var _nick_row: HBoxContainer
var _nick_edit: LineEdit
var _pass_edit: LineEdit
var _confirm_row: HBoxContainer
var _confirm_edit: LineEdit

var _remember_cb: CheckBox
var _server_toggle_btn: Button
var _server_row: HBoxContainer
var _server_edit: LineEdit

var _feedback_lbl: Label
var _submit_btn: Button

var _settings_btn: Button
var _quit_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	_set_mode("login", false)
	_set_server_expanded(false, false)

func _build_ui() -> void:
	# 1. Soft radial vignette framing the warm open 3D ambient tavern
	var vignette := TextureRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_STOP
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var vgrad := Gradient.new()
	vgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.16),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.44),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.84),
	])
	vgrad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
	var vgtex := GradientTexture2D.new()
	vgtex.gradient = vgrad
	vgtex.fill = GradientTexture2D.FILL_RADIAL
	vgtex.fill_from = Vector2(0.5, 0.46)
	vgtex.fill_to = Vector2(1.06, 0.5)
	vgtex.width = 256
	vgtex.height = 192
	vignette.texture = vgtex
	add_child(vignette)

	# 2. Top-Right Server Status Pill
	_status_pill = PanelContainer.new()
	_status_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_status_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status_pill.offset_top = 18.0
	_status_pill.offset_right = -24.0
	_status_pill.offset_left = -280.0
	_status_pill.offset_bottom = 54.0
	_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 6.0, CrooksTheme.BRASS_DIM, 0.82))
	add_child(_status_pill)

	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 8)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.add_child(srow)

	_status_dot = _ServerStatusDot.new()
	srow.add_child(_status_dot)

	_status_lbl = CrooksTheme.make_label("连接中…", 12, CrooksTheme.PARCHMENT, false, true)
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	srow.add_child(_status_lbl)

	_retry_btn = CrooksTheme.make_noir_button("重试", 12, Vector2(54, 24), CrooksTheme.BRASS_GOLD)
	_apply_compact_btn(_retry_btn, CrooksTheme.BRASS_GOLD, 8.0, 2.0)
	_retry_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_retry_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		server_health_retry_requested.emit(_get_server_url())
	)
	srow.add_child(_retry_btn)

	# 3. Centered Upper Logo + Ledger Card
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_center_stack = VBoxContainer.new()
	_center_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	_center_stack.add_theme_constant_override("separation", 4)
	_center_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_center_stack)

	var logo_wrap := Control.new()
	logo_wrap.custom_minimum_size = Vector2(216, 110)
	logo_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_stack.add_child(logo_wrap)

	_logo_rect = TextureRect.new()
	_logo_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logo_rect.texture = CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_SIGN)
	_logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_rect.pivot_offset = Vector2(108.0, 10.0)
	logo_wrap.add_child(_logo_rect)

	_ledger_panel = PanelContainer.new()
	_ledger_panel.custom_minimum_size = Vector2(458, 0)
	_ledger_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ledger_panel.add_theme_stylebox_override("panel", CrooksTheme.make_ledger_panel_style(22.0, 10.0))
	_center_stack.add_child(_ledger_panel)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 4)
	fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ledger_panel.add_child(fv)

	# Mode Tabs
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fv.add_child(tabs)

	_tab_login_btn = CrooksTheme.make_noir_button("账号登录", 15, Vector2(166, 34), CrooksTheme.BRASS_HOT)
	_tab_login_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_login_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tab_login_btn.pressed.connect(func() -> void: _set_mode("login", true))
	tabs.add_child(_tab_login_btn)

	_tab_register_btn = CrooksTheme.make_noir_button("注册新账号", 15, Vector2(166, 34), CrooksTheme.BRASS_DIM)
	_tab_register_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_register_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tab_register_btn.pressed.connect(func() -> void: _set_mode("register", true))
	tabs.add_child(_tab_register_btn)

	var divider := CrooksTheme.ArtDecoDivider.new(340.0, CrooksTheme.BRASS_GOLD, false, false)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fv.add_child(divider)

	# Form Fields (compact 2-column rows so Register + Server URL fits cleanly at 1280x720!)
	_user_edit = CrooksTheme.make_input_field("3-24位字母数字下划线", Vector2(260, 28), false, false)
	_apply_compact_input(_user_edit)
	_user_edit.max_length = 24
	_user_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	fv.add_child(_make_form_row("账号", _user_edit))

	_nick_edit = CrooksTheme.make_input_field("酒馆昵称（选填，1-16字）", Vector2(260, 28), false, false)
	_apply_compact_input(_nick_edit)
	_nick_edit.max_length = 16
	_nick_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_nick_row = _make_form_row("酒馆昵称", _nick_edit)
	fv.add_child(_nick_row)

	_pass_edit = CrooksTheme.make_input_field("输入密码（注册至少6位）", Vector2(260, 28), false, true)
	_apply_compact_input(_pass_edit)
	_pass_edit.max_length = 64
	_pass_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	fv.add_child(_make_form_row("密码", _pass_edit))

	_confirm_edit = CrooksTheme.make_input_field("再次输入密码", Vector2(260, 28), false, true)
	_apply_compact_input(_confirm_edit)
	_confirm_edit.max_length = 64
	_confirm_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_confirm_row = _make_form_row("确认密码", _confirm_edit)
	fv.add_child(_confirm_row)

	# Options Row: Remember Pass + Collapsible Server URL
	var opt_row := HBoxContainer.new()
	opt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opt_row.add_theme_constant_override("separation", 8)
	opt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fv.add_child(opt_row)

	var flat_sb := StyleBoxEmpty.new()
	flat_sb.content_margin_left = 2.0
	flat_sb.content_margin_right = 2.0
	flat_sb.content_margin_top = 0.0
	flat_sb.content_margin_bottom = 0.0

	_remember_cb = CheckBox.new()
	_remember_cb.text = "记住通行证"
	_remember_cb.button_pressed = true
	_remember_cb.focus_mode = Control.FOCUS_ALL
	_remember_cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		_remember_cb.add_theme_stylebox_override(st, flat_sb)
	_remember_cb.add_theme_font_override("font", CrooksTheme.zh_regular())
	_remember_cb.add_theme_font_size_override("font_size", 13)
	_remember_cb.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	_remember_cb.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	_remember_cb.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	opt_row.add_child(_remember_cb)

	var opt_spacer := Control.new()
	opt_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opt_row.add_child(opt_spacer)

	_server_toggle_btn = Button.new()
	_server_toggle_btn.text = "服务器地址"
	_server_toggle_btn.flat = true
	_server_toggle_btn.focus_mode = Control.FOCUS_ALL
	_server_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "focus", "pressed", "disabled"]:
		_server_toggle_btn.add_theme_stylebox_override(st, flat_sb)
	_server_toggle_btn.add_theme_font_override("font", CrooksTheme.zh_regular())
	_server_toggle_btn.add_theme_font_size_override("font_size", 12)
	_server_toggle_btn.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
	_server_toggle_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	_server_toggle_btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	_server_toggle_btn.pressed.connect(func() -> void: _set_server_expanded(not _server_expanded, true))
	opt_row.add_child(_server_toggle_btn)

	_server_edit = CrooksTheme.make_input_field(DEFAULT_SERVER_URL, Vector2(260, 26), true, false)
	_apply_compact_input(_server_edit)
	_server_edit.text = DEFAULT_SERVER_URL
	_server_edit.text_submitted.connect(func(_t: String) -> void:
		server_health_retry_requested.emit(_get_server_url())
	)
	_server_row = _make_form_row("服务器", _server_edit)
	fv.add_child(_server_row)

	# Inline Error / Status Feedback Label
	_feedback_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BLOOD_DANGER, false, false)
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.visible = false
	fv.add_child(_feedback_lbl)

	# Primary Brass CTA
	var cta_wrap := CenterContainer.new()
	cta_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fv.add_child(cta_wrap)

	_submit_btn = CrooksTheme.make_primary_brass_cta("推门入馆", Vector2(246, 42))
	_submit_btn.pressed.connect(_on_submit_pressed)
	cta_wrap.add_child(_submit_btn)

	# 4. Bottom-Right Quiet Utility Buttons ([设置] [退出])
	var bot_row := HBoxContainer.new()
	bot_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bot_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bot_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_row.offset_left = -210.0
	bot_row.offset_right = -24.0
	bot_row.offset_top = -54.0
	bot_row.offset_bottom = -18.0
	bot_row.alignment = BoxContainer.ALIGNMENT_END
	bot_row.add_theme_constant_override("separation", 10)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_row)

	_settings_btn = CrooksTheme.make_noir_button("设置", 13, Vector2(82, 34), CrooksTheme.BRASS_DIM)
	_apply_compact_btn(_settings_btn, CrooksTheme.BRASS_DIM, 14.0, 5.0)
	_settings_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	bot_row.add_child(_settings_btn)

	_quit_btn = CrooksTheme.make_noir_button("退出", 13, Vector2(82, 34), Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72))
	_apply_compact_btn(_quit_btn, CrooksTheme.ASH_MUTED, 14.0, 5.0)
	_quit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	bot_row.add_child(_quit_btn)

func _apply_compact_input(le: LineEdit) -> void:
	for st in ["normal", "focus", "read_only"]:
		var sb := CrooksTheme.make_input_style(st == "focus")
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		le.add_theme_stylebox_override(st, sb)

func _make_form_row(label_text: String, field: LineEdit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(label_text, 13, CrooksTheme.ASH_MUTED, false, true)
	lbl.custom_minimum_size = Vector2(68, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row

func _apply_compact_btn(btn: Button, accent: Color, pad_x: float, pad_y: float, focused := false) -> void:
	btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("focus" if focused else "normal", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent, pad_x, pad_y))
	btn.add_theme_stylebox_override("disabled", CrooksTheme.make_noir_button_style("disabled", CrooksTheme.BRASS_DIM, pad_x, pad_y))

func _set_mode(next_mode: String, play_sfx: bool) -> void:
	if _busy:
		return
	_mode = "register" if next_mode == "register" else "login"
	if play_sfx:
		ui_sfx.emit("click")
	var is_reg := (_mode == "register")
	_nick_row.visible = is_reg
	_confirm_row.visible = is_reg
	_submit_btn.text = "注册并入馆" if is_reg else "推门入馆"
	_apply_compact_btn(_tab_login_btn, CrooksTheme.BRASS_HOT if not is_reg else CrooksTheme.BRASS_DIM, 14.0, 2.0, not is_reg)
	_apply_compact_btn(_tab_register_btn, CrooksTheme.BRASS_HOT if is_reg else CrooksTheme.BRASS_DIM, 14.0, 2.0, is_reg)
	_tab_login_btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if not is_reg else CrooksTheme.ASH_MUTED)
	_tab_register_btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if is_reg else CrooksTheme.ASH_MUTED)
	set_error("")

func _set_server_expanded(expanded: bool, play_sfx: bool) -> void:
	_server_expanded = expanded
	if play_sfx:
		ui_sfx.emit("click")
	_server_row.visible = _server_expanded
	_server_toggle_btn.text = "收起服务器地址" if _server_expanded else "服务器地址 ▸"

func _get_server_url() -> String:
	var s := _server_edit.text.strip_edges()
	return s if not s.is_empty() else DEFAULT_SERVER_URL

func _is_valid_username(u: String) -> bool:
	if u.length() < 3 or u.length() > 24:
		return false
	for i in range(u.length()):
		var c := u.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95
		if not ok:
			return false
	return true

func _on_submit_pressed() -> void:
	if _busy:
		return
	ui_sfx.emit("click")
	var uname := _user_edit.text.strip_edges()
	var pwd := _pass_edit.text
	var remember := _remember_cb.button_pressed
	var server_url := _get_server_url()

	if uname.is_empty():
		set_error("请输入账号")
		_user_edit.grab_focus()
		return
	if pwd.is_empty():
		set_error("请输入密码")
		_pass_edit.grab_focus()
		return

	if _mode == "register":
		if not _is_valid_username(uname):
			set_error("账号须为 3-24 位字母、数字或下划线")
			_user_edit.grab_focus()
			return
		if pwd.length() < 6:
			set_error("密码长度至少为 6 位")
			_pass_edit.grab_focus()
			return
		if pwd != _confirm_edit.text:
			set_error("两次输入的密码不一致")
			_confirm_edit.grab_focus()
			return
		var nick := _nick_edit.text.strip_edges()
		if nick.is_empty():
			nick = uname
		set_error("")
		register_submitted.emit(uname, nick, pwd, remember, server_url)
	else:
		set_error("")
		login_submitted.emit(uname, pwd, remember, server_url)

func _start_logo_sway() -> void:
	_stop_logo_sway()
	if not is_inside_tree() or _logo_rect == null:
		return
	_logo_rect.pivot_offset = Vector2(_logo_rect.size.x * 0.5, 10.0)
	_logo_rect.rotation_degrees = -1.1
	_logo_sway_tw = create_tween().set_loops()
	_logo_sway_tw.tween_property(_logo_rect, "rotation_degrees", 1.1, 2.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_logo_sway_tw.tween_property(_logo_rect, "rotation_degrees", -1.1, 2.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_logo_sway() -> void:
	if _logo_sway_tw != null and _logo_sway_tw.is_valid():
		_logo_sway_tw.kill()
	_logo_sway_tw = null

# --- Public API ---

func show_screen(animate := true) -> void:
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _center_stack, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	_start_logo_sway()
	if is_inside_tree():
		if _user_edit.text.strip_edges().is_empty():
			_user_edit.grab_focus()
		else:
			_pass_edit.grab_focus()

func hide_screen(animate := true) -> void:
	_stop_logo_sway()
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _center_stack, 10.0)
	else:
		visible = false

func set_server_status(online: bool, text: String) -> void:
	if _status_lbl == null:
		return
	var trimmed := text.strip_edges()
	if online:
		_status_dot.state = "online"
		_status_lbl.text = trimmed if not trimmed.is_empty() else "服务在线"
		_status_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 6.0, CrooksTheme.FELT_SAFE, 0.82))
	else:
		var is_checking := trimmed.contains("连接中") or trimmed.contains("检查")
		_status_dot.state = "checking" if is_checking else "offline"
		_status_lbl.text = trimmed if not trimmed.is_empty() else "服务离线"
		_status_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if is_checking else CrooksTheme.BLOOD_DANGER)
		_status_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 6.0, CrooksTheme.BRASS_GOLD if is_checking else CrooksTheme.BLOOD_DANGER, 0.82))

func set_busy(busy: bool, msg: String = "") -> void:
	_busy = busy
	if _submit_btn == null:
		return
	_tab_login_btn.disabled = busy
	_tab_register_btn.disabled = busy
	_user_edit.editable = not busy
	_nick_edit.editable = not busy
	_pass_edit.editable = not busy
	_confirm_edit.editable = not busy
	_remember_cb.disabled = busy
	_server_edit.editable = not busy
	_submit_btn.disabled = busy
	_retry_btn.disabled = busy
	if busy:
		_submit_btn.text = msg if not msg.is_empty() else "验证通行证…"
		if not msg.is_empty():
			_feedback_lbl.text = msg
			_feedback_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
			_feedback_lbl.visible = true
	else:
		_submit_btn.text = "注册并入馆" if _mode == "register" else "推门入馆"
		if _feedback_lbl.get_theme_color("font_color") == CrooksTheme.BRASS_GOLD:
			_feedback_lbl.visible = false

func set_error(msg: String) -> void:
	if _feedback_lbl == null:
		return
	var trimmed := msg.strip_edges()
	_feedback_lbl.text = trimmed
	_feedback_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	_feedback_lbl.visible = not trimmed.is_empty()

func prefill(username: String, server_url: String, remember: bool) -> void:
	if _user_edit != null and not username.strip_edges().is_empty():
		_user_edit.text = username.strip_edges()
	if _server_edit != null and not server_url.strip_edges().is_empty():
		_server_edit.text = server_url.strip_edges()
	if _remember_cb != null:
		_remember_cb.button_pressed = remember
