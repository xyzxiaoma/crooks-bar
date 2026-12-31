class_name GuideOverlay
extends Control

## Frameless Illustrated 3-Card Tavern Guide (`酒馆法则`) for Crook's Bar.
## - Showcases 3 bespoke 1920s vintage ink-engraved illustrations (`guide-step-1-bid.jpg`,
##   `guide-step-2-pass.jpg`, `guide-step-3-rent.jpg`) floating over a soft cinema scrim.
## - Zero heavy boxy PowerPoint frame, zero empty voids, zero 4-page flipping, zero emojis.
## - Compact bottom velvet legend strip with real `card-peek.jpg` / `card-swap.jpg` art,
##   vintage GuideGlyphControl medallions, and tactile Cinzel keycaps.
## - Strictly in-bounds with zero clipping across 1280x720, 1600x900, and 1920x1080.

signal close_requested
signal ui_sfx(key: String)

const PAGE_COUNT := 1
const CARD_W := 960.0
const CARD_H := 580.0
const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)

const TEX_STEP_1 := "res://assets/ui/guide-step-1-bid.jpg"
const TEX_STEP_2 := "res://assets/ui/guide-step-2-pass.jpg"
const TEX_STEP_3 := "res://assets/ui/guide-step-3-rent.jpg"

var _stage_panel: PanelContainer
var _page_cards: Array[PanelContainer] = []
var _story_cards: Array[PanelContainer] = []
var _close_top_btn: Button
var _cta_btn: Button
var _current_page := 0
var _fade_tw: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	# Soft cinema scrim letting the candlelit 3D tavern glow gently around the edges (NO heavy outer box!)
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.032, 0.018, 0.013, 0.86)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			ui_sfx.emit("back")
			close_requested.emit()
	)
	add_child(scrim)

	# Top-right unobtrusive close pill
	_close_top_btn = _make_ghost_close_button("关闭  [ESC]")
	_close_top_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_close_top_btn.offset_left = -152
	_close_top_btn.offset_right = -24
	_close_top_btn.offset_top = 20
	_close_top_btn.offset_bottom = 54
	_close_top_btn.pressed.connect(func() -> void:
		ui_sfx.emit("back")
		close_requested.emit()
	)
	add_child(_close_top_btn)

	# Centered frameless stage container (transparent PanelContainer preserves _page_cards[0] contract)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_stage_panel = PanelContainer.new()
	_stage_panel.custom_minimum_size = Vector2(CARD_W, 0)
	_stage_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stage_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stage_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var empty_sb := StyleBoxEmpty.new()
	empty_sb.content_margin_left = 8
	empty_sb.content_margin_right = 8
	empty_sb.content_margin_top = 4
	empty_sb.content_margin_bottom = 4
	_stage_panel.add_theme_stylebox_override("panel", empty_sb)
	center.add_child(_stage_panel)
	_page_cards = [_stage_panel]

	var root_col := VBoxContainer.new()
	root_col.alignment = BoxContainer.ALIGNMENT_CENTER
	root_col.add_theme_constant_override("separation", 10)
	root_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_panel.add_child(root_col)

	# 1. Frameless Art-Deco Title Banner
	root_col.add_child(_build_header())

	# 2. Three Bespoke Illustrated Story Cards
	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 20)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(cards_row)

	var c1 := _build_story_card(
		"01",
		"坐庄叫价",
		"掌柜暗看黑箱，\n高价坑人或低价诱敌",
		TEX_STEP_1,
		CrooksTheme.BRASS_GOLD
	)
	var c2 := _build_story_card(
		"02",
		"买盒或过牌",
		"买下开盒，跳过降 $50；\n全员过牌退回掌柜",
		TEX_STEP_2,
		CrooksTheme.FELT_SAFE
	)
	var c3 := _build_story_card(
		"03",
		"开盒与交租",
		"踩雷或交不起房租，\n立刻扣动左轮扳机",
		TEX_STEP_3,
		CrooksTheme.BLOOD_DANGER
	)
	cards_row.add_child(c1)
	cards_row.add_child(c2)
	cards_row.add_child(c3)
	_story_cards = [c1, c2, c3]

	# 3. Single Sleek Velvet Quick-Reference Strip (zero nested boxes!)
	root_col.add_child(_build_quick_strip())

	# 4. Primary CTA Button
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(cta_row)

	_cta_btn = _make_cta_button("知道了  [SPACE]")
	_cta_btn.pressed.connect(func() -> void:
		ui_sfx.emit("confirm")
		close_requested.emit()
	)
	cta_row.add_child(_cta_btn)


func _build_header() -> Control:
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 16)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 140.0, 1.5, true, false, 0.70)
	left_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(left_rule)

	var title := CrooksTheme.make_label("酒馆法则", 22, CrooksTheme.BRASS_HOT, false, true)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title_row.add_child(title)

	var dot := CrooksTheme.make_label("·", 16, CrooksTheme.BRASS_DIM, false, true)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(dot)

	var sub := CrooksTheme.make_label("每夜 3 轮，赚够房租活下来", 13, CrooksTheme.ASH_MUTED, false, true)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(sub)

	var right_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 140.0, 1.5, false, true, 0.70)
	right_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(right_rule)

	return title_row


func _build_story_card(step_num: String, title_text: String, desc_text: String, tex_path: String, accent: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(292, 276)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED

	var normal_sb := _make_story_card_style(accent, false)
	var hover_sb := _make_story_card_style(accent, true)
	card.add_theme_stylebox_override("panel", normal_sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	# Full-bleed top illustration window (288 x 176 -> lush 1920s speakeasy painting fills 64% of card!)
	var art_wrap := Control.new()
	art_wrap.custom_minimum_size = Vector2(288, 176)
	art_wrap.clip_contents = true
	art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art_wrap)

	var art := TextureRect.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.texture = CrooksTheme.load_tex(tex_path)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(art)

	# Smooth dark mahogany gradient melting bottom edge of artwork into nameplate
	var fade_tex := GradientTexture2D.new()
	fade_tex.width = 4
	fade_tex.height = 64
	fade_tex.fill_from = Vector2(0.5, 0.0)
	fade_tex.fill_to = Vector2(0.5, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(0.085, 0.048, 0.036, 0.0),
		Color(0.085, 0.048, 0.036, 0.42),
		Color(0.092, 0.052, 0.040, 0.98),
	])
	fade_tex.gradient = grad
	var art_fade := TextureRect.new()
	art_fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	art_fade.offset_top = -54
	art_fade.texture = fade_tex
	art_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_fade.stretch_mode = TextureRect.STRETCH_SCALE
	art_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(art_fade)

	# Tactile Cinzel step-number brass seal pinned cleanly at top-left of illustration
	var seal := PanelContainer.new()
	seal.position = Vector2(10, 10)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_sb := StyleBoxFlat.new()
	seal_sb.bg_color = Color(0.065, 0.036, 0.028, 0.90)
	seal_sb.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	seal_sb.set_border_width_all(1)
	seal_sb.set_corner_radius_all(4)
	seal_sb.content_margin_left = 8
	seal_sb.content_margin_right = 8
	seal_sb.content_margin_top = 2
	seal_sb.content_margin_bottom = 2
	seal.add_theme_stylebox_override("panel", seal_sb)
	var num_lbl := CrooksTheme.make_label(step_num, 13, CrooksTheme.BRASS_HOT if accent != CrooksTheme.BLOOD_DANGER else CrooksTheme.BLOOD_DANGER, true, true)
	seal.add_child(num_lbl)
	art_wrap.add_child(seal)

	# Thin gilded separator rule between artwork and nameplate
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 1)
	rule.color = Color(accent.r, accent.g, accent.b, 0.42)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)

	# Bottom engraved dark-mahogany nameplate (compact, tight vertical rhythm, ZERO void!)
	var plate := PanelContainer.new()
	plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_sb := StyleBoxFlat.new()
	plate_sb.bg_color = Color(0.095, 0.054, 0.042, 0.98)
	plate_sb.corner_radius_bottom_left = 6
	plate_sb.corner_radius_bottom_right = 6
	plate_sb.content_margin_left = 12
	plate_sb.content_margin_right = 12
	plate_sb.content_margin_top = 4
	plate_sb.content_margin_bottom = 6
	plate.add_theme_stylebox_override("panel", plate_sb)
	v.add_child(plate)

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 0)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(pv)

	var tcol := CrooksTheme.BLOOD_DANGER if accent == CrooksTheme.BLOOD_DANGER else (CrooksTheme.FELT_SAFE if accent == CrooksTheme.FELT_SAFE else CrooksTheme.BRASS_HOT)
	var tlbl := CrooksTheme.make_label(title_text, 15, tcol, false, true)
	tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(tlbl)

	var dlbl := CrooksTheme.make_label(desc_text, 12, CrooksTheme.PARCHMENT, false, true)
	dlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dlbl.add_theme_constant_override("line_spacing", -6)
	pv.add_child(dlbl)

	# Subtle tactile hover lift + brass rim glow
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", hover_sb)
		card.pivot_offset = card.size * 0.5
		if is_inside_tree():
			var tw := card.create_tween()
			tw.tween_property(card, "scale", Vector2(1.022, 1.022), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ui_sfx.emit("hover")
	)
	card.mouse_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", normal_sb)
		if is_inside_tree():
			var tw := card.create_tween()
			tw.tween_property(card, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	return card


func _build_quick_strip() -> PanelContainer:
	# Sleek translucent dark velvet footer ribbon (top/bottom 1px brass hairlines, zero cluttered sub-boxes!)
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.039, 0.030, 0.88)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.42)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	strip.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(v)

	# Row 1: Box items (clean inline icons + crisp labels, no boxes inside boxes!)
	var row_items := HBoxContainer.new()
	row_items.alignment = BoxContainer.ALIGNMENT_CENTER
	row_items.add_theme_constant_override("separation", 20)
	row_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row_items)

	var items_tag := CrooksTheme.make_label("盒内四货", 12, CrooksTheme.BRASS_GOLD, false, true)
	row_items.add_child(items_tag)

	row_items.add_child(_make_inline_item("GOLD", "纯金", "赚差价", CrooksTheme.BRASS_HOT))
	row_items.add_child(_make_inline_item("BOMB", "炸弹", "扣扳机", CrooksTheme.BLOOD_DANGER))
	row_items.add_child(_make_inline_item("SNIPE", "借刀", "指人开枪", CrooksTheme.BRASS_GOLD))
	row_items.add_child(_make_inline_item("ROBIN_HOOD", "劫富", "与首富换钱", CrooksTheme.FELT_SAFE))

	# Subtle center hairline between Row 1 and Row 2
	var mid_div := ColorRect.new()
	mid_div.custom_minimum_size = Vector2(0, 1)
	mid_div.color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.24)
	mid_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid_div)

	# Row 2: Real tarot cheat card thumbnails + compact keycaps
	var row_keys := HBoxContainer.new()
	row_keys.alignment = BoxContainer.ALIGNMENT_CENTER
	row_keys.add_theme_constant_override("separation", 18)
	row_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row_keys)

	row_keys.add_child(_make_inline_cheat(CrooksTheme.TEX_CARD_PEEK, "F", "偷窥", "暗看盒内", CrooksTheme.BRASS_HOT))
	row_keys.add_child(_make_inline_cheat(CrooksTheme.TEX_CARD_SWAP, "R", "掉包", "静默换雷", CrooksTheme.BLOOD_DANGER))

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(1, 20)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.36)
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_keys.add_child(vsep)

	row_keys.add_child(_make_key_hint("1-5", "表情", CrooksTheme.BRASS_GOLD))
	row_keys.add_child(_make_key_hint("M", "麦克风", CrooksTheme.FELT_SAFE))
	row_keys.add_child(_make_key_hint("TAB", "战况", CrooksTheme.BRASS_GOLD))

	return strip


func _make_inline_item(glyph_kind: String, name_txt: String, hint_txt: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var glyph := GuideGlyphControl.new(glyph_kind, accent)
	glyph.custom_minimum_size = Vector2(20, 20)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(glyph)

	var nl := CrooksTheme.make_label(name_txt, 13, accent, false, true)
	h.add_child(nl)

	var hl := CrooksTheme.make_label(hint_txt, 12, CrooksTheme.ASH_MUTED, false, true)
	h.add_child(hl)
	return h


func _make_inline_cheat(tex_path: String, key_txt: String, name_txt: String, hint_txt: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var thumb := PanelContainer.new()
	thumb.custom_minimum_size = Vector2(22, 30)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = CrooksTheme.INK_DEEP
	tsb.border_color = accent
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(2)
	tsb.set_content_margin_all(1)
	thumb.add_theme_stylebox_override("panel", tsb)

	var img := TextureRect.new()
	img.texture = CrooksTheme.load_tex(tex_path)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.add_child(img)
	h.add_child(thumb)

	h.add_child(_make_keycap(key_txt, accent))
	h.add_child(CrooksTheme.make_label(name_txt, 13, accent, false, true))
	h.add_child(CrooksTheme.make_label(hint_txt, 12, CrooksTheme.ASH_MUTED, false, true))
	return h


func _make_key_hint(key_txt: String, label_txt: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_make_keycap(key_txt, accent))
	h.add_child(CrooksTheme.make_label(label_txt, 12, CrooksTheme.PARCHMENT, false, true))
	return h


func _make_keycap(key_txt: String, accent: Color) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.056, 0.044, 0.96)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", sb)

	var kl := CrooksTheme.make_label(key_txt, 11, CrooksTheme.BRASS_HOT, true, false)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(kl)
	return cap


func _make_story_card_style(accent: Color, hovered: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.095, 0.054, 0.042, 0.98)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.96 if hovered else 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(accent.r * 0.25, accent.g * 0.18, accent.b * 0.10, 0.52) if hovered else Color(0.0, 0.0, 0.0, 0.68)
	sb.shadow_size = 18 if hovered else 14
	sb.shadow_offset = Vector2(0, 6)
	sb.set_content_margin_all(0)
	return sb


func _make_ghost_close_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_GOLD)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.08, 0.05, 0.04, 0.80)
	n.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.62)
	n.set_border_width_all(1)
	n.set_corner_radius_all(4)
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 4
	n.content_margin_bottom = 4
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.16, 0.10, 0.07, 0.94)
	h.border_color = CrooksTheme.BRASS_GOLD
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn


func _make_cta_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(204, 36)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.56, 0.13, 0.11, 0.96)
	n.border_color = CrooksTheme.BRASS_GOLD
	n.set_border_width_all(2)
	n.border_width_bottom = 3
	n.set_corner_radius_all(6)
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	n.shadow_size = 10
	n.shadow_offset = Vector2(0, 3)
	n.content_margin_left = 24
	n.content_margin_right = 24
	n.content_margin_top = 4
	n.content_margin_bottom = 4

	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.68, 0.17, 0.13, 1.0)
	h.border_color = CrooksTheme.BRASS_HOT

	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color(0.42, 0.09, 0.08, 1.0)
	p.border_color = CrooksTheme.BRASS_GOLD

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("focus", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.mouse_entered.connect(func() -> void: ui_sfx.emit("hover"))
	return btn


# --- Public API (maintains full compatibility with main.gd & test_ui_layout.gd) ---

func get_page_count() -> int:
	return PAGE_COUNT


func get_current_page() -> int:
	return _current_page


func go_to_page(_idx: int, _animate: bool = true) -> void:
	_current_page = 0


func flip_page(_delta: int) -> void:
	_current_page = 0


func show_overlay(animate: bool = true) -> void:
	_current_page = 0
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	visible = true
	if _cta_btn != null and is_inside_tree():
		_cta_btn.call_deferred("grab_focus")
	if not animate or not is_inside_tree():
		modulate.a = 1.0
		for c in _story_cards:
			c.modulate.a = 1.0
			c.scale = Vector2.ONE
		return

	modulate.a = 0.0
	_fade_tw = create_tween()
	_fade_tw.set_parallel(true)
	_fade_tw.tween_property(self, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in range(_story_cards.size()):
		var c: PanelContainer = _story_cards[i]
		c.pivot_offset = c.size * 0.5
		c.modulate.a = 0.0
		c.scale = Vector2(0.92, 0.92)
		var delay := 0.04 + float(i) * 0.06
		_fade_tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(c, "scale", Vector2.ONE, 0.24).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_overlay(animate: bool = true) -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	if not animate or not is_inside_tree():
		visible = false
		modulate.a = 1.0
		return
	_fade_tw = create_tween()
	_fade_tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_fade_tw.tween_callback(func() -> void:
		visible = false
		modulate.a = 1.0
	)
