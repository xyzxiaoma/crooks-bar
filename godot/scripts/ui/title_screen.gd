class_name TitleScreen
extends Control

## HOME Main Menu (`主大厅`) for Crook's Bar — Pure Liar's Bar Editorial Restraint.
## - Left ~34%: Soft feathered dark-ink curtain holding the pure typographic editorial title,
##   solid burnished antique-gold Primary Hero CTA (`联机开黑`), and 4 borderless typographic
##   navigation links with crisp 3px gold left bar + gentle 6px slide on hover/focus.
## - Top-Right: Sleek translucent AccountBadge pill.
## - Right ~64%: Completely unobstructed 3D tavern stage for the spotlighted hero character.
## - Bottom-Right: Minimal floating character presentation above 4 framed portrait thumbnails.

signal start_game_requested
signal play_requested  # Backward-compatible alias emitted alongside start_game_requested
signal multiplayer_requested
signal guide_requested
signal settings_requested
signal quit_requested
signal logout_requested
signal character_selected(idx: int)
signal ui_sfx(key: String)

var _left_panel: VBoxContainer
var _account_badge: AccountBadge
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

func _build_ui() -> void:
	# 1. Left Soft Feathered Dark-Ink Vertical Curtain (Zero harsh solid box!)
	var left_curtain := TextureRect.new()
	left_curtain.anchor_left = 0.0
	left_curtain.anchor_top = 0.0
	left_curtain.anchor_right = 0.46
	left_curtain.anchor_bottom = 1.0
	left_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var cgrad := Gradient.new()
	cgrad.colors = PackedColorArray([
		Color(0.039, 0.024, 0.016, 0.90),
		Color(0.039, 0.024, 0.016, 0.72),
		Color(0.039, 0.024, 0.016, 0.26),
		Color(0.039, 0.024, 0.016, 0.0),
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

	# 2. Left Column: Editorial Typographic Title + Primary Gold CTA + 4 Borderless Nav Links
	_left_panel = VBoxContainer.new()
	_left_panel.anchor_left = 0.0
	_left_panel.anchor_right = 0.34
	_left_panel.anchor_top = 0.0
	_left_panel.anchor_bottom = 1.0
	_left_panel.offset_left = 56.0
	_left_panel.offset_right = -12.0
	_left_panel.offset_top = 28.0
	_left_panel.offset_bottom = -28.0
	_left_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_left_panel.add_theme_constant_override("separation", 22)
	_left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_panel)

	var title_block := CrooksTheme.make_editorial_title("奸商酒馆", "CROOK'S BAR", false)
	title_block.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left_panel.add_child(title_block)

	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 6)
	menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_panel.add_child(menu_box)

	# Primary Hero CTA: Solid Burnished Antique Gold
	var mp_btn := CrooksTheme.make_primary_brass_cta("联机开黑", Vector2(248, 48))
	mp_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		multiplayer_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(mp_btn))

	var cta_gap := Control.new()
	cta_gap.custom_minimum_size = Vector2(1, 8)
	cta_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(cta_gap)

	# 4 Secondary Navigation Items: Borderless Pure Typographic Links
	var solo_btn := _make_editorial_nav_button("单人练习局", 17, "SPACE", false)
	solo_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		start_game_requested.emit()
		play_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(solo_btn))

	var guide_btn := _make_editorial_nav_button("酒馆法则", 16, "F1", false)
	guide_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		guide_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(guide_btn))

	var settings_btn := _make_editorial_nav_button("系统设置", 16, "", false)
	settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(settings_btn))

	var quit_btn := _make_editorial_nav_button("离开酒馆", 15, "", true)
	quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	menu_box.add_child(_wrap_menu_button(quit_btn))

	_action_btns = [mp_btn, solo_btn, guide_btn, settings_btn, quit_btn]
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

	# 3. Top-Right AccountBadge
	_account_badge = AccountBadge.new()
	_account_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_account_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_account_badge.offset_top = 22.0
	_account_badge.offset_right = -28.0
	_account_badge.offset_left = -300.0
	_account_badge.offset_bottom = 72.0
	_account_badge.logout_requested.connect(func() -> void: logout_requested.emit())
	_account_badge.settings_requested.connect(func() -> void: settings_requested.emit())
	_account_badge.ui_sfx.connect(func(key: String) -> void: ui_sfx.emit(key))
	add_child(_account_badge)

	# 4. Bottom-Right Minimal Floating Character Presentation + 4 Framed Portrait Thumbnails
	_showcase_card = PanelContainer.new()
	_showcase_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_showcase_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_showcase_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_showcase_card.offset_left = -364.0
	_showcase_card.offset_right = -28.0
	_showcase_card.offset_top = -194.0
	_showcase_card.offset_bottom = -22.0
	_showcase_card.add_theme_stylebox_override("panel", _make_floating_strip_style())
	add_child(_showcase_card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showcase_card.add_child(cv)

	_char_info_wrap = VBoxContainer.new()
	_char_info_wrap.add_theme_constant_override("separation", 2)
	_char_info_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_char_info_wrap)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	name_row.add_theme_constant_override("separation", 8)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_info_wrap.add_child(name_row)

	_char_title_lbl = CrooksTheme.make_label("", 18, Color(0.96, 0.92, 0.84), false, true)
	_char_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_char_title_lbl)

	_char_en_lbl = CrooksTheme.make_label("", 11, CrooksTheme.BRASS_GOLD, true, true)
	_char_en_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_en_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_char_en_lbl)

	_qe_cap = PanelContainer.new()
	_qe_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_qe_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qe_cap.add_theme_stylebox_override("panel", _make_mini_key_style())
	_qe_cap.set_meta("_cap_highlight", false)
	var qe_lbl := CrooksTheme.make_label("Q / E", 10, CrooksTheme.ASH_MUTED, true, true)
	qe_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qe_cap.add_child(qe_lbl)
	name_row.add_child(_qe_cap)

	_char_quote_lbl = CrooksTheme.make_label("", 12, CrooksTheme.ASH_MUTED, false, false)
	_char_quote_lbl.clip_text = true
	_char_info_wrap.add_child(_char_quote_lbl)

	var portraits_row := HBoxContainer.new()
	portraits_row.alignment = BoxContainer.ALIGNMENT_CENTER
	portraits_row.add_theme_constant_override("separation", 10)
	portraits_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(portraits_row)

	_portrait_btns.clear()
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var entry := _make_portrait_button(i, cid, prof)
		portraits_row.add_child(entry["wrap"])
		_portrait_btns.append(entry)

	set_selected_character(_selected_idx, false)

func _make_floating_strip_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.028, 0.018, 0.56)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_width_top = 1
	sb.border_color = Color(0.878, 0.706, 0.353, 0.22)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.02, 0.012, 0.006, 0.45)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	return sb

func _make_mini_key_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.941, 0.831, 0.05)
	sb.border_color = Color(0.878, 0.706, 0.353, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb

func _make_editorial_nav_style(state: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	match state:
		"hover", "focus":
			sb.bg_color = Color(0.878, 0.706, 0.353, 0.09)
			sb.border_width_left = 3
			sb.border_width_top = 0
			sb.border_width_right = 0
			sb.border_width_bottom = 0
			sb.border_color = CrooksTheme.BRASS_GOLD
			sb.corner_radius_top_right = 4
			sb.corner_radius_bottom_right = 4
		"pressed":
			sb.bg_color = Color(0.878, 0.706, 0.353, 0.16)
			sb.border_width_left = 3
			sb.border_width_top = 0
			sb.border_width_right = 0
			sb.border_width_bottom = 0
			sb.border_color = CrooksTheme.BRASS_HOT
			sb.corner_radius_top_right = 4
			sb.corner_radius_bottom_right = 4
		_:
			sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			sb.set_border_width_all(0)
	return sb

func _make_editorial_nav_button(text: String, font_size: int, key_hint := "", muted := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(248, 40)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", CrooksTheme.zh_regular())
	b.add_theme_font_size_override("font_size", font_size)
	var base_col := CrooksTheme.ASH_MUTED if muted else CrooksTheme.PARCHMENT
	b.add_theme_color_override("font_color", base_col)
	b.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	b.add_theme_stylebox_override("normal", _make_editorial_nav_style("normal"))
	b.add_theme_stylebox_override("hover", _make_editorial_nav_style("hover"))
	b.add_theme_stylebox_override("focus", _make_editorial_nav_style("focus"))
	b.add_theme_stylebox_override("pressed", _make_editorial_nav_style("pressed"))
	b.add_theme_stylebox_override("disabled", _make_editorial_nav_style("normal"))
	b.set_meta("_nav_base_col", base_col)

	if key_hint.is_empty():
		b.text = text
	else:
		b.text = ""
		b.tooltip_text = text
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 14.0
		row.offset_right = -14.0
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)

		var lbl := CrooksTheme.make_label(text, font_size, base_col, false, false)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)
		b.set_meta("_nav_lbl", lbl)

		var kl := CrooksTheme.make_label(key_hint, 11, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.70), true, true)
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(kl)
		b.set_meta("_nav_key_lbl", kl)
	return b

func _set_nav_highlight(btn: Button, active: bool) -> void:
	if btn.has_meta("_nav_lbl"):
		var lbl: Label = btn.get_meta("_nav_lbl")
		var base_col: Color = btn.get_meta("_nav_base_col")
		if lbl != null:
			lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if active else base_col)
			lbl.add_theme_font_override("font", CrooksTheme.zh_bold() if active else CrooksTheme.zh_regular())
	else:
		btn.add_theme_font_override("font", CrooksTheme.zh_bold() if active else CrooksTheme.zh_regular())
	if btn.has_meta("_nav_key_lbl"):
		var kl: Label = btn.get_meta("_nav_key_lbl")
		if kl != null:
			kl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if active else Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.70))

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
	var target_x := 6.0 if focused else 0.0
	if btn.is_inside_tree():
		var tw := btn.create_tween()
		btn.set_meta("_menu_slide_tw", tw)
		tw.tween_property(spacer, "custom_minimum_size:x", target_x, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		spacer.custom_minimum_size.x = target_x

func _make_portrait_button(idx: int, cid: String, prof: Dictionary) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 4)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(66, 70)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = str(prof.get("title", prof.get("name", "")))
	var empty_sb := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)

	var frame := CrooksTheme.make_portrait_frame(cid, Vector2(66, 70), false)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_child(frame)
	wrap.add_child(btn)

	var name_lbl := CrooksTheme.make_label(str(prof["name"]), 11, CrooksTheme.ASH_MUTED, false, false)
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
	)
	btn.mouse_exited.connect(func() -> void:
		if _selected_idx != this_idx:
			name_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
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

func set_selected_character(idx: int, animate := true) -> void:
	var prev_idx := _selected_idx
	_selected_idx = clampi(idx, 0, GameCore.CHARACTER_ORDER.size() - 1)
	var cid: String = GameCore.CHARACTER_ORDER[_selected_idx]
	var prof: Dictionary = GameCore.CHARACTERS[cid]

	_char_title_lbl.text = str(prof.get("title", prof.get("name", "")))
	_char_en_lbl.text = str(prof.get("en", "")).to_upper()
	_char_quote_lbl.text = str(prof.get("tagline", ""))

	for entry in _portrait_btns:
		var sel: bool = (int(entry["idx"]) == _selected_idx)
		var frame: Control = entry["frame"]
		var name_lbl: Label = entry["name_lbl"]
		var btn: Button = entry["btn"]
		CrooksTheme.update_portrait_frame(frame, str(entry["cid"]), sel)
		name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else CrooksTheme.ASH_MUTED)
		name_lbl.add_theme_font_override("font", CrooksTheme.zh_bold() if sel else CrooksTheme.zh_regular())
		if sel and animate and prev_idx != _selected_idx and is_inside_tree():
			CrooksTheme.pop_control(btn, 1.07, 0.14)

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
