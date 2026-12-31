class_name CinemaBanner
extends Control

## Theatrical 1920s Noir Sweep Cinema Beat Banner for Crook's Bar.
## 1. Classic warm ribbon (`show_banner`): translucent dark-ink ribbon with double
##    Art-Deco brass hairlines and expanding central diamond accent.
## 2. High-contrast impact callout (`show_impact`): dramatic flaring Art-Deco
##    gold/crimson rules sweeping outward alongside overshoot typography and
##    diamond reticle ornament (`定时炸弹！`, `空 枪 ！`, `实弹击发！`).

class _ImpactOrnament extends Control:
	var accent_color := CrooksTheme.BLOOD_DANGER:
		set(v):
			accent_color = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(380, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cy := size.y * 0.5
		var cx := size.x * 0.5
		var span := minf(size.x * 0.48, 178.0)
		var gap := 16.0
		var col := Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
		var mid := Color(accent_color.r, accent_color.g, accent_color.b, 0.45)
		var dim := Color(accent_color.r, accent_color.g, accent_color.b, 0.14)

		# Tapered Art-Deco primary flaring wings
		draw_line(Vector2(cx - span, cy), Vector2(cx - gap, cy), dim, 1.0, true)
		draw_line(Vector2(cx - span * 0.62, cy), Vector2(cx - gap, cy), col, 1.6, true)
		draw_line(Vector2(cx + gap, cy), Vector2(cx + span, cy), dim, 1.0, true)
		draw_line(Vector2(cx + gap, cy), Vector2(cx + span * 0.62, cy), col, 1.6, true)

		# Delicate secondary parallel Art-Deco flare lines
		var sub_span := span * 0.56
		var sub_gap := gap + 8.0
		draw_line(Vector2(cx - sub_span, cy + 3.6), Vector2(cx - sub_gap, cy + 3.6), mid, 1.0, true)
		draw_line(Vector2(cx + sub_gap, cy + 3.6), Vector2(cx + sub_span, cy + 3.6), mid, 1.0, true)

		# Side accent chevrons / notches
		var tick_x := span * 0.36
		draw_circle(Vector2(cx - tick_x, cy), 1.8, col)
		draw_circle(Vector2(cx + tick_x, cy), 1.8, col)

		# Center sharp diamond sight reticle
		var d := 5.2
		var pts := PackedVector2Array([
			Vector2(cx, cy - d),
			Vector2(cx + d * 1.18, cy),
			Vector2(cx, cy + d),
			Vector2(cx - d * 1.18, cy),
		])
		draw_colored_polygon(pts, col)
		draw_circle(Vector2(cx, cy), 1.8, CrooksTheme.BRASS_HOT)

var _ribbon := PanelContainer.new()
var _ribbon_div: CrooksTheme.ArtDecoDivider
var _headline := Label.new()

var _impact_root := Control.new()
var _impact_band: TextureRect
var _impact_top_flare: TextureRect
var _impact_bot_flare: TextureRect
var _impact_stack := VBoxContainer.new()
var _impact_word_row := HBoxContainer.new()
var _impact_main_lbl: Label
var _impact_punct_lbl: Label
var _impact_ornament: _ImpactOrnament
var _impact_sub_lbl: Label

var _tween: Tween = null
var _active_priority: int = 0
var _active_started_ms: int = 0
var _pending_banner: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_build_ribbon()
	_build_impact()

func _build_ribbon() -> void:
	_ribbon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_ribbon.offset_left = -410
	_ribbon.offset_right = 410
	_ribbon.offset_top = 114
	_ribbon.offset_bottom = 204
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_stylebox_override("panel", _make_ribbon_style(CrooksTheme.BRASS_GOLD))
	add_child(_ribbon)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_child(vbox)

	_headline = CrooksTheme.make_label("", 27, CrooksTheme.BRASS_HOT, false, true)
	_headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headline.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_headline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_headline)

	_ribbon_div = CrooksTheme.ArtDecoDivider.new(260.0, CrooksTheme.BRASS_GOLD, false, false)
	_ribbon_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_ribbon_div)

func _build_impact() -> void:
	# Compact centered impact container (760px wide -> safe even at 1.26x overshoot on 1280x720!)
	_impact_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_impact_root.offset_left = -380
	_impact_root.offset_right = 380
	_impact_root.offset_top = 144
	_impact_root.offset_bottom = 290
	_impact_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_root.visible = false
	add_child(_impact_root)

	# Soft horizontal noir spotlight band (zero hard box!)
	_impact_band = CrooksTheme.make_fading_bar_bg(CrooksTheme.INK_DEEP, 0.64)
	_impact_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_impact_band.offset_top = 6
	_impact_band.offset_bottom = -6
	_impact_root.add_child(_impact_band)

	# Art-Deco flaring top & bottom hairline rules that sweep outward on impact
	_impact_top_flare = CrooksTheme.make_fading_rule(Color.WHITE, 680.0, 2.0, true, true, 0.85)
	_impact_top_flare.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_impact_top_flare.offset_left = 40
	_impact_top_flare.offset_right = -40
	_impact_top_flare.offset_top = 6
	_impact_top_flare.offset_bottom = 8
	_impact_root.add_child(_impact_top_flare)

	_impact_bot_flare = CrooksTheme.make_fading_rule(Color.WHITE, 680.0, 2.0, true, true, 0.72)
	_impact_bot_flare.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_impact_bot_flare.offset_left = 40
	_impact_bot_flare.offset_right = -40
	_impact_bot_flare.offset_top = -8
	_impact_bot_flare.offset_bottom = -6
	_impact_root.add_child(_impact_bot_flare)

	_impact_stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_impact_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	_impact_stack.add_theme_constant_override("separation", 4)
	_impact_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_root.add_child(_impact_stack)

	_impact_word_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_impact_word_row.add_theme_constant_override("separation", 0)
	_impact_word_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_stack.add_child(_impact_word_row)

	_impact_main_lbl = CrooksTheme.make_label("", 50, CrooksTheme.PARCHMENT, false, true)
	_impact_main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_impact_main_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_impact_main_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_impact_main_lbl.add_theme_constant_override("shadow_offset_y", 4)
	_impact_main_lbl.add_theme_constant_override("outline_size", 2)
	_impact_word_row.add_child(_impact_main_lbl)

	_impact_punct_lbl = CrooksTheme.make_label("", 52, CrooksTheme.BLOOD_DANGER, false, true)
	_impact_punct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_impact_punct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_impact_punct_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_impact_punct_lbl.add_theme_constant_override("shadow_offset_y", 4)
	_impact_punct_lbl.add_theme_constant_override("outline_size", 2)
	_impact_word_row.add_child(_impact_punct_lbl)

	_impact_ornament = _ImpactOrnament.new()
	_impact_ornament.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_impact_stack.add_child(_impact_ornament)

	_impact_sub_lbl = CrooksTheme.make_label("", 18, CrooksTheme.PARCHMENT, false, true)
	_impact_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_impact_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_impact_stack.add_child(_impact_sub_lbl)

func _make_ribbon_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.90)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 40.0
	sb.content_margin_right = 40.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	return sb

func _is_ascii_only(s: String) -> bool:
	for i in range(s.length()):
		if s.unicode_at(i) > 127:
			return false
	return true

func show_banner(text: String, accent: Color = CrooksTheme.BRASS_GOLD, hold_dur: float = 2.6, priority: int = 1) -> void:
	var now_ms := Time.get_ticks_msec()
	if visible and _active_priority > priority and (now_ms - _active_started_ms) < 1650:
		_pending_banner = {"kind": "banner", "text": text, "accent": accent, "hold": hold_dur, "priority": priority}
		return
	_pending_banner = {}
	_active_priority = priority
	_active_started_ms = now_ms
	if _tween != null and _tween.is_valid():
		_tween.kill()

	_impact_root.visible = false
	_ribbon.visible = true
	_headline.text = text
	_headline.add_theme_color_override("font_color", accent)
	_ribbon_div.accent_color = accent
	_ribbon.add_theme_stylebox_override("panel", _make_ribbon_style(accent))

	visible = true
	_ribbon.modulate.a = 0.0
	_headline.modulate.a = 0.0
	_ribbon_div.modulate.a = 0.0
	var rib_sz := _ribbon.size if _ribbon.size.x > 0.0 else Vector2(820.0, 90.0)
	_ribbon.pivot_offset = rib_sz * 0.5
	_headline.pivot_offset = _headline.size * 0.5
	_ribbon_div.pivot_offset = Vector2(130.0, 5.0)
	_ribbon.scale = Vector2(0.84, 1.0)
	_headline.scale = Vector2(1.06, 1.06)
	_ribbon_div.scale = Vector2(0.30, 1.0)

	var clamped_hold := clampf(hold_dur, 2.2, 4.0)
	_tween = create_tween()
	var enter := _tween.set_parallel(true)
	enter.tween_property(_ribbon, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_ribbon, "scale:x", 1.0, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	enter.tween_property(_headline, "modulate:a", 1.0, 0.16).set_delay(0.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_headline, "scale", Vector2.ONE, 0.18).set_delay(0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	enter.tween_property(_ribbon_div, "modulate:a", 1.0, 0.18).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_ribbon_div, "scale:x", 1.0, 0.26).set_delay(0.06).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	_tween.chain().tween_interval(clamped_hold)

	var exit_tw := _tween.chain().set_parallel(true)
	exit_tw.tween_property(_ribbon, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	exit_tw.tween_property(_ribbon, "scale:x", 0.94, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void:
		_ribbon.visible = false
		visible = false
		_active_priority = 0
		_flush_pending()
	)

## Frameless high-contrast Art-Deco impact callout with outward flaring rules
func show_impact(headline: String, subline: String = "", accent: Color = CrooksTheme.BLOOD_DANGER, hold_dur: float = 2.4, priority: int = 2) -> void:
	var now_ms := Time.get_ticks_msec()
	if visible and _active_priority > priority and (now_ms - _active_started_ms) < 1400:
		_pending_banner = {"kind": "impact", "headline": headline, "subline": subline, "accent": accent, "hold": hold_dur, "priority": priority}
		return
	_pending_banner = {}
	_active_priority = priority
	_active_started_ms = now_ms
	if _tween != null and _tween.is_valid():
		_tween.kill()

	_ribbon.visible = false
	_impact_root.visible = true
	visible = true

	var body := headline
	var punct := ""
	if headline.length() > 1:
		var last_ch := headline.substr(headline.length() - 1, 1)
		if last_ch == "!" or last_ch == "！" or last_ch == "." or last_ch == "。":
			body = headline.substr(0, headline.length() - 1)
			punct = last_ch

	var use_num := _is_ascii_only(headline)
	var head_font := CrooksTheme.display_num() if use_num else CrooksTheme.zh_bold()
	_impact_main_lbl.add_theme_font_override("font", head_font)
	_impact_punct_lbl.add_theme_font_override("font", head_font)
	_impact_main_lbl.text = body
	_impact_main_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if accent == CrooksTheme.BLOOD_DANGER else CrooksTheme.BRASS_HOT)
	_impact_punct_lbl.text = punct
	_impact_punct_lbl.visible = not punct.is_empty()
	_impact_punct_lbl.add_theme_color_override("font_color", accent)

	_impact_ornament.accent_color = accent
	_impact_top_flare.modulate = Color(accent.r, accent.g, accent.b, 0.0)
	_impact_bot_flare.modulate = Color(accent.r, accent.g, accent.b, 0.0)

	_impact_sub_lbl.text = subline
	_impact_sub_lbl.visible = not subline.is_empty()
	_impact_sub_lbl.add_theme_font_override("font", CrooksTheme.display_num() if (not subline.is_empty() and _is_ascii_only(subline)) else CrooksTheme.zh_bold())
	_impact_sub_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if accent != CrooksTheme.FELT_SAFE else CrooksTheme.FELT_SAFE)

	# Peak slam stays strictly inside 1280x720 bounds (760 * 1.24 = 942 < 1280)
	var band_sz := _impact_band.size if _impact_band.size.x > 0.0 else Vector2(760.0, 134.0)
	var stack_sz := _impact_stack.size if _impact_stack.size.x > 0.0 else Vector2(760.0, 146.0)
	var flare_w := _impact_top_flare.size.x if _impact_top_flare.size.x > 0.0 else 680.0
	_impact_root.modulate.a = 1.0
	_impact_band.pivot_offset = band_sz * 0.5
	_impact_band.scale = Vector2(0.55, 1.0)
	_impact_band.modulate.a = 0.0
	_impact_top_flare.pivot_offset = Vector2(flare_w * 0.5, 1.0)
	_impact_top_flare.scale = Vector2(0.18, 1.0)
	_impact_bot_flare.pivot_offset = Vector2(flare_w * 0.5, 1.0)
	_impact_bot_flare.scale = Vector2(0.18, 1.0)
	_impact_stack.pivot_offset = stack_sz * 0.5
	_impact_stack.scale = Vector2(1.24, 1.24)
	_impact_stack.modulate.a = 0.0
	_impact_sub_lbl.modulate.a = 0.0
	_impact_ornament.pivot_offset = Vector2(190.0, 8.0)
	_impact_ornament.scale = Vector2(0.32, 1.0)
	_impact_ornament.modulate.a = 0.0

	var clamped_hold := clampf(hold_dur, 2.1, 3.6)
	_tween = create_tween()
	var enter := _tween.set_parallel(true)
	enter.tween_property(_impact_band, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_band, "scale:x", 1.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_top_flare, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_top_flare, "scale:x", 1.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_bot_flare, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_bot_flare, "scale:x", 1.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_stack, "modulate:a", 1.0, 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_stack, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_ornament, "modulate:a", 1.0, 0.14).set_delay(0.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_ornament, "scale:x", 1.0, 0.26).set_delay(0.05).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	enter.tween_property(_impact_sub_lbl, "modulate:a", 1.0, 0.16).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_tween.chain().tween_interval(clamped_hold)

	var exit_tw := _tween.chain().set_parallel(true)
	exit_tw.tween_property(_impact_root, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	exit_tw.tween_property(_impact_stack, "scale", Vector2(0.94, 0.94), 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	exit_tw.tween_property(_impact_top_flare, "scale:x", 0.65, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	exit_tw.tween_property(_impact_bot_flare, "scale:x", 0.65, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void:
		_impact_root.visible = false
		_impact_stack.scale = Vector2.ONE
		_impact_root.modulate.a = 1.0
		visible = false
		_active_priority = 0
		_flush_pending()
	)

func _flush_pending() -> void:
	if _pending_banner.is_empty():
		return
	var next := _pending_banner
	_pending_banner = {}
	if str(next.get("kind", "")) == "impact":
		show_impact(str(next.get("headline", "")), str(next.get("subline", "")), next.get("accent", CrooksTheme.BLOOD_DANGER), float(next.get("hold", 2.4)), int(next.get("priority", 2)))
	else:
		show_banner(str(next.get("text", "")), next.get("accent", CrooksTheme.BRASS_GOLD), float(next.get("hold", 2.6)), int(next.get("priority", 1)))

func clear_immediately() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_pending_banner = {}
	_active_priority = 0
	visible = false
	_ribbon.visible = false
	_impact_root.visible = false
	_impact_stack.scale = Vector2.ONE
	_impact_root.modulate.a = 1.0
	_headline.text = ""
	_impact_main_lbl.text = ""
	_impact_punct_lbl.text = ""
	_impact_sub_lbl.text = ""
