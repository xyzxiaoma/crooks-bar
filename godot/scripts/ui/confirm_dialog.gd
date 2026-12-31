class_name ConfirmDialog
extends Control

## Style C (Stylized Dark-Comedy Speakeasy Poker) Modal Confirmation Dialog for Crook's Bar.
## Guards destructive actions (leave room, disband room, kick player, quit game).
## - Danger mode uses deep burgundy velvet (`make_poker_velvet_style(..., true)`) + brass rivets
##   and places initial focus on Cancel to prevent accidental Enter confirms.
## - Supports ESC to cancel and Tab / Left / Right to switch focus between buttons.

signal confirmed(action_id: String)
signal cancelled(action_id: String)
signal ui_sfx(key: String)

const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)

## Custom comic-ink rimmed Art-Deco wax-seal crest glyph for modal header (zero emojis!)
class _ConfirmCrest extends Control:
	var is_danger := true:
		set(v):
			is_danger = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(48, 48)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var accent := CrooksTheme.BLOOD_DANGER if is_danger else CrooksTheme.BRASS_GOLD
		var r := 20.0
		var outer := PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(r, 0.0),
			c + Vector2(0.0, r),
			c + Vector2(-r, 0.0),
		])
		var shadow := PackedVector2Array()
		for pt in outer:
			shadow.append(pt + Vector2(0.0, 2.5))
		draw_colored_polygon(shadow, Color(0.04, 0.015, 0.015, 0.85))
		draw_colored_polygon(outer, Color(0.42, 0.08, 0.11, 0.98) if is_danger else Color(0.24, 0.16, 0.08, 0.98))
		draw_polyline(PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[0]]), Color(0.06, 0.03, 0.03), 3.2, true)
		draw_polyline(PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[0]]), CrooksTheme.BRASS_GOLD, 1.8, true)

		var inner_r := 14.0
		var inner := PackedVector2Array([
			c + Vector2(0.0, -inner_r),
			c + Vector2(inner_r, 0.0),
			c + Vector2(0.0, inner_r),
			c + Vector2(-inner_r, 0.0),
		])
		draw_polyline(PackedVector2Array([inner[0], inner[1], inner[2], inner[3], inner[0]]), Color(accent.r, accent.g, accent.b, 0.55), 1.1, true)

		if is_danger:
			draw_line(c + Vector2(0.0, -7.2), c + Vector2(0.0, 2.0), CrooksTheme.BRASS_HOT, 3.0, true)
			draw_circle(c + Vector2(0.0, 6.8), 2.0, CrooksTheme.BRASS_HOT)
		else:
			draw_arc(c + Vector2(0.0, -2.5), 3.6, PI * 0.85, TAU + 0.15, 16, CrooksTheme.BRASS_HOT, 2.4, true)
			draw_line(c + Vector2(0.0, 1.0), c + Vector2(0.0, 3.2), CrooksTheme.BRASS_HOT, 2.4, true)
			draw_circle(c + Vector2(0.0, 6.8), 1.8, CrooksTheme.BRASS_HOT)

var _panel: PanelContainer
var _crest: _ConfirmCrest
var _title_lbl: Label
var _divider: CrooksTheme.ArtDecoDivider
var _body_lbl: Label
var _cancel_btn: Button
var _confirm_btn: Button

var _action_id := ""
var _open := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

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
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.045, 0.020, 0.022, 0.84)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(_on_scrim_gui_input)
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(486, 0)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(30.0, 24.0, true))
	CrooksTheme.attach_poker_frame(_panel, CrooksTheme.BRASS_GOLD)
	center.add_child(_panel)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)

	_crest = _ConfirmCrest.new()
	col.add_child(_crest)

	_title_lbl = _make_comic_title(L10n.pick("请确认操作", "Confirm Action"), 26, CrooksTheme.BRASS_HOT, 4)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title_lbl)

	_divider = CrooksTheme.ArtDecoDivider.new(300.0, CrooksTheme.BRASS_GOLD, false, false)
	_divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_divider)

	_body_lbl = CrooksTheme.make_label("", 15, CrooksTheme.PARCHMENT, false, false)
	_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.custom_minimum_size = Vector2(400, 38)
	col.add_child(_body_lbl)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sp)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(btn_row)

	# Chunky beveled charcoal/brass Cancel button
	_cancel_btn = CrooksTheme.make_ghost_button(L10n.t("common.cancel"), 15, Vector2(178, 44), CrooksTheme.BRASS_GOLD)
	_cancel_btn.pressed.connect(_do_cancel)
	_cancel_btn.mouse_entered.connect(func() -> void: _cancel_btn.grab_focus())
	btn_row.add_child(_cancel_btn)

	# Iconic crimson-gold 3D Confirm CTA (do NOT override styleboxes!)
	_confirm_btn = CrooksTheme.make_primary_brass_cta(L10n.t("common.ok"), Vector2(178, 44))
	_confirm_btn.pressed.connect(_do_confirm)
	_confirm_btn.mouse_entered.connect(func() -> void: _confirm_btn.grab_focus())
	btn_row.add_child(_confirm_btn)

	_cancel_btn.focus_neighbor_left = _confirm_btn.get_path()
	_cancel_btn.focus_neighbor_right = _confirm_btn.get_path()
	_cancel_btn.focus_neighbor_top = _confirm_btn.get_path()
	_cancel_btn.focus_neighbor_bottom = _confirm_btn.get_path()
	_confirm_btn.focus_neighbor_left = _cancel_btn.get_path()
	_confirm_btn.focus_neighbor_right = _cancel_btn.get_path()
	_confirm_btn.focus_neighbor_top = _cancel_btn.get_path()
	_confirm_btn.focus_neighbor_bottom = _cancel_btn.get_path()

func _on_scrim_gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_do_cancel()

func _shortcut_input(event: InputEvent) -> void:
	if not _open or not visible:
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_ESCAPE:
			_do_cancel()
			get_viewport().set_input_as_handled()
		KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D, KEY_TAB:
			_toggle_button_focus()
			get_viewport().set_input_as_handled()

func _toggle_button_focus() -> void:
	if not is_inside_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner == _cancel_btn:
		_confirm_btn.grab_focus()
	else:
		_cancel_btn.grab_focus()
	ui_sfx.emit("click")

func _do_confirm() -> void:
	if not _open:
		return
	var aid := _action_id
	ui_sfx.emit("click")
	close_dialog()
	confirmed.emit(aid)

func _do_cancel() -> void:
	if not _open:
		return
	var aid := _action_id
	ui_sfx.emit("click")
	close_dialog()
	cancelled.emit(aid)

# --- Public API ---

func ask(action_id: String, title: String, body: String, confirm_text: String = "", cancel_text: String = "", is_danger: bool = true) -> void:
	if _panel == null:
		_build_ui()
	_action_id = action_id
	_open = true

	_crest.is_danger = is_danger
	_title_lbl.text = title
	_title_lbl.add_theme_color_override("font_color", Color(0.988, 0.878, 0.545))
	_divider.accent_color = CrooksTheme.BRASS_GOLD if not is_danger else CrooksTheme.BLOOD_DANGER
	_body_lbl.text = body
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(30.0, 24.0, is_danger))

	_confirm_btn.text = confirm_text if not confirm_text.is_empty() else L10n.t("common.ok")
	_cancel_btn.text = cancel_text if not cancel_text.is_empty() else L10n.t("common.cancel")

	if is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _panel, 12.0)
	else:
		visible = true
		modulate.a = 1.0

	# For danger prompts, place initial focus on Cancel to guard against accidental Enter!
	if is_inside_tree():
		if is_danger:
			_cancel_btn.grab_focus()
		else:
			_confirm_btn.grab_focus()

func close_dialog() -> void:
	_open = false
	if is_inside_tree() and visible:
		CrooksTheme.animate_overlay(self, false, _panel, 10.0)
	else:
		visible = false

func is_open() -> bool:
	return _open
