class_name ToastStack
extends Control

## Non-blocking 1920s Noir Toast Notification Stack for Crook's Bar.
## Mounted at top-right below HUD utility keycaps & mic pill (`MOUSE_FILTER_IGNORE`),
## cleanly decoupled from CinemaBanner so system / network / voice notices never
## interrupt 3D tabletop gameplay or reveal ribbons.
## Supports up to 3 stacked toasts with slide-in + fade-in (0.18s) and auto-dismiss.

const MAX_TOASTS := 3
const TOAST_WIDTH := 332.0
const SLIDE_OFFSET_PX := 26.0

## Etched vintage Art-Deco glyph per toast level (zero system emojis!)
class _ToastGlyph extends Control:
	var level := "info":
		set(v):
			level = v
			queue_redraw()
	var accent := CrooksTheme.BRASS_GOLD:
		set(v):
			accent = v
			queue_redraw()

	func _init(p_level: String = "info", p_accent: Color = CrooksTheme.BRASS_GOLD) -> void:
		level = p_level
		accent = p_accent
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		if level == "danger" or level == "warn":
			# Vintage diamond warning frame + crisp exclamation stem
			var r := 6.6
			var pts := PackedVector2Array([
				c + Vector2(0.0, -r),
				c + Vector2(r, 0.0),
				c + Vector2(0.0, r),
				c + Vector2(-r, 0.0),
			])
			draw_colored_polygon(pts, Color(accent.r, accent.g, accent.b, 0.22))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), accent, 1.4, true)
			draw_line(c + Vector2(0.0, -3.2), c + Vector2(0.0, 0.8), CrooksTheme.PARCHMENT, 1.6, true)
			draw_circle(c + Vector2(0.0, 3.1), 1.0, CrooksTheme.PARCHMENT)
		elif level == "safe" or level == "success":
			# Etched brass ring + clean check stroke
			draw_arc(c, 6.2, 0.0, TAU, 24, accent, 1.4, true)
			draw_polyline(PackedVector2Array([
				c + Vector2(-3.0, 0.2),
				c + Vector2(-0.6, 2.6),
				c + Vector2(3.4, -2.4),
			]), CrooksTheme.PARCHMENT, 1.6, true)
		else:
			# Faceted Art-Deco diamond
			var r := 5.6
			var pts := PackedVector2Array([
				c + Vector2(0.0, -r),
				c + Vector2(r * 1.05, 0.0),
				c + Vector2(0.0, r),
				c + Vector2(-r * 1.05, 0.0),
			])
			draw_colored_polygon(pts, accent)
			draw_circle(c, 1.6, CrooksTheme.BRASS_HOT)

var _stack: VBoxContainer
var _entries: Array[Dictionary] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	_stack = VBoxContainer.new()
	_stack.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stack.grow_vertical = Control.GROW_DIRECTION_END
	_stack.offset_left = -(TOAST_WIDTH + 24.0)
	_stack.offset_right = -24.0
	_stack.offset_top = 104.0
	_stack.offset_bottom = 104.0
	_stack.add_theme_constant_override("separation", 8)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack)

func _accent_for_level(level: String) -> Color:
	match level.strip_edges().to_lower():
		"warn", "warning":
			return CrooksTheme.BRASS_HOT
		"danger", "error":
			return CrooksTheme.BLOOD_DANGER
		"safe", "success":
			return CrooksTheme.FELT_SAFE
		_:
			return CrooksTheme.BRASS_GOLD

func _make_toast_style(accent: Color, is_danger: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var base_bg := CrooksTheme.BLOOD_DARK if is_danger else CrooksTheme.INK_DEEP
	sb.bg_color = Color(
		lerpf(CrooksTheme.INK_DEEP.r, base_bg.r, 0.36),
		lerpf(CrooksTheme.INK_DEEP.g, base_bg.g, 0.36),
		lerpf(CrooksTheme.INK_DEEP.b, base_bg.b, 0.36),
		0.90
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.84)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.72)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb

func _set_slide_margin(px: float, slot: MarginContainer) -> void:
	if is_instance_valid(slot):
		var v := int(round(px))
		slot.add_theme_constant_override("margin_left", v)
		slot.add_theme_constant_override("margin_right", -v)

func push_toast(text: String, level: String = "info", duration: float = 3.0) -> void:
	var clean_text := text.strip_edges()
	if clean_text.is_empty():
		return
	if _stack == null:
		_build_ui()

	# Enforce max 3 visible toasts by evicting the oldest active entry
	while _entries.size() >= MAX_TOASTS:
		_dismiss_entry(_entries[0], true)

	var norm_level := level.strip_edges().to_lower()
	var accent := _accent_for_level(norm_level)
	var is_danger := (norm_level == "danger" or norm_level == "error")

	var slot := MarginContainer.new()
	slot.custom_minimum_size = Vector2(TOAST_WIDTH, 0.0)
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_slide_margin(SLIDE_OFFSET_PX, slot)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _make_toast_style(accent, is_danger))
	slot.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	var glyph := _ToastGlyph.new(norm_level, accent)
	row.add_child(glyph)

	var text_col := CrooksTheme.BRASS_HOT if norm_level == "warn" else CrooksTheme.PARCHMENT
	var lbl := CrooksTheme.make_label(clean_text, 14, text_col, false, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	_stack.add_child(slot)

	var entry := {
		"slot": slot,
		"tween": null,
		"dismissing": false,
	}
	_entries.append(entry)

	var hold_sec := clampf(duration, 0.8, 12.0)
	if is_inside_tree():
		slot.modulate.a = 0.0
		var tw := create_tween()
		entry["tween"] = tw
		var enter := tw.set_parallel(true)
		enter.tween_property(slot, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		enter.tween_method(_set_slide_margin.bind(slot), SLIDE_OFFSET_PX, 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.chain().tween_interval(hold_sec)
		tw.chain().tween_callback(func() -> void: _dismiss_entry(entry, false))
	else:
		slot.modulate.a = 1.0
		_set_slide_margin(0.0, slot)

func _dismiss_entry(entry: Dictionary, immediate: bool) -> void:
	if bool(entry.get("dismissing", false)):
		return
	entry["dismissing"] = true
	var idx := _entries.find(entry)
	if idx != -1:
		_entries.remove_at(idx)

	var prev_tw: Tween = entry.get("tween", null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var slot: MarginContainer = entry.get("slot", null)
	if slot == null or not is_instance_valid(slot):
		return

	if immediate or not is_inside_tree():
		if slot.get_parent() != null:
			slot.get_parent().remove_child(slot)
		slot.queue_free()
		return

	var out_tw := create_tween().set_parallel(true)
	entry["tween"] = out_tw
	out_tw.tween_property(slot, "modulate:a", 0.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	out_tw.tween_method(_set_slide_margin.bind(slot), 0.0, 18.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	out_tw.chain().tween_callback(func() -> void:
		if is_instance_valid(slot):
			if slot.get_parent() != null:
				slot.get_parent().remove_child(slot)
			slot.queue_free()
	)

func clear_all() -> void:
	var copy := _entries.duplicate()
	_entries.clear()
	for entry in copy:
		var tw: Tween = entry.get("tween", null)
		if tw != null and tw.is_valid():
			tw.kill()
		var slot: MarginContainer = entry.get("slot", null)
		if slot != null and is_instance_valid(slot):
			if slot.get_parent() != null:
				slot.get_parent().remove_child(slot)
			slot.queue_free()
	if _stack != null:
		for ch in _stack.get_children():
			_stack.remove_child(ch)
			ch.queue_free()
