class_name LoginScreen
extends Control

## Standalone Editorial Left-Curtain Account Login & Registration Screen for Crook's Bar.
## - Account + Password Login & Register ONLY (no guest mode).
## - Soft left-to-right gradient curtain leaves the right ~65% of the warm 3D tavern open.
## - Borderless editorial title, minimalist underline tabs, stacked-label inputs,
##   and solid burnished antique-gold CTA.
## - Verified strictly in-bounds at 1280x720, 1600x900, and 1920x1080.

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
		custom_minimum_size = Vector2(9, 9)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD
		if state == "online":
			col = CrooksTheme.FELT_SAFE
		elif state == "offline":
			col = CrooksTheme.BLOOD_DANGER
		draw_circle(c, 4.2, Color(col.r, col.g, col.b, 0.28))
		draw_circle(c, 2.5, col)

const DEFAULT_SERVER_URL := "http://127.0.0.1:8080"

var _mode := "login"  # "login" | "register"
var _busy := false
var _server_expanded := false

var _left_col: VBoxContainer
var _fields_box: VBoxContainer

var _status_dot: _ServerStatusDot
var _status_lbl: Label
var _retry_btn: Button

var _tab_login_btn: Button
var _tab_register_btn: Button

var _user_edit: LineEdit
var _nick_row: VBoxContainer
var _nick_edit: LineEdit
var _pass_edit: LineEdit
var _confirm_row: VBoxContainer
var _confirm_edit: LineEdit

var _remember_cb: CheckBox
var _server_toggle_btn: Button
var _server_row: VBoxContainer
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
	# 1. Full-screen soft left-to-right gradient curtain leaving right ~65% 3D tavern open
	var curtain := TextureRect.new()
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var cgrad := Gradient.new()
	cgrad.colors = PackedColorArray([
		Color(0.039, 0.024, 0.016, 0.92),
		Color(0.039, 0.024, 0.016, 0.92),
		Color(0.039, 0.024, 0.016, 0.52),
		Color(0.039, 0.024, 0.016, 0.16),
		Color(0.039, 0.024, 0.016, 0.06),
	])
	cgrad.offsets = PackedFloat32Array([0.0, 0.34, 0.48, 0.72, 1.0])
	var cgtex := GradientTexture2D.new()
	cgtex.gradient = cgrad
	cgtex.fill_from = Vector2(0.0, 0.5)
	cgtex.fill_to = Vector2(1.0, 0.5)
	cgtex.width = 256
	cgtex.height = 16
	curtain.texture = cgtex
	add_child(curtain)

	# 2. Left Editorial Auth Column (x = 48..468, width 420px, vertically centered, zero box-in-box!)
	_left_col = VBoxContainer.new()
	_left_col.anchor_left = 0.0
	_left_col.anchor_right = 0.0
	_left_col.anchor_top = 0.0
	_left_col.anchor_bottom = 1.0
	_left_col.offset_left = 48.0
	_left_col.offset_right = 468.0
	_left_col.offset_top = 16.0
	_left_col.offset_bottom = -16.0
	_left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_left_col.add_theme_constant_override("separation", 12)
	_left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_col)

	# Editorial Typographic Title Block (left-aligned)
	var title_block := CrooksTheme.make_editorial_title("奸商酒馆", "CROOK'S BAR", true)
	title_block.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left_col.add_child(title_block)

	# Minimalist Underlined Tab Bar over a 1px horizontal divider
	var tab_wrap := VBoxContainer.new()
	tab_wrap.add_theme_constant_override("separation", 0)
	tab_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(tab_wrap)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	tabs.add_theme_constant_override("separation", 24)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_wrap.add_child(tabs)

	_tab_login_btn = CrooksTheme.make_underline_tab("账号登录", true, 16)
	_tab_login_btn.pressed.connect(func() -> void: _set_mode("login", true))
	tabs.add_child(_tab_login_btn)

	_tab_register_btn = CrooksTheme.make_underline_tab("注册新账号", false, 16)
	_tab_register_btn.pressed.connect(func() -> void: _set_mode("register", true))
	tabs.add_child(_tab_register_btn)

	var tab_rule := ColorRect.new()
	tab_rule.custom_minimum_size = Vector2(0, 1)
	tab_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_rule.color = Color(0.878, 0.706, 0.353, 0.18)
	tab_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_wrap.add_child(tab_rule)

	# Stacked-Label Form Fields (2-column pairs in Register mode so Register+Server fits effortlessly at 720p!)
	_fields_box = VBoxContainer.new()
	_fields_box.add_theme_constant_override("separation", 10)
	_fields_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(_fields_box)

	var identity_pair := HBoxContainer.new()
	identity_pair.add_theme_constant_override("separation", 12)
	identity_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fields_box.add_child(identity_pair)

	_user_edit = CrooksTheme.make_input_field("3-24位字母数字下划线", Vector2(160, 36), false, false)
	_user_edit.max_length = 24
	_user_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	var user_box := _make_stacked_field("账号", _user_edit)
	user_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_pair.add_child(user_box)

	_nick_edit = CrooksTheme.make_input_field("选填，留空同账号", Vector2(160, 36), false, false)
	_nick_edit.max_length = 16
	_nick_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_nick_row = _make_stacked_field("酒馆昵称（选填）", _nick_edit)
	_nick_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_pair.add_child(_nick_row)

	var secret_pair := HBoxContainer.new()
	secret_pair.add_theme_constant_override("separation", 12)
	secret_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fields_box.add_child(secret_pair)

	_pass_edit = CrooksTheme.make_input_field("输入密码（至少6位）", Vector2(160, 36), false, true)
	_pass_edit.max_length = 64
	_pass_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	var pass_box := _make_stacked_field("密码", _pass_edit)
	pass_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secret_pair.add_child(pass_box)

	_confirm_edit = CrooksTheme.make_input_field("再次输入密码", Vector2(160, 36), false, true)
	_confirm_edit.max_length = 64
	_confirm_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_confirm_row = _make_stacked_field("确认密码", _confirm_edit)
	_confirm_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secret_pair.add_child(_confirm_row)

	# Options Row: Borderless Remember CheckBox + Subtle Server Toggle Link
	var opt_row := HBoxContainer.new()
	opt_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	opt_row.add_theme_constant_override("separation", 8)
	opt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(opt_row)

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

	_server_toggle_btn = _make_flat_link("服务器地址 ▸", 12, CrooksTheme.ASH_MUTED)
	_server_toggle_btn.pressed.connect(func() -> void: _set_server_expanded(not _server_expanded, true))
	opt_row.add_child(_server_toggle_btn)

	# Collapsible Inline Server URL Field (stacked label + input)
	_server_edit = CrooksTheme.make_input_field(DEFAULT_SERVER_URL, Vector2(200, 34), true, false)
	_server_edit.text = DEFAULT_SERVER_URL
	_server_edit.text_submitted.connect(func(_t: String) -> void:
		server_health_retry_requested.emit(_get_server_url())
	)
	_server_row = _make_stacked_field("服务器地址", _server_edit)
	_left_col.add_child(_server_row)

	# Inline Error / Status Feedback Label (hidden when empty)
	_feedback_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BLOOD_DANGER, false, false)
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.visible = false
	_left_col.add_child(_feedback_lbl)

	# Full-Width Solid Antique-Gold Primary CTA
	_submit_btn = CrooksTheme.make_primary_brass_cta("推门入馆", Vector2(360, 44))
	_submit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_submit_btn.pressed.connect(_on_submit_pressed)
	_left_col.add_child(_submit_btn)

	# 3. Top-Right Floating Minimal Server Status Indicator (zero chunky box!)
	var status_row := HBoxContainer.new()
	status_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	status_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status_row.offset_top = 22.0
	status_row.offset_right = -28.0
	status_row.offset_left = -280.0
	status_row.offset_bottom = 52.0
	status_row.alignment = BoxContainer.ALIGNMENT_END
	status_row.add_theme_constant_override("separation", 8)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status_row)

	_status_dot = _ServerStatusDot.new()
	status_row.add_child(_status_dot)

	_status_lbl = CrooksTheme.make_label("连接中…", 12, CrooksTheme.ASH_MUTED, false, false)
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_row.add_child(_status_lbl)

	_retry_btn = CrooksTheme.make_ghost_button("重试", 12, Vector2(52, 26), CrooksTheme.BRASS_GOLD)
	_retry_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_retry_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		server_health_retry_requested.emit(_get_server_url())
	)
	status_row.add_child(_retry_btn)

	# 4. Bottom-Right Subtle Borderless Utility Links (设置 | 退出)
	var bot_row := HBoxContainer.new()
	bot_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bot_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bot_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_row.offset_left = -180.0
	bot_row.offset_right = -28.0
	bot_row.offset_top = -48.0
	bot_row.offset_bottom = -20.0
	bot_row.alignment = BoxContainer.ALIGNMENT_END
	bot_row.add_theme_constant_override("separation", 12)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_row)

	_settings_btn = _make_flat_link("设置", 13, CrooksTheme.ASH_MUTED)
	_settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	bot_row.add_child(_settings_btn)

	var bot_sep := ColorRect.new()
	bot_sep.custom_minimum_size = Vector2(1, 13)
	bot_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bot_sep.color = Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.34)
	bot_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(bot_sep)

	_quit_btn = _make_flat_link("退出", 13, CrooksTheme.ASH_MUTED)
	_quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	bot_row.add_child(_quit_btn)

func _make_flat_link(text: String, font_size: int, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 4.0
	empty.content_margin_right = 4.0
	empty.content_margin_top = 2.0
	empty.content_margin_bottom = 2.0
	for st in ["normal", "hover", "focus", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.add_theme_font_override("font", CrooksTheme.zh_regular())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_GOLD)
	return b

func _make_stacked_field(label_text: String, field: LineEdit) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(label_text, 12, CrooksTheme.ASH_MUTED, false, false)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(lbl)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(field)
	return box

func _apply_input_height(le: LineEdit, height: float, pad_v: float) -> void:
	le.custom_minimum_size.y = height
	for st in ["normal", "focus", "read_only"]:
		var sb := CrooksTheme.make_input_style(st == "focus")
		sb.content_margin_top = pad_v
		sb.content_margin_bottom = pad_v
		le.add_theme_stylebox_override(st, sb)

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
	CrooksTheme.set_underline_tab_active(_tab_login_btn, not is_reg)
	CrooksTheme.set_underline_tab_active(_tab_register_btn, is_reg)

	var h := 36.0 if is_reg else 38.0
	var pv := 5.0 if is_reg else 6.0
	_left_col.add_theme_constant_override("separation", 10 if is_reg else 12)
	_fields_box.add_theme_constant_override("separation", 8 if is_reg else 10)
	_apply_input_height(_user_edit, h, pv)
	_apply_input_height(_pass_edit, h, pv)
	_apply_input_height(_nick_edit, 36.0, 5.0)
	_apply_input_height(_confirm_edit, 36.0, 5.0)
	_apply_input_height(_server_edit, 34.0, 4.0)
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

# --- Public API ---

func show_screen(animate := true) -> void:
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _left_col, 12.0)
	else:
		visible = true
		modulate.a = 1.0
	if is_inside_tree():
		if _user_edit.text.strip_edges().is_empty():
			_user_edit.grab_focus()
		else:
			_pass_edit.grab_focus()

func hide_screen(animate := true) -> void:
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _left_col, 10.0)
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
		_retry_btn.visible = false
	else:
		var is_checking := trimmed.contains("连接中") or trimmed.contains("检查")
		_status_dot.state = "checking" if is_checking else "offline"
		_status_lbl.text = trimmed if not trimmed.is_empty() else "服务离线"
		_status_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if is_checking else CrooksTheme.BLOOD_DANGER)
		_retry_btn.visible = true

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
