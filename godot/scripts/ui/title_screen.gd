class_name TitleScreen
extends Control

## Style C HOME Main Menu (`主大厅`) for Crook's Bar.
## - Left ~34%: Feathered dark-burgundy/ink vignette curtain holding the bold comic-outlined
##   title + crimson ribbon plaque, iconic crimson-gold 3D Primary Hero CTA (`联机开黑`), and
##   4 chunky beveled charcoal-and-gold game menu buttons with gold hover highlight + slide.
## - Top-Right: Style C riveted AccountBadge card.
## - Right ~64%: Open 3D tavern stage for the spotlighted hero character.
## - Bottom-Right: Burgundy-trimmed riveted character showcase card with bold gold name,
##   crimson epithet badge, Q/E keycap, and 4 thick-bordered framed portrait thumbnails.

signal start_game_requested
signal play_requested  # Backward-compatible alias emitted alongside start_game_requested
signal multiplayer_requested
signal guide_requested
signal settings_requested
signal quit_requested
signal logout_requested
signal update_requested
signal character_selected(idx: int)
signal ui_sfx(key: String)

var _left_panel: VBoxContainer
var _title_block: VBoxContainer
var _account_badge: AccountBadge
var _version_btn: Button
var _lang_btn: Button
var _has_update_badge := false
var _latest_ver_badge := ""
var _mandatory_badge := false
var _mp_btn: Button
var _solo_btn: Button
var _guide_btn: Button
var _settings_btn: Button
var _quit_btn: Button
var _action_btns: Array[Button] = []
var _menu_spacers: Dictionary = {}  # Button -> Control (for smooth slide-right focus micro-motion)

var _showcase_card: PanelContainer
var _char_info_wrap: VBoxContainer
var _char_title_lbl: Label
var _char_en_lbl: Label
var _char_quote_lbl: Label
var _qe_cap: PanelContainer
var _portrait_btns: Array[Dictionary] = []  # { idx, cid, btn, frame, name_lbl }
var _char_swap_tw: Tween = null

var _selected_idx := 3

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _build_ui() -> void:
	# 1. Left Feathered Dark-Burgundy / Ink Vignette Curtain (keeps right ~64% 3D tavern open!)
	var left_curtain := TextureRect.new()
	left_curtain.anchor_left = 0.0
	left_curtain.anchor_top = 0.0
	left_curtain.anchor_right = 0.46
	left_curtain.anchor_bottom = 1.0
	left_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var cgrad := Gradient.new()
	cgrad.colors = PackedColorArray([
		Color(0.062, 0.022, 0.030, 0.90),
		Color(0.055, 0.020, 0.026, 0.72),
		Color(0.045, 0.018, 0.022, 0.25),
		Color(0.035, 0.016, 0.018, 0.0),
	])
	cgrad.offsets = PackedFloat32Array([0.0, 0.44, 0.74, 1.0])
	var cgtex := GradientTexture2D.new()
	cgtex.gradient = cgrad
	cgtex.fill_from = Vector2(0.0, 0.5)
	cgtex.fill_to = Vector2(1.0, 0.5)
	cgtex.width = 256
	cgtex.height = 16
	left_curtain.texture = cgtex
	add_child(left_curtain)

	# 2. Left Column: Style C Bold Graphic Title + Crimson-Gold CTA + 4 Chunky Beveled Game Menu Buttons
	_left_panel = VBoxContainer.new()
	_left_panel.anchor_left = 0.0
	_left_panel.anchor_right = 0.34
	_left_panel.anchor_top = 0.0
	_left_panel.anchor_bottom = 1.0
	_left_panel.offset_left = 52.0
	_left_panel.offset_right = -12.0
	_left_panel.offset_top = 20.0
	_left_panel.offset_bottom = -20.0
	_left_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_left_panel.add_theme_constant_override("separation", 18)
	_left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_panel)

	_title_block = CrooksTheme.make_editorial_title("", "", false)
	_title_block.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left_panel.add_child(_title_block)

	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 8)
	menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_panel.add_child(menu_box)

	# Primary Hero CTA: Iconic Style C Crimson-Gold 3D Beveled Poker CTA
	_mp_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("联机开黑", "PLAY ONLINE"), Vector2(256, 52))
	_mp_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		multiplayer_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(_mp_btn))

	var cta_gap := Control.new()
	cta_gap.custom_minimum_size = Vector2(1, 4)
	cta_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(cta_gap)

	# 4 Secondary Navigation Items: Chunky Beveled Charcoal-and-Gold Game Buttons
	_solo_btn = _make_game_menu_button(L10n.pick("单人练习局", "Solo Practice"), 16, "SPACE", false)
	_solo_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		start_game_requested.emit()
		play_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(_solo_btn))

	_guide_btn = _make_game_menu_button(L10n.pick("酒馆法则", "House Rules"), 16, "F1", false)
	_guide_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		guide_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(_guide_btn))

	_settings_btn = _make_game_menu_button(L10n.pick("系统设置", "Settings"), 16, "", false)
	_settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(_settings_btn))

	_quit_btn = _make_game_menu_button(L10n.pick("离开酒馆", "Quit"), 15, "", true)
	_quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(_quit_btn))

	_action_btns = [_mp_btn, _solo_btn, _guide_btn, _settings_btn, _quit_btn]
	for i in range(_action_btns.size()):
		var this_b: Button = _action_btns[i]
		var is_nav := i > 0
		this_b.focus_entered.connect(func() -> void:
			_animate_menu_focus(this_b, true)
			if is_nav:
				_set_nav_highlight(this_b, true)
			ui_sfx.emit("click")
		)
		this_b.focus_exited.connect(func() -> void:
			_animate_menu_focus(this_b, false)
			if is_nav:
				_set_nav_highlight(this_b, false)
		)
		this_b.mouse_entered.connect(func() -> void:
			this_b.grab_focus()
		)
	_wire_focus_neighbors()

	# 3. Top-Right Style C AccountBadge
	_account_badge = AccountBadge.new()
	_account_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_account_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_account_badge.offset_top = 20.0
	_account_badge.offset_right = -26.0
	_account_badge.offset_left = -312.0
	_account_badge.offset_bottom = 78.0
	_account_badge.logout_requested.connect(func() -> void: logout_requested.emit())
	_account_badge.settings_requested.connect(func() -> void: settings_requested.emit())
	_account_badge.ui_sfx.connect(func(key: String) -> void: ui_sfx.emit(key))
	add_child(_account_badge)

	# 4. Bottom-Right Frameless Floating Character Switcher (clean Noir typography + circular head-crop medallions!)
	_showcase_card = PanelContainer.new()
	_showcase_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_showcase_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_showcase_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_showcase_card.offset_left = -416.0
	_showcase_card.offset_right = -28.0
	_showcase_card.offset_top = -182.0
	_showcase_card.offset_bottom = -22.0
	_showcase_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var float_sb := StyleBoxEmpty.new()
	float_sb.content_margin_left = 8.0
	float_sb.content_margin_right = 8.0
	float_sb.content_margin_top = 4.0
	float_sb.content_margin_bottom = 4.0
	_showcase_card.add_theme_stylebox_override("panel", float_sb)
	add_child(_showcase_card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showcase_card.add_child(cv)

	_char_info_wrap = VBoxContainer.new()
	_char_info_wrap.add_theme_constant_override("separation", 3)
	_char_info_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_char_info_wrap)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_END
	name_row.add_theme_constant_override("separation", 10)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_info_wrap.add_child(name_row)

	_char_en_lbl = CrooksTheme.make_label("", 11, Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.78), true, true)
	_char_en_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	name_row.add_child(_char_en_lbl)

	_char_title_lbl = Label.new()
	_char_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_char_title_lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
	_char_title_lbl.add_theme_font_size_override("font_size", 22)
	_char_title_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_char_title_lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.012, 0.92))
	_char_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_char_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	name_row.add_child(_char_title_lbl)

	_char_quote_lbl = CrooksTheme.make_label("", 12, Color(0.88, 0.82, 0.73, 0.90), false, false)
	_char_quote_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_char_quote_lbl.clip_text = true
	_char_info_wrap.add_child(_char_quote_lbl)

	var hairline := ColorRect.new()
	hairline.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.34)
	hairline.custom_minimum_size = Vector2(0, 1)
	hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(hairline)

	var portraits_row := HBoxContainer.new()
	portraits_row.alignment = BoxContainer.ALIGNMENT_END
	portraits_row.add_theme_constant_override("separation", 10)
	portraits_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(portraits_row)

	var q_btn := _make_step_key_btn("Q")
	q_btn.pressed.connect(func() -> void:
		var nxt := (_selected_idx - 1 + GameCore.CHARACTER_ORDER.size()) % GameCore.CHARACTER_ORDER.size()
		ui_sfx.emit("click")
		set_selected_character(nxt, true)
		character_selected.emit(nxt)
	)
	portraits_row.add_child(q_btn)

	_portrait_btns.clear()
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var entry := _make_portrait_button(i, cid, prof)
		portraits_row.add_child(entry["wrap"])
		_portrait_btns.append(entry)

	var e_btn := _make_step_key_btn("E")
	e_btn.pressed.connect(func() -> void:
		var nxt := (_selected_idx + 1) % GameCore.CHARACTER_ORDER.size()
		ui_sfx.emit("click")
		set_selected_character(nxt, true)
		character_selected.emit(nxt)
	)
	portraits_row.add_child(e_btn)
	_qe_cap = PanelContainer.new()
	_qe_cap.visible = false
	_qe_cap.set_meta("_cap_highlight", false)
	add_child(_qe_cap)

	# 5. Bottom-Left Subtle Version & Auto-Update + Language Switcher Row
	var foot_row := HBoxContainer.new()
	foot_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot_row.offset_left = 52.0
	foot_row.offset_top = -48.0
	foot_row.offset_right = 340.0
	foot_row.offset_bottom = -18.0
	foot_row.add_theme_constant_override("separation", 8)
	foot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot_row)

	_version_btn = CrooksTheme.make_ghost_button(
		"v%s" % AutoUpdater.get_current_version(),
		12,
		Vector2(96, 30),
		CrooksTheme.ASH_MUTED
	)
	_version_btn.focus_mode = Control.FOCUS_NONE
	_version_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		update_requested.emit()
	)
	foot_row.add_child(_version_btn)

	_lang_btn = CrooksTheme.make_ghost_button(
		L10n.t("lang.toggle_btn"),
		12,
		Vector2(56, 30),
		CrooksTheme.BRASS_GOLD
	)
	_lang_btn.focus_mode = Control.FOCUS_NONE
	_lang_btn.tooltip_text = L10n.t("lang.toggle_tooltip")
	_lang_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		L10n.toggle_lang()
	)
	foot_row.add_child(_lang_btn)

	set_selected_character(_selected_idx, false)

func _make_mini_key_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.085, 0.095, 0.96)
	sb.border_color = Color(0.878, 0.706, 0.353, 0.78)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb

func _make_game_menu_style(state: String, muted := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	match state:
		"hover", "focus":
			sb.bg_color = Color(0.245, 0.095, 0.125, 0.98) if not muted else Color(0.22, 0.13, 0.14, 0.96)
			sb.border_color = Color(0.941, 0.769, 0.353, 1.0)
			sb.border_width_left = 4
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 4
			sb.shadow_color = Color(0.86, 0.54, 0.18, 0.36)
			sb.shadow_size = 7
			sb.shadow_offset = Vector2(0, 3)
		"pressed":
			sb.bg_color = Color(0.16, 0.07, 0.09, 0.98)
			sb.border_color = CrooksTheme.BRASS_HOT
			sb.border_width_left = 4
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 1
			sb.content_margin_top = 10.0
			sb.content_margin_bottom = 6.0
			sb.shadow_size = 2
			sb.shadow_offset = Vector2(0, 1)
		_:
			sb.bg_color = Color(0.135, 0.105, 0.115, 0.94) if not muted else Color(0.105, 0.085, 0.092, 0.88)
			sb.border_color = Color(0.055, 0.032, 0.036, 1.0)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 4
			sb.shadow_color = Color(0.025, 0.012, 0.016, 0.78)
			sb.shadow_size = 5
			sb.shadow_offset = Vector2(0, 3)
	return sb

func _make_game_menu_button(text: String, font_size: int, key_hint := "", muted := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(256, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", CrooksTheme.zh_bold())
	b.add_theme_font_size_override("font_size", font_size)
	var base_col := Color(0.76, 0.69, 0.62) if muted else CrooksTheme.PARCHMENT
	b.add_theme_color_override("font_color", base_col)
	b.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_outline_color", Color(0.055, 0.032, 0.036, 0.92))
	b.add_theme_constant_override("outline_size", 1)
	b.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.025, 0.88))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 2)
	b.add_theme_stylebox_override("normal", _make_game_menu_style("normal", muted))
	b.add_theme_stylebox_override("hover", _make_game_menu_style("hover", muted))
	b.add_theme_stylebox_override("focus", _make_game_menu_style("focus", muted))
	b.add_theme_stylebox_override("pressed", _make_game_menu_style("pressed", muted))
	b.add_theme_stylebox_override("disabled", _make_game_menu_style("normal", muted))
	b.set_meta("_nav_base_col", base_col)

	if key_hint.is_empty():
		b.text = text
	else:
		b.text = ""
		b.tooltip_text = text
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 16.0
		row.offset_right = -12.0
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)

		var lbl := CrooksTheme.make_label(text, font_size, base_col, false, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)
		b.set_meta("_nav_lbl", lbl)

		var k_pill := PanelContainer.new()
		k_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		k_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k_pill.add_theme_stylebox_override("panel", _make_mini_key_style())
		var kl := CrooksTheme.make_label(key_hint, 10, CrooksTheme.ASH_MUTED, true, true)
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		k_pill.add_child(kl)
		row.add_child(k_pill)
		b.set_meta("_nav_key_lbl", kl)
	return b

func _set_nav_highlight(btn: Button, active: bool) -> void:
	if btn.has_meta("_nav_lbl"):
		var lbl: Label = btn.get_meta("_nav_lbl")
		var base_col: Color = btn.get_meta("_nav_base_col")
		if lbl != null:
			lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if active else base_col)
			lbl.add_theme_font_override("font", CrooksTheme.zh_black() if active else CrooksTheme.zh_bold())
	else:
		btn.add_theme_font_override("font", CrooksTheme.zh_black() if active else CrooksTheme.zh_bold())
	if btn.has_meta("_nav_key_lbl"):
		var kl: Label = btn.get_meta("_nav_key_lbl")
		if kl != null:
			kl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if active else CrooksTheme.ASH_MUTED)

func _wrap_menu_button(btn: Button) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 1.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	row.add_child(btn)
	_menu_spacers[btn] = spacer
	return row

func _animate_menu_focus(btn: Button, focused: bool) -> void:
	if not _menu_spacers.has(btn):
		return
	var spacer: Control = _menu_spacers[btn]
	if btn.has_meta("_menu_slide_tw"):
		var prev: Variant = btn.get_meta("_menu_slide_tw")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	var target_x := 8.0 if focused else 0.0
	if btn.is_inside_tree():
		var tw := btn.create_tween()
		btn.set_meta("_menu_slide_tw", tw)
		tw.tween_property(spacer, "custom_minimum_size:x", target_x, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		spacer.custom_minimum_size.x = target_x

func _make_step_key_btn(key_txt: String) -> Button:
	var b := Button.new()
	b.text = key_txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", CrooksTheme.display_num())
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
	b.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.055, 0.060, 0.76)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.18, 0.11, 0.10, 0.90)
	sb_h.border_color = CrooksTheme.BRASS_HOT
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	return b

static var _medallion_shader: Shader = null

static func _get_medallion_shader() -> Shader:
	if _medallion_shader == null:
		_medallion_shader = Shader.new()
		_medallion_shader.code = """
shader_type canvas_item;
uniform float zoom : hint_range(1.0, 2.2) = 1.44;
uniform float y_bias : hint_range(-0.4, 0.4) = -0.14;
uniform float selected : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 centered = UV - vec2(0.5);
	float r = length(centered);
	if (r > 0.50) {
		discard;
	}
	vec2 suv = clamp(centered / zoom + vec2(0.5, 0.5 + y_bias), vec2(0.002), vec2(0.998));
	vec4 tex = texture(TEXTURE, suv);
	float vig = smoothstep(0.50, 0.28, r);
	vec3 col = tex.rgb * mix(0.76, 1.06, selected) * mix(0.72, 1.0, vig);
	float ring_w = mix(0.032, 0.052, selected);
	float ring = smoothstep(0.50 - ring_w, 0.50 - ring_w * 0.45, r);
	vec3 ring_col = mix(vec3(0.52, 0.40, 0.24), vec3(0.98, 0.84, 0.46), selected);
	col = mix(col, ring_col, ring);
	float edge_aa = smoothstep(0.50, 0.482, r);
	COLOR = vec4(col, edge_aa * mix(0.80, 1.0, selected));
}
"""
	return _medallion_shader

func _make_medallion_portrait(cid: String, selected := false) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(62, 62)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := CrooksTheme.load_tex("res://assets/characters/%s.jpg" % cid)
	if tex == null:
		tex = CrooksTheme.load_tex("res://assets/characters/deadpan-shiba.jpg")
	tr.texture = tex
	var smat := ShaderMaterial.new()
	smat.shader = _get_medallion_shader()
	smat.set_shader_parameter("zoom", 1.54 if cid == "clucky" else 1.38)
	smat.set_shader_parameter("y_bias", -0.19 if cid == "clucky" else -0.13)
	smat.set_shader_parameter("selected", 1.0 if selected else 0.0)
	tr.material = smat
	holder.add_child(tr)
	holder.set_meta("_medallion_mat", smat)
	return holder

func _make_portrait_button(idx: int, cid: String, prof: Dictionary) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 4)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(62, 62)
	btn.pivot_offset = Vector2(31, 31)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = L10n.char_title(cid)
	var empty_sb := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)

	var frame := _make_medallion_portrait(cid, false)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_child(frame)
	wrap.add_child(btn)

	var name_lbl := CrooksTheme.make_label(L10n.char_name(cid), 11, Color(0.80, 0.74, 0.65, 0.85), false, true)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrap.add_child(name_lbl)

	var this_idx := idx
	btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		set_selected_character(this_idx, true)
		character_selected.emit(this_idx)
	)
	btn.mouse_entered.connect(func() -> void:
		if _selected_idx != this_idx:
			name_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
			if frame.has_meta("_medallion_mat"):
				(frame.get_meta("_medallion_mat") as ShaderMaterial).set_shader_parameter("selected", 0.45)
	)
	btn.mouse_exited.connect(func() -> void:
		if _selected_idx != this_idx:
			name_lbl.add_theme_color_override("font_color", Color(0.80, 0.74, 0.65, 0.85))
			if frame.has_meta("_medallion_mat"):
				(frame.get_meta("_medallion_mat") as ShaderMaterial).set_shader_parameter("selected", 0.0)
	)

	return {
		"idx": idx,
		"cid": cid,
		"wrap": wrap,
		"btn": btn,
		"frame": frame,
		"name_lbl": name_lbl,
	}

func _wire_focus_neighbors() -> void:
	for i in range(_action_btns.size()):
		var b: Button = _action_btns[i]
		var prev_b: Button = _action_btns[(i - 1 + _action_btns.size()) % _action_btns.size()]
		var next_b: Button = _action_btns[(i + 1) % _action_btns.size()]
		b.focus_neighbor_top = prev_b.get_path()
		b.focus_neighbor_bottom = next_b.get_path()
		b.focus_neighbor_left = prev_b.get_path()
		b.focus_neighbor_right = next_b.get_path()

# --- Public API ---

func set_user(user: Dictionary, online: bool = true) -> void:
	if _account_badge != null:
		_account_badge.set_user(user, online)

func set_update_badge(has_update: bool, latest_version: String = "", mandatory: bool = false) -> void:
	_has_update_badge = has_update
	_latest_ver_badge = latest_version
	_mandatory_badge = mandatory
	if _version_btn == null:
		return
	var cur := AutoUpdater.get_current_version()
	if has_update and not latest_version.is_empty():
		_version_btn.text = L10n.pick("有新版本 v%s", "Update v%s", [latest_version])
		var col := CrooksTheme.BLOOD_DANGER if mandatory else CrooksTheme.BRASS_HOT
		_version_btn.add_theme_color_override("font_color", col)
		_version_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	else:
		_version_btn.text = "v%s" % cur
		_version_btn.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
		_version_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_GOLD)

func set_selected_character(idx: int, animate := true) -> void:
	var prev_idx := _selected_idx
	_selected_idx = clampi(idx, 0, GameCore.CHARACTER_ORDER.size() - 1)
	var cid: String = GameCore.CHARACTER_ORDER[_selected_idx]

	_char_title_lbl.text = L10n.char_title(cid)
	_char_en_lbl.text = L10n.char_species(cid).to_upper() if L10n.is_en() else str(GameCore.CHARACTERS[cid].get("en", "")).to_upper()
	_char_quote_lbl.text = L10n.char_tagline(cid)

	for entry in _portrait_btns:
		var sel: bool = (int(entry["idx"]) == _selected_idx)
		var frame: Control = entry["frame"]
		var name_lbl: Label = entry["name_lbl"]
		var btn: Button = entry["btn"]
		if frame.has_meta("_medallion_mat"):
			(frame.get_meta("_medallion_mat") as ShaderMaterial).set_shader_parameter("selected", 1.0 if sel else 0.0)
		btn.scale = Vector2(1.08, 1.08) if sel else Vector2.ONE
		name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else Color(0.80, 0.74, 0.65, 0.82))
		name_lbl.add_theme_font_override("font", CrooksTheme.zh_bold() if sel else CrooksTheme.zh_regular())
		if sel and animate and prev_idx != _selected_idx and is_inside_tree():
			CrooksTheme.pop_control(btn, 1.14, 0.16)

	if animate and prev_idx != _selected_idx and is_inside_tree():
		if _char_swap_tw != null and _char_swap_tw.is_valid():
			_char_swap_tw.kill()
		_char_info_wrap.modulate.a = 0.0
		_char_swap_tw = _char_info_wrap.create_tween()
		_char_swap_tw.tween_property(_char_info_wrap, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func set_hovered_character(_char_id: String) -> void:
	pass

func update_lineup_anchors(_anchors: Dictionary) -> void:
	pass

func flash_keycap(key_id: String) -> void:
	if key_id == "CHAR" and _qe_cap != null and is_inside_tree():
		CrooksTheme.press_keycap(_qe_cap, CrooksTheme.BRASS_GOLD)

func show_screen(animate := true) -> void:
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _left_panel, 12.0)
	else:
		visible = true
		modulate.a = 1.0
	focus_default()

func hide_screen(animate := true) -> void:
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _left_panel, 10.0)
	else:
		visible = false

func focus_default() -> void:
	focus_action_bar(0)

func is_action_bar_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner := vp.gui_get_focus_owner()
	return owner != null and _action_btns.has(owner)

func focus_action_bar(index: int = 0) -> void:
	if _action_btns.is_empty():
		return
	var clamped := clampi(index, 0, _action_btns.size() - 1)
	if is_inside_tree():
		_action_btns[clamped].grab_focus()

func _set_nav_btn_text(btn: Button, text: String) -> void:
	if btn == null:
		return
	if btn.has_meta("_nav_lbl"):
		var lbl: Label = btn.get_meta("_nav_lbl")
		if lbl != null:
			lbl.text = text
		btn.tooltip_text = text
	else:
		btn.text = text

func refresh_locale() -> void:
	if _title_block != null:
		CrooksTheme.refresh_editorial_title(_title_block)
	if _mp_btn != null:
		_mp_btn.text = L10n.pick("联机开黑", "PLAY ONLINE")
	_set_nav_btn_text(_solo_btn, L10n.pick("单人练习局", "Solo Practice"))
	_set_nav_btn_text(_guide_btn, L10n.pick("酒馆法则", "House Rules"))
	_set_nav_btn_text(_settings_btn, L10n.pick("系统设置", "Settings"))
	_set_nav_btn_text(_quit_btn, L10n.pick("离开酒馆", "Quit"))
	if _lang_btn != null:
		_lang_btn.text = L10n.t("lang.toggle_btn")
		_lang_btn.tooltip_text = L10n.t("lang.toggle_tooltip")
	for entry in _portrait_btns:
		var cid: String = str(entry["cid"])
		var btn: Button = entry["btn"]
		var name_lbl: Label = entry["name_lbl"]
		btn.tooltip_text = L10n.char_title(cid)
		name_lbl.text = L10n.char_name(cid)
	set_update_badge(_has_update_badge, _latest_ver_badge, _mandatory_badge)
	set_selected_character(_selected_idx, false)
