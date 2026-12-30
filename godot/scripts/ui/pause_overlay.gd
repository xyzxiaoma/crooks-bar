class_name PauseOverlay
extends Control

## Left-Curtain 1920s Art-Deco Noir Pause Menu for Crook's Bar.
## Unified with TitleScreen: double-hairline Art-Deco diamond divider,
## FOCUS_ALL focusable buttons with smooth 8px right-slide + luminous brass
## hover sheen + brass diamond accent indicator.

signal resume_requested
signal guide_requested
signal toggle_mute_requested
signal return_title_requested
signal ui_sfx(key: String)

var _col: VBoxContainer
var _items: Array[Dictionary] = []
var _mute_btn: Button
var _selected_idx := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	var veil := TextureRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.92),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.70),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.32),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	veil.texture = gtex
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(veil)

	_col = VBoxContainer.new()
	_col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_col.offset_left = 88
	_col.offset_right = 468
	_col.offset_top = -190
	_col.offset_bottom = 190
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", 12)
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
	hstack.add_theme_constant_override("separation", 1)
	hstack.add_child(CrooksTheme.make_label("暂 停", 36, CrooksTheme.BRASS_HOT, false, true))
	hstack.add_child(CrooksTheme.make_label("TAVERN PAUSED", 11, CrooksTheme.BRASS_GOLD, true, true))
	head.add_child(hstack)
	_col.add_child(head)

	# Unified Art-Deco double-hairline divider with brass diamond
	var rule := CrooksTheme.ArtDecoDivider.new(260.0, CrooksTheme.BRASS_GOLD, true, true)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_col.add_child(rule)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	_col.add_child(sp)

	var defs := [
		{"text": "继续牌局", "primary": true, "cb": func() -> void: resume_requested.emit()},
		{"text": "酒馆法则", "primary": false, "cb": func() -> void: guide_requested.emit()},
		{"text": "音效 · 开启", "primary": false, "cb": func() -> void: toggle_mute_requested.emit()},
		{"text": "返回主菜单", "primary": false, "cb": func() -> void: return_title_requested.emit()},
	]

	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var item := _make_pause_item(d["text"], d["primary"], i, d["cb"])
		_col.add_child(item["row"])
		_items.append(item)
		if i == 2:
			_mute_btn = item["btn"]

	for i in range(_items.size()):
		var b: Button = _items[i]["btn"]
		b.focus_neighbor_top = _items[(i - 1 + _items.size()) % _items.size()]["btn"].get_path()
		b.focus_neighbor_bottom = _items[(i + 1) % _items.size()]["btn"].get_path()

	var pkeys := VBoxContainer.new()
	pkeys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pkeys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pkeys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pkeys.offset_left = -280
	pkeys.offset_right = -34
	pkeys.offset_top = -156
	pkeys.offset_bottom = -24
	pkeys.alignment = BoxContainer.ALIGNMENT_END
	pkeys.add_theme_constant_override("separation", 8)
	pkeys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pkeys.add_child(CrooksTheme.make_keycap_row("W / S", "选择", CrooksTheme.BRASS_GOLD, false)["row"])
	pkeys.add_child(CrooksTheme.make_keycap_row("ENTER", "确认", CrooksTheme.BRASS_HOT, true)["row"])
	pkeys.add_child(CrooksTheme.make_keycap_row("ESC", "继续牌局", CrooksTheme.BRASS_DIM, false)["row"])
	add_child(pkeys)

func _make_pause_item(label_text: String, primary: bool, idx: int, callback: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 1)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var bar := ColorRect.new()
	bar.color = CrooksTheme.BRASS_HOT
	bar.custom_minimum_size = Vector2(3, 28 if primary else 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	var diamond := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(10, 10))
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diamond.modulate.a = 0.0
	row.add_child(diamond)

	var btn := Button.new()
	btn.text = label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(252, 42 if primary else 38)
	btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	btn.add_theme_font_size_override("font_size", 26 if primary else 22)
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if primary else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)

	var norm := StyleBoxEmpty.new()
	norm.content_margin_left = 10
	norm.content_margin_right = 20
	norm.content_margin_top = 4
	norm.content_margin_bottom = 4

	var active_sb := CrooksTheme.make_hover_sheen_style(CrooksTheme.BRASS_GOLD)
	active_sb.content_margin_left = 10

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", active_sb)
	btn.add_theme_stylebox_override("focus", active_sb)
	btn.add_theme_stylebox_override("pressed", active_sb)
	row.add_child(btn)

	var item := {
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
	if btn.has_meta("_focus_tw"):
		var prev: Tween = btn.get_meta("_focus_tw")
		if prev != null and prev.is_valid():
			prev.kill()
	var tw := btn.create_tween().set_parallel(true)
	btn.set_meta("_focus_tw", tw)
	tw.tween_property(spacer, "custom_minimum_size:x", 8.0 if focused else 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bar, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(diamond, "modulate:a", 1.0 if focused else 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var base_col := CrooksTheme.BRASS_GOLD if bool(item["primary"]) else CrooksTheme.PARCHMENT
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if focused else base_col)

func set_muted(muted: bool) -> void:
	if _mute_btn != null:
		_mute_btn.text = "音效 · 关闭" if muted else "音效 · 开启"

func move_selection(delta: int) -> void:
	if _items.is_empty():
		return
	_selected_idx = (_selected_idx + delta + _items.size()) % _items.size()
	(_items[_selected_idx]["btn"] as Button).grab_focus()

func activate_selected() -> void:
	if _items.is_empty():
		return
	(_items[_selected_idx]["btn"] as Button).emit_signal("pressed")

func show_overlay(muted: bool, animate := true) -> void:
	set_muted(muted)
	_selected_idx = 0
	if animate:
		CrooksTheme.animate_overlay(self, true, _col, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	focus_default()

func hide_overlay(animate := true) -> void:
	if animate and visible:
		CrooksTheme.animate_overlay(self, false, _col, 10.0)
	else:
		visible = false

func focus_default() -> void:
	if not _items.is_empty():
		var b: Button = _items[clampi(_selected_idx, 0, _items.size() - 1)]["btn"]
		b.grab_focus()
		_animate_item(_items[clampi(_selected_idx, 0, _items.size() - 1)], true)
