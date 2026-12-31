class_name LoginScreen
extends Control

## Standalone Style C Speakeasy Poker Account Login & Registration Screen for Crook's Bar.
## - Account + Password Login & Register ONLY (no guest mode, zero server URL controls).
## - Left column (x=52..492, width 440px) over soft dark-burgundy/ink vignette curtain,
##   leaving right ~62% of the warm 3D tavern open.
## - Bold comic-outlined title + crimson ribbon, docked gold/charcoal folder index tabs
##   flush atop a deep wine-burgundy velvet riveted poker card, recessed charcoal inputs,
##   custom gold-checked CheckBox, and iconic crimson-gold 3D beveled CTA.
## - Verified strictly in-bounds at 1280x720, 1600x900, and 1920x1080.

signal login_submitted(username: String, password: String, remember: bool, server_url: String)
signal register_submitted(username: String, nickname: String, password: String, remember: bool, server_url: String)
signal server_health_retry_requested(server_url: String)
signal settings_requested
signal quit_requested
signal ui_sfx(key: String)

## Custom-drawn comic-outlined server health beacon dot (zero emojis!)
class _ServerStatusDot extends Control:
	var state := "checking":  # "online" | "checking" | "offline"
		set(v):
			if state != v:
				state = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(11, 11)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD
		if state == "online":
			col = CrooksTheme.FELT_SAFE
		elif state == "offline":
			col = CrooksTheme.BLOOD_DANGER
		draw_circle(c, 5.0, Color(0.05, 0.03, 0.035, 0.95))
		draw_circle(c, 3.6, col)
		draw_circle(c + Vector2(-1.0, -1.0), 1.2, Color(1.0, 0.98, 0.92, 0.78))

const DEFAULT_SERVER_URL := SessionStore.DEFAULT_SERVER_URL

var _mode := "login"  # "login" | "register"
var _busy := false
var _server_url := DEFAULT_SERVER_URL

var _left_col: VBoxContainer
var _title_block: VBoxContainer
var _card_panel: PanelContainer
var _card_body: VBoxContainer
var _fields_box: VBoxContainer

var _status_dot: _ServerStatusDot
var _status_lbl: Label
var _retry_btn: Button
var _last_srv_online := false
var _last_srv_custom_text := ""

var _tab_login_btn: Button
var _tab_register_btn: Button

var _user_lbl: Label
var _user_edit: LineEdit
var _nick_lbl: Label
var _nick_row: VBoxContainer
var _nick_edit: LineEdit
var _pass_lbl: Label
var _pass_edit: LineEdit
var _confirm_lbl: Label
var _confirm_row: VBoxContainer
var _confirm_edit: LineEdit

var _remember_cb: CheckBox

var _feedback_lbl: Label
var _submit_btn: Button

var _lang_btn: Button
var _settings_btn: Button
var _quit_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))
	_set_mode("login", false)

func _build_ui() -> void:
	# 1. Full-screen warm dark-burgundy/ink vignette curtain leaving right ~62% 3D tavern open
	var curtain := TextureRect.new()
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var cgrad := Gradient.new()
	cgrad.colors = PackedColorArray([
		Color(0.052, 0.020, 0.026, 0.88),
		Color(0.048, 0.020, 0.025, 0.82),
		Color(0.042, 0.020, 0.024, 0.44),
		Color(0.035, 0.018, 0.020, 0.12),
		Color(0.030, 0.016, 0.018, 0.04),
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

	# 2. Left Style C Auth Column (x = 52..492, width 440px, vertically centered, right ~62% open!)
	_left_col = VBoxContainer.new()
	_left_col.anchor_left = 0.0
	_left_col.anchor_right = 0.0
	_left_col.anchor_top = 0.0
	_left_col.anchor_bottom = 1.0
	_left_col.offset_left = 52.0
	_left_col.offset_right = 492.0
	_left_col.offset_top = 12.0
	_left_col.offset_bottom = -12.0
	_left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_left_col.add_theme_constant_override("separation", 12)
	_left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_col)

	# Style C Bold Graphic Game Logo Block
	_title_block = CrooksTheme.make_editorial_title("", "", true)
	_title_block.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left_col.add_child(_title_block)

	# Docked Folder Index Tabs + Deep Wine-Burgundy Velvet Riveted Card Stack
	var card_stack := VBoxContainer.new()
	card_stack.add_theme_constant_override("separation", 0)
	card_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(card_stack)

	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 14)
	tab_margin.add_theme_constant_override("margin_right", 14)
	tab_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_stack.add_child(tab_margin)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	tabs.add_theme_constant_override("separation", 6)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_margin.add_child(tabs)

	_tab_login_btn = CrooksTheme.make_underline_tab(L10n.pick("账号登录", "Sign In"), true, 15)
	_tab_login_btn.pressed.connect(func() -> void: _set_mode("login", true))
	tabs.add_child(_tab_login_btn)

	_tab_register_btn = CrooksTheme.make_underline_tab(L10n.pick("注册新账号", "Create Account"), false, 15)
	_tab_register_btn.pressed.connect(func() -> void: _set_mode("register", true))
	tabs.add_child(_tab_register_btn)

	# Signature Wine-Burgundy Velvet Riveted Poker Card
	_card_panel = PanelContainer.new()
	_card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(22.0, 16.0, true))
	CrooksTheme.attach_poker_frame(_card_panel, CrooksTheme.BRASS_GOLD)
	card_stack.add_child(_card_panel)

	_card_body = VBoxContainer.new()
	_card_body.add_theme_constant_override("separation", 11)
	_card_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_panel.add_child(_card_body)

	# Stacked-Label Recessed Charcoal Form Fields (paired side-by-side in Register mode for 720p safety!)
	_fields_box = VBoxContainer.new()
	_fields_box.add_theme_constant_override("separation", 10)
	_fields_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_body.add_child(_fields_box)

	var identity_pair := HBoxContainer.new()
	identity_pair.add_theme_constant_override("separation", 10)
	identity_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fields_box.add_child(identity_pair)

	_user_edit = CrooksTheme.make_input_field(L10n.pick("3-24位字母数字下划线", "3-24 letters, digits, _"), Vector2(150, 38), false, false)
	_user_edit.max_length = 24
	_user_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	var user_box := _make_stacked_field(L10n.pick("账号", "Username"), _user_edit)
	_user_lbl = user_box.get_child(0) as Label
	user_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_pair.add_child(user_box)

	_nick_edit = CrooksTheme.make_input_field(L10n.pick("选填，留空同账号", "Optional display name"), Vector2(150, 38), false, false)
	_nick_edit.max_length = 16
	_nick_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_nick_row = _make_stacked_field(L10n.pick("酒馆昵称（选填）", "Nickname (Optional)"), _nick_edit)
	_nick_lbl = _nick_row.get_child(0) as Label
	_nick_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_pair.add_child(_nick_row)

	var secret_pair := HBoxContainer.new()
	secret_pair.add_theme_constant_override("separation", 10)
	secret_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fields_box.add_child(secret_pair)

	_pass_edit = CrooksTheme.make_input_field(L10n.pick("输入密码（至少6位）", "Password (6+ chars)"), Vector2(150, 38), false, true)
	_pass_edit.max_length = 64
	_pass_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	var pass_box := _make_stacked_field(L10n.pick("密码", "Password"), _pass_edit)
	_pass_lbl = pass_box.get_child(0) as Label
	pass_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secret_pair.add_child(pass_box)

	_confirm_edit = CrooksTheme.make_input_field(L10n.pick("再次输入密码", "Re-enter password"), Vector2(150, 38), false, true)
	_confirm_edit.max_length = 64
	_confirm_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_confirm_row = _make_stacked_field(L10n.pick("确认密码", "Confirm Password"), _confirm_edit)
	_confirm_lbl = _confirm_row.get_child(0) as Label
	_confirm_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secret_pair.add_child(_confirm_row)

	# Options Row: Custom Style C Gold-Checked Remember CheckBox (Zero Server URL Controls!)
	var opt_row := HBoxContainer.new()
	opt_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	opt_row.add_theme_constant_override("separation", 8)
	opt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_body.add_child(opt_row)

	var flat_sb := StyleBoxEmpty.new()
	flat_sb.content_margin_left = 2.0
	flat_sb.content_margin_right = 2.0
	flat_sb.content_margin_top = 1.0
	flat_sb.content_margin_bottom = 1.0

	_remember_cb = CheckBox.new()
	_remember_cb.text = L10n.pick("记住通行证", "Remember session")
	_remember_cb.button_pressed = true
	_remember_cb.focus_mode = Control.FOCUS_ALL
	_remember_cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		_remember_cb.add_theme_stylebox_override(st, flat_sb)
	_remember_cb.add_theme_font_override("font", CrooksTheme.zh_bold())
	_remember_cb.add_theme_font_size_override("font_size", 13)
	_remember_cb.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	_remember_cb.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	_remember_cb.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	opt_row.add_child(_remember_cb)

	# Inline Error / Status Feedback Label (hidden when empty)
	_feedback_lbl = CrooksTheme.make_label("", 12, Color(1.0, 0.56, 0.48), false, true)
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.visible = false
	_card_body.add_child(_feedback_lbl)

	# Iconic Style C Crimson-Gold 3D Beveled Poker CTA
	_submit_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("推门入馆", "ENTER THE TAVERN"), Vector2(360, 48))
	_submit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_submit_btn.pressed.connect(_on_submit_pressed)
	_card_body.add_child(_submit_btn)

	# 3. Top-Right Comic-Bordered Server Online Pill
	var status_pill := PanelContainer.new()
	status_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	status_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status_pill.offset_top = 20.0
	status_pill.offset_right = -26.0
	status_pill.offset_left = -280.0
	status_pill.offset_bottom = 58.0
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.105, 0.082, 0.092, 0.94)
	sp_sb.border_color = Color(0.055, 0.032, 0.036, 1.0)
	sp_sb.border_width_left = 2
	sp_sb.border_width_right = 2
	sp_sb.border_width_top = 2
	sp_sb.border_width_bottom = 3
	sp_sb.set_corner_radius_all(6)
	sp_sb.shadow_color = Color(0.02, 0.01, 0.015, 0.72)
	sp_sb.shadow_size = 6
	sp_sb.shadow_offset = Vector2(0, 3)
	sp_sb.content_margin_left = 12.0
	sp_sb.content_margin_right = 12.0
	sp_sb.content_margin_top = 5.0
	sp_sb.content_margin_bottom = 5.0
	status_pill.add_theme_stylebox_override("panel", sp_sb)
	add_child(status_pill)

	var status_row := HBoxContainer.new()
	status_row.alignment = BoxContainer.ALIGNMENT_END
	status_row.add_theme_constant_override("separation", 8)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.add_child(status_row)

	_status_dot = _ServerStatusDot.new()
	status_row.add_child(_status_dot)

	_status_lbl = CrooksTheme.make_label(L10n.pick("连接中…", "Connecting…"), 12, CrooksTheme.ASH_MUTED, false, true)
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_row.add_child(_status_lbl)

	_retry_btn = CrooksTheme.make_ghost_button(L10n.pick("重试", "Retry"), 12, Vector2(58, 26), CrooksTheme.BRASS_GOLD)
	_retry_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_retry_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		server_health_retry_requested.emit(_get_server_url())
	)
	status_row.add_child(_retry_btn)

	# 4. Bottom-Right Chunky Beveled Game Utility Buttons (Language | Settings | Quit)
	var bot_row := HBoxContainer.new()
	bot_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bot_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bot_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_row.offset_left = -290.0
	bot_row.offset_right = -26.0
	bot_row.offset_top = -62.0
	bot_row.offset_bottom = -22.0
	bot_row.alignment = BoxContainer.ALIGNMENT_END
	bot_row.add_theme_constant_override("separation", 10)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_row)

	_lang_btn = CrooksTheme.make_ghost_button(L10n.t("lang.toggle_btn"), 13, Vector2(64, 36), CrooksTheme.BRASS_GOLD)
	_lang_btn.tooltip_text = L10n.t("lang.toggle_tooltip")
	_lang_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		L10n.toggle_lang()
	)
	bot_row.add_child(_lang_btn)

	_settings_btn = CrooksTheme.make_ghost_button(L10n.pick("设置", "Settings"), 13, Vector2(88, 36), CrooksTheme.BRASS_GOLD)
	_settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	bot_row.add_child(_settings_btn)

	_quit_btn = CrooksTheme.make_ghost_button(L10n.pick("退出", "Quit"), 13, Vector2(78, 36), CrooksTheme.ASH_MUTED)
	_quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	bot_row.add_child(_quit_btn)

func _make_stacked_field(label_text: String, field: LineEdit) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(label_text, 12, Color(0.94, 0.87, 0.74), false, true)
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
	_submit_btn.text = L10n.pick("注册并入馆", "REGISTER & ENTER") if is_reg else L10n.pick("推门入馆", "ENTER THE TAVERN")
	CrooksTheme.set_underline_tab_active(_tab_login_btn, not is_reg)
	CrooksTheme.set_underline_tab_active(_tab_register_btn, is_reg)

	var h := 36.0 if is_reg else 38.0
	var pv := 5.0 if is_reg else 6.0
	_card_body.add_theme_constant_override("separation", 9 if is_reg else 11)
	_fields_box.add_theme_constant_override("separation", 8 if is_reg else 10)
	_apply_input_height(_user_edit, h, pv)
	_apply_input_height(_pass_edit, h, pv)
	_apply_input_height(_nick_edit, 36.0, 5.0)
	_apply_input_height(_confirm_edit, 36.0, 5.0)
	set_error("")

func _get_server_url() -> String:
	var s := _server_url.strip_edges()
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
		set_error(L10n.pick("请输入账号", "Please enter a username."))
		_user_edit.grab_focus()
		return
	if pwd.is_empty():
		set_error(L10n.pick("请输入密码", "Please enter a password."))
		_pass_edit.grab_focus()
		return

	if _mode == "register":
		if not _is_valid_username(uname):
			set_error(L10n.pick("账号须为 3-24 位字母、数字或下划线", "Username must be 3–24 letters, digits, or underscores."))
			_user_edit.grab_focus()
			return
		if pwd.length() < 6:
			set_error(L10n.pick("密码长度至少为 6 位", "Password must be at least 6 characters."))
			_pass_edit.grab_focus()
			return
		if pwd != _confirm_edit.text:
			set_error(L10n.pick("两次输入的密码不一致", "Passwords do not match."))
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
	_last_srv_online = online
	_last_srv_custom_text = text
	if _status_lbl == null:
		return
	var trimmed := text.strip_edges()
	if online:
		_status_dot.state = "online"
		_status_lbl.text = trimmed if not trimmed.is_empty() else L10n.pick("服务在线", "Server Online")
		_status_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		_retry_btn.visible = false
	else:
		var is_checking := trimmed.contains("连接中") or trimmed.contains("检查") or trimmed.to_lower().contains("connect") or trimmed.to_lower().contains("check")
		_status_dot.state = "checking" if is_checking else "offline"
		_status_lbl.text = trimmed if not trimmed.is_empty() else L10n.pick("服务离线", "Server Offline")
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
	_submit_btn.disabled = busy
	_retry_btn.disabled = busy
	if busy:
		_submit_btn.text = msg if not msg.is_empty() else L10n.pick("验证通行证…", "Verifying…")
		if not msg.is_empty():
			_feedback_lbl.text = msg
			_feedback_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
			_feedback_lbl.visible = true
	else:
		_submit_btn.text = L10n.pick("注册并入馆", "REGISTER & ENTER") if _mode == "register" else L10n.pick("推门入馆", "ENTER THE TAVERN")
		if _feedback_lbl.get_theme_color("font_color") == CrooksTheme.BRASS_HOT:
			_feedback_lbl.visible = false

func set_error(msg: String) -> void:
	if _feedback_lbl == null:
		return
	var trimmed := msg.strip_edges()
	_feedback_lbl.text = trimmed
	_feedback_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
	_feedback_lbl.visible = not trimmed.is_empty()

func prefill(username: String, server_url: String, remember: bool) -> void:
	if _user_edit != null and not username.strip_edges().is_empty():
		_user_edit.text = username.strip_edges()
	if not server_url.strip_edges().is_empty():
		_server_url = server_url.strip_edges()
	if _remember_cb != null:
		_remember_cb.button_pressed = remember

func refresh_locale() -> void:
	if _title_block != null:
		CrooksTheme.refresh_editorial_title(_title_block)
	if _tab_login_btn != null:
		_tab_login_btn.text = L10n.pick("账号登录", "Sign In")
	if _tab_register_btn != null:
		_tab_register_btn.text = L10n.pick("注册新账号", "Create Account")
	if _user_lbl != null:
		_user_lbl.text = L10n.pick("账号", "Username")
	if _user_edit != null:
		_user_edit.placeholder_text = L10n.pick("3-24位字母数字下划线", "3-24 letters, digits, _")
	if _nick_lbl != null:
		_nick_lbl.text = L10n.pick("酒馆昵称（选填）", "Nickname (Optional)")
	if _nick_edit != null:
		_nick_edit.placeholder_text = L10n.pick("选填，留空同账号", "Optional display name")
	if _pass_lbl != null:
		_pass_lbl.text = L10n.pick("密码", "Password")
	if _pass_edit != null:
		_pass_edit.placeholder_text = L10n.pick("输入密码（至少6位）", "Password (6+ chars)")
	if _confirm_lbl != null:
		_confirm_lbl.text = L10n.pick("确认密码", "Confirm Password")
	if _confirm_edit != null:
		_confirm_edit.placeholder_text = L10n.pick("再次输入密码", "Re-enter password")
	if _remember_cb != null:
		_remember_cb.text = L10n.pick("记住通行证", "Remember session")
	if _retry_btn != null:
		_retry_btn.text = L10n.pick("重试", "Retry")
	if _lang_btn != null:
		_lang_btn.text = L10n.t("lang.toggle_btn")
		_lang_btn.tooltip_text = L10n.t("lang.toggle_tooltip")
	if _settings_btn != null:
		_settings_btn.text = L10n.pick("设置", "Settings")
	if _quit_btn != null:
		_quit_btn.text = L10n.pick("退出", "Quit")
	if not _busy and _submit_btn != null:
		_submit_btn.text = L10n.pick("注册并入馆", "REGISTER & ENTER") if _mode == "register" else L10n.pick("推门入馆", "ENTER THE TAVERN")
	set_server_status(_last_srv_online, "")
