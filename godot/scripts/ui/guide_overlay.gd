class_name GuideOverlay
extends Control

## Style C Illustrated Tavern Rulebook (`酒馆法则`) for Crook's Bar.
## - Matches the Stylized Dark-Comedy Speakeasy Poker UI across all 4 chapters.
## - Docked raised-gold / recessed-charcoal 4-chapter folder tabs + A / D & wheel flip.
## - Wide 2-column illustrated spreads using real bespoke game art (`card-peek.jpg`,
##   `card-swap.jpg`, `landlord-owl.jpg`, `RevolverCylinderControl`) & rich custom-drawn
##   Style C visual diagrams (zero bare wireframe void, zero system emojis!).
## - Verified strictly in-bounds at 1280x720, 1600x900, and 1920x1080.

signal close_requested
signal ui_sfx(key: String)

const PAGE_COUNT := 4
const CARD_W := 780.0
const CARD_H := 426.0
const STAGE_W := 832.0
const STAGE_H := 436.0
const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

const CHAPTER_TABS := [
	"I  坐庄叫价",
	"II  接盘与让价",
	"III  黑箱与老千",
	"IV  房租与互动",
]

var _deck_root: VBoxContainer
var _stage: Control
var _tab_btns: Array[Button] = []
var _back_cards: Array[PanelContainer] = []
var _page_cards: Array[PanelContainer] = []
var _page_dots: Array[Control] = []
var _page_counter_lbl: Label
var _prev_btn: Button
var _next_btn: Button
var _close_top_btn: Button
var _current_page := 0
var _fade_tw: Tween = null
var _flip_tw: Tween = null


## Rich Style C custom-drawn tabletop diagram for Page 1 (Black Box + Price Dial) & Page 2 (Pass Chain)
class _RuleIllustration extends Control:
	var kind := "BID"

	func _init(p_kind := "BID") -> void:
		kind = p_kind
		custom_minimum_size = Vector2(214, 196)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		if kind == "BID":
			# Warm lantern glow behind mystery box
			draw_circle(Vector2(cx, h * 0.44), 70.0, Color(0.92, 0.68, 0.24, 0.12))
			draw_circle(Vector2(cx, h * 0.44), 46.0, Color(0.98, 0.78, 0.34, 0.16))

			# Stylized brass-banded mystery black box with peeking golden rays
			var bx := Rect2(cx - 56.0, h * 0.36, 112.0, 68.0)
			# Soft drop shadow
			draw_rect(Rect2(bx.position + Vector2(3, 6), bx.size), Color(0.03, 0.015, 0.012, 0.85), true)
			# Box body
			draw_rect(bx, Color(0.14, 0.10, 0.09, 1.0), true)
			draw_rect(bx, INK_OUTLINE, false, 3.0)
			draw_rect(bx.grow(-3.0), CrooksTheme.BRASS_GOLD, false, 1.6)
			# Center brass lock plate
			var lock_r := Rect2(cx - 11.0, bx.position.y + 18.0, 22.0, 26.0)
			draw_rect(lock_r, CrooksTheme.BRASS_GOLD, true)
			draw_rect(lock_r, INK_OUTLINE, false, 2.0)
			draw_circle(Vector2(cx, lock_r.position.y + 10.0), 3.2, INK_OUTLINE)
			draw_rect(Rect2(cx - 1.6, lock_r.position.y + 11.0, 3.2, 8.0), INK_OUTLINE, true)

			# Slightly lifted angled lid + secret gold rays escaping!
			var lid_pts := PackedVector2Array([
				Vector2(bx.position.x - 4.0, bx.position.y - 3.0),
				Vector2(bx.end.x + 5.0, bx.position.y - 20.0),
				Vector2(bx.end.x + 2.0, bx.position.y - 8.0),
				Vector2(bx.position.x - 2.0, bx.position.y + 4.0),
			])
			draw_colored_polygon(lid_pts, Color(0.24, 0.16, 0.12, 1.0))
			draw_polyline(lid_pts + PackedVector2Array([lid_pts[0]]), CrooksTheme.BRASS_HOT, 2.0, true)

			# Golden interior peek rays
			for ray in [
				[Vector2(cx - 20, bx.position.y - 12), Vector2(cx - 34, bx.position.y - 38)],
				[Vector2(cx, bx.position.y - 16), Vector2(cx, bx.position.y - 46)],
				[Vector2(cx + 22, bx.position.y - 18), Vector2(cx + 38, bx.position.y - 42)],
			]:
				draw_line(ray[0], ray[1], CrooksTheme.BRASS_HOT, 2.4, true)

			# Price gauge bar beneath box
			var bar := Rect2(cx - 76.0, h * 0.79, 152.0, 26.0)
			draw_rect(bar, Color(0.09, 0.06, 0.06, 0.96), true)
			draw_rect(bar, CrooksTheme.BRASS_GOLD, false, 1.8)
			# Gold fill gradient segments
			draw_rect(Rect2(bar.position + Vector2(4, 4), Vector2(92.0, 18.0)), Color(0.84, 0.60, 0.20, 0.85), true)
			draw_rect(Rect2(bar.position + Vector2(98, 4), Vector2(48.0, 18.0)), Color(0.68, 0.14, 0.18, 0.78), true)
		else:
			# Pass chain diagram: Buy emerald branch vs Pass -$50 cycle -> Bounceback crimson arrow
			var top_y := h * 0.25
			var mid_y := h * 0.56
			var bot_y := h * 0.82
			# Green BUY lane
			draw_line(Vector2(24, top_y), Vector2(w - 28, top_y), CrooksTheme.FELT_SAFE, 3.2, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(w - 22, top_y),
				Vector2(w - 36, top_y - 8),
				Vector2(w - 36, top_y + 8),
			]), CrooksTheme.FELT_SAFE)
			draw_circle(Vector2(30, top_y), 9.0, CrooksTheme.FELT_SAFE)
			draw_arc(Vector2(30, top_y), 9.0, 0.0, TAU, 24, INK_OUTLINE, 2.2, true)

			# Gold PASS -$50 stepped nodes
			var xs := [30.0, cx, w - 30.0]
			draw_line(Vector2(xs[0], mid_y), Vector2(xs[2], mid_y), CrooksTheme.BRASS_GOLD, 2.8, true)
			for i in range(xs.size()):
				draw_circle(Vector2(xs[i], mid_y), 11.0, Color(0.14, 0.10, 0.09, 1.0))
				draw_arc(Vector2(xs[i], mid_y), 11.0, 0.0, TAU, 24, CrooksTheme.BRASS_HOT, 2.2, true)
				draw_circle(Vector2(xs[i], mid_y), 4.0, CrooksTheme.BRASS_GOLD)

			# Crimson BOUNCEBACK arc returning to merchant
			draw_line(Vector2(w - 30, bot_y), Vector2(36, bot_y), CrooksTheme.BLOOD_DANGER, 3.2, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(24, bot_y),
				Vector2(39, bot_y - 8),
				Vector2(39, bot_y + 8),
			]), CrooksTheme.BLOOD_DANGER)
			draw_line(Vector2(w - 30, mid_y + 12), Vector2(w - 30, bot_y), CrooksTheme.BLOOD_DANGER, 2.6, true)


## Custom vector poker progress pip (zero Unicode hacks!)
class _PageDot extends Button:
	var active := false:
		set(v):
			active = v
			queue_redraw()
	var accent := CrooksTheme.BRASS_GOLD:
		set(v):
			accent = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		focus_mode = Control.FOCUS_NONE
		flat = true
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, empty)

	func _draw() -> void:
		var c := size * 0.5
		if active:
			draw_circle(c, 8.0, Color(accent.r, accent.g, accent.b, 0.28))
			draw_circle(c, 5.2, CrooksTheme.BRASS_HOT)
			draw_arc(c, 6.4, 0.0, TAU, 24, INK_OUTLINE, 1.8, true)
		else:
			draw_circle(c, 4.4, Color(0.14, 0.10, 0.09, 0.90))
			draw_arc(c, 4.6, 0.0, TAU, 20, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.85), 1.5, true)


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
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.92))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


func _build_ui() -> void:
	# Rich smoky tabletop backdrop
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(_on_scrim_gui_input)
	add_child(scrim)

	var center_veil := CrooksTheme.make_velvet_radial_scrim(CrooksTheme.INK_DEEP, 0.45)
	center_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_veil)

	# Chunky beveled top-right Close button
	_close_top_btn = CrooksTheme.make_ghost_button("关闭  ESC", 13, Vector2(114, 36), CrooksTheme.BRASS_GOLD)
	_close_top_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_close_top_btn.offset_left = -142
	_close_top_btn.offset_right = -28
	_close_top_btn.offset_top = 18
	_close_top_btn.offset_bottom = 54
	_close_top_btn.pressed.connect(func() -> void: close_requested.emit())
	add_child(_close_top_btn)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_deck_root = VBoxContainer.new()
	_deck_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_deck_root.add_theme_constant_override("separation", 6)
	_deck_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_deck_root)

	# Style C Bold Comic Header + Crimson Ribbon Counter
	var head := VBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 2)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_root.add_child(head)

	var title_lbl := _make_comic_title("酒馆法则", 24, CrooksTheme.BRASS_HOT, 3)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title_lbl)

	var ribbon := PanelContainer.new()
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = CRIMSON_BADGE
	rsb.border_color = CrooksTheme.BRASS_GOLD
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(4)
	rsb.content_margin_left = 14.0
	rsb.content_margin_right = 14.0
	rsb.content_margin_top = 3.0
	rsb.content_margin_bottom = 3.0
	ribbon.add_theme_stylebox_override("panel", rsb)
	_page_counter_lbl = CrooksTheme.make_label("RULES OF THE TABLE  ·  1 / 4  ·  A / D 或滚轮翻页", 11, Color(1.0, 0.95, 0.86), true, true)
	_page_counter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ribbon.add_child(_page_counter_lbl)
	head.add_child(ribbon)

	# Docked Style C 4-Chapter Folder Tabs
	var tabs_row := HBoxContainer.new()
	tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs_row.add_theme_constant_override("separation", 6)
	tabs_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_btns.clear()
	for i in range(PAGE_COUNT):
		var tb := CrooksTheme.make_underline_tab(CHAPTER_TABS[i], i == 0, 13)
		tb.custom_minimum_size = Vector2(168, 30)
		var page_i := i
		tb.pressed.connect(func() -> void: go_to_page(page_i, true))
		tabs_row.add_child(tb)
		_tab_btns.append(tb)
	_deck_root.add_child(tabs_row)

	# Stacked Card Deck Stage
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(STAGE_W, STAGE_H)
	_stage.size = Vector2(STAGE_W, STAGE_H)
	_stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage.gui_input.connect(_on_scrim_gui_input)
	_deck_root.add_child(_stage)

	_build_stacked_deck_silhouettes()

	var card_specs := [
		{"roman": "I / IV", "title": "坐庄叫价", "subtitle": "暗验黑箱 · 虚实定价", "accent": CrooksTheme.BRASS_GOLD, "body": _build_page_bid()},
		{"roman": "II / IV", "title": "接盘与让价", "subtitle": "买下开箱 · 跳过降价 -$50", "accent": CrooksTheme.BRASS_HOT, "body": _build_page_pass()},
		{"roman": "III / IV", "title": "四种黑箱与老千牌", "subtitle": "绝密千术 · 无人察觉", "accent": CrooksTheme.BLOOD_DANGER, "body": _build_page_boxes_and_cheats()},
		{"roman": "IV / IV", "title": "房租夜与酒馆互动", "subtitle": "交租续命 · 活到最后独赢", "accent": CrooksTheme.FELT_SAFE, "body": _build_page_rent_and_social()},
	]
	_page_cards.clear()
	for i in range(card_specs.size()):
		var sp: Dictionary = card_specs[i]
		var card := _build_single_rule_card(i, sp["roman"], sp["title"], sp["subtitle"], sp["accent"], sp["body"])
		_stage.add_child(card)
		_page_cards.append(card)

	# Footer Navigation: Beveled Prev + Progress Dots + Iconic Crimson-Gold 3D Next/Finish CTA
	var nav_row := HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 22)
	nav_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_root.add_child(nav_row)

	_prev_btn = CrooksTheme.make_ghost_button("← 上一张 [A]", 14, Vector2(158, 38), CrooksTheme.BRASS_GOLD)
	_prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_prev_btn.pressed.connect(func() -> void: flip_page(-1))
	nav_row.add_child(_prev_btn)

	var dots_row := HBoxContainer.new()
	dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_row.add_theme_constant_override("separation", 8)
	dots_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_dots.clear()
	for i in range(PAGE_COUNT):
		var dot := _PageDot.new()
		var page_i := i
		dot.pressed.connect(func() -> void: go_to_page(page_i, true))
		dots_row.add_child(dot)
		_page_dots.append(dot)
	nav_row.add_child(dots_row)

	_next_btn = CrooksTheme.make_primary_brass_cta("下一张 [D] →", Vector2(214, 40))
	_next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_btn.pressed.connect(_on_next_or_finish_pressed)
	nav_row.add_child(_next_btn)

	_wire_focus()
	go_to_page(0, false)


func _build_stacked_deck_silhouettes() -> void:
	_back_cards.clear()
	var base_pos := _card_center_pos()
	var configs := [
		{"offset": Vector2(-16.0, 8.0), "rot": -2.4, "alpha": 0.48, "burgundy": true},
		{"offset": Vector2(16.0, 6.0), "rot": 2.1, "alpha": 0.60, "burgundy": false},
	]
	for cfg in configs:
		var back := PanelContainer.new()
		back.position = base_pos + cfg["offset"]
		back.size = Vector2(CARD_W, CARD_H)
		back.custom_minimum_size = Vector2(CARD_W, CARD_H)
		back.pivot_offset = Vector2(CARD_W * 0.5, CARD_H * 0.5)
		back.rotation_degrees = float(cfg["rot"])
		back.modulate.a = float(cfg["alpha"])
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0, 14.0, bool(cfg["burgundy"])))
		back.set_meta("_rest_pos", back.position)
		back.set_meta("_rest_rot", float(cfg["rot"]))
		_stage.add_child(back)
		_back_cards.append(back)


func _card_center_pos() -> Vector2:
	return Vector2((STAGE_W - CARD_W) * 0.5, (STAGE_H - CARD_H) * 0.5)


func _build_single_rule_card(idx: int, step_badge: String, title_txt: String, subtitle_txt: String, accent: Color, body: Control) -> PanelContainer:
	var card := PanelContainer.new()
	card.position = _card_center_pos()
	card.size = Vector2(CARD_W, CARD_H)
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.pivot_offset = Vector2(CARD_W * 0.5, CARD_H * 0.5)
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(22.0, 12.0, false))
	CrooksTheme.attach_poker_frame(card, accent)
	card.set_meta("_accent", accent)
	card.set_meta("_idx", idx)
	card.visible = (idx == 0)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	# Card Top Header Row: Step Pill + Bold Title + Muted Subtitle
	var head_row := HBoxContainer.new()
	head_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	head_row.add_theme_constant_override("separation", 12)
	head_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head_row)

	var step_pill := CrooksTheme.make_gold_pill_badge(step_badge, accent, true)
	step_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_row.add_child(step_pill)

	var t_lbl := _make_comic_title(title_txt, 22, CrooksTheme.BRASS_HOT, 3)
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head_row.add_child(t_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_child(sp)

	var sub_lbl := CrooksTheme.make_label(subtitle_txt, 13, CrooksTheme.ASH_MUTED, false, true)
	sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head_row.add_child(sub_lbl)

	var hr := CrooksTheme.make_fading_rule(accent, CARD_W - 60.0, 1.5, true, true, 0.72)
	hr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(hr)

	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(body)

	return card


func _make_visual_stage_panel(burgundy := true) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(246, 0)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.065, 0.10, 0.94) if burgundy else Color(0.08, 0.06, 0.065, 0.94)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_rule_beat_card(tag_txt: String, tag_col: Color, body_bbcode: String, key_hint := "", body_h := 34.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.115, 0.085, 0.09, 0.92)
	sb.border_color = Color(tag_col.r, tag_col.g, tag_col.b, 0.55)
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	p.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)

	var tag_lbl := CrooksTheme.make_label(tag_txt, 14, tag_col, false, true)
	top.add_child(tag_lbl)

	if not key_hint.is_empty():
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(sp)
		var kp := CrooksTheme.make_gold_pill_badge(key_hint, tag_col, true)
		top.add_child(kp)

	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = false
	r.selection_enabled = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size = Vector2(390.0, body_h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_override("normal_font", CrooksTheme.zh_regular())
	r.add_theme_font_override("bold_font", CrooksTheme.zh_bold())
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_color_override("default_color", CrooksTheme.PARCHMENT)
	r.text = body_bbcode
	v.add_child(r)
	return p


func _build_page_bid() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left := _make_visual_stage_panel(true)
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 8)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)

	var diag := _RuleIllustration.new("BID")
	diag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lv.add_child(diag)

	var cap := CrooksTheme.make_label("$150  ~  $1,200", 14, CrooksTheme.BRASS_HOT, true, true)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(cap)
	var sub := CrooksTheme.make_label("虚实叫价 · 心理博弈", 12, CrooksTheme.ASH_MUTED, false, false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(sub)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 10)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)

	right.add_child(_make_rule_beat_card(
		"1. 掌柜暗看黑箱",
		CrooksTheme.BRASS_HOT,
		"每轮开局只有坐庄掌柜能看清箱内真伪，其余三人全程蒙在鼓里。",
		"私密视野"
	))
	right.add_child(_make_rule_beat_card(
		"2. 自由定高价或低价",
		CrooksTheme.BRASS_GOLD,
		"[color=#FCE29B]纯金抬高价[/color] 赚满差价，[color=#D93D34]炸弹压低价[/color] 诱人上钩，确认后将箱子推给下家。",
		"A / D · E"
	))
	right.add_child(_make_rule_beat_card(
		"3. 坐庄暗用掉包计",
		CrooksTheme.BLOOD_DANGER,
		"手握掉包计时可暗把箱子换成定时炸弹——[color=#FCE29B]全程无声无影，绝不向他人泄露！[/color]",
		"F"
	))
	return h


func _build_page_pass() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left := _make_visual_stage_panel(true)
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 8)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)

	var diag := _RuleIllustration.new("PASS")
	diag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lv.add_child(diag)

	var cap := CrooksTheme.make_label("PASS  -$50  ·  流拍反噬", 13, CrooksTheme.BRASS_HOT, true, true)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(cap)
	var sub := CrooksTheme.make_label("越往后越便宜，越不敢接", 12, CrooksTheme.ASH_MUTED, false, false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(sub)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 10)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)

	right.add_child(_make_rule_beat_card(
		"买下开箱 · 豪赌一搏",
		CrooksTheme.FELT_SAFE,
		"支付当前报价立刻揭箱：开出纯金稳赚差价，开出炸弹当场举起左轮。",
		"E 买下"
	))
	right.add_child(_make_rule_beat_card(
		"跳过让价 · 甩锅下家",
		CrooksTheme.BRASS_GOLD,
		"不信掌柜鬼话就跳过，箱子立刻 [color=#FCE29B]降价 $50[/color]（最低 $50）滑向下一位买家。",
		"Q 跳过"
	))
	right.add_child(_make_rule_beat_card(
		"全员流拍 · 退回掌柜！",
		CrooksTheme.BLOOD_DANGER,
		"若三家全部拒绝接盘，黑箱直接弹回坐庄掌柜手中——[color=#D93D34]必须亲自开箱自受其果！[/color]",
		"反杀机制"
	))
	return h


func _build_page_boxes_and_cheats() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left visual showcase: Real framed Tarot cards (PEEK + SWAP) + live 6-chamber Revolver Cylinder!
	var left := _make_visual_stage_panel(true)
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 12)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 14)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(cards_row)

	for spec in [
		{"tex": CrooksTheme.TEX_CARD_PEEK, "title": "偷窥镜", "col": CrooksTheme.BRASS_HOT},
		{"tex": CrooksTheme.TEX_CARD_SWAP, "title": "掉包计", "col": CrooksTheme.BLOOD_DANGER},
	]:
		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 4)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fr := PanelContainer.new()
		fr.custom_minimum_size = Vector2(82, 112)
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = CrooksTheme.INK_DEEP
		fsb.border_color = spec["col"]
		fsb.set_border_width_all(2)
		fsb.set_corner_radius_all(5)
		fsb.set_content_margin_all(2)
		fr.add_theme_stylebox_override("panel", fsb)
		var art := TextureRect.new()
		art.texture = CrooksTheme.load_tex(spec["tex"])
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.add_child(art)
		cv.add_child(fr)
		var cl := CrooksTheme.make_label(spec["title"], 12, spec["col"], false, true)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(cl)
		cards_row.add_child(cv)

	var cyl_row := HBoxContainer.new()
	cyl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cyl_row.add_theme_constant_override("separation", 10)
	cyl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cyl := RevolverCylinderControl.new()
	cyl.custom_minimum_size = Vector2(56, 56)
	cyl.total_chambers = 6
	cyl.shots_fired = 2
	cyl_row.add_child(cyl)
	var cyl_txt := CrooksTheme.make_label("6发左轮轮盘\n空枪幸存获奖励", 12, CrooksTheme.PARCHMENT, false, true)
	cyl_row.add_child(cyl_txt)
	lv.add_child(cyl_row)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 4)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)

	right.add_child(_make_rule_beat_card(
		"纯金筹码  +$900 / +$1,200",
		CrooksTheme.BRASS_HOT,
		"买家立刻大赚入账，庄家收走成交价。",
		"GOLD",
		19.0
	))
	right.add_child(_make_rule_beat_card(
		"定时炸弹  &  借刀杀人",
		CrooksTheme.BLOOD_DANGER,
		"[color=#D93D34]炸弹[/color] 令开箱者自扣扳机；[color=#FCE29B]借刀[/color] 可指定任一对手立刻挨枪！",
		"ROULETTE",
		30.0
	))
	right.add_child(_make_rule_beat_card(
		"劫富济贫",
		CrooksTheme.FELT_SAFE,
		"立刻与全场首富互换全部筹码，穷鬼瞬间逆天翻盘！",
		"SWAP ALL",
		19.0
	))
	right.add_child(_make_rule_beat_card(
		"千术绝对保密",
		CrooksTheme.BRASS_GOLD,
		"[color=#FCE29B]偷窥镜 [F][/color] 与 [color=#D93D34]掉包计 [F/G][/color] 均私密生效，其他玩家不可见。",
		"绝密",
		30.0
	))
	return h


func _build_page_rent_and_social() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left visual showcase: Real framed Landlord Owl portrait + Rent Escalation ladder!
	var left := _make_visual_stage_panel(true)
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)

	var owl_fr := PanelContainer.new()
	owl_fr.custom_minimum_size = Vector2(128, 128)
	owl_fr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	owl_fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var osb := StyleBoxFlat.new()
	osb.bg_color = CrooksTheme.INK_DEEP
	osb.border_color = CrooksTheme.BRASS_GOLD
	osb.set_border_width_all(3)
	osb.set_corner_radius_all(8)
	osb.set_content_margin_all(2)
	owl_fr.add_theme_stylebox_override("panel", osb)
	var owl_tex := TextureRect.new()
	owl_tex.texture = CrooksTheme.load_tex("res://assets/characters/landlord-owl.jpg")
	owl_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	owl_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	owl_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	owl_fr.add_child(owl_tex)
	lv.add_child(owl_fr)

	var owl_lbl := CrooksTheme.make_label("猫头鹰房东 · 收租夜", 14, CrooksTheme.BRASS_HOT, false, true)
	owl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(owl_lbl)

	var ladder := CrooksTheme.make_gold_pill_badge("$600 → $1,000 → $1,400", CrooksTheme.BLOOD_DANGER, true)
	ladder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lv.add_child(ladder)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 10)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)

	right.add_child(_make_rule_beat_card(
		"每夜 3 轮 · 强制结租",
		CrooksTheme.BLOOD_DANGER,
		"交清房租者晋级下一夜并领 [color=#46B87A]+$200 津贴[/color] 与 1 张新千术牌；[color=#D93D34]交不起当场扣扳机！[/color]",
		"3 轮 / 夜"
	))
	right.add_child(_make_rule_beat_card(
		"酒馆桌边整活互动",
		CrooksTheme.BRASS_HOT,
		"随时按数字键喝酒、抽雪茄、拍桌指人、狂笑、抛金币扰乱对手心态，自由转动视角死盯嫌疑人！",
		"1 - 5"
	))
	right.add_child(_make_rule_beat_card(
		"联机语音 · 一键开/关麦",
		CrooksTheme.FELT_SAFE,
		"默认持续开麦畅聊飙演技，随时按 [color=#FCE29B]M[/color] 一键开启或关闭麦克风；按 [color=#FCE29B]TAB[/color] 查看战况账本。",
		"M · TAB"
	))
	return h


func _wire_focus() -> void:
	_prev_btn.focus_neighbor_right = _next_btn.get_path()
	_next_btn.focus_neighbor_left = _prev_btn.get_path()
	_prev_btn.focus_neighbor_top = _close_top_btn.get_path()
	_next_btn.focus_neighbor_top = _close_top_btn.get_path()
	_close_top_btn.focus_neighbor_bottom = _next_btn.get_path()


func _on_scrim_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			flip_page(1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			flip_page(-1)
			accept_event()


func _on_next_or_finish_pressed() -> void:
	if _current_page >= PAGE_COUNT - 1:
		close_requested.emit()
	else:
		flip_page(1)


func get_current_page() -> int:
	return _current_page


func get_page_count() -> int:
	return PAGE_COUNT


func move_focus(delta: int) -> void:
	flip_page(delta)


func flip_page(delta: int) -> void:
	var target := clampi(_current_page + delta, 0, PAGE_COUNT - 1)
	if target == _current_page:
		return
	go_to_page(target, true)


func go_to_page(idx: int, animate := true) -> void:
	var target := clampi(idx, 0, PAGE_COUNT - 1)
	var prev := _current_page
	var dir := 1 if target >= prev else -1
	_current_page = target

	if animate and prev != target:
		ui_sfx.emit("slide")

	var center_pos := _card_center_pos()
	if _flip_tw != null and _flip_tw.is_valid():
		_flip_tw.kill()

	if animate and is_inside_tree() and prev != target and prev >= 0 and prev < _page_cards.size():
		var out_card := _page_cards[prev]
		var in_card := _page_cards[target]
		for i in range(_page_cards.size()):
			if i != prev and i != target:
				_page_cards[i].visible = false

		out_card.visible = true
		out_card.position = center_pos
		out_card.rotation_degrees = 0.0
		out_card.modulate.a = 1.0

		in_card.visible = true
		in_card.position = center_pos + Vector2(float(dir) * 72.0, 6.0)
		in_card.rotation_degrees = float(dir) * 3.0
		in_card.modulate.a = 0.0

		_flip_tw = create_tween().set_parallel(true)
		_flip_tw.tween_property(out_card, "position:x", center_pos.x - float(dir) * 68.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_flip_tw.tween_property(out_card, "rotation_degrees", -float(dir) * 2.8, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_flip_tw.tween_property(out_card, "modulate:a", 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

		_flip_tw.tween_property(in_card, "position", center_pos, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_flip_tw.tween_property(in_card, "rotation_degrees", 0.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_flip_tw.tween_property(in_card, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

		for bi in range(_back_cards.size()):
			var bc := _back_cards[bi]
			var rp: Vector2 = bc.get_meta("_rest_pos")
			var rr: float = float(bc.get_meta("_rest_rot"))
			var kick := -float(dir) * (5.0 if bi == 0 else 8.0)
			bc.position = rp + Vector2(kick, 0.0)
			bc.rotation_degrees = rr - float(dir) * 1.0
			_flip_tw.tween_property(bc, "position", rp, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_flip_tw.tween_property(bc, "rotation_degrees", rr, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

		_flip_tw.chain().tween_callback(func() -> void:
			if is_instance_valid(out_card) and _current_page != prev:
				out_card.visible = false
				out_card.position = center_pos
				out_card.rotation_degrees = 0.0
				out_card.modulate.a = 1.0
		)
	else:
		for i in range(_page_cards.size()):
			var c := _page_cards[i]
			c.visible = (i == target)
			c.position = center_pos
			c.rotation_degrees = 0.0
			c.modulate.a = 1.0

	_sync_nav_state()


func _sync_nav_state() -> void:
	_page_counter_lbl.text = "RULES OF THE TABLE  ·  %d / %d  ·  A / D 或滚轮翻页" % [_current_page + 1, PAGE_COUNT]
	var cur_accent: Color = _page_cards[_current_page].get_meta("_accent") if _current_page < _page_cards.size() else CrooksTheme.BRASS_GOLD
	for i in range(_tab_btns.size()):
		CrooksTheme.set_underline_tab_active(_tab_btns[i], i == _current_page)
	for i in range(_page_dots.size()):
		var d := _page_dots[i] as _PageDot
		d.active = (i == _current_page)
		d.accent = cur_accent

	_prev_btn.disabled = (_current_page <= 0)
	_prev_btn.modulate.a = 0.42 if _prev_btn.disabled else 1.0

	var is_last := (_current_page >= PAGE_COUNT - 1)
	if is_last:
		_next_btn.text = "明白，入桌 [ESC]"
	else:
		_next_btn.text = "下一张 [D] →"


func _clear_tweens() -> void:
	if _flip_tw != null and _flip_tw.is_valid():
		_flip_tw.kill()
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()


func show_overlay(animate := true) -> void:
	_clear_tweens()
	visible = true
	go_to_page(0, false)

	if animate and is_inside_tree():
		modulate.a = 0.0
		var active_card := _page_cards[_current_page]
		var center_pos := _card_center_pos()
		active_card.position = center_pos + Vector2(0.0, 22.0)
		active_card.modulate.a = 0.0
		_fade_tw = create_tween().set_parallel(true)
		_fade_tw.tween_property(self, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(active_card, "position", center_pos, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(active_card, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0

	_next_btn.grab_focus()


func hide_overlay(animate := true) -> void:
	_clear_tweens()
	if animate and visible and is_inside_tree():
		_fade_tw = create_tween()
		_fade_tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tw.tween_callback(func() -> void: visible = false)
	else:
		visible = false
